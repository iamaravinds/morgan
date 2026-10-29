import AppKit

/// One frame of a full-screen light show: MORGAN's dots drawn by HologramRenderer, plus a few vector shapes (the notch's
/// glow, a caption in type). Positions are screen points, origin top-left.
struct JourneyFrame {
    var pos: CGPoint
    var shapes: [JourneyShape] = []    // vector effects in screen points
    var sound: String? = nil
    var hidden = true                  // the pet itself is never drawn here; only its light
    var holo: HoloFrame? = nil
}

enum JourneyShape {
    case line(CGPoint, CGPoint, CGFloat, NSColor)
    case dot(CGPoint, CGFloat, NSColor)
    case label(String, CGPoint, CGFloat, NSColor) // a caption in real type (centre, point size), with a soft glow
}

/// Precomputed full-screen sequences: the trip to the notch and back, the water / stretch spreads; drawings live in
/// HoloDrawing.swift as an extension.
enum Journeys {
    static let fps: Double = 20

    static func dotBudget(_ bounds: CGRect) -> (count: Int, radius: CGFloat) {
        let area = Double(bounds.width * bounds.height)
        return (max(1200, min(4000, Int(area / 900))), max(3, min(6, bounds.width * 0.0024)))
    }

    /// Frames for MORGAN travelling from `from` to `to` (feet centres, flipped screen coords). `up` = going home.
    static func frames(from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool, heat: Double = 0, tint: HoloTint = .none) -> [JourneyFrame] {
        mist(from: from, to: to, bounds: bounds, up: up, heat: heat, tint: tint)
    }

    // MARK: helpers
    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
    private static func steps(_ seconds: Double) -> Int { max(1, Int(seconds * fps)) }
    private static var scale: CGFloat { CGFloat(Settings.shared.data.scale) / CGFloat(SpriteConst.f) }

    static func mist(from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool, heat: Double, tint: HoloTint = .none) -> [JourneyFrame] {
        let s = scale, R = 30 * s
        let budget = dotBudget(bounds), n = Int(Double(budget.count) * 0.45)
        let keepEvery = max(1, n / 236)
        let ground = up ? from : to, notch = up ? to : from
        let centre = CGPoint(x: ground.x, y: ground.y - 46 * s)                                 // the sphere sits 46 fine px above the feet
        let sphere = HoloShapes.fibonacci(n).map { HoloShapes.tiltX(HoloShapes.rotY($0, 0.6), 0.32) }
        let rest = sphere.map { CGPoint(x: centre.x + $0.x * R, y: centre.y - $0.y * R) }
        let r = HoloShapes.rng(11)
        let cloud = (0..<n).map { _ in CGPoint(x: 40 + r() * (bounds.width - 80), y: 30 + r() * (bounds.height - 60)) }
        let phase = (0..<n).map { _ in r() }
        let a = 1.0, hold = 0.7, b = 1.2, total = a + hold + b
        var out: [JourneyFrame] = []
        for k in 0..<steps(total) {
            let tau = Double(k) / fps
            var f = HoloFrame(); f.px = s; f.heat = heat; f.tint = tint
            var shapes: [JourneyShape] = []
            for i in 0..<n {
                let st = phase[i] * 0.3
                var p: CGPoint, alpha = 0.9, rad = budget.radius * (0.6 + 0.5 * (0.5 + 0.5 * sphere[i].z))
                if tau < a + hold {                                                              // out to the cloud, then shimmer
                    let u = min(1, max(0, (tau - st) / (a - 0.3))), e = u * u * (3 - 2 * u)
                    p = lerp(up ? rest[i] : notch, cloud[i], CGFloat(e))
                    if !up { alpha = 0.3 + 0.7 * e; if e < 0.04 { continue } }                    // still inside the notch: the notch dot stands for it
                    if tau > a { rad *= 1 + 0.3 * sin((tau - a) * 6 + phase[i] * 6.28); alpha = 0.7 + 0.3 * sin((tau - a) * 5 + phase[i] * 6.28) }
                } else {                                                                         // into the notch / back to the sphere
                    let u = min(1, max(0, (tau - a - hold - st * 0.6) / (b - 0.2))), e = u * u * (3 - 2 * u)
                    p = lerp(cloud[i], up ? notch : rest[i], CGFloat(e))
                    if up { alpha = 1 - 0.7 * e; rad *= 1 - 0.5 * e; if e > 0.96 { continue } }   // arrived in the notch: drop it
                    else if i % keepEvery != 0 { alpha *= max(0, 1 - e * 1.6); if alpha < 0.02 { continue } }   // only a lattice's worth lands
                }
                f.pos.append(p); f.depth.append(0.5 + 0.5 * sphere[i].z); f.radius.append(rad); f.alpha.append(alpha); f.highlight.append(0)
            }
            if (up && tau > a + hold) || (!up && tau < a) { shapes.append(.dot(notch, 6 + 3 * sin(tau * 9), NSColor(hex: "#DFF7FF")!.withAlphaComponent(0.7))) }
            let sound: String? = k == 0 ? "whoosh" : (k == steps(a) ? "hiss" : (k == steps(total) - 1 ? "pop" : nil))
            out.append(JourneyFrame(pos: centre, shapes: shapes, sound: sound, hidden: true, holo: f))
        }
        return out
    }

