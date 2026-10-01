import Foundation

/// The two places the LLM touches the day map. Per activity (the everyday model): a sharper summary, the intent and
/// the purpose behind one stretch, from its readings and evidence. Per day (the deep model): the activities threaded
/// into goals, with a short narrative of what the day was about. Both reply in JSON, both get redacted input only,
/// and the structure (what the nodes are, what they link to) always comes from the readers, never from the model.
/// Which days are being threaded right now, readable from any thread (the dashboard's server asks).
final class ThinkState: @unchecked Sendable {
    private let lock = NSLock()
    private var days = Set<String>()
    func set(_ day: String, _ on: Bool) { lock.lock(); if on { days.insert(day) } else { days.remove(day) }; lock.unlock() }
    func isThinking(_ day: String) -> Bool { lock.lock(); defer { lock.unlock() }; return days.contains(day) }
}

@MainActor
final class DayMapThinker {
    unowned let brain: Brain
    nonisolated let state = ThinkState()
    private var queue: [(span: GoldfishSpan, typed: [String], context: [String])] = []
    private var enriching = false
    private var lastEnrich = Date.distantPast
    private(set) var thinkingDays: Set<String> = []
    private var thoughtAt: [String: Date] = [:]
    var log: (String) -> Void = { _ in }

    init(brain: Brain) { self.brain = brain }

    var available: Bool { brain.settings.data.goldfishLLM && brain.settings.data.llmProvider != "off" && (!brain.settings.data.llmAPIKey.isEmpty || brain.settings.data.llmProvider == "openai") }

    // MARK: one activity (the everyday model)

