@testable import AVFoundation
import CoreMedia
import Foundation
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct MediaDelegateCallbackTests {
        private func drain() async {
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        }

        @Test func preparingTheCurrentItemDeliversPrerollExactlyOnce() async throws {
            let old = MediaServicesOverride.media
            let media = FakeMedia()
            MediaServicesOverride.media = media
            defer { MediaServicesOverride.media = old }
            let empty = AVQueuePlayer(items: [])
            #expect(await empty.preroll(atRate: 1) == false)
            let items = ["first", "second", "third", "fourth"].map {
                AVPlayerItem(url: URL(fileURLWithPath: "/clips/" + $0 + ".mp4"))
            }
            let player = AVQueuePlayer(items: [items[0], items[1], items[3]])
            defer { player.removeAllItems() }
            player.insert(items[2], after: items[1])
            #expect(player.items() == items)
            let platform = try #require(media.players.first)
            let replies = Box([Bool]())
            player.preroll(atRate: 1) { ready in replies.value.append(ready) }
            #expect(replies.value.isEmpty)
            platform.onEvent?(.prepared(duration: 12, width: 640, height: 360))
            #expect(replies.value == [true])
            items[0].seek(to: CMTime(value: 3, timescale: 1), completionHandler: nil)
            #expect(platform.seeks.last?.seconds == 3)
            platform.finishSeek()
            let first = AVPlayerLayer(player: player)
            #expect(player._displayLayer === first)
            let second = AVPlayerLayer()
            second.player = player
            #expect(player._displayLayer === second)
            await Task.detached { second._sync(force: true) }.value
            await drain()
            second.player = nil
            #expect(player._displayLayer === first)
            first.player = nil
            player.advanceToNextItem()
            #expect(player.currentItem === items[1])
            player.preroll(atRate: 1) { ready in replies.value.append(ready) }
            _ = items[1]._failed(AVError(.decodeFailed))
            #expect(replies.value == [true, false])
            #expect(await player.preroll(atRate: 1) == false)
        }

        @Test func explicitVideoConnectionReceivesZoomAndRecordingFailure() async throws {
            let savedApp = UIApplication._shared
            let savedMedia = MediaServicesOverride.media
            let savedCapture = CaptureServicesOverride.capture
            let capture = FakeCapture([FakeCapture.back])
            let media = FakeMedia()
            media.grants = [.camera: .granted]
            UIApplication._shared = UIApplication()
            UIApplication.shared._scenes = [UIWindowScene(session: UISceneSession(), connectionOptions: .init())]
            MediaServicesOverride.media = media
            CaptureServicesOverride.capture = capture
            AVCaptureDevice._forgetDevices()
            defer {
                AVCaptureDevice._forgetDevices()
                CaptureServicesOverride.capture = savedCapture
                MediaServicesOverride.media = savedMedia
                UIApplication._shared = savedApp
            }
            let camera = try #require(AVCaptureDevice.default(for: .video))
            let input = try AVCaptureDeviceInput(device: camera)
            let output = AVCaptureMovieFileOutput()
            let session = AVCaptureSession()
            let preview = AVCaptureVideoPreviewLayer(session: session)
            try camera.lockForConfiguration()
            defer {
                camera.cancelVideoZoomRamp()
                camera.unlockForConfiguration()
                session.stopRunning()
                preview.session = nil
            }
            session.addInputWithNoConnections(input)
            let connection = AVCaptureConnection(inputPorts: input.ports, output: output)
            #expect(!session.canAddConnection(connection))
            session.addOutputWithNoConnections(output)
            try #require(session.canAddConnection(connection))
            session.addConnection(connection)
            #expect(output.connections.first === connection)
            session.startRunning()
            await drain()
            let handle = try #require(capture.sessions.first)
            await Task.detached { preview._sync(force: true) }.value
            camera.ramp(toVideoZoomFactor: 2, withRate: 60)
            for _ in 0..<100 where camera.isRampingVideoZoom { try await Task.sleep(for: .milliseconds(10)) }
            #expect(!camera.isRampingVideoZoom && camera.videoZoomFactor == 2)
            #expect(handle.zoom == 2)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
            defer { try? FileManager.default.removeItem(at: url) }
            let observer = MovieRecorder()
            output.startRecording(to: url, recordingDelegate: observer)
            await drain()
            try #require(output.isRecording)
            #expect(!handle.recordingAudio)
            output.pauseRecording()
            let frozen = output.recordedDuration
            #expect(output.isRecordingPaused && frozen.isNumeric)
            #expect(abs(output.recordedDuration.seconds - frozen.seconds) < 0.01)
            handle.emit(.recordingFinished(error: "No space left"))
            await drain()
            #expect(!output.isRecording)
            #expect(observer.events.last == "finished")
            #expect((observer.error as NSError?)?.localizedDescription == "No space left")
        }

        @Test func workerThreadPhotoDecodeReturnsThePlatformImage() async {
            let saved = Platforms.current
            let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
            platform.imageDecoder = { bytes in
                guard bytes == [1, 2] else { return nil }
                return Bitmap(width: 2, height: 1, pixels: [UInt8](repeating: 255, count: 8))
            }
            Platforms.current = platform
            defer { Platforms.current = saved }
            let settings = AVCaptureResolvedPhotoSettings(uniqueID: 9, flash: false)
            let photo = AVCapturePhoto(data: Data([1, 2]), settings: settings, timestamp: .zero, deviceType: nil)
            let width = await Task.detached { photo.previewCGImageRepresentation()?.width }.value
            #expect(width == 2)
            #expect(photo.fileDataRepresentation() == Data([1, 2]))
        }
    }
}
