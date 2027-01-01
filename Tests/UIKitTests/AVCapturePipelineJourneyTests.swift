@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKit
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVCapturePipelineJourneyTests {
    private func withCameras(_ body: (AVCaptureDevice, AVCaptureDevice) async throws -> Void) async throws {
        let capture = CaptureServicesOverride.capture
        let media = MediaServicesOverride.media
        let permissions = FakeMedia()
        permissions.grants = [.camera: .granted, .microphone: .granted]
        CaptureServicesOverride.capture = FakeCapture([FakeCapture.back, FakeCapture.front])
        MediaServicesOverride.media = permissions
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = capture
            MediaServicesOverride.media = media
            AVCaptureDevice._forgetDevices()
        }
        let rear = try #require(AVCaptureDevice(uniqueID: "camera:0"))
        let front = try #require(AVCaptureDevice(uniqueID: "camera:1"))
        try await body(rear, front)
    }

    @Test func selectACameraByLensAndExposureCapabilities() async throws {
        try await withCameras { rear, front in
            #expect(rear.modelID != front.modelID && rear.manufacturer == "Android")
            #expect(rear.isConnected && !rear.isSuspended && !rear.isVirtualDevice)
            #expect(rear.constituentDevices.isEmpty && !rear.isContinuityCamera)
            #expect(rear.isFlashAvailable && rear.isTorchAvailable && !front.hasTorch && !front.hasFlash)
            #expect(!rear.isFlashActive && !rear.isTorchActive && rear.torchLevel == 0)
            #expect(rear.minimumFocusDistance == 100 && front.minimumFocusDistance == 0)
            #expect(rear.nominalFocalLengthIn35mmFilm > 0 && !rear.isGeometricDistortionCorrectionSupported)
            let format = rear.activeFormat
            #expect(format.mediaType == .video && format.videoFieldOfView > 70 && format.videoFieldOfView < 75)
            #expect(format.geometricDistortionCorrectedVideoFieldOfView == format.videoFieldOfView)
            #expect(!format.isVideoBinned && format.videoMaxZoomFactor == 8 && format.videoZoomFactorUpscaleThreshold == 1)
            #expect(format.secondaryNativeResolutionZoomFactors.isEmpty && format.supportedDepthDataFormats.isEmpty)
            #expect(format.minISO == 50 && format.maxISO == 3200)
            #expect(abs(format.minExposureDuration.seconds - 0.0001) < 1e-8 && format.maxExposureDuration.seconds == 0.5)
            #expect(format.isVideoStabilizationSupported && !front.activeFormat.isVideoStabilizationSupported)
            #expect(format.autoFocusSystem == .contrastDetection && front.activeFormat.autoFocusSystem == .none)
            #expect(format.supportedColorSpaces == [.sRGB] && format.unsupportedCaptureOutputClasses.isEmpty)
            #expect(format.recommendedLensApertureStops == [1.8] && format.defaultLensAperture == 1.8)
            #expect(format.minLensAperture == format.maxLensAperture)
            #expect(format.isHighPhotoQualitySupported && format.isHighestPhotoQualitySupported)
            #expect(!format.isVideoHDRSupported && !format.isGlobalToneMappingSupported && !format.isMultiCamSupported)
            #expect(!format.isLowLightVideoNoiseReductionSupported && !format.isAutoVideoFrameRateSupported)
            #expect(!format.isContinuousAutoFocusTrackingSupported && !format.isCameraLensSmudgeDetectionSupported)
        }
    }

    @Test func focusAndMeteringMapSelectedRegionsToSensorPoints() async throws {
        try await withCameras { camera, _ in
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            #expect(camera.isFocusPointOfInterestSupported && camera.isExposurePointOfInterestSupported)
            #expect(!camera.isFocusRectOfInterestSupported && camera.minFocusRectOfInterestSize == .zero)
            #expect(!camera.isExposureRectOfInterestSupported && camera.minExposureRectOfInterestSize == .zero)
            let selection = CGRect(x: 0.125, y: 0.5, width: 0.25, height: 0.25)
            camera.focusRectOfInterest = selection
            camera.exposureRectOfInterest = selection
            let center = CGPoint(x: selection.midX, y: selection.midY)
            #expect(camera.focusPointOfInterest == center && camera.exposurePointOfInterest == center)
            #expect(camera.focusRectOfInterest == camera.defaultRectForFocusPoint(ofInterest: center))
            #expect(camera.exposureRectOfInterest == camera.defaultRectForExposurePoint(ofInterest: center))
            let corner = camera.defaultRectForFocusPoint(ofInterest: CGPoint(x: -1, y: 2))
            #expect(corner.minX == 0 && corner.maxY == 1)
            #expect(!camera.isAdjustingFocus && !camera.isAdjustingExposure && !camera.isAdjustingWhiteBalance)
            #expect(!camera.isAutoFocusRangeRestrictionSupported && !camera.isSmoothAutoFocusSupported)
            #expect(!camera.isVideoFrameDurationLocked && camera.exposureTargetOffset == 0)
            #expect(camera.minExposureTargetBias == -2 && camera.maxExposureTargetBias == 2)
            let stamp = await camera.setExposureTargetBias(10)
            #expect(stamp.isNumeric && camera.exposureTargetBias == 2)
            _ = await camera.setExposureTargetBias(-10)
            #expect(camera.exposureTargetBias == -2)
            #expect(!camera.isLowLightBoostSupported && !camera.isLowLightBoostEnabled)
            #expect(camera.grayWorldDeviceWhiteBalanceGains.redGain == camera.deviceWhiteBalanceGains.redGain)
        }
    }

    @Test func connectingAndRemovingPhotoOutputUpdatesBothSidesOfTheSession() async throws {
        try await withCameras { camera, _ in
            let input = try AVCaptureDeviceInput(device: camera)
            let ports = input.ports(for: .video, sourceDeviceType: camera.deviceType, sourceDevicePosition: .back)
            let port = try #require(ports.first)
            #expect(port.sourceDeviceType == camera.deviceType && port.formatDescription != nil && port.clock != nil)
            #expect(input.ports(for: .video, sourceDeviceType: nil, sourceDevicePosition: .front).isEmpty)
            #expect(!input.isAudioZoomSupported && !input.isWindNoiseRemovalSupported && !input.isExternalSyncSupported)
            // The back camera's fixed 30 fps range is one it can hold exactly.
            #expect(input.isLockedVideoFrameDurationSupported && input.isMultichannelAudioModeSupported(.none))
            #expect(camera.minSupportedLockedVideoFrameDuration == CMTime(value: 1, timescale: 30))
            let session = AVCaptureSession()
            let output = AVCapturePhotoOutput()
            session.beginConfiguration()
            session.addInput(input)
            session.addOutput(output)
            session.commitConfiguration()
            #expect(!session.isManualDeferredStartSupported && !output.isDeferredStartSupported)
            #expect(session.synchronizationClock != nil && session.masterClock != nil)
            let link = try #require(output.connections.first)
            #expect(link.isVideoMirroringSupported && link.isVideoOrientationSupported)
            #expect(link.isVideoRotationAngleSupported(180) && !link.isVideoRotationAngleSupported(30))
            link.videoRotationAngle = 180
            link.videoRotationAngle = 30
            #expect(link.videoRotationAngle == 180)
            link.preferredVideoStabilizationMode = .standard
            #expect(link.isVideoStabilizationSupported && link.activeVideoStabilizationMode == .standard)
            #expect(link.videoMaxScaleAndCropFactor == 1 && !link.isLowLightVideoNoiseReductionSupported)
            #expect(!link.isCameraIntrinsicMatrixDeliverySupported)
            session.removeConnection(link)
            #expect(output.connections.isEmpty && session.connections.isEmpty)
            session.removeOutput(output)
            session.removeInput(input)
            #expect(session.outputs.isEmpty && session.inputs.isEmpty && !session.isRunning)
        }
    }

    @Test func prepareJPEGCaptureWithoutOpeningTheCamera() async throws {
        let output = AVCapturePhotoOutput()
        #expect(output.availablePhotoFileTypes == [.jpg] && output.availablePhotoCodecTypes == [.jpeg])
        #expect(output.supportedPhotoCodecTypes(for: .jpg) == [.jpeg] && output.supportedPhotoCodecTypes(for: .mp4).isEmpty)
        #expect(output.availableRawPhotoFileTypes.isEmpty && output.availableRawPhotoCodecTypes.isEmpty)
        #expect(output.availablePhotoPixelFormatTypes.isEmpty && output.supportedPhotoPixelFormatTypes(for: .jpg).isEmpty)
        #expect(output.supportedRawPhotoPixelFormatTypes(for: .jpg).isEmpty)
        #expect(output.supportedRawPhotoCodecTypes(forRawPhotoPixelFormatType: 0, fileType: .jpg).isEmpty)
        #expect(!output.isDepthDataDeliverySupported && !output.isPortraitEffectsMatteDeliverySupported)
        #expect(!output.isCameraCalibrationDataDeliverySupported && !output.isAppleProRAWSupported)
        #expect(!output.isVirtualDeviceFusionSupported && !output.isVirtualDeviceConstituentPhotoDeliverySupported)
        #expect(!output.isContentAwareDistortionCorrectionSupported && !output.isCameraSensorOrientationCompensationSupported)
        #expect(!output.isZeroShutterLagSupported && !output.isResponsiveCaptureSupported)
        #expect(!output.isAutoDeferredPhotoDeliverySupported && !output.isConstantColorSupported)
        #expect(!output.isLensStabilizationDuringBracketedCaptureSupported && output.isShutterSoundSuppressionSupported)
        #expect(!output.isStillImageStabilizationSupported && !output.isStillImageStabilizationScene)
        #expect(!output.isDualCameraFusionSupported && !output.isDualCameraDualPhotoDeliverySupported)
        let area = CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
        let pixels = output.outputRectConverted(fromMetadataOutputRect: area)
        #expect(pixels.width > 0 && output.metadataOutputRectConverted(fromOutputRect: pixels) == area)
        let settings = AVCapturePhotoSettings()
        try await output.setPreparedPhotoSettingsArray([settings])
        #expect(output.preparedPhotoSettingsArray.first?.uniqueID == settings.uniqueID)
        let coordinator = AVCapturePhotoOutputReadinessCoordinator(photoOutput: output)
        coordinator.startTrackingCaptureRequest(using: settings)
        #expect(coordinator.captureReadiness == .sessionNotRunning)
        coordinator.stopTrackingCaptureRequest(using: settings.uniqueID)
        try await output.setPreparedPhotoSettingsArray([])
        #expect(output.preparedPhotoSettingsArray.isEmpty && output.captureReadiness == coordinator.captureReadiness)
    }
}
}
