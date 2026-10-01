import Foundation

// MARK: - Beat shorthands

extension HoloBeat {
    /// A pictogram facing the viewer.
    static func glyph(_ g: HoloGlyph, _ d: Double, scale: Double = 1.35, x: Double = 0, y: Double = 0.1, links: Double = 0.55, glow: Double = 0.35,
                      brightness: Double = 1, ease: Double = 1, roll: Double = 0, rock: Double = 0, sway: Double = 6, stretch: SIMD2<Double> = SIMD2(1, 1),
                      jitter: Double = 1, highlight: Bool = false, caption: String? = nil, sound: String? = nil) -> HoloBeat {
        flat(.glyph(g), d, scale: scale, x: x, y: y, links: links, glow: glow, brightness: brightness, ease: ease, roll: roll, rock: rock, sway: sway,
             stretch: stretch, jitter: jitter, highlight: highlight, caption: caption, sound: sound)
    }
    /// Any flat shape facing the viewer (no yaw; a gentle sway unless `rock`/`roll` say otherwise).
    static func flat(_ shape: HoloShape, _ d: Double, scale: Double = 1.35, x: Double = 0, y: Double = 0.1, links: Double = 0.55, glow: Double = 0.35,
                      brightness: Double = 1, ease: Double = 1, roll: Double = 0, rock: Double = 0, sway: Double = 6, stretch: SIMD2<Double> = SIMD2(1, 1),
                      jitter: Double = 1, highlight: Bool = false, caption: String? = nil, sound: String? = nil) -> HoloBeat {
        HoloBeat(shape: shape, scale: scale, offset: SIMD2(x, y), spin: 0, sway: sway, links: links, glow: glow, brightness: brightness, ease: ease,
                 highlight: highlight, roll: roll, rock: rock, stretch: stretch, jitter: jitter, duration: d, caption: caption, sound: sound)
    }
    /// A word or number spelled in light (kept narrow so it fits beside the bubble).
    static func text(_ s: String, _ d: Double, scale: Double = 1.1, x: Double = 0, y: Double = 0.1, glow: Double = 0.35, rock: Double = 0, sway: Double = 6,
                     caption: String? = nil, sound: String? = nil) -> HoloBeat {
        flat(.text(s), d, scale: scale, x: x, y: y, glow: glow, rock: rock, sway: sway, caption: caption, sound: sound)
    }
    /// The resting lattice, or a variation of it.
    static func sphere(_ d: Double, scale: Double = 1, x: Double = 0, y: Double = 0, spin: Double = 0.35, links: Double = 1, glow: Double = 1,
                       brightness: Double = 1, ease: Double = 1, rock: Double = 0, stretch: SIMD2<Double> = SIMD2(1, 1), jitter: Double = 1,
                       caption: String? = nil, sound: String? = nil) -> HoloBeat {
        HoloBeat(shape: .sphere, scale: scale, offset: SIMD2(x, y), spin: spin, links: links, glow: glow, brightness: brightness, ease: ease,
                 rock: rock, stretch: stretch, jitter: jitter, duration: d, caption: caption, sound: sound)
    }
    /// Any other 3D or dynamic shape.
    static func shape(_ shape: HoloShape, _ d: Double, scale: Double = 1, x: Double = 0, y: Double = 0, spin: Double = 0.35, links: Double = 0.6,
                      glow: Double = 0.6, brightness: Double = 1, ease: Double = 1, highlight: Bool = false, roll: Double = 0, rock: Double = 0,
                      jitter: Double = 1, caption: String? = nil, sound: String? = nil) -> HoloBeat {
        HoloBeat(shape: shape, scale: scale, offset: SIMD2(x, y), spin: spin, links: links, glow: glow, brightness: brightness, ease: ease,
                 highlight: highlight, roll: roll, rock: rock, jitter: jitter, duration: d, caption: caption, sound: sound)
    }
}

// MARK: - Reactions: what MORGAN does with its light while it says something

