import Foundation

/// Reminders from what you send. When a message leaves a text field (Slack, Flock or Teams in a browser, Mail, anywhere
/// but a terminal or a search box), Morgan reads it for something time-bound on your side: a promise ("I'll share the PR
/// by 3"), a meeting you agreed to ("let's sync at 4", "joining in 10 mins"), a deadline you accepted, an explicit "remind
/// me". It sets a reminder for that time (a little before a meeting or a deadline), says so once so a wrong pickup can be
/// cancelled, and never asks the model about a message with no time in it. With no model configured, the pet's own time
/// parser does what it can. The message text goes through the PII redactor before it gets here, like everything typed.
@MainActor
final class PromiseWatcher {
    unowned let brain: Brain
    var log: (String) -> Void = { _ in }
    private var recent: [String: Date] = [:]                 // message → when it was read (no double pickups)

    struct Candidate { var what: String; var at: Date; var kind: String; var quote: String; var confidence: Double }

    init(brain: Brain) { self.brain = brain }

    nonisolated static let timeCues = [#"\b(?:at|by|before|until|till|around)\s+\d{1,2}(?::\d{2})?\s*(?:am|pm|a\.m\.|p\.m\.|o'?clock)?\b"#,
                           #"\b\d{1,2}(?::\d{2})?\s*(?:am|pm)\b"#,
                           #"\bin\s+(?:an?\s+|half\s+an\s+|\d+\s*)(?:hour|hr|minute|min)s?\b"#,
                           #"\b(?:tomorrow|tonight|this evening|this afternoon|after lunch|post lunch|eod|end of (?:the )?day|eow|end of (?:the )?week|first thing|by noon|at noon|by midnight|next week|later today|mon|tue|wed|thu|fri|sat|sun)(?:day|sday|nesday|rsday|urday)?\b"#]
    nonisolated static let skipFields = ["search", "address", "url", "find", "filter", "command", "omnibox", "location", "subject"]
    nonisolated static let leadIns = #"^(?:sure|ok(?:ay)?|yes|yep|yeah|alright|cool|got it|noted|thanks|thank you)[,!. ]*\s*"#
    nonisolated static let promiseStart = #"^(?:i(?:'ll| will| can| shall| am going to)|will|let me|lemme|gonna|going to|i'?m (?:going to|gonna)|we(?:'ll| will| can)|let'?s|can we|shall we|planning to)\s+"#

    /// Worth a look: long enough to say something, not a terminal line or a search box, and with a time in it.
    nonisolated static func worth(_ i: TypedInput) -> Bool {
        let field = i.field.lowercased(), app = i.app.lowercased(), text = i.text.lowercased()
        guard i.text.count >= 10, i.text.contains(where: \.isLetter) else { return false }
        guard !TypingWatcher.terminalApps.contains(where: { app.contains($0) }) else { return false }
        guard !skipFields.contains(where: { field.contains($0) }) else { return false }
        return timeCues.contains { CommandParser.matches(text, $0) }
    }

    /// Who the message went to, from the window: "Beta Two in Slack", "Flock in Arc".
    nonisolated static func recipient(_ i: TypedInput) -> String {
        let first = i.window.split(separator: " - ").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        let who = first.replacingOccurrences(of: #"\s*\((?:DM|channel|group|thread)\)"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        return who.isEmpty || who.lowercased() == i.app.lowercased() ? i.app : "\(String(who.prefix(40))) in \(i.app)"
    }

    /// A message left a field: read it, and set a reminder for each promise with a time in it.
    func consider(_ i: TypedInput) {
        guard brain.settings.data.goldfishPromises, Self.worth(i) else { return }
        let key = String(i.text.lowercased().filter { $0.isLetter || $0.isNumber }.prefix(160))
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0.value) < 3600 }
        guard recent[key] == nil else { return }
        recent[key] = now
        let to = Self.recipient(i)
        if brain.goldfish.thinker.available {
            Task { [weak self] in
                guard let self else { return }
                let found = await self.ask(i, to: to)
                self.schedule(found, from: i, to: to)
            }
        } else {
            schedule(Self.local(i), from: i, to: to)
        }
    }

