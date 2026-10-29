import Foundation

/// Everything the day map holds, over any stretch of time, for Claude and other tools: a day, a week (Monday first), a
/// month, all time, or two dates; a briefing or any of its sections (goals, people, things, actions, what was typed, the
/// days recorded, the inferred agenda, model usage); one entity's whole history; or the raw activity log with filters.
/// Pure reads over a store, so the MCP server (app closed, read-only) and the running app (RPC `daymap.report`) share it.
/// Text reads like a briefing; JSON carries the same data for programs, with unix seconds and ISO 8601 for every time.
enum DayMapReport {
    enum Period: String, CaseIterable { case day, week, month, all, range }
    enum Section: String, CaseIterable { case summary, goals, people, things, actions, typed, days, agenda, usage, all }
    struct Options {
        var period = Period.day
        var date = Date()                 // anchors day, week and month
        var from: Date?, to: Date?        // range, inclusive days
        var sections: [Section] = [.summary]
        var entity = ""                   // only this entity (people, things, actions, activities)
        var kind = ""                     // only this kind of entity: person, ticket, pr, repo, project, file, doc, page, topic, channel, search, site
        var query = ""                    // names, summaries and typed text containing this
        var app = ""                      // activities and typed: only this app
        var intent = ""                   // activities: only this intent
        var project = ""                  // activities: only this project
        var limit = 40
        var offset = 0
        var json = false
    }
    struct Window { var from: Double; var to: Double; var label: String; var days: Int }

    // MARK: options from a tool call or an RPC

    static let kindAliases = ["pull request": "pr", "pull-request": "pr", "pullrequest": "pr", "prs": "pr", "people": "person", "persons": "person", "tickets": "ticket", "issues": "ticket", "issue": "ticket",
                              "projects": "project", "repos": "repo", "repository": "repo", "repositories": "repo", "files": "file", "docs": "doc", "document": "doc", "pages": "page", "topics": "topic", "channels": "channel", "sites": "site", "searches": "search", "tools": "tool", "apps": "tool", "app": "tool"]

