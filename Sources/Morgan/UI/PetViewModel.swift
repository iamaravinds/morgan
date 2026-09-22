import SwiftUI
import Combine

/// Drives the sprite animation at 8 fps. Idle: small 20×25 grid. Tricks: expands to the 44×36 canvas.
@MainActor
final class PetViewModel: ObservableObject {
    @Published var frame: SpriteFrame
    @Published var palette: [Character: Color]
    @Published var scale: CGFloat
    @Published var smooth: Bool
    @Published private(set) var expanded = false

    private(set) var character: PetCharacter
    var talkingUntil: Date?
    var wavingUntil: Date?
    var happyUntil: Date?
    var held = false { didSet { if held { cancelTrick() } } }
    var sleeping = false

    /// Fired at the first tick of each trick step (captions / sounds) and when a trick ends.
    var onTrickStep: ((TrickStep) -> Void)?
    var onTrickEnd: (() -> Void)?
    var onTrickCancel: (() -> Void)?

    private var tick = 0
    private var blinkUntil = -1
    private var nextBlinkTick = 24
    private var glanceUntil = -1
    private var glanceDir: Pose = .lookLeft
    private var nextGlanceTick = 80
    private var timer: Timer?
    private var trick: Trick?
    private var trickStart = 0

    init(character: PetCharacter, scale: CGFloat, smooth: Bool, primary: String?, secondary: String?, accent: String?) {
        self.character = character
        self.scale = scale
        self.smooth = smooth
        self.palette = character.colors(primary: primary, secondary: secondary, accent: accent)
        self.frame = PetViewModel.small(SpriteBuilder.sprite(.idle, for: character), dy: 0)
    }

    var isPlayingTrick: Bool { trick != nil }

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

    private var trickProgress = 0.0
    private var lastStepStart = -1

    func play(_ t: Trick) {
        guard !held else { return }
        trick = t
        trickStart = tick + 1
        trickProgress = 0
        lastStepStart = -1
        wavingUntil = nil; happyUntil = nil; talkingUntil = nil
        if !expanded { expanded = true }
    }

    func cancelTrick() {
        guard trick != nil else { return }
        trick = nil
        if expanded { expanded = false }
        step()
        onTrickCancel?()
        onTrickEnd?()
    }

    /// Idle frame: the 40×48 sprite in a 40×50 grid (2 fine rows of bob room). `dy` is coarse (0/1).
    private static func small(_ sprite: Grid, dy: Int) -> SpriteFrame {
        let f = SpriteConst.f
        var g = SpriteBuilder.empty(width: SpriteConst.fineWidth, height: SpriteConst.fineHeight + f)
        for (r, row) in sprite.enumerated() { for (c, ch) in row.enumerated() where ch != "." { g[r + dy * f][c] = ch } }
        return SpriteFrame(grid: g, shadowRow: SpriteConst.fineHeight + f, shadowCol: SpriteConst.fineWidth / 2)
    }

    /// Size of one fine pixel in points.
    var pixel: CGFloat { scale / CGFloat(SpriteConst.f) }

    func step() {
        tick += 1
        let now = Date()

        if let t = trick {
            guard tick >= trickStart else { return }
            trickProgress += 1.0 / max(1.0, Settings.shared.data.trickSlow)   // time-stretch: hold each trick tick longer
            let local = Int(trickProgress)
            if let (s, first) = t.step(at: local) {
                if first, local != lastStepStart { lastStepStart = local; onTrickStep?(s) }   // fire a step's hooks once
                if let f = t.frame(at: local, for: character), f != frame { frame = f }
                return
            } else {
                trick = nil
                expanded = false
                onTrickEnd?()
            }
        }

        // no idle bobbing: characters stand still, blink now and then, and occasionally glance sideways
        if tick >= nextBlinkTick {
            blinkUntil = tick + 1
            nextBlinkTick = tick + Int.random(in: 24...64)
        }
        if tick >= nextGlanceTick {
            glanceUntil = tick + Int.random(in: 6...12)
            glanceDir = Bool.random() ? .lookLeft : .lookRight
            nextGlanceTick = tick + Int.random(in: 64...200)
        }
        let blinking = tick <= blinkUntil && character.blinkFill != nil
        let glancing = tick <= glanceUntil && character.blinkFill != nil

        var pose: Pose = .idle
        if held {
            pose = .held
        } else if sleeping {
            pose = .sleep
        } else if let w = wavingUntil, w > now {
            pose = (tick % 4 < 2) ? .wave0 : .wave1
        } else if let h = happyUntil, h > now {
            pose = .happy
        } else if let t = talkingUntil, t > now {
            pose = (tick % 2 == 0) ? .talkOpen : .talkClosed
        } else if blinking {
            pose = .blink
        } else if glancing {
            pose = glanceDir
        }
        let f = PetViewModel.small(SpriteBuilder.sprite(pose, for: character), dy: 0)
        if f != frame { frame = f }
    }
}

struct SpriteContainerView: View {
    @ObservedObject var vm: PetViewModel
    var body: some View {
        SpriteView(frame: vm.frame, palette: vm.palette, pixel: vm.pixel, smooth: vm.smooth)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}
