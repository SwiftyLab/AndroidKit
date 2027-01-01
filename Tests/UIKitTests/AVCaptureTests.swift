import Testing
import Foundation
import UIKitPlatform
@testable import AVFoundation
@testable import UIKit

// AVFoundation's capture classes over fake camera services standing in for Android's Camera2 (through
// `CaptureBridge`): device discovery, sessions, photos, movies and the preview layer; and the capture-adjacent
// pure-Swift API: captions, timecodes and audio mixes.

/// A camera session that answers as Camera2 would, on the main queue.
final class FakeCameraSession: CameraSessionHandle {
    var calls: [String] = []
    var frames: [(Int, Int, Int, Int)] = []
    var visible = false
    var torch: (on: Bool, level: Float) = (false, 0)
    var zoom: Double = 1
    var focus: (CameraControlMode, Double, Double)?
    var exposure: (CameraControlMode, Double, Double, Float)?
    var started: (camera: String, width: Int, height: Int)?
    var recordingPath: String?
    var recordingAudio = false
    var destroyed = false
    /// What the camera reports when it starts; nil reports nothing.
    var startEvent: CameraSessionEvent? = .started(previewWidth: 1920, previewHeight: 1080)
    var onEvent: ((CameraSessionEvent) -> Void)?

    private func send(_ event: CameraSessionEvent) {
        DispatchQueue.main.async { self.onEvent?(event) }
    }

    func setFrame(x: Int, y: Int, width: Int, height: Int) { frames.append((x, y, width, height)) }
    func setVisible(_ visible: Bool) { self.visible = visible }
    func setScaling(_ scaling: VideoScaling) { calls.append("scaling") }
    func start(camera: String, width: Int, height: Int) {
        calls.append("start")
        started = (camera, width, height)
        if let startEvent { send(startEvent) }
    }
    func stop() { calls.append("stop") }
    func setTorch(_ on: Bool, level: Float) { torch = (on, level) }
    func setZoom(_ factor: Double) { zoom = factor }
    func setFocus(_ mode: CameraControlMode, x: Double, y: Double) { focus = (mode, x, y) }
    func setExposure(_ mode: CameraControlMode, x: Double, y: Double, bias: Float) { exposure = (mode, x, y, bias) }
    func capturePhoto(to path: String, flash: Int, token: Int) {
        calls.append("photo flash=\(flash)")
        photoExposures.append((manualExposure.duration, manualExposure.iso, exposure?.3 ?? 0))
        send(.shutter(token: token))
        // A JPEG's start-of-image marker and a few bytes: enough to be the photo's data.
        FileManager.default.createFile(atPath: path, contents: Data([0xFF, 0xD8, 0xFF, 0xD9]))
        send(.photoFinished(token: token, error: nil))
    }
    func startRecording(to path: String, audio: Bool, maxSeconds: Double, maxBytes: Int64) {
        calls.append("record")
        recordingPath = path
        recordingAudio = audio
        FileManager.default.createFile(atPath: path, contents: Data(repeating: 0, count: 64))
        send(.recordingStarted)
    }
    func stopRecording() {
        calls.append("stopRecording")
        send(.recordingFinished(error: nil))
    }
    func pauseRecording() { calls.append("pause") }
    func resumeRecording() { calls.append("resume") }
    func destroy() { destroyed = true }
    var manualExposure: (duration: Double, iso: Int) = (0, 0)
    var lensDistance: Double?
    var whiteBalance: CameraWhiteBalance = .auto
    var frameRateRange: (min: Double, max: Double) = (0, 0)
    var photoSize: (width: Int, height: Int) = (0, 0)
    func setManualExposure(duration: Double, iso: Int) { manualExposure = (duration, iso) }
    func setLensFocusDistance(_ dioptres: Double?) { lensDistance = dioptres }
    func setWhiteBalance(_ whiteBalance: CameraWhiteBalance) { self.whiteBalance = whiteBalance }
    func setFrameRateRange(min: Double, max: Double) { frameRateRange = (min, max) }
    func setPhotoSize(width: Int, height: Int) { photoSize = (width, height) }
    var lensAperture: Double?
    func setLensAperture(_ fNumber: Double?) { lensAperture = fNumber }
    /// The manual exposure (seconds, ISO) and bias each photo was taken with.
    var photoExposures: [(duration: Double, iso: Int, bias: Float)] = []
    var recordingLocation: (latitude: Double, longitude: Double)?
    func setRecordingLocation(latitude: Double, longitude: Double, set: Bool) {
        recordingLocation = set ? (latitude, longitude) : nil
    }

