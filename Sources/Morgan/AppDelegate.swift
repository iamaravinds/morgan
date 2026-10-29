import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var settings: Settings!
    var memory: MemoryStore!
    var presets: Presets!
    var brain: Brain!
    var pet: PetWindowController!
    var statusBar: StatusBarController!
    private var cancellables = Set<AnyCancellable>()
    private var lastHotkeys: String?

    /// Keeps App Nap off: a pet that animates at 50 fps must never be put to sleep for being "in the background".
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // one Morgan, and launchd's copy when the launch agent is installed: a hand-launched copy kickstarts the agent and leaves;
        // the managed copy replaces any twin it finds
        let managed = ProcessInfo.processInfo.environment["MORGAN_MANAGED"] == "1"
        let agent = NSHomeDirectory() + "/Library/LaunchAgents/com.aravind.morgan.plist"
        let twins = NSRunningApplication.runningApplications(withBundleIdentifier: "com.aravind.morgan").filter { $0.processIdentifier != getpid() }
        if !managed, FileManager.default.fileExists(atPath: agent) {
            NSLog("[morgan] launchd manages Morgan; kickstarting it and leaving")
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl"); p.arguments = ["kickstart", "gui/\(getuid())/com.aravind.morgan"]; try? p.run()
            NSApp.terminate(nil); return
        }
        for twin in twins {
            if managed {
                NSLog("[morgan] launchd's copy replaces pid %d", twin.processIdentifier)
                twin.terminate()
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if !twin.isTerminated { twin.forceTerminate() } }
            } else { NSLog("[morgan] already running as pid %d; leaving", twin.processIdentifier); twin.activate(); NSApp.terminate(nil); return }
        }
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Morgan animates on the desktop")
        settings = Settings.shared
        memory = MemoryStore.shared
        presets = Presets.shared
        presets.load(userPath: settings.data.presetsPath)
        installMainMenu()
        pet = PetWindowController(settings: settings)
        brain = Brain(settings: settings, memory: memory, presets: presets, pet: pet)
        pet.brain = brain
        brain.goldfish.start()
        statusBar = StatusBarController(app: self)
        Notifier.shared.requestAuthorization()
        if settings.data.atHome { settings.data.atHome = false; NSLog("[morgan] was parked in the notch; back with the app") }   // parking is for now, not for ever: a restart brings it back
        pet.show()
        brain.start()
        statusBar.bind()
        installIPC()
        registerHotkeys()
        settings.$data.receive(on: RunLoop.main).sink { [weak self] d in
            guard let self else { return }
            let key = "\(d.hotkeysEnabled)|\(d.hotkeyChat)|\(d.hotkeyTrick)|\(d.hotkeyHome)|\(d.hotkeyFocus)|\(d.hotkeyClipboard)"
            if let last = lastHotkeys, last == key { return }
            registerHotkeys()
        }.store(in: &cancellables)
    }

    /// Global shortcuts: focus chat, play a trick, switch hero.
    func registerHotkeys() {
        let d = settings.data
        lastHotkeys = "\(d.hotkeysEnabled)|\(d.hotkeyChat)|\(d.hotkeyTrick)|\(d.hotkeyHome)|\(d.hotkeyFocus)|\(d.hotkeyClipboard)"
        let mgr = HotKeyManager.shared
        mgr.unregisterAll()
        guard d.hotkeysEnabled else { return }
        mgr.register(d.hotkeyChat) { [weak self] in
            guard let self else { return }
            if pet.bubble.mode == .chat { pet.hideBubble() } else { pet.openChat() }
        }
        mgr.register(d.hotkeyTrick) { [weak self] in self?.brain.playTrick(nil) }
        mgr.register(d.hotkeyHome) { [weak self] in self?.brain.toggleHome() }
        mgr.register(d.hotkeyFocus) { [weak self] in
            guard let b = self?.brain else { return }
            if b.focus == nil { b.startFocus() } else { b.stopFocus() }
        }
        mgr.register(d.hotkeyClipboard) { [weak self] in self?.brain.clipboardBrain() }
    }

    /// Shell hook: `Morgan --send "remember I like chai"` / `Morgan --say "hello"` (Raycast/Alfred/cron friendly).
    private func installIPC() {
        // a local Mach message port, request and reply with no daemon in between: `Morgan --rpc`, the hooks and the MCP server try it first.
        // It lives on its own thread: each request hops to the main actor as a Task and waits for the answer. Never
        // MainActor.assumeIsolated in a C callback: the runtime's executor check crashed on it three times.
        let box = PortBox(delegate: self)
        portBox = box
        let thread = Thread {
            var ctx = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(box).toOpaque(), retain: nil, release: nil, copyDescription: nil)
            guard let port = CFMessagePortCreateLocal(nil, MorganIPC.portName as CFString, { _, _, data, info in
                guard let info, let data else { return nil }
                return Unmanaged.passRetained(Unmanaged<PortBox>.fromOpaque(info).takeUnretainedValue().answer(data as Data) as CFData)
            }, &ctx, nil), let source = CFMessagePortCreateRunLoopSource(nil, port, 0) else { NSLog("[morgan] message port not available; distributed notifications only"); return }
            box.port = port
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
            CFRunLoopRun()
        }
        thread.name = "morgan.ipc"
        thread.start()
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: Notification.Name("com.aravind.morgan.input"), object: nil, queue: .main) { [weak self] n in
            guard let text = n.userInfo?["text"] as? String else { return }
            Task { @MainActor in self?.brain.handleInput(text) }
        }
        dnc.addObserver(forName: Notification.Name("com.aravind.morgan.say"), object: nil, queue: .main) { [weak self] n in
            guard let text = n.userInfo?["text"] as? String else { return }
            Task { @MainActor in self?.brain.say(text, wave: true, sound: self?.settings.data.chatterSound) }
        }
        // `Morgan --notify ok|fail "text"` (scripts/morgan-notify): the hero reports a finished command
        dnc.addObserver(forName: Notification.Name("com.aravind.morgan.notify"), object: nil, queue: .main) { [weak self] n in
            guard let text = n.userInfo?["text"] as? String else { return }
            let status = n.userInfo?["status"] as? String ?? "ok"
            Task { @MainActor in self?.brain.notify(status: status, text: text) }
        }
        // `com.aravind.morgan.rpc` {"op": …}: structured control from the MCP server (`Morgan --mcp`) or any script; answered on .rpc.reply
        dnc.addObserver(forName: Notification.Name("com.aravind.morgan.rpc"), object: nil, queue: .main) { [weak self] n in
            guard let id = n.userInfo?["id"] as? String, let json = n.userInfo?["json"] as? String else { return }
            Task { @MainActor in self?.brain.rpc(id: id, json: json) }
        }
        // `Morgan --claude '<json>'` (scripts/morgan-claude-hook): a Claude Code session finished or is waiting
        dnc.addObserver(forName: Notification.Name("com.aravind.morgan.claude"), object: nil, queue: .main) { [weak self] n in
            guard let text = n.userInfo?["text"] as? String else { return }
            Task { @MainActor in self?.brain.claudeEvent(text) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    /// ⌘Q with the Morgan window up closes the window; the pet lives on. Quit is the menu item, or ⌘Q with no window.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let w = dayMapWindow?.window, w.isVisible, let e = NSApp.currentEvent, e.type == .keyDown, e.modifierFlags.contains(.command), e.charactersIgnoringModifiers?.lowercased() == "q" {
            w.performClose(nil); return .terminateCancel
        }
        NSLog("[morgan] quitting (event type %d)", NSApp.currentEvent?.type.rawValue ?? 0)
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        pet?.savePosition()
    }

    var dayMapWindow: DayMapWindowController?
    private var portBox: PortBox?
    /// The day map, as a window.
    func openDayMap(day: Date? = nil, pane: DayMapModel.Pane? = nil, activate: Bool = true) {
        guard let brain else { return }
        if dayMapWindow == nil { dayMapWindow = DayMapWindowController(brain: brain) }
        dayMapWindow?.show(day: day, pane: pane, activate: activate)
    }

    func openSettings() { openDayMap(pane: .general) }

    @objc private func showSettings() { openSettings() }

    /// The Dock icon, shown while the window is open, brings the window back when it was minimised.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openDayMap() }
        return true
    }

    /// The main menu: ⌘C/⌘V/⌘, in text fields, and full screen, minimise and close for the window while Morgan is a regular app.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Morgan", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let viewItem = NSMenuItem()
        let view = NSMenu(title: "View")
        let full = view.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        full.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = view
        main.addItem(viewItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = main
    }
}

/// Answers message-port requests on the port's own thread: each hops to the main actor and waits for the reply. Ops that
/// finish later answer "pending" at once (their result follows on the notification), so the wait is short.
final class PortBox: @unchecked Sendable {
    weak var delegate: AppDelegate?
    var port: CFMessagePort?
    private final class Reply: @unchecked Sendable {
        private let lock = NSLock(); private var data: Data?
        func set(_ d: Data) { lock.lock(); data = d; lock.unlock() }
        func get() -> Data? { lock.lock(); defer { lock.unlock() }; return data }
    }
    init(delegate: AppDelegate) { self.delegate = delegate }
    func answer(_ data: Data) -> Data {
        let json = String(data: data, encoding: .utf8) ?? "{}"
        let reply = Reply(), sem = DispatchSemaphore(value: 0)
        let delegate = self.delegate
        Task { @MainActor in
            reply.set(delegate?.brain.rpcSync(json: json) ?? Data("{\"ok\":false,\"error\":\"not ready\"}".utf8))
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 30)
        return reply.get() ?? Data("{\"ok\":false,\"error\":\"no answer in time\"}".utf8)
    }
}
