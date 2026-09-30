import AppKit
import SwiftUI
import Combine

/// Owns the pet panel (sprite) and its child bubble panel.
@MainActor
final class PetWindowController {
    let settings: Settings
    let vm: PetViewModel
    let bubble = BubbleModel()
    let news = NewsPanelModel()
    let history = HistoryPanelModel()
    let todo = TodoPanelModel()
    let claude = ClaudePanelModel()
    let historyPanel: NewsPanel
    private var historyHosting: NSHostingView<HistoryPanelView>
    let panel: PetPanel
    /// The pet's centre in CoreGraphics (top-left origin) screen coordinates, for screen scanning.
    var petCGPoint: CGPoint {
        let f = panel.frame
        let h = NSScreen.screens.first?.frame.maxY ?? f.maxY
        return CGPoint(x: f.midX, y: h - f.midY)
    }
    var panelWindowID: CGWindowID { CGWindowID(max(0, panel.windowNumber)) }
    let bubblePanel: BubblePanel
    let newsPanel: NewsPanel
    let todoPanel: NewsPanel
    let claudePanel: NewsPanel
    private var newsHosting: NSHostingView<NewsPanelView>
    private var todoHosting: NSHostingView<TodoPanelView>
    private var claudeHosting: NSHostingView<ClaudePanelView>
    weak var brain: Brain?

    private let container: PetContainerView
    private let hosting: PassthroughHostingView<SpriteContainerView>
    private let bubbleHosting: NSHostingView<BubbleView>
    private var cancellables = Set<AnyCancellable>()
    private var hideWork: DispatchWorkItem?
    private var lastApplied: (String, Double, String?, String?, String?)?
    private(set) var hidden = false

    init(settings: Settings) {
        self.settings = settings
        let d = settings.data
        vm = PetViewModel(character: Characters.morgan, scale: CGFloat(d.scale), primary: d.primaryColor, secondary: d.secondaryColor, accent: d.accentColor)
        let size = vm.viewSize
        panel = PetPanel(size: size)
        panel.applyLevel(overFullscreen: d.overFullscreen)
        container = PetContainerView(frame: NSRect(origin: .zero, size: size))
        hosting = PassthroughHostingView(rootView: SpriteContainerView(vm: vm))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container

        bubblePanel = BubblePanel()
        bubblePanel.applyLevel(overFullscreen: d.overFullscreen)
        bubbleHosting = NSHostingView(rootView: BubbleView(model: bubble, accent: vm.palette["p"] ?? .accentColor))
        bubblePanel.contentView = bubbleHosting

        newsPanel = NewsPanel()
        newsPanel.applyLevel(overFullscreen: d.overFullscreen)
        newsHosting = NSHostingView(rootView: NewsPanelView(model: news, accent: vm.palette["p"] ?? .accentColor, petName: settings.petName))
        newsPanel.contentView = newsHosting

        historyPanel = NewsPanel()
        historyPanel.applyLevel(overFullscreen: d.overFullscreen)
        historyHosting = NSHostingView(rootView: HistoryPanelView(model: history, accent: vm.palette["p"] ?? .accentColor, petName: settings.petName))
        historyPanel.contentView = historyHosting

        todoPanel = NewsPanel()
        todoPanel.applyLevel(overFullscreen: d.overFullscreen)
        todoHosting = NSHostingView(rootView: TodoPanelView(model: todo, accent: vm.palette["p"] ?? .accentColor))
        todoPanel.contentView = todoHosting

        claudePanel = NewsPanel()
        claudePanel.applyLevel(overFullscreen: d.overFullscreen)
        claudeHosting = NSHostingView(rootView: ClaudePanelView(model: claude, accent: vm.palette["p"] ?? .accentColor))
        claudePanel.contentView = claudeHosting

        lastApplied = (d.characterID, d.scale, d.primaryColor, d.secondaryColor, d.accentColor)
        bubble.opacity = d.bubbleOpacity; news.opacity = d.bubbleOpacity; history.opacity = d.bubbleOpacity; todo.opacity = d.bubbleOpacity; claude.opacity = d.bubbleOpacity
        restorePosition()
        wire()
    }

