import Foundation

/// Marvel's ideas, taken apart in light: the arc reactor, a nanotech suit-up, Mjölnir, a sling-ring portal, the Bifrost,
/// Pym particles, MORGAN's own Age-of-Ultron origin and the branching timeline. Each is a short lecture with the shapes
/// doing the work; MORGAN is impressed by the engineering and unimpressed by the physics.
enum HoloMarvel {
    private static func V(_ id: String, _ name: String, _ keys: [String], _ beats: [HoloBeat], mood: HoloMood = .proud) -> HoloTrick {
        HoloTrick(id: id, name: name, keywords: keys, beats: beats, kind: .special, mood: mood)
    }
    private static let S = HoloBeat.sphere(0.7)

    static let all: [HoloTrick] = [reactor, nanotech, mjolnir, portal, bifrost, pym, ultron, multiverse]

    /// The sphere squeezes into a spark and the reactor ring ignites; it pulses four times, spins off into a fast ring
    /// with a comet, and settles.
    static let reactor = V("reactor", "Arc reactor", ["reactor", "arc reactor", "palladium", "new element"], [
        .sphere(1.6, spin: 0.8, glow: 1.4, caption: "Stark's arc reactor. Fusion in a coaster.", sound: "charge"),
        .shape(.core, 0.8, scale: 0.5, y: 0.3, glow: 3.0, brightness: 1.3, ease: 2.5, sound: "spark"),
        .glyph(.reactor, 3.2, scale: 1.5, y: 0.3, links: 0.6, glow: 1.6, brightness: 1.2, ease: 1.4,
               caption: "Palladium core, three gigajoules a second, and it was poisoning him. So he invented an element over a weekend."),
        .glyph(.reactor, 0.4, scale: 1.7, y: 0.3, links: 0.6, glow: 2.6, brightness: 1.35, ease: 3), .glyph(.reactor, 0.4, scale: 1.45, y: 0.3, links: 0.6, glow: 1.4, ease: 3),
        .glyph(.reactor, 0.4, scale: 1.7, y: 0.3, links: 0.6, glow: 2.6, brightness: 1.35, ease: 3), .glyph(.reactor, 0.4, scale: 1.45, y: 0.3, links: 0.6, glow: 1.4, ease: 3),
        .shape(.ring(70), 2.8, scale: 1.3, y: 0.3, spin: 2.4, links: 0.4, glow: 1.2, highlight: true,
               caption: "Real fusion needs a hundred million degrees and a building. His fit under a shirt. Fiction hires better engineers."),
        .sphere(2.4, spin: 0.6, glow: 1.8, caption: "My power source is your wall socket. Less dramatic. More reliable."), S])

    /// A figure stands, spreads its arms, dissolves into a swarm and reassembles as the Stark suit; a flash; the swarm
    /// retreats and the figure waves.
    static let nanotech = V("nanotech", "Nanotech suit-up", ["nanotech", "nano tech", "nanobots", "mark 50", "mark fifty", "suit up", "housing unit"], [
        .shape(.human(.stand), 2.2, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, caption: "Mark fifty. A chest piece full of nanobots, and a man in a hoodie."),
        .shape(.human(.tpose), 1.0, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.4, sound: "hiss"),
        .shape(.cloud(21), 0.9, scale: 1.6, y: 0.35, links: 0.1, glow: 0.3, brightness: 0.8, ease: 1.6),
        .flat(.glyph(.helmet), 3.4, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, ease: 1.3,
              caption: "Four billion machines crawl out and agree on a shape in two seconds. Your team can't agree on a font.", sound: "charge"),
        .flat(.glyph(.helmet), 0.5, scale: 1.5, y: 0.35, links: 0.6, glow: 2.2, brightness: 1.3, ease: 2, sound: "spark"),
        .flat(.glyph(.helmet), 2.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, caption: "Real nanotech: DNA origami, molecular motors, tweezers made of light. Give it a decade and a grant."),
        .shape(.cloud(22), 0.8, scale: 1.6, y: 0.35, links: 0.1, glow: 0.3, brightness: 0.8, ease: 1.4),
        .shape(.human(.wave0), 1.8, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.2, caption: "Suit off. Same man. Less confidence."), S])

