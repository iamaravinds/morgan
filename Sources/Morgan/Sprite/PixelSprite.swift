import SwiftUI

typealias Grid = [[Character]]
typealias Pixel = (Int, Int, Character)

enum SpriteConst {
    // COARSE grid: the coordinate system tricks and layout are authored in (20×24 sprite on a 44×36 canvas).
    static let width = 20
    static let height = 24
    static let canvasWidth = 72
    static let canvasHeight = 36
    static let spriteX = 26
    static let spriteY = 11
    static let hangY = 2

    // FINE grid: what is actually drawn. `f` fine pixels per coarse pixel.
    static let f = 4
    static let artWidth = 80           // head / body grids are drawn straight in sprite columns
    static let pad = 0
    static let fineWidth = 80
    static let fineHeight = 96
    static let headRows = 36           // head layer (skull + neck); placed at the hero's `top` row
    static let bodyRows = 60           // body layer, rows 36…95 (feet on 95)
    static let bodyY = 36
    static let fineCanvasWidth = 288
    static let fineCanvasHeight = 144
    static let fineSpriteX = 104
    static let fineSpriteY = 44
    static let fineHangY = 8
}

struct SpriteFrame: Equatable {
    var grid: Grid
    var shadowRow: Int? = nil    // fine row of the ground shadow (nil = none)
    var shadowCol: Int = 0       // fine column of the shadow centre
    static func == (a: SpriteFrame, b: SpriteFrame) -> Bool { a.grid == b.grid && a.shadowRow == b.shadowRow && a.shadowCol == b.shadowCol }
}

enum Pose: Equatable {
    case idle, blink, talkOpen, talkClosed, wave0, wave1, armUp, armOut, cheer, clawsUp, sleep, held, happy, lookLeft, lookRight
    case land        // superhero landing crouch (one fist down, other arm back)
    case wolf        // both fists down, claws out (Logan)
    case drink0, drink1   // bottle level / tilted, mask off
    case eat0, eat1       // burger, mask off, mouth closed / open (standing, donut scene)
    case sit0, sit1       // sitting cross-legged with a burger, mask off (press-conference scene)
    case watch       // checking the wrist
    case palms       // both palms toward the viewer
    case angry       // standing, scowling (fight scenes)
    case hangPhone, hangPhoneOff   // right arm up on the web, left fist beside the cheek (holding / just dropped the phone), eyes left
    case faceOpen                  // helmet off: the unmasked face (used for the snap close-up)
    case undersuit                 // helmet off + body recoloured to a dark under-suit (pre suit-up)
    case gauntletRaise             // helmet off, right arm raised (wearing the gauntlet), left arm down
    case side                      // standing in profile, facing right (flip for left)
    case climb0, climb1            // vertical wall climb, wall on the right, two alternating frames (Spidey)
    case crawl0, crawl1            // animal crawl up the wall, wall on the right, two frames (Logan)

    /// Poses where the hero is at rest, so carried gear (Cap's shield on his back) is shown.
    var isRestful: Bool {
        switch self {
        case .idle, .blink, .talkOpen, .talkClosed, .wave0, .wave1, .happy, .lookLeft, .lookRight, .held, .sleep, .side: return true
        default: return false
        }
    }
}

enum SpriteBuilder {
    static let eyeChars: Set<Character> = ["w", "e", "c"]

    static func parse(_ rows: [String], width: Int = SpriteConst.artWidth) -> Grid {
        rows.map { row in
            let chars = Array(row)
            precondition(chars.count == width, "Sprite row '\(row)' has \(chars.count) chars, expected \(width)")
            return chars
        }
    }

    static func empty(width: Int = SpriteConst.fineWidth, height: Int = SpriteConst.fineHeight) -> Grid {
        Grid(repeating: Array(repeating: ".", count: width), count: height)
    }

    enum BodyVariant {
        case stand, crouch, wolf, sit, collapsed
        case side, climb0, climb1, crawl0, crawl1      // profile variants (use the profile head)
        var isProfile: Bool {
            switch self { case .side, .climb0, .climb1, .crawl0, .crawl1: return true; default: return false }
        }
    }

