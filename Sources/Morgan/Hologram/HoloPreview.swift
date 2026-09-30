import AppKit

/// Static renderings of the hologram: the menu-bar / app icon, and the documentation sheets (`Morgan --render-holo`).
enum HoloPreview {
    /// A small lattice sphere with no simulation behind it (menu bar, app icon).
    static func staticFrame(center: CGPoint, R: Double, px: Double, count: Int, yaw: Double = 0.6) -> HoloFrame {
        var f = HoloFrame()
        f.px = px
        let pts = HoloShapes.fibonacci(count)
        let proj = pts.map { HoloShapes.tiltX(HoloShapes.rotY($0, yaw), 0.32) }
        for q in proj {
            let d = 0.5 + 0.5 * q.z
            f.pos.append(CGPoint(x: center.x + q.x * R, y: center.y - q.y * R))
            f.depth.append(d); f.radius.append(px * 1.9 * (0.65 + 0.6 * d)); f.alpha.append(0.5 + 0.5 * d); f.highlight.append(0)
        }
        for i in 0..<count {
            let near = (0..<count).filter { $0 != i }.sorted { HoloShapes.d2(pts[$0], pts[i]) < HoloShapes.d2(pts[$1], pts[i]) }.prefix(3)
            for j in near where j > i { f.links.append((i, j, 0.35 * (0.3 + 0.7 * (f.depth[i] + f.depth[j]) / 2))) }
        }
        f.core = (center, R * 0.42, 1.0)
        return f
    }

