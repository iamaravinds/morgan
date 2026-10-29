import AppKit
import SwiftUI

// The day map as a native window: a sidebar of views, the day's content in the middle, an inspector on the right.
// Standard macOS controls throughout; the memory map itself is the one dark surface.

@MainActor
final class DayMapModel: ObservableObject {
    enum Pane: String, CaseIterable, Identifiable {
        case overview, map, goals, agenda, people, things, typed
        case general, character, reminders, sounds, brain, memory, presets, fun, usage
        var id: String { rawValue }
        static let dayPanes: [Pane] = [.overview, .map, .goals, .agenda]
        static let contextPanes: [Pane] = [.people, .things, .typed]
        static let settingsPanes: [Pane] = [.general, .character, .reminders, .sounds, .brain, .usage, .memory, .presets, .fun]
        var isSettings: Bool { Pane.settingsPanes.contains(self) }
        var title: String {
            switch self { case .overview: return "Overview"; case .map: return "Memory map"; case .goals: return "Goals"; case .agenda: return "Agenda"
                          case .people: return "People"; case .things: return "Things"; case .typed: return "Typed & copied"
                          case .general: return "General"; case .character: return "Character"; case .reminders: return "Reminders"; case .sounds: return "Sounds"
                          case .brain: return "Brain"; case .memory: return "Memory"; case .presets: return "Presets"; case .fun: return "Fun"; case .usage: return "Usage" }
        }
        var symbol: String {
            switch self { case .overview: return "sun.horizon"; case .map: return "circle.hexagongrid"; case .goals: return "flag.checkered"; case .agenda: return "checklist"
                          case .people: return "person.2"; case .things: return "shippingbox"; case .typed: return "keyboard"
                          case .general: return "gearshape"; case .character: return "person.crop.square"; case .reminders: return "bell"; case .sounds: return "speaker.wave.2"
                          case .brain: return "brain"; case .memory: return "archivebox"; case .presets: return "text.bubble"; case .fun: return "sparkles"; case .usage: return "chart.pie" }
        }
    }
    struct Hit: Identifiable { var id: String; var day: String; var when: Double; var text: String; var detail: String; var typed: Bool }
    /// The stretch of time the one map is filtered to. Nodes keep their identity across scopes.
    enum Scope: String, CaseIterable, Identifiable {
        case day, week, month, all
        var id: String { rawValue }
        var title: String { switch self { case .day: return "Day"; case .week: return "Week"; case .month: return "Month"; case .all: return "All time" } }
    }
    struct History {
        struct Day: Identifiable { var id: String { day }; var day: String; var minutes: Double; var spans: [GoldfishSpan]; var goals: [(goal: GoldfishGoal, context: String)] }
        var total: Double; var first: Double; var last: Double; var days: [Day]
    }

    unowned let brain: Brain
    @Published var day = Calendar.current.startOfDay(for: Date())
    @Published var scope: Scope = .day
    @Published var graph: DayMapGraph?
    @Published var days: [String] = []
    @Published var pane: Pane = .overview
    @Published var selection: String?
    @Published var showInspector = true
    @Published var showContext = false
    @Published var query = ""
    @Published var hits: [Hit] = []
    @Published var thinking = false
    @Published var fitToken = 0
    @Published var agenda: [AgendaItem] = []
    @Published var planning = false
    @Published var plannedAt: Date?
    @Published var orbit = false
    @Published var flat = UserDefaults.standard.bool(forKey: "dayMapFlat") { didSet { UserDefaults.standard.set(flat, forKey: "dayMapFlat") } }
    private var timer: Timer?
    var isVisible: () -> Bool = { true }

