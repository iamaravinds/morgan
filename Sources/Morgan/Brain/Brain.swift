import AppKit
import Combine

/// Coordinates everything: timers, presets, memory, reminders, LLM, speech.
@MainActor
final class Brain: ObservableObject {
    let settings: Settings
    let memory: MemoryStore
    let presets: Presets
    let llm = LLMClient()
    weak var pet: PetWindowController?

    @Published var lastLLMStatus: String = ""

    private var heartbeat: Timer?
    private var nextTrickAt = Date.distantFuture
    private var nextQuoteAt = Date.distantFuture
    private var nextNewsAt = Date.distantFuture
    private var newsBusy = false
    private var nextChatterAt = Date.distantFuture
    private var chatterSnoozedUntil: Date?
    private var hiddenUntil: Date?
    private var wasSleeping = false
    private var lastTimeOfDayBucket = ""
    private var launchedAt = Date()
    var busy = false
    // Focus timer / clipboard brain state (see Focus.swift)
    var focus: FocusSession?
    var lastFocusLabel = ""
    var lastClipAnswer = ""
    @Published var menuBarTitle: String? = nil
    // Dev buddy (see DevBuddy.swift)
    var nextGitCheck = Date.distantPast
    var nextPRCheck = Date.distantPast
    var repoNudgedAt: [String: Date] = [:]
    var prMine: [PRItem] = []
    var logProcess: Process?
    var lastLogErrorAt = Date.distantPast
    var lastErrorLine = ""
    var claudeNudgedAt: [String: Date] = [:]
    var claudeSessions: [String: ClaudeSession] = [:]
    var lastClaudeTerm = ""
    var lastClaudeCwd = ""
    var lastScreen: ScreenSnapshot?
    private var nextScreenScan = Date.distantPast

    init(settings: Settings, memory: MemoryStore, presets: Presets, pet: PetWindowController) {
        self.settings = settings
        self.memory = memory
        self.presets = presets
        self.pet = pet
    }

    // MARK: Lifecycle