    static func spread(water: Bool, feet: CGPoint, bounds: CGRect, heat: Double, tint: HoloTint = .none, size: Double = 1) -> [JourneyFrame] {
        let s = scale, R = 30 * s
        let centre = CGPoint(x: feet.x, y: feet.y - 46 * s)
        let W = bounds.width, H = bounds.height
        let glyph: HoloShape = water ? .glyph(.drop) : .glyph(.stretchFigure)
        let words = water ? "DRINK WATER" : "STRETCH"
        let budget = dotBudget(bounds)
        let nG = Int(Double(budget.count) * 0.45), nT = Int(Double(budget.count) * (water ? 0.6 : 0.45))
        let gPts = HoloShapes.points(glyph, n: nG, outer: nG)
        let tPts = HoloShapes.sample(HoloShapes.textPath(words), n: nT)
        let gHalf = min(W, H) * 0.21 * size, tHalf = W * (water ? 0.34 : 0.22) * size            // size: how much of the screen the show takes
        let gC = CGPoint(x: W / 2, y: H * 0.36), tC = CGPoint(x: W / 2, y: H * 0.72)
        let targets = gPts.map { CGPoint(x: gC.x + $0.x * gHalf, y: gC.y - $0.y * gHalf) } + tPts.map { CGPoint(x: tC.x + $0.x * tHalf, y: tC.y - $0.y * tHalf) }
        let n = targets.count
        let sphere = HoloShapes.fibonacci(n).map { HoloShapes.tiltX(HoloShapes.rotY($0, 0.6), 0.32) }
        let start = sphere.map { CGPoint(x: centre.x + $0.x * R, y: centre.y - $0.y * R) }
        let r = HoloShapes.rng(water ? 3 : 4)
        let phase = (0..<n).map { _ in r() }
        let keepEvery = max(1, n / 236)
        let out = 0.9, hold = 2.8, back = 0.9, total = out + hold + back
        var frames: [JourneyFrame] = []
        for k in 0..<steps(total) {
            let tau = Double(k) / fps
            var f = HoloFrame(); f.px = s; f.heat = heat; f.tint = tint
            for i in 0..<n {
                let st = phase[i] * 0.25
                var p: CGPoint, rad = budget.radius, alpha = 0.95
                if tau < out + hold {
                    let u = min(1, max(0, (tau - st) / (out - 0.25))), e = u * u * (3 - 2 * u)
                    p = lerp(start[i], targets[i], CGFloat(e))
                    if tau > out { rad *= 1 + 0.25 * sin((tau - out) * 5 + phase[i] * 6.28); alpha = 0.8 + 0.2 * sin((tau - out) * 4 + phase[i] * 6.28) }
                } else {
                    let u = min(1, max(0, (tau - out - hold + st * 0.5) / back)), e = u * u * (3 - 2 * u)
                    p = lerp(targets[i], start[i], CGFloat(e))
                    if i % keepEvery != 0 {                                              // surplus dots fade on the way back
                        alpha *= max(0, 1 - (tau - out - hold) / (back * 0.6))
                        if alpha < 0.02 { continue }
                    }
                }
                f.pos.append(p); f.depth.append(0.85); f.radius.append(rad); f.alpha.append(alpha); f.highlight.append(0)
            }
            let sound: String? = k == 0 ? "whoosh" : (k == steps(out) ? (water ? "glug" : "boing") : nil)
            frames.append(JourneyFrame(pos: centre, sound: sound, hidden: true, holo: f))
        }
        return frames
    }

