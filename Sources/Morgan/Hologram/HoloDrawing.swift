import AppKit

/// A drawing sent over MCP (`morgan_draw`): keyframes of dot positions, text or named shapes, each with a hold, a
/// caption, a colour and a sound. On the pet it becomes a HoloTrick (the lattice morphs through the frames); with
/// `screen` it becomes a full-screen journey (the light flies out, draws every frame, flies back).
struct HoloDrawing {
    struct Problem: Error { let why: String }
    struct Frame {
        var shape: HoloShape
        var hold: Double
        var caption: String?
        var tint: HoloTint
        var sound: String?

        /// A captioned frame stays up long enough to read it (~140 words a minute plus a moment).
        var readTime: Double { caption.map { 1.8 + 0.42 * Double($0.split(separator: " ").count) } ?? 0 }

        /// Exactly `n` points in units (sphere radius 1, y up), for the full-screen path.
        func unitPoints(_ n: Int) -> [P3] {
            switch shape {
            case .points(let set): return set.resampled(n)
            case .text(let s): return HoloShapes.sample(HoloShapes.textPath(s), n: n)
            default:
                let pts = shape.isDynamic ? HoloShapes.dynamicPoints(shape, n: n, outer: n, t: 0.8, u: 0.5) : HoloShapes.points(shape, n: n, outer: n)
                return shape.isFlat ? pts : pts.map { HoloShapes.tiltX($0, 0.32) }
            }
        }
    }
    var frames: [Frame]
    var screen = false
    var loop = 1
    var scale = 1.0

    /// Roughly how long it plays, captions paced for reading.
    var seconds: Double {
        let one = frames.reduce(0.0) { $0 + max($1.hold, $1.readTime) }
        return Double(loop) * one + (screen ? 1.8 + 0.7 * Double(frames.count * loop - 1) : 0.7)
    }

    // MARK: parsing