    func emit(_ event: CameraSessionEvent) { send(event) }
}

/// Android's cameras as a test lists them.
final class FakeCapture: CaptureServices {
    var list: [CameraInfo]
    var hasMicrophone = true
    var sessions: [FakeCameraSession] = []
    var torchCalls: [(String, Bool, Float)] = []
    var volumes: [StorageVolumeInfo] = []

    init(_ cameras: [CameraInfo]) { list = cameras }

    func cameras() -> [CameraInfo] { list }
    func setTorch(camera: String, on: Bool, level: Float) -> Bool {
        torchCalls.append((camera, on, level))
        return true
    }
    func storageVolumes() -> [StorageVolumeInfo] { volumes }
    func makeCameraSession() -> (any CameraSessionHandle)? {
        let s = FakeCameraSession()
        sessions.append(s)
        return s
    }

    static let back = CameraInfo(identifier: "0", facing: .back, hasFlash: true, focalLengths: [4.4], sensorWidth: 6.4, sensorHeight: 4.8,
                                 maxZoom: 8, minimumFocusDistance: 10, hasAutoFocus: true, minExposureBias: -2, maxExposureBias: 2,
                                 minISO: 50, maxISO: 3200, minExposureDuration: 0.0001, maxExposureDuration: 0.5,
                                 photoSizes: [CameraSize(width: 4000, height: 3000), CameraSize(width: 1920, height: 1080)],
                                 videoSizes: [CameraSize(width: 3840, height: 2160), CameraSize(width: 1920, height: 1080), CameraSize(width: 1280, height: 720)],
                                 frameRateRanges: [15...30, 30...30], torchStrengthLevels: 5, hasStabilization: true)
    static let front = CameraInfo(identifier: "1", facing: .front, sensorOrientation: 270, focalLengths: [2.7], sensorWidth: 4.0, sensorHeight: 3.0,
                                  videoSizes: [CameraSize(width: 1280, height: 720)])
    static let ultraWide = CameraInfo(identifier: "2", facing: .back, focalLengths: [1.6], sensorWidth: 5.6, sensorHeight: 4.2,
                                      videoSizes: [CameraSize(width: 1920, height: 1080)])
}

final class PhotoRecorder: NSObject, AVCapturePhotoCaptureDelegate {
    var events: [String] = []
    var photo: AVCapturePhoto?
    var error: Error?
    func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings) { events.append("willBegin") }
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) { events.append("willCapture") }
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) { events.append("didCapture") }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        events.append("processed")
        self.photo = photo
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        events.append("finished")
        self.error = error
    }
}