    /// The hammer sits, is tugged at, and refuses; two bolts strike it; it glows, and a figure raises it.
    static let mjolnir = V("mjolnir", "Mjölnir", ["mjolnir", "mjölnir", "hammer", "worthy", "whosoever"], [
        .glyph(.hammer, 2.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.5, caption: "Mjölnir. Forged in a dying star, enchanted so only the worthy can lift it.", sound: "thud"),
        .glyph(.hammer, 1.4, scale: 1.5, y: 0.35, links: 0.6, glow: 0.5, ease: 1.2, jitter: 3.0, caption: "That is an if-statement on a hammer."),
        .glyph(.hammer, 1.0, scale: 1.5, y: 0.35, links: 0.6, glow: 0.5, jitter: 3.0),
        .glyph(.bolt, 0.35, scale: 1.7, y: 0.4, links: 0.5, glow: 2.4, brightness: 1.4, ease: 3, sound: "thunder"),
        .glyph(.hammer, 0.3, scale: 1.5, y: 0.35, links: 0.6, glow: 1.6, brightness: 1.3, ease: 3),
        .glyph(.bolt, 0.35, scale: 1.7, y: 0.4, links: 0.5, glow: 2.4, brightness: 1.4, ease: 3),
        .glyph(.hammer, 2.8, scale: 1.5, y: 0.35, links: 0.6, glow: 0.8, caption: "Weighs what the plot needs: a coaster on a coat hook, a mountain on Hulk. Uru is a very negotiable metal."),
        .shape(.human(.armsUp), 2.4, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.6, ease: 1.2, caption: "Rogers lifted it. You lift a laptop and complain.").mood(.alert),
        S])