enum HoloActions {
    /// The scene for a spoken line: the preset category first, then the words. Padded to the bubble's lifetime so the
    /// canvas only shrinks back when the text goes.
    static func scene(hint: String?, text: String, seconds: Double) -> HoloTrick? {
        let hold = max(1.6, min(seconds, 5.5))
        var beats: [HoloBeat]? = nil
        var id = "reaction"
        if let h = hint, let b = byCategory(h, text: text, hold: hold) { beats = b; id = h }
        else if let b = byText(text, hold: hold) { beats = b }
        guard var b = beats else { return nil }
        let total = b.reduce(0) { $0 + $1.duration }
        if total < seconds { b.append(.sphere(seconds - total)) }
        return make(id, b, mood: HoloMood.of(hint: hint, text: text))
    }

    static func make(_ id: String, _ beats: [HoloBeat], name: String? = nil, mood: HoloMood? = nil) -> HoloTrick {
        HoloTrick(id: id, name: name ?? id, keywords: [], beats: beats, kind: .action, mood: mood)
    }
    /// What an app looks like in light: terminals and editors a terminal, browsers a globe, writing a note, design a pencil…
    static func appShape(_ app: String) -> HoloShape {
        let a = app.lowercased()
        func any(_ ws: [String]) -> Bool { ws.contains { a.contains($0) } }
        if any(["terminal", "warp", "iterm", "ghostty", "kitty", "alacritty", "code", "xcode", "cursor", "intellij", "webstorm", "pycharm", "zed", "nova", "sublime", "vim"]) { return .glyph(.terminal) }
        if any(["safari", "chrome", "arc", "firefox", "brave", "edge", "orion", "vivaldi"]) { return .globe }
        if any(["notes", "obsidian", "notion", "pages", "word", "bear", "craft", "textedit", "docs", "preview", "books", "pdf", "reader"]) { return .glyph(.note) }
        if any(["figma", "sketch", "pixelmator", "photoshop", "affinity", "illustrator", "canva", "freeform"]) { return .glyph(.pencil) }
        if any(["music", "spotify", "podcasts", "youtube", "tv", "netflix", "vlc"]) { return .glyph(.star) }
        if any(["finder", "files", "reminders", "things", "todoist"]) { return .glyph(.list) }
        if any(["calendar", "fantastical"]) { return .glyph(.calendar) }
        if any(["zoom", "meet", "teams", "facetime", "webex"]) { return .glyph(.hand) }
        if any(["keynote", "powerpoint", "slides", "numbers", "excel", "sheets"]) { return .bars([40, 70, 55, 90]) }
        if any(["mail", "outlook", "spark"]) { return .glyph(.note) }
        return .glyph(.eye)
    }
    /// The screen-insight reaction: an eye, a scanning ring, then the app's shape for the rest of the bubble.
    static func screenInsight(app: String, seconds: Double) -> HoloTrick {
        make("screen_insight", [.glyph(.eye, 1.0), .shape(.sweep, 1.6, scale: 1.0, spin: 0.6, links: 0.3, glow: 0.2, ease: 2.2, highlight: true),
                                .flat(appShape(app), max(2, seconds - 3.2), scale: 1.4), .sphere(0.6)], mood: .curious)
    }

    /// Claude reports in. Done: the Claude mark, a tick with a burst, the terminal. Question: the mark, a question mark,
    /// a zoom into the core, then a figure pointing you to the terminal.
    static let claudeOrange = "#D97757"
    /// Claude's mascot in Claude's orange: the dots become the little blocky creature.
    static func mascot(_ d: Double, y: Double = 0.3, ease: Double = 1.6, sound: String? = nil) -> HoloBeat {
        var b = HoloBeat.flat(.mascot, d, scale: 1.35, y: y, links: 0.3, glow: 0.7, brightness: 1.1, ease: ease, sway: 4, sound: sound)
        b.hex = claudeOrange
        return b
    }
    static func claudeScene(question: Bool, seconds: Double) -> HoloTrick {
        let hold = max(2, min(seconds, 6))
        let mark = HoloBeat.glyph(.claude, 1.2, scale: 1.45, y: 0.3, links: 0.6, glow: 0.9, brightness: 1.15, ease: 1.6, roll: 0.35, sway: 10)
        let hop: [HoloBeat] = [mascot(1.2, sound: question ? "pop" : nil), mascot(0.3, y: 0.55, ease: 3), mascot(0.3, y: 0.3, ease: 3), mascot(0.3, y: 0.55, ease: 3), mascot(0.5, y: 0.3, ease: 3)]
        if question {
            return make("claude_question", hop + [mark,
                .text("?", 1.4, scale: 1.7, y: 0.3, glow: 0.8, sound: "beep"),
                .shape(.core, 0.5, scale: 0.35, y: 0.1, glow: 3.0, brightness: 1.3, ease: 3),
                .shape(.human(.point), hold, scale: 1.3, y: 0.35, spin: 0, links: 0.5, glow: 0.6, ease: 1.4),
                .glyph(.terminal, 1.6, scale: 1.3, y: 0.3, links: 0.6, glow: 0.5), .sphere(0.6)], mood: .curious)
        }
        return make("claude_done", hop + [mark,                                      // finished: light only, no sound
            .glyph(.check, 1.2, scale: 1.4, y: 0.3, links: 0.6, glow: 0.5, ease: 1.6),
            .shape(.burst, 0.6, scale: 1.4, y: 0.3, links: 0, glow: 0),
            .glyph(.terminal, hold, scale: 1.3, y: 0.3, links: 0.6, glow: 0.5), .sphere(0.8, glow: 1.8)], mood: .happy)
    }

