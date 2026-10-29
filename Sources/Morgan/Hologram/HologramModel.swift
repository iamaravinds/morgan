import AppKit
import SwiftUI

/// Where the hologram sits inside the pet view, in points.
struct HoloGeometry: Equatable {
    var size: CGSize
    var center: CGPoint       // centre of the resting sphere
    var R: Double             // resting radius
    var px: Double            // points per fine pixel (scale / 4)
    var floorY: Double        // the projector pool of light sits here

    /// Same footprint as the pixel heroes: the 80×104 idle view, or the 288×148 trick canvas with the sphere kept in place.
    static func pet(expanded: Bool, px: Double) -> HoloGeometry {
        let x0 = expanded ? Double(SpriteConst.fineSpriteX) : 0, y0 = expanded ? Double(SpriteConst.fineSpriteY) : 0
        let w = expanded ? Double(SpriteConst.fineCanvasWidth) : Double(SpriteConst.fineWidth)
        let h = expanded ? Double(SpriteConst.fineCanvasHeight + SpriteConst.f) : Double(SpriteConst.fineHeight + 2 * SpriteConst.f)
        return HoloGeometry(size: CGSize(width: w * px, height: h * px),
                            center: CGPoint(x: (x0 + 40) * px, y: (y0 + 50) * px), R: 30 * px, px: px, floorY: (y0 + 100) * px)
    }
}

/// The three colours the lattice is drawn with (sRGB 0…1). Primary = dots, secondary = links and the far side, accent = core and near dots.
struct HoloColors {
    var dot: (Double, Double, Double)
    var deep: (Double, Double, Double)
    var bright: (Double, Double, Double)

    init(palette: [Character: Color]) {
        func rgb(_ c: Color?, _ fallback: (Double, Double, Double)) -> (Double, Double, Double) {
            guard let c, let ns = NSColor(c).usingColorSpace(.sRGB) else { return fallback }
            return (Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent))
        }
        dot = rgb(palette["p"], (0.31, 0.72, 1.0)); deep = rgb(palette["s"], (0.12, 0.37, 0.84)); bright = rgb(palette["a"], (0.87, 0.97, 1.0))
    }
    init(hex: [Character: String]) {
        func rgb(_ s: String?, _ fallback: (Double, Double, Double)) -> (Double, Double, Double) {
            guard let s, let c = NSColor(hex: s)?.usingColorSpace(.sRGB) else { return fallback }
            return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        }
        dot = rgb(hex["p"], (0.31, 0.72, 1.0)); deep = rgb(hex["s"], (0.12, 0.37, 0.84)); bright = rgb(hex["a"], (0.87, 0.97, 1.0))
    }
}

/// One rendered frame: everything the renderer needs, in view points.
struct HoloFrame {
    var pos: [CGPoint] = []
    var depth: [Double] = []        // 0 = far side, 1 = nearest
    var radius: [Double] = []
    var alpha: [Double] = []
    var highlight: [Double] = []    // 0…1, the comet
    var links: [(Int, Int, Double)] = []
    var core: (center: CGPoint, radius: Double, intensity: Double)? = nil
    var floor: (center: CGPoint, rx: Double, ry: Double, alpha: Double)? = nil
    var px: Double = 1
    var heat: Double = 0            // 0 blue … 1 hot; the renderer shifts the palette (temper, on top of the mood)
    var tint: HoloTint = .none      // the mood colour the frame is drawn in
}

extension HoloBeat {
    /// The same beat, run hot.
    func hot(_ h: Double) -> HoloBeat { var b = self; b.heat = h; return b }
    /// The same beat, in a mood colour.
    func mood(_ m: HoloMood) -> HoloBeat { var b = self; b.mood = m; return b }
}

