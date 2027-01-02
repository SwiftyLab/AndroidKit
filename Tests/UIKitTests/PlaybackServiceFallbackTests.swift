@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKit
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PlaybackServiceFallbackTests {
    @Test func withoutMediaServicesDiscoveryIsEmptyAndLanguageSelectionStillWorks() throws {
        let platform = Platforms.current
        let capture = CaptureServicesOverride.capture
        let speech = SpeechSynthesisOverride.service
        Platforms.current = HeadlessPlatform(fontDirectories: ["build/fonts"])
        CaptureServicesOverride.capture = nil
        SpeechSynthesisOverride.service = nil
        defer {
            SpeechSynthesisOverride.service = speech
            CaptureServicesOverride.capture = capture
            Platforms.current = platform
        }
        let discovery = try #require(AVExternalStorageDeviceDiscoverySession.shared)
        #expect(discovery.externalStorageDevices.isEmpty)
        #expect(AVSpeechSynthesisVoice.speechVoices().isEmpty)
        #expect(AVSpeechSynthesisVoice(identifier: "unknown") == nil)
        let french = try #require(AVSpeechSynthesisVoice(language: "fr_CA"))
        #expect(french.language == "fr-CA")
        #expect(french.identifier.isEmpty)
        #expect(french.quality == .default)
    }

    @Test func effectsRecoverWhenAStreamSuppliesItsChannelCountAfterTheFirstRender() throws {
        let mono = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 8000,
                                             channels: 1, interleaved: true))
        var description = mono.streamDescription.pointee
        description.mChannelsPerFrame = 0
        let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Mono))
        let pending = try #require(AVAudioFormat(streamDescription: &description, channelLayout: layout))
        let initial = try #require(AVAudioPCMBuffer(pcmFormat: pending, frameCapacity: 16))
        let delay = AVAudioUnitDelay()
        let distortion = AVAudioUnitDistortion()
        let pitch = AVAudioUnitTimePitch()
        delay._process(initial, frames: 0, rate: 8000)
        distortion._process(initial, frames: 0, rate: 8000)
        var pulls = 0
        pitch._renderTimed(into: initial, frames: 0) { _ in pulls += 1; return nil }
        #expect(pulls == 0 && initial.frameLength == 0)

        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16))
        output.frameLength = 16
        let samples = try #require(output.floatChannelData)[0]
        for i in 0..<16 { samples[i] = 1 }
        pitch._renderTimed(into: output, frames: 16) { _ in pulls += 1; return nil }
        #expect(pulls == 1)
        #expect((0..<16).allSatisfy { samples[$0] == 0 })
        delay._process(output, frames: 16, rate: 8000)
        distortion._process(output, frames: 16, rate: 8000)
        #expect((0..<16).allSatisfy { samples[$0].isFinite })
    }
}
}

extension SharedStateTests.PlaybackServiceFallbackTests {
    @Test func compositionDiscardsUnidentifiedAndInvalidSourcesBeforeDeduplicatingVideoFormats() throws {
        let track = AVCompositionTrack(composition: nil, trackID: 44, mediaType: .video)
        var info = _TrackInfo()
        info.mediaType = .video
        info.naturalSize = CGSize(width: 80, height: 40)
        func add(_ source: _TrackInfo) {
            let start = CMTime(value: Int64(track._editList.edits.count), timescale: 1)
            let range = CMTimeRange(start: start, duration: CMTime(value: 1, timescale: 1))
            track._editList.edits.append(_Edit(source: range, target: range, sourceInfo: source))
        }
        add(info)
        info.codec = "avc1"
        info.naturalSize.width = -1
        add(info)
        #expect(track._formatDescriptions().isEmpty)
        info.naturalSize.width = 80
        add(info)
        add(info)
        let descriptions = track._formatDescriptions()
        try #require(descriptions.count == 1)
        #expect(descriptions[0].dimensions.width == 80)
        #expect(descriptions[0].dimensions.height == 40)
    }

