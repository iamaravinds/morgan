import Foundation

/// One keyframe of a trick. 8 ticks = 1 second.
/// Coordinates: `overlay` / `fixed` are COARSE (20×24 sprite / 44×36 canvas, each cell → 4×4 block);
/// `fineOverlay` / `fineUnderlay` are FINE sprite-relative (80×96); `fixedFine` is FINE canvas (176×144).
struct TrickStep {
    var pose: Pose = .idle
    var dx = 0
    var dy = 0
    var flipH = false
    var flipV = false
    var hang = false
    var overlay: [Pixel] = []
    var fixed: [Pixel] = []
    var fineOverlay: [Pixel] = []
    var fineUnderlay: [Pixel] = []
    var fixedFine: [Pixel] = []
    var rotate: Double = 0
    var pivot: (Double, Double)? = nil
    var closeup = false
    var bust = false
    var ticks = 2
    var caption: String? = nil
    var sound: String? = nil
}

struct Trick: Identifiable {
    let id: String
    let name: String
    let characterID: String?       // nil = any character
    let keywords: [String]
    let steps: [TrickStep]

    var totalTicks: Int { steps.reduce(0) { $0 + $1.ticks } }

    func step(at t: Int) -> (TrickStep, Bool)? {
        var acc = 0
        for s in steps {
            if t < acc + s.ticks { return (s, t == acc) }
            acc += s.ticks
        }
        return nil
    }

    func frame(at t: Int, for c: PetCharacter) -> SpriteFrame? {
        guard let (s, _) = step(at: t) else { return nil }
        return SpriteBuilder.compose(SpriteBuilder.sprite(s.pose, for: c, extra: false), dx: s.dx, dy: s.dy, flipH: s.flipH, flipV: s.flipV,
                                     hang: s.hang, overlay: s.overlay, fixed: s.fixed, fineOverlay: s.fineOverlay,
                                     fineUnderlay: s.fineUnderlay, fixedFine: s.fixedFine, rotate: s.rotate, pivot: s.pivot, closeup: s.closeup, bust: s.bust)
    }
}

// MARK: - Coarse pixel helpers (kept for canvas-level effects)

enum Px {
    static func line(_ r0: Int, _ c0: Int, _ r1: Int, _ c1: Int, _ ch: Character) -> [Pixel] {
        var out: [Pixel] = []
        let dr = abs(r1 - r0), dc = abs(c1 - c0)
        let sr = r0 < r1 ? 1 : -1, sc = c0 < c1 ? 1 : -1
        var err = dc - dr
        var r = r0, c = c0
        while true {
            out.append((r, c, ch))
            if r == r1 && c == c1 { break }
            let e2 = 2 * err
            if e2 > -dr { err -= dr; c += sc }
            if e2 < dc { err += dc; r += sr }
        }
        return out
    }
    static func h(_ r: Int, _ c0: Int, _ c1: Int, _ ch: Character) -> [Pixel] { (min(c0, c1)...max(c0, c1)).map { (r, $0, ch) } }
    static func v(_ c: Int, _ r0: Int, _ r1: Int, _ ch: Character) -> [Pixel] { (min(r0, r1)...max(r0, r1)).map { ($0, c, ch) } }
    static func mirror(_ px: [Pixel]) -> [Pixel] { px.map { ($0.0, SpriteConst.width - 1 - $0.1, $0.2) } }

    /// Music note glyph with its head at (r, c) — coarse canvas.
    static func note(_ r: Int, _ c: Int) -> [Pixel] { [(r, c, "n"), (r, c + 1, "n"), (r - 1, c + 1, "n"), (r - 2, c + 1, "n"), (r - 3, c + 1, "n"), (r - 3, c + 2, "n")] }

    /// Ground dust around the feet, expanding with `stage` 0...3 (coarse canvas).
    static func dust(_ stage: Int) -> [Pixel] {
        let feetL = SpriteConst.spriteX + 5, feetR = SpriteConst.spriteX + 15
        let ground = SpriteConst.spriteY + SpriteConst.height - 1
        var out: [Pixel] = []
        for i in 0...stage {
            let spread = 1 + i * 2
            out += [(ground - i, feetL - spread, i % 2 == 0 ? "d" : "y"), (ground - i, feetR + spread, i % 2 == 0 ? "d" : "y")]
            out += [(ground, feetL - spread - 1, "d"), (ground, feetR + spread + 1, "d")]
        }
        return out
    }

    /// Spider web thread from the raised hand to the canvas top-right corner. `fraction` 0...1.
    static func web(dy: Int, fraction: Double) -> [Pixel] {
        let a = Characters.get("parker").anchors.fistUp
        let hand = (a.0 / SpriteConst.f, a.1 / SpriteConst.f)
        let corner = (0 - SpriteConst.spriteY - dy, SpriteConst.canvasWidth - 1 - SpriteConst.spriteX)
        let full = line(hand.0, hand.1, corner.0, corner.1, "w")
        let n = max(1, Int(Double(full.count) * fraction))
        return Array(full.prefix(n))
    }

    /// Thread from the canvas top to a hanging sprite's boots (coarse canvas).
    static func hangThread() -> [Pixel] {
        let c = SpriteConst.spriteX + SpriteConst.width / 2
        return [(0, c, "w"), (1, c, "w")]
    }
}

// MARK: - Fine (smooth) effects. Sprite-relative unless noted.

/// Hero anchor (sprite coords) → canvas coords for a hero standing at coarse offset (dx, dy).
enum Anchor {
    static func at(_ p: (Int, Int), dx: Int = 0, dy: Int = 0, hang: Bool = false, dr: Double = 0, dc: Double = 0) -> (Double, Double) {
        let f = Double(SpriteConst.f)
        let oy = Double(hang ? SpriteConst.fineHangY : SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        return (oy + f * Double(dy) + Double(p.0) + 0.5 + dr, ox + f * Double(dx) + Double(p.1) + 0.5 + dc)
    }
    /// Same anchor on a horizontally mirrored hero.
    static func flipped(_ p: (Int, Int)) -> (Int, Int) { (p.0, SpriteConst.fineWidth - 1 - p.1) }
}

enum Fx {
    static func disc(_ cy: Double, _ cx: Double, _ r: Double, _ ch: Character) -> [Pixel] {
        var out: [Pixel] = []
        for rr in Int(cy - r - 1)...Int(cy + r + 1) {
            for cc in Int(cx - r - 1)...Int(cx + r + 1) {
                let x = Double(cc) + 0.5 - cx, y = Double(rr) + 0.5 - cy
                if x * x + y * y <= r * r { out.append((rr, cc, ch)) }
            }
        }
        return out
    }
    static func ring(_ cy: Double, _ cx: Double, _ r: Double, _ t: Double, _ ch: Character) -> [Pixel] {
        var out: [Pixel] = []
        let ri = max(0, r - t)
        for rr in Int(cy - r - 1)...Int(cy + r + 1) {
            for cc in Int(cx - r - 1)...Int(cx + r + 1) {
                let x = Double(cc) + 0.5 - cx, y = Double(rr) + 0.5 - cy
                let d = x * x + y * y
                if d <= r * r && d > ri * ri { out.append((rr, cc, ch)) }
            }
        }
        return out
    }
    static func thick(_ y0: Double, _ x0: Double, _ y1: Double, _ x1: Double, _ t: Double, _ ch: Character) -> [Pixel] {
        var out: [Pixel] = []
        let dx = x1 - x0, dy = y1 - y0, len2 = max(1e-6, dx * dx + dy * dy)
        for rr in Int(min(y0, y1) - t)...Int(max(y0, y1) + t + 1) {
            for cc in Int(min(x0, x1) - t)...Int(max(x0, x1) + t + 1) {
                let px = Double(cc) + 0.5, py = Double(rr) + 0.5
                let u = max(0, min(1, ((px - x0) * dx + (py - y0) * dy) / len2))
                let qx = x0 + u * dx, qy = y0 + u * dy
                if (px - qx) * (px - qx) + (py - qy) * (py - qy) <= (t / 2) * (t / 2) { out.append((rr, cc, ch)) }
            }
        }
        return out
    }
    static func mirror(_ px: [Pixel]) -> [Pixel] { px.map { ($0.0, SpriteConst.fineWidth - 1 - $0.1, $0.2) } }
    static func shift(_ px: [Pixel], _ dr: Int, _ dc: Int) -> [Pixel] { px.map { ($0.0 + dr, $0.1 + dc, $0.2) } }
    /// Sprite-relative → canvas coords for a step at (dx, dy).
    static func toCanvas(_ px: [Pixel], dx: Int = 0, dy: Int = 0) -> [Pixel] {
        shift(px, SpriteConst.fineSpriteY + SpriteConst.f * dy, SpriteConst.fineSpriteX + SpriteConst.f * dx)
    }

    /// Energy beam (canvas coords): wavy white core, cyan glow, dotted soft halo, specks, bright bolt head at the far end.
    static func energyBeam(_ y: Double, from x0: Double, to x1: Double, phase: Int, head: Bool = true, thin: Bool = false, warm: Bool = false) -> [Pixel] {
        var out: [Pixel] = []
        let lo = min(x0, x1), hi = max(x0, x1)
        guard hi > lo + 2 else { return out }
        let glow: Character = warm ? "g" : "c", halo: Character = warm ? "f" : "c"
        let coreT = thin ? 0.9 : 1.9, glowT = thin ? 2.4 : 4.8, haloT = thin ? 3.2 : 7.4
        for x in Int(lo)...Int(hi) {
            let wob = 1.6 * sin(Double(x) * 0.21 + Double(phase) * 1.35)
            let cy = y + wob
            for r in Int(cy - haloT - 1)...Int(cy + haloT + 1) {
                let d = abs(Double(r) + 0.5 - cy)
                if d <= coreT { out.append((r, x, "w")) }
                else if d <= glowT { out.append((r, x, glow)) }
                else if d <= haloT, (x + r + phase) % 2 == 0 { out.append((r, x, halo)) }
            }
        }
        var seed = UInt32(truncatingIfNeeded: phase &* 7919 &+ 17)
        func rnd() -> Double { seed = seed &* 1664525 &+ 1013904223; return Double(seed) / Double(UInt32.max) }
        for _ in 0..<14 {
            let x = lo + rnd() * (hi - lo), yy = y + (rnd() - 0.5) * 18
            out.append((Int(yy), Int(x), rnd() > 0.5 ? "w" : glow))
        }
        let muzzle = x0 + (x1 > x0 ? 2 : -2)
        out += ring(y, muzzle, thin ? 5 : 9, 2.2, glow) + disc(y, muzzle, thin ? 3 : 6, "w")
        if head { out += ring(y, x1, 11, 2.6, glow) + disc(y, x1, 7, "w") }
        return out
    }

    /// Energy beam at an angle (degrees, counter-clockwise from +x; 90 = straight up), canvas coords.
    static func beamAngled(_ y: Double, _ x: Double, angle: Double, length: Double, phase: Int, head: Bool = true, thin: Bool = false) -> [Pixel] {
        var out: [Pixel] = []
        let a = angle * .pi / 180
        let ux = cos(a), uy = -sin(a), nx = sin(a), ny = cos(a)
        let coreT = thin ? 0.9 : 1.9, glowT = thin ? 2.4 : 4.8, haloT = thin ? 3.2 : 7.4
        var t = 0.0
        while t <= length {
            let wob = 1.6 * sin(t * 0.21 + Double(phase) * 1.35)
            let cx = x + ux * t, cy = y + uy * t
            var d = -haloT
            while d <= haloT {
                let px = cx + nx * (d + wob), py = cy + ny * (d + wob)
                let ad = abs(d)
                let ch: Character? = ad <= coreT ? "w" : ad <= glowT ? "c" : (Int(t + d + Double(phase)) % 2 == 0 ? "c" : nil)
                if let ch { out.append((Int(py), Int(px), ch)) }
                d += 0.7
            }
            t += 0.7
        }
        out += ring(y, x, thin ? 5 : 9, 2.2, "c") + disc(y, x, thin ? 3 : 6, "w")
        if head { out += ring(y + uy * length, x + ux * length, 11, 2.6, "c") + disc(y + uy * length, x + ux * length, 7, "w") }
        return out
    }

    /// Sustained beam contact: white glare, yellow and orange rings, sparks spraying away from the surface.
    static func glare(_ y: Double, _ x: Double, size: Double, seed: Int, sprayDir: Double) -> [Pixel] {
        var out = disc(y, x, size, "w") + ring(y, x, size * 1.5, 2.6, "g") + ring(y, x, size * 2.1, 1.8, "f").filter { ($0.0 + $0.1) % 2 == 0 }
        var s = UInt32(truncatingIfNeeded: seed &* 2654435761 &+ 99)
        func rnd() -> Double { s = s &* 1664525 &+ 1013904223; return Double(s) / Double(UInt32.max) }
        for k in 0..<18 {
            let ang = (rnd() - 0.5) * 2.4 + (sprayDir < 0 ? .pi : 0)     // fan away from the surface
            let dist = size + rnd() * size * 2.2
            let sy = y + sin(ang) * dist * 0.8, sx = x + cos(ang) * dist
            out += thick(sy, sx, sy + sin(ang) * 3, sx + cos(ang) * 3, 1.5, k % 3 == 0 ? "w" : (k % 3 == 1 ? "g" : "f"))
        }
        return out
    }

    /// Radial cracks on the "glass" (the screen), from an impact point.
    static func cracks(_ y: Double, _ x: Double, seed: Int, length: Double) -> [Pixel] {
        var out: [Pixel] = []
        var s = UInt32(truncatingIfNeeded: seed &* 40503 &+ 7)
        func rnd() -> Double { s = s &* 1664525 &+ 1013904223; return Double(s) / Double(UInt32.max) }
        for k in 0..<9 {
            var ang = Double(k) * 2 * .pi / 9 + (rnd() - 0.5) * 0.4
            var py = y, px = x
            let segs = 4
            for _ in 0..<segs {
                let len = length / Double(segs) * (0.7 + rnd() * 0.6)
                let ny = py + sin(ang) * len, nx = px + cos(ang) * len
                out += thick(py, px, ny, nx, 1.4, "w")
                py = ny; px = nx; ang += (rnd() - 0.5) * 0.7
            }
        }
        out += ring(y, x, 6, 1.6, "w")
        return out
    }

    /// Full-frame white flash falling off from a point.
    static func flash(_ y: Double, _ x: Double, R: Double) -> [Pixel] {
        disc(y, x, R, "w") + ring(y, x, R * 1.25, 3, "w").filter { ($0.0 + $0.1) % 2 == 0 }
    }

