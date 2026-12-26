// Speech synthesis on the platform's text-to-speech engine (UIKitPlatform's `SpeechSynthesisService`; on Android,
// `android.speech.tts.TextToSpeech`). The synthesizer keeps its own queue and speaks one utterance at a time, so
// delays, pausing and the delegate's callbacks work as on iOS; pausing stops the engine and continuing speaks the
// rest of the text from the word it was paused at.

import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia
import UIKitPlatform

public let AVSpeechUtteranceMinimumSpeechRate: Float = 0
public let AVSpeechUtteranceMaximumSpeechRate: Float = 1
public let AVSpeechUtteranceDefaultSpeechRate: Float = 0.5
public let AVSpeechSynthesisVoiceIdentifierAlex = "com.apple.speech.synthesis.voice.Alex"
public let AVSpeechSynthesisIPANotationAttribute = "AVSpeechSynthesisIPANotationAttribute"

/// Where pausing or stopping takes effect.
public enum AVSpeechBoundary: Int, @unchecked Sendable {
    case immediate = 0
    case word = 1
}

public enum AVSpeechSynthesisVoiceQuality: Int, @unchecked Sendable {
    case `default` = 1
    case enhanced = 2
    case premium = 3
}

public enum AVSpeechSynthesisVoiceGender: Int, @unchecked Sendable {
    case unspecified = 0
    case male = 1
    case female = 2
}

/// A voice of the platform's speech engine.
open class AVSpeechSynthesisVoice: NSObject, @unchecked Sendable {
    public struct Traits: OptionSet, Hashable, @unchecked Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let isNoveltyVoice = Traits(rawValue: 1 << 0)
        public static let isPersonalVoice = Traits(rawValue: 1 << 1)
    }

    /// The engine's name for the voice; empty for a voice that only names a language, which lets the engine choose.
    open private(set) var identifier: String
    open private(set) var name: String
    open private(set) var language: String
    open private(set) var quality: AVSpeechSynthesisVoiceQuality
    open var gender: AVSpeechSynthesisVoiceGender { .unspecified }
    open var voiceTraits: Traits { [] }

    /// The format `AVSpeechSynthesizer.write(_:toBufferCallback:)` produces: Android's engines synthesize 16-bit mono
    /// PCM, usually at 22.05 kHz or 24 kHz.
    open var audioFileSettings: [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 22050.0, AVNumberOfChannelsKey: 1,
         AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
         AVLinearPCMIsNonInterleaved: false]
    }

    init(identifier: String, language: String, quality: AVSpeechSynthesisVoiceQuality) {
        self.identifier = identifier
        self.language = language
        self.quality = quality
        name = Self.displayName(language)
        super.init()
    }

    convenience init(_ info: SpeechVoiceInfo) {
        self.init(identifier: info.identifier, language: info.language, quality: info.quality >= 400 ? .enhanced : .default)
    }

    /// The voice for a language ("en-US", or "en" for any English voice); the current language's for nil. Before
    /// the engine has listed its voices (it starts asynchronously), this is a voice that only names the language.
    public convenience init?(language languageCode: String?) {
        let code = (languageCode ?? Self.currentLanguageCode()).replacingOccurrences(of: "_", with: "-")
        let voices = Self._engineVoices
        guard !voices.isEmpty else {
            guard !code.isEmpty else { return nil }
            self.init(identifier: "", language: code, quality: .default)
            return
        }
        let lower = code.lowercased()
        let exact = voices.filter { $0.language.lowercased() == lower }
        let prefix = voices.filter { $0.language.lowercased().hasPrefix(lower + "-") || $0.language.lowercased() == lower.split(separator: "-").first.map(String.init) }
        guard let match = (exact.isEmpty ? prefix : exact).max(by: { $0.quality < $1.quality }) ?? exact.first ?? prefix.first else { return nil }
        self.init(match)
    }

    public convenience init?(identifier: String) {
        guard let info = Self._engineVoices.first(where: { $0.identifier == identifier }) else { return nil }
        self.init(info)
    }

    open class func speechVoices() -> [AVSpeechSynthesisVoice] { _engineVoices.map { AVSpeechSynthesisVoice($0) } }

    /// The engine's language, else the device's, as a BCP 47 tag.
    open class func currentLanguageCode() -> String {
        if let language = SpeechSynthesisOverride.current?.defaultLanguage, !language.isEmpty { return language }
        let current = Locale.current
        if let language = current.language.languageCode?.identifier {
            if let region = current.region?.identifier { return "\(language)-\(region)" }
            return language
        }
        return "en-US"
    }

    static var _engineVoices: [SpeechVoiceInfo] { SpeechSynthesisOverride.current?.voices ?? [] }

    static func displayName(_ language: String) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: language.replacingOccurrences(of: "-", with: "_")) ?? language
    }

    open override var description: String { "\(type(of: self)) \(identifier) language: \(language) quality: \(quality.rawValue)" }
}

