import Foundation

/// The colour of MORGAN's light. Blue is home. A mood tints the whole palette (dots, links, core, floor) and the model
/// eases between tints through blue, so a colour arrives and leaves rather than switching.
enum HoloMood: String, CaseIterable, Codable {
    case calm      // its blue: at rest, everyday reactions
    case happy     // mint: something went right (a tick, an approved PR, a joke landing)
    case proud     // gold: explaining, showing off, facts, maths
    case curious   // violet: thinking, a question, scanning the screen
    case cool      // cyan: listening; water
    case alert     // amber: warnings, errors, nags it wants answered
    case angry     // orange-red: temper
    case sleepy    // indigo, dim: asleep, snoozed, late night
    case fond      // rose: thanks, hearts
    case low       // grey: neglected, goodbye, lost data

    /// Target palette (dot, links/far side, core/near dots) and how far toward it the light goes at full mood.
    var dot: (Double, Double, Double) {
        switch self {
        case .calm: return (0.31, 0.72, 1.0)
        case .happy: return (0.36, 0.95, 0.66)
        case .proud: return (1.0, 0.80, 0.30)
        case .curious: return (0.74, 0.52, 1.0)
        case .cool: return (0.32, 0.96, 1.0)
        case .alert: return (1.0, 0.68, 0.20)
        case .angry: return (1.0, 0.40, 0.18)
        case .sleepy: return (0.46, 0.42, 0.94)
        case .fond: return (1.0, 0.56, 0.76)
        case .low: return (0.60, 0.68, 0.80)
        }
    }
    var deep: (Double, Double, Double) {
        switch self {
        case .calm: return (0.12, 0.37, 0.84)
        case .happy: return (0.04, 0.50, 0.36)
        case .proud: return (0.62, 0.40, 0.04)
        case .curious: return (0.36, 0.16, 0.76)
        case .cool: return (0.04, 0.56, 0.76)
        case .alert: return (0.66, 0.32, 0.02)
        case .angry: return (0.55, 0.07, 0.04)
        case .sleepy: return (0.12, 0.10, 0.46)
        case .fond: return (0.62, 0.14, 0.42)
        case .low: return (0.24, 0.30, 0.42)
        }
    }
    var bright: (Double, Double, Double) {
        switch self {
        case .calm: return (0.87, 0.97, 1.0)
        case .happy: return (0.86, 1.0, 0.92)
        case .proud: return (1.0, 0.96, 0.82)
        case .curious: return (0.94, 0.90, 1.0)
        case .cool: return (0.92, 1.0, 1.0)
        case .alert: return (1.0, 0.94, 0.76)
        case .angry: return (1.0, 0.88, 0.62)
        case .sleepy: return (0.82, 0.80, 1.0)
        case .fond: return (1.0, 0.90, 0.95)
        case .low: return (0.86, 0.90, 0.95)
        }
    }
    /// How far from blue the light goes at full mood. Near-blue moods stay subtler.
    var strength: Double {
        switch self {
        case .calm: return 0
        case .sleepy, .low: return 0.85
        case .angry: return 1.0
        default: return 0.92
        }
    }
    var colourName: String {
        switch self {
        case .calm: return "blue"; case .happy: return "mint"; case .proud: return "gold"; case .curious: return "violet"; case .cool: return "cyan"
        case .alert: return "amber"; case .angry: return "orange-red"; case .sleepy: return "indigo"; case .fond: return "rose"; case .low: return "grey"
        }
    }