    /// Head row range for this hero (eyes/mouth live here).
    static func headRange(_ c: PetCharacter) -> Range<Int> { c.top..<min(SpriteConst.fineHeight, c.top + SpriteConst.headRows) }

    /// Compose body + arms + gear + head for a character into the 80×96 sprite grid.
    /// `arms` (sprite-coord pixels, role letters already mapped) are drawn on the standing core before the head;
    /// nil = both arms hanging. `behindHead` is drawn after the arms and before the head; `inFront` after the head.
    static func base(for c: PetCharacter, variant: BodyVariant = .stand, unmasked: Bool = false, angry: Bool = false,
                     extra: Bool = false, arms: [Pixel]? = nil, behindHead: [Pixel] = [], inFront: [Pixel] = []) -> Grid {
        var grid = empty()
        let head = parse(variant.isProfile ? c.headSide : angry ? (c.headAngry ?? c.head) : unmasked ? (c.headUnmasked ?? c.head) : c.head)
        precondition(head.count == SpriteConst.headRows, "Head for \(c.id) must have \(SpriteConst.headRows) rows")
        let k = c.body
        let bodyRows: [String]
        var headOffset = 0, headShift = 0
        switch variant {
        case .stand: bodyRows = k.stand
        case .crouch: bodyRows = k.crouch; headOffset = k.crouchHeadOffset
        case .wolf: bodyRows = k.wolf; headOffset = k.wolfHeadOffset
        case .sit: bodyRows = k.sit; headOffset = k.sitHeadOffset
        case .collapsed: bodyRows = k.collapsed; headOffset = k.collapsedHeadOffset; headShift = k.collapsedHeadShift
        case .side: bodyRows = k.side; headShift = k.sideHeadShift
        case .climb0, .climb1: bodyRows = k.climb[variant == .climb0 ? 0 : 1]; headOffset = k.climbHeadOffset; headShift = k.climbHeadShift
        case .crawl0, .crawl1: bodyRows = k.crawl[variant == .crawl0 ? 0 : 1]; headOffset = k.crawlHeadOffset; headShift = k.crawlHeadShift
        }
        let body = parse(bodyRows)
        precondition(body.count == SpriteConst.bodyRows, "Body for \(c.id) must have \(SpriteConst.bodyRows) rows")
        for (br, row) in body.enumerated() {
            for (col, ch) in row.enumerated() where ch != "." {
                grid[br + SpriteConst.bodyY][col] = c.bodyMap[ch] ?? PetCharacter.defaultBodyMap[ch] ?? ch
            }
        }
        if variant == .stand {
            let down = mapped(c.parts.downRight, c)
            for (r, col, ch) in arms ?? (down + mirror(down)) { put(&grid, r, col, ch) }
        }
        if extra, variant == .stand { for (r, col, ch) in c.bodyExtra { put(&grid, r, col, ch) } }   // carried gear, over the arm
        for (r, col, ch) in behindHead { put(&grid, r, col, ch) }
        // head last so it overlaps the shoulders
        for (r, row) in head.enumerated() {
            for (col, ch) in row.enumerated() where ch != "." {
                put(&grid, r + c.top + headOffset, col + headShift, ch)
            }
        }
        for (r, col, ch) in inFront { put(&grid, r, col, ch) }
        return grid
    }

    /// Sprite for a pose (no canvas, no shadow). Used for previews, icons, and as input to `compose`.
    static func frame(_ pose: Pose, for c: PetCharacter) -> SpriteFrame {
        SpriteFrame(grid: sprite(pose, for: c))
    }

