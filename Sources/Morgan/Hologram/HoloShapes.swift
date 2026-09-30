import AppKit
import CoreText
import simd

/// What the hologram's points should form. 3D shapes turn with the sphere's yaw; flat glyphs face the viewer and sway.
enum HoloShape: Hashable {
    case sphere                 // the resting lattice: outer shell + inner core
    case core                   // everything pulled into a dense ball
    case cloud(Int)             // scattered inside a wide sphere (seed)
    case ring(Double)           // one circle, tilted `tilt` degrees up toward the viewer
    case disc                   // flat, spiral-filled disc
    case text(String)           // outline of the string in a heavy rounded face (CoreText)
    case glyph(HoloGlyph)       // a pictogram, see HoloGlyph
    case bars([Int])            // bar chart, heights in percent
    case clock(Int, Int)        // dial with hour / minute hands
    case helix                  // rotating double helix (time-driven)
    case orbits                 // sun + planets on rings (time-driven)
    case collapse               // planets spiralling into the sun (progress-driven)
    case sweep                  // scanning ring travelling top → bottom → top (progress-driven)
    case burst                  // expanding ring (progress-driven)
    case shatter                // the lattice torn into fragments flying apart (progress-driven)
    case split(Int)             // the lattice as k small spheres side by side
    case strings                // the sphere hanging from four puppet strings that fall away (progress-driven)
    case globe                  // wireframe globe: meridians, equator and latitude rings
    case mobius                 // a Möbius strip
    case lathe(HoloLathe)       // a surface of revolution: bell, drop, glass, hourglass, bulb, mug, arrow…
    case human(HumanPose)       // a posable 3D figure made of capsules
    case torus                  // a doughnut (and therefore a mug)
    case tesseract              // the shadow of a 4D cube, rotating in four dimensions (time-driven)
    case lorenz                 // the Lorenz attractor
    case lissajous              // x = sin 3t, y = sin 2t, phase drifting (time-driven)
    case unitCircle             // a point walking the unit circle with its sine and cosine projections (time-driven)
    case fourier                // three epicycles drawing a square wave (time-driven)
    case piUnroll               // a circle unrolling into a line three-and-a-bit diameters long (progress-driven)
    case pythagoras             // the 3-4-5 triangle with its three squares
    case spiral                 // Fibonacci squares and the golden spiral
    case wave                   // a listening waveform (time-driven)
    case points(HoloPointSet)   // a drawing sent in over MCP (morgan_draw): dots where the caller put them
    case mascot                 // Claude's pixel mascot, one or two dots per pixel, in Claude's orange

    var isFlat: Bool {
        switch self {
        case .points(let set): return set.flat
        case .mascot: return true
        case .text, .glyph, .bars, .clock, .burst, .disc, .lissajous, .unitCircle, .fourier, .piUnroll, .pythagoras, .spiral, .wave: return true
        default: return false
        }
    }
    /// Points depend on time or beat progress: never cached.
    var isDynamic: Bool {
        switch self {
        case .helix, .orbits, .collapse, .sweep, .burst, .shatter, .strings, .tesseract, .lissajous, .unitCircle, .fourier, .piUnroll, .wave: return true
        default: return false
        }
    }
    /// Sphere-like shapes get the bright core and the talking pulse.
    var isSphereLike: Bool {
        switch self { case .sphere, .core, .cloud, .shatter, .strings: return true; default: return false }
    }
}

enum HoloGlyph: Hashable {
    case bulb, bulbLit, check, drop, bell, hourglass, brain, smile, newspaper, arrowUp, arrowDown
    case heart, branch, warning, terminal, coffee, lock, eye, star, list
    // reactions
    case glass, glassFull, spineBent, spineStraight, chair, footsteps, note, pencil, hand, lockOpen, eyeClosed, sun, crossArrows, listPlus, clipboard, calendar
    // movie lines
    case helmet, reactor, web, balance, balanceTilted, infinity, fist, tree, king, lens, gear, spoon, spoonBent, discRing, saberOff, saberOn
    case rocket, bolt, phone, house, magnifier, crown, staff, fish, medical
    // the Avengers' props, and the full-screen spreads
    case hammer, shield, claws, gauntlet, stretchFigure
    case claude                 // Claude's starburst mark
}

typealias P3 = SIMD3<Double>

enum HoloLathe: Hashable { case bell, drop, glass, glassFull, hourglass, bulb, mug, arrow, exclamation }
enum HumanPose: Hashable { case stand, armsUp, wave0, wave1, sit, walk0, walk1, slouch, think, bow, point, tpose }

/// Point sets in "units": the resting sphere has radius 1, y is up, z points at the viewer.
enum HoloShapes {
    static let golden = Double.pi * (3 - 5.0.squareRoot())
    /// How many of a Möbius strip's points trace its edge (the rest fill the surface).
    static func mobiusEdgeCount(_ n: Int) -> Int { Int(Double(n) * 0.62) }

    /// Fibonacci lattice on a sphere of radius `r`, ordered top to bottom.
    static func fibonacci(_ m: Int, r: Double = 1, seedOffset: Double = 0) -> [P3] {
        (0..<max(1, m)).map { i in
            let y = 1 - 2 * (Double(i) + 0.5) / Double(max(1, m))
            let rr = max(0, 1 - y * y).squareRoot()
            let a = Double(i) * golden + seedOffset
            return P3(rr * cos(a) * r, y * r, rr * sin(a) * r)
        }
    }

