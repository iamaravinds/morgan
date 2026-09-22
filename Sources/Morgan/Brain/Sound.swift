import AppKit

final class SoundPlayer {
    static let shared = SoundPlayer()
    static let systemSounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

    private var current: NSSound?

    func play(_ name: String, volume: Double) {
        guard !name.isEmpty, name != "None", let s = NSSound(named: NSSound.Name(name)) else { return }
        s.volume = Float(max(0, min(1, volume)))
        current = s
        s.play()
    }


}
