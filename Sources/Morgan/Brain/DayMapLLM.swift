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
    func enrich(_ span: GoldfishSpan, typed: [String], context: [String], store: GoldfishStore, force: Bool = false) {
        guard available else { return }
        let worth = force || span.end - span.start >= 45 || !typed.isEmpty || span.evidence.contains { $0.hasPrefix("prompt:") || $0.hasPrefix("$ ") }
        guard worth, !queue.contains(where: { $0.span.id == span.id }) else { return }
        queue.append((span, typed, context))
        if queue.count > 80 { queue.removeFirst(queue.count - 80) }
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
        {"summary": "...", "intent": "...", "goal": "...", "why": "...", "project": "...", "entities": [{"kind": "...", "name": "..."}], "people": ["..."],
         "actions": [{"entity": "a name exactly as it appears in Seen or the evidence", "action": "what was done to or with it, 2 to 7 words, verb first"}]}
        summary: one line, at most 14 words, present participle, concrete ("Cloning example-org/example-repo and building it", \
        "Asking Claude to make the Warp tab focus land on the right session"). When the evidence is thin, describe only what is certain \
        ("In Arc on a GitHub page") rather than guessing. intent: exactly one of coding, debugging, building, reviewing, communicating, researching, \
        writing, planning, designing, ai_assist, browsing, admin, unknown. goal: at most 8 words, the purpose behind the stretch ("set up the example repo locally"), \
        or "" if unclear. why: one plain sentence on the context: what prompted this, who asked for what, what it was in service of \
        ("Alpha asked whether the sample items were approved", "Checking that Morgan captures mentions before shipping the day map"); "" if the evidence does not say. project: the repo, product or codebase name if evident, else "". entities: only things the list missed that are clearly \
        present; kinds: person, channel, ticket, pr, repo, project, doc, search, topic. people: names of people talked to or read, as written. \
        actions: one entry per entity that was acted on (a person asked or told, a PR reviewed or merged, a ticket edited, a repo cloned, a doc read); \
        the map draws these as the lines between entities, so name the act, not the app ("asked about the sample item", "merged into example-repo", "read the review rules"). \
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
        let why = DayMapThinker.clean(((obj["why"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        let project = ((obj["project"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        let tags = [goal.isEmpty ? "llm" : String(goal.prefix(60))]                      // tags mark an LLM-touched span; the first is the purpose
        let actions: [(entity: String, action: String)] = (((obj["actions"] as? [[String: Any]]) ?? []).compactMap { a -> (entity: String, action: String)? in
            guard let e = (a["entity"] as? String)?.trimmingCharacters(in: .whitespaces), let act = (a["action"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), e.count >= 2, act.count >= 3 else { return nil }
            return (entity: String(e.prefix(80)), action: DayMapThinker.clean(String(act.prefix(90))))
        }).prefix(12).map { $0 }
        store.updateSpan(span.id, summary: String(summary.prefix(140)), intent: intent?.rawValue, project: span.project.isEmpty && DayMapParser.looksLikeFolder(project) ? project : nil,
                         confidence: intent == nil ? nil : max(span.confidence, 0.85), tags: tags, why: why.isEmpty ? nil : String(why.prefix(300)), actions: actions)
        for a in actions where span.action(on: a.entity) == nil {                           // an action names an entity the readers missed: link it
            let kind: NodeKind = DayMapParser.looksLikePersonName(a.entity) ? .person : DayMapParser.tickets(in: a.entity).first == a.entity ? .ticket : DayMapParser.repos(in: a.entity).first == a.entity ? .repo : .topic
            if kind != .topic { store.link(span: span.id, entity: store.entityID(DayEntity(kind: kind, name: a.entity, rel: kind == .person ? "with" : "about", weight: 1.5)), weight: 1.5, rel: kind == .person ? "with" : "about") }
        }
        for p in DayMapThinker.names(((obj["people"] as? [String]) ?? [])).prefix(8) {
            store.link(span: span.id, entity: store.entityID(DayEntity(kind: .person, name: p, rel: "with", weight: 2)), weight: 2, rel: "with")
        }
        for e in ((obj["entities"] as? [[String: Any]]) ?? []).prefix(8) {
            guard let k = (e["kind"] as? String).flatMap({ NodeKind(rawValue: $0.lowercased()) }), let n = (e["name"] as? String)?.trimmingCharacters(in: .whitespaces), n.count >= 2, n.count <= 80,
                  [.person, .channel, .ticket, .pr, .repo, .project, .doc, .search, .topic].contains(k) else { continue }
            if k == .person, !DayMapParser.looksLikePersonName(n) { continue }
            if k == .topic, n.split(separator: " ").count < 2 || DayMapParser.isChrome(n) { continue }                                   // "alph", "thet": fragments, not topics
            if k == .project, !DayMapParser.looksLikeFolder(n) { continue }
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
        cfg.temperature = 0.3; cfg.maxTokens = max(cfg.maxTokens, 9000)                 // a full day of goals with contexts is long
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
                    "activities": [ids], "steps": ["up to 6 short steps in order, each at most 10 words"],
                    "people": [{"name": "as written", "context": "one sentence: what you and this person were about and why (what they asked, what you told them)"}]}]}
        Every activity id must appear in exactly one goal. Aim for 5 to 12 goals: fold small related activities into the broader purpose they served \
        rather than making a goal per activity. Write each step as an action on a named entity ("asked Alpha about the sample item", "merged PR #12 into \
        example-repo", "edited ABC-100.yml"), because the map is drawn from entities and the actions between them. The context behind each goal and each person matters more than the list of apps: say what was \
        being asked or decided, not that a channel was open.
        """
        let ordered = spans.sorted { $0.start < $1.start }
        var shown = ordered
        var omitted = 0
        if shown.count > 90 { let keep = Set(shown.sorted { $0.minutes > $1.minutes }.prefix(90).map(\.id)); omitted = shown.count - 90; shown = shown.filter { keep.contains($0.id) } }
        let typedBySpan = Dictionary(grouping: inputs.filter { !DayMapParser.isChrome($0.input.text) }, by: \.spanID)
        var user = "Date: \(day)\nActivities (id, time, app | intent · project | what | about | evidence):\n"
        for sp in shown {
            let about = entities.filter { e in !e.kind.isContext && e.links.contains { $0.span == sp.id && $0.rel != "uses" } }.prefix(8).map { "\($0.kind.rawValue):\($0.name)" }
            var line = "#\(sp.id) \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.start)))–\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.end))) \(sp.app) | \(sp.intentValue.rawValue)\(sp.project.isEmpty ? "" : " · \(sp.project)") | \(sp.shown)"
            if !about.isEmpty { line += " | about: \(about.joined(separator: ", "))" }
            let ev = (sp.evidence + (typedBySpan[sp.id] ?? []).map { ($0.input.field == "copied" ? "copied: " : "typed: ") + $0.input.text }).filter { !DayMapParser.isChrome($0) }.prefix(4)
            if !ev.isEmpty { line += " | evidence: " + ev.map { String($0.replacingOccurrences(of: "\n", with: " ").prefix(110)) }.joined(separator: " ¶ ") }
            user += line + "\n"
        }
        if omitted > 0 { user += "(\(omitted) shorter activities omitted)\n" }
        let reply: String
        do { reply = try await LLMClient().chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)]) } catch { return "call failed: \(error.localizedDescription)" }
        guard let obj = DayMapThinker.json(reply) else { log("think reply not JSON (\(reply.count) chars): \(reply.prefix(160))…\(reply.suffix(80))"); return "no usable reply" }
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
            var names: [String] = []; var contexts: [String: String] = [:]
            for p in (g["people"] as? [Any]) ?? [] {
                if let str = p as? String { names += DayMapThinker.names([str]) }
                else if let o = p as? [String: Any], let raw = o["name"] as? String {
                    let split = DayMapThinker.names([raw])
                    names += split
                    if let c = (o["context"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { for nm in split { contexts[nm] = DayMapThinker.clean(String(c.prefix(240))) } }
                }
            }
            goals.append(GoldfishGoal(id: 0, day: day, title: DayMapThinker.clean(String(title.prefix(90))), intent: Intent.parse((g["intent"] as? String) ?? "")?.rawValue ?? "unknown",
                                      project: String(((g["project"] as? String) ?? "").trimmingCharacters(in: .whitespaces).prefix(40)), summary: DayMapThinker.clean(String(((g["summary"] as? String) ?? "").prefix(400))),
                                      steps: ((g["steps"] as? [String]) ?? []).prefix(6).map { DayMapThinker.clean(String($0.prefix(120))) }, spanIDs: ids,
                                      people: Array(names.prefix(8)), contexts: contexts))
        }
        guard !goals.isEmpty else { return "no goals in reply" }
        // anything the model skipped joins a goal that shares its project or subject; only the truly unrelated stand alone
        var rest: [GoldfishSpan] = []
        for sp in spans where !covered.contains(sp.id) {
            let subjects = Set(entities.filter { e in [.ticket, .pr, .repo, .project, .channel, .person].contains(e.kind) && e.links.contains { $0.span == sp.id && $0.rel != "mentions" } }.map(\.id))
            let scored = goals.indices.map { gi -> (Int, Int) in
                let members = goals[gi].spanIDs
                var score = 0
                if !sp.project.isEmpty, members.contains(where: { id in spans.first { $0.id == id }?.project == sp.project }) { score += 2 }
                let shared = entities.filter { e in subjects.contains(e.id) && e.links.contains { l in members.contains(l.span) } }.count
                score += shared
                return (gi, score)
            }
            if let best = scored.max(by: { $0.1 < $1.1 }), best.1 >= 2 { goals[best.0].spanIDs.append(sp.id) } else { rest.append(sp) }
        }
        if !rest.isEmpty { goals += DayMapGraph.heuristicGoals(rest, day: day, entities: entities) }
        store.replaceGoals(day: day, goals: goals, narrative: narrative, sig: sig, model: cfg.model)
        return "\(goals.count) goals from \(cfg.model)" + (rest.isEmpty ? "" : " (\(rest.count) activities stand alone)")
    }

    /// "Beta Two, Iota" or "Gamma and Delta" are two people; bots, apps and fragments are none.
    nonisolated static func names(_ raw: [String]) -> [String] {
        var out: [String] = []
        for r in raw {
            for part in r.replacingOccurrences(of: " and ", with: ",").replacingOccurrences(of: " & ", with: ",").replacingOccurrences(of: "/", with: ",").split(separator: ",") {
                let n = part.trimmingCharacters(in: CharacterSet(charactersIn: " @\"'()"))
                guard n.count >= 2, n.count <= 40, DayMapParser.looksLikePersonName(n) || (n.contains(".") && !n.contains(" ") && n.count >= 5), !out.contains(where: { DayMapParser.sameName($0, n) }) else { continue }
                out.append(n)
            }
        }
        return out
    }
    /// Redacted like everything else, but @handles stay: people are what the map is for.
    nonisolated static func clean(_ s: String) -> String { PIIRedactor.scrub(s, keepHandles: true) }
    // MARK: the agenda (the deep model, over everything recorded)

    private(set) var planning = false
    var isPlanning: Bool { planning }

    /// To-dos, standing goals and reminders inferred from the last two weeks of goals, activities and what you typed, plus what
    /// you told Morgan directly. Replaces the inferred agenda; your ticks and dismissals survive by title.
    func plan(store: GoldfishStore, memory: MemoryStore, force: Bool = false, completion: ((String) -> Void)? = nil) {
        guard available else { completion?("no LLM configured"); return }
        guard !planning else { completion?("already planning"); return }
        if !force, let at = store.agendaMeta("planned_at").flatMap(Double.init), Date().timeIntervalSince1970 - at < 1800 { completion?("planned recently"); return }
        planning = true
        let now = Date()
        let (_, end) = GoldfishReport.dayBounds(now)
        let fromKey = GoldfishReport.dayFormat.string(from: now.addingTimeInterval(-14 * 86400)), toKey = GoldfishReport.dayFormat.string(from: now)
        let goals = store.goals(from: fromKey, to: toKey)
        let spans = store.spans(from: end - 7 * 86400, to: end).filter { !$0.summary.isEmpty || !$0.why.isEmpty }.sorted { $0.minutes > $1.minutes }.prefix(50)
        let typed = store.inputs(from: end - 7 * 86400, to: end, limit: 400).filter { ["prompt", "copied"].contains($0.input.field) == false || $0.input.field == "prompt" }
            .filter { !DayMapParser.isChrome($0.input.text) && !DayMapParser.isInjected($0.input.text) && !DayMapParser.isShellNoise($0.input.text, app: $0.input.app) && $0.input.text.count >= 12 }.prefix(50)
        let existing = store.agenda(includeDismissed: true)
        let yours = memory.openTodos.map { "- to-do (you told Morgan): \($0.text)" } + memory.data.reminders.map { "- reminder (you set): \($0.text) at \(GoldfishReport.dayFormat.string(from: $0.fireAt)) \(GoldfishReport.clock.string(from: $0.fireAt))" }
        let f = DateFormatter(); f.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        var user = "Now: \(f.string(from: now)) (\(GoldfishReport.dayFormat.string(from: now)))\n\nGoals by day (id · day · title · summary · people: context):\n"
        for g in goals { user += "#g\(g.id) \(g.day) · \(g.title) · \(g.summary.prefix(220))" + (g.contexts.isEmpty ? "" : " · " + g.contexts.map { "\($0.key): \($0.value.prefix(120))" }.joined(separator: "; ")) + "\n" }
        user += "\nActivities (id · when · summary · why):\n"
        for sp in spans { user += "#a\(sp.id) \(GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: sp.start))) \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.start))) · \(sp.summary.prefix(140))\(sp.why.isEmpty ? "" : " · why: \(sp.why.prefix(140))")\n" }
        user += "\nWhat you typed or copied (day · app · field · text):\n"
        for t in typed { user += "\(GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: t.input.ts))) · \(t.input.app) · \(t.input.field) · \(t.input.text.replacingOccurrences(of: "\n", with: " ").prefix(200))\n" }
        if !yours.isEmpty { user += "\nTold to Morgan directly:\n" + yours.joined(separator: "\n") + "\n" }
        if !existing.isEmpty { user += "\nThe agenda as it stands (keep titles stable when the item is the same; mark done when the evidence says so):\n" + existing.map { "- \($0.kind): \($0.title) [\($0.done ? "done" : $0.status)]" }.joined(separator: "\n") + "\n" }
        let system = """
        You keep a person's working agenda from records their desktop assistant collected: the goals it threaded each day, activity summaries with the \
        reason behind them, and what the person typed (messages, prompts, searches). Infer three lists and reply with JSON only:
        {"todos": [{"title": "verb-first, at most 12 words", "entity": "the person, ticket, PR, repo or project it is about, as written", "detail": "what it needs and why, one short sentence", "due": "YYYY-MM-DD or \"\"", "status": "open | stale | done", "source": "goal:12,activity:34 or typed"}],
         "reminders": [{"title": "what, at most 10 words", "entity": "who or what it concerns", "when": "YYYY-MM-DDTHH:MM, or YYYY-MM-DD, or \"\"", "detail": "why it matters, one short sentence", "source": "goal:12 or typed"}],
         "goals": [{"title": "the standing goal, at most 9 words", "entity": "the project, ticket or person at its centre", "summary": "where it stands, one sentence", "status": "active | blocked | paused | done", "since": "YYYY-MM-DD", "next": "the next concrete step, as an action on an entity, at most 12 words", "source": "goal:12,goal:40"}]}
        Keep every sentence short; the whole reply must stay compact.
        To-dos are concrete open actions with evidence: something the person said they would do or send, an approval or reply they are waiting on, a PR to \
        merge or review, a ticket mid-way, a question they asked and never resolved. Mark one "done" only when later evidence shows it finished; "stale" when \
        nothing touched it for days. At most 12. Goals are the standing threads across days: fold the daily goals into 4 to 8 ongoing ones, with their state and \
        the next step. Reminders are time-bound: dates and times mentioned, deploy or release days (a branch like release/09oct2026 names a date), meetings, \
        deadlines, "tomorrow" or weekday mentions resolved against today's date. Never invent people, tickets or dates; use names exactly as written; skip anything \
        the records do not support. Items the person told Morgan directly are already tracked: do not repeat them.
        """
        Task { [weak self] in
            guard let self else { return }
            var cfg = brain.llmConfig(deep: true)
            cfg.temperature = 0.2; cfg.maxTokens = max(cfg.maxTokens, 16000)                 // the model's own reasoning counts against this
            let reply: String
            do { reply = try await LLMClient().chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)]) } catch { planning = false; log("plan: call failed: \(error.localizedDescription)"); completion?("call failed: \(error.localizedDescription)"); return }
            log("plan: reply \(reply.count) chars (stop \(LLMClient.lastStop), budget \(LLMClient.lastMaxTokens)), input \(user.count) chars")
            try? Data(reply.utf8).write(to: Settings.dir.appendingPathComponent("plan-last.txt"))     // the raw reply, for when the agenda looks wrong
            var parsed = DayMapThinker.parsePlan(reply, today: GoldfishReport.dayFormat.string(from: now))
            if parsed == nil, LLMClient.lastStop == "max_tokens" {                                    // ran out of room: ask again, tighter
                let short = String(user.prefix(12000))
                if let again = try? await LLMClient().chat(config: cfg, system: system + "\nBe brief: at most 8 to-dos, 5 goals, 6 reminders, one short sentence each.", turns: [ChatTurn(role: "user", content: short)]) {
                    log("plan: retry \(again.count) chars (stop \(LLMClient.lastStop))")
                    parsed = DayMapThinker.parsePlan(again, today: GoldfishReport.dayFormat.string(from: now))
                }
            }
            guard let items = parsed else { planning = false; log("plan: reply not usable: \(reply.prefix(300).replacingOccurrences(of: "\n", with: " "))"); completion?("no usable reply"); return }
            store.replaceAgenda(items)
            store.setAgendaMeta("planned_at", String(Date().timeIntervalSince1970)); store.setAgendaMeta("model", cfg.model)
            planning = false
            log("plan: \(items.filter { $0.kind == "todo" }.count) to-dos, \(items.filter { $0.kind == "goal" }.count) goals, \(items.filter { $0.kind == "reminder" }.count) reminders from \(cfg.model)")
            completion?("\(items.count) items from \(cfg.model)")
        }
    }
    /// The plan reply as agenda items; nil when the reply has no usable JSON.
    nonisolated static func parsePlan(_ reply: String, today: String) -> [AgendaItem]? {
        guard let obj = json(reply) else { return nil }
        var out: [AgendaItem] = []
        let dayF = DateFormatter(); dayF.dateFormat = "yyyy-MM-dd"; dayF.timeZone = .current
        let dtF = DateFormatter(); dtF.dateFormat = "yyyy-MM-dd'T'HH:mm"; dtF.timeZone = .current
        func when(_ s: String?) -> Double { guard let s, !s.isEmpty else { return 0 }; return (dtF.date(from: String(s.prefix(16))) ?? dayF.date(from: String(s.prefix(10)))).map { $0.timeIntervalSince1970 } ?? 0 }
        func str(_ d: [String: Any], _ k: String) -> String { ((d[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        for t in (obj["todos"] as? [[String: Any]]) ?? [] {
            let title = clean(str(t, "title")); guard !title.isEmpty else { continue }
            let status = ["open", "stale", "done"].contains(str(t, "status")) ? str(t, "status") : "open"
            out.append(AgendaItem(id: 0, kind: "todo", title: String(title.prefix(120)), detail: clean(String(str(t, "detail").prefix(300))), status: status, due: when(str(t, "due")), source: str(t, "source"), since: today, entity: String(str(t, "entity").prefix(80)), done: status == "done", dismissed: false, updated: 0))
        }
        for g in (obj["goals"] as? [[String: Any]]) ?? [] {
            let title = clean(str(g, "title")); guard !title.isEmpty else { continue }
            let status = ["active", "blocked", "paused", "done"].contains(str(g, "status")) ? str(g, "status") : "active"
            let next = clean(str(g, "next"))
            out.append(AgendaItem(id: 0, kind: "goal", title: String(title.prefix(120)), detail: clean(String(str(g, "summary").prefix(400))) + (next.isEmpty ? "" : "\nNext: " + next), status: status, due: 0, source: str(g, "source"),
                                  since: str(g, "since").isEmpty ? today : String(str(g, "since").prefix(10)), entity: String(str(g, "entity").prefix(80)), done: status == "done", dismissed: false, updated: 0))
        }
        for r in (obj["reminders"] as? [[String: Any]]) ?? [] {
            let title = clean(str(r, "title")); guard !title.isEmpty else { continue }
            out.append(AgendaItem(id: 0, kind: "reminder", title: String(title.prefix(120)), detail: clean(String(str(r, "detail").prefix(300))), status: "pending", due: when(str(r, "when")), source: str(r, "source"), since: today, entity: String(str(r, "entity").prefix(80)), done: false, dismissed: false, updated: 0))
        }
        return out.isEmpty && obj["todos"] == nil && obj["goals"] == nil ? nil : out
    }

    nonisolated static func json(_ reply: String) -> [String: Any]? {
        guard let a = reply.firstIndex(of: "{"), let b = reply.lastIndex(of: "}") else { return nil }
        if let obj = (try? JSONSerialization.jsonObject(with: Data(String(reply[a...b]).utf8))) as? [String: Any] { return obj }
        return repairedJSON(String(reply[a...]))
    }
    /// A reply cut off mid-way: drop the unfinished trailing object and close whatever is still open.
    nonisolated static func repairedJSON(_ text: String) -> [String: Any]? {
        var s = text
        for _ in 0..<40 {
            guard let cut = s.lastIndex(of: "}") else { return nil }
            s = String(s[...cut])
            // close the structures that are still open, from the inside out
            var depth: [Character] = []; var inString = false; var escaped = false
            for ch in s {
                if escaped { escaped = false; continue }
                if ch == "\\" { escaped = true; continue }
                if ch == "\"" { inString.toggle(); continue }
                guard !inString else { continue }
                if ch == "{" || ch == "[" { depth.append(ch) } else if ch == "}" || ch == "]" { if !depth.isEmpty { depth.removeLast() } }
            }
            let closing = String(depth.reversed().map { $0 == "{" ? "}" : "]" })
            if let obj = (try? JSONSerialization.jsonObject(with: Data((s + closing).utf8))) as? [String: Any] { return obj }
            s = String(s.dropLast())                                              // that object was incomplete too; step back past it
        }
        return nil
    }
}