    @Test func invalidTextInOneMediaFieldDoesNotConsumeTheNextIdentifier() {
        var reader = _Bytes(Data([0x66, 0xFF, 0x6F] + Array("moov".utf8)))
        let name = reader.string(3)
        #expect(name == "f\u{FFFD}o")
        #expect(reader.fourCC() == "moov")
        #expect(reader.remaining == 0)
    }

    @Test func mixerDefaultsToHardwareWhenConnectingDownstreamBeforeInputs() throws {
        let engine = AVAudioEngine()
        let outputMixer = AVAudioMixerNode()
        let inputMixer = AVAudioMixerNode()
        engine.attach(outputMixer)
        engine.attach(inputMixer)
        engine.connect(outputMixer, to: engine.outputNode, format: nil)
        let hardware = engine._hardwareFormat
        #expect(outputMixer.outputFormat(forBus: 0).sampleRate == hardware.sampleRate)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let mono = try #require(AVAudioFormat(standardFormatWithSampleRate: 12000, channels: 1))
        engine.connect(player, to: inputMixer, format: mono)
        #expect(inputMixer.outputFormat(forBus: 0).sampleRate == 12000)
        engine.connect(inputMixer, to: outputMixer, format: nil)
        #expect(outputMixer.inputFormat(forBus: 0).channelCount == 1)
        #expect(outputMixer.outputFormat(forBus: 0).sampleRate == hardware.sampleRate)
        #expect(engine.outputConnectionPoints(for: inputMixer, outputBus: 0).first?.node === outputMixer)
    }

    @Test func focusFallsBackToTheManualPositionWhileNoFrameIsAvailable() throws {
        var camera = FakeCapture.back
        camera.hasManualSensor = true
        // The camera is listed, so the device can be locked for configuration.
        let savedCapture = CaptureServicesOverride.capture
        CaptureServicesOverride.capture = FakeCapture([camera])
        defer { CaptureServicesOverride.capture = savedCapture }
        let device = AVCaptureDevice(camera: camera)
        #expect(device.lensPosition == 1)
        try device.lockForConfiguration()
        device.setFocusModeLocked(lensPosition: 0.25, completionHandler: nil)
        device.unlockForConfiguration()
        #expect(device.focusMode == .locked)
        #expect(abs(device.lensPosition - 0.25) < 0.001)
        let session = AVCaptureSession()
        let preview = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        preview.setSessionWithNoConnection(nil)
        preview._previewingChanged()
        #expect(!preview.isPreviewing && preview.session == nil && preview.connection == nil)
    }
}

private final class DecliningRenderEngine: AVAudioEngine, @unchecked Sendable {
    override func renderOffline(_ numberOfFrames: AVAudioFrameCount, to buffer: AVAudioPCMBuffer) throws -> AVAudioEngineManualRenderingStatus {
        throw NSError(domain: "example.render", code: 37)
    }
}

private final class MissingInputListSession: AVAudioSession, @unchecked Sendable {
    override var availableInputs: [AVAudioSessionPortDescription]? { nil }
}

extension SharedStateTests.PlaybackServiceFallbackTests {
    @Test func manualRenderingMapsExternalFailuresWithoutWritingOutputSamples() throws {
        let engine = DecliningRenderEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 24)
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 24))
        output.frameLength = 24
        let samples = try #require(output.floatChannelData)[0]
        samples[0] = 0.625
        try engine.start()
        defer { engine.stop() }
        var status: OSStatus = 0
        let result = engine.manualRenderingBlock(24, output.mutableAudioBufferList, &status)
        #expect(result == .error)
        #expect(status == -50)
        #expect(samples[0] == 0.625)
    }

    @Test func missingAudioInputListRejectsThePortWithoutChangingPreferences() throws {
        let session = MissingInputListSession()
        let before = session.preferredInput
        let microphone = try #require(AVAudioSessionRouteDescription.builtIn.inputs.first)
        do {
            try session.setPreferredInput(microphone)
            Issue.record("An unavailable microphone became the preferred input")
        } catch {
            #expect((error as NSError).domain == NSOSStatusErrorDomain)
            #expect((error as NSError).code == -50)
        }
        #expect(session.preferredInput === before)
    }
}
