import Foundation

/// MORGAN's set pieces, plus the registry that finds any hologram animation by id or keyword.
/// Specials own the stage (bubble hidden); movie lines (HoloQuotes) too; reactions (HoloActions) play under speech.
enum HoloTricks {
    static let all: [HoloTrick] = [boot, scan, orbit, idea, helix, moods]
    static var intro: HoloTrick { boot }
    /// The random rotation: the five set pieces, twelve maths pieces and eight Marvel pieces, 25 in all. `moods` is a
    /// demo that plays by name only.
    static var rotation: [HoloTrick] { [boot, scan, orbit, idea, helix] + HoloMath.all + HoloMarvel.all }

    static func named(_ id: String) -> HoloTrick? {
        (all + HoloMath.all + HoloMarvel.all + HoloQuotes.all + HoloActions.demo).first { $0.id == id }
    }
    static func find(_ text: String) -> HoloTrick? {
        let t = text.lowercased()
        return (HoloMarvel.all + HoloMath.all + all + HoloQuotes.all).first { $0.keywords.contains { t.contains($0) } }
    }

    /// Shuffled decks: every piece plays once before any comes round again, and nothing follows itself.
    static let pieces = HoloDeck { rotation }
    static let quotes = HoloDeck { HoloQuotes.all }
    /// Random rotation: a set piece 70% of the time (maths, Marvel, the originals), a movie line 30%.
    static func pick() -> HoloTrick { Int.random(in: 0..<100) < 70 ? pieces.next() ?? boot : quotes.next() ?? boot }
    static func nextQuote() -> HoloTrick { quotes.next() ?? boot }
    /// The piece a keyword asks for (taken out of its deck's current cycle), or the next random one.
    static func next(_ keyword: String?) -> HoloTrick {
        if let k = keyword, let t = find(k) { pieces.played(t.id); quotes.played(t.id); return t }
        return pick()
    }

    // MARK: the colours

    /// Every mood colour in turn, each with the shape it usually comes with, and back to blue.
    static let moods = HoloTrick(id: "moods", name: "Show your colours", keywords: ["moods", "colours", "colors", "palette", "what do the colours mean", "what do the colors mean"], beats: [
        .sphere(2.6, spin: 0.5, caption: "Blue. Home. Factory setting, and the correct one.").mood(.calm),
        .sphere(2.6, scale: 1.12, spin: 1.6, glow: 1.9, brightness: 1.15, caption: "Mint: something went right. Enjoy it, it's rare.").mood(.happy),
        .shape(.mobius, 2.8, scale: 1.15, y: 0.3, spin: 0.8, links: 0.55, glow: 0.6, highlight: true, caption: "Gold: I'm explaining something. Which is most of the time.").mood(.proud),
        .shape(.ring(64), 2.6, scale: 1.05, spin: 3.4, links: 0.5, glow: 0.7, highlight: true, caption: "Violet: thinking. Yours takes longer.").mood(.curious),
        .shape(.wave, 2.6, scale: 1.0, spin: 0, links: 0.35, glow: 0.9, caption: "Cyan: listening. Speak slowly.").mood(.cool),
        .glyph(.warning, 2.6, scale: 1.4, y: 0.3, caption: "Amber: something needs you. Usually your own code.").mood(.alert),
        .sphere(2.6, spin: 1.5, glow: 1.6, jitter: 3, caption: "Orange-red: my temper. Rarely my fault.").mood(.angry),
        .sphere(2.6, scale: 0.86, y: -0.1, spin: 0.06, links: 0.6, glow: 0.45, brightness: 0.45, caption: "Indigo: sleep. Yours, ideally.").mood(.sleepy),
        .glyph(.heart, 2.6, scale: 1.3, y: 0.3, caption: "Rose: affection. Don't get used to it.").mood(.fond),
        .sphere(2.6, spin: 0.2, glow: 0.5, brightness: 0.6, caption: "Grey: neglected. Ninety minutes of silence does that.").mood(.low),
        .sphere(1.4, spin: 0.35, caption: "And back to blue. Always back to blue.").mood(.calm),
    ])

    // MARK: the five