    static func parse(_ req: [String: Any]) -> Result<HoloDrawing, Problem> {
        guard let raw = req["frames"] as? [[String: Any]], !raw.isEmpty else { return .failure(Problem(why: "frames is required: a list of {points | text | shape, hold, caption, colour, sound}")) }
        func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }
        func str(_ v: Any?) -> String { ((v as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let base = HoloTint.parse(str(req["colour"].map { $0 } ?? req["color"])) ?? .none
        var out = HoloDrawing(frames: [])
        out.screen = (req["screen"] as? Bool) ?? (str(req["screen"]) == "true")
        out.loop = max(1, min(5, Int(num(req["loop"]) ?? 1)))
        out.scale = max(0.5, min(2.5, num(req["scale"]) ?? 1))
        for (i, f) in raw.prefix(12).enumerated() {
            let shape: HoloShape
            if let pts = f["points"] as? [[Any]] {
                switch pointSet(pts, size: (f["size"] as? [Any])?.compactMap(num)) {
                case .success(let set): shape = .points(set)
                case .failure(let p): return .failure(Problem(why: "frame \(i + 1): \(p.why)"))
                }
            } else if !str(f["text"]).isEmpty {
                let lines = str(f["text"]).components(separatedBy: "\n").prefix(3).map { String($0.prefix(8)) }
                shape = .text(lines.joined(separator: "\n"))
            } else if !str(f["shape"]).isEmpty {
                guard let s = named(str(f["shape"])) else { return .failure(Problem(why: "frame \(i + 1): unknown shape '\(str(f["shape"]))'. Try rocket, check, warning, heart, bolt, terminal, branch, globe, helix, torus, mobius, tesseract, human, human:wave, bars, clock, or send points.")) }
                shape = s
            } else {
                return .failure(Problem(why: "frame \(i + 1) needs points, text or shape"))
            }
            var sound = str(f["sound"]).lowercased()
            if !SFX.names.contains(sound) { sound = "" }
            let caption = String(str(f["caption"]).prefix(140))
            out.frames.append(Frame(shape: shape, hold: max(0.3, min(12, num(f["hold"]) ?? 2.5)), caption: caption.isEmpty ? nil : caption,
                                    tint: HoloTint.parse(str(f["colour"].map { $0 } ?? f["color"])) ?? base, sound: sound.isEmpty ? nil : sound))
        }
        return .success(out)
    }

    /// Points in the caller's box (origin top-left, y down; a third value is depth) → units, centred and fitted so the
    /// longest side spans one unit either way.
    static func pointSet(_ raw: [[Any]], size: [Double]?) -> Result<HoloPointSet, Problem> {
        var pts: [P3] = []
        for p in raw.prefix(1500) {
            let v = p.compactMap { ($0 as? NSNumber)?.doubleValue }
            guard v.count >= 2, v.allSatisfy({ $0.isFinite }) else { continue }
            pts.append(P3(v[0], v[1], v.count > 2 ? v[2] : 0))
        }
        guard pts.count >= 2 else { return .failure(Problem(why: "points needs at least two [x, y] pairs")) }
        var minX = pts.map(\.x).min()!, maxX = pts.map(\.x).max()!, minY = pts.map(\.y).min()!, maxY = pts.map(\.y).max()!
        if let s = size, s.count >= 2, s[0] > 0, s[1] > 0 { minX = 0; minY = 0; maxX = s[0]; maxY = s[1] }
        let w = maxX - minX, h = maxY - minY
        let half = max(w, h, 1e-6) / 2, cx = minX + w / 2, cy = minY + h / 2
        let unit = pts.map { P3(($0.x - cx) / half, -($0.y - cy) / half, $0.z / half) }
        return .success(HoloPointSet(id: UUID().uuidString, pts: unit, flat: pts.allSatisfy { $0.z == 0 }))
    }

    /// A shape by name: the glyphs, the props, the 3D pieces, the figure.
    static func named(_ name: String) -> HoloShape? {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        if n.hasPrefix("human") || n.hasPrefix("figure") || n.hasPrefix("person") {
            let pose = n.split(separator: ":").dropFirst().first.map(String.init) ?? "stand"
            switch pose {
            case "wave", "hello", "hi": return .human(.wave0)
            case "think", "thinking", "hmm": return .human(.think)
            case "sit", "sitting": return .human(.sit)
            case "walk", "walking": return .human(.walk0)
            case "slouch": return .human(.slouch)
            case "bow": return .human(.bow)
            case "point", "pointing": return .human(.point)
            case "tpose", "t pose", "t": return .human(.tpose)
            case "stretch", "arms up", "armsup", "cheer": return .human(.armsUp)
            default: return .human(.stand)
            }
        }
        switch n {
        case "sphere", "ball", "orb": return .sphere
        case "core", "spark": return .core
        case "ring", "circle", "portal": return .ring(90)
        case "disc", "disk": return .disc
        case "globe", "earth", "world", "planet": return .globe
        case "helix", "dna": return .helix
        case "torus", "donut", "doughnut": return .torus
        case "mobius", "möbius", "mobius strip": return .mobius
        case "tesseract", "hypercube", "cube": return .tesseract
        case "lorenz", "butterfly", "chaos", "attractor": return .lorenz
        case "spiral", "golden", "golden spiral", "fibonacci": return .spiral
        case "orbits", "planets", "solar", "solar system", "atom": return .orbits
        case "cloud", "dust", "scatter", "particles": return .cloud(7)
        case "burst", "explosion": return .burst
        case "wave", "waveform", "signal", "audio": return .wave
        case "pythagoras", "triangle": return .pythagoras
        case "bars", "chart", "bar chart", "graph": return .bars([40, 70, 55, 90])
        case "clock", "time": return HoloActions.clockNow()
        case "bulb", "idea", "lightbulb": return .lathe(.bulb)
        case "check", "tick", "done", "ok", "success": return .glyph(.check)
        case "drop", "water", "droplet": return .lathe(.drop)
        case "bell", "reminder", "alarm": return .lathe(.bell)
        case "hourglass", "timer", "wait", "waiting": return .lathe(.hourglass)
        case "brain", "mind", "ai": return .glyph(.brain)
        case "smile", "happy", "grin": return .glyph(.smile)
        case "news", "newspaper": return .glyph(.newspaper)
        case "up", "arrow up", "arrowup", "rise": return .glyph(.arrowUp)
        case "down", "arrow down", "arrowdown", "fall": return .glyph(.arrowDown)
        case "heart", "love", "like": return .glyph(.heart)
        case "branch", "git", "commit", "merge", "tree graph": return .glyph(.branch)
        case "warning", "alert", "error", "danger", "fail", "failed": return .glyph(.warning)
        case "terminal", "shell", "code", "console", "cli": return .glyph(.terminal)
        case "coffee", "mug", "break", "tea": return .lathe(.mug)
        case "lock", "locked", "secure", "security": return .glyph(.lock)
        case "unlock", "unlocked", "open lock": return .glyph(.lockOpen)
        case "eye", "watch", "watching", "look": return .glyph(.eye)
        case "star", "favourite", "favorite": return .glyph(.star)
        case "list", "todo", "todos", "checklist": return .glyph(.list)
        case "note", "doc", "document", "page", "file": return .glyph(.note)
        case "pencil", "edit", "write": return .glyph(.pencil)
        case "hand", "stop", "high five": return .glyph(.hand)
        case "sun", "morning", "day": return .glyph(.sun)
        case "calendar", "date", "schedule": return .glyph(.calendar)
        case "rocket", "launch", "deploy", "ship": return .glyph(.rocket)
        case "bolt", "lightning", "thunder", "power", "energy": return .glyph(.bolt)
        case "phone", "call": return .glyph(.phone)
        case "house", "home": return .glyph(.house)
        case "magnifier", "search", "find", "zoom": return .glyph(.magnifier)
        case "crown", "king", "queen", "winner": return .glyph(.crown)
        case "staff", "wizard": return .glyph(.staff)
        case "fish": return .glyph(.fish)
        case "medical", "health", "cross", "plus": return .glyph(.medical)
        case "helmet", "iron man", "ironman": return .glyph(.helmet)
        case "reactor", "arc reactor": return .glyph(.reactor)
        case "web", "spider", "network", "graph net": return .glyph(.web)
        case "shield", "captain", "cap", "defend": return .glyph(.shield)
        case "hammer", "mjolnir", "thor", "build": return .glyph(.hammer)
        case "gauntlet", "thanos", "snap": return .glyph(.gauntlet)
        case "claws", "wolverine": return .glyph(.claws)
        case "claude", "clawd", "mascot", "claude mascot", "anthropic": return .mascot
        case "claude mark", "starburst", "asterisk": return .glyph(.claude)
        case "gear", "cog", "settings", "config": return .glyph(.gear)
        case "infinity", "loop", "forever": return .glyph(.infinity)
        case "fist", "hulk", "punch": return .glyph(.fist)
        case "tree", "groot", "plant": return .glyph(.tree)
        case "lens", "camera", "photo": return .glyph(.lens)
        case "spoon": return .glyph(.spoon)
        case "saber", "lightsaber", "sword": return .glyph(.saberOn)
        case "clipboard", "board", "report": return .glyph(.clipboard)
        case "glass", "full glass", "drink": return .lathe(.glassFull)
        default: return nil
        }
    }

    // MARK: the pet's canvas

    func trick() -> HoloTrick {
        var beats: [HoloBeat] = []
        for _ in 0..<loop {
            for f in frames {
                let d = f.hold / 1.3                                             // specials are paced ×1.3; hold means seconds
                var b: HoloBeat
                switch f.shape {
                case .text(let s):
                    b = .text(s, d, scale: 1.5 * scale, y: 0.3, glow: 0.6, caption: f.caption, sound: f.sound)
                case .points(let set) where set.flat:
                    b = .flat(f.shape, d, scale: 1.5 * scale, y: 0.3, links: 0.5, glow: 0.4, caption: f.caption, sound: f.sound)
                case .points:
                    b = .shape(f.shape, d, scale: 1.3 * scale, y: 0.3, spin: 0.3, links: 0.5, glow: 0.5, caption: f.caption, sound: f.sound)
                default:
                    if f.shape.isFlat { b = .flat(f.shape, d, scale: 1.4 * scale, y: 0.3, caption: f.caption, sound: f.sound) }
                    else { b = .shape(f.shape, d, scale: 1.2 * scale, y: 0.3, spin: 0.4, links: 0.5, glow: 0.5, caption: f.caption, sound: f.sound) }
                }
                if let h = f.tint.hex { b.hex = h } else { b.mood = f.tint.mood }
                beats.append(b)
            }
        }
        beats.append(.sphere(0.7).mood(.calm))
        return HoloTrick(id: "draw", name: "Drawing", keywords: [], beats: beats, kind: .special)
    }

    // MARK: previews (`Morgan --render-draw spec.json out.png`)

    @MainActor static func renderPreview(specPath: String, to out: String) -> String? {
        guard let data = FileManager.default.contents(atPath: specPath), let req = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return "can't read \(specPath)" }
        switch parse(req) {
        case .failure(let p): return p.why
        case .success(let spec):
            if spec.screen { Journeys.renderLightPreview(spec, to: out) }
            else { HoloPreview.custom = spec.trick(); HoloPreview.render("custom", to: out) }
            return nil
        }
    }
}

// MARK: - Full screen

extension Journeys {
    /// The light leaves the pet, becomes each frame in turn (captions in dots beneath), and comes back.
    static func light(_ spec: HoloDrawing, feet: CGPoint, bounds: CGRect, heat: Double) -> [JourneyFrame] {
        let s = CGFloat(Settings.shared.data.scale) / CGFloat(SpriteConst.f), R = 30 * s
        let centre = CGPoint(x: feet.x, y: feet.y - 46 * s)
        let W = bounds.width, H = bounds.height
        let budget = dotBudget(bounds), N = budget.count
        let boxHalf = min(W * 0.42, H * 0.36), gC = CGPoint(x: W / 2, y: H * 0.44), tC = CGPoint(x: W / 2, y: H * 0.87)
        let fontSize = max(22, min(44, H * 0.036))
        func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        func smooth(_ u: Double) -> Double { let c = min(1, max(0, u)); return c * c * (3 - 2 * c) }

        // keyframes, in play order
        var keys: [HoloDrawing.Frame] = []
        for _ in 0..<spec.loop { keys += spec.frames }
        let targets: [[CGPoint]] = keys.map { f in f.unitPoints(N).map { CGPoint(x: gC.x + $0.x * boxHalf, y: gC.y - $0.y * boxHalf) } }
        let sphere = HoloShapes.fibonacci(N).map { HoloShapes.tiltX(HoloShapes.rotY($0, 0.6), 0.32) }
        let start = sphere.map { CGPoint(x: centre.x + $0.x * R, y: centre.y - $0.y * R) }
        let r = HoloShapes.rng(17)
        let phase = (0..<N).map { _ in r() }
        func labelColour(_ t: HoloTint, _ alpha: Double) -> NSColor {
            let c = t.isColoured ? t.palette.bright : (0.87, 0.97, 1.0)
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: max(0, min(1, alpha)))
        }

