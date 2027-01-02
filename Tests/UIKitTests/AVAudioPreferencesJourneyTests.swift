@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKitPlatform

// A denied stream must not start the device or schedule any work, even when given a start time.
private final class UnavailableAudioPlayer: AVAudioPlayer, @unchecked Sendable {
    override func prepareToPlay() -> Bool { false }
}

private final class UnavailableAudioRecorder: AVAudioRecorder, @unchecked Sendable {
    override func prepareToRecord() -> Bool { false }
}

private final class OptionalAudioDelegate: NSObject, AVAudioPlayerDelegate, AVAudioRecorderDelegate, @unchecked Sendable {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVAudioPreferencesJourneyTests {
    @Test func recordingPermissionsAndInjectionCapabilitiesAreIndependent() async {
        let previous = MediaServicesOverride.media
        let media = FakeMedia()
        media.grants = [.microphone: .granted]
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = previous }
        let granted: Bool = await withCheckedContinuation { done in
            AVAudioSession.sharedInstance().requestRecordPermission { done.resume(returning: $0) }
        }
        let callback: Bool = await withCheckedContinuation { done in
            AVAudioApplication.requestRecordPermission { done.resume(returning: $0) }
        }
        let permitted = await AVAudioApplication.requestRecordPermission()
        #expect(granted && permitted && callback && AVAudioApplication.shared.recordPermission == .granted)
        let injection: AVAudioApplication.MicrophoneInjectionPermission = await withCheckedContinuation { done in
            AVAudioApplication.requestMicrophoneInjectionPermission { done.resume(returning: $0) }
        }
        let asyncInjection = await AVAudioApplication.requestMicrophoneInjectionPermission()
        #expect(injection == .serviceDisabled && asyncInjection == injection)
    }

