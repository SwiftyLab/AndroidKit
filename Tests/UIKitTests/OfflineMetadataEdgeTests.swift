@testable import UIKit
@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct OfflineMetadataEdgeTests {
        private final class ExternalMixSettings: AVAudioMixInputParameters, @unchecked Sendable {
            override func copy(with zone: NSZone? = nil) -> Any { NSNull() }
        }

        private final class ExternalCaption: AVCaption, @unchecked Sendable {
            override func copy(with zone: NSZone? = nil) -> Any { NSNull() }
        }

        @Test func rendererAndMixRetainUsableInputsWhenAProviderCannotCopyThem() throws {
            let settings = ExternalMixSettings()
            let editable = AVMutableAudioMixInputParameters()
            editable.trackID = 42
            let mix = AVMutableAudioMix(inputParameters: [settings, editable])
            editable.trackID = 43
            let snapshot = try #require(mix.copy(with: nil) as? AVAudioMix)
            #expect(mix.inputParameters.first === settings && snapshot.inputParameters.first === settings)
            #expect(snapshot.inputParameters.last?.trackID == 42)

            let span = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
            let caption = ExternalCaption("Opening", timeRange: span)
            let renderer = AVCaptionRenderer()
            renderer.captions = [caption]
            #expect(renderer.captions.first === caption)
            let scenes = renderer.captionSceneChanges(in: span)
            #expect(scenes.count == 1 && scenes.first?.hasActiveCaptions == true)
        }

        @Test func trackInsertionShiftsExistingCaptionsAndPreservesLocalEmptyEdits() throws {
            let source = AVMutableComposition()
            let audio = try #require(source.addMutableTrack(withMediaType: .audio, preferredTrackID: 1))
            let span = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
            audio.segments = [AVCompositionTrackSegment(timeRange: span)]
            let movie = try AVMutableMovie(settingsFrom: nil)
            let captions = try #require(movie.addMutableTrack(withMediaType: .subtitle, copySettingsFrom: nil))
            captions.insertEmptyTimeRange(span)
            try movie.insertTimeRange(span, of: source, at: .zero, copySampleData: false)
            let inserted = try #require(movie._tracks().first { $0.mediaType == .audio })
            #expect(inserted.timeRange.duration == span.duration)
            #expect(captions.timeRange.duration == CMTime(value: 4, timescale: 1))
            #expect(try movie._describe().get().isLocal)
            #expect(movie._exportSource == nil)
        }

        @Test func speechFallbackResolvesDeviceLanguageWithoutSendingTextToAnEngine() throws {
            let previous = SpeechSynthesisOverride.service
            let engine = RecordingSpeech(voices: [], defaultLanguage: "fr_CA")
            SpeechSynthesisOverride.service = engine
            defer { SpeechSynthesisOverride.service = previous }
            let voice = try #require(AVSpeechSynthesisVoice(language: nil))
            #expect(voice.language == "fr-CA" && voice.identifier.isEmpty)
            let speech = try #require(AVSpeechUtterance(ssmlRepresentation:
                "<speak><break/><p>Next</p><s>Stop &amp; wait</s></speak>"))
            #expect(speech.speechString == "Next Stop & wait")
            #expect(engine.spoken.isEmpty)
        }

        @Test func audioSignatureDetectionSeparatesAACFromMPEGAndHonorsExplicitHints() {
            for (header, expected): ([UInt8], String) in [
                ([0xFF, 0xF1, 0, 0], "aac"), ([0xFF, 0xFB], "mp3"),
                ([0xFF, 0x01], "dat"), ([0xFF], "dat"), ([], "dat")
            ] {
                let data = Data(header)
                #expect(AVAudioPlayer.fileExtension(data: data, hint: nil) == expected)
                #expect(AVAudioPlayer.fileExtension(data: data, hint: AVFileType.wav.rawValue) == "wav")
            }
        }

        @Test func standaloneCaptureOutputRemainsDisconnectedAfterRemovingItFromTheSession() {
            let output = AVCaptureVideoDataOutput()
            let session = AVCaptureSession()
            #expect(output.connections.isEmpty)
            session.addOutputWithNoConnections(output)
            #expect(session.outputs.contains { $0 === output })
            #expect(output.connection(with: .video) == nil)
            session.removeOutput(output)
            #expect(output.connections.isEmpty && session.outputs.isEmpty)
            #expect(!session.isRunning)
        }

        @Test func incompleteDownloadPolicyUsesDefaultsAndSurvivesLocalExpirySweep() throws {
            let key = "AndroidKit.AVAssetDownloadStorageManager.policies"
            let defaults = UserDefaults.standard
            let previous = defaults.object(forKey: key)
            defer {
                if let previous { defaults.set(previous, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let current = root.appendingPathComponent("saved")
            let expired = root.appendingPathComponent("expired")
            try Data([1]).write(to: current)
            try Data([2]).write(to: expired)
            let policies: [String: [String: Any]] = [
                current.standardizedFileURL.path: [:],
                expired.standardizedFileURL.path: ["expiration": 1.0]
            ]
            defaults.set(policies, forKey: key)
            let manager = AVAssetDownloadStorageManager()
            let policy = try #require(manager.storageManagementPolicy(for: current))
            #expect(policy.priority == .default && policy.expirationDate == Date.distantFuture)
            manager._removeExpired()
            #expect(try Data(contentsOf: current) == Data([1]))
            #expect(!FileManager.default.fileExists(atPath: expired.path))
            #expect(manager.storageManagementPolicy(for: expired) == nil)
        }
    }
}

extension SharedStateTests.OfflineMetadataEdgeTests {
    @Test func zeroDelayPreservesSamplesWhileFractionalDelayInterpolatesNeighbors() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        samples.frameLength = 4
        let channel = try #require(samples.floatChannelData)[0]
        for delay in [0.0, 1.5] {
            let unit = AVAudioUnitDelay()
            unit.delayTime = delay / 8000
            unit.feedback = 0
            unit.wetDryMix = 100
            for index in 0..<4 { channel[index] = index == 0 ? 1 : 0 }
            unit._process(samples, frames: 4, rate: 8000)
            let output = (0..<4).map { channel[$0] }
            let expected: [Float] = delay == 0 ? [1, 0, 0, 0] : [0, 0.5, 0.5, 0]
            #expect(output == expected)
        }
    }
}