    /// The mood a spoken line carries: its preset category first, then its words.
    static func of(hint: String?, text: String) -> HoloMood {
        if let h = hint {
            switch h {
            case "water", "water_done": return .cool
            case "stretch", "posture", "standup", "eyes", "reminder_fire", "reminder_bad", "no_brain", "error", "clip_empty", "log_error", "notify_fail",
                 "log_bad", "repo_behind", "repo_stale", "screen_perm", "mood_irritated", "hands_off", "claude_still": return .alert
            case "todo_done", "notify_ok", "focus_done", "pr_none", "joke", "claude_done", "greeting", "morning", "afternoon", "evening", "wake",
                 "break_done", "remembered", "todo_added", "note_saved", "reminder_set", "repo_added": return .happy
            case "thanks", "compliment": return .fond
            case "unknown", "todo_none", "no_memories", "news_empty", "news_error", "no_reminders", "claude_question", "screen_here", "screen_insight",
                 "log_watching", "claude_on", "callback", "focus_status", "break_status": return .curious
            case "snoozed", "late_night", "sleep", "goodnight", "break_start": return .sleepy
            case "goodbye", "temper_neglect", "forgot", "forgot_all", "forgot_none", "log_stopped", "claude_off", "screen_private", "focus_stopped", "break_stopped": return .low
            case "tips", "help", "trick_intro", "brief_intro", "news", "language", "retired_hero", "spell", "day_map": return .proud
            case "mood_hot", "temper", "claude_usage_critical": return .angry
            case "claude_usage_ok", "claude_asked": return .happy
            case "claude_usage_warn": return .alert
            case "fullscreen_on", "fullscreen_off": return .calm
            case "mood_calm", "calmed", "time", "date", "idle", "dragged": return .calm
            default: break
            }
        }
        // Words only decide when the line has no category (an LLM reply), and only for unmistakable feelings. MORGAN asks
        // rhetorical questions and states facts all day; those stay blue.
        let t = text.lowercased()
        func any(_ ws: [String]) -> Bool { ws.contains { t.contains($0) } }
        if any(["error", "failed", "failing", "warning", "conflict", "crash", "broken", "urgent", "overdue"]) { return .alert }
        if any(["approved", "merged", "shipped", "congrat", "well done", "nice work", "success", "passed"]) { return .happy }
        if any(["good night", "goodnight", "go to sleep", "get some sleep", "bedtime", "zzz"]) { return .sleepy }
        if any(["love you", "thank you", "thanks", "❤", "adore"]) { return .fond }
        if any(["sorry", "alone", "silence", "ignored", "miss you", "lonely"]) { return .low }
        return .calm
    }
}

/// What a frame is tinted with: a mood and how far toward it (0 = the base palette).
struct HoloTint {
    var mood: HoloMood = .calm
    var amount: Double = 0
    var hex: String? = nil          // an exact colour (from morgan_draw) instead of a mood's
    static let none = HoloTint()
    static func full(_ m: HoloMood) -> HoloTint { HoloTint(mood: m, amount: m.strength) }
    static func hex(_ h: String) -> HoloTint { HoloTint(mood: .calm, amount: 0.95, hex: h) }
    var isColoured: Bool { amount > 0.001 && (hex != nil || mood != .calm) }
    /// Dot, links / far side, core / near dots.
    var palette: (dot: (Double, Double, Double), deep: (Double, Double, Double), bright: (Double, Double, Double)) {
        if let h = hex, let c = HoloTint.rgb(h) {
            return (c, (c.0 * 0.45, c.1 * 0.45, c.2 * 0.5), (c.0 + (1 - c.0) * 0.7, c.1 + (1 - c.1) * 0.7, c.2 + (1 - c.2) * 0.7))
        }
        return (mood.dot, mood.deep, mood.bright)
    }
    static func rgb(_ hex: String) -> (Double, Double, Double)? {
        var h = hex.trimmingCharacters(in: .whitespaces); if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xff) / 255, Double((v >> 8) & 0xff) / 255, Double(v & 0xff) / 255)
    }
    /// "mint", "orange-red", "gold"… or a mood id, or #RRGGBB.
    static func parse(_ s: String) -> HoloTint? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        if t.isEmpty { return nil }
        if t.hasPrefix("#") { return rgb(t) != nil ? .hex(t) : nil }
        if let m = HoloMood(rawValue: t) ?? HoloMood.allCases.first(where: { $0.colourName == t }) { return m == .calm ? .none : .full(m) }
        switch t {
        case "red": return .hex("#FF3B30"); case "green": return .hex("#34C759"); case "yellow": return .hex("#FFD60A"); case "orange": return .hex("#FF9F0A")
        case "purple": return .hex("#AF52DE"); case "pink": return .hex("#FF6FB0"); case "white": return .hex("#F2F6FF"); case "teal": return .hex("#30D5C8")
        default: return nil
        }
    }
}
