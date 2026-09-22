import AppKit
import SwiftUI

/// A screen-crossing trip (to the notch and back). Frames are sampled at a fixed rate; positions are the hero's
/// feet centre in FLIPPED screen coordinates (origin top-left of the screen, y down).
struct JourneyFrame {
    var pos: CGPoint
    var pose: Pose = .idle
    var rotate: Double = 0
    var flipH = false
    var overlay: [Pixel] = []          // fine, sprite-relative (thrusters, claws…)
    var shapes: [JourneyShape] = []    // vector effects in screen points
    var sound: String? = nil
    var hidden = false                 // sprite not drawn (already inside the notch)
}

enum JourneyShape {
    case line(CGPoint, CGPoint, CGFloat, NSColor)
    case dot(CGPoint, CGFloat, NSColor)
    case marks([(CGPoint, CGPoint)], NSColor)   // claw scratches
    case rock(CGPoint, CGSize, Int)             // hovering boulder (centre, size, seed for its shape)
}

enum Journeys {
    static let fps: Double = 20

    /// Frames for `hero` travelling from `from` to `to` (feet centres, flipped screen coords). `up` = going home.
    static func frames(hero: String, from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool) -> [JourneyFrame] {
        switch hero {
        case "stark": return ironMan(from: from, to: to, up: up)
        case "parker": return spidey(from: from, to: to, bounds: bounds, up: up)
        case "rogers": return cap(from: from, to: to, bounds: bounds, up: up)
        case "logan": return wolverine(from: from, to: to, bounds: bounds, up: up)
        default: return ironMan(from: from, to: to, up: up)
        }
    }

    // MARK: helpers
    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
    private static func ease(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }
    private static func steps(_ seconds: Double) -> Int { max(1, Int(seconds * fps)) }
    private static func arc(_ a: CGPoint, _ b: CGPoint, lift: CGFloat, t: CGFloat) -> CGPoint {
        var p = lerp(a, b, t); p.y -= lift * 4 * t * (1 - t); return p
    }
    private static func bezier(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }
    private static var scale: CGFloat { CGFloat(Settings.shared.data.scale) / CGFloat(SpriteConst.f) }
    private static var halfW: CGFloat { 40 * scale }
    private static func wallX(nearest p: CGPoint, bounds: CGRect) -> CGFloat { p.x < bounds.midX ? bounds.minX + halfW + 6 : bounds.maxX - halfW - 6 }
    private static let white = NSColor.white, grey = NSColor(hex: "#3A3A3A")!, silver = NSColor(hex: "#D6DBE2")!, spark = NSColor(hex: "#FFE066")!

    private static func dust(_ feet: CGPoint, _ t: Double) -> [JourneyShape] {
        guard t > 0 else { return [] }
        return (0..<6).map { k in
            let dx = CGFloat(k - 3) * 14 * CGFloat(t) + CGFloat(k % 2) * 6
            return .dot(CGPoint(x: feet.x + dx, y: feet.y - CGFloat(t) * 6 - CGFloat(k % 3) * 3), 3 + 3 * CGFloat(t), grey.withAlphaComponent(0.6 - 0.4 * t))
        }
    }
    private static func landing(at p: CGPoint, seconds: Double = 0.6) -> [JourneyFrame] {
        (0..<steps(seconds)).map { i in
            let t = Double(i) / Double(steps(seconds))
            return JourneyFrame(pos: p, pose: t < 0.7 ? .land : .idle, shapes: dust(p, min(1, t * 1.6)), sound: i == 0 ? "thud" : nil)
        }
    }
    private static func hold(_ p: CGPoint, pose: Pose, seconds: Double, flipH: Bool = false, shapes: [JourneyShape] = []) -> [JourneyFrame] {
        (0..<steps(seconds)).map { _ in JourneyFrame(pos: p, pose: pose, flipH: flipH, shapes: shapes) }
    }
    /// Rise straight up out of view into the notch / drop out of it.
    private static func intoNotch(_ t: CGPoint, pose: Pose, up: Bool, overlay: @escaping (Int) -> [Pixel] = { _ in [] }, shapes: [JourneyShape] = []) -> [JourneyFrame] {
        let n = steps(0.3)
        return (0..<n).map { i in
            let k = CGFloat(i) / CGFloat(n)
            let y = up ? t.y - 120 * k : t.y - 120 * (1 - k)
            return JourneyFrame(pos: CGPoint(x: t.x, y: y), pose: pose, overlay: overlay(i), shapes: shapes)
        }
    }
    /// Leap along an arc.
    private static func leap(_ a: CGPoint, _ b: CGPoint, lift: CGFloat, seconds: Double, pose: Pose, spin: Double = 0, flipH: Bool = false, sound: String? = "whoosh", shapes: [JourneyShape] = []) -> [JourneyFrame] {
        let n = steps(seconds)
        return (0..<n).map { i in
            let t = CGFloat(i) / CGFloat(n)
            return JourneyFrame(pos: arc(a, b, lift: lift, t: t), pose: pose, rotate: spin * Double(t), flipH: flipH, shapes: shapes, sound: i == 0 ? sound : nil)
        }
    }
    private static func clawMarks(x: CGFloat, y: CGFloat, leftWall: Bool) -> [(CGPoint, CGPoint)] {
        (0..<3).map { k in
            let yy = y - 58 + CGFloat(k) * 9
            return (CGPoint(x: x, y: yy), CGPoint(x: x + (leftWall ? 12 : -12), y: yy + 16))
        }
    }