final class MovieRecorder: NSObject, AVCaptureFileOutputRecordingDelegate {
    var events: [String] = []
    var error: Error?
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) { events.append("started") }
    func fileOutput(_ output: AVCaptureFileOutput, didPauseRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) { events.append("paused") }
    func fileOutput(_ output: AVCaptureFileOutput, didResumeRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) { events.append("resumed") }
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: (any Error)?) {
        events.append("finished")
        self.error = error
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVCaptureTests {
    init() { useTestFonts() }

    private func wait(_ seconds: Double = 0.05) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await wait(0.02) }
    }

    private func withCapture<T>(_ cameras: [CameraInfo] = [FakeCapture.back, FakeCapture.front, FakeCapture.ultraWide],
                                _ body: (FakeCapture, FakeMedia) async throws -> T) async rethrows -> T {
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
        return try await body(capture, media)
    }

    @Test func devicesComeFromAndroidsCameras() async throws {
        try await withCapture { _, _ in
            let back = try #require(AVCaptureDevice.default(for: .video))
            #expect(back.uniqueID == "camera:0")
            #expect(back.position == .back)
            #expect(back.deviceType == .builtInWideAngleCamera)
            #expect(back.hasTorch && back.hasFlash)
            #expect(back.isFocusModeSupported(.continuousAutoFocus))
            #expect(back.maxAvailableVideoZoomFactor == 8)
            #expect(back.minExposureTargetBias == -2 && back.maxExposureTargetBias == 2)
            #expect(back.activeFormat.minISO == 50 && back.activeFormat.maxISO == 3200)
            #expect(back.activeFormat.isVideoStabilizationModeSupported(.standard))
            // Formats are the recording sizes up to 4K, smallest first; 1080p is active until set.
            #expect(back.formats.count == 3)
                #expect(AVCaptureDevice.default(for: .video) === back)
            #expect(AVCaptureDevice(uniqueID: "camera:1")?.position == .front)
            #expect(AVCaptureDevice(uniqueID: "camera:9") == nil)

            let audio = try #require(AVCaptureDevice.default(for: .audio))
            #expect(audio.hasMediaType(.audio) && !audio.hasMediaType(.video))

            let wide = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera], mediaType: .video,
                                                        position: .unspecified).devices
            #expect(wide.map(\.uniqueID) == ["camera:2", "camera:0", "camera:1"])
            #expect(AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)?.uniqueID == "camera:1")

            // Apple's camera effects are never there.
            #expect(!back.activeFormat.isCenterStageSupported && !back.isCenterStageActive && !back.canPerformReactionEffects)
        }
    }

    @Test func noCamerasWithoutServices() {
        AVCaptureDevice._forgetDevices()
        #expect(AVCaptureDevice.default(for: .video) == nil)
        #expect(AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .back).devices.isEmpty)
    }

    @Test func torchWithoutSessionUsesTheCameraManager() async throws {
        try await withCapture { capture, _ in
            let back = try #require(AVCaptureDevice.default(for: .video))
            try back.lockForConfiguration()
            try back.setTorchModeOn(level: 0.5)
            back.unlockForConfiguration()
            try await until { !capture.torchCalls.isEmpty }
            #expect(capture.torchCalls.first?.0 == "0")
            #expect(capture.torchCalls.first?.1 == true)
            #expect(capture.torchCalls.first?.2 == 0.5)
            #expect(back.torchMode == .on && back.isTorchActive)
            try back.lockForConfiguration()
            #expect(throws: (any Error).self) { try back.setTorchModeOn(level: 2) }
            back.unlockForConfiguration()
        }
    }

    @Test func sessionStreamsAndForwardsSettings() async throws {
        try await withCapture { capture, _ in
            let session = AVCaptureSession()
            let back = try #require(AVCaptureDevice.default(for: .video))
            let input = try AVCaptureDeviceInput(device: back)
            #expect(session.canAddInput(input))
            session.addInput(input)
            let photo = AVCapturePhotoOutput()
            #expect(session.canAddOutput(photo))
            session.addOutput(photo)
            #expect(photo.connection(with: .video) != nil)
            #expect(session.sessionPreset == .high)
            session.sessionPreset = .hd1280x720

            nonisolated(unsafe) var started = false
            let observer = NotificationCenter.default.addObserver(forName: AVCaptureSession.didStartRunningNotification, object: session, queue: nil) { _ in
                started = true
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            session.startRunning()
            #expect(session.isRunning)
            try await until { started }
            #expect(started)
            let handle = try #require(capture.sessions.first)
            #expect(handle.started?.camera == "0")
            #expect(handle.started?.width == 1280 && handle.started?.height == 720)

            try back.lockForConfiguration()
            back.videoZoomFactor = 3
            back.focusPointOfInterest = CGPoint(x: 0.25, y: 0.75)
            back.focusMode = .autoFocus
            back.torchMode = .on
            back.unlockForConfiguration()
            try await until { handle.zoom == 3 && handle.torch.on }
            #expect(handle.zoom == 3)
            #expect(handle.focus?.0 == .once && handle.focus?.1 == 0.25 && handle.focus?.2 == 0.75)
            #expect(handle.torch.on)
            // Zoom is clamped to the camera's range.
            try back.lockForConfiguration()
            back.videoZoomFactor = 20
            back.unlockForConfiguration()
            #expect(back.videoZoomFactor == 8)

            session.stopRunning()
            #expect(!session.isRunning)
            try await until { handle.calls.contains("stop") }
            #expect(handle.calls.contains("stop"))
        }
    }

    @Test func inputNeedsCameraPermission() async throws {
        try await withCapture { _, media in
            media.grants = [:]
            let back = try #require(AVCaptureDevice.default(for: .video))
            #expect(throws: (any Error).self) { try AVCaptureDeviceInput(device: back) }
        }
    }

    @Test func cameraFailureAndDisconnectAreReported() async throws {
        try await withCapture { capture, _ in
            let session = AVCaptureSession()
            session.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .video))))
            nonisolated(unsafe) var interrupted: Int?
            let observer = NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: nil) { n in
                interrupted = n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            session.startRunning()
            try await until { !capture.sessions.isEmpty }
            capture.sessions[0].emit(.disconnected)
            try await until { interrupted != nil }
            #expect(interrupted == AVCaptureSession.InterruptionReason.videoDeviceInUseByAnotherClient.rawValue)
            #expect(session.isInterrupted)

            let failing = AVCaptureSession()
            failing.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .video))))
            nonisolated(unsafe) var error: Error?
            let errorObserver = NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: failing, queue: nil) { n in
                error = n.userInfo?[AVCaptureSessionErrorKey] as? Error
            }
            defer { NotificationCenter.default.removeObserver(errorObserver) }
            failing.startRunning()
            try await until { capture.sessions.count == 2 }
            capture.sessions[1].emit(.failed(code: 3, message: "Camera disabled"))
            try await until { error != nil }
            #expect(error != nil)
            #expect(!failing.isRunning)
        }
    }

    @Test func photoCaptureCallsTheDelegateInOrder() async throws {
        try await withCapture { capture, _ in
            let session = AVCaptureSession()
            session.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .video))))
            let output = AVCapturePhotoOutput()
            session.addOutput(output)
            session.startRunning()
            try await until { output.connection(with: .video)?.isActive == true && !capture.sessions.isEmpty }
            try await wait(0.1)

            let settings = AVCapturePhotoSettings()
            settings.flashMode = .on
            #expect(output.supportedFlashModes.contains(.on))
            let delegate = PhotoRecorder()
            output.capturePhoto(with: settings, delegate: delegate)
            try await until { delegate.events.contains("finished") }
            #expect(delegate.events == ["willBegin", "willCapture", "didCapture", "processed", "finished"])
            #expect(delegate.error == nil)
            #expect(delegate.photo?.fileDataRepresentation() == Data([0xFF, 0xD8, 0xFF, 0xD9]))
            #expect(capture.sessions[0].calls.contains("photo flash=1"))
        }
    }

    @Test func photoWithoutRunningSessionFails() async throws {
        try await withCapture { _, _ in
            let output = AVCapturePhotoOutput()
            let delegate = PhotoRecorder()
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
            try await until { delegate.events.contains("finished") }
            #expect(delegate.error != nil)
        }
    }

    @Test func movieRecording() async throws {
        try await withCapture { capture, _ in
            let session = AVCaptureSession()
            session.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .video))))
            session.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .audio))))
            let output = AVCaptureMovieFileOutput()
            session.addOutput(output)
            nonisolated(unsafe) var started = false
            let observer = NotificationCenter.default.addObserver(forName: AVCaptureSession.didStartRunningNotification, object: session, queue: nil) { _ in
                started = true
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            session.startRunning()
            try await until { started }

            let url = FileManager.default.temporaryDirectory.appendingPathComponent("capture-test-\(UUID().uuidString).mp4")
            defer { try? FileManager.default.removeItem(at: url) }
            let delegate = MovieRecorder()
            output.startRecording(to: url, recordingDelegate: delegate)
            try await until { delegate.events.contains("started") }
            #expect(output.isRecording)
            #expect(output.outputFileURL == url)
            #expect(capture.sessions[0].recordingAudio)
            output.pauseRecording()
            #expect(output.isRecordingPaused)
            output.resumeRecording()
            output.stopRecording()
            try await until { delegate.events.contains("finished") }
            #expect(delegate.events.filter { $0 != "started" } == ["paused", "resumed", "finished"])
            #expect(delegate.error == nil)
            #expect(!output.isRecording)

            // An existing file fails the recording, as on iOS.
            let again = MovieRecorder()
            output.startRecording(to: url, recordingDelegate: again)
            try await until { again.events.contains("finished") }
            #expect(again.error != nil)
        }
    }

    @Test func previewLayerConvertsPoints() async throws {
        try await withCapture { _, _ in
            let session = AVCaptureSession()
            session.addInput(try AVCaptureDeviceInput(device: try #require(AVCaptureDevice.default(for: .video))))
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.frame = CGRect(x: 0, y: 0, width: 100, height: 200)
            #expect(layer.session === session)
            #expect(layer.videoGravity == .resizeAspect)
            let center = layer.captureDevicePointConverted(fromLayerPoint: CGPoint(x: 50, y: 100))
            #expect(abs(center.x - 0.5) < 0.001 && abs(center.y - 0.5) < 0.001)
            let p = CGPoint(x: 20, y: 60)
            let back = layer.layerPointConverted(fromCaptureDevicePoint: layer.captureDevicePointConverted(fromLayerPoint: p))
            #expect(abs(back.x - p.x) < 0.001 && abs(back.y - p.y) < 0.001)
        }
    }

    @Test func rotationCoordinatorAngles() async throws {
        try await withCapture { _, _ in
            let back = try #require(AVCaptureDevice.default(for: .video))
            let front = try #require(AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front))
            let b = AVCaptureDevice.RotationCoordinator(device: back, previewLayer: nil)
            let f = AVCaptureDevice.RotationCoordinator(device: front, previewLayer: nil)
            #expect(b.videoRotationAngleRelative(toDeviceOrientation: .portrait) == 90)
            #expect(b.videoRotationAngleRelative(toDeviceOrientation: .landscapeRight) == 0)
            #expect(f.videoRotationAngleRelative(toDeviceOrientation: .landscapeRight) == 180)
        }
    }

    @Test func whiteBalanceConversionsRoundTrip() async throws {
        try await withCapture { _, _ in
            let back = try #require(AVCaptureDevice.default(for: .video))
            let gains = back.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: 5000, tint: 0))
            let values = back.temperatureAndTintValues(for: gains)
            #expect(abs(values.temperature - 5000) < 100)
            #expect(abs(values.tint) < 5)
        }
    }

    // MARK: Captions, timecodes, audio mixes

    @Test func captionStylesAndGroups() {
        let t = { (s: Double) in CMTime(seconds: s, preferredTimescale: 600) }
        let first = AVMutableCaption("Hello there", timeRange: CMTimeRange(start: t(0), end: t(2)))
        first.setFontWeight(.bold, in: NSRange(location: 0, length: 5))
        first.setDecoration(.underline, in: NSRange(location: 6, length: 5))
        let (weight, run) = first.fontWeight(at: first.text.startIndex)
        #expect(weight == .bold)
        #expect(first.text[run] == "Hello")
        let (decoration, _) = first.decoration(at: first.text.index(first.text.startIndex, offsetBy: 7))
        #expect(decoration == .underline)
        let copy = first.copy() as? AVCaption
        #expect(copy?.text == "Hello there")
        #expect(!(copy is AVMutableCaption))

        let second = AVCaption("Bye", timeRange: CMTimeRange(start: t(1), end: t(3)))
        let grouper = AVCaptionGrouper()
        grouper.add(first)
        grouper.add(second)
        let groups = grouper.flushAddedCaptions(upTo: t(3))
        #expect(groups.map { $0.captions.count } == [1, 2, 1])
        #expect(groups.map(\.timeRange.start.seconds) == [0, 1, 2])

        let renderer = AVCaptionRenderer()
        renderer.captions = [first, second]
        let scenes = renderer.captionSceneChanges(in: CMTimeRange(start: t(0), end: t(4)))
        #expect(scenes.map(\.hasActiveCaptions) == [true, true, true, false])

        let region = AVCaptionRegion.appleITTBottom
        #expect(region.identifier == "bottom")
        let mutable = region.mutableCopy() as? AVMutableCaptionRegion
        #expect(mutable?.identifier == "bottom")
    }

    @Test func captionRendererDraws() {
        let renderer = AVCaptionRenderer()
        renderer.captions = [AVCaption("Drawn", timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1)))]
        renderer.bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100)).image { ctx in
            renderer.render(in: ctx.cgContext, for: CMTime(value: 1, timescale: 1))
        }
        #expect(image.size.width == 200)
    }

    @Test func timecodesAdvanceAndWrap() {
        let frame = CMTime(value: 1, timescale: 30)
        let start = AVCaptureTimecode(hours: 23, minutes: 59, seconds: 59, frames: 29, userBits: 0, frameDuration: frame, sourceType: .frameCount)
        let next = AVCaptureTimecode.advanced(start, by: 1)
        #expect(next.hours == 0 && next.minutes == 0 && next.seconds == 0 && next.frames == 0)
        let later = AVCaptureTimecode.advanced(next, by: 95)
        #expect(later.seconds == 3 && later.frames == 5)
        let generator = AVCaptureTimecodeGenerator()
        #expect(generator.availableSources.count == 2)
        #expect(generator.generateInitialTimecode().frames == 0)
    }

    @Test func audioMixVolumeRamps() {
        let p = AVMutableAudioMixInputParameters(track: nil)
        p.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0, timeRange: CMTimeRange(start: CMTime(value: 1, timescale: 1), duration: CMTime(value: 2, timescale: 1)))
        var start: Float = -1, end: Float = -1, range = CMTimeRange.invalid
        #expect(!p.getVolumeRamp(for: .zero, startVolume: &start, endVolume: &end, timeRange: &range))
        #expect(p.getVolumeRamp(for: CMTime(value: 2, timescale: 1), startVolume: &start, endVolume: &end, timeRange: &range))
        #expect(start == 1 && end == 0)
        #expect(range.duration.seconds == 2)
        let mix = AVMutableAudioMix()
        mix.inputParameters = [p]
        let copy = mix.copy() as? AVAudioMix
        #expect(copy?.inputParameters.count == 1)
        #expect(!(copy is AVMutableAudioMix))
    }
}
}
