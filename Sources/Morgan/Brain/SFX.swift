import AVFoundation

/// Procedurally synthesised sound effects for tricks (no audio files needed).
final class SFX {
    static let shared = SFX()
    static let names = ["charge", "blast", "thruster", "whoosh", "clang", "thwip", "splat", "snikt", "thud", "boing", "pop", "jingle", "glug", "spark", "beep", "catch", "chomp", "sniff", "exhale", "growl", "gasp", "whistle", "snore", "slurp", "shatter", "hiss", "thunder"]

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sr: Double = 44100
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private var started = false

    /// Cut whatever is playing (drag started, trick cancelled).
    func stop() {
        if started { player.stop() }
    }

    func play(_ name: String, volume: Double) {
        guard volume > 0.001, let buf = buffer(name) else { return }
        if !started {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            do { try engine.start() } catch { return }
            started = true
        }
        if !engine.isRunning { try? engine.start() }
        player.volume = Float(volume * volume)              // perceptual: slider 0.25 ≈ -24 dB, 0.5 ≈ -12 dB
        player.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    private func buffer(_ name: String) -> AVAudioPCMBuffer? {
        if let b = cache[name] { return b }
        guard let samples = synth(name) else { return nil }
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buf.frameLength = AVAudioFrameCount(samples.count)
        let ptr = buf.floatChannelData![0]
        let peak = max(0.001, samples.map { abs($0) }.max() ?? 1)
        let norm: Float = 0.6 / peak                          // normalise every effect to a modest -4.4 dBFS peak
        for (i, s) in samples.enumerated() { ptr[i] = s * norm }
        cache[name] = buf
        return buf
    }

    func debugStats(_ name: String) -> String? {
        guard let s = synth(name) else { return nil }
        let peak = s.map { abs($0) }.max() ?? 0
        let rms = sqrt(s.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, s.count)))
        return String(format: "%.2fs peak %.2f rms %.3f", Double(s.count) / sr, peak, rms)
    }

    // MARK: synthesis

    private struct Rng { var s: UInt32 = 0x9E3779B9; mutating func next() -> Float { s = s &* 1664525 &+ 1013904223; return Float(s) / Float(UInt32.max) * 2 - 1 } }

    /// Generic renderer: `fn(t, dt, &state)` returns a sample. `phase` accumulates so sweeps stay continuous.
    private func render(_ seconds: Double, _ fn: (Double, inout Double, inout Rng, inout Float) -> Float) -> [Float] {
        let n = Int(seconds * sr)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0, rng = Rng(), lp: Float = 0
        for i in 0..<n {
            let t = Double(i) / sr
            out[i] = fn(t, &phase, &rng, &lp)
        }
        // 3 ms fade-out to avoid clicks
        let fade = Int(0.003 * sr)
        for i in 0..<min(fade, n) { out[n - 1 - i] *= Float(i) / Float(fade) }
        return out
    }
    private func adv(_ phase: inout Double, _ f: Double) -> Double { phase += 2 * .pi * f / sr; if phase > 2 * .pi { phase -= 2 * .pi }; return phase }
    private func lowpass(_ x: Float, _ a: Float, _ y: inout Float) -> Float { y += a * (x - y); return y }

    private func synth(_ name: String) -> [Float]? {
        switch name {
        case "charge":
            return render(0.3) { t, ph, _, _ in
                let f = 240 * pow(3.8, t / 0.3)
                let p = self.adv(&ph, f)
                return Float(sin(p) + 0.35 * sin(2 * p)) * Float(0.12 + 0.4 * t / 0.3)
            }
        case "blast":
            return render(0.55) { t, ph, rng, lp in
                let f = 1500 * pow(0.11, t / 0.55)
                let p = self.adv(&ph, f)
                let saw = Float(p / .pi - 1)
                let tone = (0.55 * saw + 0.45 * Float(sin(p))) * Float(exp(-t * 5.5))
                let noise = self.lowpass(rng.next(), 0.35, &lp) * Float(exp(-t * 28)) * 0.7
                let sub = Float(sin(2 * .pi * 55 * t)) * Float(exp(-t * 10)) * 0.5
                let attack = Float(min(1, t / 0.004))
                return (tone + noise + sub) * attack * 0.8
            }
        case "thruster":
            return render(1.05) { t, _, rng, lp in
                let env = Float(min(1, t / 0.18)) * Float(t > 0.8 ? max(0, (1.05 - t) / 0.25) : 1)
                let n = self.lowpass(rng.next(), 0.09 + 0.05 * Float(sin(t * 9)), &lp) * 1.6
                let hum = Float(0.25 * sin(2 * .pi * 82 * t) + 0.12 * sin(2 * .pi * 164 * t))
                return (n + hum) * env * 0.75
            }
        case "whoosh":
            return render(0.42) { t, _, rng, lp in
                let env = Float(sin(.pi * t / 0.42))
                let a = Float(0.04 + 0.42 * sin(.pi * t / 0.42))
                return self.lowpass(rng.next(), a, &lp) * env * 1.3
            }
        case "clang":
            return render(0.6) { t, _, rng, _ in
                let base = 640.0
                let ratios = [1.0, 2.32, 3.9, 5.7, 7.3], amps: [Float] = [1, 0.55, 0.4, 0.28, 0.18], dec = [5.0, 7.0, 9.0, 12.0, 15.0]
                var s: Float = 0
                for i in 0..<ratios.count { s += amps[i] * Float(sin(2 * .pi * base * ratios[i] * t) * exp(-t * dec[i])) }
                let click = t < 0.008 ? rng.next() * 0.8 : 0
                return (s * 0.35 + click)
            }
        case "thwip":
            return render(0.22) { t, ph, rng, lp in
                let f = 2400 * pow(0.25, t / 0.22)
                let p = self.adv(&ph, f)
                let x = rng.next()
                let hp = x - self.lowpass(x, 0.2, &lp)
                return (hp * Float(exp(-t * 26)) * 0.9 + Float(sin(p)) * Float(exp(-t * 18)) * 0.45)
            }
        case "snikt":
            return render(0.38) { t, _, rng, lp in
                let ring = Float(sin(2 * .pi * 2900 * t) * exp(-t * 11) + 0.7 * sin(2 * .pi * 4350 * t) * exp(-t * 15) + 0.5 * sin(2 * .pi * 6100 * t) * exp(-t * 19))
                let x = rng.next()
                let scrape = (x - self.lowpass(x, 0.5, &lp)) * Float(exp(-t * 16)) * (t < 0.12 ? 1 : 0.4)
                return ring * 0.28 + scrape * 0.6
            }
        case "thud":
            return render(0.5) { t, ph, rng, lp in
                let f = 95 * pow(0.38, t / 0.5)
                let p = self.adv(&ph, f)
                let body = Float(sin(p)) * Float(exp(-t * 6.5))
                let dust = self.lowpass(rng.next(), 0.12, &lp) * Float(exp(-t * 12)) * 1.4
                return (body * 0.95 + dust) * 0.9
            }
        case "boing":
            return render(0.38) { t, ph, _, _ in
                let u = t / 0.38
                let f = 280 + 640 * sin(.pi * min(1, u * 1.15))
                let p = self.adv(&ph, f)
                return Float(sin(p) + 0.3 * sin(3 * p)) * Float(exp(-t * 4.5)) * 0.45
            }
        case "splat":   // wet web hitting a surface
            return render(0.26) { t, ph, rng, lp in
                let f = 900 * pow(0.3, t / 0.26)
                let p = self.adv(&ph, f)
                let wet = self.lowpass(rng.next(), Float(0.55 - 1.6 * t), &lp) * Float(exp(-t * 22)) * 1.6
                let body = Float(sin(p)) * Float(exp(-t * 30)) * 0.5
                return (wet + body) * 0.9
            }
        case "glug":    // three gulps
            return render(0.55) { t, ph, _, _ in
                let k = Int(t / 0.18), lt = t - Double(k) * 0.18
                let f = 260 * pow(0.55, lt / 0.18) + Double(k) * 30
                let p = self.adv(&ph, f)
                return Float(sin(p) + 0.4 * sin(2 * p)) * Float(exp(-lt * 18)) * 0.6
            }
        case "spark":   // metallic ricochet
            return render(0.28) { t, ph, rng, lp in
                let f = 3200 * pow(0.45, t / 0.28)
                let p = self.adv(&ph, f)
                let x = rng.next()
                let hiss = (x - self.lowpass(x, 0.3, &lp)) * Float(exp(-t * 30)) * 0.8
                return (Float(sin(p)) * Float(exp(-t * 16)) * 0.5 + hiss)
            }
        case "beep":    // digital watch
            return render(0.36) { t, _, _, _ in
                let on = (t < 0.09) || (t > 0.16 && t < 0.25)
                return on ? Float(sin(2 * .pi * 2093 * t)) * 0.35 : 0
            }
        case "catch":   // leather-glove catch: soft thump + short ring
            return render(0.3) { t, _, rng, lp in
                let thump = self.lowpass(rng.next(), 0.25, &lp) * Float(exp(-t * 28)) * 1.4
                let ring = Float(sin(2 * .pi * 1250 * t) * exp(-t * 20)) * 0.25
                return thump + ring
            }
        case "chomp":   // bite
            return render(0.22) { t, _, rng, lp in
                let crunch = self.lowpass(rng.next(), Float(0.6 - t * 2), &lp) * Float(exp(-t * 26)) * 1.5
                let thud = Float(sin(2 * .pi * 140 * t) * exp(-t * 20)) * 0.4
                return crunch + thud
            }
        case "sniff":   // two quick inhales through the nose
            return render(0.5) { t, _, rng, lp in
                let k = t < 0.22 ? t : t - 0.26
                let on = (t < 0.18) || (t > 0.26 && t < 0.44)
                guard on else { return 0 }
                let x = rng.next()
                return (x - self.lowpass(x, 0.45, &lp)) * Float(sin(.pi * min(1, k / 0.18))) * 0.9
            }
        case "exhale":  // long breathy sigh
            return render(0.8) { t, _, rng, lp in
                let env = Float(sin(.pi * t / 0.8)) * Float(exp(-t * 1.2))
                return self.lowpass(rng.next(), Float(0.35 - 0.25 * t), &lp) * env * 1.5
            }
        case "growl":   // low rumble
            return render(0.75) { t, ph, rng, lp in
                let f = 78 + 10 * sin(t * 14)
                let p = self.adv(&ph, f)
                let rough = Float(sin(p) * (0.7 + 0.3 * sin(23 * p)))
                let breath = self.lowpass(rng.next(), 0.2, &lp) * 0.5
                let env = Float(min(1, t / 0.08)) * Float(t > 0.55 ? max(0, (0.75 - t) / 0.2) : 1)
                return (rough * 0.6 + breath) * env
            }
        case "gasp":    // sharp inhale
            return render(0.35) { t, _, rng, lp in
                let x = rng.next()
                let hp = x - self.lowpass(x, Float(0.15 + 0.6 * t), &lp)
                return hp * Float(sin(.pi * min(1, t / 0.35))) * 1.2
            }
        case "whistle": // two-note whistle, up then down
            return render(0.85) { t, ph, _, _ in
                let f = t < 0.4 ? 1500 + 900 * (t / 0.4) : 2400 - 1100 * ((t - 0.4) / 0.45)
                let p = self.adv(&ph, f)
                let env = Float(sin(.pi * min(1, t / 0.85)))
                return Float(sin(p)) * env * 0.35
            }
        case "snore":   // rattly inhale + soft exhale
            return render(1.3) { t, ph, rng, lp in
                if t < 0.7 {
                    let p = self.adv(&ph, 45)
                    let rattle = Float(sin(p)) * (0.5 + 0.5 * Float(sin(2 * .pi * 11 * t)))
                    return (rattle * 0.5 + self.lowpass(rng.next(), 0.15, &lp) * 0.6) * Float(sin(.pi * t / 0.7))
                }
                return self.lowpass(rng.next(), 0.08, &lp) * Float(sin(.pi * (t - 0.7) / 0.6)) * 0.9
            }
        case "slurp":   // sucking through a straw
            return render(0.6) { t, ph, rng, lp in
                let p = self.adv(&ph, 900 + 500 * sin(t * 30))
                let x = rng.next()
                let hiss = (x - self.lowpass(x, 0.5, &lp)) * 0.6
                return (hiss + Float(sin(p)) * 0.25) * Float(sin(.pi * t / 0.6))
            }
        case "shatter":  // metal crate bursting: boom + clattering shards
            return render(0.9) { t, ph, rng, lp in
                let p = self.adv(&ph, 70 * pow(0.5, t / 0.9))
                let boom = Float(sin(p)) * Float(exp(-t * 7)) * 0.9 + self.lowpass(rng.next(), 0.3, &lp) * Float(exp(-t * 9)) * 1.3
                var clatter: Float = 0
                let k = Int(t * 40)
                if t > 0.08, (k * 7919) % 5 < 2 { clatter = Float(sin(2 * .pi * Double(900 + (k * 331) % 1800) * t)) * Float(exp(-(t - Double(k) / 40) * 40)) * 0.35 }
                return boom + clatter
            }
        case "hiss":     // steam venting
            return render(0.9) { t, _, rng, lp in
                let x = rng.next()
                let hp = x - self.lowpass(x, 0.6, &lp)
                return hp * Float(min(1, t / 0.06)) * Float(exp(-t * 3.2)) * 0.7
            }
        case "thunder":  // lightning strike: a white snap, then a rolling low rumble that decays over a second
            return render(1.2) { t, ph, rng, lp in
                let x = rng.next()
                let crack = x * Float(exp(-t * 55)) * 1.5
                let env = Float(min(1, t / 0.05)) * Float(exp(-t * 2.4))
                let rumble = self.lowpass(x, 0.05 + 0.03 * Float(sin(t * 7)), &lp) * env * 2.4
                let p = self.adv(&ph, 46 + 16 * exp(-t * 3))
                let sub = Float(sin(p)) * env * 0.45
                return crack + rumble + sub
            }
        case "pop":
            return render(0.1) { t, ph, _, _ in
                let p = self.adv(&ph, 900 * pow(0.5, t / 0.1))
                return Float(sin(p)) * Float(exp(-t * 40)) * 0.6
            }
        case "jingle":
            return render(0.7) { t, _, _, _ in
                let notes = [523.25, 659.25, 783.99, 1046.5]
                let i = min(3, Int(t / 0.16))
                let lt = t - Double(i) * 0.16
                return Float(sin(2 * .pi * notes[i] * t) + 0.4 * sin(2 * .pi * notes[i] * 2 * t)) * Float(exp(-lt * 9)) * 0.35
            }
        default:
            return nil
        }
    }
}
