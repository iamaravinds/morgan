import Foundation

/// The other direction: Morgan asks Claude Code. `claude -p` runs headless in the folder Morgan last saw a Claude session
/// in (or the configured one), continuing that folder's latest conversation when allowed, and the answer lands in
/// Morgan's bubble and its chat history, announced in MORGAN's voice with Claude's mascot.
extension Brain {
    /// The Claude Code CLI: the configured path, the usual install spots, then PATH.
    nonisolated static func claudeCLI(_ configured: String) -> String? {
        var candidates: [String] = configured.isEmpty ? [] : [(configured as NSString).expandingTildeInPath]
        candidates += ["~/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "~/.claude/local/claude", "~/.npm-global/bin/claude"]
            .map { ($0 as NSString).expandingTildeInPath }
        if let path = ProcessInfo.processInfo.environment["PATH"] { candidates += path.split(separator: ":").map { "\($0)/claude" } }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func askClaude(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { say("Ask Claude what, exactly?", duration: 8); return }
        guard let cli = Brain.claudeCLI(settings.data.claudeCLIPath) else {
            say(line("claude_ask_missing") ?? "No `claude` command on this Mac. Install Claude Code; then we talk.", sound: settings.data.reminderSound, duration: 14); return
        }
        let folder = settings.data.claudeAskFolder.isEmpty ? (lastClaudeCwd.isEmpty ? NSHomeDirectory() : lastClaudeCwd) : (settings.data.claudeAskFolder as NSString).expandingTildeInPath
        let project = (folder as NSString).lastPathComponent
        let cont = settings.data.claudeAskContinue, tools = settings.data.claudeAskTools
        memory.bump("askClaude")
        pet?.showThinking()
        let start = Date()
        Task.detached { [weak self] in
            let (text, ok) = Brain.runClaude(cli: cli, question: q, cwd: folder, continueLast: cont, tools: tools)
            await MainActor.run { [weak self] in
                guard let self else { return }
                let secs = Int(Date().timeIntervalSince(start).rounded())
                pet?.hideBubble()
                guard ok else {
                    say(line("claude_ask_failed", vars: ["text": text]) ?? "Claude didn't answer: \(text)", sound: settings.data.reminderSound, duration: 16)
                    return
                }
                var answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if answer.isEmpty { answer = "(Claude answered with silence. Impressive, in its way.)" }
                let intro = line("claude_asked", vars: ["project": project, "seconds": "\(secs)"]) ?? "Asked Claude in \(project). \(secs) seconds later:"
                let long = answer.count > 700
                let shown = long ? String(answer.prefix(697)) + "…" : answer
                holoOverride = HoloActions.claudeAnswerScene(seconds: 30)
                lastLineCategory = "claude_asked"
                memory.logChat(user: "ask claude: \(q)", assistant: answer)
                say(intro + "\n\n" + shown, sound: settings.data.chatterSound, duration: max(settings.data.bubbleSeconds, min(45, 6 + Double(shown.count) / 12)),
                    actionLabel: long ? "Full answer" : "") { [weak self] in self?.openHistory(query: nil) }
            }
        }
    }

    /// `claude -p` with JSON output; tries to continue the folder's latest conversation first, then fresh. 120 s cap.
    nonisolated static func runClaude(cli: String, question: String, cwd: String, continueLast: Bool, tools: String) -> (String, Bool) {
        func run(_ extra: [String]) -> (out: String, status: Int32)? {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: cli)
            p.arguments = ["-p", question, "--output-format", "json", "--allowedTools", tools] + extra
            p.currentDirectoryURL = URL(fileURLWithPath: FileManager.default.fileExists(atPath: cwd) ? cwd : NSHomeDirectory())
            var env = ProcessInfo.processInfo.environment
            env["CLAUDECODE"] = nil; env["CLAUDE_CODE_ENTRYPOINT"] = nil                        // never look like a nested session
            env["PATH"] = (env["PATH"] ?? "") + ":\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin"
            p.environment = env
            let out = Pipe(); p.standardOutput = out; p.standardError = out
            do { try p.run() } catch { return nil }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: killer)
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit(); killer.cancel()
            return (String(decoding: data, as: UTF8.self), p.terminationStatus)
        }
        func parse(_ r: (out: String, status: Int32)) -> (String, Bool)? {
            // the JSON result is the last line that parses; anything before it is noise
            for line in r.out.split(separator: "\n").reversed() {
                guard let data = line.data(using: .utf8), let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], obj["type"] as? String == "result" else { continue }
                let isError = (obj["is_error"] as? Bool) ?? false
                let text = (obj["result"] as? String) ?? (obj["error"] as? String) ?? ""
                return (text, !isError)
            }
            return nil
        }
        if continueLast, let r = run(["--continue"]), let parsed = parse(r), parsed.1 { return parsed }
        guard let r = run([]) else { return ("couldn't start `claude`", false) }
        if let parsed = parse(r) { return parsed }
        let tail = r.out.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300)
        return (tail.isEmpty ? "no answer (exit \(r.status))" : String(tail), false)
    }
}