    @Test func routePreferencesPreserveCapabilitiesAndRejectUnsupportedSources() throws {
        let session = AVAudioSession.sharedInstance()
        let category = session.category
        let mode = session.mode
        let policy = session.routeSharingPolicy
        let options = session.categoryOptions
        let channels = session.preferredOutputNumberOfChannels
        let echo = session.prefersEchoCancelledInput
        let injection = session.preferredMicrophoneInjectionMode
        let multichannel = session.supportsMultichannelContent
        let aggregated = _AudioSessionPreferences.shared.get("aggregated", AVAudioSession.IOType.notSpecified)
        let alerts = session.prefersNoInterruptionsFromSystemAlerts
        let disconnect = session.prefersInterruptionOnRouteDisconnect
        let haptics = session.allowHapticsAndSystemSoundsDuringRecording
        defer {
            try? session.setCategory(category, mode: mode, policy: policy, options: options)
            try? session.setPreferredOutputNumberOfChannels(channels)
            try? session.setPrefersEchoCancelledInput(echo)
            try? session.setPreferredMicrophoneInjectionMode(injection)
            try? session.setSupportsMultichannelContent(multichannel)
            try? session.setAggregatedIOPreference(aggregated)
            try? session.setPrefersNoInterruptionsFromSystemAlerts(alerts)
            try? session.setPrefersInterruptionOnRouteDisconnect(disconnect)
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(haptics)
        }
        try session.setCategory(.playback, options: [.mixWithOthers])
        try session.setMode(.moviePlayback)
        #expect(session.availableCategories.contains(session.category) && session.availableModes.contains(session.mode))
        try session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo, options: [])
        #expect(session.routeSharingPolicy == .longFormVideo && session.categoryOptions.isEmpty)
        #expect(AVAudioSession.InterruptionOptions(rawValue: 1) == .shouldResume)
        #expect(!session.isOtherAudioPlaying && !session.secondaryAudioShouldBeSilencedHint)
        #expect((0...1).contains(session.outputVolume) && session.sampleRate > 0 && session.ioBufferDuration > 0)
        #expect(session.inputLatency >= 0 && session.outputLatency >= 0 && session.isInputAvailable)
        #expect(session.outputNumberOfChannels == 2 && session.maximumOutputNumberOfChannels > 0)
        try session.setPreferredOutputNumberOfChannels(1)
        #expect(throws: NSError.self) { try session.setPreferredOutputNumberOfChannels(-1) }
        #expect(session.preferredOutputNumberOfChannels == 1)
        try session.setSupportsMultichannelContent(true)
        try session.setAggregatedIOPreference(.aggregated)
        #expect(session.supportsMultichannelContent && session.supportedOutputChannelLayouts.isEmpty)
        try session.setPrefersEchoCancelledInput(true)
        try session.setPreferredMicrophoneInjectionMode(.spokenAudio)
        #expect(session.prefersEchoCancelledInput && !session.isEchoCancelledInputAvailable && !session.isEchoCancelledInputEnabled)
        #expect(session.preferredMicrophoneInjectionMode == .spokenAudio && !session.isMicrophoneInjectionAvailable)
        try session.setPrefersNoInterruptionsFromSystemAlerts(true)
        try session.setPrefersInterruptionOnRouteDisconnect(true)
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        #expect(session.prefersNoInterruptionsFromSystemAlerts && session.prefersInterruptionOnRouteDisconnect)
        #expect(session.allowHapticsAndSystemSoundsDuringRecording)
        let source = AVAudioSessionDataSourceDescription(id: 1, name: "Front")
        #expect(AVAudioSession.Location(rawValue: "Upper") == .upper)
        #expect(AVAudioSession.Orientation(rawValue: "Top") == .top)
        #expect(throws: NSError.self) { try source.setPreferredPolarPattern(.init(rawValue: "Stereo")) }
        try source.setPreferredPolarPattern(nil)
        #expect(session.inputDataSource == nil && session.outputDataSource == nil && session.outputDataSources == nil)
        #expect(throws: NSError.self) { try session.setOutputDataSource(source) }
        try session.setOutputDataSource(nil)
        let output = try #require(session.currentRoute.outputs.first)
        #expect(output.selectedDataSource == nil && output.preferredDataSource == nil)
        #expect(throws: NSError.self) { try output.setPreferredDataSource(source) }
        try output.setPreferredDataSource(nil)
    }

    @Test func failedStreamPreparationLeavesPlayersAndRecordersIdle() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 80))
        samples.frameLength = 80
        do {
            let wave = try AVAudioFile(forWriting: url, settings: format.settings)
            try wave.write(from: samples)
        }
        let delegate = OptionalAudioDelegate()
        let player = try UnavailableAudioPlayer(contentsOfURL: url)
        let hinted = try AVAudioPlayer(contentsOfURL: url, fileTypeHint: AVFileType.wav.rawValue)
        player.delegate = delegate
        #expect(player.format.channelCount == 1 && hinted.format.sampleRate == 8000)
        #expect(player.settings[AVNumberOfChannelsKey] as? NSNumber == 1)
        player.enableRate = true
        player.rate = 10
        player.pan = -3
        player.setVolume(0.25, fadeDuration: 0)
        #expect(player.rate == 2 && player.pan == -1 && player.volume == 0.25)
        #expect(!player.play(atTime: player.deviceCurrentTime + 1))
        player.pause()
        player.stop()
        player.updateMeters()
        #expect(!player.isPlaying && player.averagePower(forChannel: 0) <= player.peakPower(forChannel: 0))
        delegate.audioPlayerDecodeErrorDidOccur(player, error: AVError(.unknown))
        delegate.audioPlayerDidFinishPlaying(player, successfully: false)
        let recorder = try UnavailableAudioRecorder(URL: url, format: format)
        let configured = try AVAudioRecorder(URL: url, settings: format.settings)
        #expect(configured.format.channelCount == recorder.format.channelCount)
        recorder.delegate = delegate
        let target = recorder.deviceCurrentTime + 1
        #expect(!recorder.record(forDuration: 1))
        #expect(!recorder.record(atTime: target))
        #expect(!recorder.record(atTime: target, forDuration: 1))
        recorder.pause()
        recorder.updateMeters()
        #expect(!recorder.isRecording && recorder.currentTime == 0)
        #expect(recorder.averagePower(forChannel: 0) <= recorder.peakPower(forChannel: 0))
        delegate.audioRecorderEncodeErrorDidOccur(recorder, error: AVError(.unknown))
        delegate.audioRecorderDidFinishRecording(recorder, successfully: false)
        #expect(recorder.deleteRecording() && !FileManager.default.fileExists(atPath: url.path))
    }
}
}
