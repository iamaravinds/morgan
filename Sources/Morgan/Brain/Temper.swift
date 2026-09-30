import Foundation

/// MORGAN's temper: 0 calm … 1 hot. It colours the light (blue → orange-red), quickens the idle sphere, sharpens the LLM's
/// tone and picks the hotter idle lines. Ignored nags, errors and swearing raise it; doing the right thing cools it; it
/// decays by 0.1 a minute on its own.
extension Brain {
    func temperTick() {
        if temper > 0 { temper = max(0, temper - 1.0 / 600) }
        pet?.vm.holo.temper = temper
        // neglect: awake, nobody has said anything for 90 minutes
        let now = Date()
        if pet?.vm.sleeping == false, focus == nil, !settings.isQuietHours,
           now.timeIntervalSince(lastInputAt) > 90 * 60, now.timeIntervalSince(lastNeglectAt) > 90 * 60, pet?.bubble.mode == .hidden {
            lastNeglectAt = now
            raiseTemper(0.25, reason: "neglect")
            say(line("temper_neglect") ?? "Ninety minutes of silence. I have been talking to myself. Superbly.", sound: settings.data.chatterSound)
        }
    }
    func raiseTemper(_ d: Double, reason: String) {
        temper = min(1, temper + d)
        memory.bump("temper_\(reason)")
    }
    func coolTemper(_ d: Double) {
        temper = max(0, temper - d)
        unacknowledgedNags = 0
    }
    var temperLabel: String { temper < 0.3 ? "calm" : temper < 0.65 ? "irritated" : "hot" }

    static let profanity = ["fuck", "shit", "damn", "bloody", "crap", "wtf", "bastard", "asshole", "bullshit", " hell", "goddam", "ffs"]
    func hasLanguage(_ text: String) -> Bool {
        let t = " " + text.lowercased()
        return Brain.profanity.contains { t.contains($0) }
    }
}
