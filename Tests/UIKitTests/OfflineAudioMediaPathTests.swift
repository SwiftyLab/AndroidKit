@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// Uses the recorder's scheduling logic while keeping every input stream closed.
private final class ScheduledRecordingProbe: AVAudioRecorder, @unchecked Sendable {
    private(set) var requestedDurations: [TimeInterval] = []
    override var deviceCurrentTime: TimeInterval { 100 }
    override var isRecording: Bool { !requestedDurations.isEmpty }
    override func prepareToRecord() -> Bool { true }
    override func record() -> Bool {
        requestedDurations.append(0)
        return true
    }
    override func record(forDuration duration: TimeInterval) -> Bool {
        requestedDurations.append(duration)
        return true
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct OfflineAudioMediaPathTests {
        @Test func recorderDispatchesImmediateStartsAndCancelsFutureWork() throws {
            let url = _AudioCodec.temporaryURL("wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
            let recorder = try ScheduledRecordingProbe(url: url, format: format)
            #expect(recorder.record(atTime: 160, forDuration: 6))
            #expect(recorder.record(atTime: 180))
            #expect(!recorder.isRecording)
            recorder.pause()
            #expect(recorder.record(atTime: 99, forDuration: 2.25))
            #expect(recorder.record(atTime: 100))
            #expect(recorder.requestedDurations == [2.25, 0])
            recorder.stop()
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }

        @Test func preferredInputTranslatesOnlyNumericDeviceIDs() {
            let preferences = _AudioSessionPreferences()
            #expect(preferences.preferredInputDeviceID == nil)
            let port = AVAudioSessionPortDescription(portType: .usbAudio, portName: "Desk", uid: "42")
            preferences.set("preferredInput", port)
            #expect(preferences.preferredInputDeviceID == 42)
            let alias = AVAudioSessionPortDescription(portType: .usbAudio, portName: "Desk", uid: "desk")
            preferences.set("preferredInput", alias)
            #expect(preferences.preferredInputDeviceID == nil)
            preferences.set("preferredInput", nil)
            #expect(preferences.preferredInputDeviceID == nil)
        }

        @Test func typedMetadataKeysKeepTheirUnicodeBytesAcrossIdentifiers() throws {
            let key = AVMetadataKey("chapitre/été")
            let id = try #require(AVMetadataItem.identifier(forKey: key, keySpace: .quickTimeMetadata))
            #expect(id.rawValue.hasSuffix("/chapitre%2F%C3%A9t%C3%A9"))
            #expect(AVMetadataItem.key(forIdentifier: id) as? String == key.rawValue)
            #expect(AVMetadataItem.keySpace(forIdentifier: id) == .quickTimeMetadata)
        }

        private final class CameraScene: UIWindowScene {
            var rotation: UIInterfaceOrientation = .portrait
            override var interfaceOrientation: UIInterfaceOrientation { rotation }
        }

        @Test func previewAndCaptureUseTheSameWindowOrientationWithoutStartingTheCamera() throws {
            let oldApp = UIApplication._shared
            let oldCapture = CaptureServicesOverride.capture
            UIApplication._shared = UIApplication()
            CaptureServicesOverride.capture = FakeCapture([FakeCapture.back])
            AVCaptureDevice._forgetDevices()
            defer {
                AVCaptureDevice._forgetDevices()
                CaptureServicesOverride.capture = oldCapture
                UIApplication._shared = oldApp
            }
            let scene = CameraScene(session: UISceneSession(), connectionOptions: .init())
            UIApplication.shared._scenes = [scene]
            let device = try #require(AVCaptureDevice.default(for: .video))
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            let rotations: [(UIInterfaceOrientation, CGFloat)] = [
                (.portrait, 90), (.landscapeLeft, 180), (.portraitUpsideDown, 270), (.landscapeRight, 0),
            ]
            for (orientation, angle) in rotations {
                scene.rotation = orientation
                #expect(coordinator.videoRotationAngleForHorizonLevelPreview == angle)
                #expect(coordinator.videoRotationAngleForHorizonLevelCapture == angle)
            }
        }

        #if os(Android)
        @Test func stereoAACUsesTheRequestedBitRateAndADTSChannelLayout() throws {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
            buffer.frameLength = buffer.frameCapacity
            let planes = try #require(buffer.floatChannelData)
            for channel in 0..<2 {
                for index in 0..<Int(buffer.frameLength) {
                    planes[channel][index] = index == (channel + 1) * 2048 ? 0.25 : 0
                }
            }
            for explicitRate in [true, false] {
                let destination = _AudioCodec.temporaryURL("adts")
                defer { try? FileManager.default.removeItem(at: destination) }
                var settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
                                                AVNumberOfChannelsKey: 2]
                if explicitRate { settings[AVEncoderBitRateKey] = 128_000 }
                let writer = try AVAudioFile(forWriting: destination, settings: settings)
                try writer.write(from: buffer)
                writer.close()
                let bytes = try Data(contentsOf: destination)
                try #require(bytes.count > 7)
                #expect(bytes[0] == 0xff && bytes[1] == 0xf1)
                #expect((bytes[2] >> 2) & 0x0f == 4)
                let channels = ((bytes[2] & 1) << 2) | (bytes[3] >> 6)
                #expect(channels == 2)
            }
        }
        #endif
    }
}
