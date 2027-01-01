@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

private final class OptionalPhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate, AVCapturePhotoOutputReadinessCoordinatorDelegate {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVCameraSettingsJourneyTests {
    @Test func preferredDeviceSelectionAndExposureUseTheSamePhysicalCamera() async throws {
        let oldApplication = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { UIApplication._shared = oldApplication }
        let oldCapture = CaptureServicesOverride.capture
        let oldMedia = MediaServicesOverride.media
        let oldPreferred = AVCaptureDevice.userPreferredCamera
        let permissions = FakeMedia()
        permissions.grants = [.camera: .granted, .microphone: .granted]
        // Custom exposure and white balance gains need Camera2's manual capabilities, as iOS checks them too.
        var manualBack = FakeCapture.back
        manualBack.hasManualSensor = true
        manualBack.hasManualPostProcessing = true
        CaptureServicesOverride.capture = FakeCapture([manualBack, FakeCapture.front])
        MediaServicesOverride.media = permissions
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = oldCapture
            MediaServicesOverride.media = oldMedia
            AVCaptureDevice._forgetDevices()
            AVCaptureDevice.userPreferredCamera = oldPreferred
        }
        let cameras = AVCaptureDevice.devices(for: .video)
        let back = try #require(cameras.first { $0.position == .back })
        let front = try #require(cameras.first { $0.position == .front })
        #expect(AVCaptureDevice.devices().contains(back) && AVCaptureDevice(uniqueID: back.uniqueID)?.position == .back)
        #expect(AVCaptureDevice.systemPreferredCamera === back)
        AVCaptureDevice.userPreferredCamera = front
        #expect(AVCaptureDevice.systemPreferredCamera === front)
        AVCaptureDevice.userPreferredCamera = nil
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: [back.deviceType], mediaType: .video, position: .unspecified)
        #expect(session.supportedMultiCamDeviceSets.isEmpty)
        let preview = AVCaptureVideoPreviewLayer(session: AVCaptureSession())
        let rotation = AVCaptureDevice.RotationCoordinator(device: back, previewLayer: preview)
        #expect(rotation.device === back && rotation.previewLayer === preview)
        #expect(rotation.videoRotationAngleForHorizonLevelPreview == rotation.videoRotationAngleForHorizonLevelCapture)
        try back.lockForConfiguration()
        defer { back.unlockForConfiguration() }
        let format = try #require(back.formats.first)
        back.activeFormat = format
        #expect(back.activeFormat === format && format.highResolutionStillImageDimensions.width > 0)
        let square = format.videoFieldOfView(for: .init(rawValue: "1:1"), geometricDistortionCorrected: false)
        #expect(square > 0 && square <= format.videoFieldOfView)
        #expect(back.activeVideoMinFrameDuration > .zero && back.activeVideoMaxFrameDuration >= back.activeVideoMinFrameDuration)
        #expect(back.isFlashModeSupported(.on) && !front.isFlashModeSupported(.on))
        back.flashMode = .auto
        #expect(back.flashMode == .auto)
        let exposure = await back.setExposureModeCustom(duration: CMTime(value: 1, timescale: 60), iso: 200)
        #expect(exposure.isNumeric && back.automaticallyAdjustsExposureDuration == (back.exposureMode != .custom))
        let balance = await back.setWhiteBalanceModeLocked(with: back.grayWorldDeviceWhiteBalanceGains)
        #expect(balance.isNumeric && back.whiteBalanceMode == .locked)
        let daylight: CMTime = await withCheckedContinuation { done in
            back.setWhiteBalanceModeLocked(whiteBalanceTemperatureAndTintValues: .daylight) { done.resume(returning: $0) }
        }
        #expect(daylight.isNumeric && back.whiteBalanceMode == .locked)
        #expect(back.minAvailableVideoZoomFactor == 1 && back.displayVideoZoomFactorMultiplier == 1)
        back.ramp(toVideoZoomFactor: 30, withRate: 0)
        #expect(!back.isRampingVideoZoom && back.videoZoomFactor == back.maxAvailableVideoZoomFactor)
        #expect(back.virtualDeviceSwitchOverVideoZoomFactors.isEmpty && back.dualCameraSwitchOverVideoZoomFactor == 1)
        inspectPhysicalCamera(back)
    }

    private func inspectPhysicalCamera(_ camera: AVCaptureDevice) {
        typealias Conditions = AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions
        let triggers: Conditions = [.videoZoomChanged, .focusModeChanged, .exposureModeChanged]
        #expect(triggers.rawValue == 7)
        #expect(camera.primaryConstituentDeviceSwitchingBehavior == .unsupported)
        #expect(camera.activePrimaryConstituentDeviceSwitchingBehavior == .unsupported)
        #expect(camera.primaryConstituentDeviceRestrictedSwitchingBehaviorConditions.intersection(triggers).isEmpty)
        #expect(camera.activePrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions.isEmpty)
        #expect(camera.activePrimaryConstituent == nil && camera.supportedFallbackPrimaryConstituentDevices.isEmpty)
        #expect(!camera.isPrimaryConstituentDeviceSwitchingBehaviorLockedWithDeviceSupported)
        #expect(camera.supportedExposureSignals.isEmpty && camera.activeExposureSignals.isEmpty)
        #expect(camera.spatialCaptureDiscomfortReasons.isEmpty && camera.cinematicVideoCaptureSceneMonitoringStatuses.isEmpty)
        #expect(!camera.isCameraLensSmudgeDetectionEnabled && camera.cameraLensSmudgeDetectionStatus == .disabled)
        #expect(!camera.cameraLensSmudgeDetectionInterval.isValid)
        let state = camera.systemPressureState
        let stress: AVCaptureDevice.SystemPressureState.Factors = [
            .systemTemperature, .peakPower, .depthModuleTemperature, .cameraTemperature, .batteryStress
        ]
        #expect(stress.rawValue == 31 && state.factors.intersection(stress).isEmpty)
        #expect(state.level == AVCaptureDevice.SystemPressureState.Level(rawValue: "nominal"))
        let values: [AVCaptureDevice.WhiteBalanceTemperatureAndTintValues] = [.tungsten, .fluorescent, .daylight, .cloudy, .shadow]
        #expect(values.map(\.temperature) == [3200, 4000, 5500, 6500, 7500])
        #expect(values.allSatisfy { $0.tint == AVCaptureDevice.WhiteBalanceTemperatureAndTintValues().tint })
        #expect(AVCaptureDevice.WhiteBalanceChromaticityValues() == .init(x: 0, y: 0))
    }

    @Test func copiedPhotoRequestsPrepareIndependentlyAndReportOnlyTheJPEG() async throws {
        let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        settings.flashMode = .on
        let next = AVCapturePhotoSettings(from: settings)
        let copy = try #require(settings.copy(with: nil) as? AVCapturePhotoSettings)
        settings.flashMode = .off
        #expect(Set([settings.uniqueID, next.uniqueID, copy.uniqueID]).count == 3)
        #expect(next.flashMode == .on && copy.flashMode == .on)
        #expect(next.format?[AVVideoCodecKey] as? AVVideoCodecType == .jpeg)
        #expect(next.rawPhotoPixelFormatType == 0 && next.rawFileType == nil && next.processedFileType == nil)
        #expect(next.availablePreviewPhotoPixelFormatTypes.isEmpty && next.availableEmbeddedThumbnailPhotoCodecTypes.isEmpty)
        #expect(next.availableRawEmbeddedThumbnailPhotoCodecTypes.isEmpty)
        let output = AVCapturePhotoOutput()
        #expect(!output.isFlashScene && output.maxBracketedCapturePhotoCount == 1)
        #expect(!output.isAutoRedEyeReductionSupported && !output.isLivePhotoCaptureSupported)
        #expect(AVCapturePhotoOutput.isBayerRAWPixelFormat(0x7267_6734) && !AVCapturePhotoOutput.isBayerRAWPixelFormat(0))
        let ready: Bool = await withCheckedContinuation { done in
            output.setPreparedPhotoSettingsArray([settings, next]) { result, error in done.resume(returning: result && error == nil) }
        }
        #expect(ready && output.preparedPhotoSettingsArray.last === next)
        let dimensions = CMVideoDimensions(width: 4, height: 3)
        let resolved = AVCaptureResolvedPhotoSettings(uniqueID: next.uniqueID, flash: true, dimensions: dimensions)
        #expect(resolved.uniqueID == next.uniqueID && resolved.isFlashEnabled && !resolved.isRedEyeReductionEnabled)
        #expect(resolved.photoProcessingTimeRange.duration > .zero && resolved.expectedPhotoCount == 1)
        #expect(!resolved.isContentAwareDistortionCorrectionEnabled && !resolved.isFastCapturePrioritizationEnabled)
        #expect(!resolved.isVirtualDeviceFusionEnabled && !resolved.isStillImageStabilizationEnabled && !resolved.isDualCameraFusionEnabled)
        for size in [resolved.previewDimensions, resolved.embeddedThumbnailDimensions, resolved.rawPhotoDimensions, resolved.rawEmbeddedThumbnailDimensions] {
            #expect(size.width == 0 && size.height == 0)
        }
        // A truncated JPEG must stay available as bytes without returning a bogus decoded image.
        let data = Data([0xff, 0xd8, 0xff, 0xd9])
        let photo = AVCapturePhoto(data: data, settings: resolved, timestamp: .zero, deviceType: .builtInWideAngleCamera)
        #expect(!photo.isRawPhoto && photo.resolvedSettings === resolved && photo.sourceDeviceType == .builtInWideAngleCamera)
        #expect(photo.photoCount == 1 && photo.sequenceCount == 1 && photo.lensStabilizationStatus == .unsupported)
        #expect(photo.embeddedThumbnailPhotoFormat == nil && !photo.isConstantColorFallbackPhoto)
        #expect(photo.constantColorCenterWeightedMeanConfidenceLevel == 0 && photo.metadata["GPS"] == nil)
        #expect(photo.fileDataRepresentation() == data)
        #expect(photo.cgImageRepresentation() == nil && photo.previewCGImageRepresentation() == nil)
        let jpeg = try #require(AVCapturePhoto._jpegSampleBuffer(data, timestamp: .zero, fallback: dimensions))
        #expect(AVCapturePhotoOutput.dngPhotoDataRepresentation(forRawSampleBuffer: jpeg, previewPhotoSampleBuffer: nil) == nil)
        let delegate = OptionalPhotoDelegate()
        let coordinator = AVCapturePhotoOutputReadinessCoordinator(photoOutput: output)
        coordinator.delegate = delegate
        delegate.readinessCoordinator(coordinator, captureReadinessDidChange: coordinator.captureReadiness)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("unused.mov")
        delegate.photoOutput(output, didFinishProcessingRawPhoto: nil, previewPhoto: nil, resolvedSettings: resolved, bracketSettings: nil, error: nil)
        delegate.photoOutput(output, didFinishRecordingLivePhotoMovieForEventualFileAt: url, resolvedSettings: resolved)
        delegate.photoOutput(output, didFinishProcessingLivePhotoToMovieFileAt: url, duration: .zero, photoDisplayTime: .zero,
                             resolvedSettings: resolved, error: nil)
        #expect(coordinator.captureReadiness == .sessionNotRunning)
    }
}
}