    static func rng(_ seed: Int) -> () -> Double {
        var s = UInt32(truncatingIfNeeded: seed &* 2654435761 &+ 12345)
        return { s = s &* 1664525 &+ 1013904223; return Double(s) / Double(UInt32.max) }
    }
    static func rotY(_ p: P3, _ a: Double) -> P3 { P3(p.x * cos(a) + p.z * sin(a), p.y, -p.x * sin(a) + p.z * cos(a)) }
    static func tiltX(_ p: P3, _ a: Double) -> P3 { P3(p.x, p.y * cos(a) - p.z * sin(a), p.y * sin(a) + p.z * cos(a)) }
    static func rotZ(_ p: P3, _ a: Double) -> P3 { P3(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a), p.z) }
    static func d2(_ a: P3, _ b: P3) -> Double { let d = a - b; return d.x * d.x + d.y * d.y + d.z * d.z }

    /// `n` points for a static shape. `outer` of them belong to the shell, the rest to the inner core.
    static func points(_ shape: HoloShape, n: Int, outer: Int) -> [P3] {
        switch shape {
        case .points(let set):
            return set.resampled(n)
        case .mascot:
            return pixelPoints(mascotGrid, n: n)
        case .sphere:
            return fibonacci(outer) + fibonacci(n - outer, r: 0.42, seedOffset: 1.7)
        case .core:
            return fibonacci(outer, r: 0.36) + fibonacci(n - outer, r: 0.18, seedOffset: 1.7)
        case .cloud(let seed):
            let r = rng(seed)
            return (0..<n).map { _ in
                let u = r(), v = r(), w = r()
                let rad = 0.35 + 0.65 * pow(w, 1.0 / 3)
                let th = u * 2 * .pi, ph = acos(2 * v - 1)
                return P3(rad * sin(ph) * cos(th), rad * cos(ph), rad * sin(ph) * sin(th))
            }
        case .ring(let tilt):
            let a = tilt * .pi / 180
            return (0..<n).map { i in
                let t = Double(i) / Double(n) * 2 * .pi
                return tiltX(P3(cos(t), 0, sin(t)), a)
            }
        case .disc:
            return (0..<n).map { i in
                let t = Double(i) / Double(n)
                let rad = t.squareRoot(), a = Double(i) * golden
                return P3(rad * cos(a), rad * sin(a), 0)
            }
        case .split(let k0):
            let k = max(2, k0)
            let counts = (0..<k).map { c in n / k + (c < n % k ? 1 : 0) }
            var out: [P3] = []
            for c in 0..<k {
                let centre: P3
                if k == 2 { centre = P3(c == 0 ? -1.1 : 1.1, 0, 0) }
                else if k == 3 { centre = P3(Double(c - 1) * 1.45, 0, 0) }
                else { let a = Double(c) / Double(k) * 2 * .pi + .pi / 2; centre = P3(cos(a) * 1.45, sin(a) * 0.9, 0) }
                out += fibonacci(counts[c], r: k == 2 ? 0.62 : 0.5, seedOffset: Double(c)).map { $0 + centre }
            }
            return out
        case .globe:
            var out: [P3] = []
            let meridians = 4, perMeridian = 34, equator = 40
            for m in 0..<meridians {
                let a = Double(m) / Double(meridians) * .pi
                for i in 0..<perMeridian { let t = Double(i) / Double(perMeridian) * 2 * .pi; out.append(P3(cos(t) * cos(a), sin(t), cos(t) * sin(a))) }
            }
            for i in 0..<equator { let t = Double(i) / Double(equator) * 2 * .pi; out.append(P3(cos(t), 0, sin(t))) }
            let lats = [-0.62, -0.31, 0.31, 0.62]
            var rest = max(0, n - out.count)
            for (j, y) in lats.enumerated() {
                let cnt = j == lats.count - 1 ? rest : rest / (lats.count - j)
                rest -= cnt
                let r = (1 - y * y).squareRoot()
                for i in 0..<cnt { let t = Double(i) / Double(max(1, cnt)) * 2 * .pi; out.append(P3(cos(t) * r, y, sin(t) * r)) }
            }
            return Array(out.prefix(n))
        case .lathe(let kind): return lathe(kind, n: n)
        case .human(let pose): return human(pose, n: n)
        case .torus:
            let R = 0.72, r = 0.3, cols = 24, rows = max(1, n / 24)
            var out: [P3] = []
            for i in 0..<cols { for j in 0..<rows {
                let u = Double(i) / Double(cols) * 2 * .pi, v = Double(j) / Double(rows) * 2 * .pi + Double(i) * 0.13
                out.append(P3((R + r * cos(v)) * cos(u), r * sin(v), (R + r * cos(v)) * sin(u)))
            } }
            while out.count < n { out.append(out[out.count % max(1, cols * rows)]) }
            return Array(out.prefix(n))
        case .lorenz:
            var x = 0.1, y = 0.0, z = 0.0
            var pts: [P3] = []
            let every = 14
            for step in 0..<(600 + n * every) {
                let dx = 10 * (y - x), dy = x * (28 - z) - y, dz = x * y - 8.0 / 3 * z
                x += dx * 0.006; y += dy * 0.006; z += dz * 0.006
                if step >= 600, (step - 600) % every == 0 { pts.append(P3(x, z - 25, y)) }          // the butterfly stands up
            }
            let m = pts.reduce(0.0) { max($0, abs($1.x), abs($1.y), abs($1.z)) }
            return Array(pts.map { $0 / max(1, m) * 1.15 }.prefix(n))
        case .pythagoras:
            let path = CGMutablePath()
            let a = 0.9, b = 1.2, k = 0.5, ox = -0.55, oy = -0.35
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: (ox + x) * k * 100, y: (oy + y) * k * 100) }
            path.move(to: pt(0, 0)); path.addLine(to: pt(b, 0)); path.addLine(to: pt(0, a)); path.closeSubpath()          // the triangle
            path.addRect(CGRect(x: pt(0, -b).x, y: pt(0, -b).y, width: b * k * 100, height: b * k * 100))               // square on the base (4)
            path.addRect(CGRect(x: pt(-a, 0).x, y: pt(-a, 0).y, width: a * k * 100, height: a * k * 100))               // square on the height (3)
            let ux = a / 1.5, uy = b / 1.5                                                                                 // unit normal to the hypotenuse
            path.move(to: pt(b, 0)); path.addLine(to: pt(0, a)); path.addLine(to: pt(0 + ux * 1.5, a + uy * 1.5)); path.addLine(to: pt(b + ux * 1.5, uy * 1.5)); path.closeSubpath()
            return sample(path, n: n)
        case .spiral:
            let path = CGMutablePath()
            let phi = 1.6180339887
            var pts: [CGPoint] = []
            for i in 0...160 {
                let th = Double(i) / 160 * 3.2 * .pi
                let r = 6 * pow(phi, 2 * th / .pi)
                pts.append(CGPoint(x: 50 + r * cos(th), y: 50 + r * sin(th)))
            }
            path.move(to: pts[0]); for q in pts.dropFirst() { path.addLine(to: q) }
            var x = 50.0, y = 50.0, side = 6.0
            for k in 0..<6 {                                                                                                // Fibonacci squares spiralling out
                switch k % 4 {
                case 0: path.addRect(CGRect(x: x, y: y, width: side, height: side)); x += side
                case 1: path.addRect(CGRect(x: x - side, y: y + side, width: side, height: side)); y += side
                case 2: path.addRect(CGRect(x: x - 2 * side, y: y - side, width: side, height: side)); x -= 2 * side
                default: path.addRect(CGRect(x: x, y: y - 2 * side, width: side, height: side)); y -= 2 * side
                }
                side *= phi
            }
            return sample(path, n: n)
        case .mobius:
            // The single edge first: it takes two turns (u to 4π) to come home, crossing to the "other" side on the way,
            // so a comet running the point order shines the whole path. The surface between comes after.
            var out: [P3] = []
            let edge = mobiusEdgeCount(n), inner = max(0, n - edge)
            for i in 0..<edge {
                let u = Double(i) / Double(edge) * 4 * .pi, v = 0.42
                let r = 1 + v * cos(u / 2)
                out.append(P3(r * cos(u), v * sin(u / 2), r * sin(u)))
            }
            for i in 0..<inner {
                let u = Double(i) / Double(max(1, inner)) * 2 * .pi, v = [0.0, 0.21, -0.21][i % 3]
                let r = 1 + v * cos(u / 2)
                out.append(P3(r * cos(u), v * sin(u / 2), r * sin(u)))
            }
            return out
        case .text(let s): return sample(textPath(s), n: n)
        case .glyph(let g): return sample(glyphPath(g), n: n)
        case .bars(let hs): return sample(barsPath(hs), n: n)
        case .clock(let h, let m): return sample(clockPath(h, m), n: n)
        default: return fibonacci(outer) + fibonacci(n - outer, r: 0.42, seedOffset: 1.7)
        }
    }

    /// Time / progress driven shapes. `t` = seconds since the beat began, `u` = 0…1 progress through it.
    static func dynamicPoints(_ shape: HoloShape, n: Int, outer: Int, t: Double, u: Double) -> [P3] {
        switch shape {
        case .helix:
            // two strands wind around the axis; the core points become the rungs between them
            let strands = outer, rungs = n - outer
            var out: [P3] = []
            for i in 0..<strands {
                let s = Double(i % 2), k = Double(i / 2) / Double(max(1, strands / 2))
                let y = (k - 0.5) * 2.6
                let a = k * 4 * .pi + t * 1.3 + s * .pi
                out.append(P3(cos(a) * 0.55, y, sin(a) * 0.55))
            }
            for j in 0..<rungs {
                let k = (Double(j / 3) + 0.5) / Double(max(1, rungs / 3))
                let y = (k - 0.5) * 2.6
                let a = k * 4 * .pi + t * 1.3
                let f = (Double(j % 3) + 1) / 4                                  // three points across each rung
                out.append(P3(cos(a) * 0.55 * (1 - 2 * f), y, sin(a) * 0.55 * (1 - 2 * f)))
            }
            return out
        case .orbits, .collapse:
            let shrink = shape == .collapse ? 1 - 0.86 * u * u : 1.0
            var out: [P3] = fibonacci(60, r: 0.3)                                 // the sun
            let radii = [0.7, 1.0, 1.3, 1.62], speeds = [1.9, 1.3, 0.9, 0.65], tilt = 0.25
            let rest = n - 60, perRing = rest / radii.count, planet = 9
            for (k, rad0) in radii.enumerated() {
                let rad = rad0 * shrink
                let count = k == radii.count - 1 ? rest - perRing * (radii.count - 1) : perRing
                let ball = fibonacci(planet, r: 0.09)
                for i in 0..<count {
                    if i < planet {                                               // the planet: a small ball riding the ring
                        let a = t * speeds[k] + Double(k) * 1.9
                        out.append(tiltX(P3(cos(a) * rad, 0, sin(a) * rad) + ball[i], tilt))
                    } else {                                                      // the faint ring itself
                        let a = Double(i - planet) / Double(max(1, count - planet)) * 2 * .pi
                        out.append(tiltX(P3(cos(a) * rad, 0, sin(a) * rad), tilt))
                    }
                }
            }
            return out
        case .tesseract:
            var verts: [SIMD4<Double>] = []
            for i in 0..<16 { verts.append(SIMD4(i & 1 == 0 ? -1 : 1, i & 2 == 0 ? -1 : 1, i & 4 == 0 ? -1 : 1, i & 8 == 0 ? -1 : 1)) }
            let a = t * 0.7, b = t * 0.45, ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b)
            func project(_ v: SIMD4<Double>) -> P3 {
                let x = v.x * ca - v.w * sa, w = v.x * sa + v.w * ca                                     // rotate in the x-w plane…
                let y = v.y * cb - v.z * sb, z = v.y * sb + v.z * cb                                     // …and the y-z plane
                let s = 1.35 / (2.6 - w)                                                                  // perspective from the fourth dimension
                return P3(x * s, y * s, z * s)
            }
            var out: [P3] = []
            for i in 0..<16 { for j in (i + 1)..<16 where (i ^ j) & ((i ^ j) - 1) == 0 {                 // vertices differing in one coordinate: an edge
                let p = project(verts[i]), q = project(verts[j])
                for k in 0..<7 { out.append(p + (q - p) * (Double(k) / 6)) }
            } }
            for v in verts { out.append(project(v)) }
            while out.count < n { out.append(out[out.count % max(1, out.count)]) }
            return Array(out.prefix(n))
        case .lissajous:
            return (0..<n).map { i in
                let th = Double(i) / Double(n) * 2 * .pi
                return P3(sin(3 * th + t * 0.6) * 1.15, sin(2 * th) * 0.8, 0.12 * sin(5 * th))
            }
        case .unitCircle:
            let th = t * 0.9, r = 0.85
            var out: [P3] = []
            for i in 0..<108 { let a = Double(i) / 108 * 2 * .pi; out.append(P3(cos(a) * r, sin(a) * r, 0)) }
            for i in 0..<30 { let x = -1.1 + 2.2 * Double(i) / 29; out.append(P3(x, 0, 0)); out.append(P3(0, x, 0)) }
            let px = cos(th) * r, py = sin(th) * r
            for i in 0..<20 { let f = Double(i) / 19; out.append(P3(px * f, py * f, 0.02)) }               // the radius
            for i in 0..<16 { let f = Double(i) / 15; out.append(P3(px, py * f, 0.03)) }                  // sine: the vertical drop
            for i in 0..<16 { let f = Double(i) / 15; out.append(P3(px * f, py, 0.03)) }                  // cosine: the horizontal run
            out += fibonacci(10, r: 0.06).map { $0 + P3(px, py, 0.05) }
            while out.count < n { out.append(out[out.count % max(1, out.count)]) }
            return Array(out.prefix(n))
        case .fourier:
            var out: [P3] = []
            var c = P3(-1.05, 0.0, 0)
            let w = t * 1.2
            var tip = c
            for k in 1...3 {
                let m = Double(2 * k - 1), r = 0.5 / m
                for i in 0..<26 { let a = Double(i) / 26 * 2 * .pi; out.append(c + P3(cos(a) * r, sin(a) * r, 0)) }
                let next = c + P3(cos(m * w) * r, sin(m * w) * r, 0.02)
                for i in 0..<7 { out.append(c + (next - c) * (Double(i) / 6)) }
                c = next; tip = next
            }
            for i in 0..<10 { out.append(tip + (P3(-0.45, tip.y, 0.02) - tip) * (Double(i) / 9)) }         // the tracer to the wave
            for i in 0..<118 {
                let x = -0.45 + 1.7 * Double(i) / 117
                var y = 0.0
                for k in 1...3 { let m = Double(2 * k - 1); y += 0.5 / m * sin(m * (w - (x + 0.45) * 3.4)) }
                out.append(P3(x, y, 0))
            }
            while out.count < n { out.append(out[out.count % max(1, out.count)]) }
            return Array(out.prefix(n))
        case .piUnroll:
            let e = u * u * (3 - 2 * u), r = 0.3, cx = -1.02, cy = 0.25, base = -0.35
            var out: [P3] = []
            for i in 0..<150 {
                let a = Double(i) / 150 * 2 * .pi
                let onCircle = P3(cx + r * sin(a), cy - r * cos(a), 0)                                    // starts at the bottom, unrolls to the right
                let unrolled = P3(cx + r * a, base, 0)
                let local = min(1, max(0, (e * 1.25 - a / (2 * .pi)) * 4 + 1))                            // the bottom peels off first
                out.append(onCircle + (unrolled - onCircle) * local)
            }
            for k in 0...3 { for i in 0..<10 { out.append(P3(cx + 2 * r * Double(k), base - 0.05 - 0.14 * Double(i) / 9 * e, 0)) } }   // one tick per diameter
            for i in 0..<26 { out.append(P3(cx - r + 2 * r * Double(i) / 25, cy, 0.02)) }                // the diameter itself
            while out.count < n { out.append(out[out.count % max(1, out.count)]) }
            return Array(out.prefix(n))
        case .wave:
            return (0..<n).map { i in
                let layer = Double(i % 3 - 1), k = Double(i / 3) / Double(max(1, n / 3))
                let x = -1.25 + 2.5 * k
                let y = 0.32 * sin(4.2 * x + 2.6 * t) * (0.65 + 0.35 * sin(1.9 * t + x)) + 0.05 * sin(9 * x - 3 * t)
                return P3(x, y, layer * 0.14)
            }
        case .strings:
            var out: [P3] = fibonacci(outer)                                        // the puppet
            let lines = 4, per = max(1, (n - outer) / lines)
            let f = max(0, (u - 0.45) / 0.55), fall = f * f * 4.5                   // strings hold, then drop away
            for j in 0..<(n - outer) {
                let line = min(lines - 1, j / per), k = Double(j % per) / Double(per)
                let x = (Double(line) - 1.5) * 0.32
                let y = 1.0 + k * 1.7 - fall * (0.4 + 0.6 * k)
                out.append(P3(x + sin(Double(j) * 1.7) * 0.5 * f, y, 0.2))
            }
            return out
        case .sweep:
            let ring = points(.ring(78), n: n, outer: outer)
            let y = 1.15 * cos(2 * .pi * u)
            return ring.map { P3($0.x * 1.35, $0.y + y, $0.z * 1.35) }
        case .burst:
            let rad = 0.3 + 1.6 * u
            return (0..<n).map { i in
                let a = Double(i) / Double(n) * 2 * .pi
                return P3(cos(a) * rad, sin(a) * rad, 0)
            }
        default:
            return points(shape, n: n, outer: outer)
        }
    }

    // MARK: solids

    /// A surface of revolution around the y axis. Profiles are (height −1…1, radius) samples; rings get points in
    /// proportion to their circumference; `extras` add the bits that aren't round (a clapper, a handle, a filament).
    static func lathe(_ kind: HoloLathe, n: Int) -> [P3] {
        var profile: [(Double, Double)] = []
        var extras: [P3] = []
        func seg(_ h0: Double, _ h1: Double, _ steps: Int, _ r: (Double) -> Double) {
            for k in 0...steps { let h = h0 + (h1 - h0) * Double(k) / Double(steps); profile.append((h, r(h))) }
        }
        func disc(_ h: Double, _ radius: Double, _ count: Int) -> [P3] {
            (0..<count).map { i in let a = Double(i) * golden, rr = radius * (Double(i) / Double(count)).squareRoot(); return P3(rr * cos(a), h, rr * sin(a)) }
        }
        switch kind {
        case .bell:
            seg(0.78, 1.0, 3) { _ in 0.1 }
            seg(-0.55, 0.78, 14) { h in 0.14 + 0.6 * pow((0.78 - h) / 1.33, 1.7) }
            seg(-0.62, -0.55, 1) { _ in 0.78 }
            extras = fibonacci(12, r: 0.09).map { $0 + P3(0, -0.72, 0) }                                   // the clapper
        case .drop:
            seg(-1, 1, 22) { h in 0.66 * pow(max(0, 1 - h), 0.55) * pow(max(0.001, 1 + h), 0.4) }
        case .glass:
            seg(-1, 1, 14) { h in 0.4 + 0.14 * (h + 1) / 2 }
            extras = disc(-1, 0.38, 18)
        case .glassFull:
            seg(-1, 1, 14) { h in 0.4 + 0.14 * (h + 1) / 2 }
            extras = disc(-1, 0.38, 14) + disc(0.35, 0.49, 34)                                             // the water's surface
        case .hourglass:
            seg(-1, 1, 20) { h in min(0.62, 0.14 + 0.5 * pow(abs(h), 1.3)) }
            extras = disc(1, 0.66, 14) + disc(-1, 0.66, 14) + disc(-0.86, 0.3, 12)                            // end plates and a little sand
        case .bulb:
            seg(-0.15, 1, 14) { h in 0.62 * (max(0, 1 - pow((h - 0.42) / 0.58, 2))).squareRoot() }
            seg(-0.7, -0.15, 5) { _ in 0.23 }
            seg(-0.85, -0.7, 2) { _ in 0.27 }
            extras = (0..<12).map { i in P3(-0.18 + 0.36 * Double(i) / 11, 0.25 + 0.16 * Double(i % 2), 0.05) }   // the filament
        case .mug:
            seg(-1, 0.6, 12) { _ in 0.5 }
            extras = disc(-1, 0.48, 16) + (0..<26).map { i in let a = Double(i) / 26 * 2 * .pi; return P3(0.78 + 0.3 * cos(a), -0.2 + 0.3 * sin(a), 0) }   // handle
        case .arrow:
            seg(-1, 0.3, 8) { _ in 0.1 }
            seg(0.3, 1, 8) { h in max(0.02, 0.46 * (1 - h) / 0.7) }
            extras = disc(0.3, 0.44, 18)
        case .exclamation:
            seg(-0.3, 1, 10) { _ in 0.17 }
            extras = fibonacci(30, r: 0.2).map { $0 + P3(0, -0.78, 0) }
        }
        let budget = max(1, n - extras.count)
        let weights = profile.map { max(0.05, $0.1) }
        let total = weights.reduce(0, +)
        var out: [P3] = []
        for (k, (h, r)) in profile.enumerated() {
            let cnt = max(1, Int(Double(budget) * weights[k] / total))
            for j in 0..<cnt { let a = Double(j) / Double(cnt) * 2 * .pi + Double(k) * 0.35; out.append(P3(r * cos(a), h, r * sin(a))) }
        }
        out += extras
        while out.count < n { out.append(out[out.count % max(1, out.count)]) }
        return Array(out.prefix(n))
    }

    /// A 3D figure of capsules: head, torso, arms, legs. Poses move the joints. Two units tall, feet at −1.
    static func human(_ pose: HumanPose, n: Int) -> [P3] {
        var hipL = P3(-0.13, 0, 0), hipR = P3(0.13, 0, 0), kneeL = P3(-0.15, -0.46, 0), kneeR = P3(0.15, -0.46, 0), ankL = P3(-0.16, -0.93, 0), ankR = P3(0.16, -0.93, 0)
        var pelvis = P3(0, 0.06, 0), chest = P3(0, 0.56, 0), neck = P3(0, 0.74, 0), head = P3(0, 0.9, 0)
        var shL = P3(-0.3, 0.64, 0), shR = P3(0.3, 0.64, 0), elL = P3(-0.36, 0.3, 0), elR = P3(0.36, 0.3, 0), wrL = P3(-0.38, -0.02, 0), wrR = P3(0.38, -0.02, 0)
        switch pose {
        case .stand: break
        case .armsUp: elL = P3(-0.42, 0.95, 0); elR = P3(0.42, 0.95, 0); wrL = P3(-0.3, 1.28, 0); wrR = P3(0.3, 1.28, 0)
        case .wave0: elR = P3(0.5, 0.78, 0); wrR = P3(0.44, 1.1, 0.05)
        case .wave1: elR = P3(0.5, 0.78, 0); wrR = P3(0.72, 1.0, 0.05)
        case .sit:
            kneeL = P3(-0.16, 0.02, 0.48); kneeR = P3(0.16, 0.02, 0.48); ankL = P3(-0.16, -0.5, 0.5); ankR = P3(0.16, -0.5, 0.5)
            elL = P3(-0.34, 0.3, 0.2); elR = P3(0.34, 0.3, 0.2); wrL = P3(-0.2, 0.06, 0.45); wrR = P3(0.2, 0.06, 0.45)
        case .walk0:
            kneeL = P3(-0.15, -0.44, 0.25); ankL = P3(-0.16, -0.9, 0.3); kneeR = P3(0.15, -0.5, -0.2); ankR = P3(0.16, -0.93, -0.35)
            elL = P3(-0.36, 0.3, -0.2); wrL = P3(-0.34, 0, -0.3); elR = P3(0.36, 0.32, 0.2); wrR = P3(0.3, 0.1, 0.4)
        case .walk1:
            kneeR = P3(0.15, -0.44, 0.25); ankR = P3(0.16, -0.9, 0.3); kneeL = P3(-0.15, -0.5, -0.2); ankL = P3(-0.16, -0.93, -0.35)
            elR = P3(0.36, 0.3, -0.2); wrR = P3(0.34, 0, -0.3); elL = P3(-0.36, 0.32, 0.2); wrL = P3(-0.3, 0.1, 0.4)
        case .slouch:
            chest = P3(0, 0.5, 0.18); neck = P3(0, 0.62, 0.34); head = P3(0, 0.72, 0.46)
            shL = P3(-0.28, 0.58, 0.2); shR = P3(0.28, 0.58, 0.2); elL = P3(-0.3, 0.25, 0.3); elR = P3(0.3, 0.25, 0.3); wrL = P3(-0.2, 0.0, 0.42); wrR = P3(0.2, 0, 0.42)
        case .think: elR = P3(0.34, 0.3, 0.15); wrR = P3(0.12, 0.72, 0.22); head = P3(0.06, 0.9, 0)
        case .bow:
            chest = P3(0, 0.42, 0.42); neck = P3(0, 0.44, 0.62); head = P3(0, 0.48, 0.78)
            shL = P3(-0.3, 0.5, 0.45); shR = P3(0.3, 0.5, 0.45); elL = P3(-0.3, 0.15, 0.55); elR = P3(0.3, 0.15, 0.55); wrL = P3(-0.25, -0.15, 0.55); wrR = P3(0.25, -0.15, 0.55)
        case .point: elR = P3(0.34, 0.52, 0.32); wrR = P3(0.3, 0.6, 0.78)
        case .tpose: elL = P3(-0.62, 0.64, 0); elR = P3(0.62, 0.64, 0); wrL = P3(-0.95, 0.64, 0); wrR = P3(0.95, 0.64, 0)
        }
        var out: [P3] = []
        let k = max(1.0, Double(n) / 236)                                    // more dots on a bigger canvas: every part scales
        func capsule(_ a: P3, _ b: P3, _ r: Double, _ count0: Int) {
            let count = Int(Double(count0) * k)
            let d = b - a
            let len = simd_length(d)
            guard len > 1e-6 else { return }
            let axis = d / len
            var u = simd_cross(axis, P3(0, 0, 1))
            if simd_length(u) < 0.1 { u = simd_cross(axis, P3(1, 0, 0)) }
            u = simd_normalize(u)
            let v = simd_cross(axis, u)
            for k in 0..<count {
                let f = Double(k) / Double(max(1, count - 1)), ang = Double(k) * golden
                out.append(a + d * f + (u * cos(ang) + v * sin(ang)) * r)
            }
        }
        out += fibonacci(Int(26 * k), r: 0.17).map { $0 + head }
        capsule(pelvis, chest, 0.21, 34); capsule(chest, neck, 0.16, 12); capsule(shL, shR, 0.06, 8)
        capsule(hipL, kneeL, 0.11, 20); capsule(kneeL, ankL, 0.09, 18); capsule(hipR, kneeR, 0.11, 20); capsule(kneeR, ankR, 0.09, 18)
        capsule(shL, elL, 0.08, 14); capsule(elL, wrL, 0.07, 14); capsule(shR, elR, 0.08, 14); capsule(elR, wrR, 0.07, 14)
        capsule(ankL, ankL + P3(0, -0.06, 0.16), 0.06, 6); capsule(ankR, ankR + P3(0, -0.06, 0.16), 0.06, 6)
        if out.count < n { out += fibonacci(n - out.count, r: 0.2, seedOffset: 2.1).map { P3($0.x, $0.y * 0.5, $0.z) + P3(0, 0.3, 0) } }
        return Array(out.prefix(n))
    }

    // MARK: pixel art → points

    /// Claude Code's mascot: a wide blocky body, two eye holes, arm stubs, four legs. Rows top to bottom.
    static let mascotGrid = [
        "..XXXXXXXXXX..",
        "..XXXXXXXXXX..",
        "..XX..XX..XX..",
        "..XXXXXXXXXX..",
        "XXXXXXXXXXXXXX",
        "XXXXXXXXXXXXXX",
        "..XXXXXXXXXX..",
        "..XXXXXXXXXX..",
        "..XX.XX.XX.XX.",
        "..XX.XX.XX.XX.",
    ]
    /// `n` dots over the filled cells of a pixel grid (one per cell, then extras nudged off-centre), fitted to ±1.
    static func pixelPoints(_ grid: [String], n: Int) -> [P3] {
        var cells: [(Double, Double)] = []
        let h = grid.count, w = grid.map(\.count).max() ?? 1
        for (r, row) in grid.enumerated() { for (c, ch) in row.enumerated() where ch == "X" { cells.append((Double(c) + 0.5, Double(h - 1 - r) + 0.5)) } }
        guard !cells.isEmpty else { return [] }
        let half = Double(max(w, h)) / 2, cx = Double(w) / 2, cy = Double(h) / 2
        let rnd = rng(29)
        return (0..<n).map { i in
            let (x, y) = cells[i % cells.count]
            let extra = i / cells.count
            let jx = extra == 0 ? 0 : (rnd() - 0.5) * 0.7, jy = extra == 0 ? 0 : (rnd() - 0.5) * 0.7
            return P3((x + jx - cx) / half, (y + jy - cy) / half, 0)
        }
    }

    // MARK: path → points

    /// Even samples along a path (curves flattened), centred and scaled so the longest side spans one unit either way.
    static func sample(_ path: CGPath, n: Int) -> [P3] {
        var segs: [(CGPoint, CGPoint)] = []
        var cur = CGPoint.zero, start = CGPoint.zero
        path.applyWithBlock { el in
            let e = el.pointee
            switch e.type {
            case .moveToPoint: cur = e.points[0]; start = cur
            case .addLineToPoint: segs.append((cur, e.points[0])); cur = e.points[0]
            case .addQuadCurveToPoint:
                let c = e.points[0], p = e.points[1]; var prev = cur
                for k in 1...10 {
                    let t = CGFloat(k) / 10, mt = 1 - t
                    let q = CGPoint(x: mt * mt * cur.x + 2 * mt * t * c.x + t * t * p.x, y: mt * mt * cur.y + 2 * mt * t * c.y + t * t * p.y)
                    segs.append((prev, q)); prev = q
                }
                cur = p
            case .addCurveToPoint:
                let c1 = e.points[0], c2 = e.points[1], p = e.points[2]; var prev = cur
                for k in 1...12 {
                    let t = CGFloat(k) / 12, mt = 1 - t
                    let q = CGPoint(x: mt * mt * mt * cur.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * p.x,
                                    y: mt * mt * mt * cur.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * p.y)
                    segs.append((prev, q)); prev = q
                }
                cur = p
            case .closeSubpath:
                if cur != start { segs.append((cur, start)) }
                cur = start
            @unknown default: break
            }
        }
        guard !segs.isEmpty else { return fibonacci(n) }
        let lens = segs.map { hypot($0.1.x - $0.0.x, $0.1.y - $0.0.y) }
        let total = lens.reduce(0, +)
        var pts: [CGPoint] = []
        var si = 0, acc: CGFloat = 0
        for k in 0..<n {
            let s = CGFloat(Double(k) + 0.5) / CGFloat(n) * total
            while si < segs.count - 1 && acc + lens[si] < s { acc += lens[si]; si += 1 }
            let f = lens[si] > 0 ? (s - acc) / lens[si] : 0
            let (a, b) = segs[si]
            pts.append(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
        }
        let box = path.boundingBoxOfPath
        let half = max(box.width, box.height) / 2
        let k = half > 0 ? 1 / Double(half) : 1
        return pts.map { P3(Double($0.x - box.midX) * k, Double($0.y - box.midY) * k, 0) }
    }

    /// Outline of `s` in the heavy rounded system face (y up).
    /// Text outlines. "\n" starts a new line (lines are centred, tight leading), which is how a formula stays legible
    /// with ~200 dots: two short lines read, one long line smears.
    static func textPath(_ s: String) -> CGPath {
        let lines = s.components(separatedBy: "\n")
        guard lines.count > 1 else { return linePath(s) }
        let w = textWeight(s)
        let paths = lines.map { linePath($0, weight: w) }
        let widths = paths.map { $0.boundingBoxOfPath.width }
        let out = CGMutablePath()
        let leading = 108.0, top = Double(lines.count - 1) * leading / 2
        for (i, lp) in paths.enumerated() {
            let box = lp.boundingBoxOfPath
            out.addPath(lp, transform: CGAffineTransform(translationX: -box.minX - widths[i] / 2, y: top - Double(i) * leading))
        }
        return out
    }
    /// Short words are set black and read as filled letters; longer lines thin out so the two contours of each letter merge
    /// into one dotted stroke (a black "9+16" is a blob at ~30 dots per glyph, a semibold one is digits).
    static func textWeight(_ s: String) -> NSFont.Weight {
        let n = s.components(separatedBy: "\n").map { $0.filter { !$0.isWhitespace }.count }.max() ?? 0
        return n <= 3 ? .black : n <= 5 ? .semibold : .regular
    }
    static func linePath(_ s: String, weight: NSFont.Weight? = nil) -> CGPath {
        let base = NSFont.systemFont(ofSize: 100, weight: weight ?? textWeight(s))
        let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 100) ?? base
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font]))
        let path = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count), positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let runFont = (attrs[kCTFontAttributeName] as? NSFont) ?? font
            for i in 0..<count {
                if let g = CTFontCreatePathForGlyph(runFont as CTFont, glyphs[i], nil) {
                    path.addPath(g, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
                }
            }
        }
        return path
    }

    /// Pictograms drawn in a 100×100 box, y up. Only the strokes matter: points are sampled along them.
    static func glyphPath(_ g: HoloGlyph) -> CGPath {
        let p = CGMutablePath()
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        func line(_ pts: [(Double, Double)]) { p.move(to: pt(pts[0].0, pts[0].1)); for q in pts.dropFirst() { p.addLine(to: pt(q.0, q.1)) } }
        func circle(_ cx: Double, _ cy: Double, _ r: Double) { p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)) }
        func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) { p.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry)) }
        func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) { p.addRect(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)) }
        /// Arc from a0 to a1 degrees, angle increasing (counter-clockwise with y up).
        func arc(_ cx: Double, _ cy: Double, _ r: Double, _ a0: Double, _ a1: Double) {
            p.move(to: pt(cx + r * cos(a0 * .pi / 180), cy + r * sin(a0 * .pi / 180)))
            p.addArc(center: pt(cx, cy), radius: r, startAngle: a0 * .pi / 180, endAngle: a1 * .pi / 180, clockwise: false)
        }
        switch g {
        case .bulb, .bulbLit:
            circle(50, 66, 24)
            line([(38, 45), (40, 30), (60, 30), (62, 45)])
            line([(40, 24), (60, 24)]); line([(43, 17), (57, 17)])
            line([(42, 50), (46, 60), (50, 52), (54, 60), (58, 50)])                          // filament
            if g == .bulbLit {
                for k in 0...8 {
                    let a = Double(k) / 8 * .pi                                                // rays over the top half
                    line([(50 + 32 * cos(a), 66 + 32 * sin(a)), (50 + 46 * cos(a), 66 + 46 * sin(a))])
                }
            }
        case .check:
            line([(18, 50), (40, 26), (84, 74)])
        case .drop:
            p.move(to: pt(50, 96))
            p.addCurve(to: pt(76, 40), control1: pt(58, 78), control2: pt(80, 60))
            p.addArc(center: pt(50, 40), radius: 26, startAngle: 0, endAngle: .pi, clockwise: true)
            p.addCurve(to: pt(50, 96), control1: pt(20, 60), control2: pt(42, 78))
        case .bell:
            p.move(to: pt(26, 32))
            p.addCurve(to: pt(50, 88), control1: pt(28, 62), control2: pt(34, 88))
            p.addCurve(to: pt(74, 32), control1: pt(66, 88), control2: pt(72, 62))
            line([(20, 32), (80, 32)]); circle(50, 22, 6); circle(50, 92, 3)
        case .hourglass:
            line([(26, 92), (74, 92)]); line([(26, 8), (74, 8)])
            line([(30, 90), (46, 50), (30, 10)]); line([(70, 90), (54, 50), (70, 10)])
            line([(38, 84), (62, 84)]); line([(42, 76), (58, 76)])                              // sand above…
            line([(40, 14), (60, 14)]); line([(46, 20), (54, 20)])                              // …and below
        case .brain:
            ellipse(36, 56, 21, 25); ellipse(64, 56, 21, 25)
            line([(50, 31), (50, 16)])
            for (x0, y0) in [(24.0, 66.0), (26.0, 50.0), (60.0, 70.0), (58.0, 46.0)] {
                p.move(to: pt(x0, y0)); p.addQuadCurve(to: pt(x0 + 14, y0), control: pt(x0 + 7, y0 + 9))   // folds
            }
        case .smile:
            circle(50, 50, 36); circle(37, 60, 4); circle(63, 60, 4)
            arc(50, 50, 22, 210, 330)
        case .newspaper:
            rect(16, 24, 84, 76)
            line([(24, 66), (58, 66)]); line([(24, 58), (58, 58)])                              // headline
            rect(64, 56, 78, 68)                                                               // photo
            line([(24, 48), (76, 48)]); line([(24, 40), (76, 40)]); line([(24, 32), (60, 32)])
        case .arrowUp:
            line([(50, 12), (50, 88)]); line([(24, 62), (50, 88), (76, 62)])
        case .arrowDown:
            line([(50, 88), (50, 12)]); line([(24, 38), (50, 12), (76, 38)])
        case .heart:
            p.move(to: pt(12, 66))
            p.addArc(center: pt(31, 66), radius: 19, startAngle: .pi, endAngle: 0, clockwise: true)
            p.addArc(center: pt(69, 66), radius: 19, startAngle: .pi, endAngle: 0, clockwise: true)
            p.addCurve(to: pt(50, 18), control1: pt(88, 46), control2: pt(60, 34))
            p.addCurve(to: pt(12, 66), control1: pt(40, 34), control2: pt(12, 46))
        case .branch:
            circle(30, 78, 7); circle(30, 22, 7); circle(70, 50, 7)
            line([(30, 71), (30, 29)])
            p.move(to: pt(30, 71)); p.addQuadCurve(to: pt(63, 52), control: pt(30, 50))
        case .warning:
            line([(50, 90), (10, 16), (90, 16), (50, 90)])
            line([(50, 68), (50, 40)]); circle(50, 30, 3)
        case .terminal:
            rect(12, 26, 88, 74)
            line([(24, 60), (36, 50), (24, 40)]); line([(42, 40), (58, 40)])
        case .coffee:
            rect(28, 28, 66, 68)
            arc(66, 48, 12, -80, 80)                                                           // handle
            for x in [38.0, 50.0, 62.0] { p.move(to: pt(x, 74)); p.addQuadCurve(to: pt(x, 92), control: pt(x + 8, 83)) }   // steam
        case .lock:
            rect(28, 16, 72, 54)
            arc(50, 54, 16, 0, 180)                                                            // shackle
            circle(50, 36, 5); line([(50, 31), (50, 24)])
        case .eye:
            p.move(to: pt(12, 50)); p.addQuadCurve(to: pt(88, 50), control: pt(50, 86)); p.addQuadCurve(to: pt(12, 50), control: pt(50, 14))
            circle(50, 50, 13); circle(50, 50, 5)
        case .star:
            var pts: [(Double, Double)] = []
            for i in 0..<10 {
                let a = Double(i) / 10 * 2 * .pi + .pi / 2, r = i % 2 == 0 ? 40.0 : 17.0
                pts.append((50 + r * cos(a), 50 + r * sin(a)))
            }
            pts.append(pts[0]); line(pts)
        // ---- reactions
        case .glass:
            line([(30, 88), (36, 12), (64, 12), (70, 88), (30, 88)])
        case .glassFull:
            line([(30, 88), (36, 12), (64, 12), (70, 88), (30, 88)])
            line([(37, 62), (63, 62)]); line([(38, 50), (62, 50)]); line([(39, 38), (61, 38)]); line([(40, 26), (60, 26)])
        case .spineBent:
            p.move(to: pt(50, 10)); p.addCurve(to: pt(50, 90), control1: pt(86, 36), control2: pt(14, 64))
            for (x, y) in [(60.0, 22.0), (65.0, 36.0), (50.0, 50.0), (35.0, 64.0), (40.0, 78.0)] { line([(x - 6, y), (x + 6, y)]) }
        case .spineStraight:
            line([(50, 10), (50, 90)])
            for y in [22.0, 36.0, 50.0, 64.0, 78.0] { line([(44, y), (56, y)]) }
        case .chair:
            rect(24, 46, 76, 54); rect(24, 54, 32, 92)
            line([(30, 46), (30, 10)]); line([(70, 46), (70, 10)])
        case .footsteps:
            for (cx, cy) in [(36.0, 40.0), (64.0, 66.0)] {
                ellipse(cx, cy, 8, 13)
                for dx in [-6.0, 0.0, 6.0] { circle(cx + dx, cy + 19, 2.6) }
            }
        case .note:
            line([(22, 10), (22, 90), (62, 90), (78, 74), (78, 10), (22, 10)]); line([(62, 90), (62, 74), (78, 74)])
            line([(32, 64), (68, 64)]); line([(32, 52), (68, 52)]); line([(32, 40), (68, 40)]); line([(32, 28), (54, 28)])
        case .pencil:
            line([(24, 30), (70, 76), (80, 66), (34, 20), (24, 30)]); line([(24, 30), (14, 14), (34, 20)]); line([(64, 82), (86, 60)])
        case .hand:
            rect(30, 14, 70, 56)
            for (x0, x1, top) in [(30.0, 38.0, 86.0), (41.0, 49.0, 94.0), (52.0, 60.0, 92.0), (63.0, 71.0, 84.0)] { rect(x0, 56, x1, top) }
            line([(30, 30), (16, 44), (22, 52), (30, 46)])
        case .lockOpen:
            rect(28, 16, 72, 54)
            p.move(to: pt(56, 54)); p.addArc(center: pt(40, 60), radius: 16, startAngle: -0.35, endAngle: .pi, clockwise: false)
            circle(50, 36, 5); line([(50, 31), (50, 24)])
        case .eyeClosed:
            p.move(to: pt(12, 50)); p.addQuadCurve(to: pt(88, 50), control: pt(50, 14))
            for (x, y) in [(28.0, 34.0), (50.0, 30.0), (72.0, 34.0)] { line([(x, y), (x, y - 12)]) }
        case .sun:
            circle(50, 50, 22)
            for k in 0..<8 { let a = Double(k) / 8 * 2 * .pi; line([(50 + 30 * cos(a), 50 + 30 * sin(a)), (50 + 44 * cos(a), 50 + 44 * sin(a))]) }
        case .crossArrows:
            line([(16, 16), (84, 84)]); line([(70, 84), (84, 84), (84, 70)])
            line([(84, 16), (16, 84)]); line([(30, 84), (16, 84), (16, 70)])
        case .listPlus:
            for (k, y) in [80.0, 60.0, 40.0, 20.0].enumerated() {
                rect(14, y - 5, 24, y + 5); line([(32, y), (k == 3 ? 66 : 78, y)])
                if k < 2 { line([(17, y), (20, y - 3), (23, y + 4)]) }
            }
            line([(80, 14), (80, 26)]); line([(74, 20), (86, 20)])
        case .clipboard:
            rect(20, 10, 80, 86); rect(38, 80, 62, 94)
            line([(30, 66), (70, 66)]); line([(30, 52), (70, 52)]); line([(30, 38), (70, 38)])
        case .calendar:
            rect(16, 14, 84, 80); line([(16, 66), (84, 66)])
            line([(30, 80), (30, 90)]); line([(70, 80), (70, 90)])
            for x in [33.0, 50.0, 67.0] { line([(x, 14), (x, 66)]) }
            line([(16, 40), (84, 40)])
        // ---- movie lines
        case .helmet:
            line([(30, 20), (26, 55), (32, 80), (50, 92), (68, 80), (74, 55), (70, 20), (50, 12), (30, 20)])
            line([(30, 68), (70, 68)])
            line([(34, 61), (46, 59)]); line([(34, 57), (46, 55)]); line([(54, 59), (66, 61)]); line([(54, 55), (66, 57)])
            line([(42, 32), (58, 32)])
        case .reactor:
            circle(50, 50, 24); line([(50, 70), (68, 40), (32, 40), (50, 70)]); circle(50, 50, 8)
        case .web:
            for k in 0..<8 { let a = Double(k) / 8 * 2 * .pi; line([(50, 50), (50 + 44 * cos(a), 50 + 44 * sin(a))]) }
            for r in [12.0, 24.0, 36.0] { circle(50, 50, r) }
        case .balance:
            line([(50, 20), (50, 80)]); line([(30, 20), (70, 20)]); line([(18, 78), (82, 78)])
            line([(10, 58), (18, 78), (26, 58), (10, 58)]); line([(74, 58), (82, 78), (90, 58), (74, 58)])
        case .balanceTilted:
            line([(50, 20), (50, 80)]); line([(30, 20), (70, 20)]); line([(18, 88), (82, 68)])
            line([(10, 68), (18, 88), (26, 68), (10, 68)]); line([(74, 48), (82, 68), (90, 48), (74, 48)])
        case .infinity:
            var pts: [(Double, Double)] = []
            for i in 0...96 {
                let t = Double(i) / 96 * 2 * .pi, d = 1 + sin(t) * sin(t)
                pts.append((50 + 44 * cos(t) / d, 50 + 44 * sin(t) * cos(t) / d))
            }
            line(pts)
        case .fist:
            rect(24, 30, 78, 66)
            for x in [31.0, 45.0, 59.0, 73.0] { arc(x, 66, 7, 0, 180) }
            line([(24, 46), (14, 56), (18, 64), (24, 62)])
        case .tree:
            line([(46, 10), (46, 46)]); line([(54, 10), (54, 46)]); line([(36, 10), (64, 10)])
            circle(50, 70, 24); circle(32, 58, 14); circle(68, 58, 14)
        case .king:
            line([(30, 10), (70, 10)]); line([(36, 12), (30, 40), (42, 60), (58, 60), (70, 40), (64, 12), (36, 12)])
            circle(50, 70, 8); line([(50, 80), (50, 94)]); line([(43, 87), (57, 87)])
        case .lens:
            circle(50, 50, 40); circle(50, 50, 28); circle(50, 50, 14); circle(50, 50, 4)
        case .gear:
            var pts: [(Double, Double)] = []
            for k in 0..<32 {
                let a = Double(k) / 32 * 2 * .pi, r = (k / 2) % 2 == 0 ? 42.0 : 32.0
                pts.append((50 + r * cos(a), 50 + r * sin(a)))
            }
            pts.append(pts[0]); line(pts); circle(50, 50, 16)
        case .spoon:
            ellipse(50, 72, 16, 20); line([(46, 52), (44, 8)]); line([(54, 52), (56, 8)]); line([(44, 8), (56, 8)])
        case .spoonBent:
            ellipse(50, 74, 16, 18)
            p.move(to: pt(46, 56)); p.addQuadCurve(to: pt(30, 18), control: pt(50, 30))
            p.move(to: pt(54, 56)); p.addQuadCurve(to: pt(38, 12), control: pt(58, 30))
            line([(30, 18), (38, 12)])
        case .discRing:
            circle(50, 50, 40); circle(50, 50, 30)
            for k in 0..<4 { let a = Double(k) / 4 * 2 * .pi + .pi / 4; line([(50 + 30 * cos(a), 50 + 30 * sin(a)), (50 + 40 * cos(a), 50 + 40 * sin(a))]) }
        case .saberOff:
            rect(44, 10, 56, 42); line([(44, 20), (56, 20)]); line([(44, 28), (56, 28)]); line([(40, 42), (60, 42)])
        case .saberOn:
            rect(44, 10, 56, 42); line([(44, 20), (56, 20)]); line([(44, 28), (56, 28)]); line([(40, 42), (60, 42)])
            rect(46, 42, 54, 96); line([(50, 44), (50, 94)])
        case .rocket:
            line([(50, 96), (36, 70), (36, 28), (64, 28), (64, 70), (50, 96)])
            line([(36, 40), (24, 20), (36, 26)]); line([(64, 40), (76, 20), (64, 26)])
            circle(50, 60, 7); line([(42, 28), (50, 8), (58, 28)])
        case .bolt:
            line([(56, 94), (38, 52), (52, 52), (44, 6), (64, 50), (50, 50), (56, 94)])
        case .phone:
            p.move(to: pt(18, 80)); p.addQuadCurve(to: pt(80, 18), control: pt(18, 18))
            p.move(to: pt(30, 80)); p.addQuadCurve(to: pt(80, 30), control: pt(30, 30))
            circle(24, 80, 8); circle(80, 24, 8)
        case .house:
            rect(22, 12, 78, 58); line([(14, 58), (50, 92), (86, 58)]); rect(42, 12, 58, 38); rect(26, 36, 38, 48)
        case .magnifier:
            circle(42, 58, 26); line([(60, 40), (90, 10)]); line([(56, 36), (86, 6)]); line([(86, 6), (90, 10)])
        case .crown:
            rect(20, 20, 80, 34); line([(20, 34), (20, 72), (35, 50), (50, 80), (65, 50), (80, 72), (80, 34)])
        case .staff:
            line([(50, 6), (50, 78)]); circle(50, 86, 8)
            for k in 0..<6 { let a = Double(k) / 6 * 2 * .pi; line([(50 + 12 * cos(a), 86 + 12 * sin(a)), (50 + 18 * cos(a), 86 + 18 * sin(a))]) }
        case .fish:
            ellipse(46, 50, 28, 16); line([(74, 50), (92, 66), (92, 34), (74, 50)]); circle(30, 54, 3); line([(46, 66), (56, 78), (60, 62)])
        case .medical:
            circle(50, 50, 40); rect(42, 24, 58, 76); rect(24, 42, 76, 58)
        case .hammer:
            // Mjölnir: a squared head with bevelled ends and the raised plate on its face, a short leather-wrapped handle,
            // the pommel, and the strap loop hanging under it
            rect(16, 56, 84, 92); rect(25, 63, 75, 85); line([(20, 56), (20, 92)]); line([(80, 56), (80, 92)])
            rect(45, 24, 55, 56)
            for y in stride(from: 28.0, through: 52.0, by: 6) { line([(45, y), (55, y + 3)]) }
            rect(41, 17, 59, 24)
            circle(50, 9, 6); line([(50, 17), (50, 15)])
        case .shield:
            circle(50, 50, 40); circle(50, 50, 30); circle(50, 50, 19)
            var pts: [(Double, Double)] = []
            for i in 0..<10 { let a = Double(i) / 10 * 2 * .pi + .pi / 2, r = i % 2 == 0 ? 14.0 : 6.0; pts.append((50 + r * cos(a), 50 + r * sin(a))) }
            pts.append(pts[0]); line(pts)
        case .claws:
            rect(30, 8, 70, 32); line([(38, 32), (30, 92)]); line([(50, 32), (50, 96)]); line([(62, 32), (70, 92)])
            line([(34, 30), (30, 92)]); line([(66, 30), (70, 92)])
        case .gauntlet:
            rect(30, 14, 70, 56)
            for (x0, x1, top) in [(30.0, 38.0, 86.0), (41.0, 49.0, 94.0), (52.0, 60.0, 92.0), (63.0, 71.0, 84.0)] { rect(x0, 56, x1, top) }
            line([(30, 30), (16, 44), (22, 52), (30, 46)])
            for (x, y) in [(34.0, 60.0), (45.0, 62.0), (56.0, 62.0), (67.0, 60.0), (50.0, 36.0), (21.0, 47.0)] { circle(x, y, 3.2) }
        case .stretchFigure:
            circle(50, 86, 8); line([(50, 78), (50, 40)]); line([(30, 94), (50, 72), (70, 94)]); line([(36, 8), (50, 40), (64, 8)])
        case .claude:
            // twelve blunt rays around a small hub, each a slim rounded lozenge
            for k in 0..<12 {
                let a = Double(k) / 12 * 2 * .pi, ca = cos(a), sa = sin(a), nx = -sa, ny = ca
                let r0 = 13.0, r1 = 44.0, w0 = 3.2, w1 = 4.6
                line([(50 + r0 * ca + w0 * nx, 50 + r0 * sa + w0 * ny), (50 + r1 * ca + w1 * nx, 50 + r1 * sa + w1 * ny),
                      (50 + r1 * ca - w1 * nx, 50 + r1 * sa - w1 * ny), (50 + r0 * ca - w0 * nx, 50 + r0 * sa - w0 * ny), (50 + r0 * ca + w0 * nx, 50 + r0 * sa + w0 * ny)])
            }
            circle(50, 50, 9)
        case .list:
            for (k, y) in [72.0, 50.0, 28.0].enumerated() {
                rect(18, y - 5, 28, y + 5); line([(36, y), (82, y)])
                if k == 0 { line([(21, y), (24, y - 3), (27, y + 4)]) }                          // first one ticked
            }
        }
        return p
    }

    static func barsPath(_ hs: [Int]) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 10, y: 14)); p.addLine(to: CGPoint(x: 90, y: 14))
        let n = max(1, hs.count), w = 64.0 / Double(n)
        for (i, h) in hs.enumerated() {
            p.addRect(CGRect(x: 18 + Double(i) * w + 2, y: 14, width: w - 6, height: max(4, Double(max(0, min(100, h))) * 0.72)))
        }
        return p
    }

    static func clockPath(_ h: Int, _ m: Int) -> CGPath {
        let p = CGMutablePath(), c = CGPoint(x: 50, y: 50)
        p.addEllipse(in: CGRect(x: 14, y: 14, width: 72, height: 72))
        for k in 0..<12 {
            let a = Double(k) / 12 * 2 * .pi, r0 = k % 3 == 0 ? 29.0 : 32.5
            p.move(to: CGPoint(x: 50 + r0 * sin(a), y: 50 + r0 * cos(a))); p.addLine(to: CGPoint(x: 50 + 35 * sin(a), y: 50 + 35 * cos(a)))
        }
        let am = Double(m % 60) / 60 * 2 * .pi, ah = (Double(h % 12) + Double(m % 60) / 60) / 12 * 2 * .pi
        p.move(to: c); p.addLine(to: CGPoint(x: 50 + 19 * sin(ah), y: 50 + 19 * cos(ah)))
        p.move(to: c); p.addLine(to: CGPoint(x: 50 + 28 * sin(am), y: 50 + 28 * cos(am)))
        p.addEllipse(in: CGRect(x: 47.5, y: 47.5, width: 5, height: 5))
        return p
    }
}