/// A voice an app's speech synthesis provider extension offers.
open class AVSpeechSynthesisProviderVoice: NSObject, @unchecked Sendable {
    open private(set) var name: String
    open private(set) var identifier: String
    open private(set) var primaryLanguages: [String]
    open private(set) var supportedLanguages: [String]
    open var voiceSize: Int64 = 0
    open var version: String = ""
    open var gender: AVSpeechSynthesisVoiceGender = .unspecified
    open var age: Int = 0

    public init(name: String, identifier: String, primaryLanguages: [String], supportedLanguages: [String]) {
        self.name = name
        self.identifier = identifier
        self.primaryLanguages = primaryLanguages
        self.supportedLanguages = supportedLanguages
        super.init()
    }

    /// Asks the system to reload provider voices. Android has no speech synthesis provider extensions, so it does
    /// nothing.
    open class func updateSpeechVoices() {}
}

/// Text to speak, and how.
open class AVSpeechUtterance: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var speechString: String
    open private(set) var attributedSpeechString: NSAttributedString
    open var voice: AVSpeechSynthesisVoice?
    /// 0 (slowest) to 1 (fastest); 0.5 is normal speech.
    open var rate: Float = AVSpeechUtteranceDefaultSpeechRate {
        didSet { rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate) }
    }
    /// 0.5 to 2; 1 is the voice's own pitch.
    open var pitchMultiplier: Float = 1 { didSet { pitchMultiplier = min(max(pitchMultiplier, 0.5), 2) } }
    open var volume: Float = 1 { didSet { volume = min(max(volume, 0), 1) } }
    open var preUtteranceDelay: TimeInterval = 0
    open var postUtteranceDelay: TimeInterval = 0
    open var prefersAssistiveTechnologySettings = false

    public init(string: String) {
        speechString = string
        attributedSpeechString = NSAttributedString(string: string)
        super.init()
    }

    public init(attributedString string: NSAttributedString) {
        speechString = string.string
        attributedSpeechString = string
        super.init()
    }

    /// An utterance from SSML: the text inside a `<speak>` element, without its markup (Android's engines get plain
    /// text, so prosody, breaks and phonemes aren't applied). Nil when the string isn't a `<speak>` document.
    public convenience init?(ssmlRepresentation string: String) {
        guard let text = Self.plainText(ssml: string) else { return nil }
        self.init(string: text)
    }

    @available(*, deprecated, renamed: "init(ssmlRepresentation:)")
    public convenience init?(SSMLRepresentation string: String) {
        self.init(ssmlRepresentation: string)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVSpeechUtterance(attributedString: attributedSpeechString)
        copy.voice = voice
        copy.rate = rate
        copy.pitchMultiplier = pitchMultiplier
        copy.volume = volume
        copy.preUtteranceDelay = preUtteranceDelay
        copy.postUtteranceDelay = postUtteranceDelay
        copy.prefersAssistiveTechnologySettings = prefersAssistiveTechnologySettings
        return copy
    }

    static func plainText(ssml: String) -> String? {
        let trimmed = ssml.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: "<speak", options: [.caseInsensitive]) != nil, trimmed.hasSuffix(">") else { return nil }
        var text = ""
        var inTag = false
        var tag = ""
        for c in trimmed {
            if inTag {
                if c == ">" {
                    inTag = false
                    // Breaks and block elements separate words.
                    let name = tag.drop(while: { $0 == "/" }).prefix(while: { $0.isLetter }).lowercased()
                    if ["break", "p", "s"].contains(name), text.last.map({ !$0.isWhitespace }) ?? false { text.append(" ") }
                } else {
                    tag.append(c)
                }
            } else if c == "<" {
                inTag = true
                tag = ""
            } else {
                text.append(c)
            }
        }
        guard !inTag else { return nil }
        for (entity, value) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A point in synthesized speech: a word, sentence, paragraph, phoneme or bookmark, and where its audio starts.