    // MARK: Iron Man — straight up, then a projectile curve into the notch (reverse on the way back)
    static func ironMan(from: CGPoint, to: CGPoint, up: Bool) -> [JourneyFrame] {
        var out: [JourneyFrame] = []
        let thr: (Int, Double) -> [Pixel] = { i, len in Fx.thrusters(len: len + 5 * Double(sin(Double(i) * 0.9)), phase: i) }
        if up {
            for i in 0..<steps(0.5) {                                                      // ignite
                let t = Double(i) / Double(steps(0.5))
                out.append(.init(pos: CGPoint(x: from.x, y: from.y - CGFloat(t * t) * 12), overlay: thr(i, 6 + 12 * t), shapes: dust(from, t), sound: i == 0 ? "thruster" : nil))
            }
            let rise = CGPoint(x: from.x, y: from.y - (from.y - to.y) * 0.45)
            let n1 = steps(0.8)
            for i in 0..<n1 {                                                              // vertical climb
                let t = CGFloat(ease(Double(i) / Double(n1)))
                out.append(.init(pos: lerp(from, rise, t), overlay: thr(i, 22)))
            }
            let ctrl = CGPoint(x: rise.x + (to.x - rise.x) * 0.35, y: to.y - 140)             // arc peaks above the notch, comes down into it
            let n2 = steps(1.1)
            for i in 0..<n2 {                                                              // projectile curve
                let t = CGFloat(Double(i) / Double(n2))
                let p = bezier(rise, ctrl, to, t), q = bezier(rise, ctrl, to, min(1, t + 0.03))
                let lean = Double(atan2(q.x - p.x, -(q.y - p.y))) * 180 / .pi
                out.append(.init(pos: p, rotate: max(-40, min(40, lean * 0.7)), overlay: thr(i, 20)))
            }
            out += intoNotch(to, pose: .idle, up: true, overlay: { thr($0, 20) })
        } else {
            out += intoNotch(from, pose: .idle, up: false, overlay: { thr($0, 18) })
            let hover = CGPoint(x: to.x, y: to.y - (to.y - from.y) * 0.45)
            let ctrl = CGPoint(x: from.x + (hover.x - from.x) * 0.65, y: from.y - 120)
            let n2 = steps(1.1)
            for i in 0..<n2 {                                                              // curve out of the notch
                let t = CGFloat(Double(i) / Double(n2))
                let p = bezier(from, ctrl, hover, t), q = bezier(from, ctrl, hover, min(1, t + 0.03))
                let lean = Double(atan2(q.x - p.x, -(q.y - p.y))) * 180 / .pi
                out.append(.init(pos: p, rotate: max(-40, min(40, lean * 0.7)), overlay: thr(i, 20), sound: i == 0 ? "thruster" : nil))
            }
            let n1 = steps(0.8)
            for i in 0..<n1 {                                                              // straight down, throttling
                let t = CGFloat(ease(Double(i) / Double(n1)))
                out.append(.init(pos: lerp(hover, to, t), overlay: thr(i, 22 - 12 * Double(t))))
            }
            out += landing(at: to)
        }
        return out
    }