/// A drawing handed to MORGAN: points in units (the resting sphere has radius 1, y up, z toward the viewer), already
/// centred and fitted. Identity is the id, so the shape cache and beat comparisons stay cheap.
struct HoloPointSet: Hashable {
    let id: String
    let pts: [P3]
    let flat: Bool
    static func == (a: HoloPointSet, b: HoloPointSet) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
    /// Exactly `n` points. A flat drawing is an outline: its points are joined in order (closed when the last one
    /// returns to the first) and the dots are spaced evenly along that path, so a sparse outline still reads as a line
    /// and a dense one thins out. A 3D set just cycles its points.
    func resampled(_ n: Int) -> [P3] {
        guard !pts.isEmpty else { return [] }
        guard flat, pts.count >= 2, n > pts.count else { return (0..<n).map { pts[($0 * pts.count) / n] } }
        var segs: [(P3, P3, Double)] = []
        for i in 1..<pts.count { let d = simd_length(pts[i] - pts[i - 1]); if d > 1e-9 { segs.append((pts[i - 1], pts[i], d)) } }
        if simd_length(pts[0] - pts[pts.count - 1]) > 0.08 { segs.append((pts[pts.count - 1], pts[0], simd_length(pts[0] - pts[pts.count - 1]))) }   // close it
        let total = segs.reduce(0) { $0 + $1.2 }
        guard total > 1e-9 else { return (0..<n).map { pts[($0 * pts.count) / n] } }
        var out: [P3] = []; out.reserveCapacity(n)
        var si = 0, acc = 0.0
        for k in 0..<n {
            let target = total * Double(k) / Double(n)
            while si < segs.count - 1 && acc + segs[si].2 < target { acc += segs[si].2; si += 1 }
            let (a, b, len) = segs[si]
            out.append(a + (b - a) * min(1, max(0, (target - acc) / len)))
        }
        return out
    }
}
