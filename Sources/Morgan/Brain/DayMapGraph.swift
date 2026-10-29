import Foundation

/// The day as a graph: goals → activities → the things they touched, with relations that mean something and no hubs.
/// Built fresh from the store on every request (cheap: a day is a few hundred rows). Also renders the text report for
/// the bubble and the `morgan_day` tool, the spoken line, and the formation for MORGAN's own dots.
struct DayMapGraph {
    struct Node: Identifiable {
        var id: String                 // "a12" activity, "g3" goal, "e45" entity
        var kind: NodeKind
        var name: String
        var label: String              // what to print
        var minutes: Double
        var first: Double              // first seen (unix)
        var last: Double
        var intent: String             // activities and goals
        var project: String
        var meta: [String: String]
        var hub: Bool                  // touches most of the day: drawn at the edge, never used for layout
        var ref: Int64                 // span id / goal id / entity id
        var summary: String
        var evidence: [String]
        var apps: [String]
        var confidence: Double
        var why: String = ""           // the context: the purpose behind an activity or goal; for a person, what you and they were about
    }
    struct Edge { var s: String; var t: String; var rel: String; var w: Double }
    /// An edge of the map: the actions that joined two entities. `spans` are the activities, newest last.
    struct ActionEdge: Identifiable {
        var a: String; var b: String                 // entity node ids, a < b
        var spans: [Int64]
        var minutes: Double
        var last: Double
        var label: String                            // the action that best names the connection
        var id: String { a + "|" + b }
    }
    /// One action on an entity: what was done, when, in which activity, with whom else.
    struct ActionOn: Identifiable {
        var span: GoldfishSpan
        var action: String                           // "asked about the sample item" or the activity's summary
        var others: [Node]                           // the other entities that action touched
        var id: Int64 { span.id }
    }

    var date: String
    var nodes: [Node]
    var edges: [Edge]
    var goals: [GoldfishGoal]
    var spans: [GoldfishSpan]
    var inputs: [(id: Int64, input: TypedInput, spanID: Int64)]
    var narrative: String
    var sampleCount: Int
    var intents: [(intent: Intent, minutes: Double)]
    var actionEdges: [ActionEdge] = []
    var thinking: Bool = false

    // MARK: build