// Simulate a successful capture completion with no file or shutter callback.
// No camera handle, file contents or permissions come from the platform.
private final class MissingImageCapture: CaptureServices, CameraSessionHandle {
    var hasMicrophone: Bool { false }
    var onEvent: ((CameraSessionEvent) -> Void)?
    func cameras() -> [CameraInfo] {
        [CameraInfo(identifier: "self", facing: .front, focalLengths: [3.1],
                    videoSizes: [CameraSize(width: 3840, height: 2160)])]
    }
    func makeCameraSession() -> (any CameraSessionHandle)? { self }
    func setTorch(camera: String, on: Bool, level: Float) -> Bool { false }
    func start(camera: String, width: Int, height: Int) {
        onEvent?(.started(previewWidth: width, previewHeight: height))
    }
    func capturePhoto(to path: String, flash: Int, token: Int) {
        onEvent?(.photoFinished(token: token, error: nil))
    }
    func setFrame(x: Int, y: Int, width: Int, height: Int) {}
    func setVisible(_ visible: Bool) {}
    func setScaling(_ scaling: VideoScaling) {}
    func stop() {}
    func setTorch(_ on: Bool, level: Float) {}
    func setZoom(_ factor: Double) {}
    func setFocus(_ mode: CameraControlMode, x: Double, y: Double) {}
    func setExposure(_ mode: CameraControlMode, x: Double, y: Double, bias: Float) {}
    func startRecording(to path: String, audio: Bool, maxSeconds: Double, maxBytes: Int64) {}
    func stopRecording() {}
    func pauseRecording() {}
    func resumeRecording() {}
    func destroy() {}
}

private final class CameraStartObserver: NSObject, AVCaptureSessionDeferredStartDelegate {
    var events: [String] = []
    func sessionWillRunDeferredStart(_ session: AVCaptureSession) { events.append("will") }
    func sessionDidRunDeferredStart(_ session: AVCaptureSession) { events.append("did") }
}