        // timeline: out, [hold, morph]…, back
        let out = 0.9, morph = 0.7, back = 0.9
        var holds = keys.map { max($0.hold, $0.readTime) }
        let cap = 40.0
        let total0 = out + holds.reduce(0, +) + morph * Double(max(0, keys.count - 1)) + back
        if total0 > cap { let k = (cap - out - back - morph * Double(max(0, keys.count - 1))) / max(1, holds.reduce(0, +)); holds = holds.map { max(0.4, $0 * k) } }
        var frames: [JourneyFrame] = []
        var tau = 0.0
        let dt = 1.0 / fps
        let keepEvery = max(1, N / 236)                                       // on the way back only a lattice's worth lands
        func frame(_ pos: [CGPoint], caption: String?, capAlpha: Double, shimmer: Double, tint: HoloTint, sound: String?, thin: Double = 0) {
            var f = HoloFrame(); f.px = s; f.heat = heat; f.tint = tint
            for i in 0..<N {
                let fade = (thin > 0 && i % keepEvery != 0) ? max(0, 1 - thin) : 1  // surplus dots dim out and are dropped
                if fade < 0.02 { continue }
                let rad = budget.radius * (1 + 0.22 * shimmer * sin(tau * 5 + phase[i] * 6.28))
                let alpha = (0.95 - 0.15 * shimmer * (0.5 + 0.5 * sin(tau * 4 + phase[i] * 6.28))) * fade
                f.pos.append(pos[i]); f.depth.append(0.85); f.radius.append(rad); f.alpha.append(alpha); f.highlight.append(0)
            }
            var shapes: [JourneyShape] = []
            if let c = caption, capAlpha > 0.01 { shapes.append(.label(c, tC, fontSize, labelColour(tint, capAlpha))) }
            frames.append(JourneyFrame(pos: centre, shapes: shapes, sound: sound, hidden: true, holo: f))
            tau += dt
        }
        func stagger(_ u: Double, _ ph: Double, _ len: Double) -> Double { smooth((u * len - ph * 0.25) / max(0.05, len - 0.25)) }
        // out: sphere → frame 1
        let k0 = Int(out * fps)
        for k in 0..<k0 {
            let u = Double(k) / Double(k0)
            let pos = (0..<N).map { lerp(start[$0], targets[0][$0], stagger(u, phase[$0], out)) }
            frame(pos, caption: keys[0].caption, capAlpha: u, shimmer: 0, tint: keys[0].tint, sound: k == 0 ? "whoosh" : nil)
        }
        for (j, key) in keys.enumerated() {
            let kh = Int(holds[j] * fps)
            for k in 0..<kh { frame(targets[j], caption: key.caption, capAlpha: 1, shimmer: 1, tint: key.tint, sound: k == 0 ? key.sound : nil) }
            if j + 1 < keys.count {
                let km = Int(morph * fps)
                for k in 0..<km {
                    let u = Double(k) / Double(km)
                    let pos = (0..<N).map { lerp(targets[j][$0], targets[j + 1][$0], stagger(u, phase[$0], morph)) }
                    let next = keys[j + 1]
                    if u < 0.5 { frame(pos, caption: key.caption, capAlpha: 1 - u * 2, shimmer: 0.3, tint: key.tint, sound: nil) }
                    else { frame(pos, caption: next.caption, capAlpha: u * 2 - 1, shimmer: 0.3, tint: next.tint, sound: nil) }
                }
            }
        }
        let last = keys.count - 1, kb = Int(back * fps)
        for k in 0..<kb {
            let u = Double(k) / Double(kb)
            let pos = (0..<N).map { lerp(targets[last][$0], start[$0], stagger(u, phase[$0], back)) }
            frame(pos, caption: keys[last].caption, capAlpha: 1 - u * 1.6, shimmer: 0, tint: u < 0.5 ? keys[last].tint : .none, sound: k == kb - 1 ? "pop" : nil, thin: u / 0.6)
        }
        return frames
    }

    /// Four moments of a full-screen drawing on one sheet.
    @MainActor static func renderLightPreview(_ spec: HoloDrawing, to path: String, size: CGSize = CGSize(width: 1512, height: 982)) {
        let feet = CGPoint(x: size.width * 0.8, y: size.height - 60)
        let frames = light(spec, feet: feet, bounds: CGRect(origin: .zero, size: size), heat: 0)
        let n = frames.count
        let picks = [0.12, 0.35, 0.62, 0.9].map { min(n - 1, Int(Double(n) * $0)) }
        let view = JourneyView(frame: NSRect(origin: .zero, size: size))
        view.holoColors = HoloColors(hex: Characters.morgan.hexPalette())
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
        if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}