/// One keyframe of a hologram animation. Points ease toward the shape, so consecutive beats morph into each other.
struct HoloBeat {
    var shape: HoloShape = .sphere
    var scale: Double = 1                    // formation radius, in resting radii
    var offset: SIMD2<Double> = .zero        // units; +y is up
    var spin: Double = 0.35                  // yaw speed, rad/s (3D shapes)
    var sway: Double = 24                    // degrees of slow yaw sway for flat shapes (they are extruded, so this shows their depth)
    var links: Double = 1                    // link opacity multiplier
    var glow: Double = 1                     // core intensity
    var brightness: Double = 1               // dot opacity multiplier
    var ease: Double = 1                     // >1 snaps to the shape faster, <1 drifts
    var highlight = false                    // a bright comet travelling along the point order
    var roll: Double = 0                     // screen-plane spin, rad/s (a turning gear, a flipping hourglass)
    var rock: Double = 0                     // screen-plane rocking amplitude, degrees (a swinging bell, a wave)
    var stretch: SIMD2<Double> = SIMD2(1, 1) // non-uniform scale (x, y): a stretch, a bow
    var jitter: Double = 1                   // per-point shake multiplier
    var heat: Double = 0                     // 0 = its blue, 1 = hot orange-red (a scene losing its temper)
    var mood: HoloMood? = nil                // colour of the light for this beat; nil = the scene's / the ambient mood
    var hex: String? = nil                   // an exact colour instead (morgan_draw)
    var duration: Double = 1
    var caption: String? = nil
    var sound: String? = nil
}

struct HoloTrick: Identifiable {
    /// Specials and movie lines hide the bubble and own the stage; reactions play under whatever MORGAN is saying.
    enum Kind { case special, quote, action }
    let id: String
    let name: String
    let keywords: [String]
    let beats: [HoloBeat]
    let kind: Kind
    var duration: Double { beats.reduce(0) { $0 + $1.duration } }

    /// Beats are paced for reading: a captioned beat lasts at least ~140 words a minute plus a moment to notice the
    /// bubble, and specials / movie lines run 1.3× their authored timing.
    init(id: String, name: String, keywords: [String], beats: [HoloBeat], kind: Kind = .special, mood: HoloMood? = nil) {
        self.id = id; self.name = name; self.keywords = keywords; self.kind = kind
        self.beats = beats.map { b in
            var b = b
            if b.mood == nil { b.mood = mood }
            let words = b.caption.map { $0.split(separator: " ").count } ?? 0
            let read = words > 0 ? 1.8 + 0.42 * Double(words) : 0
            b.duration = max(b.duration * (kind == .action ? 1.0 : 1.3), read)
            return b
        }
    }

    /// Beat index, seconds into it and 0…1 progress at `t` seconds; nil once the trick is over.
    func beat(at t: Double) -> (index: Int, local: Double, progress: Double)? {
        var acc = 0.0
        for (i, b) in beats.enumerated() {
            if t < acc + b.duration { return (i, t - acc, (t - acc) / max(0.001, b.duration)) }
            acc += b.duration
        }
        return nil
    }
}

/// The particle system behind MORGAN. Discrete state (talking, asleep, which animation) is set by the pet's 8 fps ticker;
/// `advance` is called at display rate by the canvas and moves every point toward its current target.
@MainActor
final class HologramModel: ObservableObject {
    @Published var lowPower = false              // asleep: the canvas drops to 12 fps
    var talking = false, sleeping = false, held = false, happy = false, thinking = false
    /// The pointer is over the pet: the lattice swells a little.
    var hovered = false
    /// The chat box is open: MORGAN listens (a waveform), with a pulse when it opened.
    private(set) var listening = false
    private var listenStart: TimeInterval = 0
    func setListening(_ on: Bool) {
        if on && !listening { listenStart = Date().timeIntervalSinceReferenceDate }
        listening = on
    }
    /// 0 calm … 1 hot, set by the brain: colours the light and quickens the idle sphere. Scenes can run hotter still.
    var temper = 0.0
    /// The ambient mood (what colours the idle sphere when no scene says otherwise) and whether colours shift at all.
    var mood: HoloMood = .calm
    var moodColours = true
    private var tint = HoloTint.none
    /// The colour the light is currently drawn in (journeys and spreads start from it).
    var currentTint: HoloTint { tint }

    let n = 236, outer = 200
    private(set) var home: [P3] = []
    private(set) var edges: [(Int, Int)] = []
    private var pos: [CGPoint]
    private var rate: [Double] = [], phase: [Double] = [], azimuth: [Double] = []
    private var yaw = 0.0, roll = 0.0
    private var beatIndex = -1
    private var lastTime: TimeInterval?
    private var lastCenter: CGPoint?
    private var env = 0.0                        // smoothed speech envelope
    private var trick: HoloTrick?
    private var trickStart: TimeInterval = 0
    private var visual: (beat: HoloBeat, start: TimeInterval)?
    private var cache: [HoloShape: [P3]] = [:]

