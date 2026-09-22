import AppKit
import Combine

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private unowned let app: AppDelegate
    private var cancellables = Set<AnyCancellable>()

    init(app: AppDelegate) {
        self.app = app
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        updateIcon()
        app.settings.$data.receive(on: RunLoop.main).sink { [weak self] _ in self?.updateIcon() }.store(in: &cancellables)
    }

    /// Subscribe to the brain once it exists (focus countdown in the menu bar).
    func bind() {
        app.brain.$menuBarTitle.receive(on: RunLoop.main).sink { [weak self] t in self?.setTitle(t) }.store(in: &cancellables)
    }

    private func setTitle(_ t: String?) {
        if let t {
            item.length = NSStatusItem.variableLength
            item.button?.imagePosition = .imageLeading
            item.button?.title = " " + t
        } else {
            item.button?.title = ""
            item.button?.imagePosition = .imageOnly
            item.length = NSStatusItem.squareLength
        }
    }

    private func updateIcon() {
        let d = app.settings.data
        let img = IconRenderer.headImage(for: Characters.get(d.characterID), pixel: 0.375,
                                         primary: d.primaryColor, secondary: d.secondaryColor, accent: d.accentColor)
        img.isTemplate = false
        item.button?.image = img
        item.button?.toolTip = d.petName
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let pet = app.settings.petName
        let brain = app.brain
        if app.settings.data.atHome {
            menu.addItem(ClosureMenuItem("Bring \(pet) back") { brain?.comeBack() })
        } else {
            menu.addItem(ClosureMenuItem("Send \(pet) home (to the notch)") { brain?.goHome() })
            menu.addItem(ClosureMenuItem(app.pet.hidden ? "Show \(pet)" : "Hide \(pet)") { [weak self] in self?.app.pet.toggleVisibility() })
        }
        menu.addItem(ClosureMenuItem("Talk to \(pet)…") { [weak self] in self?.app.pet.openChat() })
        menu.addItem(ClosureMenuItem("Say something") { brain?.sayRandom() })
        menu.addItem(ClosureMenuItem("Do a trick") { brain?.playTrick(nil) })
        if let t = brain?.focusMenuTitle {
            menu.addItem(ClosureMenuItem(t) { brain?.stopFocus() })
        } else {
            menu.addItem(ClosureMenuItem("Focus \(app.settings.data.focusMinutes) min") { brain?.startFocus() })
            menu.addItem(ClosureMenuItem("Break \(app.settings.data.breakMinutes) min") { brain?.startBreak() })
        }
        let clip = NSMenu()
        let modes: [(String, ClipMode)] = [("Explain", .explain), ("Summarise", .summarise), ("Fix grammar", .fix),
                                           ("Translate to English", .translate("English")), ("Draft a reply", .reply), ("Regex from description", .regex)]
        for (title, mode) in modes { clip.addItem(ClosureMenuItem(title) { brain?.clipboardBrain(mode) }) }
        clip.addItem(.separator())
        clip.addItem(ClosureMenuItem("Copy last answer") { brain?.copyLastClipAnswer() })
        let clipItem = NSMenuItem(title: "Clipboard brain", action: nil, keyEquivalent: "")
        clipItem.submenu = clip
        menu.addItem(clipItem)
        menu.addItem(ClosureMenuItem("Tech news") { brain?.openNewsPanel() })
        menu.addItem(ClosureMenuItem("Chat history…") { brain?.openHistory() })
        menu.addItem(ClosureMenuItem("What's on my screen?") { brain?.scanScreen(announce: true) })
        let openN = app.brain.memory.openTodos.count
        menu.addItem(ClosureMenuItem(openN > 0 ? "To-dos (\(openN))…" : "To-dos…") { brain?.openTodos() })
        if app.settings.data.devBuddyEnabled || !app.settings.data.watchedRepos.isEmpty || app.settings.data.prRadarEnabled || app.settings.data.claudeWatchEnabled {
            let dev = NSMenu()
            let prs = app.brain.prMenuItems
            if prs.isEmpty {
                dev.addItem(ClosureMenuItem("Check my pull requests") { brain?.pollPRs(announce: true) })
            } else {
                for pr in prs.prefix(12) {
                    let repo = (pr.repo as NSString).lastPathComponent
                    let t = "\(repo): \(pr.title.prefix(42)) — \(pr.note)"
                    dev.addItem(ClosureMenuItem(String(t)) { brain?.openPR(pr) })
                }
                dev.addItem(.separator())
                dev.addItem(ClosureMenuItem("Refresh") { brain?.pollPRs(announce: true) })
            }
            dev.addItem(.separator())
            dev.addItem(ClosureMenuItem("Check repos now") { brain?.checkRepos(announce: true) })
            let cw = app.settings.data.claudeWatchEnabled
            let waiting = app.brain.waitingClaudeCount
            let count = app.brain.claudeSessions.count
            dev.addItem(ClosureMenuItem(waiting > 0 ? "Claude sessions… (\(waiting) waiting)" : (count > 0 ? "Claude sessions… (\(count))" : "Claude sessions…")) { brain?.openClaudePanel() })
            dev.addItem(ClosureMenuItem(cw ? "Stop watching Claude sessions" : "Watch Claude sessions") { [weak self] in
                self?.app.settings.data.claudeWatchEnabled.toggle()
            })
            if app.settings.data.logWatchEnabled { dev.addItem(ClosureMenuItem("Stop watching log") { brain?.stopLogWatch() }) }
            let devItem = NSMenuItem(title: "Dev buddy", action: nil, keyEquivalent: "")
            devItem.submenu = dev
            menu.addItem(devItem)
        }
        menu.addItem(ClosureMenuItem("Bring \(pet) back to corner") { [weak self] in self?.app.pet.resetPosition() })
        menu.addItem(.separator())
        let chars = NSMenu()
        for c in Characters.all {
            let it = ClosureMenuItem("\(c.name) — \(c.tagline)") { brain?.switchCharacter(c) }
            it.state = c.id == app.settings.data.characterID ? .on : .off
            chars.addItem(it)
        }
        let ci = NSMenuItem(title: "Character", action: nil, keyEquivalent: "")
        ci.submenu = chars
        menu.addItem(ci)
        let mute = ClosureMenuItem("Trick sounds") { [weak self] in self?.app.settings.data.trickSounds.toggle() }
        mute.state = app.settings.data.trickSounds ? .on : .off
        menu.addItem(mute)
        menu.addItem(ClosureMenuItem("Quiet for 1 hour") { brain?.snooze(minutes: 60) })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Settings…", key: ",") { [weak self] in self?.app.openSettings() })
        menu.addItem(ClosureMenuItem("Reload presets") { [weak self] in
            guard let self else { return }
            app.presets.load(userPath: app.settings.data.presetsPath)
            brain?.say("Presets reloaded. \(app.presets.totalLines) lines loaded.", duration: 4)
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Quit \(pet)", key: "q") { NSApp.terminate(nil) })
    }
}
