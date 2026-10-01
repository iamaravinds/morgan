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
    }
    struct Edge { var s: String; var t: String; var rel: String; var w: Double }

    var date: String
    var nodes: [Node]
    var edges: [Edge]
    var goals: [GoldfishGoal]
    var spans: [GoldfishSpan]
    var inputs: [(id: Int64, input: TypedInput, spanID: Int64)]
    var narrative: String
    var sampleCount: Int
    var intents: [(intent: Intent, minutes: Double)]
    var thinking: Bool = false

    // MARK: build

    static func build(day: Date, spans: [GoldfishSpan], entities: [EntityRow], links: (links: [(a: Int64, b: Int64, rel: String, weight: Double)], extra: [EntityRow]),
                      inputs: [(id: Int64, input: TypedInput, spanID: Int64)], goals: [GoldfishGoal], narrative: String, sampleCount: Int) -> DayMapGraph {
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
                              intent: g.intent, project: g.project, meta: [:], hub: false, ref: g.id, summary: g.summary, evidence: g.steps, apps: Array(Set(mine.map(\.app))).sorted(), confidence: 1))
        }
        // activities
        for sp in spans {
            nodes.append(Node(id: "a\(sp.id)", kind: .activity, name: sp.label, label: sp.summary.isEmpty ? sp.label : sp.summary, minutes: sp.minutes, first: sp.start, last: sp.end, intent: sp.intent, project: sp.project,
                              meta: ["app": sp.app, "title": sp.title], hub: false, ref: sp.id, summary: sp.summary, evidence: sp.evidence, apps: [sp.app], confidence: sp.confidence))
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
            if e.kind == .person { meta["channels"] = links.links.filter { $0.a == e.id && $0.rel == "in" }.compactMap { l in (entities + links.extra).first { $0.id == l.b }?.name }.joined(separator: ", ") }
            nodes.append(Node(id: "e\(e.id)", kind: e.kind, name: e.name, label: e.name, minutes: mins, first: first, last: last, intent: "", project: "", meta: meta, hub: hub, ref: e.id, summary: "", evidence: [],
                              apps: Array(Set(mine.compactMap { byID[$0.span]?.app })).sorted(), confidence: 1))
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
        return DayMapGraph(date: GoldfishReport.dayFormat.string(from: day), nodes: nodes, edges: dedupe(edges), goals: goals, spans: spans, inputs: inputs, narrative: narrative, sampleCount: sampleCount,
                           intents: intentMins.map { (intent: $0.key, minutes: $0.value) }.sorted { $0.minutes > $1.minutes })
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
        return groups.enumerated().map { i, g in
            var mins: [String: Double] = [:]
            for id in g.ids { if let sp = byID[id] { mins[sp.intent, default: 0] += sp.minutes } }
            let intent = mins.max { $0.value < $1.value }?.key ?? g.intent
            let steps = g.ids.prefix(8).compactMap { byID[$0] }.map { "\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: $0.start))) \($0.summary.isEmpty ? $0.label : $0.summary)" }
            return GoldfishGoal(id: Int64(-(i + 1)), day: day, title: g.title, intent: intent, project: g.project, summary: "", steps: steps, spanIDs: g.ids, people: [])
        }
    }

    /// A short fingerprint of the day's activities, so the LLM runs again only when something changed.
    static func signature(_ spans: [GoldfishSpan]) -> String {
        let ids = spans.map { "\($0.id):\(Int($0.minutes))" }.joined(separator: ",")
        var h: UInt64 = 1469598103934665603
        for b in ids.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(h, radix: 36) + "-\(spans.count)"
    }

    // MARK: outputs

    func json() -> Data {
        func n(_ x: Node) -> [String: Any] {
            var d: [String: Any] = ["id": x.id, "kind": x.kind.rawValue, "name": x.name, "label": x.label, "minutes": (x.minutes * 10).rounded() / 10, "first": x.first, "last": x.last, "hub": x.hub, "ref": x.ref, "apps": x.apps]
            if !x.intent.isEmpty { d["intent"] = x.intent }
            if !x.project.isEmpty { d["project"] = x.project }
            if !x.meta.isEmpty { d["meta"] = x.meta }
            if !x.summary.isEmpty { d["summary"] = x.summary }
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
            for s in mine.prefix(5) { out += "    \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: s.start))) \(s.summary.isEmpty ? s.label : s.summary)\n" }
            if mine.count > 5 { out += "    … and \(mine.count - 5) more\n" }
            if !g.people.isEmpty { out += "    with \(g.people.joined(separator: ", "))\n" }
        }
        let people = nodes.filter { $0.kind == .person }.sorted { $0.minutes > $1.minutes }.prefix(8)
        if !people.isEmpty { out += "\nPeople: " + people.map { "\($0.name) (\(GoldfishReport.mins($0.minutes)))" }.joined(separator: ", ") + "\n" }
        let things = nodes.filter { [.ticket, .pr, .repo, .doc, .file, .search].contains($0.kind) }.sorted { $0.minutes > $1.minutes }.prefix(12)
        if !things.isEmpty { out += "Things: " + things.map { "\($0.name) [\($0.kind.label)]" }.joined(separator: ", ") + "\n" }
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

    /// A formation for MORGAN's dots: the centre, goals on a ring (more dots for more minutes), each goal's things on a
    /// small ring around it. Units: ±1.
    func mapPoints() -> [P3] {
        var pts: [P3] = []
        let byID = Dictionary(uniqueKeysWithValues: spans.map { ($0.id, $0) })
        let shown = goals.map { g in (g, g.spanIDs.compactMap { byID[$0] }.reduce(0.0) { $0 + $1.minutes }) }.sorted { $0.1 > $1.1 }.prefix(8)
        let total = max(1, shown.reduce(0) { $0 + $1.1 })
        for i in 0..<12 { let a = Double(i) / 12 * 2 * .pi; pts.append(P3(cos(a) * 0.12, sin(a) * 0.12, 0)) }
        for (i, (g, mins)) in shown.enumerated() {
            let ang = -Double.pi / 2 + Double(i) / Double(max(1, shown.count)) * 2 * .pi
            let cx = cos(ang) * 0.62, cy = sin(ang) * 0.62
            let r = 0.06 + 0.16 * sqrt(mins / total)
            let n = 8 + Int(24 * mins / total)
            for k in 0..<n { let a = Double(k) / Double(n) * 2 * .pi; pts.append(P3(cx + cos(a) * r, cy + sin(a) * r, 0)) }
            for k in stride(from: 0.15, to: 0.62, by: 0.09) { pts.append(P3(cos(ang) * k, sin(ang) * k, 0)) }
            let ids = Set(g.spanIDs.map { "a\($0)" })
            let mine = edges.filter { ids.contains($0.s) && $0.t.hasPrefix("e") && $0.rel != "uses" && $0.rel != "context" }.map(\.t)
            let things = Array(Set(mine)).prefix(6)
            for (j, _) in things.enumerated() {
                let a = ang + (Double(j) - Double(things.count - 1) / 2) * 0.35
                pts.append(P3(cx + cos(a) * (r + 0.14), cy + sin(a) * (r + 0.14), 0))
            }
        }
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
        let spans = store.spans(from: a, to: b)
        let ents = store.entityRows(from: a, to: b)
        let links = store.entityLinks(among: Set(ents.map(\.id)))
        let key = dayFormat.string(from: day)
        var goals = store.goals(day: key)
        let meta = store.dayMeta(day: key)
        if goals.isEmpty { goals = DayMapGraph.heuristicGoals(spans, day: key, entities: ents) }
        return DayMapGraph.build(day: day, spans: spans, entities: ents, links: links, inputs: store.inputs(from: a, to: b), goals: goals, narrative: meta?.narrative ?? "", sampleCount: store.sampleCount(from: a, to: b))
    }
}