    init() {
        home = HoloShapes.points(.sphere, n: n, outer: outer)
        let r = HoloShapes.rng(7)
        rate = (0..<n).map { _ in 5.5 + r() * 4 }
        phase = (0..<n).map { _ in r() * 2 * .pi }
        azimuth = home.map { atan2($0.z, $0.x) }
        pos = Array(repeating: .zero, count: n)
        // the lattice: each shell point links to its 3 nearest shell neighbours, each core point to its 2 nearest core neighbours
        var seen = Set<Int>()
        func link(_ i: Int, _ j: Int) { let a = min(i, j), b = max(i, j); if seen.insert(a * 4096 + b).inserted { edges.append((a, b)) } }
        func nearest(_ i: Int, in range: Range<Int>, k: Int) -> [Int] {
            Array(range.filter { $0 != i }.sorted { HoloShapes.d2(home[$0], home[i]) < HoloShapes.d2(home[$1], home[i]) }.prefix(k))
        }
        for i in 0..<outer { for j in nearest(i, in: 0..<outer, k: 3) { link(i, j) } }
        for i in outer..<n { for j in nearest(i, in: outer..<n, k: 2) { link(i, j) } }
    }

    // MARK: control (from the view model)

    func startTrick(_ t: HoloTrick, at now: TimeInterval) { trick = t; trickStart = now; visual = nil; roll = 0; yaw = 0; beatIndex = -1 }   // figures start facing you
    func cancelTrick() { trick = nil }
    func finishTrick() { trick = nil }
    var isPlayingTrick: Bool { trick != nil }
    /// Show one beat (a glyph while speaking) unless an animation is running.
    func visualise(_ beat: HoloBeat, at now: TimeInterval) { guard trick == nil else { return }; visual = (beat, now) }

    // MARK: per frame