    /// Reads the arguments every tool shares. The error names the argument it could not read.
    static func parse(_ a: [String: Any]) -> (options: Options, error: String?) {
        var o = Options()
        func str(_ k: String) -> String { ((a[k] as? String) ?? (a[k] as? NSNumber)?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        func date(_ s: String) -> Date? {
            let l = s.lowercased()
            if l.isEmpty || l == "today" { return Date() }
            if l == "yesterday" { return Calendar.current.date(byAdding: .day, value: -1, to: Date()) }
            if let d = GoldfishReport.dayFormat.date(from: s) { return d }
            if let n = Int(l), n <= 0, n > -3660 { return Calendar.current.date(byAdding: .day, value: n, to: Date()) }   // "-3": three days ago
            return nil
        }
        if !str("from").isEmpty || !str("to").isEmpty {
            let fromS = str("from"), toS = str("to")
            guard let f = date(fromS.isEmpty ? toS : fromS) else { return (o, "from: not a date (yyyy-MM-dd)") }
            guard let t = date(toS.isEmpty ? (fromS.isEmpty ? toS : "today") : toS) else { return (o, "to: not a date (yyyy-MM-dd)") }
            o.period = .range; o.from = min(f, t); o.to = max(f, t)
        }
        if !str("period").isEmpty {
            guard let p = Period(rawValue: str("period").lowercased()) else { return (o, "period: one of day, week, month, all, range") }
            if p == .range, o.from == nil { return (o, "range needs from and to (yyyy-MM-dd)") }
            if o.from == nil { o.period = p }
        }
        if !str("date").isEmpty {
            guard let d = date(str("date")) else { return (o, "date: yyyy-MM-dd, today, yesterday, or -N days") }
            o.date = d
        }
        if !str("section").isEmpty {
            var secs: [Section] = []
            for part in str("section").lowercased().split(separator: ",") {
                guard let s = Section(rawValue: part.trimmingCharacters(in: .whitespaces)) else { return (o, "section: one or more of \(Section.allCases.map(\.rawValue).joined(separator: ", "))") }
                secs.append(s)
            }
            o.sections = secs.contains(.all) ? Section.allCases.filter { $0 != .all } : secs
        }
        o.entity = str("entity"); o.query = str("query"); o.app = str("app"); o.project = str("project")
        let k = str("kind").lowercased(); o.kind = kindAliases[k] ?? k
        o.intent = str("intent").lowercased().replacingOccurrences(of: "with claude", with: "ai_assist").replacingOccurrences(of: " ", with: "_")
        if let n = (a["limit"] as? NSNumber)?.intValue ?? Int(str("limit")) { o.limit = max(1, min(500, n)) }
        if let n = (a["offset"] as? NSNumber)?.intValue ?? Int(str("offset")) { o.offset = max(0, n) }
        o.json = str("format").lowercased() == "json" || (a["json"] as? Bool) == true
        return (o, nil)
    }

    /// RPC and resource entry: `what` = report (default) | entity | activities, plus the shared arguments.
    static func run(_ a: [String: Any], store: GoldfishStore) -> String {
        let (o, err) = parse(a)
        if let err { return o.json ? jsonString(["error": err]) : err }
        switch ((a["what"] as? String) ?? "report").lowercased() {
        case "entity":
            var eo = o
            if a["period"] == nil, a["from"] == nil, a["to"] == nil { eo.period = .all }
            return entity((a["name"] as? String) ?? o.entity, eo, store: store)
        case "activities": return activities(o, store: store)
        default: return report(o, store: store)
        }
    }

    // MARK: the window of time

    static func window(_ o: Options, store: GoldfishStore) -> Window {
        var iso = Calendar(identifier: .iso8601); iso.timeZone = .current
        func days(_ a: Double, _ b: Double) -> Int { max(1, Int(((b - a) / 86400).rounded())) }
        switch o.period {
        case .day:
            let (a, b) = GoldfishReport.dayBounds(o.date)
            return Window(from: a, to: b, label: longDay.string(from: o.date), days: 1)
        case .week:
            let i = iso.dateInterval(of: .weekOfYear, for: o.date) ?? DateInterval(start: o.date, duration: 7 * 86400)
            return Window(from: i.start.timeIntervalSince1970, to: i.end.timeIntervalSince1970, label: "Week of \(shortDay.string(from: i.start)) – \(shortDay.string(from: i.end.addingTimeInterval(-1)))", days: 7)
        case .month:
            let i = iso.dateInterval(of: .month, for: o.date) ?? DateInterval(start: o.date, duration: 30 * 86400)
            return Window(from: i.start.timeIntervalSince1970, to: i.end.timeIntervalSince1970, label: monthName.string(from: i.start), days: days(i.start.timeIntervalSince1970, i.end.timeIntervalSince1970))
        case .all:
            let recorded = store.days().sorted()
            let first = recorded.first.flatMap { GoldfishReport.dayFormat.date(from: $0) } ?? Date()
            let a = GoldfishReport.dayBounds(first).0, b = GoldfishReport.dayBounds(Date()).1
            return Window(from: a, to: b, label: "All time · \(shortDay.string(from: first)) – \(shortDay.string(from: Date())) · \(recorded.count) days recorded", days: days(a, b))
        case .range:
            let f = o.from ?? o.date, t = o.to ?? f
            let a = GoldfishReport.dayBounds(f).0, b = GoldfishReport.dayBounds(t).1
            return Window(from: a, to: b, label: "\(shortDay.string(from: f)) – \(shortDay.string(from: t))", days: days(a, b))
        }
    }
    static let longDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEE d MMMM yyyy"; return f }()
    static let shortDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE d MMM yyyy"; return f }()
    static let monthName: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f }()
    static let stamp: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE d MMM HH:mm"; return f }()
    static let isoFormat: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
    static func when(_ t: Double, in w: Window) -> String { w.days == 1 ? GoldfishReport.clock.string(from: Date(timeIntervalSince1970: t)) : stamp.string(from: Date(timeIntervalSince1970: t)) }
    static func iso(_ t: Double) -> String { isoFormat.string(from: Date(timeIntervalSince1970: t)) }
    static func dayKey(_ t: Double) -> String { GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: t)) }
    static func kindName(_ k: NodeKind) -> String { k == .pr ? "pull request" : k.rawValue }
    static func round1(_ d: Double) -> NSDecimalNumber { NSDecimalNumber(string: String(format: "%.1f", d)) }
    static func money4(_ d: Double) -> NSDecimalNumber { NSDecimalNumber(string: String(format: "%.4f", d)) }
    static func unix(_ t: Double) -> Int { Int(t.rounded()) }
    static func orNull<T>(_ v: T?) -> Any { v.map { $0 as Any } ?? NSNull() }

    // MARK: the report

    /// A briefing over the window, or the sections asked for, as text or JSON.
    static func report(_ o: Options, store: GoldfishStore) -> String {
        let w = window(o, store: store)
        let g = GoldfishReport.graph(from: w.from, to: w.to, store: store)
        let active = g.spans.reduce(0.0) { $0 + $1.minutes }
        let recorded = Set(g.spans.map { dayKey($0.start) })
        var obj: [String: Any] = ["period": o.period.rawValue, "label": w.label, "from": iso(w.from), "fromUnix": unix(w.from), "to": iso(w.to), "toUnix": unix(w.to),
                                  "activeMinutes": round1(active), "activities": g.spans.count, "daysRecorded": recorded.count, "generatedAt": iso(Date().timeIntervalSince1970),
                                  "sections": o.sections.map(\.rawValue)]
        var text = "Morgan · \(w.label) · \(GoldfishReport.mins(active)) active · \(g.spans.count) activities" + (w.days > 1 ? " · \(recorded.count) days recorded" : "") + "\n"
        if g.spans.isEmpty { text += "Nothing recorded in this stretch.\n" }
        for s in o.sections {
            let (t, j) = section(s, o, w, g, store)
            obj[s.rawValue] = j
            if !t.isEmpty { text += "\n" + t }
        }
        return o.json ? jsonString(obj) : text
    }

    /// Entities in the graph that pass the entity / kind / query filters; context kinds (apps, sites, orgs) only when asked for by kind.
    static func entities(_ g: DayMapGraph, _ o: Options) -> [DayMapGraph.Node] {
        g.nodes.filter { n in
            guard n.kind != .activity, n.kind != .goal else { return false }
            if !o.kind.isEmpty { guard n.kind.rawValue == o.kind else { return false } } else if n.kind.isContext { return false }
            if !o.entity.isEmpty, !((n.kind == .person && DayMapParser.sameName(n.name, o.entity)) || n.name.lowercased().contains(o.entity.lowercased())) { return false }
            if !o.query.isEmpty, !n.name.lowercased().contains(o.query.lowercased()) { return false }
            return true
        }
    }
    static func goalMinutes(_ g: DayMapGraph, _ goal: GoldfishGoal) -> Double {
        let ids = Set(goal.spanIDs)
        return g.spans.filter { ids.contains($0.id) }.reduce(0.0) { $0 + $1.minutes }
    }
    static func goalBounds(_ g: DayMapGraph, _ goal: GoldfishGoal) -> (Double, Double)? {
        let ids = Set(goal.spanIDs)
        let mine = g.spans.filter { ids.contains($0.id) }
        guard let a = mine.map(\.start).min(), let b = mine.map(\.end).max() else { return nil }
        return (a, b)
    }
    static func nodeJSON(_ n: DayMapGraph.Node, _ g: DayMapGraph) -> [String: Any] {
        var d: [String: Any] = ["id": n.ref, "kind": kindName(n.kind), "name": n.name, "minutes": round1(n.minutes), "actions": g.actionCount(n.id),
                                "firstSeen": iso(n.first), "firstSeenUnix": unix(n.first), "lastSeen": iso(n.last), "lastSeenUnix": unix(n.last), "apps": n.apps]
        if !n.meta.isEmpty { d["meta"] = n.meta }
        if !n.why.isEmpty { d["about"] = n.why }
        if let last = g.actions(on: n.id).last { d["lastAction"] = ["time": iso(last.span.start), "unix": unix(last.span.start), "action": last.action, "activityId": last.span.id] }
        return d
    }
    static func actionJSON(_ a: DayMapGraph.ActionOn) -> [String: Any] {
        ["time": iso(a.span.start), "unix": unix(a.span.start), "action": a.action, "activityId": a.span.id, "activity": a.span.shown, "intent": a.span.intentValue.rawValue, "app": a.span.app,
         "with": a.others.map { ["kind": kindName($0.kind), "name": $0.name] }]
    }

    static func section(_ s: Section, _ o: Options, _ w: Window, _ g: DayMapGraph, _ store: GoldfishStore) -> (String, Any) {
        switch s {
        case .all: return ("", NSNull())
        case .summary:
            var t = ""
            let narr = store.narratives(from: dayKey(w.from), to: dayKey(w.to - 1)).sorted { $0.day > $1.day }
            if !narr.isEmpty {
                t += "Narrative:\n" + narr.prefix(7).map { w.days == 1 ? $0.narrative : "\($0.day): \($0.narrative)" }.joined(separator: "\n") + "\n"
            } else if !g.spans.isEmpty { t += "Narrative: not written yet (the deep model threads a day about twenty minutes into it).\n" }
            let intents = g.intents.filter { $0.minutes >= 0.5 }
            if !intents.isEmpty { t += "\nWhere the time went: " + intents.map { "\($0.intent.label) \(GoldfishReport.mins($0.minutes))" }.joined(separator: " · ") + "\n" }
            let people = entities(g, o).filter { $0.kind == .person }.sorted { $0.minutes > $1.minutes }
            if !people.isEmpty { t += "\nPeople: " + people.prefix(8).map { "\($0.name) \(GoldfishReport.mins($0.minutes)), \(g.actionCount($0.id)) actions" }.joined(separator: " · ") + "\n" }
            let things = g.entitiesByActivity.filter { $0.kind != .person }
            if !things.isEmpty { t += "\nActed on: " + things.prefix(10).map { "\($0.name) [\(kindName($0.kind))] \(g.actionCount($0.id)) actions" }.joined(separator: " · ") + "\n" }
            let goals = g.goals.sorted { goalMinutes(g, $0) > goalMinutes(g, $1) }
            if !goals.isEmpty { t += "\nGoals (\(goals.count)): " + goals.prefix(6).map { "\($0.title) (\(GoldfishReport.mins(goalMinutes(g, $0))))" }.joined(separator: " · ") + "\n" }
            let open = store.agenda().filter { !$0.done }
            if !open.isEmpty { t += "\nAgenda: \(open.filter { $0.kind == "todo" }.count) to-dos · \(open.filter { $0.kind == "goal" }.count) standing goals · \(open.filter { $0.kind == "reminder" }.count) reminders (section agenda lists them)\n" }
            let j: [String: Any] = ["narratives": narr.map { ["day": $0.day, "text": $0.narrative] },
                                    "intents": intents.map { ["intent": $0.intent.rawValue, "label": $0.intent.label, "minutes": round1($0.minutes)] },
                                    "people": people.prefix(12).map { nodeJSON($0, g) }, "actedOn": things.prefix(16).map { nodeJSON($0, g) },
                                    "goals": goals.prefix(10).map { ["title": $0.title, "day": $0.day, "minutes": round1(goalMinutes(g, $0))] },
                                    "agendaOpen": ["todos": open.filter { $0.kind == "todo" }.count, "goals": open.filter { $0.kind == "goal" }.count, "reminders": open.filter { $0.kind == "reminder" }.count]]
            return (t, j)
        case .goals:
            let goals = g.goals.sorted { a, b in a.day != b.day ? a.day > b.day : goalMinutes(g, a) > goalMinutes(g, b) }
            var t = goals.isEmpty ? "Goals: none threaded yet.\n" : "Goals (\(goals.count)):\n"
            var lastDay = ""
            for goal in goals.prefix(o.limit) {
                if w.days > 1, goal.day != lastDay { t += "\(goal.day):\n"; lastDay = goal.day }
                let mins = GoldfishReport.mins(goalMinutes(g, goal))
                let span = goalBounds(g, goal).map { "\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: $0.0)))–\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: $0.1)))" } ?? ""
                t += "- \(goal.title) · \(mins)\(span.isEmpty ? "" : " · \(span)") · \(Intent(rawValue: goal.intent)?.label ?? goal.intent)\(goal.project.isEmpty ? "" : " · \(goal.project)")\(goal.people.isEmpty ? "" : " · with \(goal.people.joined(separator: ", "))")\n"
                if !goal.summary.isEmpty { t += "    why: \(goal.summary)\n" }
                if !goal.steps.isEmpty { t += "    steps: " + goal.steps.prefix(4).joined(separator: "; ") + "\n" }
            }
            let j: [[String: Any]] = goals.prefix(o.limit).map { goal in
                var d: [String: Any] = ["id": goal.id, "day": goal.day, "title": goal.title, "intent": goal.intent, "project": goal.project, "summary": goal.summary, "minutes": round1(goalMinutes(g, goal)),
                                        "people": goal.people, "steps": goal.steps, "activityIds": goal.spanIDs, "contexts": goal.contexts]
                if let (a, b) = goalBounds(g, goal) { d["start"] = iso(a); d["startUnix"] = unix(a); d["end"] = iso(b); d["endUnix"] = unix(b) }
                return d
            }
            return (t, j)
        case .people:
            let people = entities(g, o).filter { $0.kind == .person }.sorted { $0.minutes > $1.minutes }
            var t = people.isEmpty ? "People: nobody in this stretch.\n" : "People (\(people.count)):\n"
            for p in people.dropFirst(o.offset).prefix(o.limit) {
                let acts = g.actions(on: p.id)
                t += "- \(p.name) · \(GoldfishReport.mins(p.minutes)) · \(acts.count) actions · \(when(p.first, in: w)) – \(when(p.last, in: w))\(p.apps.isEmpty ? "" : " · in \(p.apps.joined(separator: ", "))")\(p.meta["channels"].map { " · \($0)" } ?? "")\n"
                if !p.why.isEmpty { t += "    about: \(p.why)\n" }
                if let last = acts.last { t += "    last: \(when(last.span.start, in: w)) \(last.action)\n" }
            }
            return (t, people.dropFirst(o.offset).prefix(o.limit).map { nodeJSON($0, g) })
        case .things:
            let things = entities(g, o).filter { $0.kind != .person }.sorted { a, b in
                let ca = g.actionCount(a.id), cb = g.actionCount(b.id)
                return ca != cb ? ca > cb : a.minutes > b.minutes
            }
            var t = things.isEmpty ? "Things: nothing in this stretch.\n" : "Things (\(things.count)):\n"
            for n in things.dropFirst(o.offset).prefix(o.limit) {
                let last = g.actions(on: n.id).last
                t += "- \(n.name) [\(kindName(n.kind))] · \(GoldfishReport.mins(n.minutes)) · \(g.actionCount(n.id)) actions\(last.map { " · last \(when($0.span.start, in: w)) \($0.action)" } ?? "")\(n.apps.isEmpty ? "" : " · in \(n.apps.joined(separator: ", "))")\n"
                for key in ["title", "url", "path", "repo", "domain", "purpose"] { if let v = n.meta[key], !v.isEmpty { t += "    \(key): \(v)\n" } }
            }
            return (t, things.dropFirst(o.offset).prefix(o.limit).map { nodeJSON($0, g) })
        case .actions:
            let ents = entities(g, o).sorted { a, b in
                let ca = g.actionCount(a.id), cb = g.actionCount(b.id)
                return ca != cb ? ca > cb : a.minutes > b.minutes
            }.filter { g.actionCount($0.id) > 0 }
            let perEntity = o.entity.isEmpty ? 12 : o.limit
            var t = ents.isEmpty ? "Actions: nothing acted on in this stretch.\n" : "What you acted on (entity · actions, oldest first):\n"
            var j: [[String: Any]] = []
            for n in ents.dropFirst(o.offset).prefix(o.limit) {
                let acts = g.actions(on: n.id)
                t += "• \(n.name) [\(kindName(n.kind))] — \(acts.count) actions, \(GoldfishReport.mins(n.minutes))\n"
                let shown = acts.suffix(perEntity)
                if acts.count > shown.count { t += "    … \(acts.count - shown.count) earlier\n" }
                for a in shown { t += "    \(when(a.span.start, in: w))  \(a.action)\(a.others.isEmpty ? "" : " (with \(a.others.prefix(4).map(\.name).joined(separator: ", ")))")\n" }
                j.append(["entity": n.name, "kind": kindName(n.kind), "id": n.ref, "actions": acts.count, "minutes": round1(n.minutes), "items": acts.map(actionJSON)])
            }
            return (t, j)
        case .typed:
            var inputs = g.inputs.sorted { $0.input.ts < $1.input.ts }
            if !o.app.isEmpty { inputs = inputs.filter { $0.input.app.lowercased().contains(o.app.lowercased()) } }
            if !o.query.isEmpty { inputs = inputs.filter { $0.input.text.lowercased().contains(o.query.lowercased()) } }
            let page = inputs.dropFirst(o.offset).prefix(o.limit)
            var t = inputs.isEmpty ? "Typed & copied: nothing in this stretch.\n" : "Typed & copied (\(inputs.count)\(page.count < inputs.count ? ", showing \(o.offset + 1)–\(o.offset + page.count)" : "")):\n"
            func verb(_ f: String) -> String { f == "copied" ? "copied" : f == "prompt" ? "asked Claude" : "typed in \(f)" }
            for r in page { t += "- \(when(r.input.ts, in: w)) · \(r.input.app) · \(verb(r.input.field)): \(r.input.text.replacingOccurrences(of: "\n", with: " ").prefix(200))\n" }
            let j: [String: Any] = ["total": inputs.count, "offset": o.offset, "items": page.map { ["id": $0.id, "time": iso($0.input.ts), "unix": unix($0.input.ts), "app": $0.input.app, "field": $0.input.field, "window": $0.input.window, "url": $0.input.url, "text": $0.input.text, "activityId": $0.spanID] }]
            return (t, j)
        case .days:
            let byDay = Dictionary(grouping: g.spans) { dayKey($0.start) }
            let narr = Dictionary(store.narratives(from: dayKey(w.from), to: dayKey(w.to - 1)).map { ($0.day, $0.narrative) }, uniquingKeysWith: { a, _ in a })
            let nodeByID = Dictionary(g.nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var t = byDay.isEmpty ? "Days: none recorded in this stretch.\n" : "Days (\(byDay.count)):\n"
            var j: [[String: Any]] = []
            for day in byDay.keys.sorted(by: >).dropFirst(o.offset).prefix(o.limit) {
                let spans = byDay[day]!
                let ids = Set(spans.map { "a\($0.id)" })
                var counts: [String: Int] = [:]
                for e in g.edges where ids.contains(e.s) && e.t.hasPrefix("e") && e.rel != "uses" && e.rel != "context" { counts[e.t, default: 0] += 1 }
                let top = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.compactMap { nodeByID[$0.key] }.filter { !$0.kind.isContext }.prefix(4)
                let minutes = spans.reduce(0.0) { $0 + $1.minutes }
                let first = (narr[day] ?? "").split(separator: ".").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
                let date = GoldfishReport.dayFormat.date(from: day).map { shortDay.string(from: $0) } ?? day
                t += "- \(date) · \(GoldfishReport.mins(minutes)) · \(spans.count) activities\(top.isEmpty ? "" : " · top: \(top.map(\.name).joined(separator: ", "))")\(first.isEmpty ? "" : " · \(first).")\n"
                j.append(["day": day, "date": date, "minutes": round1(minutes), "activities": spans.count, "top": top.map { ["kind": kindName($0.kind), "name": $0.name] }, "narrative": narr[day] ?? ""])
            }
            return (t, j)
        case .agenda:
            let a = agenda(store: store)
            return (a.text, a.json)
        case .usage:
            let u = usage(fromDay: dayKey(w.from), toDay: dayKey(w.to - 1))
            return (u.text, u.json)
        }
    }

    // MARK: the inferred agenda

    /// To-dos, standing goals and reminders the deep model inferred, with when they were last planned.
    static func agenda(store: GoldfishStore) -> (text: String, json: [String: Any]) {
        let items = store.agenda()
        let plannedAt = store.agendaMeta("planned_at").flatMap(Double.init)
        var t = "Agenda inferred from everything recorded (last planned \(plannedAt.map { stamp.string(from: Date(timeIntervalSince1970: $0)) } ?? "never")):\n"
        for kind in ["todo", "goal", "reminder"] {
            let rows = items.filter { $0.kind == kind && !$0.done }
            guard !rows.isEmpty else { continue }
            t += "\n\(kind == "todo" ? "To-dos" : kind == "goal" ? "Goals" : "Reminders"):\n"
            for r in rows {
                var line = "- \(r.title)"
                if r.due > 0 { line += " (\(kind == "reminder" ? "" : "due ")\(stamp.string(from: Date(timeIntervalSince1970: r.due))))" }
                if kind == "goal" { line += " [\(r.status)]" } else if r.status == "stale" { line += " [stale]" }
                if !r.entity.isEmpty { line += " · \(r.entity)" }
                if !r.detail.isEmpty { line += " — \(r.detail.replacingOccurrences(of: "\n", with: " "))" }
                t += line + "\n"
            }
        }
        if items.isEmpty { t += "(nothing inferred yet)\n" }
        let j: [String: Any] = ["plannedAt": plannedAt.map { iso($0) } ?? "", "items": items.map { r in
            var d: [String: Any] = ["id": r.id, "kind": r.kind, "title": r.title, "detail": r.detail, "status": r.status, "entity": r.entity, "since": r.since, "done": r.done, "dismissed": r.dismissed, "source": r.source]
            if r.due > 0 { d["due"] = iso(r.due); d["dueUnix"] = unix(r.due) }
            return d
        }]
        return (t, j)
    }

    // MARK: model usage

    /// Tokens and estimated cost of Morgan's own model calls between two days (inclusive), from usage.json.
    static func usage(fromDay: String, toDay: String) -> (text: String, json: [String: Any]) {
        let file = Settings.dir.appendingPathComponent("usage.json")
        let entries = ((try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([LLMUsage.Entry].self, from: $0) } ?? []).filter { $0.day >= fromDay && $0.day <= toDay }
        let table = Settings.shared.data.llmPriceTable
        var byModel: [String: (calls: Int, input: Int, output: Int, cacheRead: Int, cacheWrite: Int, cost: Double?, days: Set<String>)] = [:]
        for e in entries {
            var m = byModel[e.model] ?? (0, 0, 0, 0, 0, 0, [])
            m.calls += e.calls; m.input += e.input; m.output += e.output; m.cacheRead += e.cacheRead; m.cacheWrite += e.cacheWrite; m.days.insert(e.day)
            if let c = LLMUsage.cost(e, table: table), let so = m.cost { m.cost = so + c } else { m.cost = nil }
            byModel[e.model] = m
        }
        let models = byModel.sorted { $0.value.input + $0.value.output > $1.value.input + $1.value.output }
        let calls = models.reduce(0) { $0 + $1.value.calls }, input = models.reduce(0) { $0 + $1.value.input + $1.value.cacheRead + $1.value.cacheWrite }, output = models.reduce(0) { $0 + $1.value.output }
        let priced = models.allSatisfy { $0.value.cost != nil }
        let cost = models.reduce(0.0) { $0 + ($1.value.cost ?? 0) }
        var t = entries.isEmpty ? "Model usage: no calls recorded in this stretch.\n" : "Model usage: \(calls) calls · \(LLMUsage.compact(input)) in · \(LLMUsage.compact(output)) out · \(priced ? "" : "at least ")\(LLMUsage.money(cost)) at the listed prices\n"
        for (model, m) in models { t += "- \(model) · \(m.calls) calls · \(LLMUsage.compact(m.input + m.cacheRead + m.cacheWrite)) in · \(LLMUsage.compact(m.output)) out · \(m.cost.map(LLMUsage.money) ?? "unpriced") · \(m.days.count) days\n" }
        let j: [String: Any] = ["calls": calls, "inputTokens": input, "outputTokens": output, "costUSD": money4(cost), "priced": priced, "from": fromDay, "to": toDay,
                                "models": models.map { ["model": $0.key, "calls": $0.value.calls, "inputTokens": $0.value.input, "cacheReadTokens": $0.value.cacheRead, "cacheWriteTokens": $0.value.cacheWrite, "outputTokens": $0.value.output, "costUSD": orNull($0.value.cost.map(money4)), "days": $0.value.days.count] }]
        return (t, j)
    }

    // MARK: one entity's history

    /// Who or what it is, what you were about, every action on it by day, and what it was acted on together with.
    static func entity(_ name: String, _ o: Options, store: GoldfishStore) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return o.json ? jsonString(["error": "name is required"]) : "name is required" }
        let w = window(o, store: store)
        let rows = store.entityRows(from: w.from, to: w.to)
        let l = name.lowercased()
        func score(_ r: EntityRow) -> Int {
            let n = r.name.lowercased()
            if n == l { return 4 }
            if r.kind == .person, DayMapParser.sameName(r.name, name) { return 3 }        // first names, handles, initials: people only
            if n.contains(l) || (n.count >= 4 && l.contains(n)) { return r.kind.isContext ? 1 : 2 }
            return 0
        }
        let candidates = rows.map { ($0, score($0)) }.filter { $0.1 > 0 }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.links.count > $1.0.links.count }
        guard let row = candidates.first?.0 else {
            let stem = String(l.prefix(3))
            let near = rows.filter { r in !r.kind.isContext && r.name.lowercased().split(separator: " ").contains { $0.hasPrefix(stem) } }.sorted { $0.links.count > $1.links.count }.prefix(6).map(\.name)
            return o.json ? jsonString(["found": false, "query": name, "label": w.label, "near": near]) : "Nothing recorded about \"\(name)\" in \(w.label)." + (near.isEmpty ? "" : " Close names: " + near.joined(separator: ", ") + ".")
        }
        let g = GoldfishReport.graph(from: w.from, to: w.to, store: store)
        let id = "e\(row.id)"
        guard let node = g.nodes.first(where: { $0.id == id }) else { return o.json ? jsonString(["found": false, "query": name]) : "Nothing recorded about \"\(name)\" in \(w.label)." }
        let acts = g.actions(on: id)
        let byDay = Dictionary(grouping: acts) { dayKey($0.span.start) }
        let contexts: [(goal: String, context: String)] = g.goals.compactMap { goal in
            if let ctx = goal.contexts.first(where: { DayMapParser.sameName($0.key, row.name) })?.value, !ctx.isEmpty { return (goal.title, ctx) }
            if goal.people.contains(where: { DayMapParser.sameName($0, row.name) }) || goal.spanIDs.contains(where: { sid in acts.contains { $0.span.id == sid } }) { return (goal.title, goal.summary) }
            return nil
        }
        let related = g.actionEdges.filter { $0.a == id || $0.b == id }.sorted { $0.spans.count > $1.spans.count }.prefix(10)
            .compactMap { e in g.nodes.first(where: { $0.id == (e.a == id ? e.b : e.a) }).map { (node: $0, edge: e) } }.filter { !$0.node.kind.isContext }
        let others = candidates.dropFirst().prefix(4).map { $0.0 }.filter { $0.id != row.id }
        let perDayLimit = o.limit
        var t = "\(row.name) [\(kindName(row.kind))] · \(w.label)\n"
        t += "\(GoldfishReport.mins(node.minutes)) across \(byDay.count) days · \(acts.count) actions · first \(stamp.string(from: Date(timeIntervalSince1970: node.first))) · last \(stamp.string(from: Date(timeIntervalSince1970: node.last)))\(node.apps.isEmpty ? "" : " · in \(node.apps.joined(separator: ", "))")\n"
        for key in ["channels", "title", "url", "path", "repo", "domain", "purpose"] { if let v = node.meta[key], !v.isEmpty { t += "\(key): \(v)\n" } }
        if !node.why.isEmpty { t += "About: \(node.why)\n" }
        if !contexts.isEmpty { t += "\nWhat you were about:\n" + contexts.prefix(8).map { "- \($0.goal): \($0.context)" }.joined(separator: "\n") + "\n" }
        if !related.isEmpty { t += "\nActed on together with: " + related.map { "\($0.node.name) (\($0.edge.spans.count)×\($0.edge.label.isEmpty ? "" : " · \($0.edge.label)"))" }.joined(separator: " · ") + "\n" }
        if !others.isEmpty { t += "\nAlso matched: " + others.map { "\($0.name) [\(kindName($0.kind))]" }.joined(separator: ", ") + "\n" }
        t += "\nTimeline (newest day first):\n"
        var shownLines = 0
        var timeline: [[String: Any]] = []
        for day in byDay.keys.sorted(by: >) {
            let items = byDay[day]!.sorted { $0.span.start < $1.span.start }
            let date = GoldfishReport.dayFormat.date(from: day).map { longDay.string(from: $0) } ?? day
            timeline.append(["day": day, "date": date, "items": items.map(actionJSON)])
            guard shownLines < perDayLimit else { continue }
            t += "\(date):\n"
            for a in items.prefix(perDayLimit - shownLines) {
                t += "  \(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: a.span.start)))  \(a.action)\(a.others.isEmpty ? "" : " (with \(a.others.prefix(4).map(\.name).joined(separator: ", ")))")\(a.action == a.span.shown ? "" : " — \(a.span.shown)")\n"
            }
            shownLines += items.count
        }
        if acts.count > perDayLimit { t += "… \(acts.count - perDayLimit) more actions (raise limit, or narrow the period)\n" }
        guard o.json else { return t }
        var e = nodeJSON(node, g); e["found"] = true; e["label"] = w.label; e["daysSeen"] = byDay.count
        return jsonString(["entity": e, "contexts": contexts.map { ["goal": $0.goal, "context": $0.context] },
                           "with": related.map { ["kind": kindName($0.node.kind), "name": $0.node.name, "times": $0.edge.spans.count, "label": $0.edge.label] },
                           "alsoMatched": others.map { ["kind": kindName($0.kind), "name": $0.name] }, "timeline": timeline])
    }

    // MARK: the activity log

    /// Every recorded stretch in the window that passes the filters, oldest first, paged with limit and offset.
    static func activities(_ o: Options, store: GoldfishStore) -> String {
        let w = window(o, store: store)
        let rows = store.entityRows(from: w.from, to: w.to)
        var bySpan: [Int64: [(row: EntityRow, rel: String)]] = [:]
        for r in rows { for l in r.links { bySpan[l.span, default: []].append((r, l.rel)) } }
        var spans = store.spans(from: w.from, to: w.to).sorted { $0.start < $1.start }
        if !o.app.isEmpty { spans = spans.filter { $0.app.lowercased().contains(o.app.lowercased()) } }
        if !o.intent.isEmpty { spans = spans.filter { $0.intent == o.intent || $0.intentValue.label.lowercased() == o.intent } }
        if !o.project.isEmpty { spans = spans.filter { $0.project.lowercased().contains(o.project.lowercased()) } }
        if !o.query.isEmpty {
            let q = o.query.lowercased()
            spans = spans.filter { sp in ([sp.label, sp.summary, sp.why, sp.project] + sp.evidence + sp.actions.map { $0.action }).contains { $0.lowercased().contains(q) } }
        }
        if !o.entity.isEmpty { spans = spans.filter { sp in (bySpan[sp.id] ?? []).contains { ($0.row.kind == .person && DayMapParser.sameName($0.row.name, o.entity)) || $0.row.name.lowercased().contains(o.entity.lowercased()) } } }
        if !o.kind.isEmpty { spans = spans.filter { sp in (bySpan[sp.id] ?? []).contains { $0.row.kind.rawValue == o.kind } } }
        let total = spans.count
        let page = spans.dropFirst(o.offset).prefix(o.limit)
        func touched(_ sp: GoldfishSpan) -> [(row: EntityRow, rel: String)] { (bySpan[sp.id] ?? []).filter { !$0.row.kind.isContext && $0.rel != "uses" && $0.rel != "context" } }
        if o.json {
            let items: [[String: Any]] = page.map { sp in
                var d: [String: Any] = ["id": sp.id, "start": iso(sp.start), "startUnix": unix(sp.start), "end": iso(sp.end), "endUnix": unix(sp.end), "minutes": round1(sp.minutes), "app": sp.app, "title": DayMapParser.tidyLabel(sp.label), "summary": sp.summary,
                                        "intent": sp.intentValue.rawValue, "intentLabel": sp.intentValue.label, "project": sp.project, "why": sp.why, "confidence": (sp.confidence * 100).rounded() / 100, "goalId": sp.goalID, "enriched": sp.llmTouched,
                                        "entities": (bySpan[sp.id] ?? []).map { ["id": $0.row.id, "kind": kindName($0.row.kind), "name": $0.row.name, "rel": $0.rel, "action": orNull(sp.action(on: $0.row.name))] },
                                        "evidence": sp.evidence, "typed": store.inputs(forSpan: sp.id).count]
                if !sp.tags.isEmpty { d["purpose"] = sp.tags[0] == "llm" ? "" : sp.tags[0] }
                return d
            }
            return jsonString(["label": w.label, "from": iso(w.from), "to": iso(w.to), "total": total, "offset": o.offset, "limit": o.limit, "activities": items])
        }
        var t = "Activities · \(w.label) · \(total) matching" + (page.count < total ? " · showing \(o.offset + 1)–\(o.offset + page.count)" : "") + "\n"
        for sp in page {
            t += "- #\(sp.id) \(when(sp.start, in: w))–\(GoldfishReport.clock.string(from: Date(timeIntervalSince1970: sp.end))) (\(GoldfishReport.mins(sp.minutes))) · \(sp.app) · \(sp.shown) · \(sp.intentValue.label.lowercased())\(sp.project.isEmpty ? "" : " · \(sp.project)")\n"
            if !sp.why.isEmpty { t += "    why: \(sp.why)\n" }
            let on = touched(sp).prefix(8).map { t in sp.action(on: t.row.name).map { "\(t.row.name): \($0)" } ?? t.row.name }
            if !on.isEmpty { t += "    on: " + on.joined(separator: "; ") + "\n" }
        }
        return t
    }

    static func jsonString(_ obj: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{\"error\":\"could not encode\"}"
    }
}
