import AppKit

/// The one menu MORGAN shows, from the status bar and from a right-click on the light: the shiny things at the top,
/// everything else under "More".
@MainActor
enum MorganMenu {
    static func fill(_ menu: NSMenu, app: AppDelegate) {
        menu.removeAllItems()
        let pet = app.settings.petName
        let brain = app.brain
        let d = app.settings.data

        // the headline features
        menu.addItem(ClosureMenuItem("Talk to \(pet)…", key: "t") { app.pet.openChat() })
        menu.addItem(ClosureMenuItem("Ask Claude…") { app.pet.openChat(prefill: "ask claude ") })
        menu.addItem(ClosureMenuItem("Open the day map", key: "d") { app.openDayMap() })
        if d.claudeWatchEnabled, let b = brain {
            let waiting = b.waitingClaudeCount, count = b.claudeSessions.count
            menu.addItem(ClosureMenuItem(waiting > 0 ? "Claude sessions… (\(waiting) waiting)" : (count > 0 ? "Claude sessions… (\(count))" : "Claude sessions…")) { brain?.openClaudePanel() })
        }
        menu.addItem(ClosureMenuItem("Do a trick") { brain?.playTrick(nil) })
        if let t = brain?.focusMenuTitle { menu.addItem(ClosureMenuItem(t) { brain?.stopFocus() }) }
        else { menu.addItem(ClosureMenuItem("Focus \(d.focusMinutes) min") { brain?.startFocus() }) }
        menu.addItem(.separator())

        // where the light is
        if d.atHome { menu.addItem(ClosureMenuItem("Bring \(pet) back") { brain?.comeBack() }) }
        else {
            menu.addItem(ClosureMenuItem("Send \(pet) home (to the notch)") { brain?.goHome() })
            menu.addItem(ClosureMenuItem(app.pet.hidden ? "Show \(pet)" : "Hide \(pet) for 1 hour") { if app.pet.hidden { app.pet.toggleVisibility() } else { brain?.hide(minutes: 60) } })
        }
        menu.addItem(ClosureMenuItem("Quiet for 1 hour") { brain?.snooze(minutes: 60) })
        menu.addItem(.separator())

        // everything else
        let more = NSMenu()
        more.addItem(ClosureMenuItem("Tell me about my day") { brain?.handleInput("day map") })
        more.addItem(ClosureMenuItem("Rethink my day (deep model)") { brain?.goldfish.think { r in brain?.say("Day map: \(r).", duration: 5) } })
        more.addItem(ClosureMenuItem("What's on my screen?") { brain?.scanScreen(announce: true) })
        more.addItem(.separator())
        more.addItem(ClosureMenuItem("Remember something…") { app.pet.openChat(prefill: "remember ") })
        more.addItem(ClosureMenuItem("What do you remember?") { brain?.handleInput("what do you remember") })
        more.addItem(ClosureMenuItem("Remind me…") { app.pet.openChat(prefill: "remind me to ") })
        more.addItem(ClosureMenuItem("Reminders") { brain?.handleInput("reminders") })
        let openN = brain?.memory.openTodos.count ?? 0
        more.addItem(ClosureMenuItem(openN > 0 ? "To-dos (\(openN))…" : "To-dos…") { brain?.openTodos() })
        more.addItem(.separator())
        let clip = NSMenu()
        let modes: [(String, ClipMode)] = [("Explain", .explain), ("Summarise", .summarise), ("Fix grammar", .fix),
                                           ("Translate to English", .translate("English")), ("Draft a reply", .reply), ("Regex from description", .regex)]
        for (title, mode) in modes { clip.addItem(ClosureMenuItem(title) { brain?.clipboardBrain(mode) }) }
        clip.addItem(.separator())
        clip.addItem(ClosureMenuItem("Copy last answer") { brain?.copyLastClipAnswer() })
        let clipItem = NSMenuItem(title: "Clipboard brain", action: nil, keyEquivalent: ""); clipItem.submenu = clip
        more.addItem(clipItem)
        if d.devBuddyEnabled || !d.watchedRepos.isEmpty || d.prRadarEnabled || d.claudeWatchEnabled, let b = brain {
            let dev = NSMenu()
            let prs = b.prMenuItems
            if prs.isEmpty { dev.addItem(ClosureMenuItem("Check my pull requests") { brain?.pollPRs(announce: true) }) }
            else {
                for pr in prs.prefix(12) {
                    let repo = (pr.repo as NSString).lastPathComponent
                    dev.addItem(ClosureMenuItem(String("\(repo): \(pr.title.prefix(42)) — \(pr.note)")) { brain?.openPR(pr) })
                }
                dev.addItem(.separator())
                dev.addItem(ClosureMenuItem("Refresh pull requests") { brain?.pollPRs(announce: true) })
            }
            dev.addItem(ClosureMenuItem("Check repos now") { brain?.checkRepos(announce: true) })
            dev.addItem(.separator())
            dev.addItem(ClosureMenuItem(d.claudeWatchEnabled ? "Stop watching Claude sessions" : "Watch Claude sessions") { app.settings.data.claudeWatchEnabled.toggle() })
            if d.logWatchEnabled { dev.addItem(ClosureMenuItem("Stop watching log") { brain?.stopLogWatch() }) }
            let devItem = NSMenuItem(title: "Dev buddy", action: nil, keyEquivalent: ""); devItem.submenu = dev
            more.addItem(devItem)
        }
        more.addItem(ClosureMenuItem("Tech news") { brain?.openNewsPanel() })
        more.addItem(ClosureMenuItem("Chat history…") { brain?.openHistory() })
        more.addItem(.separator())
        more.addItem(ClosureMenuItem("Say something") { brain?.sayRandom() })
        if brain?.focusMenuTitle == nil { more.addItem(ClosureMenuItem("Break \(d.breakMinutes) min") { brain?.startBreak() }) }
        more.addItem(ClosureMenuItem("Bring \(pet) back to the corner") { app.pet.resetPosition() })
        let sounds = ClosureMenuItem("Trick sounds") { app.settings.data.trickSounds.toggle() }
        sounds.state = d.trickSounds ? .on : .off
        more.addItem(sounds)
        more.addItem(ClosureMenuItem("Reload presets") {
            app.presets.load(userPath: app.settings.data.presetsPath)
            brain?.say("Presets reloaded. \(app.presets.totalLines) lines loaded.", duration: 4)
        })
        let moreItem = NSMenuItem(title: "More", action: nil, keyEquivalent: ""); moreItem.submenu = more
        menu.addItem(moreItem)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Settings…", key: ",") { app.openSettings() })
        menu.addItem(ClosureMenuItem("Quit \(pet)", key: "q") { NSApp.terminate(nil) })
    }
}