    func start() {
        scheduleNextChatter()
        scheduleNextTrick()
        scheduleNextNews(initial: true)
        scheduleNextQuote()
        pet?.vm.onTrickStep = { [weak self] step in self?.trickStep(step) }
        pet?.vm.onTrickEnd = { [weak self] in self?.scheduleNextTrick() }
        pet?.vm.onTrickCancel = { SFX.shared.stop() }   // a cancelled trick takes its sound with it
        // seed interval timers so nothing fires immediately after launch
        for key in ["water", "stretch", "eyes", "posture", "standup"] where memory.lastFired(key) == nil {
            memory.markFired(key)
        }
        heartbeat = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        if settings.data.greetOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self else { return }
                // iconic opening line first; fall back to a greeting. Heroes with an entrance play it.
                if let t = Tricks.intro(for: settings.data.characterID) { play(t, hideBubble: false) }
                say(line("intro") ?? line("greeting") ?? "Hi!", wave: false, sound: settings.data.chatterSound)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.maybeMorningBrief() }
        if settings.data.devBuddyEnabled, settings.data.logWatchEnabled, !settings.data.logWatchPath.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.startLogWatch() }
        }
    }

    // MARK: Morning brief (first launch of a new day)

    func maybeMorningBrief(force: Bool = false) {
        guard force || settings.data.briefEnabled else { return }
        let cal = Calendar.current
        if !force, let last = memory.data.lastBriefDay, cal.isDateInToday(last) { return }
        memory.data.lastBriefDay = Date()
        let f = DateFormatter(); f.timeStyle = .short
        let today = memory.data.reminders.filter { cal.isDateInToday($0.fireAt) }.sorted { $0.fireAt < $1.fireAt }
        let open = memory.openTodos
        var lines: [String] = []
        if !today.isEmpty {
            let head = today.prefix(3).map { "• \(f.string(from: $0.fireAt)) \($0.text)" }.joined(separator: "\n")
            lines.append("Today:\n\(head)" + (today.count > 3 ? "\n…and \(today.count - 3) more" : ""))
        }
        if !open.isEmpty {
            let head = open.prefix(4).map { "☐ \($0.text)" }.joined(separator: "\n")
            lines.append("To-dos (\(open.count)):\n\(head)" + (open.count > 4 ? "\n…and \(open.count - 4) more" : ""))
        }
        guard force || !lines.isEmpty else { return }                       // nothing to brief: skip quietly
        let intro = line("brief_intro", vars: ["user": settings.userName]) ?? "Here's your day, \(settings.userName)."
        let body = intro + (lines.isEmpty ? "\nNothing scheduled. Clean slate." : "\n\n" + lines.joined(separator: "\n\n"))
        let hasTodos = !open.isEmpty
        say(body, wave: true, sound: settings.data.chatterSound, duration: 60,
            actionLabel: hasTodos ? "Open to-dos" : "") { [weak self] in self?.openTodos() }
        memory.bump("briefsShown")
    }

    private func tick() {
        let now = Date()
        if settings.data.atHome || pet?.travelling == true { return }        // parked in the notch: quiet
        // hidden window
        if let h = hiddenUntil {
            if now >= h { hiddenUntil = nil; pet?.show(); say(line("wake") ?? "Back!", wave: true) }
            else { return }
        }
        // explicit reminders (always fire, even in quiet hours)
        for r in memory.popDueReminders(now: now) {
            var text = line("reminder_fire", vars: ["text": r.text]) ?? "⏰ \(r.text)"
            if let lbl = r.recurLabel { text += "\n(\(lbl))" }
            playTrick(id: "watch", hideBubble: false)
            let rtext = r.text
            say(text, wave: false, sound: settings.data.reminderSound, duration: 22,
                actionLabel: "Snooze 10 min") { [weak self] in
                self?.memory.addReminder(rtext, at: Date().addingTimeInterval(600))
                self?.say(self?.line("snoozed") ?? "Snoozed 10 minutes.", duration: 6)
            }
            Notifier.shared.post(title: settings.petName, body: r.text)
            memory.bump("remindersFired")
        }
        focusTick(now: now)                                                    // focus / break countdown (runs even when idle)
        devTick(now: now)                                                      // git watcher + PR radar cadence
        claudeTick(now: now)                                                   // escalate Claude sessions waiting too long
        if settings.data.screenAwareEnabled, now >= nextScreenScan {           // keep a light read of the current app/window
            nextScreenScan = now.addingTimeInterval(30)
            if let pet, !pet.travelling { lastScreen = ScreenContext.snapshot(petPoint: pet.petCGPoint, selfPID: getpid(), belowWindow: pet.panelWindowID, ocr: false) }
        }
        // sleep detection
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let sleeping = idle > Double(max(1, settings.data.sleepAfterMinutes)) * 60
        pet?.vm.sleeping = sleeping
        if wasSleeping && !sleeping {
            say(line("wake") ?? "Welcome back.", wave: true)
            scheduleNextChatter()
        }
        wasSleeping = sleeping
        if sleeping { return }

        let quiet = settings.isQuietHours || focus != nil                     // focusing: everything optional stays quiet
        if !quiet { checkIntervalReminders(now: now) }
        let bubbleFree = pet?.bubble.mode == .hidden
        let muted = !(chatterSnoozedUntil.map({ now >= $0 }) ?? true)
        // idle chatter
        if settings.data.idleChatterEnabled, !quiet, !muted, now >= nextChatterAt, bubbleFree {
            sayRandom()
            scheduleNextChatter()
        }
        // movie quotes
        if settings.data.quotesEnabled, !quiet, !muted, now >= nextQuoteAt, bubbleFree {
            sayQuote()
            scheduleNextQuote()
        }
        // tech news
        if settings.data.newsEnabled, !quiet, !muted, now >= nextNewsAt, bubbleFree, !newsBusy {
            scheduleNextNews()
            tellNews(force: false)
        }
        // tricks (silent-ish, allowed while a message bubble is up but not while chatting)
        if settings.data.tricksEnabled, !quiet, now >= nextTrickAt, pet?.vm.isPlayingTrick == false,
           pet?.vm.held == false, pet?.bubble.mode != .chat, pet?.bubble.mode != .thinking {
            playTrick(nil)
        }
    }

    // MARK: Movie quotes

    private func scheduleNextQuote() {
        let mins = Double(max(3, settings.data.quoteMinutes))
        nextQuoteAt = Date().addingTimeInterval(mins * 60 * Double.random(in: 0.7...1.3))
    }

    func sayQuote() {
        guard let q = presets.line("quotes", character: settings.data.characterID, vars: vars) else {
            say("No lines loaded for this hero yet.", duration: 5); return
        }
        say("\u{201C}\(q)\u{201D}", wave: Bool.random(), sound: settings.data.chatterSound)
        memory.bump("quotes")
    }

    // MARK: Tricks

    private func scheduleNextTrick() {
        let lo = max(1, settings.data.trickMinMinutes)
        let hi = max(lo, settings.data.trickMaxMinutes)
        nextTrickAt = Date().addingTimeInterval(Double(Int.random(in: lo...hi)) * 60)
    }

    /// Play a specific trick (by keyword) or a random one for the current character.
    func playTrick(_ keyword: String?, hideBubble: Bool = true) {
        guard let pet, !pet.vm.held else { return }
        let charID = settings.data.characterID
        let trick: Trick
        if let k = keyword, let found = Tricks.find(k, for: charID) { trick = found }
        else { trick = Tricks.pick(for: charID) }
        play(trick, hideBubble: hideBubble)
    }

    func playTrick(id: String, hideBubble: Bool = true) {
        guard let t = Tricks.named(id) else { return }
        play(t, hideBubble: hideBubble)
    }

    private func play(_ trick: Trick, hideBubble: Bool) {
        guard let pet, !pet.vm.held else { return }
        if hideBubble, pet.bubble.mode == .message { pet.hideBubble() }
        pet.vm.play(trick)
        memory.bump("tricks")
        scheduleNextTrick()
    }

    private func trickStep(_ step: TrickStep) {
        if let c = step.caption {
            pet?.showMessage(Presets.substitute(c, vars), duration: 3.5)
        }
        if let snd = step.sound, settings.data.soundsEnabled, settings.data.trickSounds, !settings.isQuietHours {
            SFX.shared.play(snd, volume: settings.data.trickGain)
        }
    }

    // MARK: News

    private func scheduleNextNews(initial: Bool = false) {
        let mins = max(5, settings.data.newsMinutes)
        // first one a few minutes after launch, then on the configured cadence with ±20% jitter
        let delay = initial ? Double(Int.random(in: 3...8)) : Double(mins) * Double.random(in: 0.8...1.2)
        nextNewsAt = Date().addingTimeInterval(delay * 60)
    }

    private var newsStale: Bool {
        guard let last = memory.data.lastNewsFetch else { return true }
        return Date().timeIntervalSince(last) > Double(max(10, settings.data.newsRefreshMinutes)) * 60
    }

    func refreshNews() async -> [String] {
        let d = settings.data
        let result = await NewsFetcher.fetchAll(hn: d.newsHN, reddit: d.newsReddit, subreddits: d.newsSubreddits, rss: settings.newsRSSList)
        if !result.items.isEmpty { memory.storeNews(result.items) }
        return result.errors
    }

    private func pickNews(query: String?) -> NewsItem? {
        var pool = memory.unseenNews
        if let q = query?.lowercased(), !q.isEmpty {
            let hits = pool.filter { $0.title.lowercased().contains(q) }
            if !hits.isEmpty { pool = hits }
        }
        guard !pool.isEmpty else { return nil }
        let keys = settings.newsKeywordList
        func rank(_ n: NewsItem) -> Int {
            let t = n.title.lowercased()
            let kw = keys.filter { t.contains($0) }.count
            return kw * 100 + min(n.score, 1000) / 10 + Int.random(in: 0..<40)
        }
        return pool.max { rank($0) < rank($1) }
    }

    /// Periodic announcement: a short teaser bubble with a "Read more" button that opens the news panel.
    /// `force` (user asked) opens the panel directly.
    func tellNews(force: Bool, query: String? = nil) {
        guard !newsBusy else { return }
        if force { openNewsPanel(query: query); return }
        newsBusy = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { newsBusy = false }
            if newsStale || memory.unseenNews.count < 3 { _ = await refreshNews() }
            guard let item = pickNews(query: nil) else { return }
            memory.data.lastNewsURL = item.url
            memory.bump("news")
            var intro = line("news") ?? "News:"
            if settings.data.newsLLMSpin, settings.data.llmProvider != "off", let spin = await spinHeadline(item) { intro = spin }
            lastSpin = intro
            var title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.count > 110 { title = String(title.prefix(107)).trimmingCharacters(in: .whitespaces) + "…" }
            let unread = memory.unseenNews.count
            pet?.showMessage("\(intro)\n\n📰 \(title)", duration: 22, actionLabel: "Read more · \(unread) new")
            pet?.vm.talk(for: 2)
            if settings.data.soundsEnabled { SoundPlayer.shared.play(settings.data.chatterSound, volume: settings.data.soundVolume) }
        }
    }

    private var lastSpin = ""

    /// The news list beside the pet.
    func openNewsPanel(query: String? = nil) {
        guard let pet else { return }
        fillNewsPanel(query: query)
        pet.news.headline = lastSpin.isEmpty ? (line("news") ?? "") : lastSpin
        pet.showNews()
        memory.bump("newsPanel")
        if memory.data.newsCache.isEmpty || newsStale { refreshNewsPanel() }
    }

    private func fillNewsPanel(query: String? = nil) {
        guard let pet else { return }
        let seen = Set(memory.data.seenNews)
        let keys = settings.newsKeywordList
        var items = memory.data.newsCache
        if let q = query?.lowercased(), !q.isEmpty {
            let hits = items.filter { $0.title.lowercased().contains(q) }
            if !hits.isEmpty { items = hits }
        }
        func rank(_ n: NewsItem) -> Double {
            let t = n.title.lowercased()
            let kw = Double(keys.filter { t.contains($0) }.count) * 100
            let fresh = -(Date().timeIntervalSince(n.published ?? n.fetchedAt)) / 3600   // newer first
            return (seen.contains(n.id) ? -1000 : 0) + kw + fresh + Double(min(n.score, 1000)) / 20
        }
        items.sort { rank($0) > rank($1) }
        pet.news.items = Array(items.prefix(30))
        pet.news.unread = Set(items.filter { !seen.contains($0.id) }.map(\.id))
        if let last = memory.data.lastNewsFetch {
            let f = DateFormatter(); f.timeStyle = .short
            pet.news.status = "Updated \(f.string(from: last))"
        }
    }

    func refreshNewsPanel() {
        guard let pet else { return }
        pet.news.refreshing = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            let errs = await refreshNews()
            pet.news.refreshing = false
            fillNewsPanel()
            if !errs.isEmpty { pet.news.status = "Some sources failed: " + errs.joined(separator: ", ") }
        }
    }

    func openNewsItem(_ item: NewsItem) {
        memory.markNewsSeen(item.id)
        memory.data.lastNewsURL = item.url
        memory.bump("newsOpened")
        if let url = URL(string: item.url) { NSWorkspace.shared.open(url) }
        fillNewsPanel()
    }

    func markAllNewsRead() {
        for n in memory.unseenNews { memory.markNewsSeen(n.id) }
        fillNewsPanel()
    }

    private func spinHeadline(_ item: NewsItem) async -> String? {
        var cfg = llmConfig
        cfg.maxTokens = 90
        let system = systemPrompt() + "\n\nTask: react to a tech headline in ONE short in-character sentence (max 22 words). Do not repeat the headline verbatim, do not add links or hashtags. Plain text."
        let user = "Headline: \(item.title) (source: \(item.source))"
        do {
            let r = try await llm.chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)])
            let t = r.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty || t.count > 220 ? nil : t
        } catch {
            lastLLMStatus = error.localizedDescription
            return nil
        }
    }

    /// "open": the newest unread headline (or the last one announced).
    func openLastLink() {
        if let top = memory.unseenNews.first ?? memory.data.newsCache.first {
            openNewsItem(top)
            pet?.hideBubble()
        } else if let s = memory.data.lastNewsURL, let url = URL(string: s) {
            NSWorkspace.shared.open(url)
        } else {
            say("Nothing to open yet. Ask me for 'news' first.", duration: 5)
        }
    }

    private func checkIntervalReminders(now: Date) {
        let d = settings.data
        let table: [(String, Bool, Int)] = [
            ("water", d.waterEnabled, d.waterMinutes),
            ("stretch", d.stretchEnabled, d.stretchMinutes),
            ("eyes", d.eyesEnabled, d.eyesMinutes),
            ("posture", d.postureEnabled, d.postureMinutes),
            ("standup", d.standupEnabled, d.standupMinutes),
        ]
        for (key, enabled, minutes) in table where enabled && minutes > 0 {
            let last = memory.lastFired(key) ?? now
            if now.timeIntervalSince(last) >= Double(minutes) * 60 {
                memory.markFired(key, at: now)
                let trickID = ["water": "drink", "stretch": "stretch", "eyes": "peek", "posture": "stretch", "standup": "jump"][key] ?? "watch"
                playTrick(id: trickID, hideBubble: false)
                say(line(key) ?? "\(key.capitalized) time!", wave: false, sound: d.reminderSound, duration: 14)
                memory.bump("\(key)Reminders")
                break // one per tick
            }
        }
    }

    private func scheduleNextChatter() {
        let lo = max(1, settings.data.idleChatterMinMinutes)
        let hi = max(lo, settings.data.idleChatterMaxMinutes)
        let mins = Double(Int.random(in: lo...hi))
        nextChatterAt = Date().addingTimeInterval(mins * 60)
    }

    // MARK: Speaking

    private var vars: [String: String] {
        let f = DateFormatter(); f.timeStyle = .short
        let df = DateFormatter(); df.dateStyle = .full
        let d = settings.data
        return [
            "user": settings.userName,
            "pet": settings.petName,
            "time": f.string(from: Date()),
            "date": df.string(from: Date()),
            "chatKey": d.hotkeysEnabled ? HotKeyManager.pretty(d.hotkeyChat) : "a click on me",
            "trickKey": d.hotkeysEnabled ? HotKeyManager.pretty(d.hotkeyTrick) : "a double-click",
            "heroKey": d.hotkeysEnabled ? HotKeyManager.pretty(d.hotkeyHero) : "the menu",
        ]
    }

    func line(_ category: String, vars extra: [String: String] = [:]) -> String? {
        var v = vars
        for (k, val) in extra { v[k] = val }
        return presets.line(category, character: settings.data.characterID, vars: v)
    }

    func say(_ text: String, wave: Bool = false, sound: String? = nil, duration: TimeInterval? = nil, silent: Bool = false,
             actionLabel: String = "", action: (() -> Void)? = nil) {
        guard let pet else { return }
        let words = Double(text.split(separator: " ").count)
        let dur = duration ?? max(settings.data.bubbleSeconds, min(25, 3 + words * 0.45))
        pet.showMessage(text, duration: dur, actionLabel: actionLabel, action: action)
        if replying, !currentInput.isEmpty { memory.logChat(user: currentInput, assistant: text); currentInput = "" }
        pet.vm.talk(for: min(4, 1 + words * 0.15))
        if wave { pet.vm.wave() }
        if silent { return }
        if settings.data.soundsEnabled, let sound { SoundPlayer.shared.play(sound, volume: settings.data.soundVolume) }
    }

    /// Idle chatter. Mostly the hero's famous film lines; the rest is memories, tips, jokes and the odd status line.
    func sayRandom() {
        let hour = Calendar.current.component(.hour, from: Date())
        let roll = Int.random(in: 0..<100)
        var text: String?
        if roll < 12, let fact = memory.data.facts.randomElement() {
            text = line("callback", vars: ["fact": fact.text])
        } else if roll < 20, settings.data.tipsEnabled {
            text = line("tips")
        } else if roll < 28 {
            text = line("joke")
        } else if roll < 34 {
            text = line(timeBucket(hour))
        } else if settings.data.quotesEnabled, let q = line("quotes") {
            text = "\u{201C}\(q)\u{201D}"
        }
        text = text ?? line("idle") ?? "…"
        say(text!, sound: settings.data.chatterSound)
    }

    private func timeBucket(_ hour: Int) -> String {
        switch hour {
        case 5..<12: return "morning"
        case 12..<17: return "afternoon"
        case 17..<23: return "evening"
        default: return "late_night"
        }
    }

    private func timeBucketGreeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        return Bool.random() ? "greeting" : timeBucket(hour)
    }

    /// Moving the pet is always silent: a short text reaction at most, no sound, no speech.
    func didDrop() {
        guard settings.data.reactToDrag, Int.random(in: 0..<100) < 45 else { return }
        say(line("dragged") ?? "Wheee!", duration: 3, silent: true)
    }

    func snooze(minutes: Int) {
        chatterSnoozedUntil = Date().addingTimeInterval(Double(minutes) * 60)
        let f = DateFormatter(); f.timeStyle = .short
        say(line("snoozed", vars: ["n": "\(minutes)", "time": f.string(from: chatterSnoozedUntil!)]) ?? "Muted.", duration: 4)
    }

    func hide(minutes: Int) {
        hiddenUntil = Date().addingTimeInterval(Double(minutes) * 60)
        pet?.hide()
    }

    func nextCharacter() {
        let all = Characters.all
        guard let i = all.firstIndex(where: { $0.id == settings.data.characterID }) else { switchCharacter(all[0]); return }
        switchCharacter(all[(i + 1) % all.count])
    }

    func switchCharacter(_ c: PetCharacter) {
        settings.data.characterID = c.id
        settings.data.primaryColor = nil
        settings.data.secondaryColor = nil
        settings.data.accentColor = nil
        // the new hero introduces themself with an iconic line
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            if let t = Tricks.intro(for: c.id) { play(t, hideBubble: false) }
            say(line("intro") ?? line("character_changed") ?? "New look!", wave: false, sound: settings.data.chatterSound)
        }
    }

    // MARK: Input

    private var replying = false
    private var currentInput = ""
    func handleInput(_ raw: String) {
        memory.bump("inputs")
        pet?.vm.cancelTrick()
        replying = true
        currentInput = raw
        defer { replying = false; currentInput = "" }
        let f = DateFormatter(); f.timeStyle = .short
        let cmd = CommandParser.parse(raw, petName: settings.petName)
        switch cmd {
        case .remember(let t):
            memory.remember(t)
            say(line("remembered", vars: ["text": t]) ?? "Got it.", sound: settings.data.chatterSound)
            pet?.vm.happy()
        case .forget(let q):
            let n = memory.forget(matching: q)
            say(line(n > 0 ? "forgot" : "forgot_none") ?? "Ok.")
        case .forgetAll:
            memory.forgetAll()
            say(line("forgot_all") ?? "Wiped.")
        case .listMemories:
            let facts = memory.data.facts
            if facts.isEmpty { say(line("no_memories") ?? "Nothing yet.") ; return }
            let list = facts.suffix(8).map { "• \($0.text)" }.joined(separator: "\n")
            let more = facts.count > 8 ? "\n…and \(facts.count - 8) more (see Settings → Memory)" : ""
            say("I remember:\n\(list)\(more)", duration: 20)
        case .remind(let text, let at, let recur):
            memory.addReminder(text, at: at, recur: recur)
            let when = Calendar.current.isDateInToday(at) ? f.string(from: at) : "\(relativeDay(at)) \(f.string(from: at))"
            var confirm = line("reminder_set", vars: ["text": text, "time": when]) ?? "Set for \(when)."
            if let recur, let lbl = Reminder(text: text, fireAt: at, recur: recur).recurLabel { confirm += " (\(lbl))" }
            say(confirm, sound: settings.data.chatterSound)
            pet?.vm.happy()
        case .remindBad:
            say(line("reminder_bad") ?? "Try 'remind me to X in 20 minutes'.", duration: 12)
        case .listReminders:
            let rs = memory.data.reminders
            if rs.isEmpty { say(line("no_reminders") ?? "None."); return }
            let list = rs.prefix(6).map { "• \(f.string(from: $0.fireAt)) — \($0.text)" }.joined(separator: "\n")
            say("Pending:\n\(list)", duration: 20)
        case .cancelReminder(let q):
            let n = memory.removeReminders(matching: q)
            say(n > 0 ? "Cancelled \(n) reminder\(n == 1 ? "" : "s")." : "No reminder matched '\(q)'.")
        case .callMe(let n):
            settings.data.userName = n.trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
            say(line("name_changed") ?? "Ok \(n).", wave: true)
        case .renamePet(let n):
            settings.data.petName = n.trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
            say(line("pet_renamed") ?? "I'm \(n) now.", wave: true)
        case .time:
            say(line("time") ?? f.string(from: Date()))
        case .date:
            say(line("date") ?? "Today.")
        case .greeting:
            say(line("greeting") ?? "Hey!", wave: true, sound: settings.data.chatterSound)
        case .joke:
            say(line("joke") ?? "…", duration: 12)
        case .help:
            say(line("help") ?? "Try 'remember ...' or 'remind me ...'.", duration: 25)
        case .waterDone:
            memory.markFired("water")
            say(line("water_done") ?? "Nice.", sound: settings.data.chatterSound)
            pet?.vm.happy()
        case .snooze(let m):
            snooze(minutes: m)
        case .wave:
            pet?.vm.wave(for: 2.5)
            say("👋", duration: 2)
        case .switchCharacter(let c):
            switchCharacter(c)
        case .goodbye:
            say(line("goodbye") ?? "Bye!", wave: true)
        case .thanks:
            say(line("thanks") ?? "Anytime.")
            pet?.vm.happy()
        case .openSettings:
            (NSApp.delegate as? AppDelegate)?.openSettings()
        case .quote:
            sayQuote()
        case .trick(let k):
            pet?.hideBubble()
            playTrick(k)
        case .news(let q):
            tellNews(force: true, query: q)
        case .openLink:
            openLastLink()
        case .history(let q):
            openHistory(query: q)
        case .goHome:
            goHome()
        case .comeBack:
            comeBack()
        case .note(let t):
            memory.addNote(t)
            say(line("note_saved", vars: ["text": t]) ?? "Noted.", sound: settings.data.chatterSound)
            pet?.vm.happy()
        case .addTodo(let t):
            memory.addTodo(t)
            refreshTodos()
            say(line("todo_added", vars: ["text": t, "n": "\(memory.openTodos.count)"]) ?? "Added.", sound: settings.data.chatterSound)
            pet?.vm.happy()
        case .listTodos:
            openTodos()
        case .watchRepo(let path):
            addWatchedRepo(path)
        case .unwatchRepo(let q):
            unwatchRepo(q)
        case .checkRepos:
            settings.data.devBuddyEnabled = true; settings.data.gitWatchEnabled = true
            checkRepos(announce: true)
        case .pullRequests:
            settings.data.devBuddyEnabled = true; settings.data.prRadarEnabled = true
            pet?.showThinking()
            pollPRs(announce: true)
        case .watchLog(let path):
            startLogWatch(path)
        case .stopLog:
            stopLogWatch()
        case .claudeSessions:
            openClaudePanel()
        case .scanScreen:
            scanScreen(announce: true)
        case .watchClaude(let on):
            settings.data.claudeWatchEnabled = on
            if on {
                say(line("claude_on") ?? "Watching Claude sessions. I'll ping you when one finishes or needs you. (Run scripts/install-claude-hooks.sh once if you haven't.)", duration: 16)
                pet?.vm.happy()
            } else {
                say(line("claude_off") ?? "I'll leave your Claude sessions be.", duration: 8)
            }
        case .completeTodo(let q):
            if let done = memory.completeTodo(matching: q) {
                refreshTodos()
                say(line("todo_done", vars: ["text": done, "n": "\(memory.openTodos.count)"]) ?? "Done: \(done)", sound: settings.data.chatterSound)
                pet?.vm.happy()
            } else {
                say(line("todo_none", vars: ["text": q]) ?? "No open to-do matches “\(q)”.", duration: 10)
            }
        case .focus(let m, let l):
            startFocus(minutes: m, label: l)
        case .focusStop:
            stopFocus()
        case .focusStatus:
            focusStatus()
        case .breakTimer(let m):
            startBreak(minutes: m)
        case .clip(let mode):
            clipboardBrain(mode)
        case .freeText(let t):
            askLLM(t)
        }
    }

    private func relativeDay(_ d: Date) -> String {
        if Calendar.current.isDateInTomorrow(d) { return "tomorrow" }
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"
        return f.string(from: d)
    }

    // MARK: Go home / come back

    var isHome: Bool { settings.data.atHome }

    func goHome() {
        guard let pet, !pet.travelling, !settings.data.atHome else { return }
        let hero = settings.character
        say(line("goodbye") ?? "Back soon.", duration: 2, silent: true)
        pet.goHome(hero: hero) { [weak self] in
            self?.settings.data.atHome = true
            self?.memory.bump("wentHome")
        }
    }

    func comeBack() {
        guard let pet, !pet.travelling else { return }
        let hero = settings.character
        pet.comeBack(hero: hero) { [weak self] in
            guard let self else { return }
            settings.data.atHome = false
            say(line("wake") ?? line("intro") ?? "Back.", wave: true, sound: settings.data.chatterSound)
        }
    }

    func toggleHome() { settings.data.atHome ? comeBack() : goHome() }

    // MARK: Chat history panel

    func openHistory(query: String? = nil) {
        guard let pet else { return }
        pet.history.query = query ?? ""
        searchHistory(pet.history.query)
        pet.showHistory()
        memory.bump("historyPanel")
    }

    func searchHistory(_ q: String) {
        guard let pet else { return }
        pet.history.entries = Array(memory.searchChat(q).prefix(200))
        pet.history.total = memory.data.chatLog.count
    }

    // MARK: To-dos panel
    func openTodos() {
        guard let pet else { return }
        refreshTodos()
        pet.showTodos()
        memory.bump("todoPanel")
    }
    func refreshTodos() { pet?.todo.todos = memory.data.todos }
    func addTodoFromPanel(_ text: String) { memory.addTodo(text); refreshTodos() }
    func toggleTodo(_ t: Todo) { memory.toggleTodo(id: t.id); refreshTodos() }
    func deleteTodo(_ t: Todo) { memory.removeTodo(id: t.id); refreshTodos() }
    func clearDoneTodos() { memory.clearDoneTodos(); refreshTodos() }

    /// Make an old exchange the freshest context and reopen the chat so the next message follows on from it.
    func continueChat(_ e: ChatEntry) {
        var h = memory.data.history
        // drop an identical pair if present, then append as the most recent turn
        var i = 0
        while i + 1 < h.count {
            if h[i].role == "user", h[i].content == e.user, h[i + 1].role == "assistant", h[i + 1].content == e.assistant { h.removeSubrange(i...(i + 1)) } else { i += 1 }
        }
        h += [ChatTurn(role: "user", content: e.user), ChatTurn(role: "assistant", content: e.assistant)]
        let keep = max(2, settings.data.llmHistoryTurns * 2)
        if h.count > keep { h.removeFirst(h.count - keep) }
        memory.data.history = h
        pet?.hideHistory()
        let snippet = e.assistant.count > 90 ? String(e.assistant.prefix(87)) + "…" : e.assistant
        pet?.openChat(prompt: "Continuing from: \u{201C}\(snippet)\u{201D}")
    }

    func copyToClipboard(_ text: String, note: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        pet?.history.status = note
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.pet?.history.status == note { self?.pet?.history.status = "" } }
    }

    func copyWholeHistory() {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        let text = memory.data.chatLog.map { "[\(f.string(from: $0.date))]\nYou: \($0.user)\n\(settings.petName): \($0.assistant)" }.joined(separator: "\n\n")
        copyToClipboard(text, note: "\(memory.data.chatLog.count) exchanges copied")
    }

    func clearChatHistory() {
        memory.clearChatLog()
        memory.clearHistory()
        searchHistory(pet?.history.query ?? "")
        pet?.history.status = "History cleared"
    }

    // MARK: LLM

    var llmConfig: LLMConfig {
        let d = settings.data
        return LLMConfig(provider: d.llmProvider, baseURL: d.llmBaseURL, apiKey: Keychain.get("llm_api_key") ?? "",
                         model: d.llmModel, maxTokens: d.llmMaxTokens, temperature: d.llmTemperature)
    }

    func systemPrompt() -> String {
        let c = settings.character
        let persona = settings.data.customPersonality.isEmpty ? c.personality : settings.data.customPersonality
        var s = """
        You are \(settings.petName), a tiny pixel-art desktop companion living on \(settings.userName)'s Mac (a 20x24 pixel sprite in a floating window).
        Personality: \(persona)
        Address the user as "\(settings.userName)".
        Style: reply in 1-2 short sentences (max ~40 words). Plain text only: no markdown, no lists, no emojis unless the user uses them. Be warm, playful and in character, but actually answer the question.
        Built-in commands you can suggest when relevant (the user must type them exactly): "remember <fact>", "remind me to <thing> in 20 minutes", "remind me to <thing> at 3pm", "what do you remember", "reminders", "call me <name>", "be quiet for 1 hour", "switch to <character>".
        """
        if !settings.data.aboutYou.isEmpty { s += "\n\nAbout the user (from their settings):\n\(settings.data.aboutYou)" }
        let facts = memory.data.facts
        if !facts.isEmpty {
            s += "\n\nThings the user asked you to remember:\n" + facts.suffix(40).map { "- \($0.text)" }.joined(separator: "\n")
        }
        let rs = memory.data.reminders
        if !rs.isEmpty {
            let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .short
            s += "\n\nPending reminders:\n" + rs.prefix(10).map { "- \(f.string(from: $0.fireAt)): \($0.text)" }.joined(separator: "\n")
        }
        let f = DateFormatter(); f.dateStyle = .full; f.timeStyle = .short
        s += "\n\nCurrent local time: \(f.string(from: Date()))"
        if settings.data.screenAwareEnabled, let sc = lastScreen {
            s += "\n\nWhat the user is looking at right now (from the screen under you): \(sc.forPrompt)\nUse this for context when relevant; don't recite it back."
        }
        return s
    }

    func askLLM(_ text: String) {
        guard settings.data.llmProvider != "off" else {
            say(line("no_brain") ?? "No brain connected.", duration: 12)
            return
        }
        guard !busy else { return }
        busy = true
        pet?.showThinking()
        let cfg = llmConfig
        let system = systemPrompt()
        var turns = Array(memory.data.history.suffix(max(0, settings.data.llmHistoryTurns) * 2))
        turns.append(ChatTurn(role: "user", content: text))
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { busy = false }
            do {
                let reply = try await llm.chat(config: cfg, system: system, turns: turns)
                let out = reply.isEmpty ? "…" : reply
                memory.appendHistory(user: text, assistant: out, cap: settings.data.llmHistoryTurns)
                memory.logChat(user: text, assistant: out)
                lastLLMStatus = "ok"
                say(out, sound: settings.data.chatterSound, duration: max(settings.data.bubbleSeconds, min(30, 4 + Double(out.count) / 12)))
            } catch {
                lastLLMStatus = error.localizedDescription
                say(line("error", vars: ["text": error.localizedDescription]) ?? "Brain error.", duration: 12)
            }
        }
    }

    // MARK: Screen awareness

    func scanScreen(announce: Bool) {
        guard let pet else { return }
        let snap = ScreenContext.snapshot(petPoint: pet.petCGPoint, selfPID: getpid(), belowWindow: pet.panelWindowID, ocr: settings.data.screenOCR)
        lastScreen = snap
        memory.bump("screenScans")
        guard announce else { return }
        if settings.data.screenOCR, !snap.ocrAllowed {
            say(line("screen_perm") ?? "To actually read the screen I need Screen Recording permission — grant Morgan access in System Settings, then ask again.", duration: 16,
                actionLabel: "Open Settings") {
                ScreenContext.requestCapturePermission()
                if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(u) }
            }
            return
        }
        if settings.data.llmProvider != "off" { commentOnScreen(snap) }
        else {
            var t = line("screen_here", vars: ["ctx": snap.oneLine]) ?? "Looks like you're in \(snap.oneLine)."
            if !snap.text.isEmpty { t += "\nI can read: " + snap.text.prefix(4).joined(separator: " · ") }
            say(t, duration: 14)
        }
    }

    private func commentOnScreen(_ snap: ScreenSnapshot) {
        guard !busy else { return }
        busy = true
        pet?.showThinking()
        let system = systemPrompt() + "\n\nTask: in ONE short in-character sentence, react to what the user is doing on screen right now. Be specific but do not quote the visible text verbatim. Plain text."
        let user = "Right now: \(snap.forPrompt)"
        var cfg = llmConfig; cfg.maxTokens = 120; cfg.temperature = min(cfg.temperature, 0.7)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { busy = false }
            do {
                let reply = try await llm.chat(config: cfg, system: system, turns: [ChatTurn(role: "user", content: user)])
                let out = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                say(out.isEmpty ? "Looks like you're in \(snap.oneLine)." : out, sound: settings.data.chatterSound, duration: 16)
            } catch { say("You're in \(snap.oneLine).", duration: 10) }
        }
    }

    /// Used by Settings → Brain → Test.
    func testLLM() async -> String {
        do {
            let r = try await llm.chat(config: llmConfig, system: "Reply with exactly: pong", turns: [ChatTurn(role: "user", content: "ping")])
            return "✅ \(r.prefix(80))"
        } catch {
            return "❌ \(error.localizedDescription)"
        }
    }
}
