import AppKit

/// One event from a Claude Code session (delivered by scripts/morgan-claude-hook via `Morgan --claude`).
struct ClaudeEvent {
    var event: String       // "UserPromptSubmit" | "Notification" | "Stop" | "SessionEnd" | …
    var project: String
    var cwd: String
    var session: String
    var message: String     // Notification text
    var snippet: String     // last thing the assistant said / asked
    var asking: Bool        // it used AskUserQuestion / ExitPlanMode
    var term: String        // TERM_PROGRAM

    init?(json: String) {
        guard let data = json.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        event = o["event"] as? String ?? ""
        project = o["project"] as? String ?? "a project"
        cwd = o["cwd"] as? String ?? ""
        session = o["session"] as? String ?? ""
        message = o["message"] as? String ?? ""
        snippet = o["snippet"] as? String ?? ""
        asking = o["asking"] as? Bool ?? false
        term = o["term"] as? String ?? ""
    }

    var key: String { session.isEmpty ? project + "|" + cwd : session }
}

/// A tracked Claude Code session, shown in the dashboard.
struct ClaudeSession: Identifiable, Hashable {
    enum State: String { case working, waiting, idle }
    var id: String
    var project: String
    var cwd: String
    var term: String
    var state: State
    var detail: String          // the question / notification / last line
    var asking: Bool
    var updatedAt: Date
    var waitingSince: Date?     // set while state == .waiting
    var nagged = false          // escalated once already

    var stateIcon: String {
        switch state { case .working: return "⏳"; case .waiting: return asking ? "❓" : "⚠️"; case .idle: return "✓" }
    }
    var stateLabel: String {
        switch state { case .working: return "working"; case .waiting: return asking ? "asking" : "waiting"; case .idle: return "idle" }
    }
    /// Sort key: waiting first, then working, then idle; within a group, most recently updated first.
    var rank: Int { switch state { case .waiting: return 0; case .working: return 1; case .idle: return 2 } }
}

extension Brain {
    func claudeEvent(_ json: String) {
        guard settings.data.claudeWatchEnabled, let e = ClaudeEvent(json: json) else { return }
        lastClaudeTerm = e.term
        lastClaudeCwd = e.cwd
        let now = Date()

        // ---- update the session map (the dashboard's model)
        if e.event == "SessionEnd" {
            claudeSessions[e.key] = nil
            refreshClaudePanel()
            return
        }
        var s = claudeSessions[e.key] ?? ClaudeSession(id: e.key, project: e.project, cwd: e.cwd, term: e.term,
                                                       state: .working, detail: "", asking: false, updatedAt: now)
        s.project = e.project; s.cwd = e.cwd; s.term = e.term; s.updatedAt = now
        switch e.event {
        case "UserPromptSubmit":
            s.state = .working; s.waitingSince = nil; s.nagged = false
            s.detail = e.snippet.isEmpty ? "working…" : oneLine(e.snippet)
        case "Notification":
            s.state = .waiting; s.asking = e.asking; s.nagged = false
            if s.waitingSince == nil { s.waitingSince = now }
            s.detail = e.asking ? (e.snippet.isEmpty ? "asking you a question" : oneLine(e.snippet))
                                 : (e.message.isEmpty ? (e.snippet.isEmpty ? "needs your attention" : oneLine(e.snippet)) : e.message)
        case "Stop", "SubagentStop":
            s.state = .idle; s.waitingSince = nil
            if !e.snippet.isEmpty { s.detail = oneLine(e.snippet) }
        default:
            break
        }
        claudeSessions[e.key] = s
        pruneClaudeSessions(now: now)
        refreshClaudePanel()

        // ---- one-shot bubble/notification (same rules as before)
        let isWaiting = e.event == "Notification"
        if isWaiting { guard settings.data.claudeNotifyWaiting else { return } }
        else if e.event == "Stop" { guard settings.data.claudeNotifyDone else { return } }
        else { return }                                 // UserPromptSubmit / SubagentStop update the panel only

        let key = e.project + "|" + e.event
        if let last = claudeNudgedAt[key], now.timeIntervalSince(last) < 4 { return }   // debounce bursts
        claudeNudgedAt[key] = now
        announce(session: s, waiting: isWaiting)
    }

