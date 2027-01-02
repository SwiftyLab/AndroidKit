@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

// The camera's frame rate, white balance, one-shot and aperture controls as iOS apps set them, over the fake camera
// services of AVCaptureTests: what reaches Camera2 (the fake session) and what the device reports back.

extension FakeCapture {
    /// Two lenses of a phone's back: the wide camera at the reference, and a telephoto 12 mm to its side, turned a
    /// quarter turn about the optical axis.
    static let wideWithPose: CameraInfo = {
        var c = FakeCapture.manual
        c.identifier = "6"
        c.apertures = [1.8, 2.8]
        c.poseTranslation = [0, 0, 0]
        c.poseRotation = [0, 0, 0, 1]
        return c
    }()

    static let teleWithPose: CameraInfo = {
        var c = FakeCapture.manual
        c.identifier = "7"
        c.focalLengths = [9]
        c.poseTranslation = [0.012, 0, 0]
        let half = Double.pi / 4
        c.poseRotation = [0, 0, sin(half), cos(half)]
        return c
    }()
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVCameraLocksTests {
    init() { useTestFonts() }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<150 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func withCapture<T>(_ cameras: [CameraInfo] = [FakeCapture.manual],
                                _ body: (FakeCapture) async throws -> T) async rethrows -> T {
        let capture = FakeCapture(cameras), media = FakeMedia()
        media.grants = [.camera: .granted, .microphone: .granted]
        let savedCapture = CaptureServicesOverride.capture, savedMedia = MediaServicesOverride.media
        CaptureServicesOverride.capture = capture
        MediaServicesOverride.media = media
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = savedCapture
            MediaServicesOverride.media = savedMedia
            AVCaptureDevice._forgetDevices()
        }
        return try await body(capture)
    }