    private func wire() {
        container.onClick = { [weak self] in self?.toggleChat() }
        container.onDoubleClick = { [weak self] in
            guard let self else { return }
            hideBubble()
            brain?.playTrick(nil)
        }
        container.onRightClick = { [weak self] e in self?.showMenu(e) }
        container.onHoverChange = { [weak self] over in self?.vm.hovered = over }
        container.onDragStateChange = { [weak self] dragging in
            guard let self else { return }
            vm.held = dragging
            if dragging { hideBubble(); hideNews(); hideHistory(); hideTodos(); hideClaude(); SFX.shared.stop() }
        }
        container.onDragEnd = { [weak self] in
            guard let self else { return }
            savePosition()
            brain?.didDrop()
        }
        bubble.onSend = { [weak self] text in
            guard let self else { return }
            brain?.handleInput(text)
        }
        bubble.onClose = { [weak self] in self?.hideBubble() }
        bubble.onAction = { [weak self] in
            guard let self else { return }
            let action = bubbleAction
            hideBubble()
            if let action { action() } else { brain?.openNewsPanel() }
        }
        news.onClose = { [weak self] in self?.hideNews() }
        news.onOpen = { [weak self] item in self?.brain?.openNewsItem(item) }
        news.onRefresh = { [weak self] in self?.brain?.refreshNewsPanel() }
        news.onMarkAllRead = { [weak self] in self?.brain?.markAllNewsRead() }
        news.onSettings = { (NSApp.delegate as? AppDelegate)?.openSettings() }
        news.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.layoutNews() }
        }.store(in: &cancellables)
        history.onClose = { [weak self] in self?.hideHistory() }
        history.onSearch = { [weak self] q in self?.brain?.searchHistory(q) }
        history.onContinue = { [weak self] e in self?.brain?.continueChat(e) }
        history.onCopyReply = { [weak self] e in self?.brain?.copyToClipboard(e.assistant, note: "Reply copied") }
        history.onCopyBoth = { [weak self] e in self?.brain?.copyToClipboard("You: \(e.user)\n\(self?.settings.petName ?? "Morgan"): \(e.assistant)", note: "Exchange copied") }
        history.onCopyAll = { [weak self] in self?.brain?.copyWholeHistory() }
        history.onClear = { [weak self] in self?.brain?.clearChatHistory() }
        history.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.layoutHistory() }
        }.store(in: &cancellables)
        todo.onClose = { [weak self] in self?.hideTodos() }
        todo.onAdd = { [weak self] t in self?.brain?.addTodoFromPanel(t) }
        todo.onToggle = { [weak self] t in self?.brain?.toggleTodo(t) }
        todo.onDelete = { [weak self] t in self?.brain?.deleteTodo(t) }
        todo.onClearDone = { [weak self] in self?.brain?.clearDoneTodos() }
        todo.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.layoutTodos() }
        }.store(in: &cancellables)
        claude.onClose = { [weak self] in self?.hideClaude() }
        claude.onGo = { [weak self] s in self?.brain?.focusSession(s) }
        claude.onDismiss = { [weak self] s in self?.brain?.dismissSession(s) }
        claude.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.layoutClaude() }
        }.store(in: &cancellables)
        bubble.onOpenLink = { [weak self] in
            guard let self, let url = bubble.linkURL else { return }
            NSWorkspace.shared.open(url)
            hideBubble()
        }

        vm.$expanded
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] expanded in self?.applyExpanded(expanded) }
            .store(in: &cancellables)

        bubble.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.layoutBubble() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { self?.layoutBubble() }
            }
            .store(in: &cancellables)

        settings.$data
            .receive(on: RunLoop.main)
            .sink { [weak self] d in self?.applySettings(d) }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: bubblePanel)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if bubble.mode == .chat, bubble.input.isEmpty, bubble.text.isEmpty { hideBubble() }
            }
            .store(in: &cancellables)
    }

    // MARK: Show / hide

    func show() {
        hidden = false
        panel.orderFrontRegardless()
        vm.start()
    }

    func hide() {
        hidden = true
        hideBubble()
        panel.orderOut(nil)
    }

    func toggleVisibility() { hidden ? show() : hide() }

    // MARK: Trick canvas expand / shrink (keeps the sprite's feet in place)

    private var isExpanded = false
    /// Grow to the wide trick canvas (or back) around the standing pet. The pet itself never moves: the canvas is
    /// centred on where it stands, and near a screen edge it simply runs past the edge (whatever is off screen is not
    /// seen) rather than sliding the pet toward the middle and back.
    private func applyExpanded(_ expanded: Bool) {
        guard expanded != isExpanded else { return }
        isExpanded = expanded
        var frame = panel.frame
        let shift = vm.expandShift
        let delta = expanded ? -shift : shift
        frame.origin.x += delta
        frame.size = vm.viewSize
        panel.setFrame(frame, display: true)
        hosting.frame = container.bounds
        container.adjustDragOrigin(by: NSPoint(x: delta, y: 0))
        if bubble.mode != .hidden { layoutBubble() }
    }

    // MARK: Settings

    private func applySettings(_ d: SettingsData) {
        if vm.holo.moodColours != d.holoMoodColours { vm.holo.moodColours = d.holoMoodColours }
        if bubble.opacity != d.bubbleOpacity { bubble.opacity = d.bubbleOpacity; news.opacity = d.bubbleOpacity; history.opacity = d.bubbleOpacity; todo.opacity = d.bubbleOpacity; claude.opacity = d.bubbleOpacity }
        let key = (d.characterID, d.scale, d.primaryColor, d.secondaryColor, d.accentColor)
        if let last = lastApplied, last == key {
            panel.applyLevel(overFullscreen: d.overFullscreen)
            bubblePanel.applyLevel(overFullscreen: d.overFullscreen)
            return
        }
        lastApplied = key
        let old = panel.frame
        vm.apply(character: Characters.morgan, scale: CGFloat(d.scale),
                 primary: d.primaryColor, secondary: d.secondaryColor, accent: d.accentColor)
        let size = vm.viewSize
        // keep bottom-centre anchored
        let origin = NSPoint(x: old.midX - size.width / 2, y: old.minY)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        bubbleHosting.rootView = BubbleView(model: bubble, accent: vm.palette["p"] ?? .accentColor)
        newsHosting.rootView = NewsPanelView(model: news, accent: vm.palette["p"] ?? .accentColor, petName: settings.petName)
        historyHosting.rootView = HistoryPanelView(model: history, accent: vm.palette["p"] ?? .accentColor, petName: settings.petName)
        todoHosting.rootView = TodoPanelView(model: todo, accent: vm.palette["p"] ?? .accentColor)
        claudeHosting.rootView = ClaudePanelView(model: claude, accent: vm.palette["p"] ?? .accentColor)
        panel.applyLevel(overFullscreen: d.overFullscreen)
        bubblePanel.applyLevel(overFullscreen: d.overFullscreen)
        newsPanel.applyLevel(overFullscreen: d.overFullscreen)
        historyPanel.applyLevel(overFullscreen: d.overFullscreen)
        todoPanel.applyLevel(overFullscreen: d.overFullscreen)
        claudePanel.applyLevel(overFullscreen: d.overFullscreen)
        layoutBubble()
    }

    // MARK: Position

    private func restorePosition() {
        let size = panel.frame.size
        var origin: NSPoint
        if let x = settings.data.windowX, let y = settings.data.windowY {
            origin = NSPoint(x: x, y: y)
        } else if let vf = NSScreen.main?.visibleFrame {
            origin = NSPoint(x: vf.maxX - size.width - vm.expandShift - 16, y: vf.minY + 24)
        } else {
            origin = NSPoint(x: 100, y: 100)
        }
        // clamp onto some screen
        let frame = NSRect(origin: origin, size: size)
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }), let vf = NSScreen.main?.visibleFrame {
            origin = NSPoint(x: vf.maxX - size.width - 24, y: vf.minY + 24)
        }
        panel.setFrameOrigin(origin)
    }

    /// Always stores the idle (small) frame origin.
    func savePosition() {
        settings.data.windowX = panel.frame.origin.x + (isExpanded ? vm.expandShift : 0)
        settings.data.windowY = panel.frame.origin.y
    }

    func resetPosition() {
        guard let vf = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: vf.maxX - panel.frame.width - vm.expandShift - 16, y: vf.minY + 24))
        savePosition()
        layoutBubble()
    }

    // MARK: Bubble

    /// Handler for the bubble's action button; nil = the default (open the news panel).
    var bubbleAction: (() -> Void)?

    func showMessage(_ text: String, duration: TimeInterval, link: URL? = nil, linkLabel: String = "", actionLabel: String = "", action: (() -> Void)? = nil) {
        hideWork?.cancel()
        vm.holoThinking = false
        vm.holoListening = false
        bubbleAction = action
        bubble.text = text
        bubble.linkURL = link
        bubble.linkLabel = linkLabel
        bubble.actionLabel = actionLabel
        bubble.mode = .message
        presentBubble(key: false)
        let work = DispatchWorkItem { [weak self] in self?.hideBubble() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func showThinking() {
        hideWork?.cancel()
        vm.holoListening = false
        vm.holoThinking = true
        bubble.text = ""
        bubble.linkURL = nil
        bubble.actionLabel = ""
        bubble.mode = .thinking
        presentBubble(key: false)
    }

    func openChat(prefill: String = "", prompt: String? = nil) {
        hideWork?.cancel()
        vm.holoThinking = false
        vm.holoListening = true
        bubble.text = prompt ?? ""
        bubble.linkURL = nil
        bubble.actionLabel = ""
        bubble.input = prefill
        bubble.placeholder = "Ask \(settings.petName)…"
        bubble.mode = .chat
        presentBubble(key: true)
    }

    func toggleChat() {
        if newsVisible { hideNews(); return }
        if historyVisible { hideHistory(); return }
        if todoVisible { hideTodos(); return }
        if claudeVisible { hideClaude(); return }
        if bubble.mode == .chat { hideBubble() } else { openChat() }
    }

    func hideBubble() {
        hideWork?.cancel()
        vm.holoThinking = false
        vm.holoListening = false
        bubbleAction = nil
        bubble.mode = .hidden
        bubble.text = ""
        bubble.linkURL = nil
        bubble.actionLabel = ""
        if bubblePanel.parent != nil { panel.removeChildWindow(bubblePanel) }
        bubblePanel.orderOut(nil)
    }

    private func presentBubble(key: Bool) {
        if hidden { show() }
        layoutBubble()
        if bubblePanel.parent == nil { panel.addChildWindow(bubblePanel, ordered: .above) }
        bubblePanel.orderFrontRegardless()
        if key {
            bubblePanel.makeKey()
            // when summoned by a global shortcut the app may be inactive; a non-activating panel still takes keyboard focus once key
            bubblePanel.makeFirstResponder(bubblePanel.contentView)
        }
    }

    func layoutBubble() {
        guard bubble.mode != .hidden else { return }
        bubbleHosting.layoutSubtreeIfNeeded()
        var size = bubbleHosting.fittingSize
        if size.width < 50 || size.height < 20 { size = CGSize(width: 276, height: 60) }
        let pf = panel.frame
        let screen = panel.screen ?? NSScreen.main
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = pf.midX - size.width / 2
        x = min(max(x, vf.minX + 4), vf.maxX - size.width - 4)
        // anchor to the visible sprite's top when idle; to the canvas top while a trick plays
        var y = pf.maxY - 10 - (vm.isPlayingTrick ? 0 : vm.topInset)
        var tailDown = true
        if y + size.height > vf.maxY {
            y = pf.minY - size.height + 10
            tailDown = false
        }
        let tailOffset = pf.midX - (x + size.width / 2)
        if bubble.tailDown != tailDown { bubble.tailDown = tailDown }
        if abs(bubble.tailOffset - tailOffset) > 0.5 { bubble.tailOffset = tailOffset }
        bubblePanel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        bubbleHosting.frame = NSRect(origin: .zero, size: size)
    }

    // MARK: News panel

    private(set) var newsVisible = false

    func showNews() {
        if hidden { show() }
        hideBubble()
        newsVisible = true
        layoutNews()
        if newsPanel.parent == nil { panel.addChildWindow(newsPanel, ordered: .above) }
        newsPanel.orderFrontRegardless()
        newsPanel.makeKey()
    }

    func hideNews() {
        newsVisible = false
        if newsPanel.parent != nil { panel.removeChildWindow(newsPanel) }
        newsPanel.orderOut(nil)
    }

    func toggleNews() { newsVisible ? hideNews() : showNews() }

    func layoutNews() {
        guard newsVisible else { return }
        layoutSide(panel: newsPanel, hosting: newsHosting)
    }

    // MARK: History panel

    private(set) var historyVisible = false

    func showHistory() {
        if hidden { show() }
        hideBubble(); hideNews()
        historyVisible = true
        layoutHistory()
        if historyPanel.parent == nil { panel.addChildWindow(historyPanel, ordered: .above) }
        historyPanel.orderFrontRegardless()
        historyPanel.makeKey()
    }

    func hideHistory() {
        historyVisible = false
        if historyPanel.parent != nil { panel.removeChildWindow(historyPanel) }
        historyPanel.orderOut(nil)
    }

    func layoutHistory() {
        guard historyVisible else { return }
        layoutSide(panel: historyPanel, hosting: historyHosting)
    }

    // MARK: To-do panel

    private(set) var todoVisible = false

    func showTodos() {
        if hidden { show() }
        hideBubble(); hideNews(); hideHistory()
        todoVisible = true
        layoutTodos()
        if todoPanel.parent == nil { panel.addChildWindow(todoPanel, ordered: .above) }
        todoPanel.orderFrontRegardless()
        todoPanel.makeKey()
    }

    func hideTodos() {
        todoVisible = false
        if todoPanel.parent != nil { panel.removeChildWindow(todoPanel) }
        todoPanel.orderOut(nil)
    }

    func layoutTodos() {
        guard todoVisible else { return }
        layoutSide(panel: todoPanel, hosting: todoHosting)
    }

    // MARK: Claude sessions panel

    private(set) var claudeVisible = false

    func showClaude() {
        if hidden { show() }
        hideBubble(); hideNews(); hideHistory(); hideTodos()
        claudeVisible = true
        layoutClaude()
        if claudePanel.parent == nil { panel.addChildWindow(claudePanel, ordered: .above) }
        claudePanel.orderFrontRegardless()
        claudePanel.makeKey()
    }

    func hideClaude() {
        claudeVisible = false
        if claudePanel.parent != nil { panel.removeChildWindow(claudePanel) }
        claudePanel.orderOut(nil)
    }

    func layoutClaude() {
        guard claudeVisible else { return }
        layoutSide(panel: claudePanel, hosting: claudeHosting)
    }

    /// Place a side panel beside the pet (left if there is room, else right), clamped to the screen.
    private func layoutSide(panel side: NSPanel, hosting: NSView) {
        hosting.layoutSubtreeIfNeeded()
        var size = hosting.fittingSize
        if size.width < 100 || size.height < 60 { size = CGSize(width: 384, height: 300) }
        let pf = panel.frame
        let vf = (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        // prefer to the left of the pet, else right, vertically aligned to the pet's top
        var x = pf.midX - vm.expandShift * 0 - size.width - 4
        if !isExpanded { x = pf.minX - size.width + 4 } else { x = pf.midX - size.width / 2 - 60 }
        if x < vf.minX + 4 { x = (isExpanded ? pf.midX + 60 : pf.maxX) - 4 }
        x = min(max(x, vf.minX + 4), vf.maxX - size.width - 4)
        var y = pf.maxY - vm.topInset + 20 - size.height
        y = min(max(y, vf.minY + 4), vf.maxY - size.height - 4)
        side.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        hosting.frame = NSRect(origin: .zero, size: size)
    }

    // MARK: Go home / come back (screen journey to the notch)

    private var journeyPanel: JourneyPanel?
    private var journeyTimer: Timer?
    private var journeyFrames: [JourneyFrame] = []
    private var journeyIndex = 0
    private(set) var travelling = false

    /// Feet centre of the sprite in flipped screen coordinates (origin top-left of the screen).
    private func feetPoint(on screen: NSScreen) -> CGPoint {
        let pf = panel.frame
        let x = pf.midX
        let yBottom = pf.minY + 2 * vm.scale            // feet sit 2 coarse px above the panel bottom
        return CGPoint(x: x - screen.frame.minX, y: screen.frame.maxY - yBottom)
    }
    private func notchPoint(on screen: NSScreen) -> CGPoint {
        CGPoint(x: screen.frame.width / 2, y: 0)          // top centre: the notch / menu-bar middle
    }
    /// Panel origin that puts the feet at a flipped screen point.
    private func origin(forFeet p: CGPoint, on screen: NSScreen) -> NSPoint {
        let size = vm.viewSize
        return NSPoint(x: screen.frame.minX + p.x - size.width / 2, y: screen.frame.maxY - p.y - 2 * vm.scale)
    }

    func goHome(hero: PetCharacter, completion: @escaping () -> Void) {
        guard !travelling, let screen = panel.screen ?? NSScreen.main else { return }
        vm.cancelTrick(); hideBubble(); hideNews(); hideHistory()
        savePosition()
        if !settings.data.fullScreenEffects { panel.orderOut(nil); hide(); completion(); return }   // no light show: just go
        let from = feetPoint(on: screen), to = notchPoint(on: screen)
        let frames = Journeys.frames(from: from, to: to, bounds: CGRect(origin: .zero, size: screen.frame.size), up: true, heat: vm.holo.temper, tint: vm.holo.currentTint)
        runJourney(frames, hero: hero, on: screen) { [weak self] in
            self?.hide()
            completion()
        }
        panel.orderOut(nil)
    }

    func comeBack(hero: PetCharacter, completion: @escaping () -> Void) {
        guard !travelling, let screen = NSScreen.main else { return }
        // destination = saved coordinates (feet), or the default corner
        let size = vm.viewSize
        let saved = NSPoint(x: settings.data.windowX ?? (screen.visibleFrame.maxX - size.width - vm.expandShift - 16),
                            y: settings.data.windowY ?? (screen.visibleFrame.minY + 24))
        let dest = CGPoint(x: saved.x + size.width / 2 - screen.frame.minX, y: screen.frame.maxY - (saved.y + 2 * vm.scale))
        let from = notchPoint(on: screen)
        if !settings.data.fullScreenEffects {
            panel.setFrameOrigin(saved); hidden = false; panel.orderFrontRegardless(); vm.start(); completion(); return
        }
        let frames = Journeys.frames(from: from, to: dest, bounds: CGRect(origin: .zero, size: screen.frame.size), up: false, heat: vm.holo.temper, tint: vm.holo.currentTint)
        runJourney(frames, hero: hero, on: screen) { [weak self] in
            guard let self else { return }
            panel.setFrameOrigin(saved)
            hidden = false
            panel.orderFrontRegardless()
            vm.start()
            completion()
        }
    }

    /// MORGAN's full-screen nag: hide the pet, fly its light out over the whole screen (the glyph and the words), bring it
    /// back, then show the pet again and run `completion` (the bubble).
    func spread(water: Bool, hero: PetCharacter, completion: @escaping () -> Void) {
        guard !travelling, let screen = panel.screen ?? NSScreen.main else { completion(); return }
        vm.cancelTrick(); hideBubble(); hideNews(); hideHistory(); hideTodos(); hideClaude()
        let frames = Journeys.spread(water: water, feet: feetPoint(on: screen), bounds: CGRect(origin: .zero, size: screen.frame.size), heat: vm.holo.temper,
                                     tint: settings.data.holoMoodColours ? .full(water ? .cool : .alert) : .none)
        panel.orderOut(nil)
        runJourney(frames, hero: hero, on: screen) { [weak self] in
            guard let self else { return }
            panel.orderFrontRegardless()
            vm.start()
            completion()
        }
    }

    /// A drawing from morgan_draw across the whole screen: hide the pet, fly the light out through every keyframe,
    /// bring it back, show the pet again.
    func lightShow(_ spec: HoloDrawing, hero: PetCharacter, completion: @escaping () -> Void) {
        guard !travelling, let screen = panel.screen ?? NSScreen.main else { completion(); return }
        vm.cancelTrick(); hideBubble(); hideNews(); hideHistory(); hideTodos(); hideClaude()
        let frames = Journeys.light(spec, feet: feetPoint(on: screen), bounds: CGRect(origin: .zero, size: screen.frame.size), heat: vm.holo.temper)
        panel.orderOut(nil)
        runJourney(frames, hero: hero, on: screen) { [weak self] in
            guard let self else { return }
            panel.orderFrontRegardless()
            vm.start()
            completion()
        }
    }

    private func runJourney(_ frames: [JourneyFrame], hero: PetCharacter, on screen: NSScreen, completion: @escaping () -> Void) {
        let jp = JourneyPanel(screen: screen)
        jp.canvas.holoColors = HoloColors(palette: vm.palette)
        journeyPanel = jp
        journeyFrames = frames
        journeyIndex = 0
        travelling = true
        jp.orderFrontRegardless()
        journeyTimer?.invalidate()
        let started = Date()
        var lastTick = Date()
        journeyTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / Journeys.fps, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if JourneyView.profile {
                let gap = Date().timeIntervalSince(lastTick) * 1000
                if gap > 120 { fputs(String(format: "[profile] journey tick gap %.0f ms at frame %d/%d\n", gap, journeyIndex, journeyFrames.count), stderr) }
                lastTick = Date()
            }
            // elapsed-time driven: if drawing lags, skip frames rather than stretch the trip (sounds of skipped frames still fire)
            let target = min(journeyFrames.count, Int(Date().timeIntervalSince(started) * Journeys.fps) + 1)
            if journeyIndex >= journeyFrames.count {
                t.invalidate(); journeyTimer = nil
                let t0 = CFAbsoluteTimeGetCurrent()
                jp.orderOut(nil); journeyPanel = nil; travelling = false
                journeyFrames = []
                completion()
                if JourneyView.profile { fputs(String(format: "[profile] journey hand-back %.0f ms\n", (CFAbsoluteTimeGetCurrent() - t0) * 1000), stderr) }
                return
            }
            while journeyIndex < target - 1, journeyIndex < journeyFrames.count - 1 {
                if let snd = journeyFrames[journeyIndex].sound, settings.data.soundsEnabled, settings.data.trickSounds { SFX.shared.play(snd, volume: settings.data.trickGain) }
                journeyIndex += 1
            }
            let f = journeyFrames[journeyIndex]
            if let snd = f.sound, settings.data.soundsEnabled, settings.data.trickSounds { SFX.shared.play(snd, volume: settings.data.trickGain) }
            jp.canvas.frame_ = f
            jp.canvas.needsDisplay = true
            journeyIndex += 1
        }
    }

    // MARK: Context menu

    private func showMenu(_ event: NSEvent) {
        let menu = NSMenu()
        let pet = settings.petName
        menu.addItem(ClosureMenuItem("Talk to \(pet)…") { [weak self] in self?.openChat() })
        menu.addItem(ClosureMenuItem("Remember something…") { [weak self] in self?.openChat(prefill: "remember ") })
        menu.addItem(ClosureMenuItem("Remind me…") { [weak self] in self?.openChat(prefill: "remind me to ") })
        menu.addItem(ClosureMenuItem("Say something") { [weak self] in self?.brain?.sayRandom() })
        menu.addItem(ClosureMenuItem("Do a trick") { [weak self] in self?.brain?.playTrick(nil) })
        menu.addItem(ClosureMenuItem("Tech news") { [weak self] in self?.brain?.openNewsPanel() })
        menu.addItem(ClosureMenuItem("Chat history…") { [weak self] in self?.brain?.openHistory() })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Go home (to the notch)") { [weak self] in self?.brain?.goHome() })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("What do you remember?") { [weak self] in self?.brain?.handleInput("what do you remember") })
        menu.addItem(ClosureMenuItem("Reminders") { [weak self] in self?.brain?.handleInput("reminders") })
        menu.addItem(.separator())
        let mute = ClosureMenuItem("Trick sounds") { [weak self] in self?.settings.data.trickSounds.toggle() }
        mute.state = settings.data.trickSounds ? .on : .off
        menu.addItem(mute)
        menu.addItem(ClosureMenuItem("Quiet for 1 hour") { [weak self] in self?.brain?.snooze(minutes: 60) })
        menu.addItem(ClosureMenuItem("Hide for 1 hour") { [weak self] in self?.brain?.hide(minutes: 60) })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Settings…", key: ",") { (NSApp.delegate as? AppDelegate)?.openSettings() })
        menu.addItem(ClosureMenuItem("Quit \(pet)", key: "q") { NSApp.terminate(nil) })
        NSMenu.popUpContextMenu(menu, with: event, for: container)
    }
}
