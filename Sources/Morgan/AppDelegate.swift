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
    private var settingsWindow: SettingsWindowController?
    private var cancellables = Set<AnyCancellable>()
    private var lastHotkeys: String?

    /// Keeps App Nap off: a pet that animates at 50 fps must never be put to sleep for being "in the background".
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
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
        if settings.data.atHome { pet.hide() } else { pet.show() }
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

    func applicationWillTerminate(_ notification: Notification) {
        pet?.savePosition()
    }

    var dayMapWindow: DayMapWindowController?
    /// The day map, as a window.
    func openDayMap(day: Date? = nil, pane: DayMapModel.Pane? = nil, activate: Bool = true) {
        guard let brain else { return }
        if dayMapWindow == nil { dayMapWindow = DayMapWindowController(brain: brain) }
        dayMapWindow?.show(day: day, pane: pane, activate: activate)
    }

    func openSettings() {
        if settingsWindow == nil { settingsWindow = SettingsWindowController(app: self) }
        settingsWindow?.window?.title = "\(settings.petName) Settings"
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
    }

    @objc private func showSettings() { openSettings() }

    /// Minimal main menu so ⌘C/⌘V/⌘, work in text fields of an accessory app.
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
        NSApp.mainMenu = main
    }
}
