@testable import AVFoundation
import Foundation
import Testing
import UIKitPlatform

private final class RejectingVoiceEngine: SpeechSynthesisService {
    let voices = [
        SpeechVoiceInfo(identifier: "reader", language: "en-GB", quality: 200),
        SpeechVoiceInfo(identifier: "reader-hq", language: "en-GB", quality: 500),
    ]
    let defaultLanguage: String? = "en-GB"
    var onVoicesChanged: (() -> Void)?
    var reportsFailure = false

    func speak(text: String, voice: String?, language: String?, rate: Float, pitch: Float, volume: Float,
               onEvent: @escaping (SpeechEvent) -> Void) -> Bool { false }

    func synthesize(text: String, voice: String?, language: String?, rate: Float, pitch: Float, to path: String,
                    onEvent: @escaping (SpeechEvent) -> Void) -> Bool {
        guard reportsFailure else { return false }
        onEvent(.failed(code: -1))
        return true
    }

    func stop() {}
}

private final class SpeechCallbacks: NSObject, AVSpeechSynthesizerDelegate {
    var events: [String] = []
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        events.append("start")
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        events.append("finish")
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        events.append("cancel")
    }
}

extension AVSpeechSynthesizerTests {
    @Suite(.serialized) @MainActor struct SpeechSynthesizerQueueTests {
        private func drain() async {
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        }

        @Test func rejectedUtterancesReleaseQueuedWorkAndRoutedPlayback() async throws {
            try await _SharedStateLock.run { try await checkFailurePaths() }
        }

        private func checkFailurePaths() async throws {
            let saved = SpeechSynthesisOverride.service
            let engine = RejectingVoiceEngine()
            SpeechSynthesisOverride.service = engine
            defer { SpeechSynthesisOverride.service = saved }
            let voice = try #require(AVSpeechSynthesisVoice(language: "en_GB"))
            #expect(voice.identifier == "reader-hq")
            let synth = AVSpeechSynthesizer()
            let listener = SpeechCallbacks()
            synth.delegate = listener
            let phrase = AVSpeechUtterance(string: "Read aloud")
            phrase.voice = voice
            synth.speak(phrase)
            await drain()
            #expect(listener.events == ["start", "finish"])
            #expect(!synth.isSpeaking)

            var frames: [UInt32] = []
            var marks: [Int] = []
            synth.write(phrase, toBufferCallback: { buffer in
                if let pcm = buffer as? AVAudioPCMBuffer { frames.append(pcm.frameLength) }
            }, toMarkerCallback: { marks.append($0.count) })
            await drain()
            #expect(frames == [0] && marks == [0])

            synth.outputChannels = [AVAudioSessionChannelDescription(channelName: "Out", owningPortUID: "4", channelNumber: 1)]
            for failure in [false, true] {
                engine.reportsFailure = failure
                synth.speak(AVSpeechUtterance(string: "Unavailable"))
                await drain()
                #expect(!synth.isSpeaking)
            }
            #expect(listener.events == ["start", "finish", "cancel", "cancel"])
        }
    }
}
