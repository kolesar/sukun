import AppKit
import AVFoundation
import Foundation

public enum SoundCueKind: Hashable, Sendable {
    case nudge
    case eyeReset
    case stretchStart
    case phaseSwitch
    case stretchComplete
    case prayerPreReminder
    case prayerEntered
}

@MainActor
public final class SoundCueService {
    private struct ChimeCacheKey: Hashable {
        let theme: SoundTheme
        let cue: SoundCueKind
    }

    private var activePlayer: AVAudioPlayer?
    private var wavCache: [ChimeCacheKey: Data] = [:]
    private let synthesizer = AVSpeechSynthesizer()
    private var preferredVoice: AVSpeechSynthesisVoice?

    public init() {}

    public func play(
        _ cue: SoundCueKind,
        preferences: ErgonomicPreferences,
        isSuppressedByContext: Bool,
        sessionMuted: Bool = false,
        ignoreCallFocusSuppression: Bool = false
    ) {
        guard !sessionMuted, preferences.soundEnabled else { return }
        if !ignoreCallFocusSuppression && preferences.muteSoundsInCallsOrFocus && isSuppressedByContext {
            return
        }

        let volume = Float(min(max(preferences.soundVolume, 0.05), 1.0))

        if preferences.soundTheme == .systemGlass {
            playSystemSound(cue: cue, volume: volume)
            return
        }

        if let data = cachedChimeWAV(cue: cue, theme: preferences.soundTheme) {
            do {
                let player = try AVAudioPlayer(data: data)
                player.volume = cue == .phaseSwitch ? volume * 0.65 : volume
                player.prepareToPlay()
                player.play()
                activePlayer = player
                return
            } catch {
                // Fall back to system sound if AVAudioPlayer cannot initialize
            }
        }

        playSystemSound(cue: cue, volume: volume)
    }

    public func speakCue(
        _ text: String,
        preferences: ErgonomicPreferences,
        isSuppressedByContext: Bool,
        sessionMuted: Bool = false
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !sessionMuted,
              preferences.voiceCoachEnabled else {
            return
        }
        if preferences.muteSoundsInCallsOrFocus && isSuppressedByContext {
            return
        }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = resolveCalmVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        utterance.pitchMultiplier = 0.96
        utterance.volume = Float(min(max(preferences.soundVolume + 0.15, 0.35), 0.95))
        utterance.postUtteranceDelay = 0.05
        synthesizer.speak(utterance)
    }

