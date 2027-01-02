@testable import AVFoundation
import CoreMedia
import Dispatch
import Foundation
import Testing
import UIKit
import UIKitPlatform

private final class SourceChangeRecorder: NSObject, AVCaptureTimecodeGeneratorDelegate {
    let result: (AVCaptureTimecodeGenerator.SynchronizationStatus, UUID) -> Void

    init(result: @escaping (AVCaptureTimecodeGenerator.SynchronizationStatus, UUID) -> Void) {
        self.result = result
    }

    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, transitionedTo status: AVCaptureTimecodeGenerator.SynchronizationStatus,
                           for source: AVCaptureTimecode.Source) {
        result(status, source.uuid)
    }
    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, didReceiveUpdate timecode: AVCaptureTimecode,
                           from source: AVCaptureTimecode.Source) {}
    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, didUpdateAvailableSources availableSources: [AVCaptureTimecode.Source]) {}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVPlaybackTimingJourneyTests {
    private func seekSynchronously(_ player: AVPlayer, date: Date) {
        player.seek(to: date)
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    @Test func anEmptyQueueReportsUnavailableSeeksWithoutExternalPlayback() async throws {
        let observation = AVPlayer.isObservationEnabled
        AVPlayer.isObservationEnabled = true
        defer { AVPlayer.isObservationEnabled = observation }
        let queue = AVQueuePlayer(playerItem: nil)
        #expect(AVPlayer.isObservationEnabled && queue.items().isEmpty && queue.actionAtItemEnd == .advance)
        #expect(!queue.isExternalPlaybackActive && !AVPlayer.eligibleForHDRPlayback)
        #expect(!queue.isOutputObscuredDueToInsufficientExternalProtection && !queue.audioOutputSuppressedDueToNonMixableAudioRoute)
        let date = Date(timeIntervalSince1970: 1)
        seekSynchronously(queue, date: date)
        let dateSeek: Bool = await withCheckedContinuation { done in
            queue.seek(to: date) { done.resume(returning: $0) }
        }
        let first = await queue.seek(to: CMTime.zero)
        let second = await queue.seek(to: CMTime.zero, toleranceBefore: .zero, toleranceAfter: .zero)
        #expect(!dateSeek && !first && !second)
        queue.playImmediately(atRate: 1)
        queue.cancelPendingPrerolls()
        queue.setRate(0, time: .zero, atHostTime: .zero)
        #expect(queue.currentItem == nil && queue.rate == 0)
        let layer = AVPlayerLayer(player: queue)
        layer.videoGravity = AVLayerVideoGravity("AVLayerVideoGravityResizeAspectFill")
        let copy = AVPlayerLayer(layer: layer)
        let decoded = try #require(AVPlayerLayer(coder: NSCoder()))
        #expect(copy.videoGravity == .resizeAspectFill && decoded.player == nil)
        #expect(AVPlayer.RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonSetRateCalled") == .setRateCalled)
        let legacy: [NSNotification.Name] = [.AVPlayerItemDidPlayToEndTime, .AVPlayerItemFailedToPlayToEndTime,
                                             .AVPlayerItemNewAccessLogEntry, .AVPlayerItemNewErrorLogEntry,
                                             .AVPlayerItemPlaybackStalled, .AVPlayerItemTimeJumped]
        #expect(legacy == [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification,
                           AVPlayerItem.newAccessLogEntryNotification, AVPlayerItem.newErrorLogEntryNotification,
                           AVPlayerItem.playbackStalledNotification, AVPlayerItem.timeJumpedNotification])
        #expect(!legacy.contains(.AVPlayerInterstitialEventMonitorAssetListResponseStatusDidChange))
    }

    @Test func pausedAudioSynchronizerFlushesAtTheChosenSourceBoundary() async throws {
        let boundary = CMTime(value: 3, timescale: 2)
        let boxed = NSValue(CMTime: boundary)
        let span = NSValue(CMTimeRange: CMTimeRange(start: .zero, duration: boundary))
        #expect(span.timeRangeValue.end == boxed.timeValue)
        let renderer = AVSampleBufferAudioRenderer()
        let synchronizer = AVSampleBufferRenderSynchronizer()
        synchronizer.addRenderer(renderer)
        synchronizer.setRate(0, time: boundary, atHostTime: .zero)
        let token = synchronizer.addBoundaryTimeObserver(forTimes: [boxed], queue: .main) {
            Issue.record("A paused renderer must not advance")
        }
        defer { synchronizer.removeTimeObserver(token) }
        let flushed = await renderer.flush(fromSourceTime: boundary)
        #expect(flushed && synchronizer.currentTime() == boundary)
        #expect(AVCaptureAudioDataOutput().sampleBufferCallbackQueue == nil)
        let port = AVAudioSessionPortDescription(portType: AVAudioSession.Port("Speaker"), portName: "Speaker", uid: "speaker")
        let microphone = AVAudioSessionPortDescription(portType: .builtInMic, portName: "Mic", uid: "mic")
        let route = AVAudioSessionRouteDescription(inputs: [microphone], outputs: [port])
        let same = AVAudioSessionRouteDescription(inputs: [microphone], outputs: [port])
        #expect(route.isEqual(same) && route.hash == same.hash && route.outputs.first?.hash == port.hash)
        #expect(!port.hasHardwareVoiceCallProcessing && port.portType == .builtInSpeaker)
        #expect(AVAudioUnit().name.isEmpty)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: file) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let writer = try AVAudioFile(forWriting: file, settings: format.settings)
        #expect(writer.isOpen)
        writer.close()
        #expect(!writer.isOpen)
    }

    @Test func switchingTimecodeSourcesPreservesTheSelectedRate() async throws {
        let generator = AVCaptureTimecodeGenerator()
        let frames = AVCaptureTimecodeGenerator.frameCountSource
        let clock = AVCaptureTimecodeGenerator.realTimeClockSource
        #expect(generator.currentSource === frames && frames.uuid != clock.uuid && frames.displayName != clock.displayName)
        var zero = AVCaptureTimecode()
        zero.frameDuration = generator.timecodeFrameDuration
        #expect(generator.generateInitialTimecode() == zero)
        var observer: SourceChangeRecorder?
        let accepted: Bool = await withCheckedContinuation { done in
            let recorder = SourceChangeRecorder { status, id in
                done.resume(returning: status == .notRequired && id == clock.uuid)
            }
            observer = recorder
            generator.setDelegate(recorder, queue: .main)
            generator.startSynchronization(source: clock)
        }
        #expect(accepted && generator.delegate === observer && generator.delegateCallbackQueue != nil)
        let snapshot = generator.generateInitialTimecode()
        #expect(snapshot.sourceType == .realTimeClock && snapshot.frameDuration == zero.frameDuration)
        generator.setDelegate(nil, queue: nil)
        generator.startSynchronization(source: frames)
        #expect(generator.generateInitialTimecode() == zero)
        let rate = AVFrameRateRange(minFrameRate: 24, maxFrameRate: 60)
        #expect(rate.minFrameRate == 24 && rate.maxFrameRate == 60)
        let source = CMVideoDimensions(width: 1920, height: 1080)
        let encoded = try #require(NSValue(CMVideoDimensions: source))
        #expect(encoded.videoDimensionsValue.width == 1920 && encoded.videoDimensionsValue.height == 1080)
        let dependencies = AVSampleCursorAudioDependencyInfo(audioSampleIsIndependentlyDecodable: true, audioSamplePacketRefreshCount: 2)
        #expect(dependencies.audioSampleIsIndependentlyDecodable.boolValue && dependencies.audioSamplePacketRefreshCount == 2)
        #expect(!AVSampleCursorAudioDependencyInfo().audioSampleIsIndependentlyDecodable.boolValue)
    }

    @Test func storageAndCaptureIdentifiersSurviveArchivalStrings() async {
        let info = StorageVolumeInfo(identifier: "fixture", name: "Removable", path: FileManager.default.temporaryDirectory.path,
                                     freeBytes: 1024, totalBytes: 8192)
        let volume = AVExternalStorageDevice(info: info)
        #expect(volume.reasonsNotRecommendedForCaptureUse.isEmpty && !volume.isNotRecommendedForCaptureUse)
        #expect(volume.displayName == "Removable")
        let callback: Bool = await withCheckedContinuation { done in
            AVExternalStorageDevice.requestAccess { done.resume(returning: $0) }
        }
        let allowed = await AVExternalStorageDevice.requestAccess()
        #expect(allowed && callback)
        #expect(AVMediaType("vide") == .video && AVFileType("public.mpeg-4") == .mp4)
        #expect(AVVideoRange(rawValue: AVVideoRange.sdr.rawValue) == .sdr)
        #expect(AVMediaCharacteristic(AVMediaCharacteristic.visual.rawValue) == .visual)
        #expect(AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset1920x1080") == .preset1920x1080)
        #expect(AVFileTypeProfile(rawValue: "MPEG4AppleHLS") == .mpeg4AppleHLS)
        #expect(AVCaptureSceneMonitoringStatus(rawValue: "AVCaptureSceneMonitoringStatusNotEnoughLight") == .notEnoughLight)
        #expect(AVSpatialCaptureDiscomfortReason(rawValue: "AVSpatialCaptureDiscomfortReasonSubjectTooClose") == .subjectTooClose)
        #expect(AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalDocument") == .document)
        #expect(AVMetadataIdentifier("common/title") == .commonIdentifierTitle && AVMetadataExtraAttributeKey("info") == .info)
        let key = AVMetadataKey("title")
        let space = AVMetadataKeySpace("comn")
        #expect(AVMetadataItem.identifier(forKey: key.rawValue, keySpace: space) == .commonIdentifierTitle)
        #expect(AVContentKeySystem(rawValue: "ClearKeySystem") == .clearKey)
        #expect(AVContentKeySessionServerPlaybackContextOption(rawValue: "ProtocolVersionsKey") == .protocolVersions)
        typealias Reason = AVPlayerIntegratedTimelineSnapshotsOutOfSyncReason
        #expect(Reason(rawValue: "AVPlayerIntegratedTimelineSnapshotsOutOfSyncReasonSegmentsChanged") == .segmentsChanged)
    }
}
}
