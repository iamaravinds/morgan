import AppKit

/// Draws a HoloFrame with Core Graphics: projector pool, lattice links, additive bloom, the core glow, depth-shaded dots
/// and the comet highlights. Coordinates are view points with the origin top-left (SwiftUI Canvas, or a flipped NSImage).
enum HologramRenderer {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func color(_ c: (Double, Double, Double), _ a: Double) -> CGColor {
        CGColor(colorSpace: space, components: [CGFloat(c.0), CGFloat(c.1), CGFloat(c.2), CGFloat(max(0, min(1, a)))])!
    }
    static func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> (Double, Double, Double) {
        (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
    }

    /// The palette shifted toward hot orange-red by `heat` (0 = untouched).
    static func heated(_ c: HoloColors, _ heat: Double) -> HoloColors {
        guard heat > 0.001 else { return c }
        var out = c
        out.dot = mix(c.dot, (1.0, 0.40, 0.18), heat)
        out.deep = mix(c.deep, (0.55, 0.07, 0.04), heat)
        out.bright = mix(c.bright, (1.0, 0.88, 0.62), heat)
        return out
    }

    /// The palette moved toward a mood's colours by `tint.amount` (0 = the character's own palette).
    static func tinted(_ c: HoloColors, _ t: HoloTint) -> HoloColors {
        guard t.isColoured else { return c }
        let p = t.palette
        var out = c
        out.dot = mix(c.dot, p.dot, t.amount)
        out.deep = mix(c.deep, p.deep, t.amount)
        out.bright = mix(c.bright, p.bright, t.amount)
        return out
    }

    static func draw(_ f: HoloFrame, colors c0: HoloColors, in ctx: CGContext) {
        guard !f.pos.isEmpty else { return }
        let c = heated(tinted(c0, f.tint), f.heat)
        ctx.saveGState()
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)

        // the pool of light the projector throws on the floor
        if let fl = f.floor, fl.alpha > 0.01, fl.rx > 0 {
            ctx.saveGState()
            ctx.translateBy(x: fl.center.x, y: fl.center.y)
            ctx.scaleBy(x: 1, y: fl.ry / fl.rx)
            if let g = CGGradient(colorsSpace: space, colors: [color(c.dot, fl.alpha), color(c.deep, fl.alpha * 0.4), color(c.deep, 0)] as CFArray, locations: [0, 0.45, 1]) {
                ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: fl.rx, options: [])
            }
            ctx.restoreGState()
        }

        ctx.setBlendMode(.plusLighter)
        // links, bucketed by opacity: eight strokes instead of a few hundred
        ctx.setLineWidth(max(0.6, 0.8 * f.px))
        ctx.setLineCap(.round)
        let buckets = (0..<8).map { _ in CGMutablePath() }
        for (a, b, al) in f.links {
            let k = min(7, Int(al * 8))
            buckets[k].move(to: f.pos[a]); buckets[k].addLine(to: f.pos[b])
        }
        let linkColor = mix(c.deep, c.dot, 0.75)
        for (k, path) in buckets.enumerated() where !path.isEmpty {
            ctx.setStrokeColor(color(linkColor, (Double(k) + 0.5) / 8))
            ctx.addPath(path); ctx.strokePath()
        }
        // Dots piled on the same spot (a swarm pouring into the notch) look like one dot but cost Core Graphics seconds
        // when they share a path with a shadow: keep at most a few per 2-pt cell.
        var cellCount: [Int: Int] = [:]
        var keep = [Bool](repeating: true, count: f.pos.count)
        if f.pos.count > 300 {
            cellCount.reserveCapacity(f.pos.count)
            for i in f.pos.indices {
                let key = Int(f.pos[i].x / 2) &* 65_536 &+ Int(f.pos[i].y / 2)
                let c = (cellCount[key] ?? 0) + 1
                cellCount[key] = c
                if c > 4 { keep[i] = false }
            }
        }
        // bloom: every dot once more, larger and soft, through a shadow blur
        let bloom = CGMutablePath()
        for i in f.pos.indices where keep[i] {
            let r = f.radius[i] * 1.5
            bloom.addEllipse(in: CGRect(x: f.pos[i].x - r, y: f.pos[i].y - r, width: 2 * r, height: 2 * r))
        }
        ctx.setShadow(offset: .zero, blur: 5 * f.px, color: color(c.dot, 0.85))
        ctx.setFillColor(color(c.dot, 0.16))
        ctx.addPath(bloom); ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        // core glow
        if let core = f.core, core.intensity > 0.01, core.radius > 0 {
            if let g = CGGradient(colorsSpace: space, colors: [color(c.bright, min(1, 0.9 * core.intensity)), color(c.dot, min(1, 0.45 * core.intensity)), color(c.deep, 0)] as CFArray, locations: [0, 0.35, 1]) {
                ctx.drawRadialGradient(g, startCenter: core.center, startRadius: 0, endCenter: core.center, endRadius: core.radius, options: [])
            }
        }

        // the dots, in depth buckets: far side deep and dim, near side bright and large
        ctx.setBlendMode(.normal)
        let steps = 5
        let paths = (0..<steps).map { _ in CGMutablePath() }
        var alphaSum = [Double](repeating: 0, count: steps), counts = [Int](repeating: 0, count: steps)
        for i in f.pos.indices where keep[i] {
            let k = min(steps - 1, max(0, Int(f.depth[i] * Double(steps))))
            let r = f.radius[i]
            paths[k].addEllipse(in: CGRect(x: f.pos[i].x - r, y: f.pos[i].y - r, width: 2 * r, height: 2 * r))
            alphaSum[k] += f.alpha[i]; counts[k] += 1
        }
        for k in 0..<steps where counts[k] > 0 {
            let d = (Double(k) + 0.5) / Double(steps)
            let col = d < 0.6 ? mix(c.deep, c.dot, d / 0.6) : mix(c.dot, c.bright, (d - 0.6) / 0.4 * 0.7)
            ctx.setFillColor(color(col, alphaSum[k] / Double(counts[k])))
            ctx.addPath(paths[k]); ctx.fillPath()
        }

        // highlights: the comet
        ctx.setBlendMode(.plusLighter)
        let hi = CGMutablePath()
        var any = false
        for i in f.pos.indices where f.highlight[i] > 0.05 {
            let r = f.radius[i] * (0.9 + 0.9 * f.highlight[i])
            hi.addEllipse(in: CGRect(x: f.pos[i].x - r, y: f.pos[i].y - r, width: 2 * r, height: 2 * r)); any = true
        }
        if any {
            ctx.setShadow(offset: .zero, blur: 6 * f.px, color: color(c.bright, 0.9))
            ctx.setFillColor(color(c.bright, 0.85))
            ctx.addPath(hi); ctx.fillPath()
        }
        ctx.restoreGState()
    }
}
