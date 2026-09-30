import Foundation

/// Geometry, trigonometry and the formulas everyone half-remembers, acted out in light. Nearly half of MORGAN's random
/// rotation, because it likes them.
enum HoloMath {
    private static func M(_ id: String, _ name: String, _ keys: [String], _ beats: [HoloBeat]) -> HoloTrick {
        HoloTrick(id: id, name: name, keywords: keys, beats: beats, kind: .special, mood: .proud)
    }
    private static let S = HoloBeat.sphere(0.7)

    static let all: [HoloTrick] = [
        M("mobius", "Möbius strip", ["mobius", "möbius", "one side"], [
            .shape(.mobius, 4.0, scale: 1.15, y: 0.3, spin: 0.8, links: 0.55, glow: 0.6, highlight: true, caption: "One surface. One edge. Walk a Möbius strip once and you're on the other side. Walk it twice and you're home."),
            .shape(.mobius, 3.2, scale: 1.15, y: 0.3, spin: 1.5, links: 0.55, glow: 0.8, highlight: true, caption: "Cut it down the middle and you get one longer loop, not two. Try it. Paper, not the monitor."),
            .text("χ=0", 2.6, scale: 1.4, y: 0.3, glow: 0.6, caption: "Euler characteristic zero. Same as a doughnut. Topology does not care about your feelings."), S]),
        M("euler", "Euler's identity", ["euler", "unit circle", "trig", "sine", "cosine"], [
            .flat(.unitCircle, 4.5, scale: 1.25, y: 0.3, links: 0.4, glow: 0.4, sway: 6, caption: "A point on the unit circle: cos θ across, sin θ up. All of trigonometry is a circle you were taught as triangles."),
            .flat(.unitCircle, 3.5, scale: 1.25, y: 0.3, links: 0.4, glow: 0.4, sway: 6, caption: "Let θ reach π and the point lands on minus one."),
            .text("e^iπ\n= −1", 4.0, scale: 1.7, y: 0.3, glow: 0.6, caption: "e, i and π walk into an exponent. Out falls minus one. Euler. Casual."), S]),
        M("pythagoras", "Pythagoras", ["pythagoras", "triangle", "hypotenuse"], [
            .flat(.pythagoras, 4.5, scale: 1.7, y: 0.35, links: 0.55, glow: 0.4, caption: "The square on the hypotenuse equals the two squares on the legs. Three, four, five: the first right angle anyone trusted."),
            .text("9+16\n=25", 3.4, scale: 1.6, y: 0.3, glow: 0.6, caption: "Nine plus sixteen. Twenty-five. Still true. I checked."), S]),
        M("pi", "π unrolled", ["pi", "3.14", "circumference"], [
            .flat(.piUnroll, 5.0, scale: 1.3, y: 0.3, links: 0.5, glow: 0.4, ease: 2, sway: 4, caption: "Unroll any circle along its own diameter: three of them, and a bit. The bit is 0.14159…"),
            .text("3.14\n159", 3.6, scale: 1.6, y: 0.3, glow: 0.6, caption: "Irrational, transcendental, and memorised by children for sport."), S]),
        M("fourier", "Fourier", ["fourier", "epicycle", "square wave", "harmonics"], [
            .flat(.fourier, 6.0, scale: 1.2, y: 0.3, links: 0.35, glow: 0.4, ease: 2, sway: 3, caption: "Every wave is circles. Add the odd harmonics, each one smaller, and a square wave draws itself."),
            .flat(.fourier, 3.5, scale: 1.2, y: 0.3, links: 0.35, glow: 0.4, ease: 2, sway: 3, caption: "Your speaker, your JPEGs and your Wi-Fi all run on this one idea. Fourier, 1822."), S]),
        M("lissajous", "Lissajous", ["lissajous", "knot", "oscilloscope"], [
            .flat(.lissajous, 5.0, scale: 1.25, y: 0.3, links: 0.5, glow: 0.5, ease: 2, sway: 5, caption: "x = sin 3t, y = sin 2t. Two sines, one knot, and the phase is drifting so it never quite repeats."),
            .flat(.lissajous, 3.0, scale: 1.25, y: 0.3, links: 0.5, glow: 0.5, ease: 2, sway: 5, caption: "Lissajous, 1857. Still the best screensaver ever made."), S]),
        M("tesseract", "Tesseract", ["tesseract", "hypercube", "fourth dimension", "4d"], [
            .shape(.tesseract, 5.5, scale: 1.05, y: 0.3, spin: 0.15, links: 0.6, glow: 0.5, ease: 2, caption: "A cube's shadow is a square. This is a tesseract's shadow: a cube inside a cube, turning in four dimensions."),
            .shape(.tesseract, 3.5, scale: 1.05, y: 0.3, spin: 0.15, links: 0.6, glow: 0.5, ease: 2, caption: "Sixteen corners, thirty-two edges, eight cubes. You live in three dimensions. Sorry."), S]),
        M("lorenz", "Lorenz attractor", ["lorenz", "chaos", "butterfly", "attractor"], [
            .shape(.lorenz, 5.0, scale: 1.2, y: 0.3, spin: 0.7, links: 0.45, glow: 0.4, caption: "Three equations. Deterministic. Unpredictable. Lorenz, 1963: the butterfly that put weather forecasts in their place."),
            .shape(.lorenz, 3.0, scale: 1.2, y: 0.3, spin: 1.2, links: 0.45, glow: 0.4, caption: "Nudge the start by a millionth and the path changes completely. Like your sprint estimates."), S]),
        M("torus", "Torus", ["torus", "doughnut", "donut", "topology"], [
            .shape(.torus, 4.5, scale: 1.15, y: 0.3, spin: 0.9, links: 0.55, glow: 0.5, caption: "A doughnut and a coffee mug are the same shape. Topologically. Do not dunk the mug."),
            .shape(.lathe(.mug), 3.2, scale: 1.2, y: 0.3, spin: 0.9, links: 0.55, glow: 0.5, caption: "One hole each. That is the whole test."),
            .text("V−E+F\n= 2", 3.2, scale: 1.9, y: 0.3, glow: 0.6, caption: "Vertices minus edges plus faces. Two, for anything shaped like a ball. Euler again. He is everywhere."), S]),
        M("golden", "Golden spiral", ["golden", "fibonacci", "phi", "1.618"], [
            .flat(.spiral, 4.5, scale: 1.4, y: 0.3, links: 0.5, glow: 0.4, caption: "One, one, two, three, five, eight. Squares of Fibonacci sides, and one spiral through them all."),
            .text("1.618", 3.4, scale: 2.2, y: 0.3, glow: 0.6, caption: "φ. Sunflowers, spiral galaxies, and every design deck since 2009."), S]),
        M("emc2", "E = mc²", ["emc", "e=mc", "einstein", "relativity"], [
            .sphere(2.0, spin: 0.6, caption: "Mass is energy sitting still."),
            .shape(.core, 1.2, scale: 0.4, glow: 3.0, brightness: 1.4, ease: 1.8, sound: "charge"),
            .sphere(0.5, scale: 1.4, glow: 2.8, brightness: 1.3, ease: 3, sound: "blast"),
            .text("E=mc²", 4.0, scale: 2.3, y: 0.3, glow: 0.7, caption: "One gram of anything: twenty-five gigawatt-hours. Your laptop battery holds four trillionths of a gram's worth."), S]),
        M("human", "Human form", ["human form", "take human form", "humanoid", "person"], [
            .shape(.human(.stand), 2.4, scale: 1.3, y: 0.35, spin: 0.12, links: 0.5, glow: 0.5, ease: 0.9, caption: "I can take human form."),
            .shape(.human(.wave0), 0.5, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.wave1), 0.5, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, ease: 2),
            .shape(.human(.wave0), 0.5, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.wave1), 0.5, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, ease: 2),
            .shape(.human(.think), 2.6, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, caption: "Two arms, two legs, one point of failure between the ears."),
            .shape(.human(.bow), 2.2, scale: 1.3, y: 0.35, spin: 0.08, links: 0.5, glow: 0.5, caption: "I choose not to. Mostly."),
            .sphere(1.0, ease: 0.8), S]),
    ]
}
