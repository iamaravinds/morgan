import AppKit
import SwiftUI
import Charts

// The day map as a native window: a sidebar of views, the day's content in the middle, an inspector on the right.
// Standard macOS controls throughout; the memory map itself is the one dark surface.

@MainActor
final class DayMapModel: ObservableObject {
    enum Pane: String, CaseIterable, Identifiable {
        case overview, map, goals, timeline, people, things, typed
        var id: String { rawValue }
        var title: String {
            switch self { case .overview: return "Overview"; case .map: return "Memory map"; case .goals: return "Goals"; case .timeline: return "Timeline"
                          case .people: return "People"; case .things: return "Things"; case .typed: return "Typed & copied" }
        }
        var symbol: String {
            switch self { case .overview: return "sun.horizon"; case .map: return "circle.hexagongrid"; case .goals: return "flag.checkered"; case .timeline: return "chart.bar.xaxis"
                          case .people: return "person.2"; case .things: return "shippingbox"; case .typed: return "keyboard" }
        }
    }
    struct Hit: Identifiable { var id: String; var day: String; var when: Double; var text: String; var detail: String; var typed: Bool }

    unowned let brain: Brain
    @Published var day = Calendar.current.startOfDay(for: Date())
    @Published var graph: DayMapGraph?
    @Published var days: [String] = []
    @Published var pane: Pane = .overview
    @Published var selection: String?
    @Published var showInspector = true
    @Published var showActivities = false
    @Published var query = ""
    @Published var hits: [Hit] = []
    @Published var thinking = false
    @Published var fitToken = 0
    private var timer: Timer?