    func advance(to now: TimeInterval, geo: HoloGeometry) -> HoloFrame {
        let dt = min(0.05, max(0, now - (lastTime ?? now)))
        lastTime = now
        if lastCenter == nil { for i in 0..<n { pos[i] = geo.center } }
        else if let lc = lastCenter, lc != geo.center {                       // the window grew or shrank: keep the sphere where it is
            let d = CGPoint(x: geo.center.x - lc.x, y: geo.center.y - lc.y)
            for i in 0..<n { pos[i].x += d.x; pos[i].y += d.y }
        }
        lastCenter = geo.center

        // which beat drives the points right now
        var beat: HoloBeat
        var local = now, progress = 0.0
        if let t = trick, let b = t.beat(at: now - trickStart) {
            beat = t.beats[b.index]; local = b.local; progress = b.progress
            if b.index != beatIndex {                                             // a figure always enters facing you,
                beatIndex = b.index                                               // whatever the spinning shape before it left the yaw at
                if case .human = beat.shape { yaw = 0 }
            }
        } else if let v = visual, now - v.start < v.beat.duration {
            beat = v.beat; local = now - v.start; progress = local / max(0.001, v.beat.duration)
        } else {
            visual = nil
            beat = stateBeat()
            roll = 0
        }

        // speech envelope: a jittery, speech-like amplitude that the shell breathes with
        let speech: Double = abs(sin(now * 13.7) * sin(now * 8.3 + 1.3))
        let target: Double = talking ? min(1, speech * 0.9 + 0.25) : 0
        env += (target - env) * (1 - exp(-12 * dt))
        yaw += beat.spin * dt
        if yaw > 2 * .pi { yaw -= 2 * .pi }
        roll += beat.roll * dt
        let rockA: Double = beat.rock == 0 ? 0 : sin(now * 2 * .pi * 1.3) * beat.rock * .pi / 180

        let pts = points(for: beat.shape, t: local, u: progress)
        let tilt = 0.32
        let swayA = beat.shape.isFlat ? sin(now * 0.9) * beat.sway * .pi / 180 : 0
        let R = geo.R
        var depths = [Double](repeating: 0.5, count: n)
        for i in 0..<n {
            var p = pts[i]
            if beat.shape.isFlat { p.z += Double(i % 3 - 1) * 0.16; p = HoloShapes.rotY(p, swayA) }      // three layers deep: a slab, not a drawing
            else { p = HoloShapes.tiltX(HoloShapes.rotY(p, yaw), tilt) }
            if roll != 0 || rockA != 0 { p = HoloShapes.rotZ(p, roll + rockA) }
            p.x *= beat.stretch.x; p.y *= beat.stretch.y
            if talking && beat.shape.isSphereLike {
                let wave: Double = sin(4 * azimuth[i] + now * 9 + phase[i])
                let pulse: Double = 1 + 0.26 * env * (0.55 + 0.45 * wave)
                p *= pulse
            } else if talking {
                p *= 1 + 0.04 * env
            }
            let ux: Double = p.x * beat.scale + beat.offset.x
            let uy: Double = p.y * beat.scale + beat.offset.y
            let tx: Double = geo.center.x + ux * R
            let ty: Double = geo.center.y - uy * R
            let k: Double = 1 - exp(-rate[i] * beat.ease * (1 + (beat.shape.isFlat ? 0 : beat.spin)) * dt)   // a fast spin tracks tightly: lagging dots would narrow the ball
            pos[i].x += (tx - pos[i].x) * k
            pos[i].y += (ty - pos[i].y) * k
            if beat.shape.isFlat { let dz: Double = 0.55 + 1.6 * p.z / max(1, beat.scale); depths[i] = min(1, max(0.1, dz)) }
            else { let dz: Double = 0.5 + 0.5 * p.z / max(1, beat.scale); depths[i] = min(1, max(0, dz)) }
        }

        var frame = HoloFrame()
        frame.px = geo.px
        frame.pos.reserveCapacity(n); frame.depth.reserveCapacity(n); frame.radius.reserveCapacity(n); frame.alpha.reserveCapacity(n); frame.highlight.reserveCapacity(n)
        let jit = 0.5 * geo.px * beat.jitter
        for i in 0..<n {
            let d = depths[i]
            let jx: Double = sin(now * 1.7 + phase[i]) * jit
            let jy: Double = cos(now * 1.3 + phase[i] * 2) * jit
            frame.pos.append(CGPoint(x: pos[i].x + jx, y: pos[i].y + jy))
            frame.depth.append(d)
            let sizeK: Double = (0.65 + 0.6 * d) * (1 + 0.25 * env * d)
            frame.radius.append(geo.px * 1.9 * sizeK)
            let a: Double = beat.brightness * (0.45 + 0.55 * d)
            frame.alpha.append(min(1, a))
            frame.highlight.append(beat.highlight ? comet(i, now, shape: beat.shape) : 0)
        }
        let near = 11 * geo.px, far = 30 * geo.px
        for (a, b) in edges {
            let dx = frame.pos[a].x - frame.pos[b].x, dy = frame.pos[a].y - frame.pos[b].y
            let len = (dx * dx + dy * dy).squareRoot()
            let lf = len <= near ? 1 : max(0, 1 - (len - near) / (far - near))
            let dm: Double = 0.3 + 0.7 * (depths[a] + depths[b]) / 2
            let al: Double = beat.links * lf * dm * 0.85 * beat.brightness
            if al > 0.02 { frame.links.append((a, b, min(1, al))) }
        }
        let cc = CGPoint(x: geo.center.x + beat.offset.x * R, y: geo.center.y - beat.offset.y * R)
        let coreI: Double = beat.shape.isSphereLike ? beat.glow * (0.75 + 0.6 * env) : beat.glow * 0.3
        frame.core = (center: cc, radius: R * 0.42 * beat.scale, intensity: coreI * beat.brightness)
        let floorA: Double = 0.28 * beat.brightness * (0.8 + 0.4 * env)
        frame.floor = (center: CGPoint(x: cc.x, y: geo.floorY), rx: R * 0.95 * beat.scale, ry: R * 0.2, alpha: floorA)
        frame.heat = min(1, max(beat.heat, max(0, temper - 0.3) * 1.6))          // calm and irritated stay blue; only a hot temper warms the light
        frame.tint = advanceTint(beat: beat, now: now, dt: dt)
        return frame
    }

