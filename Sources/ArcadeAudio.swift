import Foundation
import AppKit

/// Procedural local tactile sound synthesizer for the moon pond.
/// Generates short 16-bit mono PCM WAV buffers in memory with zero external files and zero disk IO.
@MainActor
enum ArcadeAudio {
    enum SoundKey: Hashable {
        case foam, pierce, moon, tide, victoryFanfare
        case droplet(Int)
    }

    private static let sampleRate: Double = 44_100.0
    private static let pentatonicHz: [Double] = [
        523.25,  // 0: C5
        587.33,  // 1: D5
        659.25,  // 2: E5
        783.99,  // 3: G5
        880.00,  // 4: A5
        1046.50, // 5: C6
        1174.66, // 6: D6
        1318.51, // 7: E6
        1567.98, // 8: G6
        1760.00, // 9: A6
        2093.00  // 10: C7
    ]

    private static var wavCache: [SoundKey: Data] = [:]
    private static var soundCache: [SoundKey: NSSound] = [:]

    /// Deterministic runtime mute policy gate.
    /// Auto-mutes when game sound is disabled, during Smart Shield (microphone, meeting, fullscreen),
    /// Focus mode, or while resting/away.
    static func shouldPlay(store: DeskStore) -> Bool {
        guard store.config.gameSoundEnabled else { return false }
        guard store.allowsArcade else { return false }
        guard !store.focusing else { return false }
        guard !store.isResting && !store.away else { return false }
        return true
    }

    static func synthesizedWAVData(for key: SoundKey) -> Data {
        if let cached = wavCache[key] {
            return cached
        }
        let data = buildWAV(for: key)
        wavCache[key] = data
        return data
    }

    static func play(_ key: SoundKey, store: DeskStore) {
        guard shouldPlay(store: store) else { return }
        #if TESTING || INTEGRATION
        return
        #else
        if ProcessInfo.processInfo.environment["XIAOXIE_DISABLE_AUDIO"] == "1" {
            return
        }
        guard let sound = cachedSound(for: key) else { return }
        if sound.isPlaying { sound.stop() }
        sound.play()
        #endif
    }

    static func quiet() {
        for sound in soundCache.values where sound.isPlaying { sound.stop() }
    }

    private static func cachedSound(for key: SoundKey) -> NSSound? {
        if let existing = soundCache[key] {
            return existing
        }
        let data = synthesizedWAVData(for: key)
        guard let sound = NSSound(data: data) else { return nil }
        sound.volume = 0.62
        soundCache[key] = sound
        return sound
    }

    private static func buildWAV(for key: SoundKey) -> Data {
        switch key {
        case .foam, .pierce:
            let puncture = key == .pierce
            return renderPCM(duration: 0.17) { i,_ in
                let t = Double(i) / sampleRate
                let low = puncture ? 306.0 : 475.0
                let slide = puncture ? -690.0 : 1020.0
                let wave = sin(2 * .pi * (low * t + slide * t * t))
                let air = pseudoNoise(i) * 0.12 * exp(-37*t)
                return (wave + air) * smoothEnvelope(t: t, duration: 0.17, attack: 0.004, decayRate: 21) * 0.20
            }
        case .droplet(let level):
            let note = pentatonicHz[min(10, max(0,level))]
            return renderPCM(duration: 0.19) { i,_ in
                let t = Double(i) / sampleRate
                let phase = 2 * Double.pi * note * (t - 0.003 * (1-exp(-65*t)))
                let env = smoothEnvelope(t: t, duration: 0.19, attack: 0.003, decayRate: 20)
                let chime = 0.3 * sin(phase * 2.01) * exp(-18*t)
                let splash = 0.1 * pseudoNoise(i) * exp(-90*t)
                return (sin(phase)+chime+splash)*env*0.29
            }
        case .moon, .tide:
            let steps = key == .moon ? [2,5,7,9] : [0,2,3,5]
            return renderPCM(duration: 0.42) { i,_ in
                let t = Double(i) / sampleRate
                var sound = 0.0
                for (j,step) in steps.enumerated() {
                    let age = t - 0.057*Double(j)
                    if age > 0 { sound += bellPartial(t: age, freq: pentatonicHz[step], decay: 14) }
                }
                return sound * smoothTail(t: t,duration: 0.42,releaseWindow: 0.045) * 0.25
            }
        case .victoryFanfare:
            return renderPCM(duration: 0.360) { index, _ in
                let t = Double(index) / sampleRate
                var sample = 0.0
                if t < 0.125 {
                    sample += warmNote(t: t, duration: 0.125, freq: 523.25, decay: 15.0) * 0.85
                }
                if t >= 0.092 && t < 0.220 {
                    sample += warmNote(t: t - 0.092, duration: 0.128, freq: 659.25, decay: 15.0) * 0.90
                }
                if t >= 0.184 {
                    let local = t - 0.184
                    let span = 0.360 - 0.184
                    let g5 = warmNote(t: local, duration: span, freq: 783.99, decay: 10.5) * 0.56
                    let c6 = warmNote(t: local, duration: span, freq: 1046.50, decay: 9.5) * 0.66
                    let e6 = warmNote(t: local, duration: span, freq: 1318.51, decay: 12.0) * 0.38
                    sample += (g5 + c6 + e6)
                }
                let tail = smoothTail(t: t, duration: 0.360, releaseWindow: 0.018)
                return sample * tail * 0.31
            }

        }
    }

