import AppKit

nonisolated let devErrorPattern = try! NSRegularExpression(pattern: #"\b(ERROR|FATAL|Traceback|Exception|panic:|Unhandled|error:|assert|Segmentation fault|OOM|Killed)\b"#, options: [])

/// A pull request the radar is tracking.
struct PRItem: Identifiable, Hashable {
    var id: String          // the URL
    var title: String
    var url: String
    var repo: String
    var mine: Bool          // true = you opened it; false = your review is requested
    var note: String = ""   // "approved", "changes requested", "12 files", …
}

/// State for one watched repository (transient, rebuilt on each check).
private struct RepoState {
    var dirtyFiles: Int
    var oldestChangeAge: TimeInterval
    var ahead: Int
    var behind: Int
    var stashes: Int
    var branch: String
}

extension Brain {
    // MARK: - Shell helper

    /// Run a command with a hard timeout; returns trimmed stdout, or nil on failure/timeout.
    nonisolated private func run(_ launchPath: String, _ args: [String], cwd: String? = nil, timeout: TimeInterval = 12) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: launchPath)
        p.arguments = args
        if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        // gh needs PATH to find git; give a sane default
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = (env["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        p.environment = env
        do { try p.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(timeout)
        while p.isRunning && Date() < deadline { usleep(50_000) }
        if p.isRunning { p.terminate(); return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private func git(_ args: [String], in repo: String) -> String? { run("/usr/bin/env", ["git"] + args, cwd: repo) }

    // MARK: - Heartbeat entry

    func devTick(now: Date) {
        guard settings.data.devBuddyEnabled, focus == nil, !settings.isQuietHours else { return }
        if settings.data.gitWatchEnabled, now >= nextGitCheck {
            nextGitCheck = now.addingTimeInterval(Double(max(2, settings.data.gitCheckMinutes)) * 60)
            checkRepos(announce: false)
        }
        if settings.data.prRadarEnabled, now >= nextPRCheck {
            nextPRCheck = now.addingTimeInterval(Double(max(5, settings.data.prPollMinutes)) * 60)
            pollPRs(announce: false)
        }
    }

    // MARK: - Git watcher

    func addWatchedRepo(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            say(line("repo_bad", vars: ["path": path]) ?? "That folder doesn't exist: \(path)", duration: 10); return
        }
        guard git(["rev-parse", "--is-inside-work-tree"], in: expanded) == "true" else {
            say(line("repo_notgit", vars: ["path": path]) ?? "That's not a git repo: \(path)", duration: 10); return
        }
        if !settings.data.watchedRepos.contains(expanded) { settings.data.watchedRepos.append(expanded) }
        settings.data.gitWatchEnabled = true
        settings.data.devBuddyEnabled = true
        let name = (expanded as NSString).lastPathComponent
        say(line("repo_added", vars: ["name": name]) ?? "Watching \(name). I'll nudge if it goes stale.", sound: settings.data.chatterSound)
        pet?.vm.happy()
    }

    func unwatchRepo(_ query: String) {
        let q = query.lowercased()
        let before = settings.data.watchedRepos.count
        settings.data.watchedRepos.removeAll { $0.lowercased().contains(q) || ($0 as NSString).lastPathComponent.lowercased().contains(q) }
        let n = before - settings.data.watchedRepos.count
        say(n > 0 ? "Stopped watching \(n) repo\(n == 1 ? "" : "s")." : "No watched repo matched “\(query)”.", duration: 8)
    }

    /// `announce: true` always reports (manual "check repos"); false only nudges on a real, un-nagged problem.
    func checkRepos(announce: Bool) {
        let repos = settings.data.watchedRepos
        guard !repos.isEmpty else {
            if announce { say(line("repos_none") ?? "No repos watched yet. Say “watch repo ~/code/thing”.", duration: 10) }
            return
        }
        let idleThreshold = Double(max(1, settings.data.gitIdleMinutes)) * 60
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            var states: [(String, RepoState)] = []
            for repo in repos { if let st = self.repoState(repo) { states.append(((repo as NSString).lastPathComponent, st)) } }
            DispatchQueue.main.async { self.reportRepos(states, announce: announce, idleThreshold: idleThreshold) }
        }
    }

    nonisolated private func repoState(_ repo: String) -> RepoState? {
        guard let branch = git(["rev-parse", "--abbrev-ref", "HEAD"], in: repo) else { return nil }
        let status = git(["status", "--porcelain"], in: repo) ?? ""
        let dirty = status.isEmpty ? 0 : status.split(separator: "\n").count
        var oldest: TimeInterval = 0
        if dirty > 0, let mtimes = git(["-c", "core.quotepath=false", "status", "--porcelain"], in: repo)?
            .split(separator: "\n").compactMap({ line -> Date? in
                let path = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                let full = (repo as NSString).appendingPathComponent(path)
                return (try? FileManager.default.attributesOfItem(atPath: full)[.modificationDate]) as? Date
            }), let newestChange = mtimes.max() {
            oldest = Date().timeIntervalSince(newestChange)   // time since the LAST edit (idle time)
        }
        var ahead = 0, behind = 0
        if let counts = git(["rev-list", "--left-right", "--count", "@{upstream}...HEAD"], in: repo)?.split(whereSeparator: { $0 == "\t" || $0 == " " }), counts.count == 2 {
            behind = Int(counts[0]) ?? 0; ahead = Int(counts[1]) ?? 0
        }
        let stashes = (git(["stash", "list"], in: repo) ?? "").split(separator: "\n").count
        return RepoState(dirtyFiles: dirty, oldestChangeAge: oldest, ahead: ahead, behind: behind, stashes: stashes, branch: branch)
    }

    private func reportRepos(_ states: [(String, RepoState)], announce: Bool, idleThreshold: TimeInterval) {
        var alerts: [String] = []          // nudges (throttled)
        var summary: [String] = []         // full report (manual)
        for (name, st) in states {
            var bits: [String] = []
            if st.dirtyFiles > 0 { bits.append("\(st.dirtyFiles) uncommitted") }
            if st.behind > 0 { bits.append("\(st.behind) behind") }
            if st.ahead > 0 { bits.append("\(st.ahead) unpushed") }
            if st.stashes > 0 { bits.append("\(st.stashes) stash\(st.stashes == 1 ? "" : "es")") }
            summary.append(bits.isEmpty ? "✓ \(name) (\(st.branch)) clean" : "• \(name) (\(st.branch)): " + bits.joined(separator: ", "))
            // nudge-worthy: dirty & idle past the threshold, or behind upstream
            let stale = st.dirtyFiles > 0 && st.oldestChangeAge >= idleThreshold
            if (stale || st.behind > 0), shouldNudgeRepo(name) {
                if stale { alerts.append(line("repo_stale", vars: ["name": name, "n": "\(st.dirtyFiles)"]) ?? "\(name): \(st.dirtyFiles) uncommitted changes sitting idle. Commit?") }
                else { alerts.append(line("repo_behind", vars: ["name": name, "n": "\(st.behind)"]) ?? "\(name) is \(st.behind) behind. Pull?") }
            }
        }
        if announce {
            say(summary.joined(separator: "\n"), duration: 30)
        } else if let first = alerts.first {
            playTrick(id: "peek", hideBubble: false)
            say(first, sound: settings.data.reminderSound, duration: 18)
        }
    }

    private func shouldNudgeRepo(_ name: String) -> Bool {
        let now = Date()
        if let last = repoNudgedAt[name], now.timeIntervalSince(last) < 3 * 3600 { return false }
        repoNudgedAt[name] = now
        return true
    }

    // MARK: - PR radar (GitHub via gh) — your own PRs and their statuses

    func pollPRs(announce: Bool) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let ghPath = self.ghExecutable()
            guard let ghPath else {
                if announce { DispatchQueue.main.async { self.say("The gh CLI isn't installed. `brew install gh` then `gh auth login`.", duration: 12) } }
                return
            }
            let listJSON = self.run(ghPath, ["search", "prs", "--author=@me", "--state=open", "--limit", "20", "--json", "title,url,repository"], timeout: 20)
            guard let data = listJSON?.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                if announce { DispatchQueue.main.async { self.say(self.line("pr_none") ?? "No open PRs of yours right now.", duration: 10) } }
                return
            }
            var mine: [PRItem] = arr.compactMap { o in
                guard let url = o["url"] as? String, let title = o["title"] as? String else { return nil }
                let repo = ((o["repository"] as? [String: Any])?["nameWithOwner"] as? String) ?? ""
                return PRItem(id: url, title: title, url: url, repo: repo, mine: true)
            }
            for i in mine.indices {                                          // enrich each with review + checks + mergeable
                let vJSON = self.run(ghPath, ["pr", "view", mine[i].url, "--json", "reviewDecision,statusCheckRollup,mergeable,state"], timeout: 15)
                mine[i].note = self.statusLabel(vJSON)
            }
            DispatchQueue.main.async { self.receivePRs(mine: mine, announce: announce) }
        }
    }

    /// Collapse a PR's review/checks/mergeable JSON into one short label, worst-news-first.
    nonisolated private func statusLabel(_ json: String?) -> String {
        guard let data = json?.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "open" }
        let review = (o["reviewDecision"] as? String) ?? ""
        let mergeable = (o["mergeable"] as? String) ?? ""
        let checks = (o["statusCheckRollup"] as? [[String: Any]]) ?? []
        var failed = false, pending = false, any = false
        for c in checks {
            any = true
            let concl = (c["conclusion"] as? String ?? "").uppercased()
            let st = (c["status"] as? String ?? c["state"] as? String ?? "").uppercased()
            if ["FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "STARTUP_FAILURE"].contains(concl) || st == "FAILURE" { failed = true }
            else if st == "IN_PROGRESS" || st == "QUEUED" || st == "PENDING" || concl == "PENDING" { pending = true }
        }
        if mergeable == "CONFLICTING" { return "conflicts" }
        if review == "CHANGES_REQUESTED" { return "changes requested" }
        if failed { return "checks failing" }
        if review == "APPROVED" { return pending ? "approved · checks running" : "approved" }
        if any && pending { return "checks running" }
        if any && !failed { return "checks passed" }
        if review == "REVIEW_REQUIRED" || review.isEmpty { return "awaiting review" }
        return "open"
    }

    private func receivePRs(mine: [PRItem], announce: Bool) {
        prMine = mine
        var nudges: [PRItem] = []
        let notable: Set<String> = ["approved", "changes requested", "checks failing", "conflicts"]
        for pr in mine {
            let prev = memory.data.prStatus[pr.url]
            if prev != pr.note {
                memory.data.prStatus[pr.url] = pr.note
                if let prev, !prev.isEmpty, notable.contains(pr.note) { nudges.append(pr) }   // changed to a notable state (skip first sight)
            }
        }
        let open = Set(mine.map(\.url))
        memory.data.prStatus = memory.data.prStatus.filter { open.contains($0.key) }           // forget merged/closed
        if announce {
            if mine.isEmpty { say(line("pr_none") ?? "No open PRs of yours right now. Nice.", duration: 10) }
            else { say(prSummary(), duration: 30, actionLabel: "Open top PR") { [weak self] in self?.openPR(mine.first) } }
        } else if let pr = nudges.first {
            if pr.note == "checks failing" || pr.note == "conflicts" { raiseTemper(0.15, reason: "pr") }
            playTrick(id: pr.note == "approved" ? "cheer" : "peek", hideBubble: false)
            let text = line("pr_update", vars: ["repo": shortRepo(pr.repo), "status": pr.note, "title": pr.title]) ?? "\(shortRepo(pr.repo)): your PR is \(pr.note)."
            say(text, sound: pr.note == "approved" ? "jingle" : settings.data.reminderSound, duration: 22,
                actionLabel: "Open") { [weak self] in self?.openPR(pr) }
            Notifier.shared.post(title: settings.petName, body: text)
        }
    }

    private func prSummary() -> String {
        guard !prMine.isEmpty else { return "No open PRs of yours right now." }
        func icon(_ s: String) -> String {
            switch s {
            case "approved": return "✅"
            case "changes requested": return "✏️"
            case "checks failing": return "❌"
            case "conflicts": return "⚠️"
            case "checks running", "approved · checks running": return "⏳"
            case "checks passed": return "🟢"
            default: return "•"
            }
        }
        var lines = ["Your open PRs (\(prMine.count)):"]
        lines += prMine.prefix(8).map { "\(icon($0.note)) \(shortRepo($0.repo)) — \($0.title.prefix(46)) · \($0.note)" }
        return lines.joined(separator: "\n")
    }

    private func shortRepo(_ full: String) -> String { (full as NSString).lastPathComponent }

    func openPR(_ pr: PRItem?) {
        guard let pr, let url = URL(string: pr.url) else { return }
        NSWorkspace.shared.open(url)
        pet?.hideBubble()
    }

    /// Menu list of your PRs. Empty until the first poll.
    var prMenuItems: [PRItem] { prMine }

    nonisolated private func ghExecutable() -> String? {
        for p in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"] where FileManager.default.isExecutableFile(atPath: p) { return p }
        return nil
    }

    // MARK: - Log error catcher

    func startLogWatch(_ path: String? = nil) {
        let raw = (path ?? settings.data.logWatchPath).trimmingCharacters(in: .whitespaces)
        let file = (raw as NSString).expandingTildeInPath
        guard !file.isEmpty, FileManager.default.fileExists(atPath: file) else {
            say(line("log_bad", vars: ["path": raw]) ?? "No file there: \(raw)", duration: 10); return
        }
        stopLogWatch(silent: true)
        settings.data.logWatchPath = file
        settings.data.logWatchEnabled = true
        settings.data.devBuddyEnabled = true
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tail")
        p.arguments = ["-n", "0", "-F", file]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
        let handle = pipe.fileHandleForReading
        handle.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty, let s = String(data: data, encoding: .utf8) else { return }
            for raw in s.split(separator: "\n") {
                let lineStr = String(raw)
                if devErrorPattern.firstMatch(in: lineStr, range: NSRange(lineStr.startIndex..., in: lineStr)) != nil {
                    DispatchQueue.main.async { self?.logError(lineStr) }
                }
            }
        }
        do { try p.run() } catch { say("Couldn't tail that file.", duration: 8); return }
        logProcess = p
        let name = (file as NSString).lastPathComponent
        say(line("log_watching", vars: ["name": name]) ?? "Watching \(name). I'll flinch on errors.", sound: settings.data.chatterSound)
    }

    func stopLogWatch(silent: Bool = false) {
        settings.data.logWatchEnabled = false
        logProcess?.terminate(); logProcess = nil
        if !silent { say(line("log_stopped") ?? "Stopped watching the log.", duration: 8) }
    }

    private func logError(_ lineStr: String) {
        let now = Date()
        guard now.timeIntervalSince(lastLogErrorAt) > 4 else { return }   // debounce bursts
        lastLogErrorAt = now
        raiseTemper(0.2, reason: "logError")
        let trimmed = lineStr.count > 220 ? String(lineStr.prefix(217)) + "…" : lineStr
        pet?.vm.cancelTrick()
        lastErrorLine = lineStr
        say((line("log_error") ?? "Error in the log:") + "\n" + trimmed, sound: "thud", duration: 30,
            actionLabel: settings.data.llmProvider == "off" ? "" : "Explain") { [weak self] in
            guard let self, !lastErrorLine.isEmpty else { return }
            explainSnippet(lastErrorLine, prefix: "Explain this log error and the likely cause:")
        }
        memory.bump("logErrors")
    }

}