    static func sprite(_ pose: Pose, for c: PetCharacter, extra: Bool = true) -> Grid {
        let extra = extra && pose.isRestful
        let P = c.parts
        let down = mapped(P.downRight, c), raised = mapped(P.raisedRight, c)
        let leftDown = mirror(down)
        func openMouth(_ g: inout Grid, _ mouth: [(Int, Int)], dy: Int = 0, depth: Int = 2) {
            for (r, col) in mouth { for dr in 0...depth { put(&g, r + c.top + dy + dr, col, "o") } }
        }
        switch pose {
        case .land: return base(for: c, variant: .crouch)
        case .faceOpen: return base(for: c, unmasked: true)
        case .undersuit:
            var g = base(for: c, unmasked: true)
            let keep: Set<Character> = ["o", "k", "K", "a", "c", "w", "e", "h", "."]   // outline, skin, reactor, eyes, hair
            for r in SpriteConst.headRows..<SpriteConst.fineHeight { for col in 0..<SpriteConst.fineWidth {
                let ch = g[r][col]
                if ch != "." && !keep.contains(ch) { g[r][col] = "d" }                 // everything else on the body → dark under-suit
            } }
            return g
        case .gauntletRaise: return base(for: c, unmasked: true, arms: raised + leftDown)
        case .side: return base(for: c, variant: .side)
        case .climb0, .climb1:
            let i = pose == .climb0 ? 0 : 1
            return base(for: c, variant: i == 0 ? .climb0 : .climb1, behindHead: mapped(P.climbArms[i], c))
        case .crawl0, .crawl1:
            let i = pose == .crawl0 ? 0 : 1
            return base(for: c, variant: i == 0 ? .crawl0 : .crawl1, behindHead: mapped(P.crawlArms[i], c), inFront: P.crawlClaws[i])
        case .angry: return base(for: c, angry: true)
        case .hangPhone, .hangPhoneOff:
            var g = base(for: c, arms: raised, inFront: mirror(mapped(P.drinkRight, c)))
            shiftEyes(&g, c, by: -SpriteConst.f)
            return g
        case .wolf:
            return base(for: c, variant: .wolf, unmasked: true, inFront: P.clawsWolf)
        case .drink0, .drink1, .eat0, .eat1:
            let prop: [Pixel]
            switch pose {
            case .drink0: prop = P.bottleLevel
            case .drink1: prop = P.bottleTilted
            default: prop = P.burger
            }
            var g = base(for: c, unmasked: true, arms: leftDown, inFront: mapped(P.drinkRight, c) + prop)
            if pose == .eat1 || pose == .drink1 {
                // mouth open under the prop: paint before the prop so the prop stays on top
                var g2 = base(for: c, unmasked: true, arms: leftDown)
                openMouth(&g2, c.headUnmasked == nil ? c.mouth : c.mouthUnmasked)
                for (r, col, ch) in mapped(P.drinkRight, c) + prop { put(&g2, r, col, ch) }
                g = g2
            }
            return g
        case .sit0, .sit1:
            let dy = c.body.sitHeadOffset
            var g = base(for: c, variant: .sit, unmasked: true)
            if pose == .sit1 { openMouth(&g, c.headUnmasked == nil ? c.mouth : c.mouthUnmasked, dy: dy) }
            for (r, col, ch) in mapped(P.drinkRight, c) + P.burger { put(&g, r + dy, col, ch) }
            return g
        case .watch:
            return base(for: c, arms: leftDown + mapped(P.watchRight, c), inFront: P.watchFace)
        case .palms:
            let palm = mapped(P.palmsRight, c)
            return base(for: c, arms: palm + mirror(palm))
        default: break
        }
        // standing poses
        var arms: [Pixel]? = nil
        switch pose {
        case .wave0: arms = leanArm(raised, c, lean: 0) + c.waveExtra + leftDown
        case .wave1: arms = leanArm(raised, c, lean: 1) + leanArm(c.waveExtra, c, lean: 1) + leftDown
        case .armUp, .held: arms = raised + leftDown
        case .armOut: arms = mapped(P.outRight, c) + leftDown
        case .cheer: arms = raised + mirror(raised)
        case .clawsUp: arms = raised + c.waveExtra + mirror(raised + c.waveExtra)
        default: break
        }
        if pose == .sleep, c.id == "stark" {
            // Civil War defeat: helmet off, slumped on the floor
            var g = base(for: c, variant: .collapsed, unmasked: true)
            applyBlink(&g, c)
            for (r, col, ch) in ArmParts.zzz { put(&g, r + c.body.collapsedHeadOffset, col - 8, ch) }
            return g
        }
        var g = base(for: c, extra: extra, arms: arms)
        switch pose {
        case .blink, .held: applyBlink(&g, c)
        case .talkOpen:
            switch c.talkStyle {
            case .jaw: openMouth(&g, c.mouth, depth: 3)
            case .eyeGlow:                       // faceplate stays shut: the eye slits flare
                for r in headRange(c) { for col in 0..<SpriteConst.fineWidth {
                    if g[r][col] == "c" { g[r][col] = "w" } else if g[r][col] == "e" { g[r][col] = "c" }
                } }
            case .lenses:                        // mask: the lenses narrow (top rim drops one row)
                for col in 0..<SpriteConst.fineWidth {
                    if let r = headRange(c).first(where: { g[$0][col] == "w" || g[$0][col] == "n" }) { g[r][col] = "o" }
                }
            }
        case .talkClosed: if c.talkStyle == .jaw { for (r, col) in c.mouth { put(&g, r + c.top, col, c.mouthClosed) } }
        case .sleep:
            applyBlink(&g, c)
            for (r, col, ch) in ArmParts.zzz { put(&g, r + c.top, col, ch) }
        case .happy:
            applyBlink(&g, c)
            if c.talkStyle == .jaw { for (r, col) in c.mouth { put(&g, r + c.top, col, "o") } }
        case .lookLeft: shiftEyes(&g, c, by: -SpriteConst.f)
        case .lookRight: shiftEyes(&g, c, by: SpriteConst.f)
        default: break
        }
        return g
    }