    // MARK: Spider-Man — wall-crawl half way, web to the notch, climb the thread (mirror down)
    static func spidey(from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool) -> [JourneyFrame] {
        var out: [JourneyFrame] = []
        let s = scale
        let fa = Characters.get("parker").anchors.fistUp
        func fist(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + CGFloat(fa.1 - 40) * s, y: p.y - CGFloat(SpriteConst.fineHeight - fa.0) * s) }
        let ground = up ? from : to, notch = up ? to : from
        let wx = wallX(nearest: ground, bounds: bounds)
        let leftWall = wx < bounds.midX
        let wallLow = CGPoint(x: wx, y: ground.y - 70)
        let wallMid = CGPoint(x: wx, y: notch.y + (ground.y - notch.y) * 0.5)
        let hug = CGPoint(x: leftWall ? -(4 * s + 4) : 4 * s + 4, y: 0)                  // hands/feet touch the wall
        func crawl(_ a: CGPoint, _ b: CGPoint, seconds: Double) -> [JourneyFrame] {
            let n = steps(seconds)
            return (0..<n).map { i in
                let t = CGFloat(ease(Double(i) / Double(n)))
                var p = lerp(a, b, t); p.x += hug.x
                return JourneyFrame(pos: p, pose: (i / 4) % 2 == 0 ? .climb0 : .climb1, flipH: leftWall)
            }
        }
        if up {
            out += hold(from, pose: .side, seconds: 0.3, flipH: leftWall)                   // turns to face the wall
            out += leap(from, wallLow, lift: 60, seconds: 0.4, pose: .cheer, flipH: leftWall)
            out += crawl(wallLow, wallMid, seconds: 1.3)
            out += hold(CGPoint(x: wallMid.x + hug.x, y: wallMid.y), pose: .climb1, seconds: 0.15, flipH: leftWall)
            let n1 = steps(0.4)
            for i in 0..<n1 {                                                              // web to the notch
                let t = CGFloat(i + 1) / CGFloat(n1)
                out.append(.init(pos: wallMid, pose: .armUp, flipH: leftWall, shapes: [.line(fist(wallMid), lerp(fist(wallMid), to, t), 2.5, white)], sound: i == 0 ? "thwip" : (i == n1 - 1 ? "splat" : nil)))
            }
            let n = steps(1.3)
            for i in 0..<n {                                                               // hand over hand along the thread
                let t = CGFloat(ease(Double(i) / Double(n)))
                var p = lerp(wallMid, to, t); p.x += CGFloat(sin(Double(i) * 0.7)) * 6
                out.append(.init(pos: p, pose: (i / 3) % 2 == 0 ? .armUp : .cheer, rotate: Double(sin(Double(i) * 0.7)) * 4, shapes: [.line(fist(p), to, 2.5, white), .dot(to, 5, white)]))
            }
            out += intoNotch(to, pose: .cheer, up: true, shapes: [.dot(to, 5, white)])
        } else {
            out += intoNotch(from, pose: .cheer, up: false, shapes: [.line(CGPoint(x: from.x, y: from.y + 40), from, 2.5, white), .dot(from, 5, white)])
            let n = steps(1.2)
            for i in 0..<n {                                                               // down the thread to the wall
                let t = CGFloat(ease(Double(i) / Double(n)))
                var p = lerp(from, wallMid, t); p.x += CGFloat(sin(Double(i) * 0.6)) * 6 * (1 - t)
                out.append(.init(pos: p, pose: (i / 3) % 2 == 0 ? .armUp : .cheer, shapes: [.line(fist(p), from, 2.5, white), .dot(from, 5, white)], sound: i == 0 ? "thwip" : nil))
            }
            out += crawl(wallMid, wallLow, seconds: 1.1)
            out += leap(CGPoint(x: wallLow.x + hug.x, y: wallLow.y), to, lift: 50, seconds: 0.4, pose: .cheer, flipH: !leftWall)
            out += landing(at: to, seconds: 0.5)
        }
        return out
    }

    // MARK: Captain America — hovering rocks up; slide down one wall on the way back
    static func cap(from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool) -> [JourneyFrame] {
        var out: [JourneyFrame] = []
        if up {
            let n = 2                                                                        // two boulders, then the notch: three jumps
            var rocks: [CGPoint] = []
            let towardNotch: CGFloat = to.x >= from.x ? 1 : -1
            for k in 1...n {
                let t = CGFloat(k) / CGFloat(n + 1)
                let side: CGFloat = (k % 2 == 0) ? towardNotch : -towardNotch                   // zig-zag, staying close to his line
                let x = from.x + (to.x - from.x) * t + side * 70
                rocks.append(CGPoint(x: min(bounds.maxX - 70, max(bounds.minX + 70, x)), y: from.y + (to.y - from.y) * t))
            }
            let rockSize = CGSize(width: 104, height: 52)
            func rockShapes(_ i: Int, upTo: Int) -> [JourneyShape] {
                rocks.prefix(upTo).enumerated().map { k, r in .rock(CGPoint(x: r.x, y: r.y + CGFloat(sin(Double(i) * 0.2 + Double(k) * 2)) * 3), rockSize, k) }
            }
            var tick = 0
            func f(_ fr: JourneyFrame, rocksVisible: Int) -> JourneyFrame { var g = fr; g.shapes = rockShapes(tick, upTo: rocksVisible) + g.shapes; tick += 1; return g }
            out += hold(from, pose: .side, seconds: 0.3, flipH: rocks[0].x < from.x).map { f($0, rocksVisible: n) }   // faces the first boulder
            out += hold(from, pose: .land, seconds: 0.15).map { f($0, rocksVisible: n) }
            var prev = from
            for (k, r) in rocks.enumerated() {
                let dir: Double = r.x > prev.x ? 1 : -1
                let target = CGPoint(x: r.x, y: r.y - rockSize.height * 0.42)               // feet on the boulder's top face
                out += leap(prev, target, lift: 90, seconds: 0.55, pose: .cheer, spin: dir * -360, flipH: dir < 0, sound: k == 0 ? "boing" : "whoosh").map { f($0, rocksVisible: n) }
                out += hold(target, pose: .land, seconds: 0.18, shapes: dust(target, 0.5)).map { f($0, rocksVisible: n) }
                prev = target
            }
            let dir: Double = to.x > prev.x ? 1 : -1
            out += leap(prev, to, lift: 120, seconds: 0.6, pose: .cheer, spin: dir * -360, flipH: dir < 0).map { f($0, rocksVisible: n) }
            out += intoNotch(to, pose: .cheer, up: true).map { f($0, rocksVisible: n) }
        } else {
            let wx = wallX(nearest: to, bounds: bounds)
            let leftWall = wx < bounds.midX
            let top = CGPoint(x: wx, y: from.y + 150), bottom = CGPoint(x: wx, y: to.y - 30)
            out += intoNotch(from, pose: .cheer, up: false)
            out += leap(from, top, lift: 40, seconds: 0.5, pose: .cheer, spin: leftWall ? 300 : -300, flipH: leftWall)
            let n = steps(1.3)
            for i in 0..<n {                                                                // slide down the wall, back against it
                let t = CGFloat(ease(Double(i) / Double(n)))
                let p = lerp(top, bottom, t)
                let trail: [JourneyShape] = (0..<4).map { k in .dot(CGPoint(x: p.x + (leftWall ? -halfW + 4 : halfW - 4), y: p.y - CGFloat(k) * 12), 3, grey.withAlphaComponent(0.5)) }
                out.append(.init(pos: p, pose: .land, rotate: leftWall ? -16 : 16, flipH: !leftWall, shapes: trail, sound: i == 0 ? "hiss" : nil))
            }
            out += leap(bottom, to, lift: 40, seconds: 0.4, pose: .cheer, flipH: !leftWall)
            out += landing(at: to)
        }
        return out
    }

    // MARK: Wolverine — one wall: pierce it with the claws and climb to the top; slide down it on the way back
    static func wolverine(from: CGPoint, to: CGPoint, bounds: CGRect, up: Bool) -> [JourneyFrame] {
        var out: [JourneyFrame] = []
        let ground = up ? from : to, notch = up ? to : from
        let wx = wallX(nearest: ground, bounds: bounds)
        let leftWall = wx < bounds.midX
        let markX = leftWall ? wx - halfW + 2 : wx + halfW - 2
        var marks: [(CGPoint, CGPoint)] = []
        let hugX = leftWall ? -(4 * scale + 4) : 4 * scale + 4                                  // claws and feet touch the wall
        let low = CGPoint(x: wx + hugX, y: ground.y - 110), high = CGPoint(x: wx + hugX, y: notch.y + 120)
        if up {
            out += hold(from, pose: .side, seconds: 0.3, flipH: leftWall)                   // turns to face the wall
            out += leap(from, low, lift: 70, seconds: 0.45, pose: .clawsUp, flipH: leftWall, sound: "growl")
            marks += clawMarks(x: markX, y: low.y, leftWall: leftWall)
            out += hold(low, pose: .crawl1, seconds: 0.2, flipH: leftWall, shapes: [.marks(marks, silver)]).map { var g = $0; g.sound = nil; return g }
            out[out.count - steps(0.2)].sound = "snikt"
            let bursts = max(3, Int((low.y - high.y) / 110))
            var y = low.y
            for b in 0..<bursts {                                                           // haul up, dig in, repeat
                let ny = low.y - (low.y - high.y) * CGFloat(b + 1) / CGFloat(bursts)
                let n = steps(0.28)
                for i in 0..<n {
                    let t = CGFloat(ease(Double(i) / Double(n)))
                    out.append(.init(pos: CGPoint(x: low.x, y: y + (ny - y) * t), pose: .crawl0, flipH: leftWall, shapes: [.marks(marks, silver)], sound: i == 0 ? "whoosh" : nil))
                }
                marks = Array((marks + clawMarks(x: markX, y: ny, leftWall: leftWall)).suffix(18))
                out += hold(CGPoint(x: low.x, y: ny), pose: .crawl1, seconds: 0.12, flipH: leftWall, shapes: [.marks(marks, silver)])
                out[out.count - steps(0.12)].sound = "snikt"
                y = ny
            }
            out += leap(high, to, lift: 90, seconds: 0.55, pose: .clawsUp, flipH: to.x < high.x, sound: "growl", shapes: [.marks(marks, silver)])
            out += intoNotch(to, pose: .clawsUp, up: true, shapes: [.marks(marks, silver)])
        } else {
            out += intoNotch(from, pose: .clawsUp, up: false)
            out += leap(from, high, lift: 50, seconds: 0.5, pose: .clawsUp, flipH: leftWall, sound: "growl")
            let n = steps(1.3)
            for i in 0..<n {                                                                // claws dragging down the wall, sparks
                let t = CGFloat(ease(Double(i) / Double(n)))
                let p = lerp(high, low, t)
                let scratch: [JourneyShape] = [.marks([(CGPoint(x: markX, y: high.y - 40), CGPoint(x: markX, y: p.y - 30)), (CGPoint(x: markX + (leftWall ? 6 : -6), y: high.y - 34), CGPoint(x: markX + (leftWall ? 6 : -6), y: p.y - 26))], silver)]
                let sparks: [JourneyShape] = (0..<3).map { k in .dot(CGPoint(x: markX + CGFloat(k - 1) * 5, y: p.y - 30 + CGFloat(k) * 6), 2.5, spark) }
                out.append(.init(pos: p, pose: .crawl1, flipH: leftWall, shapes: scratch + sparks, sound: i == 0 ? "snikt" : (i % 8 == 4 ? "spark" : nil)))
            }
            out += leap(low, to, lift: 50, seconds: 0.4, pose: .clawsUp, flipH: !leftWall)
            out += landing(at: to)
        }
        return out
    }
}