    static func icon(colors: HoloColors, size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let f = staticFrame(center: CGPoint(x: rect.midX, y: rect.midY), R: Double(size) * 0.42, px: Double(size) / 36, count: 90)
            HologramRenderer.draw(f, colors: colors, in: ctx)
            return true
        }
    }

    /// One turn of the resting sphere for the README: `.gif` for a seamless 60-frame loop, `.png` for one still.
    @MainActor static func renderBanner(to path: String, size: CGSize = CGSize(width: 1200, height: 675), frames n: Int = 60) {
        let colors = HoloColors(hex: Characters.morgan.hexPalette())
        let R = Double(size.height) * 0.30, px = R / 30
        let center = CGPoint(x: size.width / 2, y: size.height * 0.47)
        func frame(_ yaw: Double) -> HoloFrame {
            var f = staticFrame(center: center, R: R, px: px, count: 236, yaw: yaw)
            f.floor = (center: CGPoint(x: center.x, y: center.y + R * 1.55), rx: R * 0.95, ry: R * 0.2, alpha: 0.3)
            return f
        }
        func image(_ yaw: Double) -> CGImage? {
            guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: HologramRenderer.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.translateBy(x: 0, y: size.height); ctx.scaleBy(x: 1, y: -1)              // draw top-left down, like the views
            ctx.setFillColor(HologramRenderer.color((0.043, 0.063, 0.125), 1)); ctx.fill(CGRect(origin: .zero, size: size))
            HologramRenderer.draw(frame(yaw), colors: colors, in: ctx)
            return ctx.makeImage()
        }
        let url = URL(fileURLWithPath: path)
        if path.lowercased().hasSuffix(".gif") {
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, n, nil) else { return }
            CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for k in 0..<n {
                guard let img = image(Double(k) / Double(n) * 2 * .pi + 0.6) else { continue }
                CGImageDestinationAddImage(dest, img, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.06]] as CFDictionary)
            }
            CGImageDestinationFinalize(dest)
        } else if let img = image(0.6), let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
        }
    }

    // MARK: documentation sheets

    /// `id` is a trick id, or "states" for idle / talking / thinking / asleep / happy plus a row of say-glyphs.
    /// Every shape every scene uses, built once: a malformed formation crashes here rather than on the desktop.
    @MainActor static func validateAll() {
        var shapes = Set<HoloShape>([.sphere, .core, .mascot, .mobius, .wave, .glyph(.hammer), .human(.wave0), .lathe(.bell)])
        for t in HoloTricks.all + HoloMath.all + HoloMarvel.all + HoloQuotes.all + HoloActions.demo { for b in t.beats { shapes.insert(b.shape) } }
        for s in shapes where s != .shatter {
            let pts = s.isDynamic ? HoloShapes.dynamicPoints(s, n: 236, outer: 200, t: 0.5, u: 0.5) : HoloShapes.points(s, n: 236, outer: 200)
            precondition(!pts.isEmpty, "shape \(s) produced no points")
        }
    }

    /// A trick handed in from outside (a morgan_draw spec), rendered under the id "custom".
    @MainActor static var custom: HoloTrick?

    @MainActor static func render(_ id: String, to path: String) {
        let colors = HoloColors(hex: Characters.morgan.hexPalette())
        let geo = HoloGeometry.pet(expanded: true, px: 1.5)
        var cells: [(HoloFrame, String)] = []
        var t: TimeInterval = 0
        func run(_ m: HologramModel, to target: TimeInterval) -> HoloFrame {
            var f = m.advance(to: t, geo: geo)
            while t < target { t += 1.0 / 60; f = m.advance(to: t, geo: geo) }
            return f
        }
        if id.hasPrefix("text:") {
            // `--render-holo "text:9+16\\n=25|3.14" out.png`: one cell per |-separated string, "\\n" breaks a line
            for raw in id.dropFirst(5).components(separatedBy: "|") {
                let str = raw.replacingOccurrences(of: "\\n", with: "\n")
                let m = HologramModel(); t = 0; _ = run(m, to: 1.0)
                m.startTrick(HoloActions.make("g", [.text(str, 6, scale: 1.5, y: 0.3, glow: 0.6), .sphere(0.6)]), at: t); m.talking = true
                cells.append((run(m, to: t + 1.8), str.replacingOccurrences(of: "\n", with: " / ")))
            }
        } else if id == "states" {
            let states: [(String, (HologramModel) -> Void)] = [
                ("idle", { _ in }), ("talking", { $0.talking = true }), ("thinking (waiting on the LLM)", { $0.thinking = true }),
                ("asleep", { $0.sleeping = true }), ("happy", { $0.happy = true }), ("dragged", { $0.held = true }),
            ]
            for (label, setup) in states {
                let m = HologramModel(); t = 0; _ = run(m, to: 1.0); setup(m); cells.append((run(m, to: 2.6), label))
            }
            for mood in HoloMood.allCases {
                let m = HologramModel(); t = 0; m.mood = mood; _ = run(m, to: 1.0); m.talking = true
                cells.append((run(m, to: 3.0), "mood: \(mood.rawValue) (\(mood.colourName))"))
            }
            let glyphs: [(HoloShape, String)] = [(.glyph(.drop), "water"), (.clock(10, 42), "time"), (.lathe(.bell), "reminder"), (.glyph(.bulbLit), "tip / idea"),
                                                  (.glyph(.check), "done"), (.glyph(.warning), "error"), (.glyph(.newspaper), "news"), (.glyph(.branch), "git"),
                                                  (.glyph(.brain), "brain"), (.glyph(.coffee), "break"), (.text("42"), "a number it said"), (.human(.think), "a question"),
                                                  (.glyph(.helmet), "does Stark"), (.glyph(.shield), "does Cap"), (.glyph(.web), "does Spidey"), (.glyph(.claws), "does Logan"),
                                                  (.glyph(.hammer), "Mjölnir"), (.glyph(.gauntlet), "the gauntlet"), (.mobius, "Möbius strip"), (.glyph(.shield), "the shield"),
                                                  (.glyph(.claude), "Claude reports"), (.mascot, "Claude's mascot"), (.wave, "listening"), (.text("e^iπ\n= −1"), "a formula"), (.lathe(.glassFull), "3D glass"), (.lathe(.hourglass), "3D hourglass"), (.lathe(.mug), "3D mug"),
                                                  (.human(.wave0), "human: wave"), (.human(.think), "human: think"), (.human(.sit), "human: sit"), (.human(.slouch), "human: slouch"), (.torus, "torus"), (.lorenz, "Lorenz")]
            for (shape, label) in glyphs {
                let m = HologramModel(); t = 0; _ = run(m, to: 1.0)
                m.startTrick(HoloActions.make("g", HoloActions.glyphHold(shape, 6)), at: t); m.talking = true
                cells.append((run(m, to: t + 1.6), "says: \(label)"))
            }
        } else if id == "actions" || id == "quotes" || id == "marvel" {
            // one cell per scene, at the most telling moment: the middle of its longest captioned beat (or its longest beat)
            for trick in (id == "actions" ? HoloActions.demo : id == "marvel" ? HoloMarvel.all : HoloQuotes.all) {
                let m = HologramModel(); t = 0; _ = run(m, to: 1.0)
                let start = t
                m.startTrick(trick, at: start)
                let captioned = trick.beats.enumerated().filter { $0.element.caption != nil }
                let pool = captioned.isEmpty ? Array(trick.beats.enumerated()) : captioned
                let best = pool.max { $0.element.duration < $1.element.duration }!
                let before = trick.beats.prefix(best.offset).reduce(0) { $0 + $1.duration }
                let f = run(m, to: start + before + best.element.duration * 0.6)
                cells.append((f, "\(trick.name)\(best.element.caption.map { "  ·  " + $0 } ?? "")"))
            }
        } else {
            guard let trick = (id == "custom" ? HoloPreview.custom : HoloTricks.named(id)) else { fputs("no hologram trick \(id)\n", stderr); return }
            let m = HologramModel(); t = 0; _ = run(m, to: 1.0)
            let start = t
            m.startTrick(trick, at: start)
            var acc = 0.0
            for (i, b) in trick.beats.enumerated() {
                for u in [0.35, 0.85] {
                    let label = "\(i + 1)\(u < 0.5 ? "a" : "b")  \(b.caption ?? "")"
                    cells.append((run(m, to: start + acc + b.duration * u), label))
                }
                acc += b.duration
            }
        }
        let cols = 6, footer: CGFloat = 20
        let cw = geo.size.width + 8, ch = geo.size.height + footer + 8
        let rows = (cells.count + cols - 1) / cols
        let img = NSImage(size: NSSize(width: cw * CGFloat(min(cols, cells.count)), height: ch * CGFloat(rows)), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            NSColor(hex: "#05070D")!.setFill(); rect.fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.75)]
            for (k, (frame, label)) in cells.enumerated() {
                let ox = CGFloat(k % cols) * cw + 4, oy = CGFloat(k / cols) * ch + 4
                NSColor(hex: "#0B1020")!.setFill()
                NSRect(x: ox, y: oy, width: geo.size.width, height: geo.size.height).fill()
                ctx.saveGState(); ctx.translateBy(x: ox, y: oy)
                ctx.clip(to: CGRect(origin: .zero, size: geo.size))
                HologramRenderer.draw(frame, colors: colors, in: ctx)
                ctx.restoreGState()
                (label as NSString).draw(in: NSRect(x: ox + 4, y: oy + geo.size.height + 3, width: geo.size.width - 8, height: footer), withAttributes: attrs)
            }
            return true
        }
        IconRenderer.savePNG(img, to: path)
    }
}