    static func build(day: Date, spans: [GoldfishSpan], entities: [EntityRow], links: (links: [(a: Int64, b: Int64, rel: String, weight: Double)], extra: [EntityRow]),
                      inputs: [(id: Int64, input: TypedInput, spanID: Int64)], goals: [GoldfishGoal], narrative: String, sampleCount: Int, label: String? = nil) -> DayMapGraph {
        var nodes: [Node] = []
        var edges: [Edge] = []
        let byID = Dictionary(uniqueKeysWithValues: spans.map { ($0.id, $0) })
        let totalMinutes = max(1, spans.reduce(0) { $0 + $1.minutes })

        // goals
        var spanGoal: [Int64: Int64] = [:]
        for g in goals {
            let mine = g.spanIDs.compactMap { byID[$0] }
            guard !mine.isEmpty else { continue }
            for id in g.spanIDs { spanGoal[id] = g.id }
            nodes.append(Node(id: "g\(g.id)", kind: .goal, name: g.title, label: g.title, minutes: mine.reduce(0) { $0 + $1.minutes }, first: mine.map(\.start).min()!, last: mine.map(\.end).max()!,
                              intent: g.intent, project: g.project, meta: [:], hub: false, ref: g.id, summary: g.summary, evidence: g.steps, apps: Array(Set(mine.map(\.app))).sorted(), confidence: 1, why: g.summary))
        }
        // activities
        for sp in spans {
            let purpose = sp.tags.first.flatMap { $0 == "llm" ? nil : $0 } ?? ""
            let why = sp.why.isEmpty ? (spanGoal[sp.id].flatMap { gid in goals.first { $0.id == gid } }?.summary ?? purpose) : sp.why
            nodes.append(Node(id: "a\(sp.id)", kind: .activity, name: sp.label, label: sp.shown, minutes: sp.minutes, first: sp.start, last: sp.end, intent: sp.intent, project: sp.project,
                              meta: ["app": sp.app, "title": sp.title, "purpose": purpose], hub: false, ref: sp.id, summary: sp.summary, evidence: sp.evidence, apps: [sp.app], confidence: sp.confidence, why: why))
            if let g = spanGoal[sp.id] { edges.append(Edge(s: "a\(sp.id)", t: "g\(g)", rel: "part_of", w: 1)) }
        }
        // entities: linked to the activities that touched them, with the relation; context kinds and anything that
        // touches most of the day become hubs (drawn at the edge)
        let spanIDs = Set(spans.map(\.id))
        for e in entities {
            let mine = e.links.filter { spanIDs.contains($0.span) }
            guard !mine.isEmpty else { continue }
            let mins = mine.reduce(0.0) { $0 + (byID[$1.span]?.minutes ?? 0) }
            let share = Double(mine.count) / Double(max(1, spans.count))
            let hub = e.kind.isContext || (share > 0.6 && spans.count >= 5 && [.project, .topic].contains(e.kind))
            let first = mine.compactMap { byID[$0.span]?.start }.min() ?? 0, last = mine.compactMap { byID[$0.span]?.end }.max() ?? 0
            var meta = e.meta
            var why = ""
            if e.kind == .person {
                meta["channels"] = links.links.filter { $0.a == e.id && $0.rel == "in" }.compactMap { l in (entities + links.extra).first { $0.id == l.b }?.name }.joined(separator: ", ")
                // what you and they were about, from every goal that names them
                why = goals.compactMap { g in g.contexts.first { DayMapParser.sameName($0.key, e.name) }?.value }.joined(separator: " ")
            }
            nodes.append(Node(id: "e\(e.id)", kind: e.kind, name: e.name, label: e.name, minutes: mins, first: first, last: last, intent: "", project: "", meta: meta, hub: hub, ref: e.id, summary: "", evidence: [],
                              apps: Array(Set(mine.compactMap { byID[$0.span]?.app })).sorted(), confidence: 1, why: why))
            for l in mine {
                // "mentions" is weaker than "about"; tools are faint
                let w = l.rel == "mentions" ? 0.4 : l.rel == "uses" ? 0.3 : l.rel == "context" ? 0.2 : min(2, l.weight)
                edges.append(Edge(s: "a\(l.span)", t: "e\(e.id)", rel: l.rel, w: w))
            }
        }
        let present = Set(nodes.map(\.id))
        for x in links.extra where !present.contains("e\(x.id)") {
            nodes.append(Node(id: "e\(x.id)", kind: x.kind, name: x.name, label: x.name, minutes: 0, first: 0, last: 0, intent: "", project: "", meta: x.meta, hub: x.kind.isContext, ref: x.id, summary: "", evidence: [], apps: [], confidence: 1))
        }
        let all = Set(nodes.map(\.id))
        for l in links.links where all.contains("e\(l.a)") && all.contains("e\(l.b)") { edges.append(Edge(s: "e\(l.a)", t: "e\(l.b)", rel: l.rel, w: 0.6)) }
        // workflow: consecutive activities that share a goal, a project or a subject are steps of one thing
        let ordered = spans.sorted { $0.start < $1.start }
        let subjects: [Int64: Set<Int64>] = Dictionary(uniqueKeysWithValues: spans.map { sp in (sp.id, Set(entities.filter { e in !e.kind.isContext && e.links.contains { $0.span == sp.id && $0.rel != "mentions" } }.map(\.id))) })
        for (a, b) in zip(ordered, ordered.dropFirst()) where b.start - a.end < 900 {
            let sameGoal = spanGoal[a.id] != nil && spanGoal[a.id] == spanGoal[b.id]
            let sameProject = !a.project.isEmpty && a.project == b.project
            let shared = !subjects[a.id, default: []].intersection(subjects[b.id, default: []]).isEmpty
            if sameGoal || sameProject || shared { edges.append(Edge(s: "a\(a.id)", t: "a\(b.id)", rel: "next", w: sameGoal ? 1 : 0.6)) }
        }
        // copied in one place, typed in another: a hand-off between activities
        let copies = inputs.filter { $0.input.field == "copied" && $0.input.text.count >= 12 }
        for c in copies {
            for t in inputs where t.input.field != "copied" && t.input.ts > c.input.ts && t.input.ts - c.input.ts < 1800 && t.spanID != c.spanID && t.input.text.contains(c.input.text.prefix(40)) {
                if spanIDs.contains(c.spanID), spanIDs.contains(t.spanID) { edges.append(Edge(s: "a\(c.spanID)", t: "a\(t.spanID)", rel: "pasted_into", w: 1)) }
            }
        }
        var intentMins: [Intent: Double] = [:]
        for sp in spans { intentMins[sp.intentValue, default: 0] += sp.minutes }
        _ = totalMinutes
        // the map's edges: every activity joins the entities it touched; an entity touched alone joins the activity's project or tool
        var pairs: [String: ActionEdge] = [:]
        let nodeByID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for sp in spans {
            let touched = entities.filter { e in e.links.contains { $0.span == sp.id && $0.rel != "uses" && $0.rel != "context" } }.map { "e\($0.id)" }
            var subjects = touched.filter { nodeByID[$0].map { !$0.kind.isContext } ?? false }
            if subjects.count == 1, let partner = (entities.first { e in e.kind == .tool && e.links.contains { $0.span == sp.id } }).map({ "e\($0.id)" }) { subjects.append(partner) }
            guard subjects.count >= 2 else { continue }
            let sorted = Array(Set(subjects)).sorted()
            for i in 0..<sorted.count { for j in (i + 1)..<sorted.count {
                let key = sorted[i] + "|" + sorted[j]
                var e = pairs[key] ?? ActionEdge(a: sorted[i], b: sorted[j], spans: [], minutes: 0, last: 0, label: "")
                e.spans.append(sp.id); e.minutes += sp.minutes; e.last = max(e.last, sp.end)
                pairs[key] = e
            } }
        }
        for (k, var e) in pairs {
            let best = e.spans.compactMap { byID[$0] }.max { $0.minutes < $1.minutes }
            e.label = best.map { sp in sp.action(on: nodeByID[e.a]?.name ?? "") ?? sp.action(on: nodeByID[e.b]?.name ?? "") ?? (sp.shown) } ?? ""
            e.spans.sort { (byID[$0]?.start ?? 0) < (byID[$1]?.start ?? 0) }
            pairs[k] = e
        }
        var g = DayMapGraph(date: label ?? GoldfishReport.dayFormat.string(from: day), nodes: nodes, edges: dedupe(edges), goals: goals, spans: spans, inputs: inputs, narrative: narrative, sampleCount: sampleCount,
                            intents: intentMins.map { (intent: $0.key, minutes: $0.value) }.sorted { $0.minutes > $1.minutes })
        g.actionEdges = pairs.values.sorted { $0.minutes > $1.minutes }
        return g
    }
    private static func dedupe(_ edges: [Edge]) -> [Edge] {
        var seen = Set<String>(); var out: [Edge] = []
        for e in edges { let k = "\(e.s)|\(e.t)|\(e.rel)"; if !seen.contains(k) { seen.insert(k); out.append(e) } }
        return out
    }