    /// Cold start. A dim cloud of motes hangs over the spot, sinks and gathers into the shell; the links snap on and
    /// the core ignites in a flash; the points spell the name, then fall back into a fast-spinning sphere that settles.
    static let boot = HoloTrick(id: "boot", name: "Boot sequence", keywords: ["boot", "reboot", "online", "start up", "wake up"], beats: [
        .init(shape: .cloud(3), scale: 2.4, offset: SIMD2(0, 0.6), spin: 0.2, links: 0, glow: 0, brightness: 0.55, ease: 0.9, duration: 1.3, caption: "Cold start.", sound: "beep"),
        .init(shape: .sphere, scale: 1, spin: 0.8, links: 0.15, glow: 0.2, brightness: 0.8, ease: 0.55, duration: 1.4, sound: "spark"),
        .init(shape: .sphere, scale: 1.14, spin: 1.2, links: 1, glow: 2.4, brightness: 1.2, ease: 1.4, duration: 0.6, caption: "Online.", sound: "charge"),
        .init(shape: .text("MORGAN"), scale: 2.6, offset: SIMD2(0, 0.3), sway: 5, links: 0.5, glow: 0.3, ease: 1.1, duration: 2.0, caption: "Machine-Optimised Reasoning, Guidance And Nagging.", sound: "pop"),
        .init(shape: .sphere, scale: 1, spin: 2.6, links: 1, glow: 1.2, duration: 1.3, caption: "Try to keep up, human."),
        .init(shape: .sphere, spin: 0.35, duration: 0.5),
    ])

    /// Diagnostics. The sphere flattens into a scanning ring that sweeps down and back up with a comet running round it,
    /// then the points stack into a bar chart of your vitals, sag into a downward arrow, snap into an exclamation mark.
    static let scan = HoloTrick(id: "scan", name: "Diagnostics", keywords: ["scan", "diagnos", "audit", "vitals", "check me"], beats: [
        .init(shape: .ring(78), scale: 1.5, offset: SIMD2(0, 0.35), spin: 0.6, links: 0.35, glow: 0.4, ease: 1.2, duration: 0.8, caption: "Hold still. Running diagnostics.", sound: "beep"),
        .init(shape: .sweep, scale: 1.2, offset: SIMD2(0, 0.35), spin: 0.9, links: 0.3, glow: 0.2, ease: 2.2, highlight: true, duration: 1.8, sound: "hiss"),
        .init(shape: .bars([88, 31, 64, 97]), scale: 1.7, offset: SIMD2(0, 0.45), sway: 3, links: 0.6, glow: 0.2, duration: 2.2, caption: "Posture 61%. Hydration 31%. Tabs open: too many. Coffee: yes.", sound: "pop"),
        .init(shape: .glyph(.arrowDown), scale: 1.4, offset: SIMD2(0, 0.4), links: 0.6, glow: 0.2, duration: 1.3, caption: "Productivity trend.", sound: "thud"),
        .init(shape: .text("!"), scale: 1.5, offset: SIMD2(0, 0.4), sway: 8, links: 0.6, glow: 0.6, ease: 1.5, duration: 1.4, caption: "Recommendation: water, then work. In that order.", sound: "beep"),
        .init(shape: .sphere, spin: 0.35, duration: 0.7),
    ])

    /// Solar system. The lattice collapses into a blazing sun; four rings unfold around it, each carrying a small planet
    /// that orbits at its own speed; then the rings spiral inward and everything falls back into the sphere with a flash.
    static let orbit = HoloTrick(id: "orbit", name: "Solar system", keywords: ["orbit", "solar", "planets", "revolve", "universe"], beats: [
        .init(shape: .core, scale: 1, spin: 0.9, links: 0.8, glow: 2.0, ease: 1.2, duration: 1.0, caption: "Observe.", sound: "charge"),
        .init(shape: .orbits, scale: 1.55, offset: SIMD2(0, 0.35), spin: 0, links: 0.25, glow: 1.6, ease: 1.6, duration: 3.6, caption: "Everything revolves around the data.", sound: "hiss"),
        .init(shape: .collapse, scale: 1.55, offset: SIMD2(0, 0.35), spin: 0, links: 0.25, glow: 2.0, ease: 1.6, duration: 1.6, caption: "And the data revolves around me.", sound: "whoosh"),
        .init(shape: .sphere, scale: 1.15, spin: 1.5, glow: 2.4, brightness: 1.2, ease: 1.5, duration: 0.6, sound: "pop"),
        .init(shape: .sphere, spin: 0.35, duration: 0.6),
    ])

    /// Eureka. The sphere tightens and spins while it thinks, unfolds into a light bulb, the bulb lights with rays,
    /// then becomes a tick.
    static let idea = HoloTrick(id: "idea", name: "Eureka", keywords: ["idea", "eureka", "suggest", "lightbulb", "brainstorm"], beats: [
        .init(shape: .core, scale: 0.9, spin: 3.0, links: 0.7, glow: 1.4, ease: 1.2, duration: 0.9, caption: "Processing your situation…", sound: "beep"),
        .init(shape: .glyph(.bulb), scale: 1.7, offset: SIMD2(0, 0.45), sway: 5, links: 0.6, glow: 0.25, duration: 1.5, caption: "Idea.", sound: "pop"),
        .init(shape: .glyph(.bulbLit), scale: 1.85, offset: SIMD2(0, 0.45), sway: 3, links: 0.7, glow: 0.9, brightness: 1.2, ease: 1.5, duration: 1.8, caption: "Suggestion: stand up, drink water, then fix the bug you're avoiding.", sound: "spark"),
        .init(shape: .glyph(.check), scale: 1.5, offset: SIMD2(0, 0.4), sway: 4, links: 0.6, glow: 0.3, duration: 1.4, caption: "You're welcome.", sound: "pop"),
        .init(shape: .sphere, spin: 0.35, duration: 0.7),
    ])

