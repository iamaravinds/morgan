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

    func menuNeedsUpdate(_ menu: NSMenu) { MorganMenu.fill(menu, app: app) }
}