    /// Claude answered Morgan's question: the mascot hops in, a page unfolds, the sphere listens while the bubble reads.
    static func claudeAnswerScene(seconds: Double) -> HoloTrick {
        let hold = max(3, min(seconds, 8))
        return make("claude_asked", [mascot(1.0, sound: "pop"), mascot(0.3, y: 0.55, ease: 3), mascot(0.4, y: 0.3, ease: 3),
                                     .glyph(.note, hold, scale: 1.4, y: 0.3, links: 0.6, glow: 0.5, ease: 1.4), .sphere(0.6)], mood: .happy)
    }

    /// "What did I do today": MORGAN's own dots become the map (topics on a ring, their people and things around them).
    static func dayMapScene(shape: HoloShape, seconds: Double) -> HoloTrick {
        let hold = max(4, min(seconds, 12))
        return make("day_map", [.glyph(.eye, 0.8), .flat(shape, hold, scale: 1.6, y: 0.3, links: 0.7, glow: 0.5, ease: 1.2, sway: 4), .glyph(.list, 1.4), .sphere(0.6)], mood: .proud)
    }

    /// A day-map sample: the sphere spins up in light yellow, a scanning beam sweeps for a second, "Work log noted."
    static let workLogYellow = "#FFF3A6"
    static func workLogScene(announce: Bool) -> HoloTrick {
        var spin = HoloBeat.sphere(0.6, spin: 3.2, glow: 1.6, brightness: 1.1, ease: 1.4); spin.hex = workLogYellow
        var beam = HoloBeat.shape(.sweep, 1.0, scale: 1.05, spin: 0.6, links: 0.35, glow: 2.2, brightness: 1.2, ease: 2.2, highlight: true, caption: announce ? "Work log noted." : nil); beam.hex = workLogYellow
        return make("work_log", [spin, beam, .sphere(0.5).mood(.calm)])
    }

    /// Claude's token report: the mascot, two bars (session, week), an hourglass, the number. Warmer as it gets tighter.
    static func usageScene(session: Int, week: Int, level: String, seconds: Double) -> HoloTrick {
        let hold = max(2, min(seconds, 6))
        let mood: HoloMood = level == "critical" ? .angry : level == "warn" ? .alert : .happy
        var beats: [HoloBeat] = [mascot(1.0, sound: "beep"),
            .flat(.bars([max(4, session), max(4, week)]), 2.4, scale: 1.3, y: 0.35, links: 0.5, glow: 0.4, sway: 3),
            .shape(.lathe(.hourglass), 1.6, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5, roll: level == "critical" ? 1.2 : 0),
            .text("\(session)%", hold, scale: 1.4, y: 0.3, glow: 0.6)]
        if level == "critical" { beats.append(.sphere(0.8, spin: 1.5, glow: 1.6, jitter: 3)) }
        beats.append(.sphere(0.6))
        return make("claude_usage", beats, mood: mood)
    }