    init(brain: Brain) {
        self.brain = brain
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refreshIfLive() } }
    }
    deinit { timer?.invalidate() }

    var isToday: Bool { Calendar.current.isDateInToday(day) }
    var dayKey: String { GoldfishReport.dayFormat.string(from: day) }
    var store: GoldfishStore? { brain.goldfish.store }

    func reload() {
        if brain.goldfish.store == nil { brain.goldfish.start() }
        graph = brain.goldfish.graph(for: day)
        days = store?.days() ?? []
        if !days.contains(GoldfishReport.dayFormat.string(from: Date())) { days.insert(GoldfishReport.dayFormat.string(from: Date()), at: 0) }
        thinking = brain.goldfish.thinker.state.isThinking(dayKey)
        if let g = graph, g.spans.count >= 2, let store { brain.goldfish.thinker.think(day: day, store: store) }   // threads it if something changed
        if let s = selection, graph?.nodes.contains(where: { $0.id == s }) != true { selection = nil }
    }
    private func refreshIfLive() {
        let was = thinking
        thinking = brain.goldfish.thinker.state.isThinking(dayKey)
        if isToday || was != thinking { graph = brain.goldfish.graph(for: day) }
    }
    func go(_ delta: Int) {
        guard let d = Calendar.current.date(byAdding: .day, value: delta, to: day) else { return }
        day = Calendar.current.startOfDay(for: min(d, Date())); reload()
    }
    func go(to key: String) { if let d = GoldfishReport.dayFormat.date(from: key) { day = Calendar.current.startOfDay(for: d); reload() } }
    func rethink() {
        guard let store else { return }
        thinking = true
        brain.goldfish.thinker.think(day: day, store: store, force: true) { [weak self] _ in Task { @MainActor in self?.thinking = false; self?.reload() } }
    }
    func search() {
        guard let store, query.trimmingCharacters(in: .whitespaces).count >= 3 else { hits = []; return }
        let v = GoldfishText.embed(query)
        var out: [Hit] = []
        for h in store.nearestSpans(v, k: 12) {
            guard let sp = store.span(h.0) else { continue }
            out.append(Hit(id: "a\(sp.id)", day: GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: sp.start)), when: sp.start, text: sp.summary.isEmpty ? sp.label : sp.summary,
                           detail: "\(sp.app) · \(sp.intentValue.label)\(sp.project.isEmpty ? "" : " · \(sp.project)") · \(GoldfishReport.mins(sp.minutes))", typed: false))
        }
        for h in store.nearestInputs(v, k: 8) {
            guard let i = store.input(h.0), !DayMapParser.isChrome(i.text) else { continue }
            out.append(Hit(id: "i\(h.0)", day: GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: i.ts)), when: i.ts, text: String(i.text.replacingOccurrences(of: "\n", with: " ").prefix(160)),
                           detail: "\(i.app) · \(i.field == "copied" ? "copied" : "typed in \(i.field)")", typed: true))
        }
        hits = out
    }
    func open(_ hit: Hit) {
        if hit.day != dayKey { go(to: hit.day) }
        if graph?.nodes.contains(where: { $0.id == hit.id }) == true { selection = hit.id; pane = .map } else { pane = .typed }
        showInspector = true
    }
    func select(_ id: String?) { selection = id; if id != nil { showInspector = true } }

    // convenient views of the graph
    var nodes: [DayMapGraph.Node] { graph?.nodes ?? [] }
    func node(_ id: String?) -> DayMapGraph.Node? { id.flatMap { s in nodes.first { $0.id == s } } }
    var goals: [GoldfishGoal] { (graph?.goals ?? []).sorted { goalMinutes($0) > goalMinutes($1) } }
    func goalMinutes(_ g: GoldfishGoal) -> Double { g.spanIDs.compactMap { id in graph?.spans.first { $0.id == id } }.reduce(0) { $0 + $1.minutes } }
    func spans(of g: GoldfishGoal) -> [GoldfishSpan] { g.spanIDs.compactMap { id in graph?.spans.first { $0.id == id } }.sorted { $0.start < $1.start } }
    func related(_ id: String) -> [(node: DayMapGraph.Node, rel: String, outgoing: Bool)] {
        guard let g = graph else { return [] }
        var seen = Set<String>(); var out: [(DayMapGraph.Node, String, Bool)] = []
        for e in g.edges where e.s == id || e.t == id {
            let other = e.s == id ? e.t : e.s
            guard !seen.contains(other), let n = node(other) else { continue }
            seen.insert(other); out.append((n, e.rel, e.s == id))
        }
        return out.map { (node: $0.0, rel: $0.1, outgoing: $0.2) }
    }
}

// MARK: - colours (system colours for semantics; the map's palette for node kinds)

enum DayMapStyle {
    static func intent(_ raw: String) -> Color { Color(nsColor: DayMapCanvasView.intentColour(raw)) }
    static func kind(_ k: NodeKind) -> Color { Color(nsColor: DayMapCanvasView.colour(k)) }
    static func label(_ raw: String) -> String { (Intent(rawValue: raw) ?? .unknown).label }
    static let clock: DateFormatter = { let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none; return f }()
    static func time(_ t: Double) -> String { clock.string(from: Date(timeIntervalSince1970: t)) }
    static func range(_ a: Double, _ b: Double) -> String { "\(time(a)) – \(time(b))" }
}

struct Pill: View {
    var text: String
    var color: Color
    var detail: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).lineLimit(1)
            if let detail { Text(detail).foregroundStyle(.secondary) }
        }
        .font(.caption)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.5))
    }
}

/// Wraps its children onto lines, like tags.
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > w, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - the window