    private func running(_ capture: FakeCapture) async throws -> (AVCaptureSession, AVCaptureDevice, FakeCameraSession) {
        let session = AVCaptureSession()
        let camera = try #require(AVCaptureDevice.default(for: .video))
        session.addInput(try AVCaptureDeviceInput(device: camera))
        session.startRunning()
        try await until { session._isStreaming }
        return (session, camera, try #require(capture.sessions.first))
    }

    @Test func frameDurationsPickTheCamerasFrameRateRange() async throws {
        try await withCapture { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            // Until set, 30 frames a second and the camera's own range.
            #expect(camera.activeVideoMinFrameDuration == CMTime(value: 1, timescale: 30))
            #expect(camera.activeVideoMaxFrameDuration == CMTime(value: 1, timescale: 30))
            #expect(handle.frameRateRange.max == 0)

            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
            camera.unlockForConfiguration()
            try await until { handle.frameRateRange.max == 60 }
            // 60 is in the 24–60 range; the longest duration stays at the default 30.
            #expect(handle.frameRateRange.min == 30 && handle.frameRateRange.max == 60)

            // A longest duration shorter than the shortest takes the shortest with it, as the two can't cross.
            try camera.lockForConfiguration()
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 15)
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 15)
            camera.unlockForConfiguration()
            #expect(camera.activeVideoMaxFrameDuration == CMTime(value: 1, timescale: 15))
            try await until { handle.frameRateRange.max == 15 }
            #expect(handle.frameRateRange.min == 15 && handle.frameRateRange.max == 15)

            // An NTSC rate lies in the 15–30 range too.
            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = CMTime(value: 1001, timescale: 30000)
            camera.activeVideoMaxFrameDuration = CMTime(value: 1001, timescale: 30000)
            camera.unlockForConfiguration()
            try await until { abs(handle.frameRateRange.max - 29.97) < 0.01 }
            #expect(abs(handle.frameRateRange.min - 29.97) < 0.01)

            // Invalid times go back to the camera's default.
            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = .invalid
            camera.activeVideoMaxFrameDuration = .invalid
            camera.unlockForConfiguration()
            try await until { handle.frameRateRange.max == 0 }
            #expect(handle.frameRateRange.min == 0 && handle.frameRateRange.max == 0)
        }
    }

    @Test func choosingAFormatPutsTheSessionAtInputPriorityAndResetsFrameDurations() async throws {
        var camera = FakeCapture.manual
        camera.videoSizes = [CameraSize(width: 1920, height: 1080), CameraSize(width: 1280, height: 720)]
        try await withCapture([camera]) { capture in
            let (session, device, handle) = try await running(capture)
            defer { session.stopRunning() }
            #expect(session.sessionPreset == .high)
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 24)
            let small = try #require(device.formats.first { $0.formatDescription.dimensions.width == 1280 })
            device.activeFormat = small
            device.unlockForConfiguration()
            #expect(device.activeVideoMinFrameDuration == CMTime(value: 1, timescale: 30))
            #expect(session.sessionPreset == .inputPriority)
            try await until { handle.calls.filter { $0 == "start" }.count >= 2 && session._isStreaming }
            #expect(handle.started?.width == 1280 && handle.started?.height == 720)

            // A preset decides the size again.
            session.sessionPreset = .hd1920x1080
            #expect(session.sessionPreset == .hd1920x1080)
        }
    }

    @Test func autoWhiteBalanceRunsOnceThenLocksAndReportsGrayWorldGains() async throws {
        try await withCapture { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            #expect(camera.isWhiteBalanceModeSupported(.locked) && camera.isWhiteBalanceModeSupported(.autoWhiteBalance))
            try camera.lockForConfiguration()
            camera.whiteBalanceMode = .autoWhiteBalance
            camera.unlockForConfiguration()
            try await until { handle.whiteBalance == .once }
            #expect(handle.whiteBalance == .once && camera.whiteBalanceMode == .autoWhiteBalance)

            // Camera2 says it settled: the mode becomes locked, as iOS's does.
            handle.emit(.controlsSettled(focus: false, exposure: false, whiteBalance: true))
            try await until { camera.whiteBalanceMode == .locked }
            #expect(camera.whiteBalanceMode == .locked)
            try await until { handle.whiteBalance == .locked }
            #expect(handle.whiteBalance == .locked)

            // While locked, the grey world gains come from the preview; the device gains stay the locked ones.
            handle.emit(.frameState(CameraFrameState(redGain: 1.8, blueGain: 2.2, timestamp: 5, grayWorldRedGain: 2.1, grayWorldBlueGain: 1.6)))
            try await until { camera.grayWorldDeviceWhiteBalanceGains.redGain > 2 }
            #expect(camera.grayWorldDeviceWhiteBalanceGains == .init(redGain: 2.1, greenGain: 1, blueGain: 1.6))
            #expect(camera.deviceWhiteBalanceGains == .init(redGain: 1.8, greenGain: 1, blueGain: 2.2))

            // Back to continuous, where the grey world gains are the camera's own.
            try camera.lockForConfiguration()
            camera.whiteBalanceMode = .continuousAutoWhiteBalance
            camera.unlockForConfiguration()
            handle.emit(.frameState(CameraFrameState(redGain: 1.5, blueGain: 2.5, timestamp: 6)))
            try await until { camera.deviceWhiteBalanceGains.redGain == 1.5 }
            #expect(camera.grayWorldDeviceWhiteBalanceGains == camera.deviceWhiteBalanceGains)
            #expect(handle.whiteBalance == .auto)
        }
    }

    @Test func lockedGainsReachTheCameraAndCompleteOnTheNextFrame() async throws {
        try await withCapture { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            try camera.lockForConfiguration()
            let gains = AVCaptureDevice.WhiteBalanceGains(redGain: 1.9, greenGain: 1, blueGain: 2.4)
            nonisolated(unsafe) var applied: CMTime?
            camera.setWhiteBalanceModeLocked(with: gains) { applied = $0 }
            camera.unlockForConfiguration()
            try await until { handle.whiteBalance == .gains(red: 1.9, green: 1, blue: 2.4) }
            #expect(camera.whiteBalanceMode == .locked && applied == nil)
            handle.emit(.frameState(CameraFrameState(redGain: 1.9, blueGain: 2.4, timestamp: 12)))
            try await until { applied != nil }
            #expect(applied?.seconds == 12 && camera.deviceWhiteBalanceGains == gains)

            // The camera's current gains lock where it is.
            try camera.lockForConfiguration()
            camera.setWhiteBalanceModeLocked(with: AVCaptureDevice.currentWhiteBalanceGains, completionHandler: nil)
            camera.unlockForConfiguration()
            try await until { handle.whiteBalance == .locked }
            #expect(handle.whiteBalance == .locked)
        }
    }

    @Test func oneShotFocusAndExposureLockWhenTheyFinish() async throws {
        try await withCapture { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            try camera.lockForConfiguration()
            camera.focusMode = .autoFocus
            camera.exposureMode = .autoExpose
            camera.unlockForConfiguration()
            try await until { handle.focus?.0 == .once && handle.exposure?.0 == .once }
            handle.emit(.controlsSettled(focus: true, exposure: true, whiteBalance: false))
            try await until { camera.focusMode == .locked && camera.exposureMode == .locked }
            #expect(camera.focusMode == .locked && camera.exposureMode == .locked)
            #expect(camera.whiteBalanceMode == .continuousAutoWhiteBalance)
            try await until { handle.focus?.0 == .locked && handle.exposure?.0 == .locked }
            #expect(handle.focus?.0 == .locked && handle.exposure?.0 == .locked)
        }
    }

    @Test func customExposureTakesOneOfTheLensesApertures() async throws {
        try await withCapture([FakeCapture.wideWithPose]) { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            let format = camera.activeFormat
            #expect(format.recommendedLensApertureStops == [1.8, 2.8])
            #expect(format.supportsExposureModeCustom(lensAperture: 2.8, duration: CMTime(value: 1, timescale: 100), iso: 400))
            #expect(!format.supportsExposureModeCustom(lensAperture: 4, duration: CMTime(value: 1, timescale: 100), iso: 400))
            #expect(!format.supportsExposureModeCustom(lensAperture: 2.8, duration: CMTime(value: 1, timescale: 100), iso: 6400))
            #expect(camera.automaticallyAdjustsLensAperture)

            try camera.lockForConfiguration()
            camera.setExposureModeCustom(lensAperture: 2.8, duration: CMTime(value: 1, timescale: 100), iso: 400, completionHandler: nil)
            camera.unlockForConfiguration()
            try await until { handle.lensAperture != nil }
            #expect(abs((handle.lensAperture ?? 0) - 2.8) < 0.001 && handle.manualExposure.iso == 400)
            #expect(camera.exposureMode == .custom && !camera.automaticallyAdjustsLensAperture)

            // Automatic exposure gives the aperture back to the camera.
            try camera.lockForConfiguration()
            camera.exposureMode = .continuousAutoExposure
            camera.unlockForConfiguration()
            try await until { handle.lensAperture == nil }
            #expect(handle.lensAperture == nil && camera.automaticallyAdjustsLensAperture)
        }
    }

    @Test func extrinsicMatrixComesFromTheLensPoses() async throws {
        try await withCapture([FakeCapture.wideWithPose, FakeCapture.teleWithPose]) { _ in
            let wide = try #require(AVCaptureDevice(uniqueID: "camera:6"))
            let tele = try #require(AVCaptureDevice(uniqueID: "camera:7"))
            func columns(_ data: Data?) -> [[Float]] {
                guard let data, data.count == 64 else { return [] }
                let floats = data.withUnsafeBytes { raw in (0..<16).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } }
                return (0..<4).map { Array(floats[$0 * 4..<$0 * 4 + 3]) }
            }
            let same = columns(AVCaptureDevice.extrinsicMatrix(from: wide, to: wide))
            #expect(same == [[1, 0, 0], [0, 1, 0], [0, 0, 1], [0, 0, 0]])
            let m = columns(AVCaptureDevice.extrinsicMatrix(from: wide, to: tele))
            try #require(m.count == 4)
            // The telephoto's axes are the wide camera's turned a quarter about z, and the wide camera sits 12 mm
            // to the telephoto's -x: in the telephoto's turned axes, that's 12 mm along -y.
            let expected: [[Float]] = [[0, 1, 0], [-1, 0, 0], [0, 0, 1], [0, -12, 0]]
            for (column, want) in zip(m, expected) {
                for (value, target) in zip(column, want) { #expect(abs(value - target) < 0.0001) }
            }
            // A camera that doesn't report its pose has no matrix.
            var noPose = FakeCapture.manual
            noPose.identifier = "8"
            #expect(AVCaptureDevice.extrinsicMatrix(from: wide, to: AVCaptureDevice(camera: noPose)) == nil)
        }
    }

    @Test func aLockedFrameDurationHoldsAFixedRate() async throws {
        try await withCapture { capture in
            let (session, camera, handle) = try await running(capture)
            defer { session.stopRunning() }
            let input = try #require(session.inputs.first as? AVCaptureDeviceInput)
            #expect(input.isLockedVideoFrameDurationSupported)
            #expect(camera.minSupportedLockedVideoFrameDuration == CMTime(value: 1, timescale: 30))
            input.activeLockedVideoFrameDuration = CMTime(value: 1, timescale: 30)
            #expect(camera.isVideoFrameDurationLocked && input.activeLockedVideoFrameDuration == CMTime(value: 1, timescale: 30))
            try await until { handle.frameRateRange.max == 30 }
            #expect(handle.frameRateRange.min == 30)
            input.activeLockedVideoFrameDuration = .invalid
            #expect(!camera.isVideoFrameDurationLocked && !input.activeLockedVideoFrameDuration.isValid)

            // The input's override of the shortest frame duration reaches the camera too.
            input.videoMinFrameDurationOverride = CMTime(value: 1, timescale: 60)
            try await until { handle.frameRateRange.max == 60 }
            #expect(camera.activeVideoMinFrameDuration == CMTime(value: 1, timescale: 60))
            input.videoMinFrameDurationOverride = .invalid
            #expect(camera.activeVideoMinFrameDuration == CMTime(value: 1, timescale: 30))
        }
    }

    @Test func unsupportedFeaturesReportSo() async throws {
        try await withCapture { _ in
            let camera = try #require(AVCaptureDevice.default(for: .video))
            #expect(camera.activeDepthDataFormat == nil && !camera.activeDepthDataMinFrameDuration.isValid)
            #expect(camera.dynamicAspectRatio == nil && camera.activeFormat.supportedDynamicAspectRatios.isEmpty)
            #expect(camera.dynamicDimensions.width == 1920 && camera.dynamicDimensions.height == 1080)
            #expect(!camera.isContinuousAutoFocusTrackingEnabled && !camera.isFollowingExternalSyncDevice)
            #expect(camera.enabledExposureSignals.isEmpty && camera.activePrimaryConstituentDeviceSwitchingBehavior == .unsupported)
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            await #expect(throws: AVError.self) { try await camera.setDynamicAspectRatio(.init(rawValue: "16:9")) }
            camera.autoExposureLensApertureRateLimit = 2
            #expect(camera.autoExposureLensApertureRateLimit == 2)
        }
    }

    @Test func temperatureAndTintRoundTripThroughGains() async throws {
        try await withCapture { _ in
            let camera = try #require(AVCaptureDevice.default(for: .video))
            for (kelvin, tint) in [(3200, 0), (5500, 0), (6500, 25), (4000, -30)] as [(Float, Float)] {
                let gains = camera.deviceWhiteBalanceGains(for: .init(temperature: kelvin, tint: tint))
                let back = camera.temperatureAndTintValues(for: gains)
                #expect(abs(back.temperature - kelvin) < kelvin * 0.005)
                #expect(abs(back.tint - tint) < 0.5)
            }
            // Warmer light needs less red gain and more blue gain.
            let warm = camera.deviceWhiteBalanceGains(for: .tungsten), cool = camera.deviceWhiteBalanceGains(for: .shadow)
            #expect(warm.redGain < cool.redGain && warm.blueGain > cool.blueGain)
            // A magenta tint (positive) lowers green against red and blue.
            let magenta = camera.deviceWhiteBalanceGains(for: .init(temperature: 5500, tint: 40))
            let neutral = camera.deviceWhiteBalanceGains(for: .daylight)
            #expect(magenta.redGain < neutral.redGain && magenta.blueGain < neutral.blueGain)
        }
    }

    @Test func aBracketTakesOnePhotoPerExposureAndPutsTheExposureBack() async throws {
        try await withCapture { capture in
            let session = AVCaptureSession()
            let camera = try #require(AVCaptureDevice.default(for: .video))
            session.addInput(try AVCaptureDeviceInput(device: camera))
            let output = AVCapturePhotoOutput()
            session.addOutput(output)
            session.startRunning()
            defer { session.stopRunning() }
            try await until { session._isStreaming }
            let handle = try #require(capture.sessions.first)
            #expect(output.maxBracketedCapturePhotoCount == 3)

            let brackets = [
                AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings(
                    exposureDuration: CMTime(value: 1, timescale: 100), iso: 200),
                AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings(
                    exposureDuration: CMTime(value: 1, timescale: 25), iso: 400),
            ]
            let settings = AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: nil, bracketedSettings: brackets)
            #expect(settings.bracketedSettings.count == 2)
            let copy = try #require(settings.copy() as? AVCapturePhotoBracketSettings)
            #expect(copy.bracketedSettings.count == 2)
            let delegate = BracketRecorder()
            output.capturePhoto(with: settings, delegate: delegate)
            // Each exposure is applied on the camera's next frame.
            for _ in 0..<150 where !delegate.finished {
                handle.emit(.frameState(CameraFrameState(timestamp: 1)))
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(delegate.finished)
            #expect(delegate.photos.map(\.photoCount) == [1, 2])
            #expect(delegate.photos.map { $0.resolvedSettings.expectedPhotoCount } == [2, 2])
            #expect(delegate.photos.count == 2 && zip(delegate.photos, brackets).allSatisfy { $0.bracketSettings === $1 })
            #expect(handle.photoExposures.map(\.iso) == [200, 400])
            #expect(handle.photoExposures.map { ($0.duration * 1000).rounded() } == [10, 40])
            // The camera goes back to its automatic exposure afterwards.
            try await until { camera.exposureMode == .continuousAutoExposure && handle.exposure?.0 == .continuous }
            #expect(camera.exposureMode == .continuousAutoExposure)
        }
    }

    @Test func aBiasBracketMovesTheAutomaticExposure() async throws {
        try await withCapture { capture in
            let session = AVCaptureSession()
            let camera = try #require(AVCaptureDevice.default(for: .video))
            session.addInput(try AVCaptureDeviceInput(device: camera))
            let output = AVCapturePhotoOutput()
            session.addOutput(output)
            session.startRunning()
            defer { session.stopRunning() }
            try await until { session._isStreaming }
            let handle = try #require(capture.sessions.first)
            let brackets = [-1, 0, 1].map { AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: Float($0)) }
            #expect(brackets.map(\.exposureTargetBias) == [-1, 0, 1])
            let delegate = BracketRecorder()
            output.capturePhoto(with: AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: nil, bracketedSettings: brackets),
                                delegate: delegate)
            try await until { delegate.finished }
            #expect(handle.photoExposures.map(\.bias) == [-1, 0, 1])
            try await until { handle.exposure?.3 == 0 }
            #expect(camera.exposureTargetBias == 0)
        }
    }

    @Test func aMoviesLocationMetadataReachesTheRecorder() async throws {
        try await withCapture { capture in
            let session = AVCaptureSession()
            let camera = try #require(AVCaptureDevice.default(for: .video))
            session.addInput(try AVCaptureDeviceInput(device: camera))
            let output = AVCaptureMovieFileOutput()
            session.addOutput(output)
            session.startRunning()
            defer { session.stopRunning() }
            try await until { session._isStreaming }
            let handle = try #require(capture.sessions.first)

            let place = AVMutableMetadataItem()
            place.identifier = .quickTimeMetadataLocationISO6709
            place.value = "+48.8577+002.2950+035.000/" as NSString
            output.metadata = [place]
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("located-\(UUID().uuidString).mp4")
            defer { try? FileManager.default.removeItem(at: url) }
            let delegate = MovieRecorder()
            output.startRecording(to: url, recordingDelegate: delegate)
            try await until { delegate.events.contains("started") }
            let location = try #require(handle.recordingLocation)
            #expect(abs(location.latitude - 48.8577) < 1e-6 && abs(location.longitude - 2.295) < 1e-6)
            output.stopRecording()
            try await until { delegate.events.contains("finished") }
            #expect(output.metadata?.count == 1)
        }
    }

    @Test func aRecordingCanLetTheCameraSwitchLenses() {
        let output = AVCaptureMovieFileOutput()
        #expect(output.primaryConstituentDeviceSwitchingBehaviorForRecording == .unsupported)
        output.isPrimaryConstituentDeviceSwitchingBehaviorForRecordingEnabled = true
        output.setPrimaryConstituentDeviceSwitchingBehaviorForRecording(.auto, restrictedSwitchingBehaviorConditions: [])
        #expect(output.primaryConstituentDeviceSwitchingBehaviorForRecording == .auto)
    }

    @Test func iso6709LocationsReadInDegreesMinutesOrSeconds() {
        let degrees = AVCaptureMovieFileOutput._iso6709("-33.8568+151.2153/")
        #expect(degrees?.latitude == -33.8568 && degrees?.longitude == 151.2153)
        let minutes = AVCaptureMovieFileOutput._iso6709("+4830.00-00015.00/")
        #expect(minutes?.latitude == 48.5 && minutes?.longitude == -0.25)
        let seconds = AVCaptureMovieFileOutput._iso6709("+403000-0733000/")
        #expect(seconds?.latitude == 40.5 && seconds?.longitude == -73.5)
        #expect(AVCaptureMovieFileOutput._iso6709("somewhere") == nil)
        #expect(AVCaptureMovieFileOutput._iso6709("+95.0+010.0/") == nil)
    }

    @Test func captureNotificationsHaveTheirObjectiveCNamesToo() {
        #expect(NSNotification.Name.AVCaptureSessionDidStartRunning == AVCaptureSession.didStartRunningNotification)
        #expect(NSNotification.Name.AVCaptureSessionRuntimeError == AVCaptureSession.runtimeErrorNotification)
        #expect(NSNotification.Name.AVCaptureDeviceWasConnected == AVCaptureDevice.wasConnectedNotification)
        #expect(NSNotification.Name.AVCaptureDeviceSubjectAreaDidChange == AVCaptureDevice.subjectAreaDidChangeNotification)
        #expect(NSNotification.Name.AVCaptureInputPortFormatDescriptionDidChange
                == AVCaptureInput.Port.formatDescriptionDidChangeNotification)
    }

    @available(*, deprecated)
    @Test func theOlderStillOutputTakesJPEGsAndBrackets() async throws {
        try await withCapture { capture in
            let session = AVCaptureSession()
            let camera = try #require(AVCaptureDevice.default(for: .video))
            session.addInput(try AVCaptureDeviceInput(device: camera))
            let output = AVCaptureStillImageOutput()
            #expect(session.canAddOutput(output))
            session.addOutput(output)
            #expect(output.availableImageDataCodecTypes == [.jpeg])
            let connection = try #require(output.connection(with: .video))

            // Not running: the handler gets an error.
            nonisolated(unsafe) var failure: Error?
            output.captureStillImageAsynchronously(from: connection) { _, error in failure = error }
            try await until { failure != nil }
            #expect((failure as? AVError)?.code == .sessionNotRunning)

            session.startRunning()
            defer { session.stopRunning() }
            try await until { session._isStreaming }
            let handle = try #require(capture.sessions.first)
            nonisolated(unsafe) var jpeg: Data?
            output.captureStillImageAsynchronously(from: connection) { buffer, _ in
                jpeg = buffer.flatMap(AVCaptureStillImageOutput.jpegStillImageNSDataRepresentation)
            }
            try await until { jpeg != nil }
            #expect(jpeg?.starts(with: [0xFF, 0xD8]) == true && !output.isCapturingStillImage)

            let brackets = [-1, 1].map { AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: Float($0)) }
            nonisolated(unsafe) var got: [Float] = []
            output.captureStillImageBracketAsynchronously(from: connection, withSettingsArray: brackets) { buffer, bracket, _ in
                if buffer != nil { got.append((bracket as? AVCaptureAutoExposureBracketedStillImageSettings)?.exposureTargetBias ?? 9) }
            }
            try await until { got.count == 2 }
            #expect(got == [-1, 1])
            #expect(handle.photoExposures.suffix(2).map(\.bias) == [-1, 1])
        }
    }

    @Test func aCustomizerCanTurnThePhoto() throws {
        // A JPEG with an EXIF block (big-endian) whose one entry is the orientation, 1.
        var jpeg: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x22, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00]
        jpeg += [0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, 0x00, 0x01]
        jpeg += [0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        jpeg += [0xFF, 0xD9]
        let photo = AVCapturePhoto(data: Data(jpeg), settings: AVCaptureResolvedPhotoSettings(uniqueID: 1, flash: false),
                                   timestamp: .zero, deviceType: nil)
        #expect(photo.metadata["Orientation"] as? Int == 1)
        #expect(photo.bracketSettings == nil && photo.depthData == nil && photo.cameraCalibrationData == nil)
        let turned = try #require(photo.fileDataRepresentation(with: Turner()))
        #expect(AVCapturePhoto.exifOrientation(turned) == 6)
        #expect(turned.count == jpeg.count)
    }
}
}

