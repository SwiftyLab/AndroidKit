// Text to speech: what AVFoundation's AVSpeechSynthesizer runs on. Additive: a platform that has a speech engine
// conforms to `SpeechSynthesisProviding` (NDKPlatform does, through AndroidJNIServices' `JNISpeech`, which drives
// `android.speech.tts.TextToSpeech` through AndroidKit's SpeechBridge Java helper). `SpeechSynthesisOverride` takes
// precedence, so tests can install a fake.

import Foundation

/// A voice the speech engine has.
public struct SpeechVoiceInfo: Equatable, Sendable {
    /// The engine's name for the voice, which stays the same between launches.
    public var identifier: String
    /// A BCP 47 language tag, such as "en-US".
    public var language: String
    /// Android's quality, 100 (very low) to 500 (very high).
    public var quality: Int
    /// Whether the voice needs the network.
    public var requiresNetwork: Bool

    public init(identifier: String, language: String, quality: Int = 300, requiresNetwork: Bool = false) {
        self.identifier = identifier
        self.language = language
        self.quality = quality
        self.requiresNetwork = requiresNetwork
    }
}

/// What the engine reports about an utterance, on the main thread.
public enum SpeechEvent: Equatable, Sendable {
    case started
    /// It's about to speak the text in this range of UTF-16 offsets.
    case range(start: Int, end: Int)
    case finished
    /// Stopped before the end, by `stop()`.
    case stopped
    case failed(code: Int)
}

public protocol SpeechSynthesisService: AnyObject {
    /// The installed voices; empty until the engine has started.
    var voices: [SpeechVoiceInfo] { get }
    /// The engine's language, as a BCP 47 tag.
    var defaultLanguage: String? { get }
    /// Called once the engine has started and its voices are known.
    var onVoicesChanged: (() -> Void)? { get set }
    /// Speaks `text` now, replacing anything being spoken. `rate` and `pitch` are the engine's (1 is normal);
    /// `volume` is 0...1. Returns false when it couldn't be queued; otherwise `onEvent` gets its progress.
    func speak(text: String, voice: String?, language: String?, rate: Float, pitch: Float, volume: Float,
               onEvent: @escaping (SpeechEvent) -> Void) -> Bool
    /// Synthesizes `text` into a WAVE file at `path` instead of speaking it.
    func synthesize(text: String, voice: String?, language: String?, rate: Float, pitch: Float, to path: String,
                    onEvent: @escaping (SpeechEvent) -> Void) -> Bool
    /// Stops speaking.
    func stop()
}

/// A platform (or its services) with a speech engine.
public protocol SpeechSynthesisProviding: AnyObject {
    var speechSynthesis: (any SpeechSynthesisService)? { get }
}

/// Speaks instantly, for tests: each utterance starts, reports each word and finishes on the next turns of the main
/// queue, and synthesizing writes a short silent file.
public final class RecordingSpeech: SpeechSynthesisService {
    public private(set) var spoken: [String] = []
    public var voices: [SpeechVoiceInfo]
    public var defaultLanguage: String?
    public var onVoicesChanged: (() -> Void)?
    private var generation = 0

    public init(voices: [SpeechVoiceInfo] = [SpeechVoiceInfo(identifier: "en-us-x-test", language: "en-US"),
                                             SpeechVoiceInfo(identifier: "fr-fr-x-test", language: "fr-FR")],
                defaultLanguage: String? = "en-US") {
        self.voices = voices
        self.defaultLanguage = defaultLanguage
    }

    public func speak(text: String, voice: String?, language: String?, rate: Float, pitch: Float, volume: Float,
                      onEvent: @escaping (SpeechEvent) -> Void) -> Bool {
        spoken.append(text)
        generation += 1
        let mine = generation
        var events: [SpeechEvent] = [.started]
        var start: Int?
        let units = Array(text.utf16)
        for (i, u) in units.enumerated() {
            let space = u == 0x20 || u == 0x0A
            if !space, start == nil { start = i }
            if let s = start, space || i == units.count - 1 {
                events.append(.range(start: s, end: space ? i : i + 1))
                start = nil
            }
        }
        events.append(.finished)
        func next(_ rest: ArraySlice<SpeechEvent>) {
            guard let e = rest.first else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == mine else { return }
                onEvent(e)
                next(rest.dropFirst())
            }
        }
        next(events[...])
        return true
    }

    public func synthesize(text: String, voice: String?, language: String?, rate: Float, pitch: Float, to path: String,
                           onEvent: @escaping (SpeechEvent) -> Void) -> Bool {
        // 0.1 s of silence: a WAVE header and 2205 16-bit samples at 22.05 kHz, mono.
        var header = Array("RIFF".utf8) + le(UInt32(36 + 4410)) + Array("WAVEfmt ".utf8) + le(UInt32(16)) + le(UInt16(1)) + le(UInt16(1))
        header += le(UInt32(22050)) + le(UInt32(44100)) + le(UInt16(2)) + le(UInt16(16)) + Array("data".utf8) + le(UInt32(4410))
        let ok = FileManager.default.createFile(atPath: path, contents: Data(header + [UInt8](repeating: 0, count: 4410)))
        DispatchQueue.main.async { onEvent(ok ? .finished : .failed(code: -1)) }
        return ok
    }

    public func stop() { generation += 1 }

    private func le<T: FixedWidthInteger>(_ v: T) -> [UInt8] { withUnsafeBytes(of: v.littleEndian) { Array($0) } }
}

/// A service that takes precedence over the platform's: a fake in tests, or another engine an app installs.
public enum SpeechSynthesisOverride {
    nonisolated(unsafe) public static var service: (any SpeechSynthesisService)?

    /// The override, else the current platform's.
    public static var current: (any SpeechSynthesisService)? {
        service ?? (Platforms.current as? any SpeechSynthesisProviding)?.speechSynthesis
    }
}
