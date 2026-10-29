import AppKit
import SwiftUI

/// The memory map, flat: every entity you acted on is a dot; every line is an action that joined two of them (thicker for
/// more). Hover a line for the action, click it to open that activity. Pulses of light run along the lines and brighten
/// both ends as they arrive. Labels never overlap. Drag to move, scroll to zoom, double-click to fit.
final class DayMapFlatView: NSView {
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
    var showContext = false { didSet { rebuild(force: true) } }
    private var actionLinks: [String: DayMapGraph.ActionEdge] = [:]
    private var hoverLink: Int? = nil
    var onOpenActivity: ((Int64) -> Void)?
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
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in Task { @MainActor in self?.step() } }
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
    static weak var current: DayMapFlatView?
    private(set) var lastLayoutMs = 0.0
    private var hiddenCount = 0                                               // entities beyond the cap, left to search
    static let maxOrbs = 320                                             // more than this is a wall of dots, and the layout's cost grows with the square
    /// Numbers for scripted checks: how many orbs, whether every position is finite, the spread, the zoom.
    func probe() -> String {
        func i(_ d: Double?) -> String { guard let d, d.isFinite else { return "nan" }; return "\(Int(max(-1e9, min(1e9, d))))" }
        let xs = orbs.map(\.x), ys = orbs.map(\.y)
        let finite = orbs.filter { $0.x.isFinite && $0.y.isFinite }.count
        return "orbs \(orbs.count) (+\(hiddenCount) hidden) · finite \(finite) · x \(i(xs.min()))…\(i(xs.max())) · y \(i(ys.min()))…\(i(ys.max())) · zoom \(String(format: "%.2f", zoom)) · pan \(i(pan.x)),\(i(pan.y)) · links \(links.count) · layout \(Int(lastLayoutMs)) ms · bounds \(Int(bounds.width))×\(Int(bounds.height))"
    }
    private func rebuild(force: Bool) {
        DayMapFlatView.current = self
        guard let g = graph else { orbs = []; links = []; index = [:]; key = ""; needsDisplay = true; return }
        let k = g.date + "|" + DayMapGraph.signature(g.spans) + "|\(g.actionEdges.count)|\(showContext)"
        guard force || k != key else { return }
        key = k
        let old = Dictionary(uniqueKeysWithValues: orbs.map { ($0.id, $0) })
        var out: [Orb] = []
        var ix: [String: Int] = [:]
        func add(_ o: Orb) { ix[o.id] = out.count; out.append(o) }
        // the nodes: every entity acted on (tools and sites only when asked for), sized by time spent with it
        let cast = showContext ? g.everything() : g.majors()
        let shown = cast.nodes.filter { n in n.minutes > 0 || cast.edges.contains { $0.a == n.id || $0.b == n.id } }
        let degree: [String: Int] = cast.edges.reduce(into: [:]) { d, e in d[e.a, default: 0] += 1; d[e.b, default: 0] += 1 }
        let behind = showContext ? 0 : g.nodes.filter { ![.activity, .goal, .person, .tool].contains($0.kind) && !$0.kind.isContext && $0.minutes > 0 }.count
        let ranked = shown.sorted { a, b in
            let da = degree[a.id] ?? 0, db = degree[b.id] ?? 0
            return da != db ? da > db : a.minutes > b.minutes
        }
        hiddenCount = max(0, ranked.count - DayMapFlatView.maxOrbs) + behind
        for (i, n) in ranked.prefix(DayMapFlatView.maxOrbs).enumerated() {
            let a = Double(i) * 2.39996, ring = 60.0 + 26.0 * sqrt(Double(i))
            let hub = n.kind.isContext && n.kind != .tool
            var o = Orb(id: n.id, kind: n.kind, label: n.label, minutes: n.minutes, intent: "", hub: hub, x: cos(a) * ring, y: sin(a) * ring,
                        r: hub ? 9 : 10 + min(22, sqrt(max(0.5, n.minutes)) * 2.4 + Double(min(6, degree[n.id] ?? 0))), goal: nil)
            if let p = old[n.id] { o.x = p.x; o.y = p.y }
            add(o)
        }
        var ls: [Link] = []
        for e in cast.edges { if let i = ix[e.a], let j = ix[e.b] { ls.append(Link(a: i, b: j, w: min(4, 0.6 + Double(e.spans.count) * 0.6), strong: e.spans.count >= 2 || e.minutes >= 5)) } }
        var seen = Set(ls.map { "\($0.a)-\($0.b)" })
        for e in g.edges where showContext && e.s.hasPrefix("e") && e.t.hasPrefix("e") {  // the standing relations: ticket in project, page on site
            guard let i = ix[e.s], let j = ix[e.t] else { continue }
            let key = i < j ? "\(i)-\(j)" : "\(j)-\(i)"
            if seen.insert(key).inserted { ls.append(Link(a: i, b: j, w: 0.4, strong: false)) }
        }
        orbs = out; links = ls; index = ix
        actionLinks = Dictionary(uniqueKeysWithValues: cast.edges.compactMap { e in (ix[e.a].flatMap { i in ix[e.b].map { j in (min(i, j), max(i, j)) } }).map { ("\($0.0)-\($0.1)", e) } })
        let t0 = CFAbsoluteTimeGetCurrent()
        for _ in 0..<280 { relax(0.9) }
        lastLayoutMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        settle = 90
        needsFit = true
        needsDisplay = true
    }
    /// Zoom and pan so every orb and its label is in view, with a margin.
    private func fitToContent() {
        guard !orbs.isEmpty, bounds.width > 50, bounds.height > 50 else { return }
        var minX = Double.greatestFiniteMagnitude, minY = minX, maxX = -minX, maxY = -minX
        for o in orbs where o.x.isFinite && o.y.isFinite { minX = min(minX, o.x - o.r - 70); maxX = max(maxX, o.x + o.r + 70); minY = min(minY, o.y - o.r - 30); maxY = max(maxY, o.y + o.r + 46) }
        guard maxX > minX, maxY > minY else { return }
        let w = max(200, maxX - minX), h = max(200, maxY - minY)
        zoom = max(0.12, min(1.6, min((bounds.width - 40) / w, (bounds.height - 60) / h)))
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
            let rest = (a.r + b.r) * 2.0 + 48 + (l.strong ? 0 : 40)
            let f = (d - rest) * (l.strong ? 0.035 : 0.012) * min(2, l.w)
            dx /= d; dy /= d
            orbs[l.a].vx += dx * f; orbs[l.a].vy += dy * f; orbs[l.b].vx -= dx * f; orbs[l.b].vy -= dy * f
        }
        for i in 0..<n {
            // gentle pull to the centre, so the clusters stay together
            let c = 0.006
            orbs[i].vx -= orbs[i].x * c; orbs[i].vy -= orbs[i].y * c
            // no orb crosses the map in one step: with hundreds of nodes the springs otherwise feed back until the positions overflow
            let speed = sqrt(orbs[i].vx * orbs[i].vx + orbs[i].vy * orbs[i].vy)
            if speed > 90 { orbs[i].vx *= 90 / speed; orbs[i].vy *= 90 / speed }
            orbs[i].x += orbs[i].vx * damp; orbs[i].y += orbs[i].vy * damp
            orbs[i].vx *= 0.55; orbs[i].vy *= 0.55
            if !orbs[i].x.isFinite || !orbs[i].y.isFinite || abs(orbs[i].x) > 1e5 || abs(orbs[i].y) > 1e5 { orbs[i].x = Double(i % 7) * 30 - 90; orbs[i].y = Double(i % 5) * 30 - 60; orbs[i].vx = 0; orbs[i].vy = 0 }
        }
    }
    private func step() {
        if settle > 0 { relax(0.6); settle -= 1 }
        needsDisplay = true                                                     // the drift and the hover live in draw()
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
        let pos: [CGPoint] = orbs.indices.map { i in
            let o = orbs[i]
            let drift = 1.0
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
        if cx.isFinite, cy.isFinite, zoom.isFinite { haze(CGPoint(x: cx, y: cy), 460 * zoom, DayMapPalette.blue, 0.2) }
        var degree = [Int](repeating: 0, count: orbs.count)
        for l in links { degree[l.a] += 1; degree[l.b] += 1 }
        let hubs = orbs.indices.sorted { degree[$0] > degree[$1] }.prefix(4)
        for (i, h) in hubs.enumerated() {
            let colour = i % 2 == 0 ? DayMapPalette.blue : DayMapPalette.deep
            haze(pos[h], (90 + orbs[h].r * 2) * zoom, colour, h == (selection.flatMap { index[$0] }) ? 0.3 : 0.16)
        }
        // lines
        for (li, l) in links.enumerated() {
            let a = pos[l.a], b = pos[l.b]
            let inFocus = focus.map { $0.contains(l.a) && $0.contains(l.b) } ?? true
            let lit = hoverLink == li
            let alpha: CGFloat = lit ? 0.9 : (focus == nil ? (l.strong ? 0.26 : 0.12) : (inFocus ? 0.65 : 0.04))
            ctx.setStrokeColor((lit ? DayMapPalette.bright : DayMapPalette.blue).withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(CGFloat(l.w) * (lit ? 1.6 : 1) * max(0.6, min(1.4, zoom)))
            ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        }
        // pulses: a point of light runs along every link from the goal (or the first end) to the other, and lands as a brief glow
        var arrival: [Int: CGFloat] = [:]
        for (li, l) in links.enumerated() {
            let fromGoal = orbs[l.b].kind == .goal && orbs[l.a].kind != .goal
            let (src, dst) = fromGoal ? (l.b, l.a) : (l.a, l.b)
            let inFocus = focus.map { $0.contains(l.a) && $0.contains(l.b) } ?? true
            guard inFocus || focus == nil else { continue }
            let period = l.strong ? 4.0 : 7.0
            let phase = Double((li * 7919) % 1000) / 1000
            let tt = ((t / period) + phase).truncatingRemainder(dividingBy: 1)
            let a = pos[src], b = pos[dst]
            let x = a.x + (b.x - a.x) * tt, y = a.y + (b.y - a.y) * tt
            let bright = DayMapPalette.bright
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 8, color: bright.withAlphaComponent(0.9).cgColor)
            for k in 0..<4 {                                                       // a short tail behind the head
                let tk = tt - Double(k) * 0.012
                guard tk >= 0 else { continue }
                let px = a.x + (b.x - a.x) * tk, py = a.y + (b.y - a.y) * tk
                let r: CGFloat = k == 0 ? 2.6 : 1.6
                ctx.setFillColor(bright.withAlphaComponent((k == 0 ? 0.95 : 0.35 - CGFloat(k) * 0.08) * (focus == nil ? 1 : (inFocus ? 1 : 0.2))).cgColor)
                ctx.fillEllipse(in: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2))
            }
            ctx.restoreGState()
            _ = (x, y)
            if tt > 0.9 { arrival[dst] = max(arrival[dst] ?? 0, CGFloat((tt - 0.9) / 0.1)) }        // landing: the far end glows
            if tt < 0.06 { arrival[src] = max(arrival[src] ?? 0, CGFloat(1 - tt / 0.06)) }       // leaving: the near end flickers
        }
        // orbs, big first so small ones sit on top
        let order = orbs.indices.sorted { orbs[$0].r > orbs[$1].r }
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)                 // labels are screen-space: they never shrink with the map
        let goalFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
        for i in order {
            let o = orbs[i], p = pos[i]
            let r = o.r * zoom * (1 + 0.035 * sin(t * 1.1 + Double(i) * 0.9))                   // a slow breath, each on its own beat
            let colour = DayMapPalette.colour(o.kind, intent: o.intent)
            let dim: CGFloat = focus == nil ? (o.hub ? 0.75 : 1) : (focus!.contains(i) ? 1 : 0.22)
            let isSel = selection == o.id, isHover = hover == i
            let landing = arrival[i] ?? 0
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: r * (isSel || isHover ? 2.2 : 1.4 + landing * 1.2), color: colour.withAlphaComponent((0.55 + landing * 0.4) * dim).cgColor)
            ctx.setFillColor(colour.withAlphaComponent((0.42 + landing * 0.3) * dim).cgColor)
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
        if hover == nil, let li = hoverLink, li < links.count, let edge = actionLinks["\(min(links[li].a, links[li].b))-\(max(links[li].a, links[li].b))"] {
            let a = pos[links[li].a], b = pos[links[li].b]
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let text = edge.label + (edge.spans.count > 1 ? "  · \(edge.spans.count) actions" : "") + "  · \(GoldfishReport.mins(edge.minutes))"
            let s = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .medium), .foregroundColor: NSColor.white])
            let sz = s.size(); let box = CGRect(x: mid.x - sz.width / 2 - 8, y: mid.y - sz.height / 2 - 5, width: sz.width + 16, height: sz.height + 10)
            ctx.setFillColor(NSColor(red: 0.05, green: 0.09, blue: 0.18, alpha: 0.95).cgColor); ctx.addPath(CGPath(roundedRect: box, cornerWidth: 7, cornerHeight: 7, transform: nil)); ctx.fillPath()
            ctx.setStrokeColor(DayMapPalette.blue.withAlphaComponent(0.6).cgColor); ctx.setLineWidth(1); ctx.addPath(CGPath(roundedRect: box, cornerWidth: 7, cornerHeight: 7, transform: nil)); ctx.strokePath()
            s.draw(at: CGPoint(x: box.minX + 8, y: box.minY + 5))
        }
        if let h = hover, orbs[h].kind != .goal, orbs[h].minutes > 0 {
            let s = NSAttributedString(string: "\(orbs[h].kind.label) · \(GoldfishReport.mins(orbs[h].minutes))", attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: NSColor.white.withAlphaComponent(0.6)])
            let p = pos[h]; let sz = s.size()
            s.draw(at: CGPoint(x: p.x - sz.width / 2, y: p.y + orbs[h].r * zoom + 5 + font.pointSize + 6))
        }
        if hiddenCount > 0 {                                                          // a wide scope: the most active are drawn, the rest are a search away
            let note = showContext ? "The \(orbs.count) most active of \(orbs.count + hiddenCount) · search finds the rest" : "People and the tools you worked in · \(hiddenCount) things behind Everything · search finds any of them"
            let s = NSAttributedString(string: note, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.white.withAlphaComponent(0.45)])
            s.draw(at: CGPoint(x: bounds.minX + 14, y: bounds.minY + 10))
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
    private func link(at p: CGPoint) -> Int? {
        var best: Int? = nil; var bd: CGFloat = 7
        for (i, l) in links.enumerated() where actionLinks["\(min(l.a, l.b))-\(max(l.a, l.b))"] != nil {
            let a = screen(orbs[l.a].x, orbs[l.a].y), b = screen(orbs[l.b].x, orbs[l.b].y)
            let dx = b.x - a.x, dy = b.y - a.y; let len2 = max(1, dx * dx + dy * dy)
            let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
            let d = hypot(p.x - (a.x + dx * t), p.y - (a.y + dy * t))
            if d < bd { bd = d; best = i }
        }
        return best
    }
    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let h = orb(at: p)
        let hl = h == nil ? link(at: p) : nil
        if h != hover || hl != hoverLink { hover = h; hoverLink = hl; needsDisplay = true }
        if h != nil || hl != nil { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }
    override func mouseExited(with event: NSEvent) { hover = nil; hoverLink = nil; needsDisplay = true }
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
        if let hit = orb(at: p).map({ orbs[$0].id }) { selection = hit; onSelect?(hit); return }
        if let li = link(at: p), let edge = actionLinks["\(min(links[li].a, links[li].b))-\(max(links[li].a, links[li].b))"], let sid = edge.spans.last {
            onOpenActivity?(sid); return                                            // a line is an action: open the activity behind it
        }
        selection = nil; onSelect?(nil)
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

/// SwiftUI wrapper for the flat map.
struct DayMapFlat: NSViewRepresentable {
    var graph: DayMapGraph?
    @Binding var selection: String?
    var showContext: Bool
    var fitToken: Int

    func makeNSView(context: Context) -> DayMapFlatView {
        let v = DayMapFlatView(frame: .zero)
        v.onSelect = { id in Task { @MainActor in selection = id } }
        v.onOpenActivity = { sid in Task { @MainActor in selection = "a\(sid)" } }
        return v
    }
    func updateNSView(_ v: DayMapFlatView, context: Context) {
        if v.showContext != showContext { v.showContext = showContext }
        v.setGraph(graph)
        if v.selection != selection { v.selection = selection }
        if context.coordinator.fitToken != fitToken { context.coordinator.fitToken = fitToken; v.fit() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var fitToken = 0 }
}