    /// Another hero rendered as canvas pixels so two characters can share a frame. Letters are remapped to the
    /// palette-independent effect colours (r red, g gold, c cyan …) so the guest keeps its own colours.
    static func guest(_ hero: PetCharacter, pose: Pose, row: Int, col: Int, flipH: Bool = false, remap: [Character: Character]) -> [Pixel] {
        var g = SpriteBuilder.sprite(pose, for: hero, extra: false)
        if flipH { g = g.map { Array($0.reversed()) } }
        var out: [Pixel] = []
        for (r, line) in g.enumerated() {
            for (c, ch) in line.enumerated() where ch != "." { out.append((row + r, col + c, remap[ch] ?? ch)) }
        }
        return out
    }
    static let starkGuestMap: [Character: Character] = ["p": "r", "Q": "r", "P": "o", "s": "g", "R": "f", "a": "c", "e": "c", "K": "k", "S": "f", "h": "o"]
    static let rogersGuestMap: [Character: Character] = ["p": "b", "Q": "b", "P": "o", "s": "r", "R": "r", "a": "w", "e": "o", "K": "k", "S": "o", "h": "g"]

    /// Rotate a pixel list about a pivot (nearest-neighbour, gap-free via inverse mapping over the bounding box).
    static func rotate(_ px: [Pixel], degrees: Double, pivot: (Double, Double)) -> [Pixel] {
        guard !px.isEmpty, degrees != 0 else { return px }
        var lookup: [Int: Character] = [:]
        var minR = Int.max, maxR = Int.min, minC = Int.max, maxC = Int.min
        for (r, c, ch) in px { lookup[r * 4096 + c] = ch; minR = min(minR, r); maxR = max(maxR, r); minC = min(minC, c); maxC = max(maxC, c) }
        let a = degrees * .pi / 180, ca = cos(a), sa = sin(a)
        let (py, pxv) = pivot
        // destination bbox: rotate corners
        var out: [Pixel] = []
        let corners = [(minR, minC), (minR, maxC), (maxR, minC), (maxR, maxC)].map { (r, c) -> (Double, Double) in
            let y = Double(r) - py, x = Double(c) - pxv
            return (py + x * sa + y * ca, pxv + x * ca - y * sa)
        }
        let r0 = Int(corners.map { $0.0 }.min()!) - 1, r1 = Int(corners.map { $0.0 }.max()!) + 1
        let c0 = Int(corners.map { $0.1 }.min()!) - 1, c1 = Int(corners.map { $0.1 }.max()!) + 1
        for r in r0...r1 {
            for c in c0...c1 {
                let y = Double(r) + 0.5 - py, x = Double(c) + 0.5 - pxv
                let sy = -x * sa + y * ca, sx = x * ca + y * sa
                let sr = Int((py + sy).rounded(.down)), sc = Int((pxv + sx).rounded(.down))
                if let ch = lookup[sr * 4096 + sc] { out.append((r, c, ch)) }
            }
        }
        return out
    }


    /// Converging charge: particles and a contracting ring around the palm (canvas coords).
    static func charge(_ y: Double, _ x: Double, stage: Int) -> [Pixel] {
        let glowR = 2.5 + Double(stage) * 2.0
        var out = disc(y, x, glowR, "c") + disc(y, x, glowR * 0.5, "w")
        let ringR = 18.0 - Double(stage) * 3.5
        for k in 0..<10 {
            let a = Double(k) * .pi / 5 + Double(stage) * 0.6
            out.append((Int(y + sin(a) * ringR), Int(x + cos(a) * ringR), k % 2 == 0 ? "c" : "w"))
            out.append((Int(y + sin(a) * ringR * 0.75), Int(x + cos(a) * ringR * 0.75), "c"))
        }
        if stage >= 3 { out += ring(y, x, glowR + 4, 1.4, "c") }
        return out
    }

    /// Metal target crate (canvas coords), `size` px square, bottom-left at (row, col). Riveted, with a bullseye.
    static func crate(_ row: Int, _ col: Int, size: Int = 30, cracked: Bool = false) -> [Pixel] {
        var out: [Pixel] = []
        let top = row - size
        for r in top...row {
            for c in col...(col + size) {
                let edge = r == top || r == row || c == col || c == col + size
                var ch: Character = edge ? "o" : "d"
                if !edge, (r - top) % 10 == 0 || (c - col) % 10 == 0 { ch = "y" }
                if !edge, (r - top) % 10 == 5, (c - col) % 10 == 5 { ch = "y" }
                out.append((r, c, ch))
            }
        }
        let cy = Double(top) + Double(size) / 2, cx = Double(col) + Double(size) / 2
        out += ring(cy, cx, 9.5, 2.6, "w") + ring(cy, cx, 5.8, 2.4, "r") + disc(cy, cx, 2.6, "w")
        if cracked {
            out += thick(cy, cx, Double(top) + 3, cx - 9, 1.4, "o") + thick(cy, cx, Double(row) - 3, cx + 8, 1.4, "o")
            out += thick(cy, cx, cy - 4, Double(col + size) - 3, 1.4, "o") + thick(cy, cx, cy + 6, Double(col) + 3, 1.4, "o")
            out += disc(cy, cx, 4.5, "w") + ring(cy, cx, 7, 1.5, "g")
        }
        return out
    }

    /// Crate fragments flying apart with gravity, plus smoke. `stage` 1...5. Origin = crate centre (canvas coords).
    static func debris(_ cy: Double, _ cx: Double, stage: Int) -> [Pixel] {
        var out: [Pixel] = []
        let frags: [(vx: Double, vy: Double, w: Int, h: Int, ch: Character)] = [
            (-14, -12, 7, 5, "d"), (-9, -18, 5, 5, "y"), (-4, -22, 6, 4, "d"), (5, -20, 5, 6, "y"), (11, -14, 7, 5, "d"),
            (16, -7, 5, 4, "y"), (-17, -4, 6, 6, "d"), (8, -3, 4, 4, "r"), (-6, -8, 4, 3, "w"), (13, -18, 4, 4, "o"), (-12, -20, 3, 3, "r"),
        ]
        let t = Double(stage)
        let floor = cy + 15
        for f in frags {
            var y = cy + f.vy * t * 0.9 + 4.2 * t * t
            let x = cx + f.vx * t
            if y > floor - Double(f.h) { y = floor - Double(f.h) }
            for r in Int(y)..<(Int(y) + f.h) { for c in Int(x)..<(Int(x) + f.w) { out.append((r, c, f.ch)) } }
        }
        for (k, off) in [(-8.0, 0.0), (6.0, -4.0), (0.0, -10.0)].enumerated() {
            let r = 5 + t * 3.5 + Double(k)
            let sy = cy + off.1 - t * 7, sx = cx + off.0 + Double(k - 1) * t * 2
            let puff = disc(sy, sx, r, "d")
            out += stage >= 4 ? puff.filter { ($0.0 + $0.1) % 2 == 0 } : puff
        }
        if stage <= 2 { out += sparks(cy, cx, seed: 40 + stage, radius: 18 + Double(stage) * 6) }
        return out
    }

    /// A bill/notice on paper (canvas coords), optionally torn into two pieces that fall apart with `stage` 1...3.
    static func paper(_ top: Int, _ left: Int, w: Int = 60, h: Int = 42, stage: Int = 0) -> [Pixel] {
        func sheet(_ t: Int, _ l: Int, cols: ClosedRange<Int>, tornLeft: Bool, tornRight: Bool) -> [Pixel] {
            var out: [Pixel] = []
            for r in 0...h {
                let zig = (r / 3) % 2 == 0 ? 0 : 3
                var lo = cols.lowerBound, hi = cols.upperBound
                if tornLeft { lo += zig }
                if tornRight { hi -= 3 - zig }
                guard lo <= hi else { continue }
                for c in lo...hi {
                    let edge = r == 0 || r == h || c == lo || c == hi
                    var ch: Character = edge ? "o" : "w"
                    if !edge, r >= 10, (r - 10) % 7 < 2, c > 6, c < w - 6 { ch = "d" }          // text lines
                    if !edge, r >= 3, r <= 7, c > 4, c < 22 { ch = "d" }                          // heading
                    out.append((t + r, l + c, ch))
                }
            }
            return out
        }
        var out: [Pixel] = []
        if stage == 0 {
            out += sheet(top, left, cols: 0...w, tornLeft: false, tornRight: false)
            // red DUE stamp
            out += ring(Double(top + h - 12), Double(left + w - 16), 8.5, 1.8, "r") + thick(Double(top + h - 12), Double(left + w - 22), Double(top + h - 12), Double(left + w - 10), 1.8, "r")
        } else {
            let k = stage
            out += sheet(top + 6 * k, left - 8 * k, cols: 0...(w / 2), tornLeft: false, tornRight: true)
            out += sheet(top + 9 * k, left + 9 * k, cols: (w / 2 + 1)...w, tornLeft: true, tornRight: false)
            if k >= 2 {  // confetti
                for (i, (dr, dc)) in [(4, 10), (12, 28), (2, 40), (16, 52), (8, 22)].enumerated() {
                    out += disc(Double(top + dr + k * 5), Double(left + dc + (i % 2 == 0 ? k * 3 : -k * 2)), 2.2, "w")
                }
            }
        }
        return out
    }

    /// Heat wisps rising from a point (cool-down). Canvas coords.
    static func steam(_ y: Double, _ x: Double, phase: Int) -> [Pixel] {
        var out: [Pixel] = []
        for (dx, ph) in [(-5.0, 0.0), (0.0, 1.1), (5.0, 2.2)] {
            var yy = y - 4, xx = x + dx
            for k in 0..<5 {
                let nx = xx + sin(ph + Double(k) * 0.9 + Double(phase) * 0.8) * 2.2
                out += thick(yy, xx, yy - 3, nx, 1.3, k < 3 ? "y" : "d")
                yy -= 3; xx = nx
            }
        }
        return out
    }

    /// Repulsor side beam from the extended hand (hand ends at col 79, centre row 56.5).
    static func beam(length: Int, phase: Int) -> [Pixel] {
        var out: [Pixel] = []
        let cy = 56.5, x0 = 80.0
        for i in 0..<length {
            let x = Int(x0) + i
            let taper = i > length - 12 ? Double(length - i) / 12.0 : 1.0
            let half = 5.0 * taper
            let ripple = ((i + phase * 3) % 8 < 4) ? 0.6 : 0.0
            for rr in Int(cy - half - 1)...Int(cy + half + 1) {
                let d = abs(Double(rr) + 0.5 - cy)
                if d <= half * 0.42 + ripple { out.append((rr, x, "w")) }
                else if d <= half { out.append((rr, x, "c")) }
                else if d <= half + 1.0, i % 3 == phase % 3 { out.append((rr, x, "c")) }
            }
        }
        // muzzle flash
        out += ring(cy, x0 + 1, 8, 2.2, "c") + disc(cy, x0 + 1, 4.5, "w")
        return out
    }

    /// Thruster cone below (cx, top), pointing down. Colours: white core, yellow, orange.
    static func flame(_ top: Double, _ cx: Double, length: Double, halfW: Double, phase: Int) -> [Pixel] {
        var out: [Pixel] = []
        let jitter = Double(phase % 2) * 0.8
        for rr in Int(top)...Int(top + length) {
            let u = (Double(rr) - top) / length
            let hw = max(0.6, halfW * (1 - u) + jitter * (1 - u))
            let wobble = sin(Double(rr) * 0.9 + Double(phase) * 1.7) * 0.7 * u
            for cc in Int(cx - hw - 1)...Int(cx + hw + 1) {
                let d = abs(Double(cc) + 0.5 - cx - wobble)
                guard d <= hw else { continue }
                let ch: Character = d < hw * 0.35 && u < 0.6 ? "w" : d < hw * 0.7 ? "g" : "f"
                out.append((rr, cc, ch))
            }
        }
        return out
    }
    /// Boot + palm thrusters for a hovering hero. Sprite-relative.
    static func thrusters(len: Double, phase: Int) -> [Pixel] {
        let hd = Characters.get("stark").anchors.handDown
        let hy = Double(hd.0) + 4, hxR = Double(hd.1) + 0.5, hxL = Double(SpriteConst.fineWidth - 1 - hd.1) + 0.5
        return flame(95, 30.5, length: len, halfW: 6, phase: phase) + flame(95, 49.5, length: len, halfW: 6, phase: phase + 1)
            + flame(hy, hxL, length: len * 0.45, halfW: 3.5, phase: phase + 2) + flame(hy, hxR, length: len * 0.45, halfW: 3.5, phase: phase + 3)
    }

    /// Impact sparks around a point.
    static func sparks(_ cy: Double, _ cx: Double, seed: Int, radius: Double = 9) -> [Pixel] {
        var out: [Pixel] = []
        var s = UInt32(truncatingIfNeeded: seed &* 2654435761 &+ 12345)
        func rnd() -> Double { s = s &* 1664525 &+ 1013904223; return Double(s) / Double(UInt32.max) }
        for k in 0..<14 {
            let ang = rnd() * 2 * .pi, dist = 2 + rnd() * radius
            let y = cy + sin(ang) * dist, x = cx + cos(ang) * dist
            let ch: Character = k % 3 == 0 ? "w" : (k % 3 == 1 ? "g" : "f")
            out += thick(y, x, y + sin(ang) * 2.5, x + cos(ang) * 2.5, 1.6, ch)
        }
        return out
    }

    /// Slash marks: an X of two bright strokes centred at (cy, cx).
    static func slashX(_ cy: Double, _ cx: Double, size: Double) -> [Pixel] {
        thick(cy - size, cx - size, cy + size, cx + size, 2.4, "w") + thick(cy - size, cx + size, cy + size, cx - size, 2.4, "w")
            + thick(cy - size * 0.8, cx - size * 0.8, cy + size * 0.8, cx + size * 0.8, 1.2, "y") + thick(cy - size * 0.8, cx + size * 0.8, cy + size * 0.8, cx - size * 0.8, 1.2, "y")
    }

    /// Spider web net: radial threads + rings, radius r, centred at (cy, cx).
    static func webNet(_ cy: Double, _ cx: Double, r: Double) -> [Pixel] {
        var out: [Pixel] = []
        for k in 0..<8 {
            let a = Double(k) * .pi / 4
            out += thick(cy, cx, cy + sin(a) * r, cx + cos(a) * r, 1.3, "w")
        }
        var rr = r * 0.33
        while rr <= r { out += ring(cy, cx, rr, 1.2, "w"); rr += r * 0.33 }
        return out
    }

    /// Healing wounds on the torso/arm, fading with `phase` 0 (fresh) ... 3 (gone).
    static func wounds(phase: Int) -> [Pixel] {
        guard phase < 3 else { return [] }
        let t = 2.6 - Double(phase) * 0.8
        return thick(58, 30, 66, 38, t, "r") + thick(60, 40, 70, 46, t, "r") + thick(56, 62, 64, 58, t * 0.8, "r") + thick(30, 20, 36, 24, t * 0.7, "r")
    }