    init(brain: Brain) {
        self.brain = brain
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshIfLive() } }   // a hop, not an assumption: the runtime's executor check crashed here once
    }
    deinit { timer?.invalidate() }

    var isToday: Bool { Calendar.current.isDateInToday(day) }
    var dayKey: String { GoldfishReport.dayFormat.string(from: day) }
    var store: GoldfishStore? { brain.goldfish.store }
    /// The time bounds of the current scope, ending at the end of the anchor day.
    var bounds: (Double, Double) {
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: day))!.timeIntervalSince1970
        switch scope {
        case .day: return GoldfishReport.dayBounds(day)
        case .week: return (end - 7 * 86400, end)
        case .month: return (end - 30 * 86400, end)
        case .all: return (0, end)
        }
    }
    var scopeTitle: String {
        let f = DateFormatter(); f.dateStyle = .full
        switch scope {
        case .day: return f.string(from: day)
        case .week: return "Seven days to \(f.string(from: day))"
        case .month: return "Thirty days to \(f.string(from: day))"
        case .all: return "Everything recorded"
        }
    }

    func reload() {
        if brain.goldfish.store == nil { brain.goldfish.start() }
        let b = bounds
        graph = brain.goldfish.graph(from: b.0, to: b.1)
        days = store?.days() ?? []
        if !days.contains(GoldfishReport.dayFormat.string(from: Date())) { days.insert(GoldfishReport.dayFormat.string(from: Date()), at: 0) }
        thinking = brain.goldfish.thinker.state.isThinking(dayKey)
        if scope == .day, let g = graph, g.spans.count >= 2, let store { brain.goldfish.thinker.think(day: day, store: store) }   // threads the day if something changed
        if let s = selection, graph?.nodes.contains(where: { $0.id == s }) != true { selection = nil }
    }
    private func refreshIfLive() {
        guard isVisible() else { return }
        let was = thinking
        thinking = brain.goldfish.thinker.state.isThinking(dayKey)
        if isToday || was != thinking { let b = bounds; graph = brain.goldfish.graph(from: b.0, to: b.1) }
    }
    func go(_ delta: Int) {
        let step = scope == .week ? 7 : scope == .month ? 30 : 1
        guard scope != .all, let d = Calendar.current.date(byAdding: .day, value: delta * step, to: day) else { return }
        day = Calendar.current.startOfDay(for: min(d, Date())); reload()
    }
    func go(to key: String) { if let d = GoldfishReport.dayFormat.date(from: key) { day = Calendar.current.startOfDay(for: d); scope = .day; reload() } }
    func set(scope: Scope) { self.scope = scope; reload() }

    // MARK: the agenda
    func loadAgenda() {
        guard let store else { return }
        agenda = store.agenda()
        plannedAt = store.agendaMeta("planned_at").flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
        planning = brain.goldfish.thinker.isPlanning
    }
    /// Plan now, or when the agenda is older than half an hour.
    func plan(force: Bool) {
        guard !planning, brain.goldfish.thinker.available else { return }
        if !force, let at = plannedAt, Date().timeIntervalSince(at) < 1800 { return }
        planning = true
        brain.goldfish.plan(force: force) { [weak self] _ in Task { @MainActor in self?.planning = false; self?.loadAgenda() } }
    }
    func setAgenda(_ item: AgendaItem, done: Bool? = nil, dismissed: Bool? = nil) { store?.setAgenda(id: item.id, done: done, dismissed: dismissed); loadAgenda() }
    /// Jump to the first goal or activity an agenda item cites.
    func open(source: String) {
        guard let ref = source.split(separator: ",").first?.trimmingCharacters(in: .whitespaces) else { return }
        if ref.hasPrefix("goal:"), let gid = Int64(ref.dropFirst(5)), let store {
            if let g = store.goals(from: "0000-00-00", to: "9999-12-31").first(where: { $0.id == gid }) { go(to: g.day); pane = .goals; select("g\(gid)") }
        } else if ref.hasPrefix("activity:"), let sid = Int64(ref.dropFirst(9)) { pane = .map; select("a\(sid)") }
    }
    /// Set an inferred reminder in Morgan, or add an inferred to-do to Morgan's list, so the pet nags about it too.
    func adopt(_ item: AgendaItem) {
        if item.kind == "reminder", item.due > 0 { _ = brain.memory.addReminder(item.title, at: Date(timeIntervalSince1970: item.due)) }
        else { brain.memory.addTodo(item.title) }
        brain.refreshTodos()
        objectWillChange.send()
    }
    /// Every action ever taken on a thing or person, newest day first: the activity, the action named, the other entities it touched.
    func timeline(of n: DayMapGraph.Node) -> [(day: String, actions: [DayMapGraph.ActionOn])] {
        guard let store, n.kind != .activity, n.kind != .goal else { return [] }
        let spans = store.spans(linkedTo: n.ref)
        guard !spans.isEmpty else { return [] }
        let a = spans.map(\.start).min()!, b = spans.map(\.end).max()! + 1
        let rows = store.entityRows(from: a, to: b)
        let byDay = Dictionary(grouping: spans) { GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: $0.start)) }
        return byDay.keys.sorted(by: >).map { day in
            let acts = byDay[day]!.sorted { $0.start < $1.start }.map { sp -> DayMapGraph.ActionOn in
                let others = rows.filter { e in e.id != n.ref && !e.kind.isContext && e.links.contains { $0.span == sp.id && $0.rel != "uses" && $0.rel != "context" } }
                    .map { DayMapGraph.Node(id: "e\($0.id)", kind: $0.kind, name: $0.name, label: $0.name, minutes: 0, first: 0, last: 0, intent: "", project: "", meta: [:], hub: false, ref: $0.id, summary: "", evidence: [], apps: [], confidence: 1) }
                return DayMapGraph.ActionOn(span: sp, action: sp.action(on: n.name) ?? (sp.shown), others: others)
            }
            return (day: day, actions: acts)
        }
    }
    /// Everything ever recorded about a thing or person, by day, regardless of the current scope.
    func history(of n: DayMapGraph.Node) -> History? {
        guard let store, n.kind != .activity, n.kind != .goal else { return nil }
        let spans = store.spans(linkedTo: n.ref)
        guard !spans.isEmpty else { return nil }
        let allGoals = store.goals(from: "0000-00-00", to: "9999-12-31")
        let spanIDs = Set(spans.map(\.id))
        let isPerson = n.kind == .person || n.kind == .channel
        let byDay = Dictionary(grouping: spans) { GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: $0.start)) }
        let days = byDay.keys.sorted(by: >).map { day -> History.Day in
            let sp = byDay[day]!.sorted { $0.start < $1.start }
            let goals = allGoals.filter { $0.day == day }.compactMap { g -> (goal: GoldfishGoal, context: String)? in
                if isPerson {
                    let hit = g.people.first { DayMapParser.sameName($0, n.name) } ?? g.contexts.keys.first { DayMapParser.sameName($0, n.name) }
                    guard let hit else { return nil }
                    return (g, g.contexts[hit] ?? g.summary)
                }
                return g.spanIDs.contains { spanIDs.contains($0) } ? (g, g.summary) : nil
            }
            return History.Day(day: day, minutes: sp.reduce(0) { $0 + $1.minutes }, spans: sp, goals: goals)
        }
        return History(total: spans.reduce(0) { $0 + $1.minutes }, first: spans.map(\.start).min() ?? 0, last: spans.map(\.end).max() ?? 0, days: days)
    }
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
            out.append(Hit(id: "a\(sp.id)", day: GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: sp.start)), when: sp.start, text: sp.shown,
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
    func select(_ id: String?) {
        // an activity from another day: jump the scope to that day so it is on the map
        if let id, node(id) == nil, id.hasPrefix("a"), let sid = Int64(id.dropFirst()), let sp = store?.span(sid) {
            day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: sp.start)); scope = .day; reload()
        }
        selection = id
        if id != nil { showInspector = true; if pane.isSettings { pane = .map } }
    }
    /// The goals that name a person (full name, first name, or a handle inside the name).
    func goalsNaming(_ name: String) -> [(goal: GoldfishGoal, context: String)] {
        return goals.compactMap { g in
            let hit = g.people.first { DayMapParser.sameName($0, name) } ?? g.contexts.keys.first { DayMapParser.sameName($0, name) }
            guard let hit else { return nil }
            return (g, g.contexts[hit] ?? g.contexts.first { DayMapParser.sameName($0.key, hit) }?.value ?? "")
        }
    }
    /// What you typed in the activities of a goal (messages, prompts), newest last.
    func said(in g: GoldfishGoal, limit: Int = 4) -> [TypedInput] {
        let ids = Set(g.spanIDs)
        var seen = Set<String>()
        return (graph?.inputs ?? []).filter { ids.contains($0.spanID) && $0.input.field != "copied" && !DayMapParser.isChrome($0.input.text) }.sorted { $0.input.ts < $1.input.ts }
            .filter { seen.insert(String($0.input.text.lowercased().prefix(40))).inserted }                      // the same message saved as it grew counts once
            .suffix(limit).map(\.input)
    }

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
    static func intent(_ raw: String) -> Color { Color(nsColor: DayMapPalette.intentColour(raw)) }
    static func kind(_ k: NodeKind) -> Color { Color(nsColor: DayMapPalette.colour(k)) }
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
                Section("Day map") {
                    ForEach(DayMapModel.Pane.dayPanes) { p in Label(p.title, systemImage: p.symbol).tag(p) }
                }
                Section("Context") {
                    ForEach(DayMapModel.Pane.contextPanes) { p in Label(p.title, systemImage: p.symbol).tag(p) }
                }
                Section("Settings") {
                    ForEach(DayMapModel.Pane.settingsPanes) { p in Label(p.title, systemImage: p.symbol).tag(p) }
                }
                Section("Days") {
                    ForEach(model.days, id: \.self) { d in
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
                .navigationTitle(model.pane.isSettings ? "\(model.brain.settings.petName) Settings" : "Day Map")
                .navigationSubtitle(model.pane.isSettings ? model.pane.title : subtitle)
                .onChange(of: model.scope) { _, _ in model.reload() }
                .inspector(isPresented: Binding(get: { model.showInspector && !model.pane.isSettings }, set: { model.showInspector = $0 })) {
                    DayMapInspector(model: model)
                        .inspectorColumnWidth(min: 260, ideal: 320, max: 420)
                }
                .toolbar { toolbar }
                .modifier(MapSearch(model: model))
                .onKeyPress(.escape) { model.select(nil); return .handled }
        }
        .frame(minWidth: 1040, minHeight: 680)
    }

    @ViewBuilder private var detail: some View {
        switch model.pane {
        case .overview: DayOverview(model: model)
        case .map: DayMapPane(model: model)
        case .goals: DayGoals(model: model)
        case .agenda: DayAgenda(model: model)
        case .people: DayEntities(model: model, kinds: [.person, .channel], title: "People and channels")
        case .things: DayEntities(model: model, kinds: [.project, .repo, .ticket, .pr, .doc, .file, .search, .topic, .page, .site, .tool], title: "Things")
        case .typed: DayTyped(model: model)
        case .general, .character, .reminders, .sounds, .brain, .memory, .presets, .fun, .usage: SettingsPane(pane: model.pane, brain: model.brain)
        }
    }
    private var subtitle: String {
        let active = model.graph.map { GoldfishReport.mins($0.spans.reduce(0) { $0 + $1.minutes }) } ?? "0m"
        return "\(model.scopeTitle) · \(active) active"
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if !model.pane.isSettings {
            ToolbarItemGroup(placement: .navigation) {
                Button { model.go(-1) } label: { Image(systemName: "chevron.left") }.help("Earlier").disabled(model.scope == .all)
                Button { model.go(1) } label: { Image(systemName: "chevron.right") }.help("Later").disabled(model.isToday || model.scope == .all)
                Button("Today") { model.go(to: GoldfishReport.dayFormat.string(from: Date())) }.disabled(model.isToday && model.scope == .day)
                Picker("Scope", selection: $model.scope) { ForEach(DayMapModel.Scope.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).help("One map over all time; this chooses how much of it is shown")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if model.thinking { ProgressView().controlSize(.small).help("The deep model is threading the day") }
                Button { model.rethink() } label: { Label("Rethink day", systemImage: "sparkles") }
                    .help(model.brain.goldfish.thinker.available ? "Thread the day again with the deep model" : "Needs a model: Settings → Brain")
                    .disabled(model.thinking || !model.brain.goldfish.thinker.available)
                Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }.help("Show or hide the inspector")
            }
        }
    }
    static func pretty(_ key: String) -> String {
        guard let d = GoldfishReport.dayFormat.date(from: key) else { return key }
        if Calendar.current.isDateInToday(d) { return "Today" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f.string(from: d)
    }
}

