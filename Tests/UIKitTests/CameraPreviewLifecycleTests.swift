@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite(.serialized) struct CameraPreviewLifecycleTests {
    private func withDevices(_ body: (FakeCapture) async throws -> Void) async throws {
        let previousApplication = UIApplication._shared
        let previousCapture = CaptureServicesOverride.capture
        let previousMedia = MediaServicesOverride.media
        let previousPreferred = AVCaptureDevice.userPreferredCamera
        UIApplication._shared = UIApplication()
        var rear = FakeCapture.back
        rear.physicalCameras = ["0", "2"]
        let capture = FakeCapture([rear, FakeCapture.front, FakeCapture.ultraWide])
        let access = FakeMedia()
        access.grants = [.camera: .granted, .microphone: .granted]
        CaptureServicesOverride.capture = capture
        MediaServicesOverride.media = access
        AVCaptureDevice._forgetDevices()
        defer {
            AVCaptureDevice._forgetDevices()
            AVCaptureDevice.userPreferredCamera = previousPreferred
            MediaServicesOverride.media = previousMedia
            CaptureServicesOverride.capture = previousCapture
            UIApplication._shared = previousApplication
        }
        try await body(capture)
    }

    @Test func audioInputDoesNotAdvertiseCameraOnlyCapabilities() async throws {
        try await withDevices { capture in
            let mic = try #require(AVCaptureDevice.default(for: .audio))
            #expect(mic.modelID == "Microphone" && !mic.isVirtualDevice && mic.constituentDevices.isEmpty)
            #expect(mic.supportsSessionPreset(.high) && mic.supportsSessionPreset(.medium) && mic.supportsSessionPreset(.low))
            #expect(!mic.supportsSessionPreset(.photo))
            #expect(!mic.hasFlash && !mic.hasTorch && mic._legacyFlashMode == .off)
            #expect(mic.minExposureTargetBias == 0 && mic.maxExposureTargetBias == 0)
            #expect(mic.maxAvailableVideoZoomFactor == 1 && !mic.isLockingWhiteBalanceWithCustomDeviceGainsSupported)
            #expect(mic.lensAperture == 0 && mic.exposureDuration == .zero && mic.iso == 0)
            let format = mic.activeFormat
            #expect(format.mediaType == .audio && format.videoMaxZoomFactor == 1)
            #expect(format.minExposureDuration == .zero && format.maxExposureDuration == .zero)
            #expect(format.minISO == 0 && format.maxISO == 0)
            #expect(format.defaultLensAperture == 0 && format.recommendedLensApertureStops.isEmpty)
            #expect(format.minLensAperture == 0 && format.maxLensAperture == 0)
            #expect(format.highResolutionStillImageDimensions.width == 0)
            #expect(await AVCaptureDevice.requestAccess(for: .metadata) == false)
            #expect(capture.sessions.isEmpty)
        }
    }

    private func flushMain() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    private func notify(_ name: Notification.Name) async {
        await withCheckedContinuation { done in
            OperationQueue.main.addOperation {
                NotificationCenter.default.post(name: name, object: nil)
                done.resume()
            }
        }
    }

    @Test func previewFollowsWindowVisibilityAndReconnectsAfterInterruption() async throws {
        try await withDevices { capture in
            let camera = try #require(AVCaptureDevice.default(for: .video))
            #expect(camera.isVirtualDevice && camera.constituentDevices.map(\.uniqueID) == ["camera:0", "camera:2"])
            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = .invalid
            camera.activeVideoMaxFrameDuration = .invalid
            camera.unlockForConfiguration()
            #expect(camera.activeVideoMinFrameDuration == CMTime(value: 1, timescale: 30))
            #expect(camera.activeVideoMaxFrameDuration == camera.activeVideoMinFrameDuration)
            let session = AVCaptureSession()
            let photo = AVCapturePhotoOutput()
            let preview = AVCaptureVideoPreviewLayer(session: session)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let host = UIView(frame: window.bounds)
            window.addSubview(host)
            window.isHidden = false
            host.layer.addSublayer(preview)
            preview.frame = host.bounds
            defer {
                session.stopRunning()
                preview.session = nil
                window.isHidden = true
            }
            session.addOutput(photo)
            #expect(!session.canAddOutput(AVCapturePhotoOutput()))
            session.addOutputWithNoConnections(photo)
            #expect(session.outputs.count == 1 && preview.connection == nil)
            let input = try AVCaptureDeviceInput(device: camera)
            session.addInput(input)
            let connection = try #require(preview.connection)
            #expect(!session.canAddConnection(connection))
            #expect(session.connections.count == 2 && photo.connections.count == 1)
            session.sessionPreset = .inputPriority
            session.startRunning()
            await flushMain()
            let platform = try #require(capture.sessions.first)
            #expect(preview.isPreviewing && platform.visible)
            #expect(platform.started?.width == 1920 && platform.started?.height == 1080)
            host.isHidden = true
            preview._sync(force: true)
            #expect(!platform.visible && preview.isPreviewing)
            host.isHidden = false
            preview._sync(force: true)
            #expect(platform.visible)
            await notify(UIApplication.didEnterBackgroundNotification)
            #expect(session.isInterrupted && !platform.visible && !preview.isPreviewing)
            await notify(UIApplication.willEnterForegroundNotification)
            await flushMain()
            #expect(!session.isInterrupted && platform.visible && preview.isPreviewing)
            session.stopRunning()
            #expect(!platform.visible && !preview.isPreviewing)
            session.removeInput(input)
            #expect(preview.connection == nil && photo.connections.isEmpty && session.connections.isEmpty)
            #expect(!session.canAddConnection(connection))
        }
    }

    @Test func capturedJPEGMetadataUnderstandsBothTIFFByteOrders() throws {
        let prefix = Data([0xff, 0xd8, 0xff, 0xe1, 0, 34, 69, 120, 105, 102, 0, 0])
        let little = Data([73, 73, 42, 0, 8, 0, 0, 0, 1, 0, 18, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0])
        let big = Data([77, 77, 0, 42, 0, 0, 0, 8, 0, 1, 1, 18, 0, 3, 0, 0, 0, 1, 0, 8, 0, 0])
        let settings = AVCaptureResolvedPhotoSettings(uniqueID: 3, flash: false)
        for (tags, expected) in [(little, 6), (big, 8)] {
            let bytes = prefix + tags + Data([0, 0, 0, 0, 0xff, 0xd9])
            let photo = AVCapturePhoto(data: bytes, settings: settings, timestamp: .zero, deviceType: .builtInWideAngleCamera)
            #expect(photo.metadata["Orientation"] as? Int == expected)
            #expect(photo.fileDataRepresentation() == bytes)
            let truncated = AVCapturePhoto(data: prefix, settings: settings, timestamp: .zero, deviceType: nil)
            #expect(truncated.metadata.isEmpty)
        }
    }
}
}
