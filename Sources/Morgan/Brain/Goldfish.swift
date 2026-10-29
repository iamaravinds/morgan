import AppKit

/// The day map: Morgan watches what you are doing, not just which app is open. Every 30 seconds, when you're active and
/// the front app is one of your daily ones, it reads the window title and (with Screen Recording) the text on screen,
/// both redacted at the source, and *reads* the window (DayMapParser): which activity this is, what it is about, and a
/// first guess at why. The sample folds into the current activity or starts a new one. What you type and copy joins
/// the activity it happened in. Closed activities get a sharper summary from the everyday model; the day gets threaded
/// into goals by the deep model; the day map window shows it all. Screen text itself is never written anywhere.
@MainActor
final class Goldfish {
    unowned let brain: Brain
    private(set) var store: GoldfishStore?
    private(set) lazy var thinker: DayMapThinker = { let t = DayMapThinker(brain: brain); t.log = { [weak self] m in self?.log(m) }; return t }()
    private var nextSample = Date.distantPast
    private var busy = false
    private var busySince: Date?
    private let typing = TypingWatcher()
    private(set) lazy var promises: PromiseWatcher = { let p = PromiseWatcher(brain: brain); p.log = { [weak self] m in self?.log(m) }; return p }()
    private var clipCount = NSPasteboard.general.changeCount
    private var knownProjects: Set<String> = []

    /// The activity being built.
    private struct Open {
        var id: Int64
        var reading: Reading
        var title: String
        var start: Date
        var last: Date
        var texts: [String] = []          // redacted screen lines, kept only until the span closes (for the LLM)
        var typed: [String] = []          // what you typed or copied here (scrubbed)
        var context: [String] = []        // what was on the other displays (scrubbed titles)
        var evidence: [String]
        var samples = 1
    }
    private var open: Open?

    init(brain: Brain) { self.brain = brain }
    /// A small log next to the database (daymap.log, truncated past 256 KB), so a normally launched Morgan can be diagnosed.
    static let logFile = Settings.dir.appendingPathComponent("daymap.log")
    func log(_ m: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let line = "\(f.string(from: Date())) \(m)\n"
        if ProcessInfo.processInfo.environment["MORGAN_PROFILE"] != nil { fputs("[daymap] " + line, stderr) }
        if let h = try? FileHandle(forWritingTo: Goldfish.logFile) {
            if (try? h.seekToEnd()) ?? 0 > 1_000_000 {                                        // roll over: one older log kept beside it
                try? h.close()
                let older = Goldfish.logFile.deletingPathExtension().appendingPathExtension("log.1")
                try? FileManager.default.removeItem(at: older); try? FileManager.default.moveItem(at: Goldfish.logFile, to: older)
                try? Data(line.utf8).write(to: Goldfish.logFile); return
            }
            h.write(Data(line.utf8)); try? h.close()
        } else { try? Data(line.utf8).write(to: Goldfish.logFile) }
    }

    var settings: Settings { brain.settings }
    var enabled: Bool { settings.data.goldfishEnabled }

    func start() {
        guard enabled else { return }
        if store == nil {
            store = GoldfishStore()
            log(store == nil ? "store failed to open" : "store open (vec: \(store!.vecOK))")
            knownProjects = store?.knownProjects() ?? []
        }
        if !settings.data.goldfishAskedPermission, !ScreenContext.hasCapturePermission() {
            settings.data.goldfishAskedPermission = true
            CGRequestScreenCaptureAccess()
        }
    }
    func stop() { closeSpan(at: Date()) }