open class AVSpeechSynthesisMarker: NSObject, NSCopying, @unchecked Sendable {
    public enum Mark: Int, @unchecked Sendable {
        case phoneme = 0
        case word = 1
        case sentence = 2
        case paragraph = 3
        case bookmark = 4
    }

    open var mark: Mark
    open var textRange: NSRange
    open var byteSampleOffset: Int
    open var bookmarkName: String = ""
    open var phoneme: String = ""

    public init(markerType type: Mark, forTextRange range: NSRange, atByteSampleOffset byteSampleOffset: Int) {
        mark = type
        textRange = range
        self.byteSampleOffset = byteSampleOffset
        super.init()
    }

    public convenience init(wordRange range: NSRange, atByteSampleOffset byteSampleOffset: Int) {
        self.init(markerType: .word, forTextRange: range, atByteSampleOffset: byteSampleOffset)
    }

    public convenience init(sentenceRange range: NSRange, atByteSampleOffset byteSampleOffset: Int) {
        self.init(markerType: .sentence, forTextRange: range, atByteSampleOffset: byteSampleOffset)
    }

    public convenience init(paragraphRange range: NSRange, atByteSampleOffset byteSampleOffset: Int) {
        self.init(markerType: .paragraph, forTextRange: range, atByteSampleOffset: byteSampleOffset)
    }

    public convenience init(phonemeString phoneme: String, atByteSampleOffset byteSampleOffset: Int) {
        self.init(markerType: .phoneme, forTextRange: NSRange(location: NSNotFound, length: 0), atByteSampleOffset: byteSampleOffset)
        self.phoneme = phoneme
    }

    public convenience init(bookmarkName mark: String, atByteSampleOffset byteSampleOffset: Int) {
        self.init(markerType: .bookmark, forTextRange: NSRange(location: NSNotFound, length: 0), atByteSampleOffset: byteSampleOffset)
        bookmarkName = mark
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVSpeechSynthesisMarker(markerType: mark, forTextRange: textRange, atByteSampleOffset: byteSampleOffset)
        copy.bookmarkName = bookmarkName
        copy.phoneme = phoneme
        return copy
    }
}

public protocol AVSpeechSynthesizerDelegate: NSObjectProtocol {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                           utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeak marker: AVSpeechSynthesisMarker, utterance: AVSpeechUtterance)
}

extension AVSpeechSynthesizerDelegate {
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                                  utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeak marker: AVSpeechSynthesisMarker,
                                  utterance: AVSpeechUtterance) {}
}

/// Speaks utterances, one after another, on the platform's speech engine. Use it on the main thread.
open class AVSpeechSynthesizer: NSObject, @unchecked Sendable {
    public typealias BufferCallback = (AVAudioBuffer) -> Void
    public typealias MarkerCallback = ([AVSpeechSynthesisMarker]) -> Void

    public enum PersonalVoiceAuthorizationStatus: UInt, @unchecked Sendable {
        case notDetermined = 0
        case denied = 1
        case unsupported = 2
        case authorized = 3
    }

    public class var availableVoicesDidChangeNotification: NSNotification.Name {
        NSNotification.Name("AVSpeechSynthesisAvailableVoicesDidChangeNotification")
    }

    open weak var delegate: (any AVSpeechSynthesizerDelegate)?
    /// Android's engine plays on its own audio stream, whatever this says.
    open var usesApplicationAudioSession = true
    /// Android can't mix speech into a call's uplink; this is kept but has no effect.
    open var mixToTelephonyUplink = false
    /// The channels of the session's current route that speech plays on, replicated to each: the speech is
    /// synthesized and played on those channels of their port's device. Nil (the default) speaks on the engine's
    /// own output.
    open var outputChannels: [AVAudioSessionChannelDescription]?
    /// The player of an utterance spoken on `outputChannels`.
    private var channelPlayer: AVAudioPlayer?
    private var channelFile: String?