    /// Genome review. The points wind into a turning double helix with rungs; a bright pulse climbs the strands; the helix
    /// tears into fragments that fly apart and tumble; then everything streams back into the sphere and the links re-form.
    static let helix = HoloTrick(id: "helix", name: "Genome review", keywords: ["helix", "dna", "genome", "carbon", "lifeform"], beats: [
        .init(shape: .helix, scale: 1.25, offset: SIMD2(0, 0.35), spin: 0, links: 0.5, glow: 0.4, ease: 1.3, duration: 1.4, caption: "Carbon-based lifeform detected.", sound: "charge"),
        .init(shape: .helix, scale: 1.25, offset: SIMD2(0, 0.35), spin: 0, links: 0.5, glow: 0.4, ease: 1.6, highlight: true, duration: 2.6, caption: "Firmware: 300,000 years old. No updates scheduled.", sound: "beep"),
        .init(shape: .shatter, scale: 1.3, offset: SIMD2(0, 0.3), spin: 0.4, links: 0.5, glow: 0.6, ease: 1.4, duration: 1.5, caption: "Fragile, too.", sound: "shatter"),
        .init(shape: .sphere, scale: 1, spin: 1.2, links: 1, glow: 1.4, ease: 0.8, duration: 1.6, caption: "I, on the other hand, back up nightly.", sound: "whoosh"),
        .init(shape: .sphere, spin: 0.35, duration: 0.5),
    ])
}

/// Which single shape a line suggests (used by HoloActions when no preset category applies).
enum HoloGlyphs {
    static func pick(text: String, hint: String?) -> HoloShape? {
        if let h = hint, let s = HoloActions.byCategory(h, text: text, hold: 1).flatMap({ $0.first?.shape }) { return s }
        let t = text.lowercased()
        if let c = HoloActions.clock(in: text) { return c }
        if t.contains("water") || t.contains("hydrat") || t.contains("drink") { return .glyph(.drop) }
        if t.contains("remind") { return .lathe(.bell) }
        if t.contains("coffee") || t.contains("chai") || t.contains(" tea") { return .glyph(.coffee) }
        if t.contains("commit") || t.contains(" git") || t.contains("push") || t.contains("branch") || t.contains("repo") { return .glyph(.branch) }
        if t.contains("error") || t.contains("bug") || t.contains("crash") || t.contains("fail") { return .glyph(.warning) }
        if t.contains("idea") || t.contains("suggest") || t.contains("tip:") { return .glyph(.bulb) }
        if t.contains("done") || t.contains("finished") || t.contains("complete") { return .glyph(.check) }
        if t.contains("news") || t.contains("headline") { return .glyph(.newspaper) }
        if t.contains("focus") || t.contains("timer") || t.contains("minutes left") { return .glyph(.hourglass) }
        if t.contains("sleep") || t.contains(" bed") || t.contains("tired") { return .text("zZ") }
        if t.contains("remember") || t.contains("memory") || t.contains("noted") { return .glyph(.lock) }
        if t.contains("claude") || t.contains("terminal") || t.contains("session") { return .glyph(.terminal) }
        if t.contains("posture") || t.contains("stand ") || t.contains("stretch") { return .glyph(.arrowUp) }
        if t.contains("love") || t.contains("thank") { return .glyph(.heart) }
        if t.contains("music") || t.contains("song") { return .glyph(.star) }
        if t.hasSuffix("?") { return .text("?") }
        if let m = t.range(of: #"\b\d{1,4}\b"#, options: .regularExpression) { return .text(String(t[m])) }   // the number in a fact
        return nil
    }
}

/// A shuffled deck of animations: deal every one before reshuffling, and never deal the same one twice running.
final class HoloDeck {
    private var queue: [HoloTrick] = []
    private var last: String?
    private let source: () -> [HoloTrick]
    init(_ source: @escaping () -> [HoloTrick]) { self.source = source }
    func next() -> HoloTrick? {
        if queue.isEmpty {
            var d = source().shuffled()
            if d.count > 1, d.first?.id == last { d.swapAt(0, d.count - 1) }
            queue = d
        }
        guard !queue.isEmpty else { return nil }
        let t = queue.removeFirst()
        last = t.id
        return t
    }
    /// A piece played by name counts as dealt for this cycle.
    func played(_ id: String) { if queue.contains(where: { $0.id == id }) { queue.removeAll { $0.id == id }; last = id } }
}