    /// A new name, spelled out.
    static func spell(_ name: String) -> HoloTrick {
        make("spell", [.text(String(name.prefix(8)), 3.4, scale: 1.05), .sphere(0.6)], mood: .proud)
    }
    static func glyphHold(_ shape: HoloShape, _ hold: Double) -> [HoloBeat] {
        var isText = false
        if case .text = shape { isText = true }
        return [.flat(shape, hold, scale: isText ? 1.1 : 1.35), .sphere(0.6)]
    }
    static func clockNow() -> HoloShape {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return .clock(c.hour ?? 0, c.minute ?? 0)
    }
    /// "3:00 PM" / "14:05" in a line → a clock reading it.
    static func clock(in text: String) -> HoloShape? {
        let t = text.lowercased()
        guard let m = t.range(of: #"\b([01]?\d|2[0-3]):([0-5]\d)\b"#, options: .regularExpression) else { return nil }
        let parts = t[m].split(separator: ":")
        guard parts.count == 2, var h = Int(parts[0]), let mi = Int(parts[1]) else { return nil }
        if t[m.upperBound...].trimmingCharacters(in: .whitespaces).hasPrefix("pm"), h < 12 { h += 12 }
        return .clock(h, mi)
    }

    private static func warningFlash(_ hold: Double) -> [HoloBeat] {
        [.glyph(.warning, 0.45, glow: 0.9, brightness: 1.25), .glyph(.warning, 0.45, brightness: 0.45), .glyph(.warning, 0.45, glow: 0.9, brightness: 1.25),
         .glyph(.warning, 0.45, brightness: 0.45), .glyph(.warning, max(1, hold - 1.8), jitter: 2.2), .sphere(0.6)]
    }
    private static func celebrate(_ shape: HoloGlyph, _ hold: Double) -> [HoloBeat] {
        [.glyph(shape, 1.2, ease: 1.6, sound: "pop"), .shape(.burst, 0.6, scale: 1.4, links: 0, glow: 0), .glyph(shape, max(1, hold - 1.2)), .sphere(0.8, glow: 2)]
    }
    private static func heartbeat(_ hold: Double) -> [HoloBeat] {
        [.glyph(.heart, 0.5, scale: 1.25), .glyph(.heart, 0.5, scale: 1.45, ease: 2), .glyph(.heart, 0.5, scale: 1.25, ease: 2),
         .glyph(.heart, 0.5, scale: 1.45, ease: 2), .glyph(.heart, max(1, hold - 2), scale: 1.3), .sphere(0.6)]
    }

    static func byCategory(_ c: String, text: String, hold: Double) -> [HoloBeat]? {
        let S = HoloBeat.sphere(0.6)
        switch c {
        // health
        case "water":
            return [.shape(.lathe(.glass), 1.0, scale: 1.3, y: 0.2, spin: 0.5, links: 0.5, glow: 0.4),
                    .shape(.lathe(.drop), 0.5, scale: 0.5, y: 1.5, spin: 0.5, links: 0.5, glow: 0.4, ease: 2.2),
                    .shape(.lathe(.drop), 0.45, scale: 0.5, y: 0.2, spin: 0.5, links: 0.5, glow: 0.4, ease: 2.6, sound: "glug"),
                    .shape(.burst, 0.45, scale: 0.5, y: 0.0, links: 0, glow: 0), .shape(.lathe(.glassFull), hold, scale: 1.3, y: 0.2, spin: 0.5, links: 0.5, glow: 0.4), S]
        case "water_done": return [.shape(.lathe(.drop), 1.2, scale: 1.2, y: 0.2, spin: 0.6, links: 0.5, glow: 0.4), .glyph(.check, hold), S]
        case "stretch":
            return [.shape(.human(.stand), 1.0, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), .shape(.human(.armsUp), 1.6, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.3),
                    .shape(.human(.tpose), 1.2, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.3), .shape(.human(.armsUp), max(1, hold - 1.5), scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.3), S]
        case "eyes":
            return [.glyph(.eye, 1.0), .glyph(.eyeClosed, 0.35, ease: 2.5), .glyph(.eye, 0.9, x: -0.7), .glyph(.eye, 0.9, x: 0.7), .glyph(.eye, max(1, hold * 0.6)), S]
        case "posture": return [.shape(.human(.slouch), 1.8, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), .shape(.human(.stand), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.2), S]
        case "standup":
            return [.shape(.human(.sit), 1.4, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), .shape(.human(.stand), 1.0, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.3),
                    .shape(.human(.walk0), 0.45, scale: 1.3, x: -0.5, y: 0.35, spin: 0, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.walk1), 0.45, scale: 1.3, x: -0.15, y: 0.35, spin: 0, links: 0.5, glow: 0.5, ease: 2),
                    .shape(.human(.walk0), 0.45, scale: 1.3, x: 0.2, y: 0.35, spin: 0, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.walk1), 0.45, scale: 1.3, x: 0.55, y: 0.35, spin: 0, links: 0.5, glow: 0.5, ease: 2), S]
        // reminders & memory
        case "reminder_set": return [.shape(.lathe(.bell), 1.2, scale: 1.25, y: 0.3, spin: 0.6, links: 0.5, glow: 0.5), .flat(clock(in: text) ?? .lathe(.bell), hold), S]
        case "reminder_fire":
            return [.shape(.lathe(.bell), 1.0, scale: 1.25, y: 0.3, spin: 0.4, links: 0.5, glow: 0.5, rock: 16), .shape(.burst, 0.45, scale: 1.3, y: 0.3, links: 0, glow: 0),
                    .shape(.lathe(.bell), 1.0, scale: 1.25, y: 0.3, spin: 0.4, links: 0.5, glow: 0.5, rock: 16), .shape(.burst, 0.45, scale: 1.3, y: 0.3, links: 0, glow: 0),
                    .shape(.lathe(.bell), max(1, hold - 2), scale: 1.25, y: 0.3, spin: 0.4, links: 0.5, glow: 0.5, rock: 8), S]
        case "reminder_bad", "no_reminders": return [.shape(.lathe(.bell), 1.2, scale: 1.25, y: 0.3, spin: 0.6, links: 0.5, glow: 0.5), .shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        case "remembered": return [.glyph(.lockOpen, 1.0), .glyph(.lock, hold, ease: 1.8, sound: "pop"), S]
        case "callback": return [.glyph(.lock, 1.2), .glyph(.brain, hold), S]
        case "forgot", "forgot_all", "forgot_none":
            return [.shape(.cloud(5), 1.6, scale: 2.2, links: 0, glow: 0.2, brightness: 0.45, ease: 0.9), .sphere(1.2, ease: 0.7)]
        case "no_memories": return [.glyph(.brain, 1.4), .shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        // notes, to-dos, focus
        case "todo_added": return [.glyph(.list, 1.2), .glyph(.listPlus, hold), S]
        case "todo_done", "notify_ok": return celebrate(.check, hold)
        case "todo_none": return [.glyph(.list, 1.2), .shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        case "note_saved": return [.glyph(.note, 1.4), .glyph(.pencil, 1.2, rock: 12), .glyph(.note, hold), S]
        case "focus_start": return [.shape(.lathe(.hourglass), 1.0, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5, roll: .pi), .shape(.lathe(.hourglass), hold, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5), S]
        case "focus_done": return [HoloBeat.shape(.lathe(.hourglass), 1.2, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5)] + celebrate(.check, hold)
        case "focus_status", "focus_stopped", "focus_none", "break_status": return [.shape(.lathe(.hourglass), hold, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5), S]
        case "break_start", "break_done", "break_stopped": return [.shape(.lathe(.mug), hold, scale: 1.2, y: 0.3, spin: 0.6, links: 0.5, glow: 0.5, rock: 3), S]
        // talk
        case "news":
            return [.glyph(.newspaper, 0.5, scale: 0.4, ease: 2.5), .glyph(.newspaper, 1.8, scale: 1.6, ease: 1.8),
                    .shape(.globe, hold, scale: 1.2, spin: 0.9, links: 0.4, glow: 0.5), S]
        case "news_empty", "news_error": return [.glyph(.newspaper, 1.2), .shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        case "joke":
            return [.glyph(.smile, 1.2), .glyph(.smile, 0.3, y: 0.45, ease: 3), .glyph(.smile, 0.3, y: 0.1, ease: 3), .glyph(.smile, 0.3, y: 0.45, ease: 3),
                    .glyph(.smile, 0.3, y: 0.1, ease: 3), .text("HA!", hold, scale: 1.4), S]
        case "time": return [.flat(clockNow(), hold, rock: 2), S]
        case "date": return [.glyph(.calendar, 1.4), .text(String(Calendar.current.component(.day, from: Date())), hold), S]
        case "greeting", "morning", "afternoon", "evening", "late_night", "wake":
            return [.shape(.human(.wave0), 0.5, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 1.6), .shape(.human(.wave1), 0.5, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 2),
                    .shape(.human(.wave0), 0.5, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 2), .shape(.human(.wave1), 0.5, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5, ease: 2),
                    .shape(.human(.stand), max(0.8, hold - 2), scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        case "goodbye": return [.shape(.human(.bow), 1.8, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), .sphere(1.4, scale: 0.25, glow: 0.3, brightness: 0.25, ease: 0.8), .sphere(1.2)]
        case "thanks", "compliment": return heartbeat(hold)
        case "dragged": return [.sphere(0.9, rock: 10, jitter: 2), .shape(.burst, 0.5, scale: 0.9, y: -1.35, links: 0, glow: 0), S]
        case "snoozed": return [.text("zZ", 1.6), .sphere(1.2, glow: 0.4, brightness: 0.45)]
        case "help", "tips", "trick_intro": return [.shape(.lathe(.bulb), 1.4, scale: 1.25, y: 0.3, spin: 0.6, links: 0.5, glow: 0.8), .glyph(.list, hold), S]
        case "unknown": return [.shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        case "mood_calm", "mood_irritated", "mood_hot", "calmed", "temper_neglect", "hands_off":
            return [.sphere(1.2, spin: 1.2, glow: 1.6, jitter: c == "mood_hot" || c == "hands_off" ? 3 : 1), .text(c == "mood_calm" || c == "calmed" ? "CALM" : c == "mood_irritated" ? "WARM" : "HOT", hold, scale: 1.5, glow: 0.7), S]
        case "no_brain", "error", "clip_empty": return warningFlash(hold)
        case "day_map": return [.glyph(.eye, 1.0), .flat(.bars([70, 45, 90, 30]), 2.0, scale: 1.3, y: 0.35, links: 0.5, glow: 0.4, sway: 3), .glyph(.list, hold), S]
        case "brief_intro":
            return [.glyph(.sun, 0.8, scale: 1.2, y: -0.7, ease: 1.4), .glyph(.sun, 0.8, scale: 1.2, y: -0.2), .glyph(.sun, 1.4, scale: 1.2, y: 0.35), .glyph(.list, hold), S]
        case "screen_here": return [.glyph(.eye, 1.0), .shape(.sweep, 1.6, scale: 1.0, spin: 0.6, links: 0.3, glow: 0.2, ease: 2.2, highlight: true), .glyph(.eye, max(1, hold - 1)), S]
        case "screen_perm": return [.glyph(.eye, 1.2), .glyph(.lock, hold), S]
        case "screen_insight": return [.glyph(.eye, 1.0), .shape(.sweep, 1.6, scale: 1.0, spin: 0.6, links: 0.3, glow: 0.2, ease: 2.2, highlight: true), .glyph(.eye, max(1, hold - 1)), S]
        case "screen_private": return [.glyph(.eye, 0.8), .glyph(.eyeClosed, hold, ease: 2), S]
        // dev buddy
        case "repo_added", "repos_none", "repo_bad", "repo_notgit": return [.glyph(.branch, hold), S]
        case "repo_stale": return [.glyph(.branch, 1.2), .glyph(.hourglass, 1.4), .glyph(.branch, hold), S]
        case "repo_behind": return [.glyph(.branch, 1.2), .glyph(.arrowDown, hold), S]
        case "pr_update":
            let t = text.lowercased()
            if t.contains("approved") { return celebrate(.check, hold) }
            if t.contains("changes requested") { return [.glyph(.pencil, hold, rock: 10), S] }
            if t.contains("conflict") { return [.glyph(.crossArrows, hold, jitter: 1.6), S] }
            if t.contains("fail") { return warningFlash(hold) }
            return [.glyph(.branch, hold), S]
        case "pr_none": return [.glyph(.branch, 1.2), .glyph(.check, hold), S]
        case "log_error", "notify_fail", "log_bad": return warningFlash(hold)
        case "log_watching", "claude_on": return [mascot(1.4), .glyph(.eye, hold), S]
        case "claude_done": return claudeScene(question: false, seconds: hold).beats
        case "claude_question", "claude_still": return claudeScene(question: true, seconds: hold).beats
        case "log_stopped", "claude_off": return [.glyph(.terminal, hold, brightness: 0.6), S]
        default: return nil
        }
    }

    static func byText(_ text: String, hold: Double) -> [HoloBeat]? {
        let t = text.lowercased()
        let S = HoloBeat.sphere(0.6)
        if t.contains("claude") && (t.contains("finished") || t.contains("done")) { return claudeScene(question: false, seconds: hold).beats }
        if t.contains("claude") || t.contains("asking") || t.contains("needs you") { return claudeScene(question: true, seconds: hold).beats }
        guard let shape = HoloGlyphs.pick(text: text, hint: nil) else { return nil }
        switch shape {
        case .glyph(.warning): return warningFlash(hold)
        case .glyph(.check): return celebrate(.check, hold)
        case .glyph(.heart): return heartbeat(hold)
        case .glyph(.bell): return [.shape(.lathe(.bell), hold, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5, rock: 12), S]
        case .glyph(.drop): return [.shape(.lathe(.drop), hold, scale: 1.2, y: 0.2, spin: 0.6, links: 0.5, glow: 0.4), S]
        case .glyph(.hourglass): return [.shape(.lathe(.hourglass), hold, scale: 1.25, y: 0.3, spin: 0.5, links: 0.5, glow: 0.5), S]
        case .glyph(.coffee): return [.shape(.lathe(.mug), hold, scale: 1.2, y: 0.3, spin: 0.6, links: 0.5, glow: 0.5), S]
        case .glyph(.bulb): return [.shape(.lathe(.bulb), hold, scale: 1.25, y: 0.3, spin: 0.6, links: 0.5, glow: 0.8), S]
        case .text("?"): return [.shape(.human(.think), hold, scale: 1.3, y: 0.35, spin: 0.1, links: 0.5, glow: 0.5), S]
        default: return glyphHold(shape, hold)
        }
    }

    /// A named sample of each reaction, for the Fun tab and the documentation sheet.
    static let demo: [HoloTrick] = {
        let rows: [(String, String, String, String)] = [   // id, category, sample text, name
            ("water", "water", "", "Drink water"), ("stretch", "stretch", "", "Stretch"), ("eyes", "eyes", "", "Eye break"), ("posture", "posture", "", "Posture"),
            ("standup", "standup", "", "Stand up"), ("reminder", "reminder_fire", "", "Reminder"), ("remembered", "remembered", "", "Remembered"),
            ("forgot", "forgot", "", "Forgot"), ("tododone", "todo_done", "", "To-do done"), ("note", "note_saved", "", "Note"), ("focusstart", "focus_start", "", "Focus start"),
            ("focusdone", "focus_done", "", "Focus done"), ("break", "break_start", "", "Break"), ("news", "news", "", "News"), ("joke", "joke", "", "Joke"),
            ("time", "time", "", "Time"), ("date", "date", "", "Date"), ("wave", "greeting", "", "Wave"), ("goodbye", "goodbye", "", "Goodbye"),
            ("thanks", "thanks", "", "Thanks"), ("dropped", "dragged", "", "Dropped"), ("snoozed", "snoozed", "", "Snoozed"), ("help", "help", "", "Help"),
            ("gitstale", "repo_stale", "", "Git stale"), ("prapproved", "pr_update", "your PR is approved", "PR approved"), ("error", "log_error", "", "Error"),
            ("claudedone", "claude_done", "", "Claude done"), ("claudeq", "claude_question", "", "Claude asks"), ("screen", "screen_here", "", "Screen scan"), ("brief", "brief_intro", "", "Morning brief"), ("unknown", "unknown", "", "Unknown"),
            ("mood", "mood_hot", "", "Mood"),
        ]
        return rows.compactMap { id, cat, text, name in byCategory(cat, text: text, hold: 2.6).map { make(id, $0 + [.sphere(0.4)], name: name, mood: HoloMood.of(hint: cat, text: text)) } }
    }()
}