    /// Queue a closed activity for a better summary, intent and purpose. Activities under 45 s with no typed input are
    /// not worth a call; the rest go one at a time, at most one every 12 seconds.
    func enrich(_ span: GoldfishSpan, typed: [String], context: [String], store: GoldfishStore) {
        guard available else { return }
        let worth = span.end - span.start >= 45 || !typed.isEmpty || span.evidence.contains { $0.hasPrefix("prompt:") || $0.hasPrefix("$ ") }
        guard worth else { return }
        queue.append((span, typed, context))
        if queue.count > 20 { queue.removeFirst(queue.count - 20) }
        pump(store: store)
    }
    private func pump(store: GoldfishStore) {
        guard !enriching, !queue.isEmpty else { return }
        let wait = max(0, 12 - Date().timeIntervalSince(lastEnrich))
        enriching = true
        Task { [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            guard let self else { return }
            let job = queue.removeFirst()
            lastEnrich = Date()
            await enrichNow(job.span, typed: job.typed, context: job.context, store: store)
            enriching = false
            pump(store: store)
        }
    }
    private func enrichNow(_ span: GoldfishSpan, typed: [String], context: [String], store: GoldfishStore) async {
        var cfg = brain.llmConfig
        cfg.temperature = 0.2; cfg.maxTokens = 400
        let system = """
        You read one stretch of a person's computer activity and say what they were doing and why. You get the app, the window's \
        identity, a first-guess intent, the project if known, things seen (with their kinds), what was open on other screens, and evidence \
        lines (commands run, prompts typed, messages sent, searches, file names; already redacted). Reply with JSON only:
        {"summary": "...", "intent": "...", "goal": "...", "project": "...", "entities": [{"kind": "...", "name": "..."}], "people": ["..."]}
        summary: one line, at most 14 words, present participle, concrete ("Cloning example-org/example-repo and building it", \
        "Asking Claude to make the Warp tab focus land on the right session"). When the evidence is thin, describe only what is certain \
        ("In Arc on a GitHub page") rather than guessing. intent: exactly one of coding, debugging, building, reviewing, communicating, researching, \
        writing, planning, designing, ai_assist, browsing, admin, unknown. goal: at most 8 words, the purpose behind the stretch ("set up the example repo locally"), \
        or "" if unclear. project: the repo, product or codebase name if evident, else "". entities: only things the list missed that are clearly \
        present; kinds: person, channel, ticket, pr, repo, project, doc, search, topic. people: names of people talked to or read, as written. \
        Never include emails, phone numbers, keys or ids.
        """
        var user = "App: \(span.app)\nWindow: \(span.label)\nGuess: \(span.intentValue.label) (\(Int(span.confidence * 100))%)\nMinutes: \(Int(span.minutes.rounded()))\n"
        if !span.project.isEmpty { user += "Project: \(span.project)\n" }
        let ents = store.entityRows(from: span.start, to: span.end + 1).filter { $0.kind != .tool && $0.links.contains { $0.span == span.id } }.prefix(14)
        if !ents.isEmpty { user += "Seen: " + ents.map { "\($0.kind.rawValue): \($0.name)" }.joined(separator: "; ") + "\n" }
        if !context.isEmpty { user += "Also open on other displays: \(context.prefix(4).joined(separator: " | "))\n" }
        let ev = (span.evidence + typed.map { "typed: " + $0 }).filter { !DayMapParser.isChrome($0) }.prefix(14)
        if !ev.isEmpty { user += "Evidence:\n" + ev.map { "- " + String($0.prefix(220)) }.joined(separator: "\n") }
        guard let reply = try? await LLMClient().chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)]), let obj = DayMapThinker.json(reply) else { log("enrich \(span.id): no usable reply"); return }
        let summary = DayMapThinker.clean(((obj["summary"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        guard !summary.isEmpty else { return }
        let intent = Intent.parse((obj["intent"] as? String) ?? "")
        let goal = DayMapThinker.clean(((obj["goal"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        let project = ((obj["project"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        let tags = [goal.isEmpty ? "llm" : String(goal.prefix(60))]                      // tags mark an LLM-touched span; the first is the purpose
        store.updateSpan(span.id, summary: String(summary.prefix(140)), intent: intent?.rawValue, project: span.project.isEmpty && DayMapParser.looksLikeFolder(project) ? project : nil,
                         confidence: intent == nil ? nil : max(span.confidence, 0.85), tags: tags)
        for p in ((obj["people"] as? [String]) ?? []).map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ $0.count >= 2 && $0.count <= 40 && DayMapParser.looksLikePersonName($0) }).prefix(8) {
            store.link(span: span.id, entity: store.entityID(DayEntity(kind: .person, name: p, rel: "with", weight: 2)), weight: 2, rel: "with")
        }
        for e in ((obj["entities"] as? [[String: Any]]) ?? []).prefix(8) {
            guard let k = (e["kind"] as? String).flatMap({ NodeKind(rawValue: $0.lowercased()) }), let n = (e["name"] as? String)?.trimmingCharacters(in: .whitespaces), n.count >= 2, n.count <= 80,
                  [.person, .channel, .ticket, .pr, .repo, .project, .doc, .search, .topic].contains(k) else { continue }
            store.link(span: span.id, entity: store.entityID(DayEntity(kind: k, name: n, rel: k == .person || k == .channel ? "with" : "about", weight: 1)), weight: 1, rel: k == .person || k == .channel ? "with" : "about")
        }
        let v = GoldfishText.embed([summary, goal, project, span.label].joined(separator: " "))
        store.updateSpan(span.id, vector: v); store.setVector(span: span.id, v)
        log("enriched \(span.id): \(summary) [\(intent?.rawValue ?? "-")] goal=\(goal)")
    }

    // MARK: the day (the deep model)

    func isThinking(_ day: String) -> Bool { thinkingDays.contains(day) }

    /// Thread the day into goals when something changed since the last time (or when forced). Runs in the background;
    /// the dashboard shows the cached goals meanwhile and polls.
    func think(day: Date, store: GoldfishStore, force: Bool = false, completion: ((String) -> Void)? = nil) {
        let key = GoldfishReport.dayFormat.string(from: day)
        guard available else { completion?("no LLM configured"); return }
        guard !thinkingDays.contains(key) else { completion?("already thinking"); return }
        let (a, b) = GoldfishReport.dayBounds(day)
        let spans = store.spans(from: a, to: b)
        guard spans.count >= 2 else { completion?("too little to thread"); return }
        let sig = DayMapGraph.signature(spans)
        let meta = store.dayMeta(day: key)
        if !force {
            if let meta, meta.sig == sig { completion?("up to date"); return }
            if let t = thoughtAt[key], Date().timeIntervalSince(t) < 600 { completion?("thought recently"); return }
        }
        thinkingDays.insert(key); thoughtAt[key] = Date(); state.set(key, true)
        let ents = store.entityRows(from: a, to: b)
        let inputs = store.inputs(from: a, to: b)
        Task { [weak self] in
            guard let self else { return }
            let result = await thinkNow(day: key, spans: spans, entities: ents, inputs: inputs, store: store, sig: sig)
            thinkingDays.remove(key); state.set(key, false)
            log("think \(key): \(result)")
            completion?(result)
        }
    }
    private func thinkNow(day: String, spans: [GoldfishSpan], entities: [EntityRow], inputs: [(id: Int64, input: TypedInput, spanID: Int64)], store: GoldfishStore, sig: String) async -> String {
        var cfg = brain.llmConfig(deep: true)
        cfg.temperature = 0.3; cfg.maxTokens = max(cfg.maxTokens, 3000)
        let system = """
        You reconstruct a person's working day from activity records their desktop assistant collected: time ranges, the app, a guessed intent, \
        the project if known, a summary, what each activity was about (people, channels, tickets, pull requests, repos, files, pages, searches) and \
        short evidence (commands, prompts, messages, searches; already redacted). Thread the activities into goals: what the person was trying \
        to accomplish. Group only activities that genuinely serve one purpose (the same ticket, feature, conversation or investigation, even when \
        they are hours apart or in different apps); an activity that fits nowhere is its own goal. Name people only as they appear. Be concrete and \
        plain; no praise, no filler. Reply with JSON only:
        {"narrative": "2 to 4 sentences, second person, what the day was about and what was being tried, with specifics",
         "goals": [{"title": "at most 9 words, verb-first, the purpose", "intent": "one of coding, debugging, building, reviewing, communicating, researching, writing, planning, designing, ai_assist, browsing, admin, unknown",
                    "project": "" or the project name, "summary": "one or two sentences: what was done toward it and how far it got",
                    "activities": [ids], "steps": ["up to 6 short steps in order, each at most 10 words"], "people": ["…"]}]}
        Every activity id must appear in exactly one goal.
        """
        let ordered = spans.sorted { $0.start < $1.start }
        var shown = ordered
        var omitted = 0
        if shown.count > 70 { let keep = Set(shown.sorted { $0.minutes > $1.minutes }.prefix(70).map(\.id)); omitted = shown.count - 70; shown = shown.filter { keep.contains($0.id) } }
        let typedBySpan = Dictionary(grouping: inputs.filter { !DayMapParser.isChrome($0.input.text) }, by: \.spanID)
        var user = "Date: \(day)\nActivities (id, time, app | intent · project | what | about | evidence):\n"
        for sp in shown {
            let about = entities.filter { e in !e.kind.isContext && e.links.contains { $0.span == sp.id && $0.rel != "uses" } }.prefix(8).map { "\($0.kind.rawValue):\($0.name)" }
            var line = "#\(sp.id) \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.start)))–\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.end))) \(sp.app) | \(sp.intentValue.rawValue)\(sp.project.isEmpty ? "" : " · \(sp.project)") | \(sp.summary.isEmpty ? sp.label : sp.summary)"
            if !about.isEmpty { line += " | about: \(about.joined(separator: ", "))" }
            let ev = (sp.evidence + (typedBySpan[sp.id] ?? []).map { ($0.input.field == "copied" ? "copied: " : "typed: ") + $0.input.text }).filter { !DayMapParser.isChrome($0) }.prefix(5)
            if !ev.isEmpty { line += " | evidence: " + ev.map { String($0.replacingOccurrences(of: "\n", with: " ").prefix(140)) }.joined(separator: " ¶ ") }
            user += line + "\n"
        }
        if omitted > 0 { user += "(\(omitted) shorter activities omitted)\n" }
        guard let reply = try? await LLMClient().chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)]), let obj = DayMapThinker.json(reply) else { return "no usable reply" }
        let narrative = DayMapThinker.clean(((obj["narrative"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        var goals: [GoldfishGoal] = []
        var covered = Set<Int64>()
        let valid = Set(spans.map(\.id))
        for g in (obj["goals"] as? [[String: Any]]) ?? [] {
            let ids = ((g["activities"] as? [Any]) ?? []).compactMap { v -> Int64? in
                if let n = v as? NSNumber { return n.int64Value }
                if let s = v as? String { return Int64(s.trimmingCharacters(in: CharacterSet(charactersIn: "#a "))) }
                return nil
            }.filter { valid.contains($0) && !covered.contains($0) }
            guard !ids.isEmpty, let title = (g["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { continue }
            covered.formUnion(ids)
            goals.append(GoldfishGoal(id: 0, day: day, title: DayMapThinker.clean(String(title.prefix(90))), intent: Intent.parse((g["intent"] as? String) ?? "")?.rawValue ?? "unknown",
                                      project: String(((g["project"] as? String) ?? "").trimmingCharacters(in: .whitespaces).prefix(40)), summary: DayMapThinker.clean(String(((g["summary"] as? String) ?? "").prefix(400))),
                                      steps: ((g["steps"] as? [String]) ?? []).prefix(6).map { DayMapThinker.clean(String($0.prefix(120))) }, spanIDs: ids,
                                      people: ((g["people"] as? [String]) ?? []).filter { DayMapParser.looksLikePersonName($0) }.prefix(8).map { $0 }))
        }
        guard !goals.isEmpty else { return "no goals in reply" }
        // anything the model skipped keeps its heuristic thread
        let rest = spans.filter { !covered.contains($0.id) }
        if !rest.isEmpty { goals += DayMapGraph.heuristicGoals(rest, day: day, entities: entities) }
        store.replaceGoals(day: day, goals: goals, narrative: narrative, sig: sig, model: cfg.model)
        return "\(goals.count) goals from \(cfg.model)" + (rest.isEmpty ? "" : " (+\(rest.count) left as they were)")
    }

    /// Redacted like everything else, but @handles stay: people are what the map is for.
    nonisolated static func clean(_ s: String) -> String { PIIRedactor.scrub(s, keepHandles: true) }
    nonisolated static func json(_ reply: String) -> [String: Any]? {
        guard let a = reply.firstIndex(of: "{"), let b = reply.lastIndex(of: "}") else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(String(reply[a...b]).utf8))) as? [String: Any]
    }
}