    /// Heartbeat (once a second).
    private var ticks = 0
    func tick(now: Date) {
        ticks += 1
        if ticks == 1 || ticks % 600 == 0 { log("tick #\(ticks) enabled=\(enabled) inputs=\(settings.data.goldfishInputs) clipboard=\(settings.data.goldfishClipboard) ax=\(TypingWatcher.trusted) llm=\(thinker.available)") }
        guard enabled else { if open != nil { stop() }; return }
        if store == nil { start() }
        typingTick(now: now)
        clipboardTick(now: now)
        if ticks % 1200 == 0, let store { thinker.think(day: now, store: store); thinker.plan(store: store, memory: brain.memory) }   // every 20 min: thread the day; refresh the agenda when it is old
        if ticks == 30 || ticks % 21600 == 0, let store { log("tidy: \(store.tidy())") }     // once at start and every six hours: merge, drop junk
        if ticks == 150 || ticks % 21600 == 0, settings.data.lastMaintenance.prefix(10) != GoldfishReport.dayFormat.string(from: now) { _ = maintain() }   // once a day: retention, archives, compaction
        if ticks % 3600 == 0 { log("mem: \(Goldfish.residentMB()) MB resident") }
        if ticks == 90 { _ = backfill() }                                                           // a minute after launch: read what was missed
        if busy, let since = busySince, now.timeIntervalSince(since) > 15 { log("watchdog: a window read never came back; resetting"); busy = false }
        guard now >= nextSample, !busy else { return }
        nextSample = now.addingTimeInterval(Double(max(10, settings.data.goldfishIntervalSeconds)))
        // away from the keyboard: close whatever was open and wait
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if idle > 90 { closeSpan(at: now.addingTimeInterval(-idle)); return }
        sample(at: now)
    }

    // MARK: what you type and copy

    /// What you type: once a second while active, read the focused field; save when you pause, submit or move on.
    private func typingTick(now: Date) {
        guard settings.data.goldfishInputs, let store else { return }
        if !TypingWatcher.trusted {
            if !settings.data.goldfishAskedAccessibility { settings.data.goldfishAskedAccessibility = true; TypingWatcher.requestTrust(); log("asked for Accessibility") }
            return
        }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard idle < 20 else { return }
        if typing.onSent == nil { typing.onSent = { [weak self] i in self?.sent(i) } }
        typing.tick(now: now, excludingPID: getpid()) { [weak self] input, replacing in
            guard let self else { return 0 }
            var clean = input
            clean.text = DayMapParser.stripWrappers(PIIRedactor.scrub(input.text, keepHandles: true))                 // @names are people, which the map is for
            guard !DayMapParser.isChrome(clean.text), clean.text != clean.window, !DayMapParser.isShellNoise(clean.text, app: clean.app) else { return replacing }   // footers, titles, shell prompts: not content
            if open == nil { openTypingSpan(app: clean.app, window: clean.window, url: clean.url, at: now) }
            let v = GoldfishText.embed([clean.app, clean.field, clean.window, clean.text].joined(separator: " "))
            let id = store.saveInput(clean, replacing: replacing, spanID: open?.id ?? 0, vector: v)
            if replacing == 0 { log("typed in \(clean.app) · \(clean.field): \(clean.text.prefix(60))") }
            attach(text: clean.text, url: clean.url, field: clean.field)                 // a longer version replaces what the shorter one implied
            return id
        }
    }