    /// The everyday model reads the message against the clock and returns the time-bound things on the user's side.
    private func ask(_ i: TypedInput, to: String) async -> [Candidate] {
        var cfg = brain.llmConfig
        cfg.temperature = 0; cfg.maxTokens = 400
        let f = DateFormatter(); f.dateFormat = "EEEE yyyy-MM-dd HH:mm"
        let system = """
        You read one message the user just sent and find anything in it the user must do, send, or be at by a particular time: a promise \
        ("I'll share the PR by 3", "will check tomorrow morning"), a meeting they agreed to or proposed ("let's sync at 4", "joining in 10 mins"), \
        a deadline they accepted, or an explicit reminder ("remind me to…"). Resolve times against Now (local time): "by 3" is 15:00 today if \
        that is still ahead, otherwise tomorrow; "tomorrow morning" is 09:30; "after lunch" 14:00; "this evening" 18:00; "eod" 18:00; "tonight" 20:00; \
        "in 20 mins" is counted from Now; a weekday name is 10:00 on that day. Reply with JSON only: \
        {"reminders": [{"what": "imperative, 3 to 9 words, from the user's side: share the PR with Beta", "at": "yyyy-MM-dd HH:mm", \
        "kind": "meeting|deadline|task", "confidence": 0.0-1.0, "quote": "the words in the message that say so"}]}. \
        Nothing time-bound on the user's side (someone else's action, a question with no commitment, a past event, small talk): {"reminders": []}. \
        Never invent a time the message does not give.
        """
        let user = "Now: \(f.string(from: Date())) (\(TimeZone.current.identifier))\nSent to: \(to)\nApp: \(i.app)\nWindow: \(i.window)\nField: \(i.field)\nMessage: \(i.text.prefix(1200))"
        guard let reply = try? await LLMClient().chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)]), let obj = DayMapThinker.json(reply) else { log("promise: no usable reply"); return [] }
        let p = DateFormatter(); p.dateFormat = "yyyy-MM-dd HH:mm"; p.timeZone = .current
        return ((obj["reminders"] as? [[String: Any]]) ?? []).compactMap { r -> Candidate? in
            guard let what = (r["what"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), what.count >= 3,
                  let atS = r["at"] as? String, let at = p.date(from: atS.trimmingCharacters(in: .whitespaces)) else { return nil }
            let conf = (r["confidence"] as? NSNumber)?.doubleValue ?? 0.6
            return Candidate(what: String(what.prefix(80)), at: at, kind: ((r["kind"] as? String) ?? "task").lowercased(), quote: String(((r["quote"] as? String) ?? "").prefix(140)), confidence: conf)
        }
    }

    /// Without a model: the sentence with the time in it, read by the pet's own reminder grammar.
    nonisolated static func local(_ i: TypedInput) -> [Candidate] {
        let sentences = i.text.replacingOccurrences(of: "\n", with: ". ").split(whereSeparator: { ".!?".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }
        for s in sentences where timeCues.contains(where: { CommandParser.matches(s, $0) }) {
            var l = s.lowercased()
            for (from, to) in [("tomorrow morning", "tomorrow at 9:30am"), ("first thing tomorrow", "tomorrow at 9am"), ("first thing", "tomorrow at 9am"), ("after lunch", "at 2pm"), ("post lunch", "at 2pm"),
                               ("end of the day", "at 6pm"), ("end of day", "at 6pm"), ("by eod", "at 6pm"), ("eod", "at 6pm"), ("tonight", "at 8pm"), ("this evening", "at 6pm"), ("this afternoon", "at 3pm"),
                               ("by noon", "at 12pm"), ("at noon", "at 12pm"), ("in an hour", "in 60 minutes"), ("in half an hour", "in 30 minutes"), ("in a minute", "in 1 minute")] {
                l = l.replacingOccurrences(of: from, with: to)
            }
            l = CommandParser.replace(l, #"\b(?:by|before|until|till|around)\s+(\d{1,2})"#, with: "at $1")
            let clauses = [#"\bat \d{1,2}(?::\d{2})? ?(?:am|pm|a\.m\.|p\.m\.)?\b"#, #"\bin \d+ ?(?:minutes?|mins?|hours?|hrs?)\b"#, #"\btomorrow(?: at \d{1,2}(?::\d{2})? ?(?:am|pm)?)?\b"#]
            guard let clause = clauses.lazy.compactMap({ CommandParser.match(l, $0)?.first }).first else { continue }
            var what = l.replacingOccurrences(of: clause, with: " ")
            what = CommandParser.replace(what, leadIns, with: "")
            what = CommandParser.replace(what, promiseStart, with: "")
            what = CommandParser.replace(what, #"\s+"#, with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))
            if what.count < 3 { what = "follow up" }
            if case .remind(let text, let at, _) = CommandParser.parse("remind me to \(what) \(clause)", petName: "Morgan") {
                return [Candidate(what: String(text.prefix(80)), at: at, kind: clause.hasPrefix("at") && CommandParser.matches(s, #"\b(?:sync|call|meet|meeting|standup|join|catch ?up|huddle)\b"#) ? "meeting" : "task", quote: String(s.prefix(140)), confidence: 0.6)]
            }
        }
        return []
    }

    /// A time that is still ahead stays; "by 4:30" sent at six in the evening means tomorrow; anything older is a past event, not a reminder.
    nonisolated static func adjusted(_ at: Date, now: Date) -> Date? {
        let behind = now.timeIntervalSince(at)
        if behind <= 120 { return at }
        if behind < 20 * 3600 { return at.addingTimeInterval(86400) }
        return nil
    }
    /// Two reminder texts that mean the same thing (most of the same words).
    nonisolated static func similar(_ a: String, _ b: String) -> Bool {
        func words(_ s: String) -> Set<String> { Set(s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 2 }) }
        let wa = words(a), wb = words(b)
        guard !wa.isEmpty, !wb.isEmpty else { return a.lowercased() == b.lowercased() }
        return Double(wa.intersection(wb).count) / Double(min(wa.count, wb.count)) >= 0.6
    }

    private func schedule(_ found: [Candidate], from i: TypedInput, to: String) {
        let now = Date()
        let f = DateFormatter(); f.timeStyle = .short
        let d = DateFormatter(); d.dateFormat = "EEE"
        for c in found {
            guard c.confidence >= 0.5, let at = Self.adjusted(c.at, now: now) else { log("promise: skipped \(c.what) at \(c.at) (\(Int(c.confidence * 100))%)"); continue }
            let lead: TimeInterval = c.kind == "meeting" ? 300 : c.kind == "deadline" ? 900 : 0
            let fire = max(at.addingTimeInterval(-lead), now.addingTimeInterval(60))
            let memory = brain.memory
            if memory.data.reminders.contains(where: { Self.similar($0.text, c.what) && abs($0.fireAt.timeIntervalSince(fire)) < 2700 }) { log("promise: already set: \(c.what)"); continue }
            let context = "You told \(to) at \(f.string(from: now))" + (c.quote.isEmpty ? "" : ": “\(c.quote)”")
            memory.addReminder(c.what, at: fire, source: "message", context: context)
            let when = (Calendar.current.isDateInToday(fire) ? "" : d.string(from: fire) + " ") + f.string(from: fire)
            log("promise: \(c.what) at \(when) (\(c.kind), \(Int(c.confidence * 100))%) from a message to \(to)")
            let handle = c.what.split(separator: " ").prefix(3).joined(separator: " ")
            brain.say("From your message to \(to): I'll remind you to \(c.what) at \(when).\nSay “cancel reminder \(handle)” if that's wrong.", duration: 14)
        }
    }
}
