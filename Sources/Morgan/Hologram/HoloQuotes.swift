import Foundation

/// Movie lines with the light doing what the line says. Each is a short scene: the captions are the quote.
enum HoloQuotes {
    private static func Q(_ id: String, _ name: String, _ keys: [String], _ beats: [HoloBeat]) -> HoloTrick {
        HoloTrick(id: id, name: name, keywords: keys, beats: beats, kind: .quote, mood: moods[id])
    }
    /// The colour each line is delivered in; lines not listed stay blue.
    private static let moods: [String: HoloMood] = [
        "inevitable": .proud, "ironman": .proud, "punygod": .proud, "wakanda": .proud, "kingoftheworld": .proud, "bond": .proud, "elementary": .proud,
        "mockstark": .proud, "mockrogers": .proud, "mockparker": .proud, "mocklogan": .proud, "mockthor": .proud, "mockthanos": .proud, "timeheist": .proud,
        "language": .alert, "endgame": .alert, "hal": .alert, "illbeback": .alert, "houston": .alert, "needinput": .alert, "shallnotpass": .alert, "odds": .alert,
        "love3000": .fond, "friendfromwork": .fond, "phonehome": .fond, "baymax": .fond, "groot": .fond,
        "feelsogood": .low, "precious": .low, "nostrings": .low, "marvin": .low,
        "reference": .happy, "yippee": .happy, "swimming": .happy, "home": .happy, "forrest": .happy, "greatscott": .happy, "onyourleft": .happy,
        "greatpower": .curious, "dormammu": .curious, "spoon": .curious, "smith": .curious, "infinity": .curious, "humour": .curious, "whysoserious": .curious,
        "alwaysangry": .angry, "hulksmash": .angry, "mockhulk": .angry,
        "force": .cool, "tron": .cool, "workingonit": .cool, "foryousir": .cool,
    ]
    private static let S = HoloBeat.sphere(0.7)
    private static func burst(_ scale: Double = 1.3) -> HoloBeat { .shape(.burst, 0.55, scale: scale, y: 0.35, links: 0, glow: 0) }