    /// What you copy: every clipboard change with text becomes an entry ("copied"), with the app and window it came from.
    /// Not from sensitive apps or windows, not anything that looks like a secret, and scrubbed like everything else.
    private func clipboardTick(now: Date) {
        guard settings.data.goldfishClipboard, let store else { return }
        let pb = NSPasteboard.general
        guard pb.changeCount != clipCount else { return }
        clipCount = pb.changeCount
        guard var text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
        if text.count > 4000 { text = String(text.prefix(4000)) }
        let win = ScreenContext.frontWindow(excludingPID: getpid())
        let app = win?.owner ?? NSWorkspace.shared.frontmostApplication?.localizedName ?? "an app"
        let title = win?.title ?? ""
        if PIIRedactor.isSensitive(app: app, title: title, blocked: []) { return }
        if Goldfish.looksSecret(text) { log("copied: skipped (looks like a secret)"); return }
        let clean = PIIRedactor.scrub(text, keepHandles: true)
        if open == nil { openTypingSpan(app: app, window: PIIRedactor.scrub(title), url: "", at: now) }
        let input = TypedInput(ts: now.timeIntervalSince1970, app: app, window: PIIRedactor.scrub(title), field: "copied", url: "", text: clean)
        let v = GoldfishText.embed([app, "copied", title, clean].joined(separator: " "))
        _ = store.saveInput(input, replacing: 0, spanID: open?.id ?? 0, vector: v)
        log("copied in \(app): \(clean.prefix(60))")
        attach(text: "copied: " + clean, url: "", field: "copied")
    }
    /// Typed or copied text joins the open activity: re-read the window with it, link what it mentions, keep it as evidence.
    /// A message left a field: scrubbed like everything typed, then read for a promise with a time in it.
    private func sent(_ i: TypedInput) {
        guard settings.data.goldfishPromises, !DayMapParser.isChrome(i.text) else { return }
        var clean = i
        clean.text = DayMapParser.stripWrappers(PIIRedactor.scrub(i.text, keepHandles: true))
        promises.consider(clean)
    }
    private func attach(text: String, url: String, field: String) {
        guard var o = open, let store else { return }
        o.typed.append(text)
        let r = DayMapParser.read(app: o.reading.app, title: o.title, url: url, lines: [], typed: [text], knownProjects: knownProjects)
        for e in r.entities where e.kind == .search { store.dropPrefixSearches(span: o.id, of: e.name) }
        store.record(r, on: o.id)
        for e in r.evidence where !o.evidence.contains(e) && o.evidence.count < 12 { o.evidence.append(e) }
        if o.reading.project.isEmpty, !r.project.isEmpty { o.reading.project = r.project }
        if r.confidence > o.reading.confidence, r.intent != .unknown { o.reading.intent = r.intent; o.reading.confidence = r.confidence }
        open = o
        store.updateSpan(o.id, intent: o.reading.intent.rawValue, project: o.reading.project, confidence: o.reading.confidence, evidence: o.evidence)
    }
    /// Typing or copying in an app with no activity open is an activity in itself: start one so the text and what it
    /// mentions have somewhere to live; the next screen sample extends or closes it like any other.
    private func openTypingSpan(app: String, window: String, url: String, at now: Date) {
        guard let store else { return }
        let r = DayMapParser.read(app: app, title: window, url: url, lines: [], typed: [], knownProjects: knownProjects)
        let id = store.openSpan(start: now.timeIntervalSince1970, title: window, reading: r)
        open = Open(id: id, reading: r, title: window, start: now, last: now, evidence: r.evidence)
        store.record(r, on: id)
        store.setVector(span: id, GoldfishText.embed(r.label))
        log("typing span opened: \(r.label)")
    }

    /// One long run of letters and digits with no spaces (a token, a key, a password) is not context; leave it alone.
    nonisolated static func looksSecret(_ t: String) -> Bool {
        guard !t.contains(" "), t.count >= 20 else { return false }
        let letters = t.filter(\.isLetter).count, digits = t.filter(\.isNumber).count
        return letters > 0 && digits > 0 && Double(letters + digits) / Double(t.count) > 0.9 && !t.contains("/") && !t.contains(".")
    }

    // MARK: Claude Code sessions (from the hooks)

