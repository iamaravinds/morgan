import AppKit
import SwiftUI

/// The memory map: goals and the things of the day as soft glowing orbs on a dark field, Morgan blue, with hazes
/// around each cluster and thin lines for the relations that hold. Force-laid, drifting slowly, pan with a drag, zoom
/// with the scroll wheel, click an orb to inspect it. Activities stay inside their goals unless asked for.
final class DayMapCanvasView: NSView {
    struct Orb {
        var id: String
        var kind: NodeKind
        var label: String
        var minutes: Double
        var intent: String
        var hub: Bool
        var x: Double, y: Double, vx = 0.0, vy = 0.0
        var r: Double
        var goal: String?          // the goal an activity or thing clusters with
    }
    struct Link { var a: Int; var b: Int; var w: Double; var strong: Bool }

    private(set) var orbs: [Orb] = []
    private var links: [Link] = []
    private var index: [String: Int] = [:]
    private var key = ""
    private var zoom: CGFloat = 1
    private var pan = CGPoint.zero
    private var dragLast: CGPoint?
    private var dragMoved = false
    private var hover: Int?
    private var settle = 0
    private var needsFit = true
    private var timer: Timer?
    private var t0 = Date()
    var selection: String? { didSet { needsDisplay = true } }
    var showActivities = false { didSet { rebuild(force: true) } }
    var onSelect: ((String?) -> Void)?
    private var graph: DayMapGraph?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1).cgColor
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate(); timer = nil
        if window != nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        }
    }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    // MARK: model → orbs

    func setGraph(_ g: DayMapGraph?) {
        graph = g
        rebuild(force: false)
    }
    private func rebuild(force: Bool) {
        guard let g = graph else { orbs = []; links = []; index = [:]; key = ""; needsDisplay = true; return }
        let k = g.date + "|" + DayMapGraph.signature(g.spans) + "|" + g.goals.map { "\($0.id)" }.joined(separator: ",") + "|\(showActivities)"
        guard force || k != key else { return }
        key = k
        let old = Dictionary(uniqueKeysWithValues: orbs.map { ($0.id, $0) })
        var out: [Orb] = []
        var ix: [String: Int] = [:]
        func add(_ o: Orb) { ix[o.id] = out.count; out.append(o) }
        let goals = g.nodes.filter { $0.kind == .goal }
        let R = goals.count > 1 ? 260.0 : 0
        for (i, n) in goals.enumerated() {
            let a = -Double.pi / 2 + Double(i) / Double(max(1, goals.count)) * 2 * .pi
            var o = Orb(id: n.id, kind: .goal, label: n.label, minutes: n.minutes, intent: n.intent, hub: false, x: cos(a) * R, y: sin(a) * R, r: 24 + min(18, sqrt(max(1, n.minutes)) * 2.6), goal: n.id)
            if let p = old[n.id] { o.x = p.x; o.y = p.y }
            add(o)
        }
        // which goal each activity belongs to, and which goal each thing leans to (the one whose activities touch it most)
        var actGoal: [String: String] = [:]
        for e in g.edges where e.rel == "part_of" { actGoal[e.s] = e.t }
        var thingGoal: [String: [String: Double]] = [:]
        var thingGoalLinks: [String: [String: Double]] = [:]              // thing → goal → weight (for the lines)
        for e in g.edges where e.s.hasPrefix("a") && e.t.hasPrefix("e") {
            guard let gl = actGoal[e.s] else { continue }
            let w = e.rel == "uses" || e.rel == "context" ? 0.35 : e.rel == "mentions" ? 0.6 : 1.0
            thingGoal[e.t, default: [:]][gl, default: 0] += w
            thingGoalLinks[e.t, default: [:]][gl, default: 0] += w
        }
        let shownKinds: Set<NodeKind> = [.tool, .project, .repo, .ticket, .pr, .person, .channel, .org, .site, .page, .file, .doc, .search, .topic]
        for n in g.nodes where shownKinds.contains(n.kind) {
            guard let gls = thingGoal[n.id], let best = gls.max(by: { $0.value < $1.value }) else { continue }
            if n.kind == .search && n.minutes < 0.5 { continue }
            let gi = ix[best.key]
            let base = gi.map { out[$0] }
            let a = Double(out.count) * 2.39996                                   // golden angle: spread around the goal
            var o = Orb(id: n.id, kind: n.kind, label: n.label, minutes: n.minutes, intent: "", hub: n.hub,
                        x: (base?.x ?? 0) + cos(a) * 110, y: (base?.y ?? 0) + sin(a) * 110, r: 11 + min(14, sqrt(max(0.5, n.minutes)) * 2.2), goal: best.key)
            if n.hub { o.r = 13 }
            if let p = old[n.id] { o.x = p.x; o.y = p.y }
            add(o)
        }
        if showActivities {
            for n in g.nodes where n.kind == .activity {
                let gi = actGoal[n.id].flatMap { ix[$0] }
                let base = gi.map { out[$0] }
                let a = Double(out.count) * 2.39996
                var o = Orb(id: n.id, kind: .activity, label: n.label, minutes: n.minutes, intent: n.intent, hub: false,
                            x: (base?.x ?? 0) + cos(a) * 70, y: (base?.y ?? 0) + sin(a) * 70, r: 6 + min(8, sqrt(max(0.5, n.minutes)) * 1.6), goal: actGoal[n.id])
                if let p = old[n.id] { o.x = p.x; o.y = p.y }
                add(o)
            }
        }
        var ls: [Link] = []
        var seen = Set<String>()
        func link(_ a: String, _ b: String, _ w: Double, strong: Bool) {
            guard let i = ix[a], let j = ix[b], i != j else { return }
            let k = i < j ? "\(i)-\(j)" : "\(j)-\(i)"
            guard !seen.contains(k) else { return }
            seen.insert(k); ls.append(Link(a: i, b: j, w: w, strong: strong))
        }
        for (thing, gls) in thingGoalLinks { for (gl, w) in gls { link(thing, gl, min(3, w), strong: w >= 1) } }
        for e in g.edges where e.s.hasPrefix("e") && e.t.hasPrefix("e") { link(e.s, e.t, 0.6, strong: false) }
        if showActivities {
            for e in g.edges where e.rel == "part_of" || e.rel == "next" || e.rel == "pasted_into" { link(e.s, e.t, e.rel == "part_of" ? 0.8 : 1.2, strong: e.rel != "part_of") }
            for e in g.edges where e.s.hasPrefix("a") && e.t.hasPrefix("e") && e.rel != "uses" && e.rel != "context" { link(e.s, e.t, 0.4, strong: false) }
        }
        orbs = out; links = ls; index = ix
        for _ in 0..<280 { relax(0.9) }
        settle = 90
        needsFit = true
        needsDisplay = true
    }
    /// Zoom and pan so every orb and its label is in view, with a margin.
    private func fitToContent() {
        guard !orbs.isEmpty, bounds.width > 50, bounds.height > 50 else { return }
        var minX = Double.greatestFiniteMagnitude, minY = minX, maxX = -minX, maxY = -minX
        for o in orbs { minX = min(minX, o.x - o.r - 70); maxX = max(maxX, o.x + o.r + 70); minY = min(minY, o.y - o.r - 30); maxY = max(maxY, o.y + o.r + 46) }
        let w = max(200, maxX - minX), h = max(200, maxY - minY)
        zoom = max(0.35, min(1.6, min((bounds.width - 40) / w, (bounds.height - 60) / h)))
        pan = CGPoint(x: -(minX + maxX) / 2 * zoom, y: -(minY + maxY) / 2 * zoom)
    }

    private func relax(_ damp: Double) {
        let n = orbs.count
        guard n > 1 else { return }
        for i in 0..<n {
            for j in (i + 1)..<n {
                var dx = orbs[i].x - orbs[j].x, dy = orbs[i].y - orbs[j].y
                let d2 = max(1, dx * dx + dy * dy)
                let want = (orbs[i].r + orbs[j].r) * 2.3 + 52
                let d = sqrt(d2)
                if d < want * 2.0 {
                    let f = (want * want) / d2 * 0.9
                    dx /= d; dy /= d
                    orbs[i].vx += dx * f; orbs[i].vy += dy * f; orbs[j].vx -= dx * f; orbs[j].vy -= dy * f
                }
            }
        }
        for l in links {
            let a = orbs[l.a], b = orbs[l.b]
            var dx = b.x - a.x, dy = b.y - a.y
            let d = max(1, sqrt(dx * dx + dy * dy))
            let rest = a.kind == .goal || b.kind == .goal ? (a.r + b.r) * 2.6 + 70 : (a.r + b.r) * 2.2 + 56
            let f = (d - rest) * (l.strong ? 0.035 : 0.012) * min(2, l.w)
            dx /= d; dy /= d
            orbs[l.a].vx += dx * f; orbs[l.a].vy += dy * f; orbs[l.b].vx -= dx * f; orbs[l.b].vy -= dy * f
        }
        for i in 0..<n {
            // gentle pull to the centre, stronger for goals so the clusters stay together
            let c = orbs[i].kind == .goal ? 0.012 : 0.004
            orbs[i].vx -= orbs[i].x * c; orbs[i].vy -= orbs[i].y * c
            orbs[i].x += orbs[i].vx * damp; orbs[i].y += orbs[i].vy * damp
            orbs[i].vx *= 0.55; orbs[i].vy *= 0.55
        }
    }
    private func step() {
        if settle > 0 { relax(0.6); settle -= 1 }
        needsDisplay = true                                                     // the drift and the hover live in draw()
    }

    // MARK: colours

    // Morgan's own light: the dot blue, the deep blue of its links, the bright core; one warm accent from its mood
    // palette (the gold it shows off in) for the humans, so people are the only thing on the map that is not blue.
    static let blue = NSColor(red: 0.31, green: 0.72, blue: 1.0, alpha: 1)          // #4FB8FF, the dots
    static let deep = NSColor(red: 0.12, green: 0.37, blue: 0.84, alpha: 1)         // #1F5FD6, the links
    static let bright = NSColor(red: 0.87, green: 0.97, blue: 1.0, alpha: 1)        // #DFF7FF, the lit core
    static let ice = NSColor(red: 0.55, green: 0.85, blue: 1.0, alpha: 1)
    static let slate = NSColor(red: 0.40, green: 0.50, blue: 0.68, alpha: 1)
    static let gold = NSColor(red: 1.0, green: 0.82, blue: 0.40, alpha: 1)          // #FFD166, showing off
    static let amber = NSColor(red: 1.0, green: 0.68, blue: 0.20, alpha: 1)         // #FFAD33, needs you
    static func colour(_ kind: NodeKind, intent: String = "") -> NSColor {
        switch kind {
        case .goal: return bright
        case .project, .repo: return blue
        case .ticket, .pr: return ice
        case .file, .doc, .topic, .command: return deep.blended(withFraction: 0.35, of: blue) ?? deep
        case .tool, .site, .page, .search, .org: return slate
        case .person: return gold
        case .channel: return amber
        case .activity: return intentColour(intent)
        }
    }
    static func intentColour(_ intent: String) -> NSColor {
        switch Intent(rawValue: intent) ?? .unknown {
        case .coding: return blue
        case .debugging: return .systemRed
        case .building: return .systemOrange
        case .reviewing: return .systemPurple
        case .communicating: return .systemPink
        case .researching: return .systemGreen
        case .writing: return .systemTeal
        case .planning: return .systemYellow
        case .designing: return .systemIndigo
        case .assisting: return NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1)
        case .browsing: return .systemCyan
        case .admin: return .systemGray
        case .unknown: return NSColor(white: 0.5, alpha: 1)
        }
    }

    // MARK: drawing

    private func world(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - bounds.midX - pan.x) / zoom, y: (p.y - bounds.midY - pan.y) / zoom) }
    private func screen(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: bounds.midX + pan.x + x * zoom, y: bounds.midY + pan.y + y * zoom) }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        if needsFit { fitToContent(); needsFit = false }
        let t = Date().timeIntervalSince(t0)
        // the field: near-black navy with a wide Morgan-blue haze at the centre of mass
        ctx.setFillColor(NSColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1).cgColor)
        ctx.fill(bounds)
        guard !orbs.isEmpty else {
            let s = NSAttributedString(string: "Nothing mapped for this day yet", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.secondaryLabelColor])
            s.draw(at: CGPoint(x: bounds.midX - s.size().width / 2, y: bounds.midY - 8)); return
        }
        var pos: [CGPoint] = orbs.indices.map { i in
            let o = orbs[i]
            let drift = o.kind == .goal ? 0.8 : 1.4
            return screen(o.x + sin(t * 0.5 + Double(i) * 1.7) * drift, o.y + cos(t * 0.43 + Double(i) * 2.3) * drift)
        }
        _ = pos
        let focus: Set<Int>? = {
            guard let sel = selection.flatMap({ index[$0] }) ?? hover else { return nil }
            var s: Set<Int> = [sel]
            for l in links where l.a == sel || l.b == sel { s.insert(l.a); s.insert(l.b) }
            return s
        }()
        // hazes: one per goal cluster, in its intent colour, plus the centre glow
        let space = CGColorSpaceCreateDeviceRGB()
        func haze(_ c: CGPoint, _ radius: CGFloat, _ colour: NSColor, _ alpha: CGFloat) {
            let cols = [colour.withAlphaComponent(alpha).cgColor, colour.withAlphaComponent(alpha * 0.35).cgColor, colour.withAlphaComponent(0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: space, colors: cols, locations: [0, 0.45, 1]) else { return }
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
        }
        var cx = 0.0, cy = 0.0
        for p in pos { cx += p.x; cy += p.y }
        cx /= Double(pos.count); cy /= Double(pos.count)
        haze(CGPoint(x: cx, y: cy), 460 * zoom, DayMapCanvasView.blue, 0.2)
        for (i, o) in orbs.enumerated() where o.kind == .goal {
            let members = orbs.indices.filter { orbs[$0].goal == o.id }
            var mx = 0.0, my = 0.0, spread = 60.0
            for m in members { mx += pos[m].x; my += pos[m].y }
            mx /= Double(max(1, members.count)); my /= Double(max(1, members.count))
            for m in members { spread = max(spread, hypot(pos[m].x - mx, pos[m].y - my)) }
            let colour = i % 2 == 0 ? DayMapCanvasView.blue : DayMapCanvasView.deep
            haze(CGPoint(x: mx, y: my), (spread + 110) * zoom, colour, i == (selection.flatMap { index[$0] }) ? 0.3 : 0.18)
        }
        // lines
        for l in links {
            let a = pos[l.a], b = pos[l.b]
            let inFocus = focus.map { $0.contains(l.a) && $0.contains(l.b) } ?? true
            let alpha: CGFloat = (focus == nil ? (l.strong ? 0.22 : 0.11) : (inFocus ? 0.6 : 0.04))
            ctx.setStrokeColor(DayMapCanvasView.blue.withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(l.strong ? 1.2 : 0.8)
            ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        }
        // orbs, big first so small ones sit on top
        let order = orbs.indices.sorted { orbs[$0].r > orbs[$1].r }
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)                 // labels are screen-space: they never shrink with the map
        let goalFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
        for i in order {
            let o = orbs[i], p = pos[i]
            let r = o.r * zoom
            let colour = DayMapCanvasView.colour(o.kind, intent: o.intent)
            let dim: CGFloat = focus == nil ? (o.hub ? 0.75 : 1) : (focus!.contains(i) ? 1 : 0.22)
            let isSel = selection == o.id, isHover = hover == i
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: r * (isSel || isHover ? 2.2 : 1.4), color: colour.withAlphaComponent(0.55 * dim).cgColor)
            ctx.setFillColor(colour.withAlphaComponent(0.42 * dim).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.restoreGState()
            // the sphere: a lighter inner disc with its highlight up and left
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)); ctx.clip()
            let core = NSColor.white.blended(withFraction: o.kind == .goal ? 0.15 : 0.5, of: colour) ?? colour
            let cols = [core.withAlphaComponent(0.98 * dim).cgColor, colour.withAlphaComponent(0.9 * dim).cgColor, colour.withAlphaComponent(0.3 * dim).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: cols, locations: [0, 0.5, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: p.x - r * 0.16, y: p.y - r * 0.18), startRadius: 0, endCenter: p, endRadius: r * 1.02, options: [.drawsAfterEndLocation])
            }
            ctx.restoreGState()
            ctx.setStrokeColor(colour.withAlphaComponent((isSel ? 0.95 : 0.45) * dim).cgColor)
            ctx.setLineWidth(isSel ? 2 : 1)
            ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            if isSel {
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor); ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: CGRect(x: p.x - r - 6, y: p.y - r - 6, width: r * 2 + 12, height: r * 2 + 12))
            }
        }
        // labels: goals first, then the rest by size; each finds a free spot (below, above, right, left) or stays quiet
        var placed: [CGRect] = []
        let orbRects: [CGRect] = orbs.indices.map { i in let r = orbs[i].r * zoom; return CGRect(x: pos[i].x - r, y: pos[i].y - r, width: r * 2, height: r * 2) }
        let labelOrder = orbs.indices.sorted { a, b in
            let pa = orbs[a].kind == .goal ? 0 : (selection == orbs[a].id || hover == a ? 1 : 2), pb = orbs[b].kind == .goal ? 0 : (selection == orbs[b].id || hover == b ? 1 : 2)
            return pa != pb ? pa < pb : orbs[a].r > orbs[b].r
        }
        for i in labelOrder {
            let o = orbs[i], p = pos[i], r = o.r * zoom
            let isSel = selection == o.id, isHover = hover == i
            let dim: CGFloat = focus == nil ? (o.hub ? 0.75 : 1) : (focus!.contains(i) ? 1 : 0.22)
            let wanted = o.kind == .goal || o.r * zoom >= 8 || isSel || isHover || (focus?.contains(i) ?? false)
            guard wanted, dim > 0.3 || isSel else { continue }
            let f = o.kind == .goal ? goalFont : font
            let shadow = NSShadow(); shadow.shadowBlurRadius = 6; shadow.shadowColor = NSColor.black.withAlphaComponent(0.9); shadow.shadowOffset = .zero
            let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byWordWrapping   // goals wrap to two lines; the last line truncates
            let attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: NSColor.white.withAlphaComponent((o.hub ? 0.7 : 0.92) * dim), .shadow: shadow, .paragraphStyle: para]
            let maxW: CGFloat = o.kind == .goal ? 200 : 150
            let text = NSAttributedString(string: o.label, attributes: attrs)
            let lines: CGFloat = o.kind == .goal ? 2 : 1
            var size = text.boundingRect(with: CGSize(width: maxW, height: f.pointSize * 1.3 * lines + 2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]).size
            size.width = min(maxW, ceil(size.width) + 2); size.height = ceil(size.height)
            let gap: CGFloat = 5
            let candidates = [CGRect(x: p.x - size.width / 2, y: p.y + r + gap, width: size.width, height: size.height),
                              CGRect(x: p.x - size.width / 2, y: p.y - r - gap - size.height, width: size.width, height: size.height),
                              CGRect(x: p.x + r + gap, y: p.y - size.height / 2, width: size.width, height: size.height),
                              CGRect(x: p.x - r - gap - size.width, y: p.y - size.height / 2, width: size.width, height: size.height)]
            // score each spot by how much it covers other labels (bad) and other orbs (worse the bigger they are); take the quietest
            func cost(_ c: CGRect) -> CGFloat {
                var k: CGFloat = 0
                for r in placed { let x = r.intersection(c.insetBy(dx: -3, dy: -2)); if !x.isNull { k += x.width * x.height * 3 } }
                for (j, orr) in orbRects.enumerated() where j != i { let x = orr.insetBy(dx: orr.width * 0.12, dy: orr.height * 0.12).intersection(c); if !x.isNull { k += x.width * x.height } }
                return k
            }
            let scored = candidates.map { ($0, cost($0)) }
            guard let best = scored.min(by: { $0.1 < $1.1 }) else { continue }
            if best.1 > 0, !(o.kind == .goal || isSel || isHover) { continue }                  // small things stay quiet when crowded
            if best.1 > 0, o.kind == .goal, !isSel, !isHover, best.1 > size.width * size.height * 1.2 { continue }  // even a goal yields when it would be unreadable
            let rect = best.0
            placed.append(rect)
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
        if let h = hover, orbs[h].kind != .goal, orbs[h].minutes > 0 {
            let s = NSAttributedString(string: "\(orbs[h].kind.label) · \(GoldfishReport.mins(orbs[h].minutes))", attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: NSColor.white.withAlphaComponent(0.6)])
            let p = pos[h]; let sz = s.size()
            s.draw(at: CGPoint(x: p.x - sz.width / 2, y: p.y + orbs[h].r * zoom + 5 + font.pointSize + 6))
        }
    }

    // MARK: mouse

    private func orb(at p: CGPoint) -> Int? {
        var best: Int? = nil; var bd = CGFloat.greatestFiniteMagnitude
        for (i, o) in orbs.enumerated() {
            let s = screen(o.x, o.y); let d = hypot(s.x - p.x, s.y - p.y)
            if d < max(14, o.r * zoom + 6), d < bd { bd = d; best = i }
        }
        return best
    }
    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let h = orb(at: p)
        if h != hover { hover = h; needsDisplay = true }
        NSCursor.pointingHand.set(); if h == nil { NSCursor.arrow.set() }
    }
    override func mouseExited(with event: NSEvent) { hover = nil; needsDisplay = true }
    override func mouseDown(with event: NSEvent) { dragLast = convert(event.locationInWindow, from: nil); dragMoved = false }
    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let l = dragLast { pan.x += p.x - l.x; pan.y += p.y - l.y; if hypot(p.x - l.x, p.y - l.y) > 2 { dragMoved = true } }
        dragLast = p; needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        defer { dragLast = nil }
        if event.clickCount == 2 { fit(); return }
        guard !dragMoved else { return }
        let p = convert(event.locationInWindow, from: nil)
        let hit = orb(at: p).map { orbs[$0].id }
        selection = hit
        onSelect?(hit)
    }
    override func scrollWheel(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let before = world(p)
        let factor = exp(-event.scrollingDeltaY * 0.01)
        zoom = max(0.35, min(3.5, zoom * factor))
        let after = world(p)
        pan.x += (after.x - before.x) * zoom; pan.y += (after.y - before.y) * zoom
        needsDisplay = true
    }
    func fit() { needsFit = true; needsDisplay = true }
    func zoom(by f: CGFloat) { zoom = max(0.35, min(3.5, zoom * f)); needsDisplay = true }
}

/// SwiftUI wrapper for the map.
struct DayMapCanvas: NSViewRepresentable {
    var graph: DayMapGraph?
    @Binding var selection: String?
    var showActivities: Bool
    var fitToken: Int

    func makeNSView(context: Context) -> DayMapCanvasView {
        let v = DayMapCanvasView(frame: .zero)
        v.onSelect = { id in Task { @MainActor in selection = id } }
        return v
    }
    func updateNSView(_ v: DayMapCanvasView, context: Context) {
        if v.showActivities != showActivities { v.showActivities = showActivities }
        v.setGraph(graph)
        if v.selection != selection { v.selection = selection }
        if context.coordinator.fitToken != fitToken { context.coordinator.fitToken = fitToken; v.fit() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var fitToken = 0 }
}