    private static func bellPartial(t: Double, freq: Double, decay: Double) -> Double {
        let attack = min(1.0, t / 0.0018)
        let fundamental = sin(2.0 * .pi * freq * t) * exp(-t * decay)
        let shimmer = 0.42 * sin(2.0 * .pi * freq * 2.41 * t) * exp(-t * (decay * 2.3))
        let sparkle = 0.18 * sin(2.0 * .pi * freq * 3.98 * t) * exp(-t * (decay * 3.4))
        return (fundamental + shimmer + sparkle) * attack
    }

    private static func warmNote(t: Double, duration: Double, freq: Double, decay: Double) -> Double {
        let phase = 2.0 * .pi * freq * t
        let tone = 0.76 * sin(phase) + 0.18 * triangleWave(phase * 2.0) + 0.06 * sin(phase * 3.0)
        let env = smoothEnvelope(t: t, duration: duration, attack: 0.0035, decayRate: decay)
        return tone * env
    }

    private static func smoothEnvelope(t: Double, duration: Double, attack: Double, decayRate: Double) -> Double {
        let rise = attack > 0 ? min(1.0, t / attack) : 1.0
        let smoothRise = 0.5 - 0.5 * cos(.pi * rise)
        let decay = exp(-max(0.0, t - attack) * decayRate)
        let tail = smoothTail(t: t, duration: duration, releaseWindow: 0.008)
        return smoothRise * decay * tail
    }

    private static func smoothTail(t: Double, duration: Double, releaseWindow: Double) -> Double {
        guard releaseWindow > 0 else { return 1.0 }
        let remaining = max(0.0, duration - t)
        if remaining >= releaseWindow {
            return 1.0
        }
        let ratio = remaining / releaseWindow
        return 0.5 - 0.5 * cos(.pi * ratio)
    }

    private static func triangleWave(_ radians: Double) -> Double {
        let normalized = (radians / (2.0 * .pi)).truncatingRemainder(dividingBy: 1.0)
        let wrapped = normalized < 0 ? normalized + 1.0 : normalized
        return 4.0 * abs(wrapped - 0.5) - 1.0
    }

    private static func pseudoNoise(_ seed: Int) -> Double {
        var x = UInt32(truncatingIfNeeded: seed &* 1_103_515_245 &+ 12_345)
        x ^= x >> 13
        x &*= 1_597_334_677
        x ^= x >> 16
        let unit = Double(x & 0xFFFF) / 32_767.5 - 1.0
        return min(1.0, max(-1.0, unit))
    }

    private static func renderPCM(duration: Double, generator: (Int, Int) -> Double) -> Data {
        let frameCount = max(1, Int((duration * sampleRate).rounded()))
        let dataByteCount = frameCount * 2
        let riffChunkSize = UInt32(36 + dataByteCount)

        var out = Data(capacity: 44 + dataByteCount)
        out.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // RIFF
        appendUInt32LE(&out, riffChunkSize)
        out.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // WAVE
        out.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt " chunk identifier
        appendUInt32LE(&out, 16)                         // PCM fmt chunk size
        appendUInt16LE(&out, 1)                          // AudioFormat = 1 (PCM)
        appendUInt16LE(&out, 1)                          // NumChannels = 1 (mono)
        appendUInt32LE(&out, UInt32(sampleRate))         // SampleRate = 44100
        appendUInt32LE(&out, UInt32(sampleRate) * 2)     // ByteRate
        appendUInt16LE(&out, 2)                          // BlockAlign
        appendUInt16LE(&out, 16)                         // BitsPerSample = 16
        out.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // data
        appendUInt32LE(&out, UInt32(dataByteCount))

        for i in 0..<frameCount {
            let raw = generator(i, frameCount)
            let clamped = raw.isFinite ? min(0.98, max(-0.98, raw)) : 0.0
            let sample = Int16((clamped * 32_767.0).rounded())
            appendInt16LE(&out, sample)
        }
        return out
    }

    private static func appendUInt16LE(_ data: inout Data, _ value: UInt16) {
        let le = value.littleEndian
        withUnsafeBytes(of: le) { data.append(contentsOf: $0) }
    }

    private static func appendInt16LE(_ data: inout Data, _ value: Int16) {
        let le = value.littleEndian
        withUnsafeBytes(of: le) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32LE(_ data: inout Data, _ value: UInt32) {
        let le = value.littleEndian
        withUnsafeBytes(of: le) { data.append(contentsOf: $0) }
    }
}
