import AppKit
import SwiftUI
import SceneKit

/// Morgan's own light, as a palette for the map: the dot blue, the deep blue of its links, the bright core, and one warm
/// accent from its mood palette (the gold it shows off in) for the humans, so people are the only thing that is not blue.
enum DayMapPalette {
    static let blue = NSColor(red: 0.31, green: 0.72, blue: 1.0, alpha: 1)          // #4FB8FF, the dots
    static let deep = NSColor(red: 0.12, green: 0.37, blue: 0.84, alpha: 1)         // #1F5FD6, the links
    static let bright = NSColor(red: 0.87, green: 0.97, blue: 1.0, alpha: 1)        // #DFF7FF, the lit core
    static let ice = NSColor(red: 0.55, green: 0.85, blue: 1.0, alpha: 1)
    static let slate = NSColor(red: 0.40, green: 0.50, blue: 0.68, alpha: 1)
    static let mint = NSColor(red: 0.42, green: 0.86, blue: 0.78, alpha: 1)     // tools: the apps you worked in
    static let gold = NSColor(red: 1.0, green: 0.82, blue: 0.40, alpha: 1)          // #FFD166, showing off
    static let amber = NSColor(red: 1.0, green: 0.68, blue: 0.20, alpha: 1)         // #FFAD33, needs you
    static let field = NSColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1)
    static func colour(_ kind: NodeKind, intent: String = "") -> NSColor {
        switch kind {
        case .goal: return bright
        case .project, .repo: return blue
        case .ticket, .pr: return ice
        case .file, .doc, .topic, .command: return deep.blended(withFraction: 0.35, of: blue) ?? deep
        case .tool: return mint
        case .site, .page, .search, .org: return slate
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
}

/// Label visibility per frame, off the main actor: goals always, things when the camera is near, the focus set bright.
final class LabelFade: NSObject, SCNSceneRendererDelegate {
    struct Item { let id: String; let node: SCNNode; let goal: Bool; let hub: Bool; let radius: CGFloat }
    private let lock = NSLock()
    private var items: [Item] = []
    private var soft: [SCNNode] = []              // hazes and glows: they fade as the camera comes close, so zooming in stays clear
    private var focus: Set<String>? = nil
    func set(items: [Item], soft: [SCNNode]) { lock.lock(); self.items = items; self.soft = soft; lock.unlock() }
    func set(focus: Set<String>?) { lock.lock(); self.focus = focus; lock.unlock() }
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard let cam = renderer.pointOfView else { return }
        lock.lock(); let items = self.items, soft = self.soft, focus = self.focus; lock.unlock()
        let c = cam.worldPosition
        func dist(_ n: SCNNode) -> CGFloat { let p = n.worldPosition; return CGFloat(sqrt(pow(Double(p.x - c.x), 2) + pow(Double(p.y - c.y), 2) + pow(Double(p.z - c.z), 2))) }
        // only the nearest few things get a name, goals and the focus always; and no two names may cover each other on screen
        let ranked = items.filter { !$0.goal }.map { ($0, dist($0.node)) }.sorted { $0.1 < $1.1 }
        let allowed = Set(ranked.prefix(18).map { $0.0.id })
        let order = items.sorted { a, b in
            let pa = a.goal ? 0 : (focus?.contains(a.id) == true ? 1 : 2), pb = b.goal ? 0 : (focus?.contains(b.id) == true ? 1 : 2)
            return pa != pb ? pa < pb : dist(a.node) < dist(b.node)
        }
        var taken: [CGRect] = []
        let viewH = CGFloat((renderer as? SCNView)?.bounds.height ?? 800), fov = CGFloat((cam.camera?.fieldOfView ?? 48) * .pi / 180)
        for it in order {
            let d = dist(it.node)
            var o: CGFloat = it.goal ? 1 : (allowed.contains(it.id) ? (d < 26 ? 1 : d < 36 ? (36 - d) / 10 : 0) : 0)
            if it.hub && !it.goal { o *= 0.8 }
            if let focus { o = focus.contains(it.id) ? 1 : o * 0.2 }
            if o > 0.05, let plane = it.node.geometry as? SCNPlane, let parent = it.node.parent {
                // where the sphere is on screen, and how big the label is there
                let centre = renderer.projectPoint(parent.worldPosition)
                let pxPerUnit = viewH / (2 * max(0.1, d) * tan(fov / 2))
                let w = plane.width * pxPerUnit, h = plane.height * pxPerUnit, r = it.radius * pxPerUnit
                let gap: CGFloat = 4 * pxPerUnit / max(1, pxPerUnit)
                // candidates in screen space: below, above, right, left of the sphere
                let spots: [CGPoint] = [CGPoint(x: CGFloat(centre.x), y: CGFloat(centre.y) - r - gap - h / 2), CGPoint(x: CGFloat(centre.x), y: CGFloat(centre.y) + r + gap + h / 2),
                                        CGPoint(x: CGFloat(centre.x) + r + gap + w / 2, y: CGFloat(centre.y)), CGPoint(x: CGFloat(centre.x) - r - gap - w / 2, y: CGFloat(centre.y))]
                var placed = false
                for sp in spots {
                    let rect = CGRect(x: sp.x - w / 2, y: sp.y - h / 2, width: w, height: h).insetBy(dx: -2, dy: -1)
                    if taken.contains(where: { $0.intersects(rect) }) { continue }
                    taken.append(rect)
                    let world = renderer.unprojectPoint(SCNVector3(sp.x, sp.y, centre.z))
                    let local = parent.convertPosition(world, from: nil)
                    if abs(it.node.position.x - local.x) > 0.001 || abs(it.node.position.y - local.y) > 0.001 || abs(it.node.position.z - local.z) > 0.001 { it.node.position = local }
                    placed = true; break
                }
                if !placed { o = it.goal || focus?.contains(it.id) == true ? o * 0.35 : 0 }
            }
            if abs(it.node.opacity - o) > 0.02 { it.node.opacity = o }
        }
        for n in soft {
            let d = dist(n)
            let o: CGFloat = d < 6 ? 0 : d < 16 ? (d - 6) / 10 : 1
            if abs(n.opacity - o) > 0.02 { n.opacity = o }
        }
    }
}