/// The map's search field, only on the day-map panes (it has nothing to search in Settings).
struct MapSearch: ViewModifier {
    @ObservedObject var model: DayMapModel
    func body(content: Content) -> some View {
        if model.pane.isSettings { content }
        else {
            content
                .searchable(text: $model.query, placement: .toolbar, prompt: "Ask the map…") {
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
    }
}

// MARK: - settings panes (the same forms, in the window)

struct SettingsPane: View {
    var pane: DayMapModel.Pane
    unowned let brain: Brain
    var body: some View {
        Group {
            switch pane {
            case .general: GeneralTab(settings: brain.settings, brain: brain)
            case .character: CharacterTab(settings: brain.settings)
            case .reminders: RemindersTab(settings: brain.settings, memory: brain.memory)
            case .sounds: SoundsTab(settings: brain.settings)
            case .brain: BrainTab(settings: brain.settings, brain: brain)
            case .memory: MemoryTab(settings: brain.settings, memory: brain.memory)
            case .presets: PresetsTab(settings: brain.settings, presets: brain.presets, brain: brain)
            case .fun: FunTab(settings: brain.settings, memory: brain.memory, brain: brain)
            case .usage: UsagePane(settings: brain.settings)
            default: EmptyView()
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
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
                        if !model.brain.settings.data.goldfishEnabled {
                            Text("The day map is off, so nothing new is being recorded.").foregroundStyle(.secondary)
                            Button("Turn on the day map") { model.brain.settings.data.goldfishEnabled = true; model.brain.goldfish.start(); model.reload() }
                        } else if let n = model.graph?.narrative, !n.isEmpty {
                            ForEach(Array(n.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, para in
                                let split = para.range(of: #"^\d{4}-\d{2}-\d{2}: "#, options: .regularExpression)
                                if let split {
                                    Text(DayMapRootView.pretty(String(para[para.startIndex..<para.index(split.upperBound, offsetBy: -2)]))).font(.subheadline.weight(.semibold)).padding(.top, 4)
                                    Text(String(para[split.upperBound...])).font(.body).lineSpacing(3).textSelection(.enabled)
                                } else { Text(para).font(.body).lineSpacing(3).textSelection(.enabled) }
                            }
                            Text(model.scope == .day ? "Threaded by the deep model" : "Each day, as the deep model threaded it").font(.caption).foregroundStyle(.secondary)
                        } else if (model.graph?.spans.isEmpty ?? true) {
                            Text(model.scope == .day ? "Nothing recorded for this day." : "Nothing recorded in this period.").foregroundStyle(.secondary)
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
                        if let g = model.graph {
                            let top = Array(g.entitiesByActivity.prefix(8))
                            if top.isEmpty { Text("Nothing acted on yet").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(top) { n in
                                    let acts = g.actions(on: n.id)
                                    Button { model.select(n.id) } label: {
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            Circle().fill(DayMapStyle.kind(n.kind)).frame(width: 7, height: 7)
                                            VStack(alignment: .leading, spacing: 1) {
                                                HStack(spacing: 6) { Text(n.label).font(.callout.weight(.medium)); Text("\(acts.count) action\(acts.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary) }
                                                if let last = acts.last { Text("\(DayMapStyle.time(last.span.start)) \(last.action)").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                            }
                                            Spacer()
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } label: { Label("Acted on", systemImage: "arrow.triangle.branch") }
                }
            }
            .padding(20)
        }
    }
    private var permissions: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !ScreenContext.hasCapturePermission() {
                HStack { Label("Screen Recording is not granted, so windows are read by title only.", systemImage: "exclamationmark.triangle").font(.callout)
                         Button("Grant…") { ScreenContext.requestCapturePermission(); if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(u) } }.controlSize(.small) }
            }
            if !TypingWatcher.trusted {
                HStack { Label("Accessibility is not granted, so typing is not captured.", systemImage: "exclamationmark.triangle").font(.callout)
                         Button("Grant…") { TypingWatcher.requestTrust() }.controlSize(.small) }
            }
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
                    if let f = spans.first, let l = spans.last { Text("\(GoldfishReport.mins(model.goalMinutes(goal))) · \(model.scope == .day ? "" : DayMapRootView.pretty(goal.day) + " ")\(DayMapStyle.range(f.start, l.end))").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
                if !goal.summary.isEmpty, !compact { Text(goal.summary).font(.callout).foregroundStyle(.secondary) }
                Flow {
                    Pill(text: DayMapStyle.label(goal.intent), color: DayMapStyle.intent(goal.intent))
                    if !goal.project.isEmpty { Pill(text: goal.project, color: DayMapStyle.kind(.project)) }
                    ForEach(Array(Set(spans.map(\.app))).sorted().prefix(4), id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.tool)) }
                    ForEach(goal.people.filter { !DayMapParser.notPeople.contains($0.lowercased()) }.prefix(4), id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.person)) }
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
        Group {
            if model.flat { DayMapFlat(graph: model.graph, selection: $model.selection, showContext: model.showContext, fitToken: model.fitToken) }
            else { DayMapCanvas(graph: model.graph, selection: $model.selection, showContext: model.showContext, orbit: model.orbit, fitToken: model.fitToken) }
        }
            .overlay { if model.graph?.spans.isEmpty ?? true { ContentUnavailableView(model.scope == .day ? "Nothing mapped for this day" : "Nothing mapped in this period", systemImage: "circle.hexagongrid", description: Text("The map fills as the day is recorded.")).foregroundStyle(.white) } }
            .onChange(of: model.selection) { _, new in if new != nil { model.showInspector = true } }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 14) {
                    Picker("View", selection: $model.flat) { Text("2D").tag(true); Text("3D").tag(false) }.pickerStyle(.segmented).controlSize(.small).frame(width: 110).labelsHidden()
                        .help("2D: every relation drawn flat, with light running along the links. 3D: orbit around any node.")
                    legend
                    Spacer()
                    Toggle("Everything", isOn: $model.showContext).toggleStyle(.switch).controlSize(.small).help("Off: the people you dealt with and the tools you worked in. On: also the tickets, pages, files and topics, folded where they repeat")
                    if !model.flat { Toggle("Turn", isOn: $model.orbit).toggleStyle(.switch).controlSize(.small).help("Turn the map slowly on its own") }
                    Button { model.fitToken += 1 } label: { Label("Fit", systemImage: "arrow.up.left.and.arrow.down.right") }.controlSize(.small)
                        .help(model.flat ? "Fit the map to the window (or double-click). Drag to move, scroll to zoom; hover a line for the action, click it to open that activity." : "Frame the whole map (or double-click). Drag to orbit, scroll to zoom, ⌥-drag to pan; click a node to orbit around it.")
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.bar)
            }
    }
    private var legend: some View {
        HStack(spacing: 12) {
            if model.showContext {
                legendDot(DayMapStyle.kind(.person), "people"); legendDot(DayMapStyle.kind(.tool), "tools"); legendDot(DayMapStyle.kind(.project), "projects"); legendDot(DayMapStyle.kind(.ticket), "tickets & PRs"); legendDot(DayMapStyle.kind(.file), "files & docs"); legendDot(DayMapStyle.kind(.page), "pages"); legendDot(DayMapStyle.kind(.channel), "channels")
                Text("· lines are your actions; thicker = more").foregroundStyle(.secondary)
            } else {
                legendDot(DayMapStyle.kind(.person), "people"); legendDot(DayMapStyle.kind(.tool), "tools")
                Text("· lines: what you did with whom, and where; thicker = more").foregroundStyle(.secondary)
            }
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
            let days = Dictionary(grouping: model.goals, by: \.day).sorted { $0.key > $1.key }
            List {
                ForEach(days, id: \.key) { day, goals in
                    Section {
                        ForEach(goals) { g in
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
                    } header: {
                        if model.scope != .day || days.count > 1 { Text("\(DayMapRootView.pretty(day)) · \(GoldfishReport.mins(goals.reduce(0) { $0 + model.goalMinutes($1) }))") }
                    }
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
                Text(model.scope == .day ? DayMapStyle.time(span.start) : DayMapRootView.pretty(GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: span.start))).prefix(10) + " " + DayMapStyle.time(span.start)).font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: model.scope == .day ? 58 : 118, alignment: .leading)
                Circle().fill(DayMapStyle.intent(span.intent)).frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(span.shown).lineLimit(2)
                    Text("\(span.label) · \(DayMapStyle.label(span.intent))\(span.project.isEmpty ? "" : " · \(span.project)")").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(GoldfishReport.mins(span.minutes)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// MARK: - agenda (to-dos, standing goals, reminders: inferred, and told to Morgan)

struct DayAgenda: View {
    @ObservedObject var model: DayMapModel
    @ObservedObject private var memory: MemoryStore
    init(model: DayMapModel) { self.model = model; self.memory = model.brain.memory }
    private func items(_ kind: String) -> [AgendaItem] { model.agenda.filter { $0.kind == kind } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("From everything recorded").font(.headline)
                        Text(model.plannedAt.map { "Inferred \($0.formatted(date: .abbreviated, time: .shortened))" } ?? (model.brain.goldfish.thinker.available ? "Not inferred yet" : "Needs a model: Settings → Brain")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.planning { ProgressView().controlSize(.small) }
                    Button { model.plan(force: true) } label: { Label("Refresh", systemImage: "sparkles") }.disabled(model.planning || !model.brain.goldfish.thinker.available)
                        .help("Read the last two weeks again and rebuild the agenda with the deep model")
                }
                section("To-dos", symbol: "checkmark.circle", inferred: items("todo"), yours: memory.openTodos.map { AgendaItem(id: -1, kind: "todo", title: $0.text, detail: "", status: "open", due: 0, source: "you", since: "", entity: "", done: $0.done, dismissed: false, updated: 0) },
                        empty: "No open to-dos inferred. Things you say you will do, approvals you wait on and PRs mid-way show up here.")
                section("Goals", symbol: "flag.checkered", inferred: items("goal"), yours: [], empty: "Standing goals appear once a few days of work are threaded.")
                section("Reminders", symbol: "bell", inferred: items("reminder"), yours: memory.data.reminders.map { AgendaItem(id: -1, kind: "reminder", title: $0.text + ($0.recurLabel.map { " (\($0))" } ?? ""), detail: "", status: "pending", due: $0.fireAt.timeIntervalSince1970, source: "you", since: "", entity: "", done: false, dismissed: false, updated: 0) },
                        empty: "No dated items found yet. Meetings, deploy days and deadlines mentioned in your work show up here.")
            }
            .padding(20)
        }
        .onAppear { model.loadAgenda(); model.plan(force: false) }
    }
    @ViewBuilder private func section(_ title: String, symbol: String, inferred: [AgendaItem], yours: [AgendaItem], empty: String) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 0) {
                if inferred.isEmpty && yours.isEmpty { Text(empty).foregroundStyle(.secondary).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(inferred.filter { !$0.done }) { row($0) }
                ForEach(yours) { row($0) }
                let done = inferred.filter(\.done)
                if !done.isEmpty {
                    DisclosureGroup("\(done.count) done") { ForEach(done) { row($0) } }.font(.caption).foregroundStyle(.secondary).padding(.top, 6)
                }
            }
        } label: { Label(title, systemImage: symbol) }
    }
    private func row(_ it: AgendaItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if it.kind != "goal" {
                Button { if it.source == "you" { if let t = memory.openTodos.first(where: { $0.text == it.title }) { memory.toggleTodo(id: t.id) } } else { model.setAgenda(it, done: !it.done) } } label: {
                    Image(systemName: it.done ? "checkmark.circle.fill" : "circle").foregroundStyle(it.done ? Color.accentColor : .secondary).font(.title3)
                }.buttonStyle(.plain).disabled(it.kind == "reminder" && it.source == "you").help(it.kind == "reminder" ? "" : "Mark done")
            } else { Circle().fill(statusColour(it.status)).frame(width: 9, height: 9).padding(.top, 7) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(it.title).font(.body.weight(it.kind == "goal" ? .semibold : .regular)).strikethrough(it.done).foregroundStyle(it.done ? .secondary : .primary)
                    if it.kind == "goal" { Pill(text: it.status, color: statusColour(it.status)) }
                    if it.status == "stale" && !it.done { Pill(text: "stale", color: .orange) }
                    if it.due > 0 { Pill(text: DayAgenda.due(it.due, time: it.kind == "reminder"), color: it.due < Date().timeIntervalSince1970 && !it.done ? .red : Color(nsColor: DayMapPalette.blue)) }
                    if it.source == "you" { Pill(text: "you told Morgan", color: Color(nsColor: DayMapPalette.gold)) }
                    if !it.entity.isEmpty { Pill(text: it.entity, color: Color(nsColor: DayMapPalette.ice)) }
                }
                if !it.detail.isEmpty { Text(it.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if it.kind == "goal", !it.since.isEmpty { Text("Since \(DayMapRootView.pretty(it.since))").font(.caption).foregroundStyle(.tertiary) }
            }
            Spacer(minLength: 8)
            if it.source != "you" {
                HStack(spacing: 6) {
                    if it.source.hasPrefix("goal:") || it.source.hasPrefix("activity:") { Button { model.open(source: it.source) } label: { Image(systemName: "arrow.up.right.square") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Open where this came from") }
                    if it.kind != "goal", !it.done { Button { model.adopt(it) } label: { Image(systemName: it.kind == "reminder" ? "bell.badge" : "plus.circle") }.buttonStyle(.plain).foregroundStyle(.secondary).help(it.kind == "reminder" ? "Set this reminder in Morgan" : "Add to Morgan's to-dos") }
                    Button { model.setAgenda(it, dismissed: true) } label: { Image(systemName: "xmark.circle") }.buttonStyle(.plain).foregroundStyle(.tertiary).help("Not relevant: hide it")
                }
            }
        }
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Divider() }
    }
    private func statusColour(_ s: String) -> Color { switch s { case "active": return .green; case "blocked": return .red; case "paused": return .orange; case "done": return .secondary; default: return .secondary } }
    static func due(_ t: Double, time: Bool) -> String {
        let d = Date(timeIntervalSince1970: t)
        let day = DayMapRootView.pretty(GoldfishReport.dayFormat.string(from: d))
        let cal = Calendar.current
        let label = cal.isDateInTomorrow(d) ? "Tomorrow" : day
        return time && (cal.component(.hour, from: d) != 0 || cal.component(.minute, from: d) != 0) ? "\(label) \(DayMapStyle.time(t))" : label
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
                TableColumn("Actions") { n in Text("\(model.graph?.actionCount(n.id) ?? 0)").monospacedDigit() }.width(60)
                TableColumn("Last action") { n in Text((model.graph?.actions(on: n.id).last).map { "\(DayMapStyle.time($0.span.start)) \($0.action)" } ?? "").foregroundStyle(.secondary).lineLimit(1) }
                TableColumn("Seen in") { n in Text(n.apps.joined(separator: ", ")).foregroundStyle(.secondary).lineLimit(1) }.width(110)
                TableColumn("Context") { n in Text(n.why.isEmpty ? ([n.meta["channels"], n.meta["domain"], n.meta["url"], n.meta["repo"], n.meta["path"]].compactMap { $0 }.first { !$0.isEmpty && $0 != "[link]" } ?? "") : n.why).foregroundStyle(.secondary).lineLimit(2) }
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
                        Spacer()
                        Button { model.select(nil) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).help("Clear the selection (Esc)")
                    }
                    Text(n.kind == .activity ? (n.summary.isEmpty ? n.label : n.summary) : n.label).font(.title3.weight(.semibold)).textSelection(.enabled)
                    if n.kind == .activity { Text(n.label).foregroundStyle(.secondary) }
                }
            }
            whySection(n, rel)
            Section("Details") {
                if n.minutes > 0 { LabeledContent("Time", value: GoldfishReport.mins(n.minutes)) }
                if n.first > 0 { LabeledContent(n.kind == .activity || n.kind == .goal ? "When" : "Seen", value: DayMapStyle.range(n.first, n.last)) }
                if !n.project.isEmpty { LabeledContent("Project", value: n.project) }
                if n.kind == .activity { LabeledContent("Confidence", value: "\(Int((n.confidence * 100).rounded()))%") }
                if !n.apps.isEmpty { LabeledContent(n.kind == .activity ? "App" : "Seen in", value: n.apps.joined(separator: ", ")) }
                ForEach(n.meta.sorted(by: { $0.key < $1.key }).filter { !$0.value.isEmpty && !["title", "app", "purpose"].contains($0.key) }, id: \.key) { k, v in
                    if k == "url", let u = URL(string: v) { LabeledContent(k.capitalized) { Link(v, destination: u).lineLimit(1).truncationMode(.middle) } }
                    else { LabeledContent(k.capitalized, value: v) }
                }
            }
            if n.kind == .goal, let g = model.goals.first(where: { "g\($0.id)" == n.id }) {
                if !g.summary.isEmpty { Section("What happened") { Text(g.summary).textSelection(.enabled) } }
                if !g.steps.isEmpty { Section("Steps") { ForEach(Array(g.steps.enumerated()), id: \.offset) { i, s in HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit(); Text(s) } } } }
                let people = g.people.filter { !DayMapParser.notPeople.contains($0.lowercased()) }
                if !people.isEmpty { Section("People") { Flow { ForEach(people, id: \.self) { Pill(text: $0, color: DayMapStyle.kind(.person)) } } } }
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
                let days = model.timeline(of: n)
                let total = days.flatMap(\.actions).count
                if let h = model.history(of: n) {
                    Section("Timeline · \(total) action\(total == 1 ? "" : "s") over \(h.days.count) day\(h.days.count == 1 ? "" : "s")") {
                        LabeledContent("Time with it", value: GoldfishReport.mins(h.total))
                        LabeledContent("First", value: DayMapRootView.pretty(GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: h.first))) + " " + DayMapStyle.time(h.first))
                        LabeledContent("Last", value: DayMapRootView.pretty(GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: h.last))) + " " + DayMapStyle.time(h.last))
                    }
                }
                ForEach(days, id: \.day) { d in
                    Section(DayMapRootView.pretty(d.day)) {
                        ForEach(d.actions) { a in
                            Button { model.select("a\(a.span.id)") } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(spacing: 2) { Circle().fill(DayMapStyle.intent(a.span.intent)).frame(width: 8, height: 8).padding(.top, 5); Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 1).frame(maxHeight: .infinity) }
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(DayMapStyle.time(a.span.start)).font(.caption).foregroundStyle(.secondary).monospacedDigit(); Text(a.action).font(.callout) }
                                        if !a.others.isEmpty { Flow { ForEach(a.others.prefix(5)) { o in Button { model.select(o.id) } label: { Pill(text: o.label, color: DayMapStyle.kind(o.kind)) }.buttonStyle(.plain) } } }
                                    }
                                    Spacer(minLength: 0)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if days.isEmpty { Section("Timeline") { Text("Seen only as context").foregroundStyle(.secondary) } }
                relatedSection("Related", rel.filter { $0.node.kind != .activity && !$0.node.kind.isContext })
            }
        }
        .formStyle(.grouped)
    }
    /// The context, first: why this was happening and who it was with. Always shown for activities, goals and people.
    @ViewBuilder private func whySection(_ n: DayMapGraph.Node, _ rel: [(node: DayMapGraph.Node, rel: String, outgoing: Bool)]) -> some View {
        let people = rel.filter { [.person, .channel].contains($0.node.kind) }
        let isPerson = n.kind == .person || n.kind == .channel
        if n.kind == .activity || n.kind == .goal || isPerson {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: isPerson ? "bubble.left.and.bubble.right" : "quote.bubble").foregroundStyle(Color.accentColor)
                        Text(isPerson ? "What you were about" : "Why").font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                    }
                    if isPerson {
                        let threads = model.goalsNaming(n.name)
                        if threads.isEmpty && n.why.isEmpty {
                            Text("Seen in \(n.apps.isEmpty ? "the day" : n.apps.joined(separator: ", ")); the deep model has not said what it was about yet.").foregroundStyle(.secondary)
                        } else {
                            ForEach(threads, id: \.goal.id) { t in
                                VStack(alignment: .leading, spacing: 4) {
                                    Button { model.select("g\(t.goal.id)") } label: { Text(t.goal.title).font(.subheadline.weight(.semibold)) }.buttonStyle(.plain)
                                    Text(t.context.isEmpty ? t.goal.summary : t.context).font(.body)
                                    let said = model.said(in: t.goal)
                                    if !said.isEmpty { ForEach(Array(said.enumerated()), id: \.offset) { _, i in Text("“\(i.text.replacingOccurrences(of: "\n", with: " ").prefix(160))”").font(.callout).foregroundStyle(.secondary) } }
                                }
                            }
                        }
                    } else {
                        Text(n.why.isEmpty ? (n.kind == .goal ? "Not threaded yet." : "Not clear from the evidence yet; the purpose arrives when the models have read this activity.") : n.why)
                            .font(.body).foregroundStyle(n.why.isEmpty ? .secondary : .primary).textSelection(.enabled)
                        if n.kind == .activity, let p = n.meta["purpose"], !p.isEmpty, p != n.why { Text("Toward: \(p)").font(.callout).foregroundStyle(.secondary) }
                        if !people.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("With").font(.caption).foregroundStyle(.secondary)
                                Flow { ForEach(people, id: \.node.id) { r in Button { model.select(r.node.id) } label: { Pill(text: r.node.label, color: DayMapStyle.kind(r.node.kind)) }.buttonStyle(.plain) } }
                            }
                        } else if n.kind == .activity { Text("With no one: solo work.").font(.caption).foregroundStyle(.tertiary) }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.accentColor.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor.opacity(0.25)))
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
        }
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

