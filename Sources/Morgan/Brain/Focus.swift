import AppKit

/// A running focus (or break) block.
struct FocusSession {
    var label: String
    var start: Date
    var end: Date
    var minutes: Int
    var isBreak: Bool
    var remaining: TimeInterval { max(0, end.timeIntervalSinceNow) }
}

/// What to do with the clipboard.
enum ClipMode: Equatable {
    case explain, summarise, fix, translate(String), reply, regex, custom(String)

    var title: String {
        switch self {
        case .explain: return "Explain"
        case .summarise: return "Summarise"
        case .fix: return "Fix grammar"
        case .translate(let l): return "Translate to \(l)"
        case .reply: return "Draft a reply"
        case .regex: return "Regex"
        case .custom(let i): return i
        }
    }

    var instruction: String {
        switch self {
        case .explain:
            return "Explain the following text or code clearly for a software engineer. Plain text, at most 120 words. If it is code, say what it does and point out any bug or risk."
        case .summarise:
            return "Summarise the following in at most 5 short lines, each starting with '- '. Plain text, no headings."
        case .fix:
            return "Fix grammar, spelling and clarity of the following text. Keep the meaning, tone, names and formatting. Output ONLY the corrected text, nothing else."
        case .translate(let l):
            return "Translate the following into \(l). Output ONLY the translation."
        case .reply:
            return "Draft a brief, polite reply to the following message, written in the first person as the user. Output ONLY the reply text."
        case .regex:
            return "Write one regular expression that matches the pattern or examples described below. First line: the regex only. Second line: one short sentence on how it works."
        case .custom(let i):
            return "Instruction from the user: \(i)\nApply it to the following clipboard content. Output only the result, plain text."
        }
    }

    /// Results that should be copied verbatim, so the hero keeps quiet.
    var verbatim: Bool {
        switch self { case .fix, .translate, .reply, .regex: return true; default: return false }
    }
}

private func plural(_ n: Int) -> String { n == 1 ? "1 minute" : "\(n) minutes" }

extension Brain {
    // MARK: - Focus timer

    private func mmss(_ t: TimeInterval) -> String {
        let s = Int(t.rounded()); return String(format: "%d:%02d", s / 60, s % 60)
    }

    func startFocus(minutes: Int? = nil, label: String? = nil) {
        let n = max(1, minutes ?? settings.data.focusMinutes)
        let lbl = (label ?? lastFocusLabel).trimmingCharacters(in: .whitespaces)
        lastFocusLabel = lbl
        pet?.vm.cancelTrick()
        focus = FocusSession(label: lbl, start: Date(), end: Date().addingTimeInterval(Double(n) * 60), minutes: n, isBreak: false)
        memory.bump("focusStarted")
        let vars = ["n": "\(n)", "minutes": plural(n), "label": lbl.isEmpty ? "the task" : lbl]
        say(line("focus_start", vars: vars) ?? "Focus: \(n) minutes. I'll keep quiet.", sound: settings.data.chatterSound, duration: 8)
        updateMenuBarTitle()
    }

    func startBreak(minutes: Int? = nil) {
        let n = max(1, minutes ?? settings.data.breakMinutes)
        focus = FocusSession(label: "break", start: Date(), end: Date().addingTimeInterval(Double(n) * 60), minutes: n, isBreak: true)
        playTrick(id: "stretch", hideBubble: false)
        say(line("break_start", vars: ["n": "\(n)", "minutes": plural(n)]) ?? "Break: \(plural(n)).", sound: settings.data.chatterSound, duration: 8)
        updateMenuBarTitle()
    }

    /// Stop the running block. `silent` skips the hero's remark (used when a break ends naturally).
    func stopFocus(silent: Bool = false) {
        guard let f = focus else {
            if !silent { say(line("focus_none") ?? "No focus session running. Say 'focus 25'.", duration: 8) }
            return
        }
        focus = nil
        updateMenuBarTitle()
        if silent { return }
        let vars = ["left": mmss(f.remaining), "n": "\(f.minutes)", "minutes": plural(f.minutes)]
        say(line(f.isBreak ? "break_stopped" : "focus_stopped", vars: vars) ?? "Stopped.", duration: 8)
    }