    /// Place a sprite onto the transparent canvas. `dx`/`dy`/`overlay`/`fixed` are in COARSE units
    /// (the trick coordinate system): each coarse pixel becomes an f×f block.
    static func compose(_ sprite: Grid, dx: Int = 0, dy: Int = 0, flipH: Bool = false, flipV: Bool = false,
                        hang: Bool = false, overlay: [Pixel] = [], fixed: [Pixel] = [], fineOverlay: [Pixel] = [],
                        fineUnderlay: [Pixel] = [], fixedFine: [Pixel] = [], rotate: Double = 0, pivot: (Double, Double)? = nil,
                        closeup: Bool = false, bust: Bool = false) -> SpriteFrame {
        let f = SpriteConst.f
        var canvas = empty(width: SpriteConst.fineCanvasWidth, height: SpriteConst.fineCanvasHeight)
        var s = sprite
        if flipH { s = s.map { Array($0.reversed()) } }
        if flipV { s = Array(s.reversed()) }
        let ox = SpriteConst.fineSpriteX + f * dx
        let oy = (hang ? SpriteConst.fineHangY : SpriteConst.fineSpriteY) + f * dy
        func put(_ r: Int, _ c: Int, _ ch: Character) {
            guard r >= 0, r < SpriteConst.fineCanvasHeight, c >= 0, c < SpriteConst.fineCanvasWidth else { return }
            canvas[r][c] = ch
        }
        func block(_ r: Int, _ c: Int, _ ch: Character) {
            for i in 0..<f { for j in 0..<f { put(r + i, c + j, ch) } }
        }
        if bust {
            // head + chest (arc reactor), doubled — a bust shot
            let rowsN = SpriteConst.fineCanvasHeight / 2, k = 2
            let cx0 = (SpriteConst.fineCanvasWidth - SpriteConst.fineWidth * k) / 2
            for r in 0..<rowsN {
                for c in 0..<SpriteConst.fineWidth {
                    let ch = s[r][c]
                    guard ch != "." else { continue }
                    for i in 0..<k { for j in 0..<k { put(k * r + i, cx0 + k * c + j, ch) } }
                }
            }
            for (r, c, ch) in fixedFine { put(r, c, ch) }
            return SpriteFrame(grid: canvas, shadowRow: nil, shadowCol: 0)
        }
        if closeup {
            // head and shoulders, tripled, centred on the canvas (portrait shot)
            let rowsN = SpriteConst.fineCanvasHeight / 3, k = 3
            let cx0 = (SpriteConst.fineCanvasWidth - SpriteConst.fineWidth * k) / 2
            for r in 0..<rowsN {
                for c in 0..<SpriteConst.fineWidth {
                    let ch = s[r][c]
                    guard ch != "." else { continue }
                    for i in 0..<k { for j in 0..<k { put(k * r + i, cx0 + k * c + j, ch) } }
                }
            }
            for (r, c, ch) in fixedFine { put(r, c, ch) }
            return SpriteFrame(grid: canvas, shadowRow: nil, shadowCol: 0)
        }
        for (r, c, ch) in fineUnderlay { put(oy + r, ox + c, ch) }
        for (r, row) in s.enumerated() { for (c, ch) in row.enumerated() where ch != "." { put(oy + r, ox + c, ch) } }
        for (r, c, ch) in overlay { block(oy + f * r, ox + f * c, ch) }
        for (r, c, ch) in fixed { block(f * r, f * c, ch) }
        for (r, c, ch) in fineOverlay { put(oy + r, ox + c, ch) }   // sprite-relative, fine resolution
        if rotate != 0 {
            // nearest-neighbour rotation of the whole canvas about `pivot` (canvas coords; default = thread anchor when hanging, else sprite centre)
            let (px, py) = pivot ?? (hang ? (Double(ox + SpriteConst.fineWidth / 2), 0.0) : (Double(ox + SpriteConst.fineWidth / 2), Double(oy + SpriteConst.fineHeight / 2)))
            let a = rotate * .pi / 180, ca = cos(a), sa = sin(a)
            var out = empty(width: SpriteConst.fineCanvasWidth, height: SpriteConst.fineCanvasHeight)
            for r in 0..<SpriteConst.fineCanvasHeight {
                for c in 0..<SpriteConst.fineCanvasWidth {
                    let x = Double(c) + 0.5 - px, y = Double(r) + 0.5 - py
                    let sx = x * ca + y * sa, sy = -x * sa + y * ca
                    let sc = Int((px + sx).rounded(.down)), sr = Int((py + sy).rounded(.down))
                    guard sr >= 0, sr < SpriteConst.fineCanvasHeight, sc >= 0, sc < SpriteConst.fineCanvasWidth else { continue }
                    out[r][c] = canvas[sr][sc]
                }
            }
            canvas = out
        }
        // canvas-fixed pixels (other heroes, beams, thrown props) never rotate with the hero
        for (r, c, ch) in fixedFine { put(r, c, ch) }
        return SpriteFrame(grid: canvas,
                           shadowRow: hang ? nil : SpriteConst.fineSpriteY + SpriteConst.fineHeight,
                           shadowCol: ox + SpriteConst.fineWidth / 2)
    }