    /// What you asked Claude Code, and what it finished, are activity in their own right: the prompt is the clearest
    /// statement of intent the map ever gets.
    func noteClaude(event e: ClaudeEvent) {
        guard enabled, let store, !e.project.isEmpty else { return }
        let project = e.project.lowercased()
        knownProjects.insert(project)
        let termApp = Brain.terminalName(e.term) ?? "Warp"
        let now = Date()
        switch e.event {
        case "UserPromptSubmit":
            guard !e.prompt.isEmpty, !DayMapParser.isInjected(e.prompt) else { return }   // the prompt itself, never Claude's reply or a system notice
            let prompt = DayMapParser.stripWrappers(PIIRedactor.scrub(e.prompt, keepHandles: true))
            let sameSession = open.map { $0.reading.family == .claudeCode && ($0.reading.project.lowercased() == project || $0.reading.cleanTitle == "claude:\(project)") } ?? false
            if !sameSession {
                if open != nil { closeSpan(at: now) }
                openTypingSpan(app: termApp, window: "✳ \(e.project)", url: e.cwd, at: now)
            }
            guard let spanID = open?.id else { return }
            let input = TypedInput(ts: now.timeIntervalSince1970, app: "Claude Code", window: e.project, field: "prompt", url: e.cwd, text: prompt)
            _ = store.saveInput(input, replacing: 0, spanID: spanID, vector: GoldfishText.embed("Claude Code \(e.project) \(prompt)"))
            attach(text: prompt, url: "", field: "prompt")
            log("claude prompt in \(e.project): \(prompt.prefix(60))")
        case "Stop":
            guard !e.snippet.isEmpty, var o = open, o.reading.family == .claudeCode else { return }
            let said = "Claude: " + PIIRedactor.scrub(e.snippet).replacingOccurrences(of: "\n", with: " ").prefix(140)
            if !o.evidence.contains(said), o.evidence.count < 12 { o.evidence.append(said); open = o; store.updateSpan(o.id, evidence: o.evidence) }
        default: break
        }
    }

    // MARK: the screen

    /// One sample now, idle or not (`day map now`).
    func sampleNow() { if store == nil { start() }; sample(at: Date()) }

    private func sample(at now: Date) {
        let win = ScreenContext.frontWindow(excludingPID: getpid())
        let app = win?.owner ?? NSWorkspace.shared.frontmostApplication?.localizedName ?? ScreenContext.frontApp().name
        let title = win?.title ?? ""
        log("sample: app=\(app) title=\(title.prefix(40)) window=\(win == nil ? "none" : "ok") watched=\(watches(app)) sensitive=\(PIIRedactor.isSensitive(app: app, title: title, blocked: [])) perm=\(ScreenContext.hasCapturePermission())")
        guard watches(app) else { closeSpan(at: now); return }
        if PIIRedactor.isSensitive(app: app, title: title, blocked: []) { closeSpan(at: now); return }     // sign-in, banking, passwords: never
        for s in brain.claudeSessions.values { knownProjects.insert(s.project.lowercased()) }
        // the other monitors: the frontmost window on each, as context (watched apps only, titles scrubbed)
        let others = ScreenContext.topWindowPerDisplay(excludingPID: getpid())
            .filter { $0.owner != app || $0.title != title }
            .filter { watches($0.owner) && !PIIRedactor.isSensitive(app: $0.owner, title: $0.title, blocked: []) }
            .map { PIIRedactor.scrub("\($0.owner): \($0.title)") }
        busy = true; busySince = now
        brain.readFrontWindow(win: win, app: app, title: title) { [weak self] snap in
            guard let self else { return }
            busy = false; busySince = nil
            log("read: sensitive=\(snap.sensitive) lines=\(snap.text.count) context=\(others.count)")
            guard !snap.sensitive else { closeSpan(at: now); return }
            ingest(snap, context: others, at: now)
        }
    }

    private func watches(_ app: String) -> Bool {
        let a = app.lowercased()
        return settings.goldfishAppList.contains { !$0.isEmpty && a.contains($0.lowercased()) }
    }

    /// Every sample shows a short fast spin with a touch of red, nothing more. Not while asleep, travelling, mid-scene
    /// or while the bubble is busy with something else.
    private func flash() {
        guard settings.data.goldfishAnnounce, !settings.data.atHome, let pet = brain.pet, !pet.vm.sleeping, !pet.travelling, !pet.vm.isPlayingTrick, pet.bubble.mode == .hidden else {
            log("flash skipped (home=\(settings.data.atHome) sleeping=\(brain.pet?.vm.sleeping ?? false) travelling=\(brain.pet?.travelling ?? false) playing=\(brain.pet?.vm.isPlayingTrick ?? false) bubble=\(String(describing: brain.pet?.bubble.mode)))"); return
        }
        pet.vm.play(holo: HoloActions.workLogScene(announce: true))
    }