/// The memory map in three dimensions: every entity you acted on is a glowing sphere, every line an action that joined two
/// of them, laid out by a force simulation in 3D with hazes around the best-connected. Drag to orbit, scroll to zoom,
/// option-drag to pan, double-click to frame everything; click a sphere to select it and the camera orbits around it, so
/// any entity can be looked at from every angle.
final class DayMapSceneView: SCNView {
    struct Orb {
        var id: String
        var kind: NodeKind
        var label: String
        var minutes: Double
        var intent: String
        var hub: Bool
        var x: Double, y: Double, z: Double
        var vx = 0.0, vy = 0.0, vz = 0.0
        var r: Double
        var goal: String?
    }
    struct Link { var a: Int; var b: Int; var w: Double; var strong: Bool }

    private var orbs: [Orb] = []
    private var links: [Link] = []
    private var index: [String: Int] = [:]
    private var key = ""
    private var graph: DayMapGraph?
    private let world = SCNNode()                 // everything that turns
    private var orbNodes: [String: SCNNode] = [:]
    private var labelNodes: [String: SCNNode] = [:]
    private var linkNode = SCNNode()
    private var focusLinkNode = SCNNode()
    private var hazeNode = SCNNode()
    private let halo = SCNNode()
    private let fader = LabelFade()
    private var softNodes: [SCNNode] = []
    private var hover: String?
    /// The open map, for scripted checks (`daymap.probe`).
    nonisolated(unsafe) static weak var current: DayMapSceneView?
    private var downAt: CGPoint?
    private var moved = false
    var onSelect: ((String?) -> Void)?
    var selection: String? { didSet { if selection != oldValue { applyFocus() } } }
    var showContext = false { didSet { rebuild(force: true) } }
    var autoOrbit = false { didSet { applyOrbit() } }

