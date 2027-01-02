@testable import AVFoundation
import AVKit
import CoreMedia
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct PlaybackRouteTests {
        private func drain() async {
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        }

        @Test func reschedulingSilentOutputReplacesThePendingStart() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480))
            buffer.frameLength = 480
            buffer.floatChannelData?[0].update(repeating: 0, count: 480)
            do {
                let writer = try AVAudioFile(forWriting: url, settings: format.settings)
                try writer.write(from: buffer)
            }
            let player = try AVAudioPlayer(contentsOf: url)
            let completed = Box(0)
            player._onFinish = { completed.value += 1 }
            defer { player.stop() }
            try #require(player.play(atTime: player.deviceCurrentTime + 60))
            try #require(player.play(atTime: player.deviceCurrentTime + 0.05))
            for _ in 0..<500 where completed.value == 0 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(completed.value == 1 && !player.isPlaying)
        }

        @Test func losingInlineContentDisablesAutomaticPictureInPicture() async throws {
            let service = FakePictureInPicture()
            let previous = PictureInPictureOverride.service
            let media = MediaServicesOverride.media
            PictureInPictureOverride.service = service
            MediaServicesOverride.media = FakeMedia()
            defer {
                PictureInPictureOverride.service = previous
                MediaServicesOverride.media = media
            }
            var view: UIView? = UIView(frame: CGRect(x: 0, y: 0, width: 160, height: 90))
            let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: try #require(view),
                contentViewController: AVPictureInPictureVideoCallViewController())
            let call = AVPictureInPictureController(contentSource: source)
            call.canStartPictureInPictureAutomaticallyFromInline = true
            await drain()
            #expect(service.autoEnter == [true])
            view = nil
            call.canStartPictureInPictureAutomaticallyFromInline = false
            await drain()
            #expect(!call.isPictureInPicturePossible)
            #expect(service.autoEnter == [true, false])

            let player = AVPlayer(url: URL(fileURLWithPath: "/clips/preview.mp4"))
            let layer = AVPlayerLayer(player: player)
            let playback = try #require(AVPictureInPictureController(playerLayer: layer))
            player.play()
            playback.canStartPictureInPictureAutomaticallyFromInline = true
            await drain()
            #expect(service.autoEnter.last == true)
            player.replaceCurrentItem(with: nil)
            playback.canStartPictureInPictureAutomaticallyFromInline = false
            await drain()
            #expect(service.autoEnter == [true, false, true, false])
            #expect(!playback.isPictureInPicturePossible && service.entered.isEmpty)
        }

        @Test func changingRouteOffTheMainQueueKeepsTheLocalSessionConsistent() async throws {
            let prior = Platforms.current
            let routes = AudioRouteOverride.service
            Platforms.current = HeadlessPlatform(fontDirectories: ["build/fonts"])
            AudioRouteOverride.service = nil
            defer {
                AudioRouteOverride.service = routes
                Platforms.current = prior
            }
            let session = AVAudioSession()
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
            try await Task.detached { try session.setActive(true) }.value
            await drain()
            try session.overrideOutputAudioPort(.speaker)
            #expect(session.category == .playAndRecord && session.mode == .voiceChat)
            try session.overrideOutputAudioPort(.none)
            try session.setActive(false)
        }

        @Test func replacingLanguagePreferencesKeepsOnlyTheLatestChoice() {
            let player = AVPlayer()
            for language in ["fr", "en"] {
                let criteria = AVPlayerMediaSelectionCriteria(preferredLanguages: [language], preferredMediaCharacteristics: nil)
                player.setMediaSelectionCriteria(criteria, forMediaCharacteristic: .audible)
                #expect(player.mediaSelectionCriteria(forMediaCharacteristic: .audible) === criteria)
            }
            player.setMediaSelectionCriteria(nil, forMediaCharacteristic: .audible)
            #expect(player.mediaSelectionCriteria(forMediaCharacteristic: .audible) == nil)
        }

        @Test func styledCaptionDrawsOnlyInsideItsTimeRange() {
            useTestFonts()
            let time = CMTime(value: 1, timescale: 1)
            let caption = AVMutableCaption("Next stop", timeRange: CMTimeRange(start: .zero, duration: time))
            caption.setTextColor(UIColor.red.cgColor, in: NSRange(location: 0, length: 4))
            let renderer = AVCaptionRenderer()
            renderer.captions = [caption]
            renderer.bounds = CGRect(x: 0, y: 0, width: 240, height: 120)
            func frame(_ second: Int64) -> Data? {
                UIGraphicsImageRenderer(size: renderer.bounds.size).image { context in
                    renderer.render(in: context.cgContext, for: CMTime(value: second, timescale: 1))
                }.pngData()
            }
            let visible = frame(0)
            #expect(visible != nil && visible != frame(2))
        }
    }
}