    /// Goals without the LLM: activities sharing a project, a ticket/PR/repo, or a channel/person thread together;
    /// the rest stand alone. Titles are templated.
    static func heuristicGoals(_ spans: [GoldfishSpan], day: String, entities: [EntityRow] = []) -> [GoldfishGoal] {
        var groups: [(key: String, title: String, intent: String, project: String, ids: [Int64])] = []
        func keyFor(_ sp: GoldfishSpan) -> (String, String) {
            let subj = entities.filter { e in [.ticket, .pr, .repo].contains(e.kind) && e.links.contains { $0.span == sp.id && $0.rel == "about" } }.sorted { $0.kind == .ticket && $1.kind != .ticket }.first
            if let subj { return ("subject:\(subj.kind.rawValue):\(subj.name.lowercased())", "\(subj.kind == .pr ? "Reviewing" : "Working on") \(subj.name)" + (sp.project.isEmpty ? "" : " in \(sp.project)")) }
            if !sp.project.isEmpty { return ("project:\(sp.project.lowercased())", "Working in \(sp.project)") }
            let who = entities.filter { e in [.channel, .person].contains(e.kind) && e.links.contains { $0.span == sp.id && $0.rel == "with" } }.first
            if let who { return ("with:\(who.kind.rawValue):\(who.name.lowercased())", "Talking \(who.kind == .channel ? "in" : "with") \(who.name)") }
            return ("solo:\(sp.cleanTitle)", sp.label)
        }
        for sp in spans.sorted(by: { $0.start < $1.start }) {
            let (k, title) = keyFor(sp)
            if let i = groups.firstIndex(where: { $0.key == k }) { groups[i].ids.append(sp.id) }
            else { groups.append((k, title, sp.intent, sp.project, [sp.id])) }
        }
        let byID = Dictionary(uniqueKeysWithValues: spans.map { ($0.id, $0) })
        let dayHash = Int64(day.filter(\.isNumber).suffix(6)) ?? 0
        return groups.enumerated().map { i, g in
            var mins: [String: Double] = [:]
            for id in g.ids { if let sp = byID[id] { mins[sp.intent, default: 0] += sp.minutes } }
            let intent = mins.max { $0.value < $1.value }?.key ?? g.intent
            let steps = g.ids.prefix(8).compactMap { byID[$0] }.map { "\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: $0.start))) \($0.shown)" }
            return GoldfishGoal(id: -(dayHash * 1000 + Int64(i + 1)), day: day, title: g.title, intent: intent, project: g.project, summary: "", steps: steps, spanIDs: g.ids, people: [])
        }
    }