    private var queue: [AVSpeechUtterance] = []
    private var current: AVSpeechUtterance?
    /// Where in the current utterance's text (UTF-16) the engine's text starts, after a pause.
    private var base = 0
    /// The start of the word last reported, where a pause resumes.
    private var wordStart = 0
    private var paused = false
    private var pendingPause = false
    private var pendingStop = false
    /// Bumped whenever what the engine is doing is abandoned, so its late events are ignored.
    private var generation = 0

    public override init() {
        super.init()
        AVSpeechSynthesizer.observeVoices()
    }

    open var isSpeaking: Bool { current != nil || !queue.isEmpty }
    open var isPaused: Bool { paused }

    /// Personal Voice is an iOS feature; Android has none.
    open class var personalVoiceAuthorizationStatus: PersonalVoiceAuthorizationStatus { .unsupported }

    open class func requestPersonalVoiceAuthorization(completionHandler handler: @escaping @Sendable (PersonalVoiceAuthorizationStatus) -> Void) {
        DispatchQueue.main.async { handler(.unsupported) }
    }

    open class func requestPersonalVoiceAuthorization() async -> PersonalVoiceAuthorizationStatus { .unsupported }

    /// Queues an utterance; it starts when those before it have finished.
    open func speak(_ utterance: AVSpeechUtterance) {
        queue.append(utterance)
        if current == nil { startNext() }
    }