/// Full-screen transparent, click-through window that draws the travelling hero.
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
    var character: PetCharacter = Characters.stark
    var palette: [Character: (UInt8, UInt8, UInt8)] = [:]
    var pixel: CGFloat = 1
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let f = frame_, let ctx = NSGraphicsContext.current?.cgContext else { return }
        for s in f.shapes { drawShape(s) }
        guard !f.hidden else { return }
        let grid = SpriteBuilder.compose(SpriteBuilder.sprite(f.pose, for: character), flipH: f.flipH, fineOverlay: f.overlay, rotate: f.rotate).grid
        guard let img = Rasterizer.image(grid, palette: palette) else { return }
        let w = CGFloat(grid[0].count) * pixel, h = CGFloat(grid.count) * pixel
        // canvas feet: fine (fineSpriteY + fineHeight, fineSpriteX + fineWidth/2)
        let feetX = CGFloat(SpriteConst.fineSpriteX + SpriteConst.fineWidth / 2) * pixel
        let feetY = CGFloat(SpriteConst.fineSpriteY + SpriteConst.fineHeight) * pixel
        let origin = CGPoint(x: f.pos.x - feetX, y: f.pos.y - feetY)
        ctx.saveGState()
        ctx.interpolationQuality = .none
        // NSView is flipped; CGImage draws unflipped → flip back locally
        ctx.translateBy(x: origin.x, y: origin.y + h)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    /// Irregular boulder: jagged outline (seeded), flat top face to stand on, shaded underside, cracks, lichen and a soft shadow.
    private func drawBoulder(at c: CGPoint, size sz: CGSize, seed: Int) {
        func h(_ i: Int) -> CGFloat {                                        // deterministic 0…1 noise
            var x = UInt32(truncatingIfNeeded: seed &* 7349 &+ i &* 1231 &+ 17)
            x ^= x << 13; x ^= x >> 17; x ^= x << 5
            return CGFloat(x % 1000) / 999
        }
        let w = sz.width, ht = sz.height
        let n = 14
        var pts: [CGPoint] = []
        for i in 0..<n {
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            let jag = 0.70 + 0.30 * h(i)
            var x = cos(a) * w / 2 * jag, y = sin(a) * ht / 2 * jag
            if y < -ht * 0.18 { y = -ht * (0.36 + 0.10 * h(i + 40)) }                        // flattened top to stand on
            x += (h(i + 80) - 0.5) * 8
            pts.append(CGPoint(x: c.x + x, y: c.y + y))
        }
        let body = NSBezierPath(); body.move(to: pts[0]); for p in pts.dropFirst() { body.line(to: p) }; body.close()
        NSColor.black.withAlphaComponent(0.12).setFill()                                       // it hovers: soft shadow below
        NSBezierPath(ovalIn: NSRect(x: c.x - w * 0.40, y: c.y + ht * 0.60, width: w * 0.80, height: 10)).fill()
        NSColor(hex: "#7C8189")!.setFill(); body.fill()
        NSGraphicsContext.saveGraphicsState(); body.addClip()
        // dark underside (light from top-left)
        let under = NSBezierPath(); under.move(to: CGPoint(x: c.x - w * 0.55, y: c.y + ht * 0.55)); under.line(to: CGPoint(x: c.x - w * 0.30, y: c.y + ht * 0.12)); under.line(to: CGPoint(x: c.x + w * 0.10, y: c.y + ht * 0.02)); under.line(to: CGPoint(x: c.x + w * 0.42, y: c.y - ht * 0.10)); under.line(to: CGPoint(x: c.x + w * 0.60, y: c.y + ht * 0.60)); under.close()
        NSColor(hex: "#4F535A")!.setFill(); under.fill()
        // lit top face
        let top = NSBezierPath(); top.move(to: CGPoint(x: c.x - w * 0.36, y: c.y - ht * 0.30))
        top.line(to: CGPoint(x: c.x - w * 0.12, y: c.y - ht * 0.44)); top.line(to: CGPoint(x: c.x + w * 0.28, y: c.y - ht * 0.42))
        top.line(to: CGPoint(x: c.x + w * 0.40, y: c.y - ht * 0.22)); top.line(to: CGPoint(x: c.x + w * 0.08, y: c.y - ht * 0.14)); top.line(to: CGPoint(x: c.x - w * 0.28, y: c.y - ht * 0.16)); top.close()
        NSColor(hex: "#A9AEB6")!.setFill(); top.fill()
        // mid facet and a bright chip
        let facet = NSBezierPath(); facet.move(to: CGPoint(x: c.x - w * 0.46, y: c.y - ht * 0.02)); facet.line(to: CGPoint(x: c.x - w * 0.28, y: c.y - ht * 0.16)); facet.line(to: CGPoint(x: c.x + w * 0.08, y: c.y - ht * 0.14)); facet.line(to: CGPoint(x: c.x - w * 0.02, y: c.y + ht * 0.14)); facet.line(to: CGPoint(x: c.x - w * 0.30, y: c.y + ht * 0.12)); facet.close()
        NSColor(hex: "#8F949C")!.setFill(); facet.fill()
        NSColor(hex: "#C3C7CE")!.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - w * 0.30 + h(5) * w * 0.3, y: c.y - ht * 0.38, width: 7, height: 3)).fill()
        // cracks (dark, jagged) with a light edge
        for k in 0..<3 {
            var q = CGPoint(x: c.x + (h(k + 200) - 0.5) * w * 0.6, y: c.y - ht * 0.12 + h(k + 300) * ht * 0.25)
            let p = NSBezierPath(); p.lineWidth = 1.6; p.lineCapStyle = .round; p.move(to: q)
            for j in 0..<4 { q.x += (h(k * 7 + j + 400) - 0.45) * 14; q.y += 3 + h(k * 5 + j + 500) * 8; p.line(to: q) }
            NSColor(hex: "#DADDE2")!.withAlphaComponent(0.6).setStroke(); p.transform(using: AffineTransform(translationByX: 1, byY: 1)); p.stroke()
            NSColor(hex: "#2A2D32")!.setStroke(); p.transform(using: AffineTransform(translationByX: -1, byY: -1)); p.stroke()
        }
        // lichen on the top edge
        for k in 0..<5 {
            NSColor(hex: k % 2 == 0 ? "#6B8A3F" : "#89A455")!.setFill()
            let mx = c.x - w * 0.32 + h(k + 600) * w * 0.64, my = c.y - ht * (0.30 + 0.12 * h(k + 700))
            NSBezierPath(ovalIn: NSRect(x: mx - 4, y: my - 2, width: 6 + h(k + 800) * 8, height: 4)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor(hex: "#23262B")!.setStroke(); body.lineWidth = 2.2; body.lineJoinStyle = .round; body.stroke()
        // facet edges
        NSColor(hex: "#3A3D43")!.withAlphaComponent(0.7).setStroke(); top.lineWidth = 1; top.stroke()
        // pebbles drifting below
        for k in 0..<3 {
            NSColor(hex: "#5B5F66")!.setFill()
            let px = c.x + (h(k + 900) - 0.5) * w * 0.8, py = c.y + ht * 0.58 + h(k + 950) * 12
            let d = 3 + h(k + 990) * 3
            NSBezierPath(ovalIn: NSRect(x: px - d / 2, y: py - d / 2, width: d, height: d * 0.8)).fill()
        }
    }

    private func drawShape(_ s: JourneyShape) {
        switch s {
        case .line(let a, let b, let w, let c):
            c.setStroke(); let p = NSBezierPath(); p.move(to: a); p.line(to: b); p.lineWidth = w; p.lineCapStyle = .round; p.stroke()
        case .dot(let c0, let r, let c):
            c.setFill(); NSBezierPath(ovalIn: NSRect(x: c0.x - r, y: c0.y - r, width: 2 * r, height: 2 * r)).fill()
        case .rock(let c0, let sz, let seed):
            drawBoulder(at: c0, size: sz, seed: seed)
        case .marks(let segs, let c):
            for (a, b) in segs {
                NSColor(hex: "#2A2A34")!.setStroke(); let p = NSBezierPath(); p.move(to: a); p.line(to: b); p.lineWidth = 3.2; p.lineCapStyle = .round; p.stroke()
                c.setStroke(); let q = NSBezierPath(); q.move(to: a); q.line(to: b); q.lineWidth = 1.4; q.lineCapStyle = .round; q.stroke()
            }
        }
    }
}


extension Journeys {
    /// Debug: draw every Nth frame of a journey onto one screen-sized image (onion-skin), plus the shapes of the last frames.
    static func renderPreview(hero: String, up: Bool, to path: String, size: CGSize = CGSize(width: 1512, height: 982)) {
        let c = Characters.get(hero)
        let from = CGPoint(x: size.width * 0.8, y: size.height - 60), to = CGPoint(x: size.width / 2, y: 0)
        let frames = frames(hero: hero, from: up ? from : to, to: up ? to : from, bounds: CGRect(origin: .zero, size: size), up: up)
        let view = JourneyView(frame: NSRect(origin: .zero, size: size))
        view.character = c
        view.palette = Rasterizer.rgba(c.colors())
        view.pixel = 1
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#DDE3EA")!.setFill(); rect.fill()
            NSColor(hex: "#B8C0CC")!.setFill(); NSRect(x: 0, y: 0, width: rect.width, height: 26).fill()   // menu bar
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