extension SharedStateTests.OfflineMetadataEdgeTests {
    @Test func missingImageStillFinishesTheCaptureAndRestoresReadiness() async throws {
        let application = UIApplication._shared
        UIApplication._shared = UIApplication()
        let previousCapture = CaptureServicesOverride.capture
        let previousMedia = MediaServicesOverride.media
        let previousDevice = AVCaptureDevice.userPreferredCamera
        let permissions = FakeMedia()
        permissions.grants = [.camera: .granted]
        CaptureServicesOverride.capture = MissingImageCapture()
        MediaServicesOverride.media = permissions
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = previousCapture
            MediaServicesOverride.media = previousMedia
            AVCaptureDevice._forgetDevices()
            AVCaptureDevice.userPreferredCamera = previousDevice
            UIApplication._shared = application
        }
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: nil, position: .front)
        let camera = try #require(discovery.devices.first)
        let dimensions = CMVideoFormatDescriptionGetDimensions(camera.activeFormat.formatDescription)
        #expect(dimensions.width == 3840 && dimensions.height == 2160)
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        let coordinator = AVCapturePhotoOutputReadinessCoordinator(photoOutput: output)
        let settings = AVCapturePhotoSettings()
        let observer = PhotoRecorder()
        session.addInput(try AVCaptureDeviceInput(device: camera))
        session.addOutput(output)
        let connection = try #require(output.connection(with: .video))
        #expect(!connection.isVideoMirrored)
        session.startRunning()
        defer { session.stopRunning() }
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        try #require(coordinator.captureReadiness == .ready)
        coordinator.startTrackingCaptureRequest(using: settings)
        #expect(coordinator.captureReadiness == .notReadyWaitingForCapture)
        output.capturePhoto(with: settings, delegate: observer)
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(observer.events == ["willBegin", "willCapture", "didCapture", "processed", "finished"])
        #expect(observer.photo?.fileDataRepresentation() == Data())
        #expect(observer.error != nil)
        coordinator.stopTrackingCaptureRequest(using: settings.uniqueID)
        #expect(coordinator.captureReadiness == .ready)
    }

    @Test func deferredStartWithoutACallbackQueueDeliversBothEventsInOrder() async {
        let observer = CameraStartObserver()
        let session = AVCaptureSession()
        session.setDeferredStartDelegate(observer, deferredStartDelegateCallbackQueue: nil)
        session.runDeferredStartWhenNeeded()
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(observer.events == ["will", "did"])
        #expect(!session.isRunning)
    }

    @Test func unnamedOfflineStorageRetainsTheVolumeIdentifier() {
        let volume = StorageVolumeInfo(identifier: "ABCD-1234", name: "", path: "/offline",
                                       freeBytes: 0, totalBytes: 512, isMounted: false)
        let device = AVExternalStorageDevice(info: volume)
        #expect(device.displayName == nil)
        #expect(device.uuid == UUID(uuidString: "00000000-0000-0000-0000-0000ABCD1234"))
    }
}

private final class SteppingPlayerItem: AVPlayerItem, @unchecked Sendable {
    private(set) var cursor = CMTime.zero
    override func currentTime() -> CMTime { cursor }
    override func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime,
                       completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        cursor = time
        completionHandler?(true)
    }
}

extension SharedStateTests.OfflineMetadataEdgeTests {
    @Test func frameSteppingWithoutVideoRateUsesThirtyFramesPerSecondAndClampsToZero() {
        let item = SteppingPlayerItem(asset: AVMutableComposition())
        item.step(byCount: 30)
        #expect(item.currentTime() == CMTime(value: 1, timescale: 1))
        item.step(byCount: -15)
        #expect(item.currentTime() == CMTime(value: 1, timescale: 2))
        item.step(byCount: -18)
        #expect(item.currentTime() == .zero)
    }
}

extension SharedStateTests.OfflineMetadataEdgeTests {
    @Test func detachedAudioNodeFinishesItsBufferWithoutAnEngineLatency() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let input = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2))
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2))
        input.frameLength = 2
        output.frameLength = 2
        let samples = try #require(input.floatChannelData)[0]
        samples[0] = 0.25
        samples[1] = -0.5
        let player = AVAudioPlayerNode()
        let finished: Bool = await withCheckedContinuation { continuation in
            player.scheduleBuffer(input, completionCallbackType: .dataPlayedBack, completionHandler: { type in
                continuation.resume(returning: type == .dataPlayedBack)
            })
            player.play()
            player._render(bus: 0, into: output, frames: 2, cycle: 1, sampleTime: 0)
        }
        #expect(finished)
        let rendered = try #require(output.floatChannelData)[0]
        #expect(rendered[0] == 0.25 && rendered[1] == -0.5)
        player.pause()
        let cursor = AVAudioTime(sampleTime: 2, atRate: 44100)
        #expect(player.nodeTime(forPlayerTime: cursor)?.sampleTime == 2)
        player.stop()
        #expect(player.nodeTime(forPlayerTime: cursor) == nil)
    }
}

extension SharedStateTests.OfflineMetadataEdgeTests {
    @Test func captureMeterTracksAverageAcrossQuieterBuffersAndResetsToSilence() {
        let meter = AVCaptureAudioChannel()
        meter._update(average: -24, peak: -10)
        #expect(meter.averagePowerLevel == -24 && meter.peakHoldLevel == -10)
        meter._update(average: -42, peak: -30)
        #expect(meter.averagePowerLevel == -42)
        // The peak hold can expire if the process is suspended between the two samples.
        #expect([-10, -30].contains(meter.peakHoldLevel))
        meter._update(average: -9, peak: -3)
        #expect(meter.averagePowerLevel == -9 && meter.peakHoldLevel == -3)
        meter._reset()
        #expect(meter.averagePowerLevel == -160 && meter.peakHoldLevel == -160)
    }
}