    // MARK: pose helpers (fine sprite coords)

    private static func put(_ g: inout Grid, _ r: Int, _ c: Int, _ ch: Character) {
        guard r >= 0, r < g.count, c >= 0, c < g[0].count else { return }
        g[r][c] = ch
    }

    static func mirror(_ part: [Pixel]) -> [Pixel] { part.map { ($0.0, SpriteConst.fineWidth - 1 - $0.1, $0.2) } }

    /// Remap part letters (A arm, H hand) through the character's body map.
    private static func mapped(_ part: [Pixel], _ c: PetCharacter) -> [Pixel] {
        let arm = c.bodyMap["A"] ?? "p", hand = c.bodyMap["H"] ?? "s"
        return part.map { (r, col, ch) in (r, col, ch == "A" ? arm : (ch == "H" ? hand : ch)) }
    }

    private static func applyBlink(_ g: inout Grid, _ c: PetCharacter) {
        guard let fill = c.blinkFill else { return }
        var bottom: [Int: Int] = [:]   // col -> lowest eye row
        for r in headRange(c) {
            for col in 0..<SpriteConst.fineWidth where eyeChars.contains(g[r][col]) {
                g[r][col] = fill
                bottom[col] = max(bottom[col] ?? r, r)
            }
        }
        for (col, r) in bottom { g[r][col] = "o" }   // closed lid, 1px (lashes)
    }

