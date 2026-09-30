import AppKit
import SwiftUI

/// Transparent, borderless, non-activating panel that floats over everything incl. fullscreen spaces.
class FloatingPanel: NSPanel {
    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        level = .floating
    }

    func applyLevel(overFullscreen: Bool) {
        level = overFullscreen ? .statusBar : .floating
    }

    override var canBecomeMain: Bool { false }
}

final class PetPanel: FloatingPanel {
    override var canBecomeKey: Bool { false }
}

final class BubblePanel: FloatingPanel {
    override var canBecomeKey: Bool { true }
    init() {
        super.init(size: CGSize(width: 260, height: 60))
        becomesKeyOnlyIfNeeded = true
    }
}

/// Handles click / drag / right-click for the pet. The SwiftUI sprite underneath is hit-test transparent.
final class PetContainerView: NSView {
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onRightClick: ((NSEvent) -> Void)?
    var onDragStateChange: ((Bool) -> Void)?
    var onDragEnd: (() -> Void)?
    var onHoverChange: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateTrackingAreas() }
    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }

    private var dragStartMouse = NSPoint.zero
    private var dragStartOrigin = NSPoint.zero
    private var dragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin ?? .zero
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x
        let dy = now.y - dragStartMouse.y
        if !dragging && (abs(dx) + abs(dy)) > 3 {
            dragging = true
            onDragStateChange?(true)
        }
        if dragging {
            window.setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging {
            dragging = false
            onDragStateChange?(false)
            onDragEnd?()
        } else if event.clickCount == 2 {
            onDoubleClick?()
        } else {
            onClick?()
        }
    }

    /// Called when the window is resized mid-drag (trick canvas expand/shrink) so the drag math stays continuous.
    func adjustDragOrigin(by delta: NSPoint) {
        dragStartOrigin.x += delta.x
        dragStartOrigin.y += delta.y
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?(event)
    }
}

/// NSHostingView that never captures mouse events (lets PetContainerView handle them).
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    required init(rootView: Content) { super.init(rootView: rootView) }
    @MainActor required init?(coder: NSCoder) { fatalError("not supported") }
}

/// NSMenuItem with a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }
    required init(coder: NSCoder) { fatalError("not supported") }
    @objc private func fire() { handler() }
}
