import Foundation
import Testing
import UIKitPlatform
import Compositor
import Rasterizer
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct OptionalServiceJourneyTests {
        private final class BasicCamera: CameraSessionHandle {
            var onEvent: ((CameraSessionEvent) -> Void)?
            var startedCamera: String?
            func setFrame(x: Int, y: Int, width: Int, height: Int) {}
            func setVisible(_ visible: Bool) {}
            func setScaling(_ scaling: VideoScaling) {}
            func start(camera: String, width: Int, height: Int) { startedCamera = camera }
            func stop() { startedCamera = nil }
            func setTorch(_ on: Bool, level: Float) {}
            func setZoom(_ factor: Double) {}
            func setFocus(_ mode: CameraControlMode, x: Double, y: Double) {}
            func setExposure(_ mode: CameraControlMode, x: Double, y: Double, bias: Float) {}
            func capturePhoto(to path: String, flash: Int, token: Int) {}
            func startRecording(to path: String, audio: Bool, maxSeconds: Double, maxBytes: Int64) {}
            func stopRecording() {}
            func pauseRecording() {}
            func resumeRecording() {}
            func destroy() {}
        }

        private final class BasicPlayer: MediaPlayerHandle {
            var onEvent: ((MediaPlayerEvent) -> Void)?
            var currentTime = 0.0
            func setFrame(x: Int, y: Int, width: Int, height: Int) {}
            func setVisible(_ visible: Bool) {}
            func setSource(_ url: String?, headers: [String: String]) {}
            func play() {}
            func pause() {}
            func seek(to seconds: Double, exact: Bool, id: Int) { currentTime = seconds }
            func setVolume(_ volume: Float) {}
            func setRate(_ rate: Float) {}
            func setScaling(_ scaling: VideoScaling) {}
            func destroy() {}
        }

        @Test func optionalCaptureControlsLeaveBasicCameraRunning() {
            let camera = BasicCamera()
            camera.start(camera: "back", width: 640, height: 480)
            camera.setManualExposure(duration: 0.01, iso: 200)
            camera.setLensFocusDistance(0.5)
            camera.setWhiteBalance(.auto)
            camera.setFrameRateRange(min: 24, max: 30)
            camera.setPhotoSize(width: 640, height: 480)
            #expect(camera.startedCamera == "back")
            camera.stop()
            #expect(camera.startedCamera == nil)
        }

        @Test func unsupportedTrackSelectionKeepsPlayhead() {
            let player = BasicPlayer()
            player.seek(to: 7, exact: true, id: 1)
            #expect(player.tracks().isEmpty)
            #expect(!player.selectTrack(0, selected: true))
            #expect(player.currentTime == 7)
        }

        private final class BasicSystem: SystemService, UserNotificationService {
            let device = DeviceDetails(name: "Test", model: "Tablet", systemVersion: "14", apiLevel: 34)
            var screenBrightness: Float?
            func battery() -> BatteryStatus? { nil }
            func displayRotation() -> Int? { nil }
            func refreshRate() -> Float? { nil }
            func setScreenBrightness(_ value: Float?) { screenBrightness = value }
            func setKeepScreenOn(_ on: Bool) {}
            func setRequestedOrientation(_ orientation: RequestedOrientation) {}
            func open(url: String, nonBrowserOnly: Bool) -> Bool { false }
            func canOpen(url: String) -> Bool { false }
            func openAppSettings() -> Bool { false }
            func takeLaunchIntent() -> LaunchIntent? { nil }
            func setShortcuts(_ shortcuts: [AppShortcut]) {}
            var onDeliverWhileActive: ((String) -> Void)?
            var onResponse: ((String) -> Void)?
            let authorizationStatus = 0
            func schedule(spec: String) -> Bool { false }
            func cancelScheduled(identifiers: [String]) {}
            func present(spec: String) {}
            func deliveredNotifications() -> String { "[]" }
            func removeDelivered(identifiers: [String]?) {}
            func setCategories(_ json: String) {}
            func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
            func setAppActive(_ active: Bool) {}
            func takeResponses() -> [String] { [] }
        }

        @Test func basicSystemHasNoThemeOrPendingAlerts() {
            let system = BasicSystem()
            system.setAppActive(true)
            #expect(system.systemAppearance() == nil)
            #expect(system.deviceColors() == nil)
            #expect(system.takeFired().isEmpty)
        }
    }
}