    /// Look left/right. Characters with pupils ('e') move only the pupils; others slide the whole eye.
    private static func shiftEyes(_ g: inout Grid, _ c: PetCharacter, by d: Int) {
        let d = d / 2   // pupils travel half a coarse pixel: the eyes are small now
        var pupils: [(Int, Int)] = []
        for r in headRange(c) { for col in 0..<SpriteConst.fineWidth where g[r][col] == "e" { pupils.append((r, col)) } }
        if !pupils.isEmpty {
            for (r, col) in pupils { g[r][col] = "w" }
            for (r, col) in pupils {
                let nc = col + d
                if nc >= 0, nc < SpriteConst.fineWidth, g[r][nc] == "w" { g[r][nc] = "e" } else { g[r][col] = "e" }
            }
            return
        }
        guard let fill = c.blinkFill else { return }
        for r in headRange(c) {
            var eyes: [(Int, Character)] = []
            for col in 0..<SpriteConst.fineWidth where eyeChars.contains(g[r][col]) { eyes.append((col, g[r][col])) }
            guard !eyes.isEmpty else { continue }
            for (col, _) in eyes { g[r][col] = fill }
            for (col, ch) in eyes {
                let nc = col + d
                if nc >= 0, nc < SpriteConst.fineWidth, g[r][nc] != ".", g[r][nc] != "o" { g[r][nc] = ch }
            }
        }
    }

    /// Wave lean: the raised forearm/fist sway sideways, blending to zero at the shoulder so the arm stays attached.
    private static func leanArm(_ part: [Pixel], _ c: PetCharacter, lean: Int) -> [Pixel] {
        guard lean != 0 else { return part }
        let shoulder = c.anchors.shoulderR.0
        return part.map { (r, col, ch) in
            let t = min(1.0, max(0.0, Double(shoulder - r) / 24.0))
            return (r, col - Int((Double(SpriteConst.f * lean) * t).rounded()), ch)
        }
    }
}

/// Scale2x / EPX: doubles a grid while rounding staircase edges. Pure function of the neighbourhood, so 1-px details survive.
enum Smoother {
    static func scale2x(_ g: Grid) -> Grid {
        let h = g.count
        guard h > 0 else { return g }
        let w = g[0].count
        var out = Grid(repeating: Array(repeating: ".", count: w * 2), count: h * 2)
        for r in 0..<h {
            for c in 0..<w {
                let P = g[r][c]
                let A = r > 0 ? g[r - 1][c] : P
                let B = c < w - 1 ? g[r][c + 1] : P
                let C = c > 0 ? g[r][c - 1] : P
                let D = r < h - 1 ? g[r + 1][c] : P
                out[2 * r][2 * c] = (C == A && C != D && A != B) ? A : P
                out[2 * r][2 * c + 1] = (A == B && A != C && B != D) ? B : P
                out[2 * r + 1][2 * c] = (D == C && D != B && C != A) ? C : P
                out[2 * r + 1][2 * c + 1] = (B == D && B != A && D != C) ? D : P
            }
        }
        return out
    }
}

/// Grid → CGImage (one image pixel per cell).
enum Rasterizer {
    static func rgba(_ palette: [Character: Color]) -> [Character: (UInt8, UInt8, UInt8)] {
        var out: [Character: (UInt8, UInt8, UInt8)] = [:]
        for (k, v) in palette {
            guard let c = NSColor(v).usingColorSpace(.sRGB) else { continue }
            out[k] = (UInt8(max(0, min(255, c.redComponent * 255))), UInt8(max(0, min(255, c.greenComponent * 255))), UInt8(max(0, min(255, c.blueComponent * 255))))
        }
        return out
    }

    static func image(_ grid: Grid, palette: [Character: (UInt8, UInt8, UInt8)]) -> CGImage? {
        let h = grid.count
        guard h > 0 else { return nil }
        let w = grid[0].count
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for r in 0..<h {
            let row = grid[r]
            for c in 0..<w {
                let ch = row[c]
                guard ch != ".", let rgb = palette[ch] else { continue }
                let i = (r * w + c) * 4
                bytes[i] = rgb.0; bytes[i + 1] = rgb.1; bytes[i + 2] = rgb.2; bytes[i + 3] = 255
            }
        }
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

// MARK: - Colors

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#000000" }
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}
