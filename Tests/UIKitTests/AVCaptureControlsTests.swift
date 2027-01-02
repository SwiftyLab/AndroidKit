// lint-allow: platform: the emulator's microphone delivers near-silence (about -84 dB) instead of the test tone.
import Testing
import Foundation
import CoreMedia
import UIKitPlatform
@testable import AVFoundation
@testable import UIKit

// AVFoundation's manual camera controls (custom exposure, lens position, white balance gains, frame rates and photo
// sizes), the microphone's sample buffers and removable storage, over the fake camera services of AVCaptureTests.

extension FakeCapture {
    /// A camera with Camera2's manual sensor and post-processing capabilities.
    static let manual = CameraInfo(identifier: "5", facing: .back, hasFlash: true, focalLengths: [4.4], sensorWidth: 6.4, sensorHeight: 4.8,
                                   maxZoom: 4, minimumFocusDistance: 10, hasAutoFocus: true, minExposureBias: -2, maxExposureBias: 2,
                                   minISO: 100, maxISO: 1600, minExposureDuration: 0.001, maxExposureDuration: 0.25,
                                   photoSizes: [CameraSize(width: 4000, height: 2250), CameraSize(width: 1920, height: 1080),
                                                CameraSize(width: 4000, height: 3000)],
                                   videoSizes: [CameraSize(width: 1920, height: 1080)],
                                   frameRateRanges: [15...30, 30...30, 24...60], hasManualSensor: true, hasManualPostProcessing: true)
}

final class AudioSampleCollector: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _buffers: [CMSampleBuffer] = []
    var buffers: [CMSampleBuffer] { lock.withLock { _buffers } }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.withLock { _buffers.append(sampleBuffer) }
    }
}