    override init(frame: NSRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        let s = SCNScene()
        scene = s
        backgroundColor = DayMapPalette.field
        s.background.contents = DayMapPalette.field
        s.fogColor = DayMapPalette.field
        s.fogStartDistance = 34; s.fogEndDistance = 95; s.fogDensityExponent = 1.4
        antialiasingMode = .multisampling4X
        autoenablesDefaultLighting = false
        allowsCameraControl = true
        delegate = fader
        defaultCameraController.interactionMode = .orbitTurntable
        defaultCameraController.inertiaEnabled = true
        defaultCameraController.minimumVerticalAngle = -80; defaultCameraController.maximumVerticalAngle = 80
        let cam = SCNCamera(); cam.fieldOfView = 48; cam.zNear = 0.2; cam.zFar = 600
        let camNode = SCNNode(); camNode.camera = cam; camNode.position = SCNVector3(0, 4, 42); camNode.look(at: SCNVector3Zero)
        s.rootNode.addChildNode(camNode)
        pointOfView = camNode
        s.rootNode.addChildNode(world)
        world.addChildNode(hazeNode); world.addChildNode(linkNode); world.addChildNode(focusLinkNode)
        let ring = SCNTorus(ringRadius: 1, pipeRadius: 0.03)
        ring.firstMaterial = DayMapSceneView.glowMaterial(.white, alpha: 0.95, additive: false)
        halo.geometry = ring
        halo.constraints = [SCNBillboardConstraint()]
        halo.categoryBitMask = DayMapSceneView.decorMask
        halo.isHidden = true
        world.addChildNode(halo)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        rendersContinuously = window != nil                                       // no GPU work while the window is closed
        if window != nil { DayMapSceneView.current = self }
    }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    // MARK: graph → orbs (3D force layout)

    func setGraph(_ g: DayMapGraph?) { graph = g; rebuild(force: false) }

    private func rebuild(force: Bool) {
        guard let g = graph else { orbs = []; links = []; index = [:]; key = ""; buildScene(); return }
        let k = g.date + "|" + DayMapGraph.signature(g.spans) + "|\(g.actionEdges.count)|\(showContext)"
        guard force || k != key else { return }
        key = k
        let old = Dictionary(uniqueKeysWithValues: orbs.map { ($0.id, $0) })
        var out: [Orb] = []; var ix: [String: Int] = [:]
        func add(_ o: Orb) { ix[o.id] = out.count; out.append(o) }
        let cast = showContext ? g.everything() : g.majors()
        let shown = cast.nodes.filter { n in n.minutes > 0 || cast.edges.contains { $0.a == n.id || $0.b == n.id } }
        let degree: [String: Int] = cast.edges.reduce(into: [:]) { d, e in d[e.a, default: 0] += 1; d[e.b, default: 0] += 1 }
        let ranked = shown.sorted { a, b in                                       // the most active first; beyond the cap the rest are a search away
            let da = degree[a.id] ?? 0, db = degree[b.id] ?? 0
            return da != db ? da > db : a.minutes > b.minutes
        }.prefix(DayMapFlatView.maxOrbs)
        for (i, n) in ranked.enumerated() {
            // a spiral on a sphere: the best-connected near the centre, the rest around them
            let t = Double(i) + 0.5, count = Double(max(1, ranked.count))
            let th = acos(max(-1, min(1, 1 - 2 * t / count))), ph = Double(i) * 2.39996
            let rad = 2.5 + 5.5 * sqrt(t / count)
            let hub = n.kind.isContext && n.kind != .tool
            var o = Orb(id: n.id, kind: n.kind, label: n.label, minutes: n.minutes, intent: "", hub: hub,
                        x: sin(th) * cos(ph) * rad, y: cos(th) * rad * 0.7, z: sin(th) * sin(ph) * rad,
                        r: hub ? 0.3 : 0.32 + min(0.7, sqrt(max(0.5, n.minutes)) * 0.08 + Double(min(6, degree[n.id] ?? 0)) * 0.04), goal: nil)
            if let p = old[n.id] { o.x = p.x; o.y = p.y; o.z = p.z }
            add(o)
        }
        var ls: [Link] = []
        for e in cast.edges { if let i = ix[e.a], let j = ix[e.b] { ls.append(Link(a: i, b: j, w: min(3, 0.6 + Double(e.spans.count) * 0.5), strong: e.spans.count >= 2 || e.minutes >= 5)) } }
        var seen = Set(ls.map { "\($0.a)-\($0.b)" })
        for e in g.edges where showContext && e.s.hasPrefix("e") && e.t.hasPrefix("e") {
            guard let i = ix[e.s], let j = ix[e.t] else { continue }
            if seen.insert(i < j ? "\(i)-\(j)" : "\(j)-\(i)").inserted { ls.append(Link(a: i, b: j, w: 0.4, strong: false)) }
        }
        orbs = out; links = ls; index = ix
        for _ in 0..<320 { relax() }
        buildScene()
    }