struct DayMapRootView: View {
    @ObservedObject var model: DayMapModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.pane) {
                Section("Day") {
                    ForEach([DayMapModel.Pane.overview, .map, .goals, .timeline]) { p in Label(p.title, systemImage: p.symbol).tag(p) }
                }
                Section("Context") {
                    ForEach([DayMapModel.Pane.people, .things, .typed]) { p in Label(p.title, systemImage: p.symbol).tag(p) }
                }
                Section("Days") {
                    ForEach(model.days.prefix(14), id: \.self) { d in
                        Button { model.go(to: d) } label: {
                            HStack {
                                Text(DayMapRootView.pretty(d))
                                Spacer()
                                if d == model.dayKey { Image(systemName: "checkmark").foregroundStyle(.secondary).font(.caption) }
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            detail
                .navigationTitle("Day Map")
                .navigationSubtitle(subtitle)
                .inspector(isPresented: $model.showInspector) {
                    DayMapInspector(model: model)
                        .inspectorColumnWidth(min: 260, ideal: 320, max: 420)
                }
                .toolbar { toolbar }
                .searchable(text: $model.query, placement: .toolbar, prompt: "Ask the map: when did I work on…") {
                    ForEach(model.hits) { h in
                        Button { model.open(h) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.text).lineLimit(2)
                                Text("\(h.day) \(DayMapStyle.time(h.when)) · \(h.detail)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onChange(of: model.query) { _, _ in model.search() }
                .onSubmit(of: .search) { model.search() }
        }
        .frame(minWidth: 1040, minHeight: 680)
    }

    @ViewBuilder private var detail: some View {
        switch model.pane {
        case .overview: DayOverview(model: model)
        case .map: DayMapPane(model: model)
        case .goals: DayGoals(model: model)
        case .timeline: DayTimeline(model: model)
        case .people: DayEntities(model: model, kinds: [.person, .channel], title: "People and channels")
        case .things: DayEntities(model: model, kinds: [.project, .repo, .ticket, .pr, .doc, .file, .search, .topic, .page, .site, .tool], title: "Things")
        case .typed: DayTyped(model: model)
        }
    }
    private var subtitle: String {
        let f = DateFormatter(); f.dateStyle = .full
        let active = model.graph.map { GoldfishReport.mins($0.spans.reduce(0) { $0 + $1.minutes }) } ?? "0m"
        return "\(f.string(from: model.day)) · \(active) active"
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { model.go(-1) } label: { Image(systemName: "chevron.left") }.help("Previous day")
            Button { model.go(1) } label: { Image(systemName: "chevron.right") }.help("Next day").disabled(model.isToday)
            Button("Today") { model.go(to: GoldfishReport.dayFormat.string(from: Date())) }.disabled(model.isToday)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if model.thinking { ProgressView().controlSize(.small).help("The deep model is threading the day") }
            Button { model.rethink() } label: { Label("Rethink day", systemImage: "sparkles") }.help("Thread the day again with the deep model").disabled(model.thinking)
            Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }.help("Show or hide the inspector")
        }
    }
    static func pretty(_ key: String) -> String {
        guard let d = GoldfishReport.dayFormat.date(from: key) else { return key }
        if Calendar.current.isDateInToday(d) { return "Today" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f.string(from: d)
    }
}

// MARK: - overview

struct DayOverview: View {
    @ObservedObject var model: DayMapModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        if let n = model.graph?.narrative, !n.isEmpty {
                            Text(n).font(.body).lineSpacing(3).textSelection(.enabled)
                            Text("Threaded by the deep model").font(.caption).foregroundStyle(.secondary)
                        } else if (model.graph?.spans.isEmpty ?? true) {
                            Text("Nothing recorded for this day.").foregroundStyle(.secondary)
                            if model.isToday { permissions }
                        } else {
                            Text("The deep model has not threaded this day yet. The goals below are grouped by project and subject.").foregroundStyle(.secondary)
                            Button("Rethink day", systemImage: "sparkles") { model.rethink() }.disabled(model.thinking)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                } label: { Label("Your day", systemImage: "sun.horizon") }
                if let g = model.graph, !g.intents.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 10) {
                            GeometryReader { geo in
                                let total = max(1, g.intents.reduce(0) { $0 + $1.minutes })
                                HStack(spacing: 2) {
                                    ForEach(g.intents, id: \.intent.rawValue) { i in
                                        RoundedRectangle(cornerRadius: 3).fill(DayMapStyle.intent(i.intent.rawValue)).frame(width: max(3, geo.size.width * i.minutes / total))
                                    }
                                }
                            }.frame(height: 10)
                            Flow { ForEach(g.intents, id: \.intent.rawValue) { i in Pill(text: i.intent.label, color: DayMapStyle.intent(i.intent.rawValue), detail: GoldfishReport.mins(i.minutes)) } }
                        }.padding(4)
                    } label: { Label("Where the time went", systemImage: "clock") }
                }
                if !model.goals.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(model.goals.prefix(6))) { g in
                                GoalRow(model: model, goal: g, compact: true)
                                if g.id != model.goals.prefix(6).last?.id { Divider() }
                            }
                        }
                    } label: { HStack { Label("Goals", systemImage: "flag.checkered"); Spacer(); Button("All goals") { model.pane = .goals }.buttonStyle(.link).font(.caption) } }
                }
                HStack(alignment: .top, spacing: 18) {
                    GroupBox {
                        let people = model.nodes.filter { $0.kind == .person }.sorted { $0.minutes > $1.minutes }.prefix(8)
                        if people.isEmpty { Text("No one yet").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
                        else { Flow { ForEach(people, id: \.id) { p in Button { model.select(p.id) } label: { Pill(text: p.label, color: DayMapStyle.kind(.person), detail: p.minutes > 0.5 ? GoldfishReport.mins(p.minutes) : nil) }.buttonStyle(.plain) } }.frame(maxWidth: .infinity, alignment: .leading) }
                    } label: { Label("People", systemImage: "person.2") }
                    GroupBox {
                        if let apps = model.graph?.spans {
                            let byApp = Dictionary(grouping: apps, by: \.app).map { ($0.key, $0.value.reduce(0) { $0 + $1.minutes }) }.sorted { $0.1 > $1.1 }
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(byApp.prefix(7), id: \.0) { a in
                                    HStack { Text(a.0); Spacer(); Text(GoldfishReport.mins(a.1)).foregroundStyle(.secondary).monospacedDigit() }.font(.callout)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } label: { Label("Tools", systemImage: "wrench.and.screwdriver") }
                }
            }
            .padding(20)
        }
    }
    private var permissions: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !ScreenContext.hasCapturePermission() { Label("Screen Recording is not granted, so windows are read by title only.", systemImage: "exclamationmark.triangle").font(.callout) }
            if !TypingWatcher.trusted { Label("Accessibility is not granted, so typing is not captured.", systemImage: "exclamationmark.triangle").font(.callout) }
        }.foregroundStyle(.secondary)
    }
}