    /// Fold one sample into the open activity, or close it and start another.
    private func ingest(_ snap: ScreenSnapshot, context: [String], at now: Date) {
        guard let store else { log("ingest: no store"); return }
        flash()
        let r = DayMapParser.read(app: snap.app, title: snap.windowTitle, lines: snap.text, typed: [], knownProjects: knownProjects)
        if !r.project.isEmpty { knownProjects.insert(r.project.lowercased()) }
        if var o = open {
            let same = DayMapParser.sameActivity(o.reading, r)
            let recent = now.timeIntervalSince(o.last) < 240
            if recent && same {
                o.last = now; o.samples += 1
                if !snap.windowTitle.isEmpty { o.title = snap.windowTitle }
                if o.texts.count < 30 { o.texts += snap.text.filter { !DayMapParser.isChrome($0) }.prefix(8) }
                for c in context where !o.context.contains(c) && o.context.count < 6 { o.context.append(c) }
                for e in r.evidence where !o.evidence.contains(e) && o.evidence.count < 12 { o.evidence.append(e) }
                if r.confidence > o.reading.confidence || (r.intent == .debugging && o.reading.intent != .debugging) { o.reading.intent = r.intent; o.reading.confidence = max(o.reading.confidence, r.confidence) }
                if o.reading.project.isEmpty, !r.project.isEmpty { o.reading.project = r.project }
                open = o
                store.record(r, on: o.id)
                store.addSample(ts: now.timeIntervalSince1970, app: snap.app, title: snap.windowTitle, spanID: o.id)
                store.updateSpan(o.id, end: now.timeIntervalSince1970, title: o.title, intent: o.reading.intent.rawValue, project: o.reading.project, confidence: o.reading.confidence, evidence: o.evidence, samples: o.samples)
                return
            }
            closeSpan(at: o.last)
        }
        let id = store.openSpan(start: now.timeIntervalSince1970, title: snap.windowTitle, reading: r)
        open = Open(id: id, reading: r, title: snap.windowTitle, start: now, last: now, texts: Array(snap.text.filter { !DayMapParser.isChrome($0) }.prefix(8)), context: Array(context.prefix(6)), evidence: r.evidence)
        store.record(r, on: id)
        store.addSample(ts: now.timeIntervalSince1970, app: snap.app, title: snap.windowTitle, spanID: id)
        let v = GoldfishText.embed(([r.label, r.project] + r.evidence.prefix(4)).joined(separator: " "))
        store.updateSpan(id, end: now.timeIntervalSince1970, vector: v)
        store.setVector(span: id, v)
        log("activity: \(r.label) [\(r.intent.rawValue) \(Int(r.confidence * 100))%]\(r.project.isEmpty ? "" : " in \(r.project)")")
    }

    /// Finish the open activity: embed it and hand it to the everyday model for a sharper summary and purpose.
    private func closeSpan(at end: Date) {
        guard let o = open, let store else { return }
        open = nil
        let endTs = max(end, o.start).timeIntervalSince1970
        let v = GoldfishText.embed(([o.reading.label, o.reading.project] + o.evidence.prefix(6)).joined(separator: " "))
        store.updateSpan(o.id, end: endTs, title: o.title, intent: o.reading.intent.rawValue, project: o.reading.project, confidence: o.reading.confidence, evidence: o.evidence, vector: v, samples: o.samples)
        store.setVector(span: o.id, v)
        if let sp = store.span(o.id) { thinker.enrich(sp, typed: o.typed, context: o.context + o.texts.prefix(12), store: store) }
    }

    // MARK: the day, for the bubble and the tools