    func focusStatus() {
        guard let f = focus else { say(line("focus_none") ?? "Nothing running. Say 'focus 25'.", duration: 8); return }
        let vars = ["left": mmss(f.remaining), "label": f.label.isEmpty ? "the task" : f.label, "n": "\(f.minutes)", "minutes": plural(f.minutes)]
        say(line(f.isBreak ? "break_status" : "focus_status", vars: vars) ?? "\(mmss(f.remaining)) left.", duration: 8)
    }

    /// Called every heartbeat tick.
    func focusTick(now: Date) {
        updateMenuBarTitle()
        guard let f = focus, now >= f.end else { return }
        focus = nil
        updateMenuBarTitle()
        if f.isBreak {
            let n = settings.data.focusMinutes
            say(line("break_done", vars: ["n": "\(n)", "minutes": plural(n)]) ?? "Break's over. Another round?", wave: true, sound: settings.data.reminderSound, duration: 30,
                actionLabel: "Focus \(n) min") { [weak self] in self?.startFocus() }
            Notifier.shared.post(title: settings.petName, body: "Break's over. Ready for another \(n)?")
        } else {
            memory.logFocus(minutes: f.minutes)
            coolTemper(0.3)
            let today = memory.focusSessionsToday, streak = memory.focusStreakDays
            let vars = ["n": "\(f.minutes)", "minutes": plural(f.minutes), "today": "\(today)", "streak": "\(streak)", "label": f.label.isEmpty ? "the task" : f.label]
            playTrick(nil, hideBubble: false)                                                   // the reward: a hero special
            let b = settings.data.breakMinutes
            var text = line("focus_done", vars: vars) ?? "Time. \(f.minutes) minutes done."
            text += today > 1 ? "\n\(today) sessions today" : ""
            text += streak > 1 ? " · \(streak)-day streak" : ""
            say(text, sound: "jingle", duration: 40, actionLabel: "Break \(b) min") { [weak self] in self?.startBreak() }
            Notifier.shared.post(title: settings.petName, body: "Focus done: \(f.minutes) min. Take a break?")
        }
    }

    func updateMenuBarTitle() {
        var t: String? = nil
        if settings.data.focusInMenuBar, let f = focus { t = (f.isBreak ? "☕ " : "🎯 ") + mmss(f.remaining) }
        if t != menuBarTitle { menuBarTitle = t }
    }

    var focusMenuTitle: String? {
        guard let f = focus else { return nil }
        return (f.isBreak ? "Stop break" : "Stop focus") + " (\(mmss(f.remaining)) left)"
    }

    // MARK: - Shell notifier

    /// `Morgan --notify ok|fail "text"`: the hero reacts to a finished command, build or job.
    func notify(status: String, text: String) {
        let ok = status.lowercased() != "fail"
        pet?.vm.cancelTrick()
        if !ok { raiseTemper(0.2, reason: "fail") }
        if ok { pet?.vm.happy(for: 2) } else { playTrick(id: "peek", hideBubble: false) }
        let body = line(ok ? "notify_ok" : "notify_fail", vars: ["text": text]) ?? (ok ? "✅ \(text)" : "❌ \(text)")
        say(body, wave: ok, sound: ok ? "jingle" : "thud", duration: max(12, min(40, 4 + Double(text.count) / 8)))
        Notifier.shared.post(title: settings.petName, body: text)
        memory.bump(ok ? "notifyOk" : "notifyFail")
    }

    // MARK: - Clipboard brain