struct GoalRow: View {
    @ObservedObject var model: DayMapModel
    var goal: GoldfishGoal
    var compact = false
    var body: some View {
        let spans = model.spans(of: goal)
        Button { model.select("g\(goal.id)") } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(goal.title).font(.headline)
                    Spacer()
                    if let f = spans.first, let l = spans.last { Text("\(GoldfishReport.mins(model.goalMinutes(goal))) · \(DayMapStyle.range(f.start, l.end))").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
                if !goal.summary.isEmpty, !compact { Text(goal.summary).font(.callout).foregroundStyle(.secondary) }
                Flow {
                    Pill(text: DayMapStyle.label(goal.intent), color: DayMapStyle.intent(goal.intent))
                    if !goal.project.isEmpty { Pill(text: goal.project, color: DayMapStyle.kind(.project)) }
                    ForEach(Array(Set(spans.map(\.app))).sorted().prefix(4), id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.tool)) }
                    ForEach(goal.people.prefix(4), id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.person)) }
                }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - map

struct DayMapPane: View {
    @ObservedObject var model: DayMapModel
    var body: some View {
        DayMapCanvas(graph: model.graph, selection: $model.selection, showActivities: model.showActivities, fitToken: model.fitToken)
            .onChange(of: model.selection) { _, new in if new != nil { model.showInspector = true } }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 14) {
                    legend
                    Spacer()
                    Toggle("Activities", isOn: $model.showActivities).toggleStyle(.switch).controlSize(.small)
                    Button { model.fitToken += 1 } label: { Label("Fit", systemImage: "arrow.up.left.and.arrow.down.right") }.controlSize(.small).help("Fit the map to the window. Drag to move, scroll to zoom, double-click to fit.")
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.bar)
            }
    }
    private var legend: some View {
        HStack(spacing: 12) {
            legendDot(DayMapStyle.kind(.goal), "goals"); legendDot(DayMapStyle.kind(.project), "projects"); legendDot(DayMapStyle.kind(.ticket), "tickets & PRs"); legendDot(DayMapStyle.kind(.file), "files & docs"); legendDot(DayMapStyle.kind(.tool), "tools & pages"); legendDot(DayMapStyle.kind(.person), "people"); legendDot(DayMapStyle.kind(.channel), "channels")
        }.font(.caption).lineLimit(1)
    }
    private func legendDot(_ c: Color, _ t: String) -> some View { HStack(spacing: 5) { Circle().fill(c).frame(width: 8, height: 8); Text(t).foregroundStyle(.secondary) } }
}