    private func relax() {
        let n = orbs.count
        guard n > 1 else { return }
        for i in 0..<n {
            for j in (i + 1)..<n {
                var dx = orbs[i].x - orbs[j].x, dy = orbs[i].y - orbs[j].y, dz = orbs[i].z - orbs[j].z
                let d2 = max(0.01, dx * dx + dy * dy + dz * dz)
                let want = (orbs[i].r + orbs[j].r) * 2.4 + 1.3
                let d = sqrt(d2)
                if d < want * 2 {
                    let f = (want * want) / d2 * 0.05
                    dx /= d; dy /= d; dz /= d
                    orbs[i].vx += dx * f; orbs[i].vy += dy * f; orbs[i].vz += dz * f
                    orbs[j].vx -= dx * f; orbs[j].vy -= dy * f; orbs[j].vz -= dz * f
                }
            }
        }
        for l in links {
            let a = orbs[l.a], b = orbs[l.b]
            var dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z
            let d = max(0.01, sqrt(dx * dx + dy * dy + dz * dz))
            let rest = (a.r + b.r) * 2.0 + 1.4 + (l.strong ? 0 : 1.2)
            let f = (d - rest) * (l.strong ? 0.035 : 0.012) * min(2, l.w)
            dx /= d; dy /= d; dz /= d
            orbs[l.a].vx += dx * f; orbs[l.a].vy += dy * f; orbs[l.a].vz += dz * f
            orbs[l.b].vx -= dx * f; orbs[l.b].vy -= dy * f; orbs[l.b].vz -= dz * f
        }
        for i in 0..<n {
            let c = 0.006
            orbs[i].vx -= orbs[i].x * c; orbs[i].vy -= orbs[i].y * c * 1.6; orbs[i].vz -= orbs[i].z * c
            // no orb crosses the map in one step: with hundreds of nodes the springs otherwise feed back until the positions overflow
            let speed = sqrt(orbs[i].vx * orbs[i].vx + orbs[i].vy * orbs[i].vy + orbs[i].vz * orbs[i].vz)
            if speed > 0.8 { let k = 0.8 / speed; orbs[i].vx *= k; orbs[i].vy *= k; orbs[i].vz *= k }
            orbs[i].x += orbs[i].vx * 0.9; orbs[i].y += orbs[i].vy * 0.9; orbs[i].z += orbs[i].vz * 0.9
            orbs[i].vx *= 0.55; orbs[i].vy *= 0.55; orbs[i].vz *= 0.55
            if !orbs[i].x.isFinite || !orbs[i].y.isFinite || !orbs[i].z.isFinite || abs(orbs[i].x) > 1e4 || abs(orbs[i].y) > 1e4 || abs(orbs[i].z) > 1e4 {
                orbs[i].x = Double(i % 7) * 0.5 - 1.5; orbs[i].y = Double(i % 5) * 0.5 - 1; orbs[i].z = Double(i % 3) * 0.5 - 0.5; orbs[i].vx = 0; orbs[i].vy = 0; orbs[i].vz = 0
            }
        }
    }