    /// Cap's shield (fine coords), radius R, star rotated by `spin`. `squash` < 1 foreshortens it into a plate seen in flight
    /// (vertical scale), `tilt` rotates the ellipse so its long axis follows the flight path.
    static func shield(_ cy: Double, _ cx: Double, shine: Bool = false, R: Double = 24, spin: Double = 0, squash: Double = 1, tilt: Double = 0) -> [Pixel] {
        let ta = tilt * .pi / 180, ct = cos(ta), st = sin(ta)
        let sq = max(0.12, min(1, squash))
        // disc-space point for a canvas pixel
        func local(_ x: Double, _ y: Double) -> (Double, Double) {
            let dx = x - cx, dy = y - cy
            let lx = dx * ct + dy * st, ly = (-dx * st + dy * ct) / sq
            return (lx, ly)
        }
        var star: [(Double, Double)] = []
        let a0 = -Double.pi / 2 + spin * .pi / 180
        for i in 0..<10 {
            let ang = a0 + Double(i) * Double.pi / 5
            let rr = (i % 2 == 0 ? 0.30 : 0.13) * R
            star.append((rr * cos(ang), rr * sin(ang)))
        }
        func inStar(_ x: Double, _ y: Double) -> Bool {
            var inside = false; var j = star.count - 1
            for i in 0..<star.count {
                let (xi, yi) = star[i], (xj, yj) = star[j]
                if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi + 1e-9) + xi { inside.toggle() }
                j = i
            }
            return inside
        }
        var out: [Pixel] = []
        let ext = R + 2
        for rr in Int(cy - ext)...Int(cy + ext) {
            for cc in Int(cx - ext)...Int(cx + ext) {
                let (lx, ly) = local(Double(cc) + 0.5, Double(rr) + 0.5)
                let d = (lx * lx + ly * ly).squareRoot() / R
                guard d <= 1.0 else { continue }
                var ch: Character = d > 0.95 ? "o" : d > 0.76 ? "r" : d > 0.57 ? "w" : d > 0.38 ? "r" : "b"
                if d <= 0.38, inStar(lx, ly) { ch = "w" }
                if sq < 0.7, d > 0.88, ly < 0 { ch = "y" }          // metal rim catching light on the near edge
                out.append((rr, cc, ch))
            }
        }
        if shine, sq >= 0.7 {
            let sa = (spin * 3).truncatingRemainder(dividingBy: 360) * .pi / 180
            out += thick(cy + sin(sa) * R * 0.66, cx + cos(sa) * R * 0.66, cy + sin(sa + 0.5) * R * 0.66, cx + cos(sa + 0.5) * R * 0.66, 2.2, "g")
        }
        return out
    }

    /// Motion streaks trailing a flying object: three thin lines opposite to the direction of travel.
    static func streaks(_ cy: Double, _ cx: Double, dirX: Double, dirY: Double, length: Double, R: Double = 24) -> [Pixel] {
        let n = (dirX * dirX + dirY * dirY).squareRoot()
        guard n > 0.01 else { return [] }
        let ux = dirX / n, uy = dirY / n
        let px = -uy, py = ux   // perpendicular
        var out: [Pixel] = []
        for (k, ch) in [(-0.55, "c"), (0.0, "w"), (0.55, "c")] as [(Double, Character)] {
            let sy = cy + py * R * k - uy * R * 0.9, sx = cx + px * R * k - ux * R * 0.9
            out += thick(sy, sx, sy - uy * length, sx - ux * length, 1.6, ch)
        }
        return out
    }

    /// Big impact burst: many sparks plus a flash ring.
    static func impact(_ cy: Double, _ cx: Double, seed: Int) -> [Pixel] {
        sparks(cy, cx, seed: seed, radius: 22) + sparks(cy, cx, seed: seed + 7, radius: 14) + ring(cy, cx, 12, 2.5, "w") + ring(cy, cx, 20, 1.6, "g")
    }

    /// Giant donut under/around the hero (sits in the hole). Sprite-relative.
    static func donut() -> [Pixel] {
        let cy = 106.0, cx = 40.0, R = 34.0, r = 17.0
        var out: [Pixel] = []
        for rr in Int(cy - R - 1)...Int(cy + R + 1) {
            for cc in Int(cx - R - 1)...Int(cx + R + 1) {
                let x = Double(cc) + 0.5 - cx, y = Double(rr) + 0.5 - cy
                let d = (x * x + y * y).squareRoot()
                guard d <= R, d >= r else { continue }
                var ch: Character = d > R - 1.5 || d < r + 1.5 ? "o" : "f"      // dough
                if y < 4 && d < R - 3 && d > r + 3 && (Double(rr) + Double(cc) * 0.6).truncatingRemainder(dividingBy: 2) >= 0 { ch = "n" }   // pink icing on top half
                if ch == "n", (rr * 7 + cc * 13) % 23 == 0 { ch = "c" }        // sprinkles
                if ch == "n", (rr * 5 + cc * 11) % 29 == 0 { ch = "g" }
                out.append((rr, cc, ch))
            }
        }
        return out
    }

    /// A phone seen edge-on (canvas coords): thin slab, screen glow on the `glowRight` side, flickering with `phase`.
    static func phoneSide(_ top: Int, _ left: Int, phase: Int, glowRight: Bool = true, horizontal: Bool = false) -> [Pixel] {
        var out: [Pixel] = []
        let h = horizontal ? 5 : 24, w = horizontal ? 24 : 5
        for r in top...(top + h) {
            for c in left...(left + w) {
                let edge = r == top || r == top + h || c == left || c == left + w
                var ch: Character = edge ? "o" : "d"
                if !horizontal {
                    if glowRight && c == left + w - 1 && r > top && r < top + h { ch = (r + phase) % 3 == 0 ? "w" : "c" }
                    if !glowRight && c == left + 1 && r > top && r < top + h { ch = (r + phase) % 3 == 0 ? "w" : "c" }
                } else if r == top + 1 && c > left && c < left + w { ch = (c + phase) % 3 == 0 ? "w" : "c" }
                out.append((r, c, ch))
            }
        }
        // light spill toward the face
        if !horizontal {
            let gx = glowRight ? left + w + 2 : left - 2
            for k in stride(from: top + 3, to: top + h - 2, by: 5) { out.append((k + phase % 2, gx, "c")) }
        }
        return out
    }

    /// A phone (canvas coords), top-left at (row, col); `phase` scrolls the feed on screen.
    static func phone(_ top: Int, _ left: Int, phase: Int, w: Int = 16, h: Int = 26) -> [Pixel] {
        var out: [Pixel] = []
        for r in top...(top + h) {
            for c in left...(left + w) {
                let edge = r == top || r == top + h || c == left || c == left + w
                out.append((r, c, edge ? "o" : "d"))
            }
        }
        // screen
        for r in (top + 2)...(top + h - 3) {
            for c in (left + 2)...(left + w - 2) {
                let line = (r - top + phase * 2) % 5
                let ch: Character = line == 0 && c < left + w - 4 ? "w" : (line == 1 && c < left + 7 ? "c" : "b")
                out.append((r, c, ch))
            }
        }
        out.append((top + h - 1, left + w / 2, "w"))          // home button
        return out
    }

    /// A big coffee mug (canvas coords) with its bottom-left at (row, col). Handle on the right unless `handleLeft`.
    static func mug(_ row: Int, _ col: Int, handleLeft: Bool = false, steam: Bool = true) -> [Pixel] {
        let w = 22, h = 26
        var out: [Pixel] = []
        for r in (row - h)...row {
            for c in col...(col + w) {
                let edge = r == row - h || r == row || c == col || c == col + w
                var ch: Character = edge ? "o" : "w"
                if !edge && r <= row - h + 4 { ch = "d" }                       // coffee surface
                if !edge && r > row - h + 4 && r < row - h + 8 && c > col + 2 { ch = "y" }   // rim shadow
                if !edge && c >= col + w - 4 && r > row - h + 8 { ch = "y" }    // side shade
                out.append((r, c, ch))
            }
        }
        // a stripe for character
        for c in (col + 1)...(col + w - 1) { out.append((row - 12, c, "r")); out.append((row - 11, c, "r")) }
        let hx = Double(handleLeft ? col - 6 : col + w + 6), hy = Double(row - h / 2 + 1)
        out += ring(hy, hx, 8.5, 3.2, "w") + ring(hy, hx, 8.5, 1.2, "o")
        out += ring(hy, hx, 5.4, 1.0, "o")
        if steam {
            for (dx, ph) in [(5, 0.0), (11, 1.2), (17, 2.4)] {
                var y = Double(row - h - 3)
                var x = Double(col + dx)
                for k in 0..<5 { out += thick(y, x, y - 2.5, x + sin(ph + Double(k) * 0.9) * 2.0, 1.5, "d"); y -= 2.5; x += sin(ph + Double(k) * 0.9) * 2.0 }
            }
        }
        return out
    }
}

// MARK: - Library

enum Tricks {
    static let all: [Trick] = generic + special + reminderTricks

    static func pick(for characterID: String) -> Trick {
        let mine = special.filter { $0.characterID == characterID }
        if !mine.isEmpty { return mine.randomElement()! }   // every one of this hero's tricks is equally likely
        return generic.randomElement()!                     // only heroes with no specials fall back to the generic jump
    }

    static func find(_ text: String, for characterID: String) -> Trick? {
        let t = text.lowercased()
        if characterID == "stark", t.contains("jump") || t.contains("hop") { return starkSnap }
        if characterID == "logan", t.contains("jump") || t.contains("hop") { return loganWolf }
        if characterID == "parker", t.contains("jump") || t.contains("hop") { return parkerBackflip }
        let candidates = special.filter { $0.characterID == characterID } + generic + reminderTricks + special
        return candidates.first { trick in trick.keywords.contains { t.contains($0) } }
    }

    static func named(_ id: String) -> Trick? { all.first { $0.id == id } }

    /// Signature entrance played on launch / hero switch.
    static func intro(for characterID: String) -> Trick? {
        switch characterID {
        case "rogers": return rogersIntro
        default: return nil
        }
    }

    // Landing sequence shared by jumps: crouch with dust, then stand.
    static func landing(caption: String? = nil) -> [TrickStep] {
        [.init(pose: .land, fixed: Px.dust(1), ticks: 1, sound: "thud"),
         .init(pose: .land, fixed: Px.dust(2), ticks: 2, caption: caption),
         .init(pose: .land, ticks: 2),
         .init(pose: .idle, ticks: 1)]
    }

    // MARK: generic

    /// Random rotation: hero specials mostly; `jump` is the only generic filler (with a superhero landing).
    static let generic: [Trick] = [jump]

    static let jump = Trick(id: "jump", name: "Jump", characterID: nil, keywords: ["jump", "hop"], steps: {
        var steps: [TrickStep] = [
            .init(pose: .idle, ticks: 1), .init(pose: .land, ticks: 2),
            .init(dy: -3, ticks: 1, sound: "boing"), .init(dy: -6, ticks: 1), .init(pose: .cheer, dy: -8, ticks: 2),
            .init(pose: .cheer, dy: -6, ticks: 1), .init(dy: -3, ticks: 1),
        ]
        steps += landing()
        steps.append(.init(pose: .happy, ticks: 2))
        return steps
    }())

    static let peek = Trick(id: "peek", name: "Look around", characterID: nil, keywords: ["look around", "peek", "eyes"], steps: [
        .init(pose: .lookLeft, ticks: 5), .init(pose: .lookRight, ticks: 5), .init(pose: .lookLeft, ticks: 3), .init(pose: .idle, ticks: 2),
    ])

    static let stretch = Trick(id: "stretch", name: "Stretch", characterID: nil, keywords: ["stretch", "posture"], steps: [
        .init(pose: .idle, ticks: 2), .init(pose: .cheer, dy: -1, ticks: 4, caption: "Stretch with me, {user}."),
        .init(pose: .cheer, dy: -1, rotate: -6, ticks: 3), .init(pose: .cheer, dy: -1, rotate: 6, ticks: 3), .init(pose: .cheer, dy: -1, ticks: 2),
        .init(pose: .idle, ticks: 2), .init(pose: .happy, ticks: 3),
    ])

    // MARK: reminder tricks (any hero)

    static let reminderTricks: [Trick] = [drink, watch, stretch, peek]

    static let drink = Trick(id: "drink", name: "Drink water", characterID: nil, keywords: ["drink", "water", "hydrate"], steps: [
        .init(pose: .idle, ticks: 1), .init(pose: .armUp, ticks: 2),
        .init(pose: .drink0, ticks: 3),
        .init(pose: .drink1, ticks: 2, sound: "glug"), .init(pose: .drink0, ticks: 1),
        .init(pose: .drink1, ticks: 2, sound: "glug"), .init(pose: .drink0, ticks: 1),
        .init(pose: .drink1, ticks: 2, sound: "glug"), .init(pose: .drink0, ticks: 2),
        .init(pose: .armUp, ticks: 1), .init(pose: .happy, ticks: 3),
    ])

    static let watch = Trick(id: "watch", name: "Check the time", characterID: nil, keywords: ["watch", "time check", "clock"], steps: [
        .init(pose: .idle, ticks: 1), .init(pose: .watch, ticks: 2, sound: "beep"),
        .init(pose: .watch, ticks: 6), .init(pose: .lookLeft, ticks: 1), .init(pose: .idle, ticks: 1),
    ])

    // MARK: character specials

    static let special: [Trick] = [starkSnap, starkSuitUp, starkDogfight,
                                   rogersShield, rogersBlock, rogersIntro, rogersCivilWar,
                                   parkerSwing, parkerBackflip, parkerPull, parkerTeamUp,
                                   loganCloseup, loganWolf, loganHeal, loganPaper]

    // Iron Man ------------------------------------------------------------