    @MainActor static func renderSpreadPreview(water: Bool, to path: String, size: CGSize = CGSize(width: 1512, height: 982)) {
        let feet = CGPoint(x: size.width * 0.8, y: size.height - 60)
        let frames = spread(water: water, feet: feet, bounds: CGRect(origin: .zero, size: size), heat: 0)
        let picks = [0.45, 1.0, 2.4, 4.25].map { min(frames.count - 1, Int($0 * fps)) }
        let view = JourneyView(frame: NSRect(origin: .zero, size: size))
        let cell = CGSize(width: size.width / 2, height: size.height / 2)
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#0B1020")!.setFill(); rect.fill()
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            for (k, fi) in picks.enumerated() {
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(k % 2) * cell.width, y: CGFloat(k / 2) * cell.height)
                ctx.scaleBy(x: 0.5, y: 0.5)
                view.frame_ = frames[fi]
                view.draw(rect)
                ctx.restoreGState()
            }
            return true
        }
        IconRenderer.savePNG(img, to: path)
    }

    /// Debug: the trip home (`up`) or back, ~26 moments on one sheet.
    @MainActor static func renderPreview(up: Bool, to path: String, size: CGSize = CGSize(width: 1512, height: 982)) {
        let from = CGPoint(x: size.width * 0.8, y: size.height - 60), to = CGPoint(x: size.width / 2, y: 0)
        let frames = frames(from: up ? from : to, to: up ? to : from, bounds: CGRect(origin: .zero, size: size), up: up)
        let view = JourneyView(frame: NSRect(origin: .zero, size: size))
        view.holoColors = HoloColors(hex: Characters.morgan.hexPalette())
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#0B1020")!.setFill(); rect.fill()
            NSColor.black.setFill(); NSRect(x: rect.midX - 90, y: 0, width: 180, height: 32).fill()          // notch
            let stride = max(1, frames.count / 26)
            for (i, f) in frames.enumerated() where i % stride == 0 || i == frames.count - 1 {
                view.frame_ = f
                if let ctx = NSGraphicsContext.current { ctx.saveGraphicsState(); view.draw(rect); ctx.restoreGraphicsState() }
            }
            return true
        }
        IconRenderer.savePNG(img, to: path)
    }
}

/// Borderless, click-through, all spaces: the whole screen for the light.
final class JourneyPanel: NSPanel {
    let canvas = JourneyView()
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        ignoresMouseEvents = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        canvas.frame = NSRect(origin: .zero, size: screen.frame.size)
        contentView = canvas
    }
}

final class JourneyView: NSView {
    var frame_: JourneyFrame?
    var holoColors = HoloColors(hex: [:])
    override var isFlipped: Bool { true }

    static let profile = ProcessInfo.processInfo.environment["MORGAN_PROFILE"] != nil

    override func draw(_ dirtyRect: NSRect) {
        guard let f = frame_, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t0 = CFAbsoluteTimeGetCurrent()
        defer {
            if Self.profile {
                let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000
                if ms > 25 { fputs(String(format: "[profile] journey draw %.0f ms, %d dots\n", ms, f.holo?.pos.count ?? 0), stderr) }
            }
        }
        if let h = f.holo { HologramRenderer.draw(h, colors: holoColors, in: ctx) }
        for s in f.shapes { drawShape(s) }
    }

    private func drawShape(_ s: JourneyShape) {
        switch s {
        case .line(let a, let b, let w, let c):
            c.setStroke(); let p = NSBezierPath(); p.move(to: a); p.line(to: b); p.lineWidth = w; p.lineCapStyle = .round; p.stroke()
        case .dot(let c0, let r, let c):
            c.setFill(); NSBezierPath(ovalIn: NSRect(x: c0.x - r, y: c0.y - r, width: 2 * r, height: 2 * r)).fill()
        case .label(let text, let c0, let size, let c):
            guard c.alphaComponent > 0.01 else { return }
            let base = NSFont.systemFont(ofSize: size, weight: .semibold)
            let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: size) ?? base
            let shadow = NSShadow(); shadow.shadowColor = c.withAlphaComponent(c.alphaComponent * 0.9); shadow.shadowBlurRadius = size * 0.6
            let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: c, .shadow: shadow])
            let sz = str.size()
            str.draw(at: NSPoint(x: c0.x - sz.width / 2, y: c0.y - sz.height / 2))
        }
    }
}