    private func announce(session s: ClaudeSession, waiting: Bool, escalated: Bool = false) {
        let action = "Go to \(Brain.terminalName(s.term) ?? "terminal")"
        var body: String
        if waiting {
            let lead = escalated ? "Still waiting" : "Claude in \(s.project)"
            body = escalated ? "\(lead): \(s.project) \(s.asking ? "wants an answer" : "needs you")." : "\(lead) \(s.asking ? "is asking you a question" : "needs your attention")."
            if !s.detail.isEmpty { body += "\n\n\u{201C}\(s.detail)\u{201D}" }
            playTrick(id: "peek", hideBubble: false)
            say(body, sound: settings.data.reminderSound, duration: 40, actionLabel: action) { [weak self] in self?.focusTerminal(term: s.term, cwd: s.cwd) }
            Notifier.shared.post(title: "Claude · \(s.project)", body: s.asking ? "Asking you a question" : "Needs your attention")
        } else {
            body = "Claude finished in \(s.project)."
            if !s.detail.isEmpty { body += "\n\n\u{201C}\(s.detail)\u{201D}" }
            pet?.vm.happy(for: 2)
            say(body, wave: true, sound: "jingle", duration: 30, actionLabel: action) { [weak self] in self?.focusTerminal(term: s.term, cwd: s.cwd) }
            Notifier.shared.post(title: "Claude · \(s.project)", body: "Session finished")
        }
        memory.bump(waiting ? "claudeWaiting" : "claudeDone")
    }

    /// Heartbeat: escalate a session that has been waiting on the user past the nag threshold.
    func claudeTick(now: Date) {
        guard settings.data.claudeWatchEnabled, settings.data.claudeNotifyWaiting, focus == nil, !settings.isQuietHours else { return }
        let threshold = Double(max(1, settings.data.claudeNagMinutes)) * 60
        for (k, var s) in claudeSessions where s.state == .waiting && !s.nagged {
            guard let since = s.waitingSince, now.timeIntervalSince(since) >= threshold else { continue }
            s.nagged = true; claudeSessions[k] = s
            announce(session: s, waiting: true, escalated: true)
            break                                        // one escalation per tick
        }
    }

    private func pruneClaudeSessions(now: Date) {
        for (k, s) in claudeSessions where now.timeIntervalSince(s.updatedAt) > 6 * 3600 { claudeSessions[k] = nil }
    }

    // MARK: Dashboard panel

    var sortedClaudeSessions: [ClaudeSession] {
        claudeSessions.values.sorted { a, b in a.rank != b.rank ? a.rank < b.rank : a.updatedAt > b.updatedAt }
    }
    var waitingClaudeCount: Int { claudeSessions.values.filter { $0.state == .waiting }.count }

    func openClaudePanel() {
        guard let pet else { return }
        if !settings.data.claudeWatchEnabled { settings.data.claudeWatchEnabled = true }
        refreshClaudePanel()
        pet.showClaude()
        memory.bump("claudePanel")
    }
    func refreshClaudePanel() { pet?.claude.sessions = sortedClaudeSessions }
    func focusSession(_ s: ClaudeSession) { focusTerminal(term: s.term, cwd: s.cwd) }
    func dismissSession(_ s: ClaudeSession) { claudeSessions[s.id] = nil; refreshClaudePanel() }

    private func oneLine(_ s: String) -> String {
        let flat = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return flat.count > 170 ? String(flat.prefix(167)) + "…" : flat
    }

    /// Bring the terminal app that runs that session to the front. `open -a` launches and focuses, and works for
    /// terminals with thin AppleScript support (Warp, Ghostty, kitty, …); osascript is a fallback.
    func focusTerminal(term: String, cwd: String) {
        pet?.hideBubble()
        guard let appName = Brain.terminalName(term) else {
            if !cwd.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: cwd)) }
            return
        }
        let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-a", appName]
        do { try open.run() } catch {
            let osa = Process(); osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            osa.arguments = ["-e", "tell application \"\(appName)\" to activate"]
            try? osa.run()
        }
    }

    /// Map $TERM_PROGRAM to an app name `open -a` / osascript can bring forward.
    static func terminalName(_ term: String) -> String? {
        switch term.lowercased() {
        case "apple_terminal": return "Terminal"
        case "iterm.app", "iterm": return "iTerm"
        case "warpterminal", "warp": return "Warp"
        case "vscode": return "Visual Studio Code"
        case "ghostty": return "Ghostty"
        case "hyper": return "Hyper"
        case "wezterm": return "WezTerm"
        case "tabby": return "Tabby"
        case "kitty": return "kitty"
        case "alacritty": return "Alacritty"
        default: return nil
        }
    }
}
