import SwiftUI

/// Layout constants the hologram inherits from the old pixel grid: the pet view is 20×24 coarse cells (80×96 fine)
/// when idle and a 72×36 canvas (288×144 fine) while a scene plays; `f` fine cells per coarse cell.
enum SpriteConst {
    static let width = 20, height = 24, canvasWidth = 72, canvasHeight = 36, spriteX = 26, spriteY = 11
    static let f = 4
    static let fineWidth = 80, fineHeight = 96, fineCanvasWidth = 288, fineCanvasHeight = 144, fineSpriteX = 104, fineSpriteY = 44
}

/// One keyframe of a scene as the pet view reports it to the brain: how long it shows, what it says, what it plays.
struct TrickStep {
    var ticks = 1
    var caption: String? = nil
    var sound: String? = nil
}

/// The pet's identity: MORGAN. Voice and colours; the light itself lives in Hologram/.
struct PetCharacter: Identifiable {
    let id: String
    let name: String
    let tagline: String
    let personality: String
    let callsYou: String
    /// p dots, s links and far side, a core and near dots; o outline, w white, e eye for the panels.
    let palette: [Character: String]
    let hologram = true

    static let fallbackPalette: [Character: String] = ["o": "#0B1020", "p": "#4FB8FF", "s": "#1F5FD6", "a": "#DFF7FF", "k": "#4FB8FF",
                                                      "w": "#FFFFFF", "e": "#DFF7FF", "h": "#1F5FD6", "y": "#9FD8FF"]

    /// The palette with the user's overrides for p / s / a.
    func hexPalette(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: String] {
        var hex = PetCharacter.fallbackPalette
        for (k, v) in palette { hex[k] = v }
        if let primary, !primary.isEmpty { hex["p"] = primary }
        if let secondary, !secondary.isEmpty { hex["s"] = secondary }
        if let accent, !accent.isEmpty { hex["a"] = accent }
        return hex
    }
    func colors(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: Color] {
        var out: [Character: Color] = [:]
        for (k, v) in hexPalette(primary: primary, secondary: secondary, accent: accent) { out[k] = Color(hex: v) ?? .gray }
        return out
    }
    func nsColors(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: NSColor] {
        var out: [Character: NSColor] = [:]
        for (k, v) in hexPalette(primary: primary, secondary: secondary, accent: accent) { out[k] = NSColor(hex: v) ?? .gray }
        return out
    }
}

enum Characters {
    static let all: [PetCharacter] = [morgan]
    static func get(_ id: String) -> PetCharacter { morgan }
    /// "morgan", its old name "mist", or any way of saying "the hologram".
    static func match(_ text: String) -> PetCharacter? {
        let t = text.lowercased()
        return ["morgan", "mist", "hologram", "holo", "jarvis", "ultron", "the ai"].contains(where: { t.contains($0) }) ? morgan : nil
    }
}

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
