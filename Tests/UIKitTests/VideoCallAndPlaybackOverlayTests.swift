import Foundation
import Testing
import UIKitPlatform
@testable import AVFoundation
@testable import AVKit
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite(.serialized) struct VideoCallAndPlaybackOverlayTests {
    private func flushEvents() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    @Test func videoCallCoversOnlyItsHostWindowAndRestoresItOnDismissal() async throws {
        let oldApp = UIApplication._shared
        UIApplication._shared = UIApplication()
        let service = FakePictureInPicture()
        let oldService = PictureInPictureOverride.service
        PictureInPictureOverride.service = service
        defer {
            PictureInPictureOverride.service = oldService
            UIApplication._shared = oldApp
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        let source = UIView(frame: CGRect(x: 12, y: 40, width: 160, height: 90))
        window.addSubview(source)
        let video = AVPictureInPictureVideoCallViewController()
        let content = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: source, contentViewController: video)
        let controller = AVPictureInPictureController(contentSource: content)
        #expect(controller.playerLayer.player == nil && controller.isPictureInPicturePossible)
        controller.startPictureInPicture()
        await flushEvents()
        #expect(service.entered.first?.0 == 160 && service.entered.first?.1 == 90)
        #expect(video.view.superview === window && video.view.frame == window.bounds)
        service.send(.entered)
        #expect(controller.isPictureInPictureActive)
        service.send(.closed)
        #expect(video.view.superview == nil && source.superview === window)
        #expect(!controller.isPictureInPictureActive)
        service.accepts = false
        controller.startPictureInPicture()
        await flushEvents()
        #expect(service.entered.count == 2 && video.view.superview == nil)
        #expect(controller.isPictureInPicturePossible)
        let layerSource = AVPictureInPictureController.ContentSource(playerLayer: AVPlayerLayer())
        controller.contentSource = layerSource
        await flushEvents()
        #expect(layerSource.activeVideoCallContentViewController !== video)
        #expect(!controller.isPictureInPicturePossible)
    }

    @Test func actualPlaybackControlTapsPauseWithoutLeakingMetadataBetweenItems() throws {
        let controller = AVPlayerViewController()
        #expect(!controller.isReadyForDisplay && controller.selectedSpeed?.rate == 1)
        let first = AVPlayerItem(asset: AVMutableComposition())
        let second = AVPlayerItem(asset: AVMutableComposition())
        let title = AVMutableMetadataItem()
        title.identifier = .iTunesMetadataSongName
        title.value = "Preview" as NSString
        first.externalMetadata = [title]
        second.externalMetadata = [AVMutableMetadataItem()]
        #expect(first.externalMetadata.first === title)
        first.externalMetadata = []
        #expect(first.externalMetadata.isEmpty && second.externalMetadata.count == 1)
        second.externalMetadata = []
        let player = AVPlayer(playerItem: first)
        controller.player = player
        controller.loadViewIfNeeded()
        let tap = try #require(controller.view.subviews.last?.gestureRecognizers?.first)
        tap.state = .ended
        #expect(player.rate == 1)
        tap.state = .possible
        tap.state = .ended
        #expect(player.rate == 0)
        controller.player = nil
    }

    @Test func presentingSpeakerUsesViewTintWithoutAnActiveColor() async throws {
        let system = HeadlessSystem()
        let previous = SystemPlatforms.override
        SystemPlatforms.override = system
        defer { SystemPlatforms.override = previous }
        system.openableSystemSettings.insert("android.settings.panel.action.VOLUME")
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
        picker.activeTintColor = nil
        picker.tintColor = .systemGreen
        let tap = try #require(picker.gestureRecognizers?.first)
        tap.state = .ended
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: picker.bounds.size, format: format).image { _ in picker.draw(picker.bounds) }
        #expect(system.openedSystemSettings.count == 1)
        #expect(image.size == picker.bounds.size)
        let active = UIApplication.didBecomeActiveNotification
        await withCheckedContinuation { done in
            OperationQueue.main.addOperation {
                NotificationCenter.default.post(name: active, object: nil)
                done.resume()
            }
        }
    }

    @Test func archivedPlaybackOptionWithoutOptionalFieldsHasNoAssumedLanguage() throws {
        let archive = NSKeyedArchiver(requiringSecureCoding: true)
        archive.encode("Subtitles", forKey: "displayName")
        archive.encode("cc", forKey: "identifier")
        archive.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        defer { decoder.finishDecoding() }
        let selection = try #require(AVPlaybackUserInterfaceMediaSelectionOption(coder: decoder))
        #expect(selection.displayName == "Subtitles" && selection.identifier == "cc")
        #expect(selection.language == nil && selection.mediaCharacteristics.isEmpty)
    }
}
}