    func graph(for day: Date) -> DayMapGraph? { store.map { GoldfishReport.graph(for: day, store: $0) } }
    func graph(from: Double, to: Double) -> DayMapGraph? { store.map { GoldfishReport.graph(from: from, to: to, store: $0) } }
    func spans(for day: Date) -> [GoldfishSpan] { graph(for: day)?.spans ?? [] }
    func report(for day: Date) -> String { graph(for: day)?.text() ?? "The day map is off." }
    /// "When did I work on X?": the nearest activities to a question, from the vector table.
    func recall(_ query: String, k: Int = 8) -> [(GoldfishSpan, Double)] {
        guard let store else { return [] }
        return store.nearestSpans(GoldfishText.embed(query), k: k).compactMap { hit in store.span(hit.0).map { ($0, hit.1) } }
    }
    /// The day as a formation for MORGAN's own dots: goals round the centre, their things round them.
    func mapShape(for day: Date) -> HoloShape? {
        guard let g = graph(for: day), !g.spans.isEmpty else { return nil }
        let pts = g.mapPoints()
        return pts.isEmpty ? nil : .points(HoloPointSet(id: "daymap-\(g.date)-\(g.spans.count)", pts: pts, flat: true))
    }
    /// A short spoken version: the top goals with minutes.
    func spoken(for day: Date) -> String? { graph(for: day)?.spoken() }

    /// Re-read every recorded activity with the current readers, merge fragments, drop junk, and thread today again.
    func rebuild() -> String {
        guard let store else { return "The day map is off." }
        closeSpan(at: Date())
        let r = store.rebuild()
        knownProjects = store.knownProjects()
        log("rebuild: \(r)")
        thinker.think(day: Date(), store: store, force: true)
        return r
    }
    /// Activities the everyday model never read (no summary, no why) over the last `days`: queue them, longest first.
    @discardableResult
    /// The nightly pass, also `daymap.maintain`: the store's retention and compaction, the memory file's caches, a line in the log.
    func maintain() -> String {
        guard let store else { return "The day map is off." }
        let d = settings.data
        let r = store.maintain(policy: RetentionPolicy(samplesDays: max(0, d.retentionSamplesDays), inputsDays: max(0, d.retentionInputsDays), archiveDays: max(0, d.retentionArchiveDays)))
        brain.memory.trimCaches()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        settings.data.lastMaintenance = f.string(from: Date())
        log("maintenance: \(r.text)")
        return r.text
    }
    /// The process's resident memory, for the hourly log line (a leak shows as a line that keeps climbing).
    static func residentMB() -> Int {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
        return kr == KERN_SUCCESS ? Int(info.resident_size / 1_048_576) : -1
    }
    func backfill(days: Int = 3, limit: Int = 60, missingActions: Bool = false) -> String {
        guard let store, thinker.available else { return "no model" }
        let (_, end) = GoldfishReport.dayBounds(Date())
        let from = end - Double(days) * 86400
        let todo = store.spans(from: from, to: end).filter { (missingActions ? !$0.actionsAsked : !$0.llmTouched) && $0.end - $0.start >= 45 && $0.id != open?.id }.sorted { $0.minutes > $1.minutes }.prefix(limit)
        for sp in todo { thinker.enrich(sp, typed: store.inputs(forSpan: sp.id).map(\.input.text), context: [], store: store, force: true) }
        log("backfill: \(todo.count) activities queued")
        return "\(todo.count) activities queued for the everyday model"
    }
    /// To-dos, standing goals and reminders from everything recorded (the deep model).
    func plan(force: Bool = true, completion: @escaping (String) -> Void) {
        guard let store else { completion("The day map is off."); return }
        thinker.plan(store: store, memory: brain.memory, force: force, completion: completion)
    }
    /// Thread a day into goals now (the deep model), reporting how it went.
    func think(day: Date = Date(), force: Bool = true, completion: @escaping (String) -> Void) {
        guard let store else { completion("The day map is off."); return }
        thinker.think(day: day, store: store, force: force, completion: completion)
    }
}