    /// A short fingerprint of the day's activities, so the LLM runs again only when something changed.
    static func signature(_ spans: [GoldfishSpan]) -> String {
        let ids = spans.map { "\($0.id):\(Int($0.minutes))" }.joined(separator: ",")
        var h: UInt64 = 1469598103934665603
        for b in ids.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(h, radix: 36) + "-\(spans.count)"
    }

    // MARK: what happened to an entity

    /// The actions on one entity in this graph, oldest first: the activity, the action the models named (or its summary), and the other entities involved.
    func actions(on id: String) -> [ActionOn] {
        guard let me = nodes.first(where: { $0.id == id }), me.kind != .activity, me.kind != .goal else { return [] }
        let mine = Set(edges.filter { $0.t == id && $0.s.hasPrefix("a") && $0.rel != "uses" && $0.rel != "context" }.map { $0.s })
        let nodeByID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return spans.filter { mine.contains("a\($0.id)") }.sorted { $0.start < $1.start }.map { sp in
            let others = edges.filter { $0.s == "a\(sp.id)" && $0.t != id && $0.t.hasPrefix("e") && $0.rel != "uses" && $0.rel != "context" }.compactMap { nodeByID[$0.t] }.filter { !$0.kind.isContext }
            return ActionOn(span: sp, action: sp.action(on: me.name) ?? (sp.shown), others: others)
        }
    }
    /// Entities by how much was done with them, context kinds last.
    var entitiesByActivity: [Node] {
        nodes.filter { $0.kind != .activity && $0.kind != .goal && !$0.kind.isContext && $0.minutes > 0 }.sorted { a, b in
            let ca = edges.filter { $0.t == a.id && $0.s.hasPrefix("a") }.count, cb = edges.filter { $0.t == b.id && $0.s.hasPrefix("a") }.count
            return ca != cb ? ca > cb : a.minutes > b.minutes
        }
    }
    // MARK: the map's cast