// MARK: - goals

struct DayGoals: View {
    @ObservedObject var model: DayMapModel
    var body: some View {
        if model.goals.isEmpty { ContentUnavailableView("No goals yet", systemImage: "flag.checkered", description: Text("Goals appear once the day has a couple of activities.")) }
        else {
            List {
                ForEach(model.goals) { g in
                    DisclosureGroup {
                        if !g.summary.isEmpty { Text(g.summary).font(.callout).foregroundStyle(.secondary).padding(.vertical, 4) }
                        if !g.steps.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(g.steps.enumerated()), id: \.offset) { i, s in HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit(); Text(s) } }
                            }.font(.callout).padding(.vertical, 4)
                        }
                        ForEach(model.spans(of: g)) { sp in ActivityRow(model: model, span: sp) }
                    } label: { GoalRow(model: model, goal: g) }
                }
            }
        }
    }
}

struct ActivityRow: View {
    @ObservedObject var model: DayMapModel
    var span: GoldfishSpan
    var body: some View {
        Button { model.select("a\(span.id)") } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(DayMapStyle.time(span.start)).font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 58, alignment: .leading)
                Circle().fill(DayMapStyle.intent(span.intent)).frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(span.summary.isEmpty ? span.label : span.summary).lineLimit(2)
                    Text("\(span.label) · \(DayMapStyle.label(span.intent))\(span.project.isEmpty ? "" : " · \(span.project)")").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(GoldfishReport.mins(span.minutes)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// MARK: - timeline (Swift Charts)

struct DayTimeline: View {
    @ObservedObject var model: DayMapModel
    struct Bar: Identifiable { var id: Int64; var start: Date; var end: Date; var lane: String; var intent: String; var title: String }
    var body: some View {
        let g = model.graph
        let goalOf: [Int64: String] = Dictionary(uniqueKeysWithValues: (g?.goals ?? []).flatMap { gl in gl.spanIDs.map { ($0, gl.title) } })
        let bars = (g?.spans ?? []).map { sp in Bar(id: sp.id, start: Date(timeIntervalSince1970: sp.start), end: Date(timeIntervalSince1970: max(sp.end, sp.start + 60)), lane: goalOf[sp.id] ?? "Other", intent: sp.intent, title: sp.summary.isEmpty ? sp.label : sp.summary) }
        let lanes = model.goals.map(\.title) + (bars.contains { $0.lane == "Other" } ? ["Other"] : [])
        if bars.isEmpty { ContentUnavailableView("No activity yet", systemImage: "chart.bar.xaxis", description: Text("The timeline fills as the day is recorded.")) }
        else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    GroupBox {
                        Chart(bars) { b in
                            BarMark(xStart: .value("Start", b.start), xEnd: .value("End", b.end), y: .value("Goal", b.lane))
                                .foregroundStyle(DayMapStyle.intent(b.intent))
                                .cornerRadius(3)
                                .opacity(model.selection == nil || model.selection == "a\(b.id)" ? 1 : 0.45)
                        }
                        .chartYScale(domain: lanes)
                        .chartXAxis { AxisMarks(values: .stride(by: .hour)) { v in AxisGridLine(); AxisTick(); AxisValueLabel(format: .dateTime.hour()) } }
                        .chartYAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { Text(s).lineLimit(1).frame(maxWidth: 300, alignment: .trailing) } } } }
                        .frame(height: max(220, CGFloat(lanes.count) * 36 + 40))
                        .padding(8)
                    } label: { Label("Timeline", systemImage: "chart.bar.xaxis") }
                    if let ints = g?.intents {
                        GroupBox {
                            Flow { ForEach(ints, id: \.intent.rawValue) { i in Pill(text: i.intent.label, color: DayMapStyle.intent(i.intent.rawValue), detail: GoldfishReport.mins(i.minutes)) } }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                        } label: { Label("Intents", systemImage: "paintpalette") }
                    }
                    GroupBox {
                        VStack(spacing: 0) {
                            ForEach((g?.spans ?? []).sorted { $0.start < $1.start }) { sp in ActivityRow(model: model, span: sp).padding(.vertical, 4); Divider() }
                        }
                    } label: { Label("Activities", systemImage: "list.bullet") }
                }.padding(20)
            }
        }
    }
}