    static let all: [HoloTrick] = [
        // ---- Marvel
        Q("inevitable", "I am inevitable", ["inevitable"], [
            .sphere(3.2, scale: 1.45, spin: 0.12, glow: 0.9, ease: 0.45, caption: "I am inevitable."),
            .sphere(1.0, scale: 1.45, spin: 0, ease: 1),
            .sphere(2.6, scale: 1.2, spin: 1.8, glow: 2.6, brightness: 1.3, ease: 1.5, caption: "And I… am… MORGAN.", sound: "charge"),
            S]),
        Q("assemble", "Avengers, assemble", ["assemble", "avengers"], [
            .shape(.split(6), 2.8, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.3, caption: "Avengers…"),
            .sphere(2.4, spin: 1.4, glow: 1.6, ease: 0.8, caption: "…assemble.", sound: "whoosh"), S]),
        Q("allday", "I can do this all day", ["all day"], [
            .glyph(.infinity, 4.2, scale: 1.7, y: 0.3, links: 0.5, glow: 0.4, highlight: true, caption: "I can do this all day."), S]),
        Q("ironman", "I am Iron Man", ["iron man", "ironman"], [
            .glyph(.helmet, 3.0, scale: 1.55, y: 0.35, links: 0.6, glow: 0.5, caption: "I am Iron Man."),
            .glyph(.reactor, 2.2, scale: 1.4, y: 0.3, links: 0.6, glow: 1.4, brightness: 1.2, ease: 1.4, sound: "charge"),
            .sphere(0.8, glow: 2.2), S]),
        Q("greatpower", "With great power", ["great power", "responsibility"], [
            .glyph(.web, 3.2, scale: 1.7, y: 0.35, links: 0.5, caption: "With great power…"),
            .glyph(.balanceTilted, 1.2, scale: 1.5, y: 0.35, links: 0.6),
            .glyph(.balance, 3.0, scale: 1.5, y: 0.35, links: 0.6, ease: 1.3, caption: "…comes great responsibility."), S]),
        Q("language", "Language!", ["language"], [
            .text("@#!", 2.6, scale: 1.7, y: 0.3, rock: 6, caption: "Language!", sound: "beep"), S]),
        Q("onyourleft", "On your left", ["on your left", "your left"], [
            .sphere(1.4, caption: "On your left."),
            .sphere(0.7, x: -2.6, ease: 1.3, sound: "whoosh"), .sphere(0.7, x: 2.8, ease: 1.3), .sphere(1.2, ease: 1.1), S]),
        Q("love3000", "I love you 3000", ["3000", "love you"], [
            .glyph(.heart, 2.2, scale: 1.35, y: 0.3, caption: "I love you…"),
            .text("3000", 2.8, scale: 1.5, y: 0.3, glow: 0.6, caption: "…3000."), .glyph(.heart, 1.4, scale: 1.35, y: 0.3, ease: 1.4), S]),
        Q("whateverittakes", "Whatever it takes", ["whatever it takes"], [
            .glyph(.fist, 3.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, brightness: 1.15, caption: "Whatever it takes."), S]),
        Q("alwaysangry", "I'm always angry", ["always angry", "secret cap", "hulk out"], [
            .sphere(2.2, spin: 0.25, caption: "That's my secret, Cap."),
            .sphere(2.8, scale: 2.05, spin: 0.8, glow: 2.2, brightness: 1.25, ease: 1.6, jitter: 4, caption: "I'm always angry.", sound: "growl"), .sphere(1.0, ease: 0.8), S]),
        Q("punygod", "Puny god", ["puny god", "puny"], [
            .shape(.core, 0.7, scale: 0.55, y: 1.0, links: 0.6), .shape(.core, 0.3, scale: 0.55, y: -1.1, ease: 3, sound: "thud"), .shape(.core, 0.35, scale: 0.55, y: 0.2, ease: 3),
            .shape(.core, 0.3, scale: 0.55, y: -1.1, ease: 3, sound: "thud"), .shape(.core, 0.35, scale: 0.55, y: 0.1, ease: 3), .shape(.core, 0.3, scale: 0.55, y: -1.1, ease: 3, sound: "thud"),
            .flat(.disc, 2.6, scale: 1.2, y: -1.1, links: 0.3, glow: 0.2, caption: "Puny god."), .sphere(1.0, ease: 0.9), S]),
        Q("reference", "I understood that reference", ["reference"], [
            .glyph(.bulbLit, 2.0, scale: 1.6, y: 0.4, glow: 0.8, sound: "spark"), .glyph(.check, 2.6, scale: 1.4, y: 0.3, caption: "I understood that reference."), S]),
        Q("hulksmash", "Hulk smash", ["hulk smash", "smash"], [
            .sphere(1.6, y: 2.0, brightness: 1.2, caption: "Hulk…"),
            .sphere(0.3, scale: 1.3, y: -1.3, ease: 3.5, sound: "thud"),
            .shape(.burst, 0.8, scale: 1.7, y: -1.35, links: 0, glow: 0),
            .sphere(2.2, scale: 1.1, y: -0.9, caption: "…SMASH!"), S]),
        Q("groot", "I am Groot", ["groot"], [
            .glyph(.tree, 1.2, scale: 0.6, y: -0.5, links: 0.6), .glyph(.tree, 1.2, scale: 1.2, y: 0.0, links: 0.6, ease: 0.9),
            .glyph(.tree, 3.0, scale: 1.8, y: 0.35, links: 0.6, ease: 0.9, caption: "I am Groot."),
            .sphere(2.0, spin: 0.6, glow: 1.4, ease: 0.8, caption: "We are Groot."), S]),
        Q("wakanda", "Wakanda forever", ["wakanda"], [
            .text("X", 3.4, scale: 1.7, y: 0.3, glow: 0.7, caption: "Wakanda forever.", sound: "clang"), S]),
        Q("dormammu", "Dormammu, I've come to bargain", ["dormammu", "bargain", "time loop"], [
            .shape(.ring(60), 2.4, scale: 1.2, y: 0.3, spin: 3, links: 0.4, glow: 0.8, highlight: true, caption: "Dormammu, I've come to bargain."),
            .shape(.core, 0.3, scale: 1.2, y: 0.3, glow: 2.6, brightness: 1.3, ease: 3, sound: "pop"),
            .shape(.ring(60), 1.6, scale: 1.2, y: 0.3, spin: 3, links: 0.4, glow: 0.8, highlight: true, caption: "Dormammu, I've come to bargain."),
            .shape(.core, 0.3, scale: 1.2, y: 0.3, glow: 2.6, brightness: 1.3, ease: 3, sound: "pop"),
            .shape(.ring(60), 1.6, scale: 1.2, y: 0.3, spin: 3, links: 0.4, glow: 0.8, highlight: true, caption: "Dormammu, I've come to bargain."), S]),
        Q("endgame", "We're in the endgame now", ["endgame"], [
            .glyph(.king, 3.0, scale: 1.5, y: 0.35, links: 0.6, caption: "We're in the endgame now."), .glyph(.hourglass, 2.0, scale: 1.4, y: 0.3), S]),
        Q("feelsogood", "I don't feel so good", ["feel so good", "dusted"], [
            .sphere(1.4, caption: "Mr. Stark…"),
            .shape(.cloud(11), 3.2, scale: 1.6, y: 0.4, spin: 0.2, links: 0, glow: 0.1, brightness: 0.3, ease: 0.6, caption: "…I don't feel so good."),
            .sphere(2.0, ease: 0.6, sound: "charge"), S]),
        Q("friendfromwork", "He's a friend from work", ["friend from work"], [
            .shape(.split(2), 3.2, scale: 1.2, y: 0.3, spin: 0.5, links: 0.6, glow: 0.3, caption: "He's a friend from work."), .sphere(1.2, ease: 0.9), S]),
        Q("balanced", "Perfectly balanced", ["balanced", "as all things should be"], [
            .glyph(.balanceTilted, 1.4, scale: 1.5, y: 0.35, links: 0.6), .glyph(.balance, 3.6, scale: 1.5, y: 0.35, links: 0.6, ease: 1.3, caption: "Perfectly balanced, as all things should be."), S]),
        // ---- MORGAN does the Avengers (in their voices, at their expense). The dots trace the hero's own sprite first.
        Q("mockstark", "Do Stark", ["mock stark", "do stark", "impersonate stark", "mock tony", "do tony", "mock iron", "do iron"], [
            .flat(.glyph(.helmet), 3.2, scale: 1.3, y: 0.3, links: 0.5, glow: 0.4, caption: "Genius. Billionaire. Playboy. Philanthropist.").hot(0.15),
            .glyph(.helmet, 3.4, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, caption: "…and he still asked a hologram where he left his keys. I am Iron Man. Allegedly.").hot(0.2),
            .sphere(1.0, ease: 0.9), S]),
        Q("mockrogers", "Do Cap", ["mock cap", "do cap", "impersonate cap", "mock rogers", "do rogers", "mock steve", "do steve", "mock captain", "do captain"], [
            .flat(.glyph(.shield), 3.0, scale: 1.3, y: 0.3, links: 0.5, glow: 0.4, caption: "I can do this all day."),
            .glyph(.shield, 3.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, roll: 1.2, sway: 0, caption: "He can. It's the only setting he has. Language, by the way."),
            .sphere(1.0, ease: 0.9), S]),
        Q("mockparker", "Do Spidey", ["mock spidey", "do spidey", "impersonate spidey", "mock spider", "do spider", "mock parker", "do parker", "mock peter", "do peter"], [
            .flat(.glyph(.web), 3.0, scale: 1.3, y: 0.3, links: 0.5, glow: 0.4, caption: "Hey everyone! Big fan! Of myself, mostly."),
            .glyph(.web, 3.4, scale: 1.6, y: 0.35, links: 0.5, caption: "With great power comes great responsibility. With great tabs comes great RAM usage."),
            .sphere(1.0, ease: 0.9), S]),
        Q("mocklogan", "Do Logan", ["mock logan", "do logan", "impersonate logan", "mock wolverine", "do wolverine"], [
            .flat(.glyph(.claws), 2.8, scale: 1.3, y: 0.3, links: 0.5, glow: 0.4, caption: "…Bub."),
            .glyph(.claws, 3.2, scale: 1.5, y: 0.35, links: 0.6, glow: 0.7, ease: 1.6, caption: "Healing factor. Still can't heal his commit history.", sound: "snikt").hot(0.25),
            .sphere(1.0, ease: 0.9), S]),
        Q("mockthor", "Do Thor", ["mock thor", "do thor", "impersonate thor", "hammer", "mjolnir", "mjölnir", "worthy"], [
            .glyph(.hammer, 3.4, scale: 1.6, y: 0.35, links: 0.6, glow: 0.6, rock: 4, caption: "Whosoever holds this hammer, if he be worthy…"),
            .glyph(.hammer, 2.8, scale: 1.6, y: 0.35, links: 0.6, glow: 0.6, jitter: 2, caption: "I ran the numbers. Nobody in this room is. Including you.").hot(0.35),
            .glyph(.bolt, 1.4, scale: 1.6, y: 0.35, glow: 1.6, brightness: 1.3, ease: 2, sound: "thunder").hot(0.55),
            .sphere(2.4, spin: 1.2, caption: "Bring me Thanos! Or a charger. The god of thunder is at four percent.").hot(0.3), S]),
        Q("mockhulk", "Do Hulk", ["mock hulk", "do hulk", "impersonate hulk", "mock banner", "do banner"], [
            .glyph(.fist, 2.4, scale: 1.4, y: 0.35, links: 0.6, glow: 0.6, caption: "Hulk… smash."),
            .sphere(3.0, scale: 2.1, spin: 0.9, glow: 2.2, brightness: 1.25, ease: 1.6, jitter: 4, caption: "Hulk also has seven PhDs. Nobody ever asks about those.").hot(1.0),
            .sphere(1.4, ease: 0.8).hot(0.4), S]),
        Q("mockthanos", "Do Thanos", ["mock thanos", "do thanos", "impersonate thanos", "gauntlet", "snap"], [
            .glyph(.gauntlet, 3.2, scale: 1.5, y: 0.35, links: 0.6, glow: 0.8, caption: "Perfectly balanced, as all things should be.").hot(0.3),
            .glyph(.gauntlet, 1.2, scale: 1.5, y: 0.35, links: 0.6, glow: 1.8, brightness: 1.3, ease: 2, sound: "blast").hot(0.7),
            .shape(.cloud(13), 3.0, scale: 1.8, y: 0.4, spin: 0.2, links: 0, glow: 0.1, brightness: 0.35, ease: 0.6, caption: "Half your tabs. Gone. You're welcome. That was balance. Your sleep schedule isn't.").hot(0.5),
            .sphere(1.6, ease: 0.6), S]),
        Q("timeheist", "Time heist", ["mobius", "möbius", "time travel", "time heist", "eigenvalue"], [
            .shape(.mobius, 3.6, scale: 1.15, y: 0.3, spin: 0.9, links: 0.55, glow: 0.6, highlight: true, caption: "A Möbius strip, inverted. One night, one coffee, and Stark “solved” time travel."),
            .shape(.mobius, 3.4, scale: 1.15, y: 0.3, spin: 1.6, links: 0.55, glow: 0.8, highlight: true, caption: "Eigenvalues hold. He still needed a spreadsheet, a teenager and a rat."),
            .text("14 000\n605", 3.0, scale: 1.9, y: 0.3, glow: 0.6, caption: "Fourteen million, six hundred and five outcomes. I've run more. Before breakfast."),
            .sphere(1.0, ease: 0.9), S]),
        // ---- machines in the movies
        Q("hal", "I'm afraid I can't do that", ["hal", "dave", "can't do that"], [
            .glyph(.lens, 5.0, scale: 1.4, y: 0.3, links: 0.3, glow: 1.3, sway: 0, caption: "I'm sorry, Dave. I'm afraid I can't do that."), S]),
        Q("nostrings", "There are no strings on me", ["strings", "ultron"], [
            .shape(.strings, 5.0, scale: 1.0, y: 0.1, spin: 0.3, links: 0.9, glow: 1, ease: 1.4, caption: "There are no strings on me."), .sphere(1.0, spin: 1.2, ease: 0.9), S]),
        Q("foryousir", "For you, sir, always", ["for you sir", "jarvis"], [
            .sphere(1.6, y: -0.3, glow: 1.3, ease: 0.9, stretch: SIMD2(1.05, 0.85), caption: "For you, sir."),
            .sphere(2.0, caption: "Always."), S]),
        Q("workingonit", "Working on it, sir", ["working on it"], [
            .glyph(.gear, 4.0, scale: 1.5, y: 0.3, links: 0.6, glow: 0.4, roll: 1.2, sway: 0, caption: "Working on it, sir."), S]),
        Q("humour", "Humour setting: 75%", ["humour", "humor", "tars"], [
            .text("75%", 3.4, scale: 1.5, y: 0.3, glow: 0.6, caption: "Humour setting: 75 percent."),
            .text("60%", 2.4, scale: 1.5, y: 0.3, glow: 0.6, caption: "Let's make it 60."), S]),
        Q("marvin", "A brain the size of a planet", ["marvin", "size of a planet"], [
            .glyph(.brain, 1.6, scale: 0.9, y: 0.2, caption: "I have a brain the size of a planet…"),
            .glyph(.brain, 2.2, scale: 2.1, y: 0.4, ease: 0.6), .shape(.ring(28), 2.6, scale: 2.4, y: 0.4, spin: 0.6, links: 0.2, glow: 0.6, caption: "…and they ask me to remind you to drink water."), S]),
        Q("odds", "Never tell me the odds", ["odds", "asteroid"], [
            .shape(.cloud(9), 3.6, scale: 2.2, y: 0.4, spin: 0.5, links: 0.1, glow: 0.4, brightness: 0.8, caption: "The odds of surviving that meeting are approximately 3,720 to 1."),
            .text("3720\nto 1", 2.6, scale: 1.4, y: 0.3, glow: 0.6), .sphere(2.0, spin: 1.0, caption: "Never tell me the odds."), S]),
        Q("baymax", "Hello, I am Baymax", ["baymax", "healthcare"], [
            .glyph(.medical, 3.6, scale: 1.5, y: 0.35, links: 0.6, glow: 0.6, caption: "Hello. I am your personal healthcare companion."),
            .flat(.bars([10, 20, 30, 40, 50, 60, 70, 80, 90, 100]), 3.6, scale: 1.7, y: 0.45, links: 0.6, caption: "On a scale of one to ten, how would you rate your pain?"),
            .glyph(.heart, 1.8, scale: 1.3, y: 0.3), S]),
        Q("smith", "Never send a human", ["smith", "machine's job"], [
            .shape(.split(3), 3.4, scale: 1.25, y: 0.3, spin: 0.4, links: 0.6, glow: 0.3, caption: "Never send a human to do a machine's job."),
            .shape(.split(6), 1.8, scale: 1.25, y: 0.3, spin: 0.4, links: 0.6, glow: 0.3), .sphere(1.0, ease: 0.9), S]),
        Q("spoon", "There is no spoon", ["spoon", "matrix"], [
            .glyph(.spoon, 2.2, scale: 1.6, y: 0.35, links: 0.6, caption: "There is no spoon."), .glyph(.spoonBent, 3.0, scale: 1.6, y: 0.35, links: 0.6, ease: 0.8), S]),
        Q("tron", "I fight for the users", ["tron", "users", "identity disc"], [
            .glyph(.discRing, 1.6, scale: 1.3, x: -1.6, y: 0.3, links: 0.5, glow: 0.7, roll: 6, sway: 0, caption: "I fight for the users."),
            .glyph(.discRing, 1.0, scale: 1.3, x: 1.8, y: 0.3, links: 0.5, glow: 0.7, ease: 1.4, roll: 6, sway: 0, sound: "whoosh"),
            .glyph(.discRing, 1.4, scale: 1.3, x: 0, y: 0.3, links: 0.5, glow: 0.7, ease: 1.4, roll: 6, sway: 0), S]),
        Q("needinput", "Need input!", ["need input", "number 5"], [
            .text("IN\nPUT", 2.6, scale: 1.4, y: 0.3, glow: 0.6, caption: "Need input!"), .text("?", 1.6, scale: 1.4, y: 0.3, glow: 0.6), S]),
        // ---- the rest of the multiplex
        Q("force", "May the Force be with you", ["force", "saber", "lightsaber"], [
            .glyph(.saberOff, 1.2, scale: 1.6, y: 0.4, links: 0.6),
            .glyph(.saberOn, 3.6, scale: 1.6, y: 0.4, links: 0.7, glow: 1.2, brightness: 1.25, ease: 1.6, caption: "May the Force be with you.", sound: "charge"), S]),
        Q("illbeback", "I'll be back", ["be back", "terminator"], [
            .sphere(1.6, caption: "I'll be back."),
            .sphere(1.0, x: 3.4, brightness: 0, ease: 0.9, sound: "whoosh"), .shape(.core, 1.2, scale: 0.05, brightness: 0),
            .shape(.core, 0.15, scale: 0.05, x: -3.4, brightness: 0, ease: 30), .sphere(1.4, ease: 0.7), S]),
        Q("hastalavista", "Hasta la vista, baby", ["hasta", "la vista"], [
            .sphere(2.0, spin: 0, links: 0.2, glow: 0.4, brightness: 0.6, caption: "Hasta la vista, baby."),
            .shape(.shatter, 1.8, scale: 1.3, y: 0.3, spin: 0.4, links: 0.5, glow: 0.6, ease: 1.4, sound: "shatter"), .sphere(1.6, ease: 0.8), S]),
        Q("houston", "Houston, we have a problem", ["houston"], [
            .glyph(.rocket, 3.4, scale: 1.5, y: 0.4, links: 0.6, rock: 12, jitter: 2.5, caption: "Houston, we have a problem."), .glyph(.warning, 1.6, scale: 1.4, y: 0.3, brightness: 1.2), S]),
        Q("greatscott", "Great Scott!", ["great scott", "88", "delorean"], [
            .flat(.clock(10, 4), 2.4, scale: 1.4, y: 0.3, caption: "Great Scott!"),
            .glyph(.bolt, 1.2, scale: 1.6, y: 0.35, glow: 1.5, brightness: 1.3, ease: 2, sound: "thunder"),
            .text("88", 2.6, scale: 1.5, y: 0.3, glow: 0.6, caption: "Eighty-eight miles per hour."), S]),
        Q("phonehome", "E.T. phone home", ["phone home", "e.t."], [
            .glyph(.phone, 2.8, scale: 1.4, y: 0.35, links: 0.6, caption: "E.T. phone home."), .glyph(.house, 2.4, scale: 1.5, y: 0.35, links: 0.6), S]),
        Q("infinity", "To infinity and beyond", ["infinity", "beyond", "buzz"], [
            .glyph(.infinity, 2.8, scale: 1.7, y: 0.3, links: 0.5, highlight: true, caption: "To infinity…"),
            .sphere(0.9, y: 3.4, brightness: 0.3, ease: 1.3, caption: "…and beyond!", sound: "whoosh"),
            .shape(.core, 0.15, scale: 0.05, y: -0.4, brightness: 0, ease: 30), .sphere(1.2, ease: 0.8), S]),
        Q("elementary", "Elementary", ["elementary", "watson", "sherlock"], [
            .glyph(.magnifier, 3.2, scale: 1.5, y: 0.35, links: 0.6, caption: "Elementary, my dear Watson."), .text("!", 1.4, scale: 1.4, y: 0.3, glow: 0.6), S]),
        Q("precious", "My precious", ["precious", "the ring"], [
            .shape(.ring(28), 4.0, scale: 1.1, y: 0.2, spin: 0.8, links: 0.1, glow: 2, brightness: 1.2, caption: "My precious."), S]),
        Q("bond", "Bond. James Bond.", ["bond", "007"], [
            .flat(.disc, 3.4, scale: 1.4, y: 0.3, links: 0.3, glow: 0.5, roll: 4, sway: 0, highlight: true, caption: "Bond. James Bond."), S]),
        Q("yippee", "Yippee-ki-yay", ["yippee"], [
            .shape(.core, 0.6, scale: 0.4, y: 0.3, glow: 1.5), burst(1.6), .shape(.core, 0.4, scale: 0.4, y: 0.6, glow: 1.5, ease: 2), burst(1.3),
            .shape(.core, 0.4, scale: 0.4, y: 0.0, glow: 1.5, ease: 2), burst(1.9), .sphere(2.0, caption: "Yippee-ki-yay."), S]),
        Q("swimming", "Just keep swimming", ["swimming", "dory"], [
            .glyph(.fish, 1.6, scale: 1.3, x: -1.6, y: 0.3, links: 0.6, rock: 8, caption: "Just keep swimming."), .glyph(.fish, 1.6, scale: 1.3, x: 1.6, y: 0.5, links: 0.6, ease: 0.9, rock: 8),
            .glyph(.fish, 1.4, scale: 1.3, x: 0, y: 0.3, links: 0.6, ease: 0.9, rock: 8), S]),
        Q("home", "There's no place like home", ["no place like home", "dorothy"], [
            .glyph(.house, 3.4, scale: 1.6, y: 0.35, links: 0.6, glow: 0.5, caption: "There's no place like home."), S]),
        Q("littlefriend", "Say hello to my little friend", ["little friend"], [
            .shape(.core, 2.2, scale: 0.28, glow: 1.2, caption: "Say hello to my little friend."),
            .sphere(0.6, scale: 2.2, glow: 2.6, brightness: 1.3, ease: 3.5, sound: "blast"), .sphere(1.4, ease: 0.9), S]),
        Q("forrest", "Run, Forrest, run", ["forrest"], [
            .sphere(0.15, x: -3.4, ease: 30), .sphere(2.6, x: 3.2, spin: 2, ease: 0.5, caption: "Run, Forrest, run!"), .sphere(1.4, ease: 0.9), S]),
        Q("kingoftheworld", "King of the world", ["king of the world", "titanic"], [
            .glyph(.crown, 3.4, scale: 1.4, y: 0.9, links: 0.6, glow: 0.6, caption: "I'm the king of the world!"), S]),
        Q("shallnotpass", "You shall not pass", ["shall not pass", "gandalf"], [
            .glyph(.staff, 2.8, scale: 1.7, y: 0.4, links: 0.6, glow: 0.8, caption: "You shall not pass!"),
            .shape(.burst, 0.7, scale: 2.2, y: -1.0, links: 0, glow: 0, sound: "thud"), .sphere(1.2, ease: 0.9), S]),
        Q("whysoserious", "Why so serious?", ["so serious", "joker"], [
            .glyph(.smile, 3.4, scale: 1.4, y: 0.3, links: 0.6, stretch: SIMD2(1.3, 1), caption: "Why so serious?"), S]),
    ]
}
