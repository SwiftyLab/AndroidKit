@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKit
import UIKitPlatform

private final class OptionalSpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVSpeechCaptionJourneyTests {
    @Test func speechCopiesCarryVoiceAndMarkerTimingThroughOfflineRendering() async throws {
        let old = SpeechSynthesisOverride.service
        SpeechSynthesisOverride.service = RecordingSpeech()
        defer { SpeechSynthesisOverride.service = old }
        let voice = try #require(AVSpeechSynthesisVoice(language: "en-US"))
        #expect(voice.gender == .unspecified && voice.language == "en-US")
        let traits = AVSpeechSynthesisVoice.Traits(rawValue: 3)
        #expect(traits == [.isPersonalVoice, .isNoveltyVoice] && voice.voiceTraits.intersection(traits).isEmpty)
        let format = try #require(AVAudioFormat(settings: voice.audioFileSettings))
        #expect(format.channelCount == 1 && format.commonFormat == .pcmFormatInt16)
        let provider = AVSpeechSynthesisProviderVoice(name: "Narrator", identifier: "fixture.reader", primaryLanguages: ["en-US"],
                                                       supportedLanguages: ["en-US", "en-GB"])
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        #expect(provider.primaryLanguages == ["en-US"] && provider.supportedLanguages.contains("en-GB"))
        #expect(!AVSpeechSynthesizer.availableVoicesDidChangeNotification.rawValue.isEmpty)
        let status: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus = await withCheckedContinuation { done in
            AVSpeechSynthesizer.requestPersonalVoiceAuthorization { done.resume(returning: $0) }
        }
        let asyncStatus = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization()
        #expect(status == .unsupported && asyncStatus == status)
        let parsed = try #require(AVSpeechUtterance(SSMLRepresentation: "<speak>Turn<break/>left</speak>"))
        let utterance = AVSpeechUtterance(attributedString: NSAttributedString(string: parsed.speechString))
        utterance.voice = voice
        utterance.pitchMultiplier = 1.25
        let copy = try #require(utterance.copy(with: nil) as? AVSpeechUtterance)
        utterance.pitchMultiplier = 0.75
        #expect(copy.speechString == "Turn left" && copy.voice === voice && copy.pitchMultiplier == 1.25)
        let range = NSRange(location: 0, length: 9)
        let markers = [
            AVSpeechSynthesisMarker(sentenceRange: range, atByteSampleOffset: 0),
            AVSpeechSynthesisMarker(paragraphRange: range, atByteSampleOffset: 0),
            AVSpeechSynthesisMarker(phonemeString: "t", atByteSampleOffset: 2),
            AVSpeechSynthesisMarker(bookmarkName: "turn", atByteSampleOffset: 4)
        ]
        let copies = try markers.map { try #require($0.copy(with: nil) as? AVSpeechSynthesisMarker) }
        #expect(copies.map(\.mark) == [.sentence, .paragraph, .phoneme, .bookmark])
        #expect(copies[0].textRange == range && copies[2].phoneme == "t" && copies[3].bookmarkName == "turn")
        #expect(copies.map(\.byteSampleOffset) == [0, 0, 2, 4])
        let delegate = OptionalSpeechDelegate()
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = delegate
        delegate.speechSynthesizer(synthesizer, didStart: copy)
        delegate.speechSynthesizer(synthesizer, willSpeakRangeOfSpeechString: range, utterance: copy)
        delegate.speechSynthesizer(synthesizer, didPause: copy)
        delegate.speechSynthesizer(synthesizer, didContinue: copy)
        let frames: Int = await withCheckedContinuation { done in
            var count = 0
            synthesizer.write(copy, toBufferCallback: { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
                    done.resume(returning: count)
                    return
                }
                count += Int(pcm.frameLength)
            })
        }
        delegate.speechSynthesizer(synthesizer, didFinish: copy)
        delegate.speechSynthesizer(synthesizer, didCancel: utterance)
        #expect(frames == 2205 && !synthesizer.isSpeaking && !synthesizer.isPaused)
    }

    @Test func captionWarningsDescribeTheExactTrimAndFrameSnap() async throws {
        let second = CMTime(value: 1, timescale: 1)
        let span = CMTimeRange(start: second, duration: second)
        let original = CMTimeRange(start: .zero, duration: CMTime(value: 5, timescale: 2))
        let caption = AVMutableCaption("First stop", timeRange: original)
        let region = AVMutableCaptionRegion(identifier: "top")
        region.origin = AVCaptionRegion.appleITTTop.origin
        region.size = AVCaptionRegion.appleITTTop.size
        region.writingMode = AVCaptionRegion.appleITTTop.writingMode
        caption.region = region
        caption.animation = .characterReveal
        #expect(caption.region?.origin == region.origin && caption.region?.size == region.size)
        #expect(caption.region?.writingMode == region.writingMode)
        let group = AVCaptionGroup(timeRange: span)
        #expect(group.captions.isEmpty && group.timeRange == span)
        let renderer = AVCaptionRenderer()
        renderer.captions = [caption]
        let scene = try #require(renderer.captionSceneChanges(in: span).first)
        #expect(scene.timeRange == span && scene.hasActiveCaptions && scene.needsPeriodicRefresh)
        let sample = AVCaptionRenderer.captionPreview(forProfileID: "default", extendedLanguageTag: "en",
                                                       renderSize: CGSize(width: 640, height: 360))
        #expect(sample.length > 0 && sample.attribute(.font, at: 0, effectiveRange: nil) != nil)
        let key = AVCaptionSettingsKey(rawValue: AVCaptionSettingsKey.timeCodeFrameDuration.rawValue)
        let settings: [AVCaptionSettingsKey: Any] = [key: second]
        let validator = AVCaptionConversionValidator(captions: [caption], timeRange: span, conversionSettings: settings)
        #expect(validator.status == .unknown && validator.captions.first === caption && validator.timeRange == span)
        await withCheckedContinuation { done in
            validator.validateCaptionConversion { if $0 == nil { done.resume() } }
        }
        #expect(validator.status == .completed && validator.warnings.count == 1)
        let warning = try #require(validator.warnings.first)
        let type = AVCaptionConversionWarning.WarningType(rawValue: warning.warningType.rawValue)
        #expect(type == .excessMediaData && warning.rangeOfCaptions == NSRange(location: 0, length: 1))
        let trim = try #require(warning.adjustment as? AVCaptionConversionTimeRangeAdjustment)
        #expect(AVCaptionConversionAdjustment.AdjustmentType(rawValue: trim.adjustmentType.rawValue) == .timeRange)
        #expect(trim.startTimeOffset == second && trim.durationOffset.seconds == -1.5)
        let conformer = AVCaptionFormatConformer(conversionSettings: settings)
        let aligned = try conformer.conformedCaption(for: caption)
        #expect(aligned.timeRange.end.seconds == 3 && caption.timeRange == original)
        let stopped = AVCaptionConversionValidator(captions: [], timeRange: span, conversionSettings: settings)
        stopped.stopValidating()
        #expect(stopped.status == .stopped && stopped.warnings.isEmpty)
    }
}
}