    static let starkSuitUp = Trick(id: "suitup", name: "Suit up", characterID: "stark", keywords: ["suit up", "suit", "transform", "assemble", "armour", "armor", "mark"], steps: {
        let tableY = 118.0, tableX = 250.0
        func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        func plate(_ cy: Double, _ cx: Double, _ w: Double, _ h: Double, _ fill: Character) -> [Pixel] {
            var out: [Pixel] = []
            let t = Int(cy - h / 2), b = Int(cy + h / 2), l = Int(cx - w / 2), r = Int(cx + w / 2), rad = min(w, h) / 3
            for row in t...b { for col in l...r {
                let cxp = min(max(Double(col), Double(l) + rad), Double(r) - rad)
                let cyp = min(max(Double(row), Double(t) + rad), Double(b) - rad)
                let d = hypot(Double(col) - cxp, Double(row) - cyp)
                if d > rad { continue }
                var ch: Character = fill
                if d > rad - 1.1 { ch = "o" } else if row <= t + 1 && fill != "d" { ch = "w" }
                else if row < t + Int(h) * 2 / 5 && col < l + Int(w) * 3 / 5 && fill != "d" { ch = "y" }
                out.append((row, col, ch))
            } }
            return out
        }
        // armour groups (big red/gold panels that cover each region)
        func aLegs() -> [Pixel] {
            plate(118, 108, 16, 30, "r") + plate(118, 124, 16, 30, "r")
                + plate(135, 108, 16, 10, "g") + plate(135, 124, 16, 10, "g")   // boots
        }
        func aChest() -> [Pixel] {
            plate(95, 116, 38, 30, "r") + Fx.disc(94, 116, 4.5, "c") + Fx.disc(94, 116, 2.4, "w")
                + plate(106, 116, 24, 3, "g") + plate(110, 116, 20, 3, "g")     // gold ab bands
        }
        func aArms() -> [Pixel] { plate(96, 92, 14, 26, "r") + plate(96, 140, 14, 26, "r") }
        func aPauld() -> [Pixel] { plate(80, 100, 16, 11, "g") + plate(80, 132, 16, 11, "g") }
        func spark(_ cy: Double, _ cx: Double) -> [Pixel] { Fx.disc(cy, cx, 4, "w") + Fx.sparks(cy, cx, seed: Int(cx), radius: 7) }
        // a big plate flying from the bench to a target (no tracer — a real panel with a soft trail)
        func fly(_ ty: Double, _ tx: Double, _ t: Double, _ fill: Character) -> [Pixel] {
            let cy = lerp(tableY, ty, t), cx = lerp(tableX, tx, t)
            let py = lerp(tableY, ty, max(0, t - 0.22)), px = lerp(tableX, tx, max(0, t - 0.22))
            return plate(py, px, 16, 18, fill).filter { ($0.0 + $0.1) % 2 == 0 } + plate(cy, cx, 18, 20, fill)
        }
        func table(_ parts: Int) -> [Pixel] {
            var out: [Pixel] = []
            for c in Int(tableX - 36)...Int(tableX + 34) { out.append((Int(tableY + 12), c, "d")); out.append((Int(tableY + 13), c, "y")) }
            for lx in [Int(tableX - 30), Int(tableX + 28)] { for r in Int(tableY + 14)...138 { out.append((r, lx, "d")); out.append((r, lx + 1, "d")) } }
            for k in 0..<parts { out += plate(tableY + 4, tableX - 24 + Double(k) * 15, 14, 12, k % 2 == 0 ? "r" : "g") }
            return out
        }
        func helm(_ cy: Double, _ cx: Double, flip: Bool) -> [Pixel] {
            var out = plate(cy, cx, 17, 16, "r")
            out += plate(cy + (flip ? -4 : 4), cx, 13, 7, "g")                 // gold faceplate band
            let ey = flip ? cy + 3 : cy - 1
            out += [(Int(ey), Int(cx) - 3, "c"), (Int(ey), Int(cx) - 2, "c"), (Int(ey), Int(cx) + 2, "c"), (Int(ey), Int(cx) + 3, "c")]
            return out
        }
        let legs = aLegs(), chest = aChest(), arms = aArms(), pauld = aPauld()
        let steps: [TrickStep] = [
            .init(pose: .undersuit, dx: -7, fixedFine: table(4), ticks: 4, caption: "Suit — assemble."),
            .init(pose: .undersuit, dx: -7, fixedFine: table(4) + fly(120, 116, 0.4, "r"), ticks: 1, sound: "whoosh"),
            .init(pose: .undersuit, dx: -7, fixedFine: table(3) + fly(120, 116, 0.85, "r"), ticks: 1),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + table(3) + spark(122, 116), ticks: 2, sound: "clang"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + table(3) + fly(95, 116, 0.4, "r"), ticks: 1, sound: "whoosh"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + table(2) + fly(95, 116, 0.85, "r"), ticks: 1),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + chest + table(2) + spark(95, 116), ticks: 2, sound: "beep"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + chest + table(2) + fly(96, 92, 0.6, "r") + fly(96, 140, 0.6, "r"), ticks: 1, sound: "whoosh"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + chest + arms + table(1) + spark(96, 116), ticks: 1, sound: "clang"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + chest + arms + table(1) + fly(80, 116, 0.6, "g"), ticks: 1, sound: "whoosh"),
            .init(pose: .undersuit, dx: -7, fixedFine: legs + chest + arms + pauld + spark(80, 116), ticks: 2, sound: "clang"),
            // helmet last: lifts, he leaps and inverts, it locks with a flash, he rights into a superhero landing
            .init(pose: .faceOpen, dx: -7, fixedFine: legs + chest + arms + pauld + helm(96, 210, flip: false), ticks: 1, caption: "Head last."),
            .init(pose: .faceOpen, dx: -7, dy: 2, fixedFine: legs + chest + arms + pauld + helm(70, 150, flip: false), ticks: 1),
            .init(pose: .faceOpen, dx: -7, dy: -6, flipV: true, fixedFine: helm(60, 116, flip: true), ticks: 2, sound: "whoosh"),
            .init(pose: .faceOpen, dx: -7, dy: -9, flipV: true, fixedFine: helm(50, 116, flip: true) + spark(50, 116), ticks: 1, sound: "clang"),
            .init(pose: .idle, dx: -7, dy: -5, fixedFine: Fx.flash(58, 116, R: 26), ticks: 1, sound: "charge"),
            .init(pose: .idle, dx: -7, dy: -2, ticks: 1),
            .init(pose: .land, dx: -7, fixed: Px.dust(1), ticks: 1, sound: "thud"),
            .init(pose: .land, dx: -7, fixed: Px.dust(2), ticks: 2, caption: "Suit up complete."),
            .init(pose: .land, dx: -7, ticks: 2),
            .init(pose: .idle, dx: -7, ticks: 2),
        ]
        return steps
    }())


    /// armoured gauntlet with a central core gem and four accents that charge slowly, light spilling onto his face and
    /// suit, then a bright two-stage flash and the aftermath. An original design, not a recreation of any film prop or scene.
    static let starkSnap = Trick(id: "snap", name: "The Snap", characterID: "stark", keywords: ["snap", "gauntlet", "gems", "finish", "flash", "power"], steps: {
        let W = Double(SpriteConst.fineCanvasWidth), H = Double(SpriteConst.fineCanvasHeight)
        let core = (22.0, 202.0)
        let accents: [(Double, Double, Character)] = [(13, 202, "f"), (31, 202, "n"), (22, 189, "b"), (22, 215, "r")]
        let fingerX = [184, 195, 206, 218]
        func rivet(_ y: Double, _ x: Double) -> [Pixel] { Fx.disc(y, x, 1.7, "o") + [(Int(y), Int(x), "y")] }
        func plate(_ t: Int, _ l: Int, _ b: Int, _ r: Int, _ rad: Double, _ fill: Character) -> [Pixel] {
            var out: [Pixel] = []
            for row in t...b { for col in l...r {
                let cxp = min(max(Double(col), Double(l) + rad), Double(r) - rad)
                let cyp = min(max(Double(row), Double(t) + rad), Double(b) - rad)
                let d = hypot(Double(col) - cxp, Double(row) - cyp)
                if d > rad { continue }
                var ch: Character = fill
                if d > rad - 1.15 { ch = "o" }
                else if row <= t + 1 { ch = "w" }
                else if row < t + (b - t) * 2 / 5 && col < l + (r - l) * 3 / 5 { ch = "y" }
                else if row > b - 3 { ch = "d" }
                out.append((row, col, ch))
            } }
            return out
        }
        func gem(_ y: Double, _ x: Double, _ ch: Character, _ rad: Double, lit: Double) -> [Pixel] {
            var out: [Pixel] = []
            if lit <= 0 {
                out += Fx.disc(y, x, rad, ch); out += Fx.ring(y, x, rad + 0.4, 1.0, "o")
                out.append((Int(y) - 1, Int(x) - 1, "w"))
            } else {
                out += Fx.disc(y, x, rad + lit * 1.6, ch)
                out += Fx.disc(y, x, rad * 0.6 + lit, "w")
            }
            return out
        }
        func gauntlet(_ lit: Double) -> [Pixel] {
            var out: [Pixel] = []
            out += plate(14, 174, 34, 230, 9, "g")
            out += Fx.thick(24, 178, 24, 226, 1.0, "d")
            out += Fx.thick(15, 200, 33, 200, 0.9, "d")
            for rv in [(16.0, 178.0), (16.0, 226.0), (32.0, 178.0), (32.0, 226.0)] { out += rivet(rv.0, rv.1) }
            out += plate(44, 180, 56, 222, 6, "g"); out += Fx.thick(51, 184, 51, 218, 1.0, "d")
            for rv in [(48.0, 186.0), (48.0, 200.0), (48.0, 214.0)] { out += rivet(rv.0, rv.1) }
            out += plate(24, 166, 46, 182, 6, "g"); out += Fx.thick(34, 169, 40, 180, 1.0, "d")
            for cx in fingerX {
                out += plate(30, cx - 5, 40, cx + 5, 3, "g")
                out += plate(41, cx - 5, 51, cx + 5, 5, "g")
                out += Fx.thick(40, Double(cx - 4), 40, Double(cx + 4), 1.0, "d")
            }
            for i in 0..<3 { let gx = (fingerX[i] + fingerX[i + 1]) / 2; out += Fx.thick(30, Double(gx), 51, Double(gx), 1.2, "o") }
            for cx in fingerX { out += Fx.disc(28, Double(cx), 3.0, "o"); out += Fx.disc(28, Double(cx), 2.0, "y") }
            for sc in [(20, 210), (28, 184), (46, 206), (38, 176)] { out += [(sc.0, sc.1, "d"), (sc.0, sc.1 + 1, "d")] }
            for (ay, ax, ac) in accents { out += gem(ay, ax, ac, 2.4, lit: lit) }
            out += gem(core.0, core.1, "c", 5.0, lit: lit)
            if lit > 0 {
                out += Fx.ring(core.0, core.1, 18 + lit * 12, 1.8, "w").filter { ($0.0 + $0.1) % 2 == 0 }
                out += Fx.disc(core.0, core.1, 9 + lit * 7, "w").filter { ($0.0 * 3 + $0.1) % 5 == 0 }
                for k in 0..<10 {
                    let a = Double(k) * .pi / 5 - .pi / 2
                    out.append((Int(core.0 + sin(a) * (24 + lit * 14)), Int(core.1 + cos(a) * (24 + lit * 14)), k % 2 == 0 ? "w" : "c"))
                }
            }
            return out
        }
        func spill(_ lit: Double) -> [Pixel] {
            guard lit > 0 else { return [] }
            var out: [Pixel] = []
            let step = max(3, 9 - Int(lit * 6))
            var r = 22
            while r < 116 { var c = 118; while c < 206 {
                if (r * 7 + c * 13) % step == 0 { out.append((r, c, (r + c) % 3 == 0 ? "w" : "c")) }
                c += 3 }; r += 3 }
            return out
        }
        func whiteout(_ density: Int) -> [Pixel] {
            var out: [Pixel] = []
            for r in 0..<Int(H) { for c in 0..<Int(W) where density >= 4 || (r + c) % density == 0 { out.append((r, c, "w")) } }
            return out
        }
        func reactor(_ pulse: Double) -> [Pixel] {
            Fx.disc(100, 144, 4.5, "w") + Fx.disc(100, 144, 6.5 + pulse, "c").filter { ($0.0 + $0.1) % 2 == 0 }
                + Fx.ring(100, 144, 9 + pulse, 1.2, "c") + Fx.ring(100, 144, 13 + pulse, 1.0, "c").filter { ($0.0 + $0.1) % 2 == 0 }
        }
        let scuffs: [Pixel] = [(18, 150, "o"), (19, 151, "o"), (20, 150, "r"), (40, 168, "o"), (41, 169, "o"),
                               (42, 168, "o"), (30, 128, "o"), (31, 127, "r"), (52, 154, "o"), (53, 155, "o")]
        func glove(_ lit: Double, pulse: Double) -> [Pixel] { gauntlet(lit) + spill(lit) + reactor(pulse) + scuffs }
        func flashFrame(_ density: Int, bloom: Double) -> [Pixel] {
            whiteout(density) + Fx.disc(22, 202, bloom, "w") + Fx.ring(22, 202, bloom + 10, 3, "w")
        }
        let steam = Fx.steam(22, 184, phase: 0) + Fx.steam(22, 218, phase: 2)
        var spent: [Pixel] = []
        let brightGems: Set<Character> = ["c", "f", "n", "b", "r"]
        for pxl in gauntlet(0) { spent.append((pxl.0, pxl.1, (brightGems.contains(pxl.2) && pxl.0 < 34) ? "d" : pxl.2)) }
        let steps: [TrickStep] = [
            .init(pose: .gauntletRaise, fixedFine: glove(0, pulse: 0), bust: true, ticks: 4),
            .init(pose: .gauntletRaise, fixedFine: glove(0, pulse: 1), bust: true, ticks: 3),
            .init(pose: .gauntletRaise, fixedFine: glove(0.15, pulse: 1), bust: true, ticks: 3, sound: "charge"),
            .init(pose: .gauntletRaise, fixedFine: glove(0.3, pulse: 2), bust: true, ticks: 3),
            .init(pose: .gauntletRaise, fixedFine: glove(0.45, pulse: 2), bust: true, ticks: 3, caption: "Everyone… hold the line.", sound: "charge"),
            .init(pose: .gauntletRaise, fixedFine: glove(0.6, pulse: 3), bust: true, ticks: 3),
            .init(pose: .gauntletRaise, fixedFine: glove(0.75, pulse: 3), bust: true, ticks: 2, sound: "charge"),
            .init(pose: .gauntletRaise, fixedFine: glove(0.9, pulse: 4), bust: true, ticks: 2),
            .init(pose: .gauntletRaise, fixedFine: glove(1.0, pulse: 4) + Fx.ring(22, 202, 30, 2.6, "w"), bust: true, ticks: 2, caption: "This one's on me.", sound: "charge"),
            .init(pose: .gauntletRaise, fixedFine: glove(1.0, pulse: 5) + Fx.ring(22, 202, 44, 2.8, "w"), bust: true, ticks: 2),
            .init(pose: .gauntletRaise, fixedFine: flashFrame(1, bloom: 70), bust: true, ticks: 2, caption: "*SNAP*", sound: "blast"),
            .init(pose: .gauntletRaise, fixedFine: flashFrame(1, bloom: 150), bust: true, ticks: 2),
            .init(pose: .gauntletRaise, fixedFine: flashFrame(2, bloom: 100), bust: true, ticks: 1, sound: "hiss"),
            .init(pose: .gauntletRaise, fixedFine: spent + reactor(1) + scuffs + steam, bust: true, ticks: 3, caption: "Told you I'd handle it."),
            .init(pose: .gauntletRaise, fixedFine: spent + reactor(0) + scuffs, bust: true, ticks: 2),
            .init(pose: .idle, ticks: 2),
        ]
        return steps
    }())

    /// Team sky-battle: an original grey armoured ally lands back-to-back with the hero and, slowly and clearly, they down a
    /// swarm of drones — the hero charges hand pulses and a chest blast; the ally aims a shoulder gun and fires a missile —
    /// then the ally flies off. The ally and drones are original designs, not recreations of any specific characters.
    static let starkDogfight = Trick(id: "dogfight", name: "Sky battle", characterID: "stark", keywords: ["dogfight", "drones", "war machine", "team", "battle", "sky", "wingman"], steps: {
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let stark = Characters.get("stark")
        let allyMap: [Character: Character] = ["p": "d", "Q": "y", "P": "o", "s": "y", "R": "d", "a": "w", "e": "w", "K": "d", "k": "d", "S": "o", "h": "o", "y": "y", "w": "w", "o": "o"]
        let imDx = -10, allyCol = 158
        func ally(_ pose: Pose, dRow: Int = 0) -> [Pixel] { Fx.guest(stark, pose: pose, row: Int(oy) + dRow, col: allyCol, flipH: false, remap: allyMap) }
        // 5 clear, light-coloured quadcopter drones across the sky
        let D = [(20.0, 48.0), (16.0, 92.0), (14.0, 150.0), (16.0, 208.0), (20.0, 252.0)]
        func drone(_ cy: Double, _ cx: Double, _ ph: Int) -> [Pixel] {
            var out: [Pixel] = []
            let rotors: [(Double, Double)] = [(-12, -7), (12, -7), (-12, 7), (12, 7)]
            for (ax, ay) in rotors { out += Fx.thick(cy, cx, cy + ay, cx + ax, 2.2, "o") }             // dark cross-frame arms
            for (ax, ay) in rotors { out += Fx.disc(cy + ay, cx + ax, 4.2, ph % 2 == 0 ? "w" : "y") + Fx.ring(cy + ay, cx + ax, 4.6, 1.3, "o") }   // bright rotors, dark rim
            out += Fx.disc(cy, cx, 6.0, "d") + Fx.ring(cy, cx, 6.4, 1.6, "o")                            // body: grey with a heavy outline
            out += Fx.disc(cy, cx, 2.6, "r")                                                            // red eye
            out.append((Int(cy) - 2, Int(cx) - 2, "w"))                                                 // glint
            return out
        }
        func field(_ alive: [Int], _ ph: Int) -> [Pixel] {
            var out: [Pixel] = []
            for i in alive { out += drone(D[i].0, D[i].1, ph + i) }
            return out
        }
        func boom(_ cy: Double, _ cx: Double, _ seed: Int, big: Bool = false) -> [Pixel] {
            Fx.flash(cy, cx, R: big ? 18 : 11) + Fx.sparks(cy, cx, seed: seed, radius: big ? 16 : 11)
        }
        // hero firing points (canvas coords with dx -10)
        let hand = (104.0, 90.0), chest = (100.0, 104.0)
        func charge(_ st: Int) -> [Pixel] { Fx.charge(hand.0, hand.1, stage: st) }
        func pulse(_ i: Int) -> [Pixel] { Fx.thick(hand.0, hand.1, D[i].0, D[i].1, 4, "c") + Fx.disc(hand.0, hand.1, 5, "w") + Fx.disc(D[i].0, D[i].1, 6, "w") }
        func chestBlast(_ i: Int, _ st: Int) -> [Pixel] {
            var out = Fx.disc(chest.0, chest.1, 3.0 + Double(st) * 1.6, "c") + Fx.ring(chest.0, chest.1, 5 + Double(st) * 3, 1.6, "w")
            if st >= 3 { out += Fx.thick(chest.0, chest.1, D[i].0, D[i].1, 7, "w") + Fx.thick(chest.0, chest.1, D[i].0, D[i].1, 3, "c") + Fx.disc(D[i].0, D[i].1, 9, "w") }
            return out
        }
        // ally's big, always-visible shoulder cannon (mount drum + heavy barrel), aimed at a target
        let gunPivot = (82.0, 214.0)
        func gun(_ ty: Double, _ tx: Double, fire: Bool) -> [Pixel] {
            let dy = ty - gunPivot.0, dx = tx - gunPivot.1, len = 24.0
            let n = max(1.0, (dy * dy + dx * dx).squareRoot())
            let ey = gunPivot.0 + dy / n * len, ex = gunPivot.1 + dx / n * len
            var out = Fx.disc(gunPivot.0 + 4, gunPivot.1 - 2, 7, "d") + Fx.ring(gunPivot.0 + 4, gunPivot.1 - 2, 7.4, 1.4, "o")   // shoulder mount / drum
            out += Fx.thick(gunPivot.0, gunPivot.1, ey, ex, 9, "o")                    // barrel outline (thick, dark)
            out += Fx.thick(gunPivot.0, gunPivot.1, ey, ex, 5.5, "d") + Fx.thick(gunPivot.0, gunPivot.1, ey, ex, 2.2, "y")       // barrel body + highlight
            out += Fx.disc(ey, ex, 3.4, "o")                                          // muzzle rim
            if fire { out += Fx.disc(ey, ex, 7, "w") + Fx.thick(ey, ex, ty, tx, 3.5, "f") + Fx.disc(ty, tx, 6, "w") }
            return out
        }
        func restGun() -> [Pixel] { gun(gunPivot.0 - 30, gunPivot.1 + 18, fire: false) }   // cannon at the ready, pointing up
        func missile(_ t: Double) -> [Pixel] {
            let y = gunPivot.0 + (D[4].0 - gunPivot.0) * t, x = gunPivot.1 + (D[4].1 - gunPivot.1) * t - 8 * sin(t * 3.14)
            return Fx.disc(y, x, 3.0, "f") + Fx.disc(y, x, 1.4, "w") + Fx.streaks(y, x, dirX: 1, dirY: -1, length: 14, R: 6)
        }
        let steps: [TrickStep] = [
            .init(pose: .side, dx: imDx, dy: -18, flipH: true, fixedFine: ally(.side, dRow: -66) + field([0,1,2,3,4], 0) + Fx.thrusters(len: 14, phase: 0), ticks: 2, caption: "Wingman, on me.", sound: "thruster"),
            .init(pose: .side, dx: imDx, dy: -8, flipH: true, fixedFine: ally(.side, dRow: -28) + field([0,1,2,3,4], 1) + Fx.thrusters(len: 10, phase: 2), ticks: 2),
            .init(pose: .land, dx: imDx, flipH: true, fixed: Px.dust(1), fixedFine: ally(.land) + field([0,1,2,3,4], 0), ticks: 2, sound: "thud"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([0,1,2,3,4], 1), ticks: 3, caption: "Pick your targets."),
            // hero charges + ally aims (slow)
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + field([0,1,2,3,4], 0) + charge(1) + gun(D[3].0, D[3].1, fire: false), ticks: 3, sound: "charge"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + field([0,1,2,3,4], 1) + charge(3) + gun(D[3].0, D[3].1, fire: false), ticks: 2, sound: "charge"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + field([0,1,2,3,4], 0) + pulse(0) + gun(D[3].0, D[3].1, fire: true), ticks: 2, sound: "blast"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([1,2,4], 1) + boom(D[0].0, D[0].1, 10) + boom(D[3].0, D[3].1, 13), ticks: 3, sound: "clang"),
            // second pass: hero pulse at D1, ally missile at D4
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + field([1,2,4], 0) + charge(2) + gun(D[4].0, D[4].1, fire: false), ticks: 3, sound: "charge"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + field([1,2,4], 1) + pulse(1) + gun(D[4].0, D[4].1, fire: true), ticks: 2, sound: "blast"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2,4], 0) + boom(D[1].0, D[1].1, 20) + missile(0.3), ticks: 2, sound: "whoosh"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2,4], 1) + missile(0.7), ticks: 2),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2], 0) + boom(D[4].0, D[4].1, 24, big: true), ticks: 3, caption: "Good hit.", sound: "blast"),
            // finisher: hero chest blast at the last drone (centre)
            .init(pose: .palms, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2], 1) + chestBlast(2, 1), ticks: 3, caption: "Charging…", sound: "charge"),
            .init(pose: .palms, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2], 0) + chestBlast(2, 2), ticks: 2, sound: "charge"),
            .init(pose: .palms, dx: imDx, flipH: true, fixedFine: ally(.side) + restGun() + field([2], 1) + chestBlast(2, 3), ticks: 2, caption: "Full power.", sound: "blast"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + boom(D[2].0, D[2].1, 30, big: true), ticks: 3, sound: "blast"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side) + Fx.steam(D[2].0, D[2].1, phase: 0) + Fx.steam(D[0].0, D[0].1, phase: 2), ticks: 2, caption: "Clear."),
            // ally flies off, hero returns to standing
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side, dRow: -16) + Fx.thrusters(len: 12, phase: 0), ticks: 2, sound: "thruster"),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side, dRow: -54) + Fx.thrusters(len: 16, phase: 2), ticks: 2),
            .init(pose: .side, dx: imDx, flipH: true, fixedFine: ally(.side, dRow: -104), ticks: 1, caption: "See you up there."),
            .init(pose: .idle, dx: imDx, ticks: 2),
            .init(pose: .idle, ticks: 3, caption: "Show's over."),
        ]
        return steps
    }())

    static let rogersShield = Trick(id: "shield", name: "Shield throw", characterID: "rogers", keywords: ["shield", "throw"], steps: {
        let f = Double(SpriteConst.f)
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let wall = Double(SpriteConst.fineCanvasWidth - 1)
        let R = 24.0
        // canvas-coords helpers: fist / hand of a hero standing at (dx, dy)
        let A = Characters.get("rogers").anchors
        func fistUp(_ dx: Int, _ dy: Int) -> (Double, Double) { Anchor.at(A.fistUp, dx: dx, dy: dy) }
        func handOut(_ dx: Int, _ dy: Int) -> (Double, Double) { Anchor.at(A.handOut, dx: dx, dy: dy, dc: 6) }
        func fistCrouch(_ dx: Int) -> (Double, Double) { Anchor.at(A.fistCrouch, dx: dx) }
        func sh(_ p: (Double, Double), spin: Double, shine: Bool = true) -> [Pixel] { Fx.shield(p.0, p.1, shine: shine, R: R, spin: spin) }
        func flying(_ p: (Double, Double), spin: Double, dirX: Double, dirY: Double) -> [Pixel] {
            let tilt = atan2(dirY, dirX) * 180 / .pi
            let wobble = 0.24 + 0.14 * abs(sin(spin * .pi / 180 * 0.8))          // plate seen from the side, wobbling in flight
            return Fx.streaks(p.0, p.1, dirX: dirX, dirY: dirY, length: 26, R: R)
                + Fx.shield(p.0, p.1, shine: false, R: R, spin: spin, squash: wobble, tilt: tilt)
        }
        let d = -8                                   // Cap steps left to make room for the throw
        let hand = handOut(d, 0)
        // outbound arc from the hand to the wall
        let hitX = wall - R - 1
        let xs: [Double] = [hand.1 + 30, hand.1 + 62, hand.1 + 94, hand.1 + 124, hitX]
        let ys: [Double] = [hand.0 - 12, hand.0 - 22, hand.0 - 24, hand.0 - 16, hand.0 - 2]
        // rebound arc back and higher, toward the catch point
        let catchP = fistUp(d, -7)
        let bx: [Double] = [hitX - 34, hitX - 70, hitX - 104, catchP.1 + 30]
        let by: [Double] = [ys[4] - 22, ys[4] - 44, ys[4] - 58, catchP.0 + 4]
        let impactAt = (ys[4], wall - 16)
        var steps: [TrickStep] = [
            .init(pose: .lookRight, ticks: 2),
            .init(pose: .armUp, fixedFine: sh(fistUp(0, 0), spin: 0), ticks: 2),
            .init(pose: .armUp, dx: -3, fixedFine: sh(fistUp(-3, 0), spin: 0), ticks: 1),
            .init(pose: .armUp, dx: -6, fixedFine: sh(fistUp(-6, 0), spin: 0), ticks: 1),
            .init(pose: .armUp, dx: d, fixedFine: sh(fistUp(d, 0), spin: 0), rotate: -8, ticks: 2),          // wind-up lean back
            .init(pose: .armOut, dx: d, fixedFine: flying((hand.0 - 4, hand.1 + 8), spin: 20, dirX: 1, dirY: -0.3), rotate: 9, ticks: 1, sound: "whoosh"),
        ]
        for i in 0..<xs.count {
            let dirX = i == 0 ? 1.0 : xs[i] - xs[i - 1], dirY = i == 0 ? -0.4 : ys[i] - ys[i - 1]
            steps.append(.init(pose: i < 2 ? .armOut : .lookRight, dx: d, fixedFine: flying((ys[i], xs[i]), spin: Double(i + 1) * 55, dirX: dirX, dirY: dirY), ticks: 1))
        }
        steps += [
            .init(pose: .lookRight, dx: d - 1, fixedFine: Fx.shield(ys[4], hitX - 3, R: R, spin: 300, squash: 0.55, tilt: 80) + Fx.impact(impactAt.0, impactAt.1, seed: 5), ticks: 1, caption: "CLANG!", sound: "clang"),
            .init(pose: .lookRight, dx: d + 1, fixedFine: Fx.shield(ys[4] - 6, hitX - 12, R: R, spin: 330, squash: 0.45, tilt: 120) + Fx.sparks(impactAt.0, impactAt.1 - 6, seed: 6, radius: 12), ticks: 1),
        ]
        for i in 0..<bx.count {
            let dirX = i == 0 ? -1.0 : bx[i] - bx[i - 1], dirY = i == 0 ? -0.6 : by[i] - by[i - 1]
            let pose: Pose = i < 2 ? .lookRight : .land                                 // crouch, ready to spring
            steps.append(.init(pose: pose, dx: d, fixedFine: flying((by[i], bx[i]), spin: 360 + Double(i + 1) * 55, dirX: dirX, dirY: dirY), ticks: 1))
        }
        steps += [
            .init(pose: .armUp, dx: d, dy: -3, fixedFine: Fx.shield(catchP.0 - 10, catchP.1 + 16, R: R, spin: 200, squash: 0.55, tilt: -20), ticks: 1, sound: "boing"),
            .init(pose: .armUp, dx: d, dy: -6, fixedFine: Fx.shield(catchP.0 - 2, catchP.1 + 6, R: R, spin: 240, squash: 0.8, tilt: -10), ticks: 1),
            .init(pose: .armUp, dx: d, dy: -7, fixedFine: sh(catchP, spin: 0, shine: false) + Fx.ring(catchP.0, catchP.1, R + 5, 2.0, "w"), ticks: 1, sound: "catch"),
            .init(pose: .armUp, dx: d, dy: -7, fixedFine: sh(catchP, spin: 0), ticks: 2),                                            // hang in the air a beat
            .init(pose: .armUp, dx: d, dy: -5, fixedFine: sh(fistUp(d, -5), spin: 0), ticks: 1),
            .init(pose: .armUp, dx: d, dy: -2, fixedFine: sh(fistUp(d, -2), spin: 0), ticks: 1),
            .init(pose: .land, dx: d, fixed: Px.dust(1), fixedFine: sh(fistCrouch(d), spin: 0), ticks: 1, sound: "thud"),
            .init(pose: .land, dx: d, fixed: Px.dust(2), fixedFine: sh(fistCrouch(d), spin: 0), ticks: 2),
            .init(pose: .land, dx: d, fixedFine: sh(fistCrouch(d), spin: 0), ticks: 2),
            .init(pose: .armUp, dx: d, fixedFine: sh(fistUp(d, 0), spin: 0), ticks: 3, caption: "I can do this all day."),
            .init(pose: .armUp, dx: -5, fixedFine: sh(fistUp(-5, 0), spin: 0), ticks: 1),
            .init(pose: .armUp, dx: -2, fixedFine: sh(fistUp(-2, 0), spin: 0), ticks: 1),
            .init(pose: .happy, ticks: 2),
        ]
        return steps
    }())

    /// Opening: shield thrown at the camera, cracks the glass, comes back; Cap flips once, catches it, superhero landing.
    static let rogersIntro = Trick(id: "capintro", name: "Shield at the camera", characterID: "rogers", keywords: ["intro", "at me", "camera", "toward camera"], steps: {
        let f = Double(SpriteConst.f)
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let W = Double(SpriteConst.fineCanvasWidth), H = Double(SpriteConst.fineCanvasHeight)
        let A = Characters.get("rogers").anchors
        func fistUp(_ dx: Int, _ dy: Int) -> (Double, Double) { Anchor.at(A.fistUp, dx: dx, dy: dy) }
        let hit = (H * 0.42, W * 0.55)            // where it "hits the glass"
        let start = fistUp(0, 0)
        func lerp(_ a: (Double, Double), _ b: (Double, Double), _ t: Double) -> (Double, Double) { (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t) }
        /// Flying at the camera: a flat spinning plate that grows and only turns face-on in the last moment before impact.
        func toCamera(_ t: Double, spin: Double) -> [Pixel] {
            var p = lerp(start, hit, t)
            p.0 -= 10 * sin(.pi * t)                                     // slight rise mid-flight
            let R = 24 + 44 * t
            let squash = t < 0.6 ? 0.26 + 0.10 * abs(sin(spin * .pi / 180 * 0.7)) : 0.3 + 0.7 * pow((t - 0.6) / 0.4, 1.6)
            let tilt = 8 * sin(spin * .pi / 180 * 0.9)
            let rush = Fx.ring(p.0, p.1, R * 1.4, 2.0, "c").filter { ($0.0 + $0.1) % 3 == 0 }
            return rush + Fx.shield(p.0, p.1, shine: false, R: R, spin: spin, squash: squash, tilt: tilt)
        }
        /// Coming back: face-on off the glass, flattening into a plate that flies down to his fist.
        func back(_ t: Double, target: (Double, Double), spin: Double) -> [Pixel] {
            let p = lerp(hit, target, t)
            let R = 68 - 44 * t
            let squash = t < 0.35 ? 1.0 - 0.6 * (t / 0.35) : (t > 0.85 ? 0.4 + 0.6 * ((t - 0.85) / 0.15) : 0.34 + 0.08 * abs(sin(spin * .pi / 180)))
            let tilt = atan2(target.0 - hit.0, target.1 - hit.1) * 180 / .pi
            return Fx.shield(p.0, p.1, shine: false, R: R, spin: spin, squash: squash, tilt: t < 0.35 ? 0 : tilt)
        }
        let catchP = fistUp(0, -6)
        let steps: [TrickStep] = [
            .init(pose: .idle, ticks: 2),
            .init(pose: .armUp, fixedFine: Fx.shield(start.0, start.1, R: 24), ticks: 2),
            .init(pose: .armUp, fixedFine: Fx.shield(start.0, start.1, R: 24), rotate: -6, ticks: 1),
            .init(pose: .armOut, fixedFine: toCamera(0.15, spin: 30), rotate: 6, ticks: 1, sound: "whoosh"),
            .init(pose: .armOut, fixedFine: toCamera(0.4, spin: 80), ticks: 1),
            .init(pose: .idle, fixedFine: toCamera(0.7, spin: 140), ticks: 1),
            .init(pose: .idle, fixedFine: toCamera(1.0, spin: 200), ticks: 1),
            .init(pose: .blink, dx: -1, fixedFine: Fx.flash(hit.0, hit.1, R: 78) + Fx.cracks(hit.0, hit.1, seed: 3, length: 56), ticks: 1, caption: "CLANG!", sound: "clang"),
            .init(pose: .idle, dx: 1, fixedFine: Fx.cracks(hit.0, hit.1, seed: 3, length: 56) + Fx.shield(hit.0, hit.1, R: 62, spin: 210) + Fx.sparks(hit.0, hit.1, seed: 9, radius: 30), ticks: 1),
            .init(pose: .lookRight, fixedFine: Fx.cracks(hit.0, hit.1, seed: 3, length: 56).filter { ($0.0 + $0.1) % 2 == 0 } + back(0.25, target: catchP, spin: 260), ticks: 1),
            .init(pose: .land, fixedFine: back(0.5, target: catchP, spin: 310), ticks: 1),
            .init(pose: .land, fixedFine: back(0.7, target: catchP, spin: 360), ticks: 1),
            .init(pose: .cheer, dy: -3, fixedFine: back(0.85, target: catchP, spin: 400), rotate: -90, ticks: 1, sound: "boing"),
            .init(pose: .cheer, dy: -6, fixedFine: back(0.93, target: catchP, spin: 440), rotate: -180, ticks: 1, sound: "whoosh"),
            .init(pose: .cheer, dy: -7, fixedFine: back(0.97, target: catchP, spin: 480), rotate: -270, ticks: 1),
            .init(pose: .armUp, dy: -6, fixedFine: Fx.shield(catchP.0, catchP.1, R: 24) + Fx.ring(catchP.0, catchP.1, 30, 2.0, "w"), ticks: 1, sound: "catch"),
            .init(pose: .armUp, dy: -6, fixedFine: Fx.shield(catchP.0, catchP.1, R: 24), ticks: 1),
            .init(pose: .armUp, dy: -3, fixedFine: Fx.shield(fistUp(0, -3).0, fistUp(0, -3).1, R: 24), ticks: 1),
            .init(pose: .land, fixed: Px.dust(1), fixedFine: Fx.shield(Anchor.at(A.fistCrouch).0, Anchor.at(A.fistCrouch).1, R: 24), ticks: 1, sound: "thud"),
            .init(pose: .land, fixed: Px.dust(2), fixedFine: Fx.shield(Anchor.at(A.fistCrouch).0, Anchor.at(A.fistCrouch).1, R: 24), ticks: 2),
            .init(pose: .land, fixedFine: Fx.shield(Anchor.at(A.fistCrouch).0, Anchor.at(A.fistCrouch).1, R: 24), ticks: 1),
            .init(pose: .armUp, fixedFine: Fx.shield(start.0, start.1, R: 24), ticks: 3),
            .init(pose: .idle, ticks: 1),
        ]
        return steps
    }())

    /// Civil War: Iron Man fires a sustained repulsor at Cap's shield; Cap braces, then throws the shield and knocks him out of frame,
    /// catches it back and looks at the camera. "I could do this all day."
    static let rogersCivilWar = Trick(id: "civilwar", name: "Civil War standoff", characterID: "rogers", keywords: ["civil war", "stay down", "duel", "iron man fight", "standoff"], steps: {
        let f = Double(SpriteConst.f)
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let W = Double(SpriteConst.fineCanvasWidth)
        let stark = Characters.get("stark")
        let capDx = -14
        let capX = ox + f * Double(capDx)                                     // Cap's sprite left edge (canvas)
        let AC = Characters.get("rogers").anchors, AS = stark.anchors
        let shieldC = (oy + Double(AC.handOut.0) + 2, capX + Double(AC.handOut.1) + 6)   // shield held out toward Iron Man
        let R = 24.0
        func ironman(_ x: Double, pose: Pose = .armOut, tilt: Double = 0) -> [Pixel] {
            let px = Fx.guest(stark, pose: pose, row: Int(oy), col: Int(x), flipH: true, remap: Fx.starkGuestMap)
            return tilt == 0 ? px : Fx.rotate(px, degrees: tilt, pivot: (oy + 96, x + 40))
        }
        let imX = W - 84
        let palm = (oy + Double(AS.handOut.0) + 0.5, imX + Double(SpriteConst.fineWidth - 1 - AS.handOut.1) - 4)   // flipped arm-out hand
        let contact = (shieldC.0 - 2, shieldC.1 + R + 1)
        func beam(_ phase: Int, size: Double) -> [Pixel] {
            Fx.energyBeam(palm.0, from: palm.1, to: contact.1 + 6, phase: phase, head: false, warm: true)
                + Fx.glare(contact.0, contact.1 + 2, size: size, seed: phase, sprayDir: -1)
        }
        let shieldFront = Fx.shield(shieldC.0, shieldC.1, R: R)
        let im = ironman(imX)
        let imIdle = ironman(imX, pose: .lookLeft)
        func fistUp(_ dx: Int, _ dy: Int) -> (Double, Double) { Anchor.at(AC.fistUp, dx: dx, dy: dy) }
        let capFist = fistUp(capDx, 0)
        func fly(_ x: Double, _ y: Double, spin: Double, dirX: Double) -> [Pixel] {
            let wobble = 0.24 + 0.14 * abs(sin(spin * .pi / 180 * 0.8))
            return Fx.streaks(y, x, dirX: dirX, dirY: 0, length: 24, R: R) + Fx.shield(y, x, R: R, spin: spin, squash: wobble, tilt: dirX > 0 ? 4 : -4)
        }
        let imChest = (oy + Double(AS.chest.0), imX + 40)
        var steps: [TrickStep] = [
            .init(pose: .lookRight, fixedFine: imIdle, ticks: 2),
            .init(pose: .armUp, dx: -7, fixedFine: imIdle + Fx.shield(fistUp(-7, 0).0, fistUp(-7, 0).1, R: R), ticks: 1),
            .init(pose: .armUp, dx: capDx, fixedFine: im + Fx.shield(capFist.0, capFist.1, R: R), ticks: 2),
            .init(pose: .angry, dx: capDx, fixedFine: im + shieldFront, ticks: 2, caption: "Stay down. Final warning."),
        ]
        for st in 0..<4 { steps.append(.init(pose: .angry, dx: capDx, fixedFine: im + Fx.charge(palm.0, palm.1, stage: st) + shieldFront, ticks: 1, sound: st == 0 ? "charge" : nil)) }
        steps += [
            .init(pose: .angry, dx: capDx - 1, fixedFine: im + shieldFront + beam(0, size: 6), rotate: -3, ticks: 1, sound: "blast"),
            .init(pose: .angry, dx: capDx, fixedFine: im + shieldFront + beam(1, size: 9), rotate: -4, ticks: 1),
            .init(pose: .angry, dx: capDx - 1, fixedFine: im + shieldFront + beam(2, size: 12), rotate: -5, ticks: 1, sound: "spark"),
            .init(pose: .angry, dx: capDx, fixedFine: im + shieldFront + beam(3, size: 14), rotate: -5, ticks: 1),
            .init(pose: .angry, dx: capDx - 1, fixedFine: im + shieldFront + beam(4, size: 15), rotate: -6, ticks: 1, sound: "spark"),
            .init(pose: .angry, dx: capDx, fixedFine: im + shieldFront + beam(5, size: 14), rotate: -5, ticks: 1, sound: "hiss"),
            .init(pose: .idle, dx: capDx, fixedFine: im + shieldFront + Fx.energyBeam(palm.0, from: palm.1, to: contact.1 + 20, phase: 6, head: false, thin: true, warm: true) + Fx.glare(contact.0, contact.1 + 2, size: 8, seed: 6, sprayDir: -1), rotate: -2, ticks: 1),
            .init(pose: .idle, dx: capDx, fixedFine: im + shieldFront + Fx.steam(palm.0, palm.1, phase: 0), ticks: 2),
            .init(pose: .armUp, dx: capDx, fixedFine: im + Fx.shield(capFist.0, capFist.1, R: R), rotate: -8, ticks: 2),                       // wind-up
            .init(pose: .armOut, dx: capDx, fixedFine: im + fly(capX + 110, shieldC.0 - 2, spin: 40, dirX: 1), rotate: 8, ticks: 1, sound: "whoosh"),
            .init(pose: .armOut, dx: capDx, fixedFine: im + fly(capX + 150, shieldC.0 - 4, spin: 100, dirX: 1), ticks: 1),
            .init(pose: .lookRight, dx: capDx, fixedFine: im + fly(imX - 10, shieldC.0 - 2, spin: 160, dirX: 1), ticks: 1),
            .init(pose: .lookRight, dx: capDx, fixedFine: ironman(imX + 8, tilt: 12) + Fx.shield(imChest.0, imChest.1 - 22, R: R, spin: 200, squash: 0.5, tilt: 85) + Fx.impact(imChest.0, imChest.1 - 8, seed: 71), ticks: 1, caption: "CLANG!", sound: "clang"),
            .init(pose: .lookRight, dx: capDx, fixedFine: ironman(imX + 30, tilt: 35) + fly(imX - 40, shieldC.0 - 10, spin: 250, dirX: -1) + Fx.sparks(imChest.0, imChest.1 + 10, seed: 72, radius: 14), ticks: 1, sound: "thud"),
            .init(pose: .lookRight, dx: capDx, fixedFine: ironman(imX + 62, tilt: 65) + fly(imX - 90, shieldC.0 - 18, spin: 300, dirX: -1), ticks: 1),
            .init(pose: .lookRight, dx: capDx, fixedFine: ironman(imX + 100, tilt: 95) + fly(capX + 130, shieldC.0 - 24, spin: 350, dirX: -1), ticks: 1),
            .init(pose: .armUp, dx: capDx, fixedFine: Fx.shield(capFist.0, capFist.1, R: R) + Fx.ring(capFist.0, capFist.1, R + 6, 2.0, "w"), ticks: 1, sound: "catch"),
            .init(pose: .armUp, dx: capDx, fixedFine: Fx.shield(capFist.0, capFist.1, R: R), ticks: 2),
            .init(pose: .idle, dx: capDx, fineOverlay: Fx.shield(60, 40, R: R), ticks: 4, caption: "I could do this all day."),
            .init(pose: .idle, dx: -8, ticks: 1), .init(pose: .idle, dx: -3, ticks: 1), .init(pose: .happy, ticks: 2),
        ]
        return steps
    }())

    static let rogersBlock = Trick(id: "block", name: "Shield block", characterID: "rogers", keywords: ["block", "defend", "brace"], steps: {
        let front = Fx.shield(60, 40)                 // held in front of the torso
        func hit(_ seed: Int) -> [Pixel] { Fx.toCanvas(Fx.sparks(52, 62, seed: seed)) }
        let hit3 = hit(13) + hit(14)
        let steps: [TrickStep] = [
            .init(pose: .lookRight, ticks: 2),
            .init(pose: .idle, fineOverlay: front, ticks: 2, sound: "whoosh"),
            .init(pose: .idle, dx: -1, fineOverlay: front, fixedFine: hit(11), ticks: 1, sound: "spark"),
            .init(pose: .idle, fineOverlay: front, ticks: 1),
            .init(pose: .idle, dx: -1, fineOverlay: front, fixedFine: hit(12), ticks: 1, sound: "spark"),
            .init(pose: .idle, fineOverlay: front, ticks: 1),
            .init(pose: .idle, dx: -1, fineOverlay: front, fixedFine: hit3, ticks: 1, sound: "spark"),
            .init(pose: .idle, fineOverlay: front, ticks: 3, caption: "Is that all you've got?"),
            .init(pose: .armOut, fineOverlay: Fx.shield(56, 84), ticks: 2),
            .init(pose: .idle, ticks: 1), .init(pose: .happy, ticks: 2),
        ]
        return steps
    }())

    // Spider-Man ----------------------------------------------------------

    /// Webs the ceiling straight above him, climbs, hangs by one hand, scrolls his phone in the other, drops it,
    /// webs it back mid-fall, pockets it, lowers himself and lands normally.
    static let parkerSwing = Trick(id: "web", name: "Web hang", characterID: "parker", keywords: ["web", "hang", "swing", "ceiling", "phone"], steps: {
        let f = Double(SpriteConst.f)
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let A = Characters.get("parker").anchors
        let fistX = ox + Double(A.fistUp.1) + 0.5                          // raised (right) fist column
        func fist(_ dy: Int) -> (Double, Double) { Anchor.at(A.fistUp, dy: dy) }
        let anchor = (0.0, fistX)
        func thread(_ dy: Int, frac: Double = 1) -> [Pixel] {
            let p = fist(dy)
            return Fx.thick(p.0, p.1, p.0 + (anchor.0 - p.0) * frac, anchor.1, 1.7, "w") + (frac >= 1 ? Fx.disc(anchor.0 + 1, anchor.1, 3.5, "w") : [])
        }
        let hangDy = -10                                                 // dangling: feet well above the ground, fist near the ceiling
        let hangThread = thread(hangDy)
        let leftFist = Anchor.at(Anchor.flipped(A.handMouth), dy: hangDy)   // mirrored drink arm: fist beside the left cheek
        let pivot = (anchor.1, anchor.0)
        func phoneInHand(_ ph: Int) -> [Pixel] { Fx.phoneSide(Int(leftFist.0) - 13, Int(leftFist.1) - 6, phase: ph, glowRight: true) }
        // falling phone: tumbles below the hand, then comes back up on a web
        func falling(_ k: Int) -> (Double, Double) { (leftFist.0 + 12 + Double(k * k) * 9, leftFist.1 - 4 - Double(k) * 3) }
        func phoneFall(_ k: Int) -> [Pixel] {
            let p = falling(k)
            return Fx.phoneSide(Int(p.0), Int(p.1), phase: k, glowRight: k % 2 == 0, horizontal: k % 2 == 1)
        }
        func catchWeb(_ k: Int, frac: Double = 1) -> [Pixel] {
            let p = falling(k)
            return Fx.thick(leftFist.0, leftFist.1, leftFist.0 + (p.0 + 3 - leftFist.0) * frac, leftFist.1 + (p.1 + 2 - leftFist.1) * frac, 1.5, "w")
        }
        func pullBack(_ t: Double) -> [Pixel] {
            let far = falling(3)
            let p = (far.0 + (leftFist.0 - 13 - far.0) * t, far.1 + (leftFist.1 - 6 - far.1) * t)
            return Fx.thick(leftFist.0, leftFist.1, p.0 + 3, p.1 + 2, 1.5, "w") + Fx.phoneSide(Int(p.0), Int(p.1), phase: Int(t * 4), glowRight: true)
        }
        var steps: [TrickStep] = [
            .init(pose: .lookLeft, ticks: 1), .init(pose: .lookRight, ticks: 1),
            .init(pose: .armUp, ticks: 1),
            .init(pose: .armUp, fixedFine: thread(0, frac: 0.5), ticks: 1, sound: "thwip"),
            .init(pose: .armUp, fixedFine: thread(0), ticks: 2, sound: "splat"),
            // climb
            .init(pose: .cheer, dy: -3, fixedFine: thread(-3), ticks: 1, caption: "Cardio, but vertical."),
            .init(pose: .armUp, dy: -6, fixedFine: thread(-6), ticks: 1),
            .init(pose: .cheer, dy: -8, fixedFine: thread(-8), ticks: 1),
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, ticks: 1),
            // hang by one hand, small sway
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, rotate: 5, pivot: pivot, ticks: 1),
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, rotate: -4, pivot: pivot, ticks: 1),
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, rotate: 2, pivot: pivot, ticks: 1),
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, ticks: 2, caption: "Just hangin' out."),
            .init(pose: .hangPhone, dy: hangDy, fixedFine: hangThread + phoneInHand(0), ticks: 2, sound: "beep"),
        ]
        let captions: [Int: String] = [1: "Upside… no wait, sideways. The feed still loads. Priorities.", 6: "Ooh. Mr. Stark posted again."]
        for ph in 1..<9 {
            steps.append(.init(pose: .hangPhone, dy: hangDy, fixedFine: hangThread + phoneInHand(ph), ticks: 1, caption: captions[ph], sound: ph % 3 == 0 ? "pop" : nil))
        }
        steps += [
            // slips out of his hand
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + phoneFall(0), ticks: 1, caption: "No no no—"),
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + phoneFall(1), ticks: 1),
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + phoneFall(2) + catchWeb(2, frac: 0.5), ticks: 1, sound: "thwip"),
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + phoneFall(3) + catchWeb(3), ticks: 1, sound: "splat"),
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + pullBack(0.35), ticks: 1, sound: "whoosh"),
            .init(pose: .hangPhoneOff, dy: hangDy, fixedFine: hangThread + pullBack(0.7), ticks: 1),
            .init(pose: .hangPhone, dy: hangDy, fixedFine: hangThread + phoneInHand(2), ticks: 2, caption: "Got it. Nobody saw that."),
            .init(pose: .armUp, dy: hangDy, fixedFine: hangThread, ticks: 1),                                   // pockets it
            // lowers himself down the thread and lands normally
            .init(pose: .cheer, dy: -7, fixedFine: thread(-7), ticks: 1),
            .init(pose: .armUp, dy: -4, fixedFine: thread(-4), ticks: 1),
            .init(pose: .cheer, dy: -2, fixedFine: thread(-2), ticks: 1),
            .init(pose: .armUp, dy: 0, fixedFine: thread(0), ticks: 1),
            .init(pose: .idle, ticks: 1),
            .init(pose: .happy, ticks: 2),
        ]
        return steps
    }())

    static let parkerBackflip = Trick(id: "backflip", name: "Backflip", characterID: "parker", keywords: ["backflip", "flip", "somersault"], steps: {
        var steps: [TrickStep] = [
        .init(pose: .idle, ticks: 1), .init(pose: .land, ticks: 2),
        .init(pose: .idle, dy: -3, rotate: 0, ticks: 1, sound: "boing"),
        .init(pose: .cheer, dy: -6, rotate: -70, ticks: 1, sound: "whoosh"),
        .init(pose: .cheer, dy: -8, rotate: -150, ticks: 1),
        .init(pose: .cheer, dy: -8, rotate: -210, ticks: 1),
        .init(pose: .cheer, dy: -6, rotate: -280, ticks: 1),
        .init(pose: .idle, dy: -3, rotate: -335, ticks: 1),
        ]
        steps += landing(caption: "Whoo! Nailed it.")
        steps.append(.init(pose: .happy, ticks: 2))
        return steps
    }())

    /// Airport team-up (Civil War): Spidey webs Cap's legs, yanks his shield away on a web, then swings it back at him
    /// exactly as Iron Man's repulsor lands; Cap tumbles off the frame, Iron Man rockets away, Spidey backflips into a landing.
    static let parkerTeamUp = Trick(id: "teamup", name: "Airport team-up", characterID: "parker", keywords: ["team up", "teamup", "airport", "big fan", "web cap", "civil war"], steps: {
        let oy = Double(SpriteConst.fineSpriteY), ox = Double(SpriteConst.fineSpriteX)
        let stark = Characters.get("stark"), rogers = Characters.get("rogers")
        let R = 24.0
        let capX = 190.0
        let AC = rogers.anchors, AS = stark.anchors, AP = Characters.get("parker").anchors
        let capChest = (oy + Double(AC.chest.0), capX + 40), capFeet = (oy + 96, capX + 40)
        func cap(_ dx: Double = 0, dy: Double = 0, tilt: Double = 0) -> [Pixel] {
            let px = Fx.guest(rogers, pose: .angry, row: Int(oy + dy), col: Int(capX + dx), remap: Fx.rogersGuestMap)
            return tilt == 0 ? px : Fx.rotate(px, degrees: tilt, pivot: (capFeet.0 + dy, capFeet.1 + dx))
        }
        func ironman(_ dy: Double, phase: Int, big: Bool = false) -> [Pixel] {
            let body = Fx.guest(stark, pose: .armOut, row: Int(dy), col: 0, remap: Fx.starkGuestMap)
            let len: Double = big ? 22 : 13
            return body + Fx.flame(95 + dy, 30.5, length: len, halfW: 6, phase: phase) + Fx.flame(95 + dy, 49.5, length: len, halfW: 6, phase: phase + 1)
                + Fx.flame(Double(AS.handDown.0) + 3 + dy, Double(SpriteConst.fineWidth - 1 - AS.handDown.1) + 0.5, length: len * 0.45, halfW: 3.5, phase: phase + 2)
        }
        let palm = (Double(AS.handOut.0) + 0.5, Double(AS.handOut.1) + 5.5)
        let beamAngle = atan2(-(capChest.0 - palm.0), capChest.1 - palm.1) * 180 / .pi
        let beamLen = ((capChest.0 - palm.0) * (capChest.0 - palm.0) + (capChest.1 - palm.1) * (capChest.1 - palm.1)).squareRoot()
        func beam(_ frac: Double, phase: Int, head: Bool = true, thin: Bool = false) -> [Pixel] {
            Fx.beamAngled(palm.0, palm.1, angle: beamAngle, length: beamLen * frac, phase: phase, head: head, thin: thin)
        }
        // Spidey's hands (canvas): arm-out and raised fist
        let handOut = Anchor.at(AP.handOut, dc: 5), fist = Anchor.at(AP.fistUp)
        let legs = (oy + 80, capX + 40)
        func web(_ from: (Double, Double), _ to: (Double, Double), _ frac: Double = 1) -> [Pixel] {
            Fx.thick(from.0, from.1, from.0 + (to.0 - from.0) * frac, from.1 + (to.1 - from.1) * frac, 1.6, "w")
        }
        var bands: [Pixel] = []
        for r in [oy + 74, oy + 80, oy + 86, oy + 92] { bands += Fx.thick(r - 1.5, capX + 22, r + 1.5, capX + 58, 2.4, "w") }
        bands += Fx.thick(oy + 72, capX + 24, oy + 94, capX + 56, 1.4, "w") + Fx.thick(oy + 72, capX + 56, oy + 94, capX + 24, 1.4, "w")
        let shieldHome = (capChest.0, capChest.1)                                          // held in front of Cap's chest
        func shieldAt(_ p: (Double, Double), squash: Double = 1, tilt: Double = 0, spin: Double = 0) -> [Pixel] { Fx.shield(p.0, p.1, R: R, spin: spin, squash: squash, tilt: tilt) }
        func lerp(_ a: (Double, Double), _ b: (Double, Double), _ t: Double) -> (Double, Double) { (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t) }
        let pullTilt = atan2(fist.0 - shieldHome.0, fist.1 - shieldHome.1) * 180 / .pi
        func pulled(_ t: Double) -> [Pixel] {
            let p = lerp(shieldHome, fist, t)
            return web(fist, p) + shieldAt(p, squash: 0.35 + 0.15 * sin(t * .pi), tilt: pullTilt, spin: t * 300)
        }
        // swing back: arc from Spidey's fist over the top to Cap's chest
        func swing(_ t: Double) -> (Double, Double) {
            let mid = (oy - 10, (fist.1 + capChest.1) / 2)
            let a = lerp(fist, mid, t), b = lerp(mid, capChest, t)
            return lerp(a, b, t)
        }
        func swung(_ t: Double, spidRot: Double) -> [Pixel] {
            let p = swing(t), q = swing(max(0, t - 0.15))
            let tilt = atan2(p.0 - q.0, p.1 - q.1) * 180 / .pi
            return web(fist, p) + Fx.streaks(p.0, p.1, dirX: p.1 - q.1, dirY: p.0 - q.0, length: 22, R: R) + shieldAt(p, squash: 0.32, tilt: tilt, spin: t * 500)
        }
        func knocked(_ k: Int) -> [Pixel] {
            switch k {
            case 0: return cap(12, dy: -4, tilt: 18) + Fx.shift(bands, -4, 12) + shieldAt((capChest.0 - 8, capChest.1 + 4), squash: 0.6, tilt: 70) + Fx.impact(capChest.0, capChest.1 - 6, seed: 81) + Fx.flash(capChest.0, capChest.1, R: 30)
            case 1: return cap(56, dy: -34, tilt: 55) + shieldAt((capChest.0 - 40, capChest.1 + 52), squash: 0.4, tilt: 30, spin: 120) + Fx.sparks(capChest.0 - 20, capChest.1 + 30, seed: 82, radius: 12)
            default: return cap(104, dy: -78, tilt: 100) + shieldAt((capChest.0 - 80, capChest.1 + 100), squash: 0.5, tilt: 60, spin: 240)
            }
        }
        let scene0 = cap() + shieldAt(shieldHome)
        var steps: [TrickStep] = [
            .init(pose: .lookRight, fixedFine: scene0 + ironman(0, phase: 0), ticks: 2),
            .init(pose: .lookRight, fixedFine: scene0 + ironman(0, phase: 1), ticks: 2, caption: "Hey, Cap! Big fan!"),
            // 1) legs
            .init(pose: .armOut, fixedFine: scene0 + ironman(0, phase: 2), ticks: 1),
            .init(pose: .armOut, fixedFine: scene0 + ironman(0, phase: 3) + web(handOut, legs, 0.5), ticks: 1, sound: "thwip"),
            .init(pose: .armOut, fixedFine: scene0 + ironman(0, phase: 4) + web(handOut, legs), ticks: 1, sound: "splat"),
            .init(pose: .armOut, fixedFine: scene0 + bands + ironman(0, phase: 5), ticks: 1),
            // 2) shield
            .init(pose: .armUp, fixedFine: scene0 + bands + ironman(0, phase: 6) + web(fist, shieldHome, 0.5), ticks: 1, sound: "thwip"),
            .init(pose: .armUp, fixedFine: scene0 + bands + ironman(0, phase: 7) + web(fist, shieldHome), ticks: 1, sound: "splat"),
            .init(pose: .armUp, fixedFine: cap(0, tilt: -6) + Fx.rotate(bands, degrees: -6, pivot: capFeet) + ironman(0, phase: 8) + pulled(0.3), ticks: 1, sound: "whoosh"),
            .init(pose: .armUp, fixedFine: cap(0, tilt: -3) + Fx.rotate(bands, degrees: -3, pivot: capFeet) + ironman(0, phase: 9) + pulled(0.65), ticks: 1),
            .init(pose: .armUp, fixedFine: cap() + bands + ironman(0, phase: 10) + pulled(1.0), ticks: 2, caption: "Thanks for the shield, Cap!"),
            // 3) Iron Man charges while Spidey winds up
            .init(pose: .armUp, fixedFine: cap() + bands + ironman(0, phase: 11) + Fx.charge(palm.0, palm.1, stage: 1) + web(fist, (fist.0 - 6, fist.1 - 20)) + shieldAt((fist.0 - 6, fist.1 - 20), squash: 0.5, tilt: -30), rotate: -12, ticks: 1, sound: "charge"),
            .init(pose: .armUp, fixedFine: cap() + bands + ironman(0, phase: 12) + Fx.charge(palm.0, palm.1, stage: 3) + web(fist, (fist.0 - 10, fist.1 - 34)) + shieldAt((fist.0 - 10, fist.1 - 34), squash: 0.45, tilt: -40), rotate: -22, ticks: 1),
            // 4) beam + swing land together
            .init(pose: .armUp, fixedFine: cap() + bands + ironman(0, phase: 13) + beam(0.45, phase: 0) + swung(0.35, spidRot: 20), rotate: 20, ticks: 1, sound: "blast"),
            .init(pose: .armUp, fixedFine: cap() + bands + ironman(0, phase: 14) + beam(0.8, phase: 1) + swung(0.7, spidRot: 50), rotate: 50, ticks: 1, sound: "whoosh"),
            .init(pose: .armOut, fixedFine: ironman(0, phase: 15) + beam(0.96, phase: 2, head: false) + knocked(0), rotate: 30, ticks: 1, caption: "Whoa!", sound: "clang"),
            .init(pose: .lookRight, fixedFine: ironman(0, phase: 16) + beam(0.6, phase: 3, head: false, thin: true) + knocked(1), ticks: 1, sound: "thud"),
            .init(pose: .lookRight, fixedFine: ironman(-6, phase: 17, big: true) + knocked(2), ticks: 1),
            // 5) Iron Man leaves
            .init(pose: .lookLeft, fixedFine: ironman(-28, phase: 18, big: true), ticks: 1, caption: "Mr. Stark: \u{201C}Nice work, kid.\u{201D}", sound: "thruster"),
            .init(pose: .lookLeft, fixedFine: ironman(-60, phase: 19, big: true), ticks: 1),
            .init(pose: .lookLeft, fixedFine: ironman(-100, phase: 20, big: true), ticks: 1),
            // 6) backflip + landing
            .init(pose: .land, ticks: 2),
            .init(pose: .idle, dy: -3, ticks: 1, sound: "boing"),
            .init(pose: .cheer, dy: -6, rotate: -70, ticks: 1, sound: "whoosh"),
            .init(pose: .cheer, dy: -8, rotate: -150, ticks: 1),
            .init(pose: .cheer, dy: -8, rotate: -210, ticks: 1),
            .init(pose: .cheer, dy: -6, rotate: -280, ticks: 1),
            .init(pose: .idle, dy: -3, rotate: -335, ticks: 1),
        ]
        steps += landing(caption: "Thanks, Mr. Stark!")
        steps.append(.init(pose: .happy, ticks: 2))
        return steps
    }())

    /// Webs a coffee mug on the right, reels it in, holds it up.
    static let parkerPull = Trick(id: "pull", name: "Web pull", characterID: "parker", keywords: ["pull", "grab", "fetch", "mug", "coffee"], steps: {
        let hand = Anchor.at(Characters.get("parker").anchors.handOut, dc: 4)                     // arm-out hand, canvas coords
        let ground = SpriteConst.fineSpriteY + SpriteConst.fineHeight - 2                          // mug sits on the floor
        let far = SpriteConst.fineCanvasWidth - 40                                                 // mug's left edge at the start
        func thread(toCol: Int) -> [Pixel] { Fx.thick(hand.0, hand.1, Double(ground - 14), Double(toCol) + 30, 1.6, "w") }   // web to the handle
        func mugAt(_ col: Int, thread t: Bool) -> [Pixel] { Fx.mug(ground, col) + (t ? thread(toCol: col) : []) }
        let handX = Int(hand.1)
        let cols = [far, far - 26, far - 52, far - 78, handX + 6]
        let held = Fx.mug(Int(hand.0) - 22, Int(hand.1) - 16, handleLeft: false, steam: true)   // raised in the fist, beside the head
        var steps: [TrickStep] = [
            .init(pose: .lookRight, ticks: 2),
            .init(pose: .lookRight, fixedFine: mugAt(far, thread: false), ticks: 3, caption: "Ooh. Is that coffee?"),
            .init(pose: .armOut, fixedFine: mugAt(far, thread: false), ticks: 1),
            .init(pose: .armOut, fixedFine: mugAt(far, thread: true), ticks: 1, sound: "thwip"),
            .init(pose: .armOut, fixedFine: mugAt(far, thread: true), ticks: 2, sound: "splat"),
        ]
        for (i, c) in cols.enumerated() {
            steps.append(.init(pose: .armOut, dx: i % 2 == 0 ? -1 : 0, fixedFine: mugAt(c, thread: true), rotate: -3, ticks: 1, sound: i == 0 ? "whoosh" : nil))
        }
        steps += [
            .init(pose: .armUp, fixedFine: held, ticks: 3, caption: "Mine now.", sound: "pop"),
            .init(pose: .armUp, fixedFine: held, ticks: 2),
            .init(pose: .happy, ticks: 2),
        ]
        return steps
    }())

    // Wolverine -----------------------------------------------------------

    /// Portrait close-up, eyes narrow, then claws burst into frame.
    static let loganCloseup = Trick(id: "closeup", name: "Close-up SNIKT", characterID: "logan", keywords: ["claws", "snikt", "close up", "closeup", "face"], steps: {
        func clawsInFrame(_ rise: Int) -> [Pixel] {
            var out: [Pixel] = []
            let bottom = Double(SpriteConst.fineCanvasHeight)
            let W = Double(SpriteConst.fineCanvasWidth)
            for (x, sgn) in [(W * 0.30, 1.0), (W * 0.70, -1.0)] {
                for k in -1...1 {
                    let bx = x + Double(k) * 9 * sgn
                    out += Fx.thick(bottom, bx, bottom - Double(rise), bx + Double(k) * 3 * sgn, 2.6, "y")
                }
                out += Fx.disc(bottom - Double(rise) * 0.2 + 2, x, 7, "s")   // fist silhouette (blue glove)
            }
            return out
        }
        let c18 = clawsInFrame(18), c44 = clawsInFrame(44)
        let steps: [TrickStep] = [
            .init(pose: .idle, ticks: 2),
            .init(pose: .idle, closeup: true, ticks: 3, sound: "whoosh"),
            .init(pose: .lookLeft, closeup: true, ticks: 3),
            .init(pose: .lookRight, closeup: true, ticks: 3),
            .init(pose: .blink, closeup: true, ticks: 2),
            .init(pose: .idle, fixedFine: c18, closeup: true, ticks: 1, caption: "SNIKT.", sound: "snikt"),
            .init(pose: .idle, fixedFine: c44, closeup: true, ticks: 4),
            .init(pose: .idle, fixedFine: c44, closeup: true, ticks: 2),
            .init(pose: .clawsUp, ticks: 3),
            .init(pose: .idle, ticks: 2),
        ]
        return steps
    }())

    /// Low wolf crouch, claws wide, growls, prowls; rises into two ground-level slashes. No jumping.
    static let loganWolf = Trick(id: "wolf", name: "Wolf crouch", characterID: "logan", keywords: ["wolf", "crouch", "prowl", "growl", "berserk"], steps: {
        let AL = Characters.get("logan").anchors
        let slashR = Fx.toCanvas(Fx.slashX(Double(AL.handOut.0) - 4, 96, size: 12), dx: 1)
        let slashL = Fx.toCanvas(Fx.slashX(Double(AL.handOut.0) - 4, -16, size: 12), dx: -1)
        let clawsL = Fx.mirror(ArmParts.clawsOut)
        let steps: [TrickStep] = [
            .init(pose: .lookLeft, ticks: 2), .init(pose: .lookRight, ticks: 2),
            .init(pose: .wolf, ticks: 3, caption: "Grrr.", sound: "snikt"),
            .init(pose: .wolf, dx: -1, ticks: 2), .init(pose: .wolf, dx: 1, ticks: 2), .init(pose: .wolf, ticks: 2),
            .init(pose: .clawsUp, ticks: 2, sound: "growl"),
            .init(pose: .armOut, dx: 1, fineOverlay: ArmParts.clawsOut, fixedFine: slashR, ticks: 2, sound: "whoosh"),
            .init(pose: .armOut, dx: -1, flipH: true, fineOverlay: clawsL, fixedFine: slashL, ticks: 2, sound: "whoosh"),
            .init(pose: .clawsUp, ticks: 2, caption: "Bub."),
            .init(pose: .idle, ticks: 2),
        ]
        return steps
    }())

    /// Close-up: a bill is held up in front of his face, claws come up, one slash, the paper falls in two. "Yeah. Feels good now."
    static let loganPaper = Trick(id: "paper", name: "Shred the bill", characterID: "logan", keywords: ["paper", "tear", "shred", "bill", "rip"], steps: {
        let W = Double(SpriteConst.fineCanvasWidth), H = Double(SpriteConst.fineCanvasHeight)
        let pTop = Int(H) - 66, pLeft = Int(W / 2) - 30
        let glove = Fx.disc(Double(pTop + 44), Double(pLeft + 6), 9.5, "s") + Fx.disc(Double(pTop + 44), Double(pLeft + 6), 6, "s")
        func clawsFromRight(_ rise: Double) -> [Pixel] {
            var out: [Pixel] = []
            let bx = W * 0.72
            for k in -1...1 {
                let x = bx + Double(k) * 9
                out += Fx.thick(H, x, H - rise, x + Double(k) * 3, 2.6, "y")
            }
            return out + Fx.disc(H - rise * 0.2 + 4, bx, 8, "s")
        }
        let paper0 = Fx.paper(pTop, pLeft) + glove
        let slash = Fx.thick(Double(pTop - 6), Double(pLeft + 70), Double(pTop + 48), Double(pLeft - 8), 3.0, "w")
            + Fx.thick(Double(pTop - 2), Double(pLeft + 76), Double(pTop + 50), Double(pLeft + 2), 2.0, "y")
            + Fx.thick(Double(pTop - 10), Double(pLeft + 64), Double(pTop + 44), Double(pLeft - 14), 2.0, "y")
        let steps: [TrickStep] = [
            .init(pose: .idle, ticks: 2),
            .init(pose: .lookLeft, closeup: true, ticks: 2, sound: "whoosh"),
            .init(pose: .lookLeft, fixedFine: Fx.paper(pTop + 30, pLeft) + Fx.shift(glove, 30, 0), closeup: true, ticks: 1),          // paper rises into frame
            .init(pose: .lookLeft, fixedFine: Fx.paper(pTop + 12, pLeft) + Fx.shift(glove, 12, 0), closeup: true, ticks: 1),
            .init(pose: .lookLeft, fixedFine: paper0, closeup: true, ticks: 3, caption: "Another bill."),
            .init(pose: .idle, fixedFine: paper0, closeup: true, ticks: 2),
            .init(pose: .idle, fixedFine: paper0 + clawsFromRight(20), closeup: true, ticks: 1, sound: "snikt"),
            .init(pose: .idle, fixedFine: paper0 + clawsFromRight(48), closeup: true, ticks: 2),
            .init(pose: .blink, fixedFine: paper0 + clawsFromRight(48) + slash, closeup: true, ticks: 1, sound: "whoosh"),
            .init(pose: .idle, fixedFine: Fx.paper(pTop, pLeft, stage: 1) + glove + clawsFromRight(40), closeup: true, ticks: 1),
            .init(pose: .idle, fixedFine: Fx.paper(pTop, pLeft, stage: 2) + glove + clawsFromRight(30), closeup: true, ticks: 1),
            .init(pose: .idle, fixedFine: Fx.paper(pTop, pLeft, stage: 3) + glove, closeup: true, ticks: 2),
            .init(pose: .happy, closeup: true, ticks: 3, caption: "Yeah. Feels good now."),
            .init(pose: .idle, ticks: 2),
        ]
        return steps
    }())

    static let loganHeal = Trick(id: "heal", name: "Healing factor", characterID: "logan", keywords: ["heal", "healing", "hurt", "ouch"], steps: [
        .init(pose: .idle, ticks: 2),
        .init(pose: .idle, dx: 1, fineOverlay: Fx.wounds(phase: 0), fixedFine: Fx.toCanvas(Fx.sparks(60, 34, seed: 21, radius: 6)), ticks: 1, sound: "thud"),
        .init(pose: .blink, dx: -1, fineOverlay: Fx.wounds(phase: 0), ticks: 1),
        .init(pose: .idle, fineOverlay: Fx.wounds(phase: 0), ticks: 3, caption: "Yeah. That's gonna leave a mark. For about a minute."),
        .init(pose: .lookLeft, fineOverlay: Fx.wounds(phase: 1), ticks: 3),
        .init(pose: .lookLeft, fineOverlay: Fx.wounds(phase: 2), ticks: 3),
        .init(pose: .idle, fineOverlay: Fx.wounds(phase: 3), ticks: 2),
        .init(pose: .happy, ticks: 3, caption: "Healing factor, bub."),
    ])
}