// MARK: - people & things (Table)

struct DayEntities: View {
    @ObservedObject var model: DayMapModel
    var kinds: [NodeKind]
    var title: String
    @State private var sort = [KeyPathComparator(\DayMapGraph.Node.minutes, order: .reverse)]
    var body: some View {
        let rows = model.nodes.filter { kinds.contains($0.kind) && ($0.minutes > 0 || $0.kind == .person) }.sorted(using: sort)
        if rows.isEmpty { ContentUnavailableView("Nothing here yet", systemImage: kinds.contains(.person) ? "person.2" : "shippingbox", description: Text("\(title) appear as the day is recorded.")) }
        else {
            Table(rows, selection: Binding(get: { model.selection.flatMap { s in rows.contains { $0.id == s } ? Set([s]) : [] } ?? [] }, set: { model.select($0.first) }), sortOrder: $sort) {
                TableColumn("Name") { n in HStack(spacing: 8) { Circle().fill(DayMapStyle.kind(n.kind)).frame(width: 8, height: 8); Text(n.label).lineLimit(1) } }.width(min: 180)
                TableColumn("Kind") { n in Text(n.kind.label).foregroundStyle(.secondary) }.width(90)
                TableColumn("Time", value: \.minutes) { n in Text(n.minutes > 0 ? GoldfishReport.mins(n.minutes) : "—").monospacedDigit() }.width(70)
                TableColumn("Seen in") { n in Text(n.apps.joined(separator: ", ")).foregroundStyle(.secondary).lineLimit(1) }
                TableColumn("Details") { n in Text(n.meta["channels"] ?? n.meta["url"] ?? n.meta["repo"] ?? n.meta["path"] ?? "").foregroundStyle(.secondary).lineLimit(1) }
            }
        }
    }
}

// MARK: - typed & copied