/// Turns photos a quarter turn clockwise through their EXIF orientation.
private final class Turner: NSObject, AVCapturePhotoFileDataRepresentationCustomizer {
    func replacementMetadata(for photo: AVCapturePhoto) -> [String: Any]? { ["Orientation": 6] }
}

/// Collects a bracket capture's photos.
private final class BracketRecorder: NSObject, AVCapturePhotoCaptureDelegate {
    var photos: [AVCapturePhoto] = []
    var finished = false
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        photos.append(photo)
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        finished = true
    }
}

#if !os(Android)
// iOS raises an Objective-C exception for these; AndroidKit stops the app. Exit tests run on Linux only.
@Suite struct CameraMisuseStopsTheAppTests {
    @Test func settingsNeedTheConfigurationLock() async {
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.manual])
            AVCaptureDevice.default(for: .video)?.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
        }
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.manual])
            AVCaptureDevice.default(for: .video)?.whiteBalanceMode = .locked
        }
    }

    @Test func frameDurationsOutsideTheFormatsRangesStopTheApp() async {
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.manual])
            guard let camera = AVCaptureDevice.default(for: .video) else { return }
            try? camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 120)
        }
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.manual])
            guard let camera = AVCaptureDevice.default(for: .video) else { return }
            try? camera.lockForConfiguration()
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 5)
        }
    }

    @Test func whiteBalanceGainsMustBeInRangeAndSupported() async {
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.manual])
            guard let camera = AVCaptureDevice.default(for: .video) else { return }
            try? camera.lockForConfiguration()
            camera.setWhiteBalanceModeLocked(with: .init(redGain: 0.5, greenGain: 1, blueGain: 2), completionHandler: nil)
        }
        await #expect(processExitsWith: .failure) {
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.back])
            guard let camera = AVCaptureDevice.default(for: .video) else { return }
            try? camera.lockForConfiguration()
            camera.setWhiteBalanceModeLocked(with: .init(redGain: 2, greenGain: 1, blueGain: 2), completionHandler: nil)
        }
    }
}
#endif