final class OldStylePhotoRecorder: NSObject, AVCapturePhotoCaptureDelegate {
    var jpeg: Data?
    var size: CMVideoDimensions?
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photoSampleBuffer: CMSampleBuffer?,
                     previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings,
                     bracketSettings: AVCaptureBracketedStillImageSettings?, error: (any Error)?) {
        guard let photoSampleBuffer else { return }
        jpeg = AVCapturePhotoOutput.jpegPhotoDataRepresentation(forJPEGSampleBuffer: photoSampleBuffer, previewPhotoSampleBuffer: nil)
        size = resolvedSettings.photoDimensions
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVCaptureControlsTests {
    init() { useTestFonts() }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<150 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func withCapture<T>(_ cameras: [CameraInfo] = [FakeCapture.manual, FakeCapture.front],
                                _ body: (FakeCapture) async throws -> T) async rethrows -> T {
        let capture = FakeCapture(cameras), media = FakeMedia()
        media.grants = [.camera: .granted, .microphone: .granted]
        CaptureServicesOverride.capture = capture
        MediaServicesOverride.media = media
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = nil
            MediaServicesOverride.media = nil
            AVCaptureDevice._forgetDevices()
        }
        return try await body(capture)
    }

    /// A running session on the manual camera, with a photo output.
    private func running(_ capture: FakeCapture) async throws -> (AVCaptureSession, AVCaptureDevice, AVCapturePhotoOutput, FakeCameraSession) {
        let session = AVCaptureSession()
        let camera = try #require(AVCaptureDevice.default(for: .video))
        session.addInput(try AVCaptureDeviceInput(device: camera))
        let photo = AVCapturePhotoOutput()
        session.addOutput(photo)
        session.startRunning()
        try await until { session._isStreaming }
        return (session, camera, photo, try #require(capture.sessions.first))
    }

    @Test func formatsListFrameRatesAndPhotoSizes() async throws {
        try await withCapture { _ in
            let camera = try #require(AVCaptureDevice.default(for: .video))
            let format = camera.activeFormat
            let rates = format.videoSupportedFrameRateRanges.map { [$0.minFrameRate, $0.maxFrameRate] }
            #expect(rates == [[15, 30], [30, 30], [24, 60]])
            let range = try #require(format.videoSupportedFrameRateRanges.first)
            #expect(range.minFrameDuration == CMTime(value: 1, timescale: 30))
            #expect(range.maxFrameDuration == CMTime(value: 1, timescale: 15))
            // Only the photo sizes of the format's 16:9 shape, smallest first.
            #expect(format.supportedMaxPhotoDimensions.map { [$0.width, $0.height] } == [[1920, 1080], [4000, 2250]])
            #expect(format.formatDescription.dimensions.width == 1920)
            #expect(format.systemRecommendedVideoZoomRange == 1...4)
            #expect(format.systemRecommendedExposureBiasRange == -2...2)
            #expect(camera.isExposureModeSupported(.custom))
            #expect(camera.isLockingFocusWithCustomLensPositionSupported)
            #expect(camera.isLockingWhiteBalanceWithCustomDeviceGainsSupported)

            // A camera without the manual capabilities can't take them.
            let front = try #require(AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front))
            #expect(!front.isExposureModeSupported(.custom))
            #expect(!front.isLockingFocusWithCustomLensPositionSupported)
            #expect(!front.isLockingWhiteBalanceWithCustomDeviceGainsSupported)
        }
    }

    @Test func manualControlsReachTheCameraAndCompleteOnTheNextFrame() async throws {
        try await withCapture { capture in
            let (session, camera, _, handle) = try await running(capture)
            defer { session.stopRunning() }
            try camera.lockForConfiguration()
            nonisolated(unsafe) var exposed: CMTime?
            // Out-of-range exposure values are clamped to the format's; white balance gains must be in range, as on iOS.
            camera.setExposureModeCustom(duration: CMTime(value: 1, timescale: 2), iso: 50) { exposed = $0 }
            camera.setFocusModeLocked(lensPosition: 0.75, completionHandler: nil)
            camera.setWhiteBalanceModeLocked(with: .init(redGain: 2, greenGain: 1, blueGain: 4), completionHandler: nil)
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 24)
            camera.unlockForConfiguration()
            #expect(camera.exposureMode == .custom && !camera.automaticallyAdjustsISO)

            try await until { handle.manualExposure.iso != 0 && handle.lensDistance != nil && handle.frameRateRange.max != 0 }
            #expect(handle.manualExposure.duration == 0.25 && handle.manualExposure.iso == 100)
            #expect(abs((handle.lensDistance ?? 0) - 2.5) < 0.0001)
            #expect(handle.whiteBalance == .gains(red: 2, green: 1, blue: 4))
            #expect(abs(handle.frameRateRange.min - 24) < 0.001 && abs(handle.frameRateRange.max - 60) < 0.001)

            // The handler waits for a frame made with the settings, and gets its time.
            #expect(exposed == nil)
            handle.emit(.frameState(CameraFrameState(exposureDuration: 0.25, iso: 100, focusDistance: 2.5, aperture: 1.8, redGain: 2,
                                                     greenGain: 1, blueGain: 4, isExposing: true, timestamp: 42)))
            try await until { exposed != nil }
            #expect(exposed?.seconds == 42)
            #expect(camera.iso == 100 && camera.exposureDuration.seconds == 0.25)
            #expect(camera.lensAperture == 1.8)
            #expect(abs(camera.lensPosition - 0.75) < 0.0001)
            #expect(camera.deviceWhiteBalanceGains == .init(redGain: 2, greenGain: 1, blueGain: 4))
            #expect(camera.isAdjustingExposure && !camera.isAdjustingFocus)

            // Back to automatic.
            try camera.lockForConfiguration()
            camera.exposureMode = .continuousAutoExposure
            camera.focusMode = .continuousAutoFocus
            camera.whiteBalanceMode = .continuousAutoWhiteBalance
            camera.unlockForConfiguration()
            try await until { handle.manualExposure.iso == 0 && handle.lensDistance == nil && handle.whiteBalance == .auto }
            #expect(handle.manualExposure.iso == 0 && handle.lensDistance == nil && handle.whiteBalance == .auto)
        }
    }

    @Test func settingsCompleteAtOnceWithoutASession() async throws {
        try await withCapture { _ in
            let camera = try #require(AVCaptureDevice.default(for: .video))
            try camera.lockForConfiguration()
            let time = await camera.setFocusModeLocked(lensPosition: 0.5)
            camera.unlockForConfiguration()
            #expect(time.seconds > 0)
            #expect(camera.focusMode == .locked)
        }
    }

    @Test func photoOutputPicksTheLargestSizeAndTellsOldDelegates() async throws {
        try await withCapture { capture in
            let (session, _, photo, handle) = try await running(capture)
            defer { session.stopRunning() }
            #expect(photo.maxPhotoDimensions.width == 4000 && photo.maxPhotoDimensions.height == 2250)
            // Unset, the camera takes its largest photo of the preview's shape (what the property reports).
            #expect(handle.photoSize == (0, 0))
            #expect(photo.availablePhotoCodecTypes == [.jpeg])
            #expect(photo.availableRawPhotoPixelFormatTypes.isEmpty)

            // A smaller size restarts the camera with it.
            photo.maxPhotoDimensions = CMVideoDimensions(width: 1920, height: 1080)
            try await until { handle.photoSize == (1920, 1080) }
            #expect(handle.photoSize == (1920, 1080))
            try await until { session._isStreaming }

            let delegate = OldStylePhotoRecorder()
            photo.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
            try await until { delegate.jpeg != nil }
            #expect(delegate.jpeg?.prefix(2) == Data([0xFF, 0xD8]))
            #expect(delegate.size?.width == 1920)
        }
    }

    @Test func audioDataOutputDeliversMeteredSamples() async throws {
        try await withCapture { capture in
            let session = AVCaptureSession()
            let microphone = try #require(AVCaptureDevice.default(for: .audio))
            session.addInput(try AVCaptureDeviceInput(device: microphone))
            let output = AVCaptureAudioDataOutput()
            #expect(session.canAddOutput(output))
            session.addOutput(output)
            let collector = AudioSampleCollector()
            output.setSampleBufferDelegate(collector, queue: DispatchQueue(label: "audio samples"))
            #expect(output.sampleBufferDelegate === collector)
            #expect(output.recommendedAudioSettingsForAssetWriter(writingTo: .m4a)?[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
            session.startRunning()
            defer { session.stopRunning() }
            try await until { collector.buffers.count >= 2 }
            let buffers = collector.buffers
            #expect(buffers.count >= 2)
            let first = try #require(buffers.first)
            let description = try #require(first.formatDescription?.audioStreamBasicDescription)
            #expect(description.mFormatID == kAudioFormatLinearPCM && description.mBitsPerChannel == 16 && description.mChannelsPerFrame == 1)
            #expect(first.numSamples > 0)
            // Each buffer starts where the last ended.
            let next = buffers[1]
            let expected = first.presentationTimeStamp.seconds + Double(first.numSamples) / description.mSampleRate
            #expect(abs(next.presentationTimeStamp.seconds - expected) < 0.001)
            // The emulator's silent AAudio input sits at a noise floor (about -84 dB) rather than at silence.
            let channel = try #require(output.connection(with: .audio)?.audioChannels.first)
            #if os(Android)
            let average = channel.averagePowerLevel
            #expect(average <= -50)
            let peak = channel.peakHoldLevel
            #expect(average <= peak && peak <= 0)
            #else
            #expect(channel.averagePowerLevel <= -100)
            #endif
        }
    }

    @Test func shortMicrophoneBurstsArriveInTenMillisecondBuffers() async throws {
        // A phone's low-latency input calls back every millisecond; the delegate still gets ten-millisecond buffers,
        // each starting where the last ended.
        try await withCapture { capture in
            let session = AVCaptureSession()
            let microphone = try #require(AVCaptureDevice.default(for: .audio))
            session.addInput(try AVCaptureDeviceInput(device: microphone))
            let output = AVCaptureAudioDataOutput()
            output._devicePeriodFrames = 48
            session.addOutput(output)
            let collector = AudioSampleCollector()
            output.setSampleBufferDelegate(collector, queue: DispatchQueue(label: "audio samples"))
            session.startRunning()
            defer { session.stopRunning() }
            try await until { collector.buffers.count >= 3 }
            let buffers = Array(collector.buffers.prefix(3))
            let rate = try #require(buffers.first?.formatDescription?.audioStreamBasicDescription?.mSampleRate)
            #expect(buffers.allSatisfy { $0.numSamples == Int(rate / 100) })
            for (a, b) in zip(buffers, buffers.dropFirst()) {
                let expected = a.presentationTimeStamp.seconds + Double(a.numSamples) / rate
                #expect(abs(b.presentationTimeStamp.seconds - expected) < 0.0001)
            }
        }
    }

    @Test func externalStorageComesFromRemovableVolumes() async throws {
        try await withCapture { capture in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("volume-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            capture.volumes = [StorageVolumeInfo(identifier: "1A2B-3C4D", name: "SD card", path: folder.path,
                                                 freeBytes: 1_000, totalBytes: 8_000)]
            let discovery = try #require(AVExternalStorageDeviceDiscoverySession.shared)
            #expect(AVExternalStorageDeviceDiscoverySession.isSupported)
            let device = try #require(discovery.externalStorageDevices.first)
            #expect(discovery.externalStorageDevices.first === device)
            #expect(device.displayName == "SD card" && device.freeSize == 1_000 && device.totalSize == 8_000)
            #expect(device.isConnected && device.uuid != nil)
            #expect(AVExternalStorageDevice.authorizationStatus == .authorized)

            let urls = try device.nextAvailableURLs(withPathExtensions: ["jpg", "mov"])
            #expect(urls.map(\.pathExtension) == ["jpg", "mov"])
            #expect(urls.allSatisfy { $0.path.hasPrefix(folder.path) })
            FileManager.default.createFile(atPath: urls[0].path, contents: Data())
            let after = try device.nextAvailableURLs(withPathExtensions: ["jpg"])
            #expect(after != [urls[0]])

            capture.volumes = []
            #expect(discovery.externalStorageDevices.isEmpty)
            #expect(!device.isConnected)
        }
    }
}
}

@Suite struct AVCaptureValueTests {
    @Test func videoDimensionsRoundTripThroughNSValue() {
        let value: NSValue = NSValue(videoDimensions: CMVideoDimensions(width: 4032, height: 3024))
        #expect(value.videoDimensionsValue.width == 4032 && value.videoDimensionsValue.height == 3024)
    }

    @Test func outputsCanBeMade() {
        #expect(AVCaptureMultiCamSession().hardwareCost == 0)
        _ = AVCaptureVideoDataOutput()
        _ = AVCaptureMetadataOutput()
    }
}