    @discardableResult
    open func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        guard current != nil || !queue.isEmpty else { return false }
        if boundary == .word, current != nil, !paused {
            queue.removeAll()
            pendingStop = true
            return true
        }
        queue.removeAll()
        cancelCurrent()
        return true
    }

    @discardableResult
    open func pauseSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        guard current != nil, !paused else { return false }
        if boundary == .word {
            pendingPause = true
        } else {
            pauseNow(at: wordStart)
        }
        return true
    }

    @discardableResult
    open func continueSpeaking() -> Bool {
        guard let utterance = current else { return false }
        if pendingPause {
            pendingPause = false
            return true
        }
        guard paused else { return false }
        paused = false
        delegate?.speechSynthesizer(self, didContinue: utterance)
        speakOnEngine(utterance, from: base, announce: false)
        return true
    }

    /// Synthesizes an utterance into buffers instead of speaking it: `AVAudioPCMBuffer`s of 16-bit samples in the
    /// engine's format, then one with no frames to say it's done. The engine renders it in the background, so
    /// this doesn't disturb what the synthesizer is speaking.
    open func write(_ utterance: AVSpeechUtterance, toBufferCallback bufferCallback: @escaping BufferCallback) {
        write(utterance, toBufferCallback: bufferCallback, toMarkerCallback: nil)
    }

    /// Like `write(_:toBufferCallback:)`, also reporting where each word's audio starts. Android's engines don't
    /// report word timing for synthesized files, so the offsets are estimated from each word's position in the text.
    open func write(_ utterance: AVSpeechUtterance, toBufferCallback bufferCallback: @escaping BufferCallback,
                    toMarkerCallback markerCallback: MarkerCallback?) {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("AVSpeechSynthesizer-\(UUID().uuidString).wav").path
        let text = utterance.speechString
        let finish: (Bool) -> Void = { ok in
            defer { try? FileManager.default.removeItem(atPath: path) }
            var format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 22050, channels: 1, interleaved: false)!
            if ok, let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path), commonFormat: .pcmFormatInt16, interleaved: false) {
                format = file.processingFormat
                let total = Int(file.length)
                if let markerCallback {
                    let bytesPerFrame = Int(format.streamDescription.pointee.mBytesPerFrame)
                    let words = Self.wordRanges(text)
                    let length = max(1, (text as NSString).length)
                    markerCallback(words.map {
                        AVSpeechSynthesisMarker(wordRange: $0, atByteSampleOffset: total * $0.location / length * bytesPerFrame)
                    })
                }
                while file.framePosition < file.length,
                      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) {
                    do { try file.read(into: buffer) } catch { break }
                    if buffer.frameLength == 0 { break }
                    bufferCallback(buffer)
                }
            } else {
                markerCallback?([])
            }
            if let end = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 0) { bufferCallback(end) }
        }
        guard let engine = SpeechSynthesisOverride.current,
              engine.synthesize(text: text, voice: Self.voiceID(utterance), language: utterance.voice?.language,
                                rate: Self.engineRate(utterance.rate), pitch: utterance.pitchMultiplier, to: path,
                                onEvent: { event in
                                    switch event {
                                    case .finished: finish(true)
                                    case .failed, .stopped: finish(false)
                                    case .started, .range: break
                                    }
                                })
        else {
            DispatchQueue.main.async { finish(false) }
            return
        }
    }

    // MARK: Engine

    /// iOS's 0...1 (0.5 normal) as Android's speech rate (1 normal): 0 is a quarter speed, 1 four times.
    static func engineRate(_ rate: Float) -> Float {
        rate <= 0.5 ? 0.25 + rate * 1.5 : 1 + (rate - 0.5) * 6
    }

    static func voiceID(_ utterance: AVSpeechUtterance) -> String? {
        guard let id = utterance.voice?.identifier, !id.isEmpty else { return nil }
        return id
    }

    static func wordRanges(_ text: String) -> [NSRange] {
        let units = Array(text.utf16)
        var ranges: [NSRange] = []
        var start: Int?
        for (i, u) in units.enumerated() {
            let space = u == 0x20 || u == 0x0A || u == 0x09 || u == 0x0D
            if !space, start == nil { start = i }
            if space, let s = start {
                ranges.append(NSRange(location: s, length: i - s))
                start = nil
            }
        }
        if let s = start { ranges.append(NSRange(location: s, length: units.count - s)) }
        return ranges
    }

    nonisolated(unsafe) private static var observing = false

    private static func observeVoices() {
        guard !observing, let engine = SpeechSynthesisOverride.current else { return }
        observing = true
        let previous = engine.onVoicesChanged
        engine.onVoicesChanged = {
            previous?()
            NotificationCenter.default.post(name: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil)
        }
    }

    private func startNext() {
        guard !queue.isEmpty else { return }
        let utterance = queue.removeFirst()
        current = utterance
        base = 0
        wordStart = 0
        paused = false
        pendingPause = false
        pendingStop = false
        generation += 1
        let mine = generation
        let begin = { [weak self] in
            guard let self, self.generation == mine else { return }
            self.speakOnEngine(utterance, from: 0, announce: true)
        }
        if utterance.preUtteranceDelay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + utterance.preUtteranceDelay, execute: begin)
        } else {
            begin()
        }
    }

    private func speakOnEngine(_ utterance: AVSpeechUtterance, from offset: Int, announce: Bool) {
        generation += 1
        let mine = generation
        base = offset
        wordStart = offset
        let full = utterance.speechString as NSString
        let text = offset == 0 ? utterance.speechString : full.substring(from: min(offset, full.length))
        let handle: (SpeechEvent) -> Void = { [weak self] event in
            guard let self, self.generation == mine, self.current === utterance else { return }
            self.handle(event, utterance: utterance, announce: announce)
        }
        if let channels = outputChannels, let route = _ChannelRoute(replicatingTo: channels), let engine = SpeechSynthesisOverride.current {
            speakOnChannels(text, route: route, engine: engine, utterance: utterance, generation: mine, handle: handle)
            return
        }
        guard let engine = SpeechSynthesisOverride.current,
              engine.speak(text: text, voice: Self.voiceID(utterance), language: utterance.voice?.language,
                           rate: Self.engineRate(utterance.rate), pitch: utterance.pitchMultiplier, volume: utterance.volume,
                           onEvent: handle)
        else {
            // No engine: report the utterance as spoken, so code waiting for it carries on.
            DispatchQueue.main.async {
                handle(.started)
                handle(.finished)
            }
            return
        }
    }

    /// Speaks `text` on the route's channels: synthesized into a file, then played on them, with each word reported
    /// when playing reaches its share of the audio (the engine doesn't time words in files).
    private func speakOnChannels(_ text: String, route: _ChannelRoute, engine: any SpeechSynthesisService, utterance: AVSpeechUtterance,
                                 generation mine: Int, handle: @escaping (SpeechEvent) -> Void) {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("AVSpeechSynthesizer-\(UUID().uuidString).wav").path
        let play = { [weak self] (ok: Bool) in
            guard let self, self.generation == mine else { try? FileManager.default.removeItem(atPath: path); return }
            guard ok, let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)) else {
                try? FileManager.default.removeItem(atPath: path)
                handle(.failed(code: -1))
                return
            }
            player.volume = utterance.volume
            player._route = route
            player._onFinish = { [weak self] in
                try? FileManager.default.removeItem(atPath: path)
                guard let self, self.generation == mine else { return }
                self.channelPlayer = nil
                self.channelFile = nil
                handle(.finished)
            }
            self.channelPlayer = player
            self.channelFile = path
            guard player.play() else {
                self.stopChannelPlayer()
                handle(.failed(code: -1))
                return
            }
            handle(.started)
            let length = max(1, (text as NSString).length)
            for word in Self.wordRanges(text) {
                let delay = player.duration * Double(word.location) / Double(length)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, self.generation == mine, self.channelPlayer === player else { return }
                    handle(.range(start: word.location, end: word.location + word.length))
                }
            }
        }
        let queued = engine.synthesize(text: text, voice: Self.voiceID(utterance), language: utterance.voice?.language,
                                       rate: Self.engineRate(utterance.rate), pitch: utterance.pitchMultiplier, to: path) { event in
            switch event {
            case .finished: DispatchQueue.main.async { play(true) }
            case .failed, .stopped: DispatchQueue.main.async { play(false) }
            case .started, .range: break
            }
        }
        if !queued { DispatchQueue.main.async { play(false) } }
    }

    private func stopChannelPlayer() {
        channelPlayer?.stop()
        channelPlayer = nil
        if let channelFile { try? FileManager.default.removeItem(atPath: channelFile) }
        channelFile = nil
    }

    private func handle(_ event: SpeechEvent, utterance: AVSpeechUtterance, announce: Bool) {
        switch event {
        case .started:
            if announce { delegate?.speechSynthesizer(self, didStart: utterance) }
        case .range(let start, let end):
            let range = NSRange(location: base + start, length: max(0, end - start))
            if pendingStop {
                pendingStop = false
                cancelCurrent()
                return
            }
            if pendingPause {
                pendingPause = false
                pauseNow(at: range.location)
                return
            }
            wordStart = range.location
            delegate?.speechSynthesizer(self, willSpeakRangeOfSpeechString: range, utterance: utterance)
            delegate?.speechSynthesizer(self, willSpeak: AVSpeechSynthesisMarker(wordRange: range, atByteSampleOffset: 0),
                                        utterance: utterance)
        case .finished:
            if pendingPause {
                // The text ran out before the next word: nothing is left to pause.
                pendingPause = false
            }
            pendingStop = false
            generation += 1
            let mine = generation
            let done = { [weak self] in
                guard let self, self.generation == mine else { return }
                self.current = nil
                self.delegate?.speechSynthesizer(self, didFinish: utterance)
                self.startNext()
            }
            if utterance.postUtteranceDelay > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + utterance.postUtteranceDelay, execute: done)
            } else {
                done()
            }
        case .stopped, .failed:
            cancelCurrent()
        }
    }

    private func pauseNow(at offset: Int) {
        guard let utterance = current else { return }
        generation += 1
        SpeechSynthesisOverride.current?.stop()
        stopChannelPlayer()
        base = offset
        paused = true
        delegate?.speechSynthesizer(self, didPause: utterance)
    }

    private func cancelCurrent() {
        generation += 1
        let utterance = current
        current = nil
        paused = false
        pendingPause = false
        pendingStop = false
        SpeechSynthesisOverride.current?.stop()
        stopChannelPlayer()
        if let utterance { delegate?.speechSynthesizer(self, didCancel: utterance) }
        startNext()
    }
}
