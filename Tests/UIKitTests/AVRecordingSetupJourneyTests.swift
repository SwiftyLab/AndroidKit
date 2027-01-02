@testable import AVFoundation
import CoreMedia
import Dispatch
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

private final class RecordingSetupDelegate: NSObject, AVCaptureSessionDeferredStartDelegate, AVCaptureFileOutputRecordingDelegate {
    var starting: AVCaptureSession?
    var completion: ((Bool) -> Void)?

    func sessionWillRunDeferredStart(_ session: AVCaptureSession) { starting = session }
    func sessionDidRunDeferredStart(_ session: AVCaptureSession) { completion?(starting === session) }
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection],
                    error: (any Error)?) {}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVRecordingSetupJourneyTests {
    @Test func deferredStartAndMirroredPreviewUseTheConfiguredSession() async throws {
        let old = UIApplication._shared
        UIApplication._shared = UIApplication()
        let capture = CaptureServicesOverride.capture
        let media = MediaServicesOverride.media
        let preferred = AVCaptureDevice.userPreferredCamera
        let permissions = FakeMedia()
        permissions.grants = [.camera: .granted]
        CaptureServicesOverride.capture = FakeCapture([FakeCapture.back])
        MediaServicesOverride.media = permissions
        AVCaptureDevice._forgetDevices()
        defer {
            CaptureServicesOverride.capture = capture
            MediaServicesOverride.media = media
            AVCaptureDevice._forgetDevices()
            AVCaptureDevice.userPreferredCamera = preferred
            UIApplication._shared = old
        }
        let device = try #require(AVCaptureDevice.default(for: .video))
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureMovieFileOutput()
        let session = AVCaptureSession()
        let delegate = RecordingSetupDelegate()
        let queue = DispatchQueue.main
        session.setDeferredStartDelegate(delegate, deferredStartDelegateCallbackQueue: queue)
        #expect(session.deferredStartDelegate === delegate && session.deferredStartDelegateCallbackQueue != nil)
        let ordered = await withCheckedContinuation { done in
            delegate.completion = { done.resume(returning: $0) }
            session.runDeferredStartWhenNeeded()
        }
        #expect(ordered && delegate.starting === session)
        session.setDeferredStartDelegate(nil, deferredStartDelegateCallbackQueue: nil)
        #expect(session.deferredStartDelegate == nil && session.deferredStartDelegateCallbackQueue == nil)
        #expect(!session.supportsControls && !session.isMultitaskingCameraAccessSupported)
        #expect(!AVCaptureMultiCamSession.isMultiCamSupported && AVCaptureMultiCamSession().systemPressureCost == 0)
        #expect(AVCaptureSession.Preset(AVCaptureSession.Preset.high.rawValue) == .high)
        session.beginConfiguration()
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        let connection = try #require(output.connection(with: .video))
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
        connection.videoOrientation = .portrait
        #expect(connection.isVideoMirrored && connection.videoOrientation == .portrait)
        connection.enablesVideoStabilizationWhenAvailable = true
        #expect(connection.enablesVideoStabilizationWhenAvailable)
        #expect(connection.isVideoStabilizationEnabled == connection.isVideoStabilizationSupported)
        let preview = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        #expect(preview.connection == nil && !preview.isDeferredStartSupported)
        preview.videoGravity = .resize
        preview.frame = CGRect(x: 0, y: 0, width: 640, height: 480)
        let region = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let drawn = preview.layerRectConverted(fromMetadataOutputRect: region)
        #expect(drawn.width > 0 && preview.metadataOutputRectConverted(fromLayerRect: drawn) == region)
        let duplicate = AVCaptureVideoPreviewLayer(layer: preview)
        #expect(duplicate.videoGravity == preview.videoGravity)
        let decoded = try #require(AVCaptureVideoPreviewLayer(coder: NSCoder()))
        #expect(decoded.connection == nil)
        let format = device.activeFormat
        #expect(!format.isBackgroundReplacementSupported && !device.isBackgroundReplacementActive)
        #expect(!format.isCinematicVideoCaptureSupported && !input.isCinematicVideoCaptureSupported)
        #expect(!format.isCinematicVideoMetadataCaptureSupported && !output.isCinematicVideoMetadataCaptureSupported)
        #expect(!format.isEdgeLightSupported && !AVCaptureDevice.isEdgeLightActive)
        #expect(!format.isPortraitEffectSupported && !device.isPortraitEffectActive && !format.isPortraitEffectsMatteStillImageDeliverySupported)
        #expect(!format.isStudioLightSupported && !device.isStudioLightActive && !format.reactionEffectsSupported)
        #expect(!format.isSpatialVideoCaptureSupported && !output.isSpatialVideoCaptureSupported && !format.isSmartFramingSupported)
        #expect(output.availableVideoCodecTypes.contains(.h264) && !output.isProVideoStorageSupported)
        #expect(output.primaryConstituentDeviceSwitchingBehaviorForRecording == .unsupported)
        #expect(output.primaryConstituentDeviceRestrictedSwitchingBehaviorConditionsForRecording.isEmpty)
        output.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.h264], for: connection)
        #expect(output.outputSettings(for: connection)[AVVideoCodecKey] as? AVVideoCodecType == .h264)
        output.setOutputSettings(nil, for: connection)
        #expect(output.outputSettings(for: connection).isEmpty && output.supportedOutputSettingsKeys(for: connection).isEmpty)
        output.setRecordsVideoOrientationAndMirroringChangesAsMetadataTrack(true, for: connection)
        #expect(!output.recordsVideoOrientationAndMirroringChangesAsMetadataTrack(for: connection))
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("unused-capture.mov")
        delegate.fileOutput(output, didStartRecordingTo: destination, from: [connection])
        delegate.fileOutput(output, didPauseRecordingTo: destination, from: [connection])
        delegate.fileOutput(output, didResumeRecordingTo: destination, from: [connection])
        #expect(output.recordedFileSize == 0 && output.recordedDuration == .zero && !output.isRecording)
        session.removeOutput(output)
        session.removeInput(input)
    }
}
}