    /// Which colour the light should be, and one step toward it. The beat's mood wins (a scene's beat, or a state such
    /// as thinking or asleep); otherwise the ambient mood, which is blue unless the brain says otherwise. Nothing lingers:
    /// when the beat that carried a colour ends, the light drains back to blue. Changing colour goes through blue too.
    private func advanceTint(beat: HoloBeat, now: TimeInterval, dt: Double) -> HoloTint {
        let want = beat.hex == nil ? (beat.mood ?? mood) : .calm
        var amount = beat.hex == nil ? want.strength : 0.95
        if !moodColours && beat.hex == nil { amount = 0 }
        let k = 1 - exp(-5.0 * dt)
        if want != tint.mood || beat.hex != tint.hex {
            let toBlue = beat.hex == nil && want == .calm, fromBlue = tint.hex == nil && tint.mood == .calm
            let floor = (toBlue || fromBlue) ? 0.05 : 0.3                            // colour → colour dips toward blue; to/from blue goes all the way
            if tint.amount > floor { tint.amount += (0 - tint.amount) * k }         // drain the old colour first
            else { tint.mood = want; tint.hex = beat.hex }
        } else {
            tint.amount += (amount - tint.amount) * k
        }
        return tint
    }

    /// What the lattice does when nothing else is asked of it.
    private func stateBeat() -> HoloBeat {
        if listening {
            let pulse = 0.18 * exp(-(Date().timeIntervalSinceReferenceDate - listenStart) * 2.5)
            return HoloBeat(shape: .wave, scale: 1.0 + pulse, offset: SIMD2(0, 0.05), spin: 0, sway: 8, links: 0.35, glow: 0.9 + pulse * 3, ease: 1.5).mood(.cool)
        }
        if thinking { return HoloBeat(shape: .ring(64), scale: 1.05, spin: 3.4, links: 0.5, glow: 0.7, ease: 1.3, highlight: true).mood(.curious) }
        if held { return HoloBeat(shape: .sphere, scale: 1.04, spin: 2.6, glow: 1.3).mood(.alert) }
        if sleeping { return HoloBeat(shape: .sphere, scale: 0.86, offset: SIMD2(0, -0.1), spin: 0.06, links: 0.6, glow: 0.45, brightness: 0.4, ease: 0.6).mood(.sleepy) }
        if happy { return HoloBeat(shape: .sphere, scale: 1.12, spin: 1.6, glow: 1.9, brightness: 1.15).mood(.happy) }
        if hovered { return HoloBeat(shape: .sphere, scale: 1.12, spin: 0.9 + temper, glow: 1.35, brightness: 1.1, ease: 1.4, jitter: 1 + temper * 1.8) }
        return HoloBeat(shape: .sphere, spin: 0.35 + max(0, temper - 0.3) * 1.1, glow: 1 + temper * 0.4, jitter: 1 + max(0, temper - 0.3) * 1.8)
    }

    /// A bright head with a tail of ~24 points, running along the point order (round a ring, up a helix).
    private func comet(_ i: Int, _ now: Double, shape: HoloShape = .sphere) -> Double {
        var m = n, speed = 0.55, tailLen = 24.0
        if case .mobius = shape { m = HoloShapes.mobiusEdgeCount(n); speed = 0.28; tailLen = 60 }   // shine the one edge, both turns
        guard i < m else { return 0 }
        let head = (now * speed).truncatingRemainder(dividingBy: 1)
        var d = head - Double(i) / Double(m)
        if d < 0 { d += 1 }
        let tail = tailLen / Double(m)
        return d < tail ? 1 - d / tail : 0
    }

    private func points(for shape: HoloShape, t: Double, u: Double) -> [P3] {
        if shape == .shatter { return shatter(u) }
        if shape.isDynamic { return HoloShapes.dynamicPoints(shape, n: n, outer: outer, t: t, u: u) }
        if let c = cache[shape] { return c }
        let p = HoloShapes.points(shape, n: n, outer: outer)
        cache[shape] = p
        return p
    }

    /// Eight fragments (by home azimuth) fly outward and tumble in alternating directions, then `u` runs back to 0.
    private func shatter(_ u: Double) -> [P3] {
        let e = u * u * (3 - 2 * u)
        return (0..<n).map { i in
            let sector = Int((azimuth[i] + .pi) / (2 * .pi) * 8) % 8
            let a = (Double(sector) + 0.5) / 8 * 2 * .pi
            let dir = P3(cos(a) * 0.8, sin(Double(sector) * 2.1) * 0.3, sin(a) * 0.8)
            let spun = HoloShapes.rotY(home[i], e * 1.8 * (sector % 2 == 0 ? 1 : -1))
            return spun + dir * (1.5 * e)
        }
    }
}