/// Morgan's one window (day map and settings). Morgan is an accessory app, with no Dock icon, so the pet can float over
/// everything; an accessory's windows are allowed onto other apps' full-screen Spaces, which is exactly where this one must
/// never land. So while the window is open Morgan is a regular app: macOS switches to the window's own Space instead of
/// laying it over whatever is full screen, the green button gives it a full screen of its own, and the Dock and ⌘-tab show
/// it. Closing the window turns Morgan back into the desk buddy.
@MainActor
final class DayMapWindowController: NSWindowController, NSWindowDelegate {
    let model: DayMapModel
    init(brain: Brain) {
        model = DayMapModel(brain: brain)
        let host = NSHostingController(rootView: DayMapRootView(model: model))
        defer { model.isVisible = { [weak self] in self?.window?.isVisible ?? false } }
        let window = NSWindow(contentViewController: host)
        window.title = "Morgan"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .automatic
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenPrimary]      // a desktop window, never an overlay on another app's full screen
        window.tabbingMode = .disallowed
        window.animationBehavior = .documentWindow
        window.setContentSize(NSSize(width: 1320, height: 820))
        window.center()
        window.setFrameAutosaveName("MorganWindow")
        super.init(window: window)
        window.delegate = self
    }
    required init?(coder: NSCoder) { fatalError("not supported") }
    func show(day: Date? = nil, pane: DayMapModel.Pane? = nil, activate: Bool = true) {
        if let day { model.day = Calendar.current.startOfDay(for: day) }
        if let pane { model.pane = pane }
        model.reload()
        guard let window else { return }
        if !window.isVisible, !window.isMiniaturized { place(window) }
        guard activate else { window.orderFrontRegardless(); return }                        // quiet (snapshots): shown without taking focus
        NSApp.setActivationPolicy(.regular)
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil) }   // activation right after a policy change needs the next turn of the loop
    }
    /// On the display the pointer is on, unless the remembered frame is already there.
    private func place(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        guard !area.intersects(window.frame) else { return }
        var f = window.frame
        f.size = NSSize(width: min(f.width, area.width - 40), height: min(f.height, area.height - 40))
        f.origin = NSPoint(x: area.midX - f.width / 2, y: area.midY - f.height / 2)
        window.setFrame(f, display: false)
    }
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)                                                  // back to the desk buddy: no Dock icon, nothing in ⌘-tab
    }
}
