import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    init(app: AppDelegate) {
        let view = SettingsView(settings: app.settings, memory: app.memory, presets: app.presets, brain: app.brain)
        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: host)
        window.title = "\(app.settings.petName) Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }
    required init?(coder: NSCoder) { fatalError("not supported") }
}
