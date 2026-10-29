import SwiftUI
import Combine

/// Drives MORGAN's state at 8 fps (the hologram itself runs at display rate in HologramCanvas): the idle view or the
/// expanded scene canvas, speech, sleep, dragging, and the scene keyframes whose captions and sounds go to the brain.
@MainActor
final class PetViewModel: ObservableObject {
    @Published var palette: [Character: Color]
    @Published var scale: CGFloat
    @Published private(set) var expanded = false
    /// MORGAN's particle system.
    let holo = HologramModel()
    private(set) var holoTrick: HoloTrick?
    private var holoTrickStart: TimeInterval = 0
    private var holoBeatFired = -1
    /// The bubble is waiting on the LLM: the hologram shows its spinner ring.
    var holoThinking = false { didSet { holo.thinking = holoThinking } }
    var hovered = false { didSet { holo.hovered = hovered } }
    /// The chat box is open: the hologram listens.
    var holoListening = false { didSet { holo.setListening(holoListening) } }

    private(set) var character: PetCharacter
    var talkingUntil: Date?
    var wavingUntil: Date?
    var happyUntil: Date?
    var held = false { didSet { if held { cancelTrick() } } }
    var sleeping = false

    /// Fired at the first tick of each scene beat (captions / sounds) and when a scene ends.
    var onTrickStep: ((TrickStep) -> Void)?
    var onTrickEnd: (() -> Void)?
    var onTrickCancel: (() -> Void)?

    private var timer: Timer?

    init(character: PetCharacter, scale: CGFloat, primary: String?, secondary: String?, accent: String?) {
        self.character = character
        self.scale = scale
        self.palette = character.colors(primary: primary, secondary: secondary, accent: accent)
    }

    var isPlayingTrick: Bool { holoTrick != nil }

    /// Size of the hosting view for the current mode.
    var viewSize: CGSize {
        expanded
            ? CGSize(width: CGFloat(SpriteConst.canvasWidth) * scale, height: CGFloat(SpriteConst.canvasHeight + 1) * scale)
            : CGSize(width: CGFloat(SpriteConst.width) * scale, height: CGFloat(SpriteConst.height + 2) * scale)
    }
    /// How far the visible sprite's top is below the view's top (0 when idle, spriteY rows when expanded).
    var topInset: CGFloat { expanded ? CGFloat(SpriteConst.spriteY) * scale : 0 }
    /// Horizontal shift of the view origin between idle and expanded modes.
    var expandShift: CGFloat { CGFloat(SpriteConst.spriteX) * scale }
    /// Size of one fine pixel in points.
    var pixel: CGFloat { scale / CGFloat(SpriteConst.f) }

    func apply(character: PetCharacter, scale: CGFloat, primary: String?, secondary: String?, accent: String?) {
        self.character = character
        self.scale = scale
        self.palette = character.colors(primary: primary, secondary: secondary, accent: accent)
        step()
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.125, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
    }
    func stop() { timer?.invalidate(); timer = nil }

    func talk(for seconds: TimeInterval) { talkingUntil = Date().addingTimeInterval(seconds) }
    func wave(for seconds: TimeInterval = 1.6) { wavingUntil = Date().addingTimeInterval(seconds) }
    func happy(for seconds: TimeInterval = 1.2) { happyUntil = Date().addingTimeInterval(seconds) }

    func cancelTrick() {
        guard holoTrick != nil else { return }
        holoTrick = nil; holo.cancelTrick()
        if expanded { expanded = false }
        step()
        onTrickCancel?()
        onTrickEnd?()
    }

    func play(holo t: HoloTrick) {
        guard !held else { return }
        let now = Date().timeIntervalSinceReferenceDate
        if t.kind == .action, let cur = holoTrick {
            if cur.kind != .action { return }                                  // a reaction never interrupts a set piece
            if now - holoTrickStart < 0.5 { return }                           // the same event announced twice
        }
        holoTrick = t; holoTrickStart = now; holoBeatFired = -1
        holo.startTrick(t, at: now)
        if t.kind != .action { wavingUntil = nil; happyUntil = nil; talkingUntil = nil }
        if !expanded { expanded = true }
    }

    /// 8 fps bookkeeping: mirror the pet's state into the model and fire beat captions / sounds.
    func step() {
        let now = Date()
        holo.sleeping = sleeping; holo.held = held
        holo.talking = (talkingUntil ?? .distantPast) > now
        holo.happy = (happyUntil ?? .distantPast) > now || (wavingUntil ?? .distantPast) > now
        if holo.lowPower != sleeping { holo.lowPower = sleeping }
        if held, NSEvent.pressedMouseButtons == 0 { held = false }                 // a drag whose mouse-up never arrived: not held any more
        guard let t = holoTrick else { return }
        if now.timeIntervalSinceReferenceDate - holoTrickStart > t.duration + 5 {     // a scene never outlives itself, whatever went wrong
            holoTrick = nil; holo.finishTrick(); if expanded { expanded = false }; onTrickEnd?(); return
        }
        if let b = t.beat(at: now.timeIntervalSinceReferenceDate - holoTrickStart) {
            if b.index != holoBeatFired {
                holoBeatFired = b.index
                let beat = t.beats[b.index]
                // ticks carry the caption's lifetime: the beat plus a moment, so it can actually be read
                if beat.caption != nil || beat.sound != nil { onTrickStep?(TrickStep(ticks: Int((beat.duration + 2.5) * 8), caption: beat.caption, sound: beat.sound)) }
            }
        } else {
            holoTrick = nil; holo.finishTrick()
            if expanded { expanded = false }
            onTrickEnd?()
        }
    }
}

struct SpriteContainerView: View {
    @ObservedObject var vm: PetViewModel
    var body: some View {
        HologramCanvas(model: vm.holo, geometry: HoloGeometry.pet(expanded: vm.expanded, px: vm.pixel), colors: HoloColors(palette: vm.palette))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}