    /// The map's default cast: the people you dealt with and the tools you worked in, joined by what you did with whom and
    /// where. Tickets, pages, files and topics are the detail behind the Everything switch, not the shape of the day.
    /// A person is one node across spellings, a tool one across names.
    func majors() -> (nodes: [Node], edges: [ActionEdge]) {
        var kept: [Node] = []
        var alias: [String: String] = [:]
        func keep(_ n: Node, twin: (Node) -> Bool) {
            if let i = kept.firstIndex(where: twin) { alias[n.id] = kept[i].id; kept[i].minutes += n.minutes; kept[i].last = max(kept[i].last, n.last); kept[i].apps = Array(Set(kept[i].apps + n.apps)).sorted() }
            else { kept.append(n); alias[n.id] = n.id }
        }
        for p in nodes.filter({ $0.kind == .person && DayMapParser.looksLikePersonName($0.name) }).sorted(by: { $0.minutes > $1.minutes }) { keep(p) { $0.kind == .person && DayMapParser.sameName($0.name, p.name) } }
        for t in nodes.filter({ $0.kind == .tool }).sorted(by: { $0.minutes > $1.minutes }) {
            var t = t; t.hub = false
            keep(t) { $0.kind == .tool && DayMapGraph.toolKey($0.name) == DayMapGraph.toolKey(t.name) }
        }
        let cast = kept.filter { $0.minutes > 0 }
        return (cast, castEdges(alias: alias, cast: Set(cast.map(\.id))) { x, y in !(x.kind == .tool && y.kind == .tool) })
    }
    /// Everything acted on, tools included, with near-duplicate things folded into one node: a page titled with a ticket's
    /// key into that ticket, "Example page: second…" into "Example page", a person across spellings.
    func everything() -> (nodes: [Node], edges: [ActionEdge]) {
        var kept: [Node] = []
        var alias: [String: String] = [:]
        for n in nodes.filter({ $0.kind != .activity && $0.kind != .goal }).sorted(by: { $0.minutes > $1.minutes }) {
            var n = n; if n.kind == .tool { n.hub = false }
            let key = DayMapGraph.foldKey(n.name), family = DayMapGraph.family(n.kind)
            let twin = kept.firstIndex { k in
                if k.kind == .person || n.kind == .person { return k.kind == .person && n.kind == .person && DayMapParser.sameName(k.name, n.name) }
                if k.kind == .tool || n.kind == .tool { return k.kind == .tool && n.kind == .tool && DayMapGraph.toolKey(k.name) == DayMapGraph.toolKey(n.name) }
                if family == "ticket", let t = DayMapParser.tickets(in: k.name).first, t.lowercased() == n.name.lowercased() { return true }
                if k.kind != .person, let t = DayMapParser.tickets(in: n.name).first, t.lowercased() == k.name.lowercased() { return true }   // a page titled with the ticket's key
                guard DayMapGraph.family(k.kind) == family else { return false }
                let kk = DayMapGraph.foldKey(k.name)
                if kk == key { return true }
                let short = kk.count < key.count ? kk : key, long = kk.count < key.count ? key : kk
                return short.count >= 6 && long.hasPrefix(short)                                       // "example page" / "example page second sample title"
            }
            if let i = twin { alias[n.id] = kept[i].id; kept[i].minutes += n.minutes; kept[i].last = max(kept[i].last, n.last); kept[i].apps = Array(Set(kept[i].apps + n.apps)).sorted() }
            else { kept.append(n); alias[n.id] = n.id }
        }
        return (kept, castEdges(alias: alias, cast: Set(kept.map(\.id))) { x, y in !(x.kind.isContext && y.kind.isContext) })
    }
    /// One edge per pair of the cast, from the activities that touched both; labelled with the action on the person end, else the activity.
    private func castEdges(alias: [String: String], cast: Set<String>, pairing: (Node, Node) -> Bool) -> [ActionEdge] {
        let byID = Dictionary(spans.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let nodeByID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var touched: [Int64: Set<String>] = [:]
        for e in edges where e.s.hasPrefix("a") && e.t.hasPrefix("e") && e.rel != "context" {
            guard let sid = Int64(e.s.dropFirst()), let id = alias[e.t], cast.contains(id) else { continue }
            touched[sid, default: []].insert(id)
        }
        var pairs: [String: ActionEdge] = [:]
        for sp in spans {
            let ids = (touched[sp.id] ?? []).sorted()
            guard ids.count >= 2 else { continue }
            for i in 0..<ids.count { for j in (i + 1)..<ids.count {
                guard let x = nodeByID[ids[i]], let y = nodeByID[ids[j]], pairing(x, y) else { continue }
                let key = ids[i] + "|" + ids[j]
                var e = pairs[key] ?? ActionEdge(a: ids[i], b: ids[j], spans: [], minutes: 0, last: 0, label: "")
                e.spans.append(sp.id); e.minutes += sp.minutes; e.last = max(e.last, sp.end)
                pairs[key] = e
            } }
        }
        return pairs.values.map { e in
            var e = e
            let best = e.spans.compactMap { byID[$0] }.max { $0.minutes < $1.minutes }
            let ends = [e.a, e.b].compactMap { nodeByID[$0] }.sorted { ($0.kind == .person ? 0 : 1) < ($1.kind == .person ? 0 : 1) }
            e.label = best.map { sp in ends.lazy.compactMap { sp.action(on: $0.name) }.first ?? sp.shown } ?? ""
            e.spans.sort { (byID[$0]?.start ?? 0) < (byID[$1]?.start ?? 0) }
            return e
        }.sorted { $0.id < $1.id }
    }
    static func foldKey(_ s: String) -> String { s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ") }
    static func toolKey(_ s: String) -> String { let l = s.lowercased().trimmingCharacters(in: .whitespaces); return l == "code" || l.contains("visual studio code") ? "vs code" : l.contains("chrome") ? "chrome" : l }
    static func family(_ k: NodeKind) -> String {
        switch k {
        case .ticket, .pr: return "ticket"
        case .page, .doc, .file: return "doc"
        case .project, .repo, .topic: return "project"
        case .search, .site: return "web"
        case .channel, .org: return "channel"
        default: return k.rawValue
        }
    }
    func actionCount(_ id: String) -> Int { edges.filter { $0.t == id && $0.s.hasPrefix("a") && $0.rel != "uses" && $0.rel != "context" }.count }

    // MARK: outputs

    func json() -> Data {
        func n(_ x: Node) -> [String: Any] {
            var d: [String: Any] = ["id": x.id, "kind": x.kind.rawValue, "name": x.name, "label": x.label, "minutes": (x.minutes * 10).rounded() / 10, "first": x.first, "last": x.last, "hub": x.hub, "ref": x.ref, "apps": x.apps]
            if !x.intent.isEmpty { d["intent"] = x.intent }
            if !x.project.isEmpty { d["project"] = x.project }
            if !x.meta.isEmpty { d["meta"] = x.meta }
            if !x.summary.isEmpty { d["summary"] = x.summary }
            if !x.why.isEmpty { d["why"] = x.why }
            if !x.evidence.isEmpty { d["evidence"] = x.evidence }
            if x.kind == .activity { d["confidence"] = (x.confidence * 100).rounded() / 100 }
            return d
        }
        var apps: [String: Double] = [:]
        for s in spans { apps[s.app, default: 0] += s.minutes }
        let obj: [String: Any] = [
            "date": date,
            "screenRecording": ScreenContext.hasCapturePermission(),
            "accessibility": TypingWatcher.trusted,
            "activeMinutes": Int(spans.reduce(0) { $0 + $1.minutes }),
            "samples": sampleCount,
            "thinking": thinking,
            "narrative": narrative,
            "intents": intents.map { ["intent": $0.intent.rawValue, "label": $0.intent.label, "minutes": Int($0.minutes.rounded())] },
            "apps": apps.sorted { $0.value > $1.value }.map { ["name": $0.key, "minutes": Int($0.value)] },
            "goals": goals.map { ["id": "g\($0.id)", "title": $0.title, "intent": $0.intent, "project": $0.project, "summary": $0.summary, "steps": $0.steps, "spans": $0.spanIDs.map { "a\($0)" }, "people": $0.people] },
            "nodes": nodes.map(n),
            "edges": edges.map { ["s": $0.s, "t": $0.t, "rel": $0.rel, "w": $0.w] },
            "actionEdges": actionEdges.map { ["a": $0.a, "b": $0.b, "spans": $0.spans, "minutes": ($0.minutes * 10).rounded() / 10, "label": $0.label] },
            "inputs": inputs.map { ["id": $0.id, "ts": $0.input.ts, "app": $0.input.app, "window": $0.input.window, "field": $0.input.field, "url": $0.input.url, "text": $0.input.text, "span": "a\($0.spanID)"] },
        ]
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
    }

    /// The day as text, for the bubble, `morgan_day` and the `morgan://day` resource.
    func text() -> String {
        guard !spans.isEmpty || !inputs.isEmpty else { return "Nothing recorded for \(date)." }
        let total = spans.reduce(0) { $0 + $1.minutes }
        var out = "\(date) · \(GoldfishReport.mins(total)) active · " + intents.prefix(4).map { "\($0.intent.label.lowercased()) \(GoldfishReport.mins($0.minutes))" }.joined(separator: ", ") + "\n"
        if !narrative.isEmpty { out += "\n\(narrative)\n" }
        let byID = Dictionary(uniqueKeysWithValues: spans.map { ($0.id, $0) })
        for g in goals.sorted(by: { a, b in a.spanIDs.compactMap { byID[$0] }.reduce(0) { $0 + $1.minutes } > b.spanIDs.compactMap { byID[$0] }.reduce(0) { $0 + $1.minutes } }).prefix(12) {
            let mine = g.spanIDs.compactMap { byID[$0] }.sorted { $0.start < $1.start }
            guard let f = mine.first, let l = mine.last else { continue }
            let mins = mine.reduce(0) { $0 + $1.minutes }
            out += "\n• \(g.title) — \(GoldfishReport.mins(mins)) (\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: f.start)))–\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: l.end))), \((Intent(rawValue: g.intent) ?? .unknown).label.lowercased())\(g.project.isEmpty ? "" : ", \(g.project)"))\n"
            if !g.summary.isEmpty { out += "    \(g.summary)\n" }
            for s in mine.prefix(5) { out += "    \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: s.start))) \(s.shown)\(s.why.isEmpty ? "" : " — \(s.why)")\n" }
            if mine.count > 5 { out += "    … and \(mine.count - 5) more\n" }
            for p in g.people { out += "    with \(p)" + (g.contexts[p].map { ": \($0)" } ?? "") + "\n" }
        }
        let top = entitiesByActivity.prefix(14)
        if !top.isEmpty {
            out += "\nWhat you acted on (entity · actions, oldest first):\n"
            for n in top {
                let acts = actions(on: n.id)
                out += "• \(n.name) [\(n.kind.label)] — \(acts.count) action\(acts.count == 1 ? "" : "s"), \(GoldfishReport.mins(n.minutes))\n"
                for a in acts.suffix(4) {
                    let with = a.others.prefix(3).map(\.name).joined(separator: ", ")
                    out += "    \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: a.span.start))) \(a.action)\(with.isEmpty ? "" : " (with \(with))")\n"
                }
                if acts.count > 4 { out += "    … and \(acts.count - 4) earlier\n" }
            }
        }
        let typed = inputs.filter { !DayMapParser.isChrome($0.input.text) }
        if !typed.isEmpty {
            out += "\nTyped & copied (\(typed.count)):\n"
            for r in typed.prefix(20) {
                let whereAt = r.input.url.isEmpty ? r.input.window : r.input.url
                out += "  \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: r.input.ts))) \(r.input.app) · \(r.input.field)\(whereAt.isEmpty ? "" : " · \(whereAt.prefix(50))"): \(r.input.text.replacingOccurrences(of: "\n", with: " ").prefix(140))\n"
            }
            if typed.count > 20 { out += "  … and \(typed.count - 20) more\n" }
        }
        return out
    }

    /// One spoken line: the top goals with minutes.
    func spoken() -> String? {
        guard !spans.isEmpty else { return nil }
        let byID = Dictionary(uniqueKeysWithValues: spans.map { ($0.id, $0) })
        let tops = goals.map { g in (g.title, g.spanIDs.compactMap { byID[$0] }.reduce(0.0) { $0 + $1.minutes }) }.sorted { $0.1 > $1.1 }
        let total = spans.reduce(0) { $0 + $1.minutes }
        guard !tops.isEmpty else { return "\(GoldfishReport.mins(total)) active." }
        return "\(GoldfishReport.mins(total)) active: " + tops.prefix(4).map { "\($0.0) (\(GoldfishReport.mins($0.1)))" }.joined(separator: ", ") + "."
    }

    /// A formation for MORGAN's dots: the entities you acted on most, on a ring (more dots for more time), one dot per
    /// action around each, and the lines of the actions that joined them. Units: ±1.
    func mapPoints() -> [P3] {
        var pts: [P3] = []
        let shown = Array(entitiesByActivity.prefix(8))
        let total = max(1, shown.reduce(0) { $0 + $1.minutes })
        var centre: [String: (Double, Double)] = [:]
        for (i, n) in shown.enumerated() {
            let ang = -Double.pi / 2 + Double(i) / Double(max(1, shown.count)) * 2 * .pi
            let cx = cos(ang) * 0.62, cy = sin(ang) * 0.62
            centre[n.id] = (cx, cy)
            let r = 0.06 + 0.16 * sqrt(n.minutes / total)
            let dots = 8 + Int(20 * n.minutes / total)
            for k in 0..<dots { let a = Double(k) / Double(dots) * 2 * .pi; pts.append(P3(cx + cos(a) * r, cy + sin(a) * r, 0)) }
            let acts = min(8, actionCount(n.id))
            for j in 0..<acts { let a = ang + (Double(j) - Double(acts - 1) / 2) * 0.3; pts.append(P3(cx + cos(a) * (r + 0.13), cy + sin(a) * (r + 0.13), 0)) }
        }
        for e in actionEdges.prefix(12) {
            guard let a = centre[e.a], let b = centre[e.b] else { continue }
            for k in stride(from: 0.15, to: 0.9, by: 0.15) { pts.append(P3(a.0 + (b.0 - a.0) * k, a.1 + (b.1 - a.1) * k, 0)) }
        }
        if pts.isEmpty { for i in 0..<12 { let a = Double(i) / 12 * 2 * .pi; pts.append(P3(cos(a) * 0.3, sin(a) * 0.3, 0)) } }
        return pts
    }
}

/// Date helpers shared by the store, the tools and the server.
enum GoldfishReport {
    static func dayBounds(_ day: Date) -> (Double, Double) {
        let cal = Calendar.current, s = cal.startOfDay(for: day)
        return (s.timeIntervalSince1970, cal.date(byAdding: .day, value: 1, to: s)!.timeIntervalSince1970)
    }
    static let dayFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = .current; return f }()
    static let clock: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    /// "<1m", "7m", "1h 20m".
    static func mins(_ m: Double) -> String { m < 1 ? "<1m" : m < 60 ? "\(Int(m))m" : "\(Int(m) / 60)h \(Int(m) % 60)m" }

    /// Everything the graph needs for one day, read from a store (any thread).
    static func graph(for day: Date, store: GoldfishStore) -> DayMapGraph {
        let (a, b) = dayBounds(day)
        return graph(from: a, to: b, store: store)
    }
    /// The same map over any stretch of time: one set of people, projects and things, with the activities and goals of
    /// the days in range. Days without goals get heuristic ones; narratives are joined, newest first.
    static func graph(from a: Double, to b: Double, store: GoldfishStore) -> DayMapGraph {
        let spans = store.spans(from: a, to: b)
        let ents = store.entityRows(from: a, to: b)
        let links = store.entityLinks(among: Set(ents.map(\.id)))
        let fromKey = dayFormat.string(from: Date(timeIntervalSince1970: max(a, 0))), toKey = dayFormat.string(from: Date(timeIntervalSince1970: b - 1))
        var goals = store.goals(from: fromKey, to: toKey)
        let covered = Set(goals.map(\.day))
        let byDay = Dictionary(grouping: spans) { dayFormat.string(from: Date(timeIntervalSince1970: $0.start)) }
        for (day, daySpans) in byDay where !covered.contains(day) { goals += DayMapGraph.heuristicGoals(daySpans, day: day, entities: ents) }
        let narr = store.narratives(from: fromKey, to: toKey)
        let narrative = fromKey == toKey ? (narr.first?.narrative ?? "") : narr.map { "\($0.day): \($0.narrative)" }.joined(separator: "\n\n")
        let label = fromKey == toKey ? fromKey : "\(fromKey) → \(toKey)"
        return DayMapGraph.build(day: Date(timeIntervalSince1970: max(a, 0)), spans: spans, entities: ents, links: links, inputs: store.inputs(from: a, to: b, limit: 2000), goals: goals, narrative: narrative,
                                 sampleCount: store.sampleCount(from: a, to: b), label: label)
    }
}