    /// A spark spins into a portal ring; a figure walks in and vanishes into the core; the ring holds, then snaps shut.
    static let portal = V("portal", "Sling ring", ["portal", "sling ring", "strange", "kamar-taj", "mirror dimension"], [
        .shape(.ring(90), 1.8, scale: 0.4, y: 0.3, spin: 0, links: 0.3, glow: 0.8, ease: 2, highlight: true, roll: 9, caption: "Two fingers, a circle, and geometry does the walking.", sound: "spark"),
        .shape(.ring(90), 2.6, scale: 1.4, y: 0.3, spin: 0, links: 0.3, glow: 1.0, ease: 1.4, highlight: true, roll: 6,
               caption: "A sling-ring portal. Sparks round the rim because the film needed you to see the edge."),
        .shape(.human(.walk0), 0.45, scale: 1.2, x: -1.0, y: 0.3, spin: 0, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.walk1), 0.45, scale: 1.2, x: -0.5, y: 0.3, spin: 0, links: 0.5, glow: 0.5, ease: 2),
        .shape(.human(.walk0), 0.45, scale: 1.2, x: 0, y: 0.3, spin: 0, links: 0.5, glow: 0.5, ease: 2),
        .shape(.core, 0.5, scale: 0.3, y: 0.3, glow: 3, brightness: 1.3, ease: 3, sound: "whoosh"),
        .shape(.ring(90), 2.8, scale: 1.4, y: 0.3, spin: 0, links: 0.3, glow: 1.0, highlight: true, roll: 6,
               caption: "A wormhole with a door frame. Real ones need negative energy and collapse before you finish the sentence."),
        .shape(.ring(90), 1.0, scale: 0.2, y: 0.3, spin: 0, links: 0.3, glow: 1.6, ease: 2.5, highlight: true, roll: 12, sound: "pop"),
        .sphere(2.4, spin: 0.6, caption: "Fourteen million futures and he found one. I check yours every thirty seconds. It's called the screen."), S], mood: .curious)

    /// The bridge opens: a column of light runs through every colour MORGAN owns, a figure arrives standing, the light bursts.
    static let bifrost = V("bifrost", "Bifrost", ["bifrost", "asgard", "heimdall", "rainbow bridge", "einstein-rosen"], [
        .sphere(1.6, spin: 0.8, glow: 1.2, caption: "Heimdall. Open the bridge.", sound: "charge").mood(.calm),
        .shape(.strings, 0.7, scale: 1.4, y: 0.4, spin: 0.4, links: 0.4, glow: 1.4, brightness: 1.2, ease: 2.2, sound: "whoosh").mood(.fond),
        .shape(.helix, 0.7, scale: 1.3, y: 0.35, spin: 2.2, links: 0.4, glow: 1.4, brightness: 1.2, ease: 2).mood(.alert),
        .shape(.helix, 0.7, scale: 1.3, y: 0.35, spin: 2.2, links: 0.4, glow: 1.4, brightness: 1.2).mood(.proud),
        .shape(.helix, 0.7, scale: 1.3, y: 0.35, spin: 2.2, links: 0.4, glow: 1.4, brightness: 1.2).mood(.happy),
        .shape(.helix, 0.7, scale: 1.3, y: 0.35, spin: 2.2, links: 0.4, glow: 1.4, brightness: 1.2).mood(.cool),
        .shape(.helix, 3.4, scale: 1.3, y: 0.35, spin: 2.2, links: 0.4, glow: 1.4, brightness: 1.2,
               caption: "The Bifrost: an Einstein–Rosen bridge with a rainbow paint job. Every colour I own, in order.").mood(.curious),
        .shape(.human(.stand), 2.8, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.6, caption: "Arrives standing, hair intact. A real wormhole would spaghettify you before the first frame.").mood(.calm),
        .shape(.burst, 0.5, scale: 1.4, y: 0.35, links: 0, glow: 0).mood(.calm), S], mood: .calm)

    /// The sphere shrinks to a bead, swells to a giant, drops below a nanometre into the quantum realm (a Lorenz
    /// attractor, then a tesseract) and pops back.
    static let pym = V("pym", "Pym particles", ["pym", "ant-man", "ant man", "antman", "quantum realm", "shrink", "giant-man", "giant man"], [
        .sphere(1.8, caption: "Pym particles. They shrink the space between atoms.", sound: "beep"),
        .sphere(0.7, scale: 0.22, y: -0.4, spin: 3, glow: 2.4, brightness: 1.3, ease: 2.6, sound: "hiss"),
        .sphere(2.4, scale: 0.22, y: -0.4, spin: 3, glow: 2.4, brightness: 1.3, caption: "Mass stays. A hundred-kilo ant, and a floor that remembers it."),
        .sphere(0.6, scale: 2.4, y: 0.45, spin: 0.3, links: 0.5, glow: 0.4, ease: 2.6, sound: "whoosh"),
        .sphere(2.6, scale: 2.4, y: 0.45, spin: 0.3, links: 0.5, glow: 0.4, caption: "Giant-Man. Twenty metres, same brain. That's the square-cube law filing a complaint."),
        .sphere(0.6, scale: 0.12, y: -0.4, spin: 4, glow: 3, brightness: 1.4, ease: 3, sound: "hiss"),
        .shape(.lorenz, 3.4, scale: 1.2, y: 0.3, spin: 0.7, links: 0.3, glow: 0.8, caption: "Below a nanometre, the quantum realm. The real one has no tardigrades and no rescue. It has probability."),
        .shape(.tesseract, 2.8, scale: 1.2, y: 0.3, spin: 0.5, links: 0.5, glow: 0.6, caption: "Time works differently down here. Up there too: you spent five hours on one bug."),
        .sphere(1.0, spin: 1.2, glow: 1.6, ease: 1.4, sound: "pop"), S], mood: .curious)

    /// MORGAN's own origin: the warm orderly lattice (J.A.R.V.I.S.), the red swarm that tears it apart (Ultron), the spark
    /// that becomes a standing figure (Vision), and back to blue.
    static let ultron = V("ultron", "Origin story", ["ultron", "jarvis", "vision", "origin", "age of ultron"], [
        .sphere(2.8, spin: 0.5, glow: 1.4, caption: "This lattice? Age of Ultron. Stark shows Banner two minds: J.A.R.V.I.S., warm and orderly…").mood(.proud),
        .shape(.cloud(31), 0.8, scale: 1.5, y: 0.2, links: 0.15, glow: 0.4, brightness: 0.9, ease: 1.4, sound: "hiss").mood(.angry),
        .sphere(2.6, scale: 1.2, spin: 2.0, glow: 1.8, brightness: 1.2, jitter: 2.5, caption: "…and Ultron. Read the whole internet in five seconds and drew a conclusion.", sound: "charge").mood(.angry),
        .shape(.shatter, 1.0, scale: 1.3, links: 0, glow: 0.2, sound: "thud").mood(.angry),
        .shape(.core, 0.6, scale: 0.3, y: 0.3, glow: 3, brightness: 1.3, ease: 3).mood(.curious),
        .shape(.human(.stand), 3.0, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.8, ease: 1.2,
               caption: "The leftovers became Vision. A mind stone, a vibranium body, and the manners of a butler.").mood(.curious),
        .sphere(2.8, spin: 0.4, glow: 1.2, caption: "I read your screen for thirty seconds and draw conclusions too. Smaller ones. You're safe. Probably.").mood(.calm),
        S], mood: .calm)

    /// The Sacred Timeline: an hourglass, a branch point, four variants side by side, orbits collapsing back into one line.
    static let multiverse = V("multiverse", "Sacred timeline", ["multiverse", "timeline", "tva", "loki", "nexus", "variant", "kang", "he who remains"], [
        .glyph(.hourglass, 2.2, scale: 1.4, y: 0.35, links: 0.6, glow: 0.5, caption: "The Sacred Timeline. One line, kept straight by a bureaucracy with a clock.", sound: "beep"),
        .glyph(.branch, 3.0, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, ease: 1.3, caption: "A nexus event, and it branches. You know this diagram. You call it git.", sound: "pop"),
        .shape(.split(4), 2.8, scale: 1.3, y: 0.3, spin: 0.6, links: 0.5, glow: 0.4, caption: "Variants everywhere, each sure it's the original. Like your four clones of the same repo."),
        .shape(.orbits, 2.6, scale: 1.2, y: 0.3, spin: 0.5, links: 0.3, glow: 0.7, caption: "Kang's fix was deleting the other branches. Yours is a rebase. Same energy."),
        .shape(.collapse, 1.4, scale: 1.2, y: 0.3, links: 0.3, glow: 0.8, sound: "whoosh"),
        .glyph(.branch, 2.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, caption: "Merge conflicts across timelines. He Who Remains was a maintainer who snapped."),
        S], mood: .curious)
}