    // MARK: scene

    static func glowMaterial(_ colour: NSColor, alpha: CGFloat, additive: Bool) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        if additive {
            m.diffuse.contents = colour.blended(withFraction: 1 - alpha, of: .black) ?? colour      // additive: brightness is the alpha
            m.blendMode = .add
        } else {
            m.diffuse.contents = colour.withAlphaComponent(alpha)
            m.blendMode = .alpha
        }
        m.writesToDepthBuffer = !additive && alpha > 0.9
        m.readsFromDepthBuffer = true
        m.isDoubleSided = false
        return m
    }
    /// A soft round glow as a billboarded sprite: colour at the centre fading to nothing, drawn additively.
    static func glowSprite(_ colour: NSColor, size: CGFloat, alpha: CGFloat) -> SCNNode {
        let px = 128
        let img = NSImage(size: NSSize(width: px, height: px))
        img.lockFocus()
        let c = CGPoint(x: CGFloat(px) / 2, y: CGFloat(px) / 2)
        let dim = colour.blended(withFraction: 1 - alpha, of: .black) ?? colour
        let g = NSGradient(colorsAndLocations: (dim, 0), (dim.blended(withFraction: 0.6, of: .black) ?? dim, 0.35), (NSColor.black, 1))
        g?.draw(fromCenter: c, radius: 0, toCenter: c, radius: CGFloat(px) / 2, options: [])
        img.unlockFocus()
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = img; m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true
        plane.firstMaterial = m
        let n = SCNNode(geometry: plane)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = -20
        n.categoryBitMask = DayMapSceneView.decorMask
        return n
    }
    static let clickMask = 1 << 1                                                  // sphere cores: the only thing a click can land on
    static let decorMask = 1 << 2                                                  // glows, hazes, labels, rings
    private func label(_ text: String, font: NSFont, colour: NSColor, maxWidth: CGFloat, lines: Int) -> SCNNode {
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byWordWrapping
        let shadow = NSShadow(); shadow.shadowBlurRadius = 5; shadow.shadowColor = NSColor.black.withAlphaComponent(0.95); shadow.shadowOffset = .zero
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour, .paragraphStyle: para, .shadow: shadow])
        var size = s.boundingRect(with: CGSize(width: maxWidth, height: font.pointSize * 1.3 * CGFloat(lines) + 2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]).size
        size = CGSize(width: ceil(size.width) + 12, height: ceil(size.height) + 10)
        let scale: CGFloat = 2
        let img = NSImage(size: CGSize(width: size.width * scale, height: size.height * scale))
        img.lockFocus()
        NSGraphicsContext.current?.cgContext.scaleBy(x: scale, y: scale)
        s.draw(with: CGRect(x: 6, y: 5, width: size.width - 12, height: size.height - 10), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        img.unlockFocus()
        let k: CGFloat = 1 / 27                                              // points → world units
        let plane = SCNPlane(width: size.width * k, height: size.height * k)
        let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = img; m.emission.contents = img; m.isDoubleSided = true; m.blendMode = .alpha
        m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
        plane.firstMaterial = m
        let n = SCNNode(geometry: plane)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = 100
        n.categoryBitMask = DayMapSceneView.decorMask
        return n
    }
    private func buildScene() {
        for n in orbNodes.values { n.removeFromParentNode() }
        for n in labelNodes.values { n.removeFromParentNode() }
        orbNodes = [:]; labelNodes = [:]
        hazeNode.childNodes.forEach { $0.removeFromParentNode() }
        softNodes = []
        linkNode.geometry = nil; focusLinkNode.geometry = nil
        halo.isHidden = true
        guard !orbs.isEmpty else { return }
        // hazes: the centre, then one per goal cluster, all in Morgan blue
        func haze(at p: SCNVector3, radius: CGFloat, colour: NSColor, alpha: CGFloat) {
            let n = DayMapSceneView.glowSprite(colour, size: radius * 2.2, alpha: alpha)
            n.position = p; n.renderingOrder = -30
            hazeNode.addChildNode(n); softNodes.append(n)
        }
        var cx = 0.0, cy = 0.0, cz = 0.0
        for o in orbs { cx += o.x; cy += o.y; cz += o.z }
        let cnt = Double(orbs.count); cx /= cnt; cy /= cnt; cz /= cnt
        haze(at: SCNVector3(cx, cy, cz), radius: 12, colour: DayMapPalette.blue, alpha: 0.22)
        var degree = [Int](repeating: 0, count: orbs.count)
        for l in links { degree[l.a] += 1; degree[l.b] += 1 }
        let hubs = orbs.indices.sorted { degree[$0] > degree[$1] }.prefix(4)
        for (i, h) in hubs.enumerated() {
            let o = orbs[h]
            haze(at: SCNVector3(o.x, o.y, o.z), radius: CGFloat(2.2 + o.r * 2), colour: i % 2 == 0 ? DayMapPalette.blue : DayMapPalette.deep, alpha: 0.24)
        }
        // spheres: a lit core inside a soft shell, plus a glow shell drawn additively
        for o in orbs {
            let colour = DayMapPalette.colour(o.kind, intent: o.intent)
            let node = SCNNode(); node.name = "orb:" + o.id; node.position = SCNVector3(o.x, o.y, o.z)
            let core = SCNSphere(radius: CGFloat(o.r) * 0.62); core.segmentCount = 36
            let coreColour = NSColor.white.blended(withFraction: o.kind == .goal ? 0.15 : 0.45, of: colour) ?? colour
            core.firstMaterial = DayMapSceneView.glowMaterial(coreColour, alpha: o.hub ? 0.75 : 0.98, additive: false)
            let shell = SCNSphere(radius: CGFloat(o.r)); shell.segmentCount = 36
            shell.firstMaterial = DayMapSceneView.glowMaterial(colour, alpha: o.hub ? 0.22 : 0.34, additive: false)
            let coreNode = SCNNode(geometry: core); coreNode.categoryBitMask = DayMapSceneView.clickMask; node.addChildNode(coreNode)
            let shellNode = SCNNode(geometry: shell); shellNode.renderingOrder = 5; shellNode.categoryBitMask = DayMapSceneView.clickMask; node.addChildNode(shellNode)
            let glowNode = DayMapSceneView.glowSprite(colour, size: CGFloat(o.r) * 5.2, alpha: o.hub ? 0.22 : 0.5); glowNode.renderingOrder = -5; node.addChildNode(glowNode); softNodes.append(glowNode)
            world.addChildNode(node)
            orbNodes[o.id] = node
            let isGoal = o.kind == .goal
            let lab = label(o.label, font: NSFont.systemFont(ofSize: isGoal ? 13 : 11.5, weight: isGoal ? .semibold : .medium),
                            colour: NSColor.white.withAlphaComponent(o.hub ? 0.7 : 0.92), maxWidth: isGoal ? 190 : 150, lines: isGoal ? 2 : 1)
            let h = (lab.geometry as? SCNPlane)?.height ?? 0.4
            lab.position = SCNVector3(0, -(CGFloat(o.r) + 0.18 + h / 2), 0)
            node.addChildNode(lab)
            labelNodes[o.id] = lab
        }
        fader.set(items: orbs.compactMap { o in labelNodes[o.id].map { LabelFade.Item(id: o.id, node: $0, goal: o.kind == .goal, hub: o.hub, radius: CGFloat(o.r)) } }, soft: softNodes)
        rebuildLinks()
        applyOrbit()
        applyFocus()
        DispatchQueue.main.async { [weak self] in self?.frameAll() }
    }
    private func lineGeometry(_ pairs: [(Int, Int)], colour: NSColor, alpha: CGFloat) -> SCNGeometry? {
        guard !pairs.isEmpty else { return nil }
        var verts: [SCNVector3] = []; var idx: [Int32] = []
        for (a, b) in pairs {
            idx.append(Int32(verts.count)); verts.append(SCNVector3(orbs[a].x, orbs[a].y, orbs[a].z))
            idx.append(Int32(verts.count)); verts.append(SCNVector3(orbs[b].x, orbs[b].y, orbs[b].z))
        }
        let src = SCNGeometrySource(vertices: verts)
        let el = SCNGeometryElement(indices: idx, primitiveType: .line)
        let g = SCNGeometry(sources: [src], elements: [el])
        g.firstMaterial = DayMapSceneView.glowMaterial(colour, alpha: alpha, additive: false)
        return g
    }
    private func rebuildLinks() {
        let sel = selection.flatMap { index[$0] } ?? hover.flatMap { index[$0] }
        var dim: [(Int, Int)] = [], lit: [(Int, Int)] = []
        for l in links {
            if let s = sel, l.a == s || l.b == s { lit.append((l.a, l.b)) } else { dim.append((l.a, l.b)) }
        }
        linkNode.geometry = lineGeometry(dim, colour: DayMapPalette.blue, alpha: sel == nil ? 0.22 : 0.08)
        focusLinkNode.geometry = lineGeometry(lit, colour: DayMapPalette.bright, alpha: 0.7)
    }
    /// Selection: a ring around the sphere, its links lit, and the camera orbiting around it from now on.
    private func applyFocus() {
        rebuildLinks()
        let focus = selection.flatMap { s in index[s].map { orbs[$0] } }
        if let o = focus, let node = orbNodes[o.id] {
            halo.isHidden = false
            halo.scale = SCNVector3(o.r * 1.7, o.r * 1.7, o.r * 1.7)
            halo.position = node.position
            SCNTransaction.begin(); SCNTransaction.animationDuration = 0.45
            defaultCameraController.target = node.worldPosition
            SCNTransaction.commit()
        } else {
            halo.isHidden = true
            SCNTransaction.begin(); SCNTransaction.animationDuration = 0.45
            defaultCameraController.target = SCNVector3Zero                         // the pivot goes home with the selection
            SCNTransaction.commit()
        }
        if let sel = selection {
            var related: Set<String> = [sel]
            for l in links where orbs[l.a].id == sel || orbs[l.b].id == sel { related.insert(orbs[l.a].id); related.insert(orbs[l.b].id) }
            fader.set(focus: related)
            for (id, n) in orbNodes { n.opacity = related.contains(id) ? 1 : 0.45 }
        } else {
            fader.set(focus: nil)
            for n in orbNodes.values { n.opacity = 1 }
        }
    }
    private func applyOrbit() {
        world.removeAction(forKey: "turn")
        if autoOrbit { world.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 90)), forKey: "turn") }
    }
    /// Frame every sphere, looking at the middle.
    func frameAll() {
        guard !orbs.isEmpty else { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0.5
        defaultCameraController.target = SCNVector3Zero
        defaultCameraController.frameNodes(Array(orbNodes.values))
        SCNTransaction.commit()
    }

    // MARK: mouse (the camera controller keeps its gestures; a click without a drag selects)

    /// The sphere under a point: of everything hit, the one whose centre is closest to the click (so a small sphere in
    /// front of a big one is picked when you aim at it, and the big one when you aim past it).
    private func orbID(at p: CGPoint) -> String? {
        let hits = hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true, .categoryBitMask: DayMapSceneView.clickMask, .boundingBoxOnly: false])
        var best: (String, CGFloat)? = nil
        for h in hits {
            var n: SCNNode? = h.node
            while let node = n {
                if let name = node.name, name.hasPrefix("orb:") {
                    let id = String(name.dropFirst(4))
                    let c = projectPoint(node.worldPosition)
                    let r = CGFloat(index[id].map { orbs[$0].r } ?? 0.3)
                    let d = hypot(CGFloat(c.x) - p.x, CGFloat(c.y) - p.y) / max(0.2, r)          // distance in sphere radii: favours the sphere you aimed at
                    if best == nil || d < best!.1 { best = (id, d) }
                    break
                }
                n = node.parent
            }
        }
        return best?.0
    }
    /// For every sphere in view: project its centre to the screen and ask what a click there would select.
    func probeClickability() -> String {
        var hit = 0, inView = 0, covered = 0, wrong: [String] = []
        for o in orbs {
            guard let node = orbNodes[o.id] else { continue }
            let sp = projectPoint(node.worldPosition)
            let pt = CGPoint(x: CGFloat(sp.x), y: CGFloat(sp.y))
            guard bounds.contains(pt), sp.z > 0, sp.z < 1 else { continue }
            inView += 1
            let got = orbID(at: pt)
            if got == o.id { hit += 1; continue }
            // is the centre hidden behind a nearer sphere? then it is not visible there, and no click could reach it
            let hidden = orbs.contains { other in
                guard other.id != o.id, let on = orbNodes[other.id] else { return false }
                let c = projectPoint(on.worldPosition)
                guard c.z < sp.z else { return false }
                let pxPerUnit = bounds.height / (2 * CGFloat(hypot(hypot(Double(on.worldPosition.x - (pointOfView?.worldPosition.x ?? 0)), Double(on.worldPosition.y - (pointOfView?.worldPosition.y ?? 0))), Double(on.worldPosition.z - (pointOfView?.worldPosition.z ?? 0)))) * tan(CGFloat((pointOfView?.camera?.fieldOfView ?? 48) * .pi / 180) / 2))
                return hypot(CGFloat(c.x) - pt.x, CGFloat(c.y) - pt.y) < CGFloat(other.r) * pxPerUnit
            }
            if hidden { covered += 1 } else if let got { wrong.append("\(o.label.prefix(18)) → \(orbs[index[got] ?? 0].label.prefix(18))") } else { wrong.append("\(o.label.prefix(18)) → nothing") }
        }
        return "\(hit) of \(inView - covered) visible spheres select themselves (\(covered) hidden behind a nearer one)" + (wrong.isEmpty ? "" : "; misses: " + wrong.prefix(5).joined(separator: ", "))
    }
    override func mouseDown(with event: NSEvent) { downAt = convert(event.locationInWindow, from: nil); moved = false; super.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) {
        if let d = downAt { let p = convert(event.locationInWindow, from: nil); if hypot(p.x - d.x, p.y - d.y) > 3 { moved = true } }
        super.mouseDragged(with: event)
    }
    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        defer { downAt = nil }
        if event.clickCount == 2 { frameAll(); return }
        guard !moved else { return }
        let id = orbID(at: convert(event.locationInWindow, from: nil))
        selection = id
        onSelect?(id)
    }
    override func mouseMoved(with event: NSEvent) {
        let id = orbID(at: convert(event.locationInWindow, from: nil))
        if id != hover { hover = id; if selection == nil { rebuildLinks() } }
        if id != nil { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        super.mouseMoved(with: event)
    }
    override func mouseExited(with event: NSEvent) { hover = nil; if selection == nil { rebuildLinks() }; super.mouseExited(with: event) }
}

/// SwiftUI wrapper for the 3D map.
struct DayMapCanvas: NSViewRepresentable {
    var graph: DayMapGraph?
    @Binding var selection: String?
    var showContext: Bool
    var orbit: Bool
    var fitToken: Int

    func makeNSView(context: Context) -> DayMapSceneView {
        let v = DayMapSceneView(frame: .zero)
        v.onSelect = { id in Task { @MainActor in selection = id } }
        return v
    }
    func updateNSView(_ v: DayMapSceneView, context: Context) {
        if v.showContext != showContext { v.showContext = showContext }
        if v.autoOrbit != orbit { v.autoOrbit = orbit }
        v.setGraph(graph)
        if v.selection != selection { v.selection = selection }
        if context.coordinator.fitToken != fitToken { context.coordinator.fitToken = fitToken; v.frameAll() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var fitToken = 0 }
}