    public func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func resolveCalmVoice() -> AVSpeechSynthesisVoice? {
        if let preferredVoice {
            return preferredVoice
        }
        let englishVoices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en")
        }
        let chosen = englishVoices
            .sorted { lhs, rhs in
                if lhs.quality.rawValue != rhs.quality.rawValue {
                    return lhs.quality.rawValue > rhs.quality.rawValue
                }
                if lhs.language != rhs.language {
                    return lhs.language == "en-US"
                }
                return lhs.name < rhs.name
            }
            .first ?? AVSpeechSynthesisVoice(language: "en-US")
        preferredVoice = chosen
        return chosen
    }

    private func playSystemSound(cue: SoundCueKind, volume: Float) {
        let name: NSSound.Name
        switch cue {
        case .nudge: name = NSSound.Name("Glass")
        case .eyeReset: name = NSSound.Name("Pop")
        case .stretchStart: name = NSSound.Name("Blow")
        case .phaseSwitch: name = NSSound.Name("Tink")
        case .stretchComplete: name = NSSound.Name("Hero")
        case .prayerPreReminder: name = NSSound.Name("Purr")
        case .prayerEntered: name = NSSound.Name("Glass")
        }
        if let template = NSSound(named: name) {
            let sound = (template.copy() as? NSSound) ?? template
            sound.volume = volume
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    private func cachedChimeWAV(cue: SoundCueKind, theme: SoundTheme) -> Data? {
        let key = ChimeCacheKey(theme: theme, cue: cue)
        if let cached = wavCache[key] {
            return cached
        }
        guard let synthesized = synthesizeChimeWAV(cue: cue, theme: theme) else {
            return nil
        }
        wavCache[key] = synthesized
        return synthesized
    }

    /// Synthesizes a clean, warm 16-bit PCM WAV chime in memory—zero external asset files required.
    private func synthesizeChimeWAV(cue: SoundCueKind, theme: SoundTheme) -> Data? {
        let sampleRate = 44100.0
        let notes: [(freq: Double, start: Double, duration: Double, amp: Double)]

        switch (theme, cue) {
        case (.gentleChime, .nudge):
            notes = [(523.25, 0.0, 0.45, 0.35), (659.25, 0.14, 0.55, 0.32)] // C5 -> E5
        case (.gentleChime, .eyeReset):
            notes = [(659.25, 0.0, 0.32, 0.25), (783.99, 0.10, 0.38, 0.22)] // E5 -> G5
        case (.gentleChime, .stretchStart):
            notes = [(440.0, 0.0, 0.40, 0.30), (554.37, 0.12, 0.45, 0.30), (659.25, 0.24, 0.65, 0.28)]
        case (.gentleChime, .phaseSwitch):
            notes = [(587.33, 0.0, 0.26, 0.22), (739.99, 0.08, 0.32, 0.18)] // Soft D5 -> F#5
        case (.gentleChime, .stretchComplete):
            notes = [(587.33, 0.0, 0.35, 0.28), (880.0, 0.12, 0.65, 0.32)]
        case (.gentleChime, .prayerPreReminder):
            notes = [(440.0, 0.0, 0.48, 0.26), (587.33, 0.16, 0.62, 0.26)] // Warm A4 -> D5
        case (.gentleChime, .prayerEntered):
            notes = [(392.0, 0.0, 0.55, 0.28), (587.33, 0.18, 0.60, 0.26), (783.99, 0.36, 0.85, 0.24)] // G4 -> D5 -> G5

        case (.glassBell, .nudge), (.glassBell, .stretchStart):
            notes = [(587.33, 0.0, 0.85, 0.30), (1174.66, 0.0, 0.55, 0.10)]
        case (.glassBell, .eyeReset), (.glassBell, .phaseSwitch):
            notes = [(783.99, 0.0, 0.42, 0.20)]
        case (.glassBell, .stretchComplete):
            notes = [(659.25, 0.0, 0.60, 0.26), (987.77, 0.15, 0.75, 0.24)]
        case (.glassBell, .prayerPreReminder):
            notes = [(523.25, 0.0, 0.75, 0.24), (783.99, 0.14, 0.70, 0.18)]
        case (.glassBell, .prayerEntered):
            notes = [(440.0, 0.0, 0.85, 0.28), (659.25, 0.18, 0.85, 0.22), (880.0, 0.36, 0.95, 0.18)]

        case (.subtleTap, _):
            notes = [(480.0, 0.0, 0.14, 0.24)]

        case (.systemGlass, _):
            return nil
        }

        let totalDuration = (notes.map { $0.start + $0.duration }.max() ?? 0.5) + 0.05
        let frameCount = Int(sampleRate * totalDuration)
        var pcm = [Int16](repeating: 0, count: frameCount)

        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            var sample = 0.0
            for note in notes {
                let localT = t - note.start
                guard localT >= 0 && localT <= note.duration else { continue }
                let attack = min(1.0, localT / 0.015)
                let decay = exp(-localT * (theme == .subtleTap ? 24.0 : 4.5))
                let fundamental = sin(2.0 * .pi * note.freq * localT)
                let harmonic = 0.22 * sin(2.0 * .pi * (note.freq * 2.0) * localT)
                sample += note.amp * attack * decay * (fundamental + harmonic)
            }
            let clamped = max(-0.95, min(0.95, sample))
            pcm[i] = Int16(clamped * Double(Int16.max))
        }

        return encodeWAV(samples: pcm, sampleRate: UInt32(sampleRate))
    }

    private func encodeWAV(samples: [Int16], sampleRate: UInt32) -> Data {
        let dataSize = UInt32(samples.count * MemoryLayout<Int16>.size)
        var data = Data(capacity: 44 + Int(dataSize))

        func appendASCII(_ str: String) {
            data.append(contentsOf: str.utf8)
        }
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendLE(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendLE(UInt32(16))         // PCM chunk size
        appendLE(UInt16(1))          // PCM format
        appendLE(UInt16(1))          // Mono
        appendLE(sampleRate)
        appendLE(sampleRate * 2)     // Byte rate
        appendLE(UInt16(2))          // Block align
        appendLE(UInt16(16))         // Bits per sample
        appendASCII("data")
        appendLE(dataSize)
        for sample in samples {
            appendLE(sample)
        }
        return data
    }
}