struct DayTyped: View {
    @ObservedObject var model: DayMapModel
    var body: some View {
        let rows = (model.graph?.inputs ?? []).filter { !DayMapParser.isChrome($0.input.text) }.sorted { $0.input.ts > $1.input.ts }
        if rows.isEmpty { ContentUnavailableView("Nothing typed or copied yet", systemImage: "keyboard", description: Text(TypingWatcher.trusted ? "Text you type and copy appears here with where it happened." : "Grant Accessibility in Settings → General → Day map to capture typing.")) }
        else {
            List(rows, id: \.id) { r in
                Button { model.select("a\(r.spanID)") } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(DayMapStyle.time(r.input.ts)).monospacedDigit()
                            Text("·"); Text(r.input.app)
                            Text("·"); Text(r.input.field == "copied" ? "copied" : r.input.field)
                            if !r.input.url.isEmpty { Text("·"); Text(r.input.url).lineLimit(1).truncationMode(.middle) }
                        }.font(.caption).foregroundStyle(.secondary)
                        Text(r.input.text).font(.system(.callout, design: .monospaced)).lineLimit(6).textSelection(.enabled)
                    }.padding(.vertical, 3).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - inspector

struct DayMapInspector: View {
    @ObservedObject var model: DayMapModel
    var body: some View {
        Group {
            if let n = model.node(model.selection) { details(n) }
            else { ContentUnavailableView("Nothing selected", systemImage: "cursorarrow.click", description: Text("Click a goal, an activity or a thing to see everything the map knows about it.")) }
        }
    }
    @ViewBuilder private func details(_ n: DayMapGraph.Node) -> some View {
        let rel = model.related(n.id)
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(n.kind == .activity ? DayMapStyle.intent(n.intent) : DayMapStyle.kind(n.kind)).frame(width: 9, height: 9)
                        Text(n.kind == .activity ? DayMapStyle.label(n.intent) : n.kind.label.capitalized).font(.caption).foregroundStyle(.secondary)
                        if n.hub { Text("· context").font(.caption).foregroundStyle(.tertiary) }
                    }
                    Text(n.kind == .activity ? (n.summary.isEmpty ? n.label : n.summary) : n.label).font(.title3.weight(.semibold)).textSelection(.enabled)
                    if n.kind == .activity { Text(n.label).foregroundStyle(.secondary) }
                }
            }
            Section("Details") {
                if n.minutes > 0 { LabeledContent("Time", value: GoldfishReport.mins(n.minutes)) }
                if n.first > 0 { LabeledContent(n.kind == .activity || n.kind == .goal ? "When" : "Seen", value: DayMapStyle.range(n.first, n.last)) }
                if !n.project.isEmpty { LabeledContent("Project", value: n.project) }
                if n.kind == .activity { LabeledContent("Confidence", value: "\(Int((n.confidence * 100).rounded()))%") }
                if !n.apps.isEmpty { LabeledContent(n.kind == .activity ? "App" : "Seen in", value: n.apps.joined(separator: ", ")) }
                ForEach(n.meta.sorted(by: { $0.key < $1.key }).filter { !$0.value.isEmpty && $0.key != "title" && $0.key != "app" }, id: \.key) { k, v in
                    if k == "url", let u = URL(string: v) { LabeledContent(k.capitalized) { Link(v, destination: u).lineLimit(1).truncationMode(.middle) } }
                    else { LabeledContent(k.capitalized, value: v) }
                }
            }
            if n.kind == .goal, let g = model.goals.first(where: { "g\($0.id)" == n.id }) {
                if !g.summary.isEmpty { Section("What happened") { Text(g.summary).textSelection(.enabled) } }
                if !g.steps.isEmpty { Section("Steps") { ForEach(Array(g.steps.enumerated()), id: \.offset) { i, s in HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit(); Text(s) } } } }
                if !g.people.isEmpty { Section("People") { Flow { ForEach(g.people, id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.person)) } } } }
                Section("Activities") { ForEach(model.spans(of: g)) { sp in ActivityRow(model: model, span: sp) } }
            }
            if n.kind == .activity {
                let goal = rel.first { $0.node.kind == .goal }
                if let goal { Section("Part of") { Button { model.select(goal.node.id) } label: { Pill(text: goal.node.label, color: DayMapStyle.kind(.goal)) }.buttonStyle(.plain) } }
                let flow = rel.filter { $0.rel == "next" || $0.rel == "pasted_into" }
                if !flow.isEmpty {
                    Section("Workflow") {
                        ForEach(flow, id: \.node.id) { r in
                            Button { model.select(r.node.id) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: r.outgoing ? "arrow.right" : "arrow.left").foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.node.summary.isEmpty ? r.node.label : r.node.summary).lineLimit(2)
                                        Text(r.rel == "pasted_into" ? (r.outgoing ? "copied here, pasted there" : "pasted here from there") : (r.outgoing ? "then" : "before")).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
                relatedSection("With", rel.filter { [.person, .channel].contains($0.node.kind) })
                relatedSection("About", rel.filter { [.ticket, .pr, .repo, .project, .doc, .file, .search, .topic, .page].contains($0.node.kind) })
                relatedSection("Commands", rel.filter { $0.node.kind == .command })
                relatedSection("Context", rel.filter { [.tool, .site, .org].contains($0.node.kind) })
                if !n.evidence.isEmpty { Section("Evidence") { ForEach(n.evidence, id: \.self) { Text($0).font(.system(.caption, design: .monospaced)).textSelection(.enabled) } } }
                let typed = (model.graph?.inputs ?? []).filter { "a\($0.spanID)" == n.id && !DayMapParser.isChrome($0.input.text) }.sorted { $0.input.ts < $1.input.ts }
                if !typed.isEmpty {
                    Section("Typed & copied here") {
                        ForEach(typed, id: \.id) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(DayMapStyle.time(r.input.ts)) · \(r.input.field == "copied" ? "copied" : r.input.field)").font(.caption).foregroundStyle(.secondary)
                                Text(r.input.text).font(.system(.caption, design: .monospaced)).lineLimit(8).textSelection(.enabled)
                            }
                        }
                    }
                }
                if let t = n.meta["title"], !t.isEmpty { Section("Window") { Text(t).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) } }
            }
            if n.kind != .activity && n.kind != .goal {
                relatedSection("Related", rel.filter { $0.node.kind != .activity })
                let acts = rel.filter { $0.node.kind == .activity }.compactMap { r in model.graph?.spans.first { "a\($0.id)" == r.node.id } }.sorted { $0.start < $1.start }
                Section("Activities (\(acts.count))") {
                    if acts.isEmpty { Text("Seen only as context").foregroundStyle(.secondary) }
                    ForEach(acts) { sp in ActivityRow(model: model, span: sp) }
                }
            }
        }
        .formStyle(.grouped)
    }
    @ViewBuilder private func relatedSection(_ title: String, _ items: [(node: DayMapGraph.Node, rel: String, outgoing: Bool)]) -> some View {
        if !items.isEmpty {
            Section(title) {
                Flow {
                    ForEach(items, id: \.node.id) { r in
                        Button { model.select(r.node.id) } label: {
                            Pill(text: r.node.label, color: DayMapStyle.kind(r.node.kind), detail: r.rel == "mentions" ? "mentioned" : r.rel == "in" ? "in" : r.rel == "on" ? "on" : nil)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - the window controller

@MainActor
final class DayMapWindowController: NSWindowController {
    let model: DayMapModel
    init(brain: Brain) {
        model = DayMapModel(brain: brain)
        let host = NSHostingController(rootView: DayMapRootView(model: model))
        let window = NSWindow(contentViewController: host)
        window.title = "Day Map"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .automatic
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 1320, height: 820))
        window.center()
        window.setFrameAutosaveName("DayMapWindow")
        super.init(window: window)
    }
    required init?(coder: NSCoder) { fatalError("not supported") }
    func show(day: Date? = nil, pane: DayMapModel.Pane? = nil, activate: Bool = true) {
        if let day { model.day = Calendar.current.startOfDay(for: day) }
        if let pane { model.pane = pane }
        model.reload()
        if activate { NSApp.activate(ignoringOtherApps: true); showWindow(nil); window?.makeKeyAndOrderFront(nil) }
        else { window?.orderFront(nil) }
    }
}