    /// Read the clipboard and run `mode` on it through the LLM. Result lands in the bubble with a Copy button.
    func clipboardBrain(_ mode: ClipMode? = nil) {
        guard settings.data.llmProvider != "off" else { say(line("no_brain") ?? "No brain connected.", duration: 12); return }
        guard let raw = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            say(line("clip_empty") ?? "Clipboard is empty. Copy something first.", duration: 8); return
        }
        guard !busy else { return }
        let mode = mode ?? autoClipMode(raw)
        let cap = 6000
        let content = raw.count > cap ? String(raw.prefix(cap)) + "\n[… truncated]" : raw
        busy = true
        pet?.showThinking()
        let c = settings.character
        let persona = settings.data.customPersonality.isEmpty ? c.personality : settings.data.customPersonality
        let system = """
        You are \(settings.petName), \(settings.userName)'s desktop assistant. Persona (for tone only): \(persona)
        This is a clipboard task: be precise and useful first. Plain text only, no markdown fences, no headings.
        \(mode.verbatim ? "Output only the requested result. No remarks, no quotes around it." : "You may add at most one short in-character remark at the very end, on its own line.")
        """
        let user = "\(mode.instruction)\n\n---\n\(content)\n---"
        var cfg = llmConfig
        cfg.maxTokens = max(cfg.maxTokens, 1200)
        cfg.temperature = min(cfg.temperature, 0.4)                                            // precise, not playful
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { busy = false }
            do {
                let reply = try await llm.chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)])
                let out = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !out.isEmpty else { say("…", duration: 6); return }
                lastClipAnswer = out
                memory.logChat(user: "[\(mode.title)] clipboard: \(String(content.prefix(200)))", assistant: out)
                memory.bump("clipboardTasks")
                lastLLMStatus = "ok"
                say(out, sound: settings.data.chatterSound, duration: max(20, min(90, 6 + Double(out.count) / 10)),
                    actionLabel: "Copy") { [weak self] in self?.copyToClipboard(out, note: "Copied.") }
            } catch {
                lastLLMStatus = error.localizedDescription
                say(line("error", vars: ["text": error.localizedDescription]) ?? "Brain error.", duration: 12)
            }
        }
    }

    /// Pick a sensible default for the hotkey: code and short snippets get explained, long prose summarised.
    private func autoClipMode(_ s: String) -> ClipMode {
        let codey = s.contains("{") || s.contains(";\n") || s.contains("func ") || s.contains("def ") || s.contains("=>") || s.contains("</")
        if codey { return .explain }
        return s.count > 500 ? .summarise : .explain
    }

    /// Explain an arbitrary snippet (a log error, a selection) in the bubble, with an in-character tail.
    func explainSnippet(_ raw: String, prefix: String) {
        guard settings.data.llmProvider != "off" else { return }
        guard !busy else { return }
        let cap = 4000
        let content = raw.count > cap ? String(raw.prefix(cap)) + "\n[… truncated]" : raw
        busy = true
        pet?.showThinking()
        let system = "You are \(settings.petName), \(settings.userName)'s desktop assistant. Be precise and useful. Plain text, no markdown, at most 120 words. You may add one short in-character remark on the last line."
        let user = "\(prefix)\n\n---\n\(content)\n---"
        var cfg = llmConfig; cfg.maxTokens = max(cfg.maxTokens, 900); cfg.temperature = min(cfg.temperature, 0.4)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { busy = false }
            do {
                let reply = try await llm.chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)])
                let out = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !out.isEmpty else { return }
                lastClipAnswer = out
                memory.logChat(user: prefix + " " + String(content.prefix(160)), assistant: out)
                say(out, sound: settings.data.chatterSound, duration: max(20, min(90, 6 + Double(out.count) / 10)),
                    actionLabel: "Copy") { [weak self] in self?.copyToClipboard(out, note: "Copied.") }
            } catch { say(line("error", vars: ["text": error.localizedDescription]) ?? "Brain error.", duration: 12) }
        }
    }

    func copyLastClipAnswer() {
        guard !lastClipAnswer.isEmpty else { say("Nothing to copy yet.", duration: 6); return }
        copyToClipboard(lastClipAnswer, note: "Copied.")
    }
}
