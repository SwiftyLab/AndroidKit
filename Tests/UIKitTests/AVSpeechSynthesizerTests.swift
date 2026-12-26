import Testing
import Foundation
import UIKitPlatform
@testable import AVFoundation

// AVSpeechSynthesizer on UIKitPlatform's RecordingSpeech, which reports each word and the end of each utterance on
// the next turns of the main queue.

private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var events: [String] = []
    var ranges: [NSRange] = []
    var onRange: ((AVSpeechSynthesizer) -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        events.append("start \(utterance.speechString)")
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        events.append("finish \(utterance.speechString)")
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) { events.append("pause") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) { events.append("continue") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        events.append("cancel \(utterance.speechString)")
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                           utterance: AVSpeechUtterance) {
        ranges.append(characterRange)
        onRange?(synthesizer)
    }
}

/// Runs the main queue until `condition` holds (or a second passes).
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}

@Suite(.serialized) @MainActor struct AVSpeechSynthesizerTests {
    let engine = RecordingSpeech()

    init() { SpeechSynthesisOverride.service = engine }

    @Test func speaksQueuedUtterancesInOrder() async {
        defer { SpeechSynthesisOverride.service = nil }
        let synthesizer = AVSpeechSynthesizer()
        let delegate = Delegate()
        synthesizer.delegate = delegate
        synthesizer.speak(AVSpeechUtterance(string: "Hello there"))
        synthesizer.speak(AVSpeechUtterance(string: "Bye"))
        #expect(synthesizer.isSpeaking)
        await waitUntil { delegate.events.count == 4 }
        #expect(delegate.events == ["start Hello there", "finish Hello there", "start Bye", "finish Bye"])
        #expect(delegate.ranges == [NSRange(location: 0, length: 5), NSRange(location: 6, length: 5), NSRange(location: 0, length: 3)])
        #expect(engine.spoken == ["Hello there", "Bye"])
        #expect(!synthesizer.isSpeaking)
    }

    @Test func outputChannelsPlayTheSynthesizedSpeech() async {
        defer { SpeechSynthesisOverride.service = nil }
        let synthesizer = AVSpeechSynthesizer()
        #expect(synthesizer.outputChannels == nil)
        let delegate = Delegate()
        synthesizer.delegate = delegate
        synthesizer.outputChannels = [AVAudioSessionChannelDescription(channelName: "Out 2", owningPortUID: "4", channelNumber: 2)]
        synthesizer.speak(AVSpeechUtterance(string: "Hi you"))
        await waitUntil { delegate.events.count == 2 }
        // Synthesized and played, not spoken by the engine.
        #expect(engine.spoken.isEmpty)
        #expect(delegate.events == ["start Hi you", "finish Hi you"])
        #expect(delegate.ranges.first == NSRange(location: 0, length: 2))
        #expect(!synthesizer.isSpeaking)
    }

    @Test func pauseAtWordAndContinue() async {
        defer { SpeechSynthesisOverride.service = nil }
        let synthesizer = AVSpeechSynthesizer()
        let delegate = Delegate()
        synthesizer.delegate = delegate
        delegate.onRange = { s in
            if delegate.ranges.count == 1 { s.pauseSpeaking(at: .word) }
        }
        synthesizer.speak(AVSpeechUtterance(string: "one two three"))
        await waitUntil { synthesizer.isPaused }
        #expect(synthesizer.isPaused && synthesizer.isSpeaking)
        #expect(delegate.events.last == "pause")
        delegate.onRange = nil
        #expect(synthesizer.continueSpeaking())
        await waitUntil { delegate.events.last == "finish one two three" }
        // It resumes from the word it paused before, and reports ranges in the whole string.
        #expect(engine.spoken == ["one two three", "two three"])
        #expect(delegate.ranges == [NSRange(location: 0, length: 3), NSRange(location: 4, length: 3), NSRange(location: 8, length: 5)])
        #expect(delegate.events == ["start one two three", "pause", "continue", "finish one two three"])
    }

    @Test func stopCancelsEverything() async {
        defer { SpeechSynthesisOverride.service = nil }
        let synthesizer = AVSpeechSynthesizer()
        let delegate = Delegate()
        synthesizer.delegate = delegate
        synthesizer.speak(AVSpeechUtterance(string: "first"))
        synthesizer.speak(AVSpeechUtterance(string: "second"))
        #expect(synthesizer.stopSpeaking(at: .immediate))
        #expect(!synthesizer.isSpeaking)
        #expect(delegate.events == ["cancel first"])
        #expect(!synthesizer.stopSpeaking(at: .immediate))
    }

    @Test func utteranceDefaultsAndClamping() {
        let utterance = AVSpeechUtterance(string: "x")
        #expect(utterance.rate == AVSpeechUtteranceDefaultSpeechRate)
        #expect(utterance.pitchMultiplier == 1 && utterance.volume == 1)
        utterance.rate = 3
        utterance.pitchMultiplier = 0.1
        #expect(utterance.rate == AVSpeechUtteranceMaximumSpeechRate)
        #expect(utterance.pitchMultiplier == 0.5)
        #expect(AVSpeechSynthesizer.engineRate(0.5) == 1)
        #expect(AVSpeechSynthesizer.engineRate(0) == 0.25)
        #expect(AVSpeechSynthesizer.engineRate(1) == 4)
    }

    @Test func ssml() {
        let utterance = AVSpeechUtterance(ssmlRepresentation: "<speak>Hello <break time=\"1s\"/>world &amp; all</speak>")
        #expect(utterance?.speechString == "Hello world & all")
        #expect(AVSpeechUtterance(ssmlRepresentation: "plain text") == nil)
    }

    @Test func voices() {
        defer { SpeechSynthesisOverride.service = nil }
        #expect(AVSpeechSynthesisVoice.speechVoices().map(\.language) == ["en-US", "fr-FR"])
        #expect(AVSpeechSynthesisVoice(language: "fr")?.identifier == "fr-fr-x-test")
        #expect(AVSpeechSynthesisVoice(language: "en-US")?.language == "en-US")
        #expect(AVSpeechSynthesisVoice(language: "ja-JP") == nil)
        #expect(AVSpeechSynthesisVoice(identifier: "en-us-x-test")?.language == "en-US")
        #expect(AVSpeechSynthesisVoice.currentLanguageCode() == "en-US")
        #expect(AVSpeechSynthesizer.personalVoiceAuthorizationStatus == .unsupported)
    }

    @Test func writeProducesBuffers() async {
        defer { SpeechSynthesisOverride.service = nil }
        let synthesizer = AVSpeechSynthesizer()
        var frames: [AVAudioFrameCount] = []
        var markers: [AVSpeechSynthesisMarker] = []
        synthesizer.write(AVSpeechUtterance(string: "two words"), toBufferCallback: { buffer in
            frames.append((buffer as? AVAudioPCMBuffer)?.frameLength ?? 999)
        }, toMarkerCallback: { markers = $0 })
        await waitUntil { frames.last == 0 }
        #expect(frames.reduce(0, +) == 2205)
        #expect(frames.last == 0)
        #expect(markers.map(\.textRange) == [NSRange(location: 0, length: 3), NSRange(location: 4, length: 5)])
        #expect(markers.first?.byteSampleOffset == 0 && markers.last.map { $0.byteSampleOffset > 0 } == true)
    }
}
