import AVFoundation
@testable import AVKit
import Foundation
import Testing
@testable import UIKit

private final class DefaultPlaybackDelegate: NSObject, AVPlayerViewControllerDelegate,
                                             AVPictureInPictureControllerDelegate, AVRoutePickerViewDelegate {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVPlaybackDelegateJourneyTests {
    @Test func inlinePlayerRestoresFullScreenAndPictureInPictureByDefault() async throws {
        let player = AVPlayerViewController()
        let delegate = DefaultPlaybackDelegate()
        player.delegate = delegate
        let transition = _TransitionContext(container: UIView(), from: nil, to: player, fromView: nil, toView: player.view,
                                           animated: false, style: .fullScreen, animator: nil, interactor: nil)
        delegate.playerViewController(player, willBeginFullScreenPresentationWithAnimationCoordinator: transition)
        let breakRange = CMTimeRange(start: .zero, duration: CMTime(value: 15, timescale: 1))
        let interstitial = AVInterstitialTimeRange(timeRange: breakRange)
        delegate.playerViewController(player, willPresent: interstitial)
        delegate.playerViewController(player, didPresent: interstitial)
        delegate.playerViewController(player, willEndFullScreenPresentationWithAnimationCoordinator: transition)
        let restored = await withCheckedContinuation { done in
            delegate.playerViewController(player, restoreUserInterfaceForFullScreenExitWithCompletionHandler: { done.resume(returning: $0) })
        }
        let fullScreen = await delegate.playerViewControllerRestoreUserInterfaceForFullScreenExit(player)
        #expect(restored && fullScreen)
        delegate.playerViewControllerWillStartPictureInPicture(player)
        delegate.playerViewController(player, failedToStartPictureInPictureWithError: AVError(.unknown))
        #expect(delegate.playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(player))
        delegate.playerViewControllerDidStartPictureInPicture(player)
        delegate.playerViewControllerWillStopPictureInPicture(player)
        let returned = await withCheckedContinuation { done in
            delegate.playerViewController(player, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler: { done.resume(returning: $0) })
        }
        let inline = await delegate.playerViewControllerRestoreUserInterfaceForPictureInPictureStop(player)
        delegate.playerViewControllerDidStopPictureInPicture(player)
        #expect(returned && inline && player.delegate === delegate)
    }

    @Test func idlePictureInPictureInvalidationKeepsTheOriginalLayer() async throws {
        let layer = AVPlayerLayer()
        let controller = try #require(AVPictureInPictureController(playerLayer: layer))
        let delegate = DefaultPlaybackDelegate()
        controller.delegate = delegate
        controller.invalidatePlaybackState()
        #expect(!controller.isPictureInPictureSuspended && !controller.isPictureInPictureActive)
        delegate.pictureInPictureControllerWillStartPictureInPicture(controller)
        delegate.pictureInPictureController(controller, failedToStartPictureInPictureWithError: AVError(.unknown))
        delegate.pictureInPictureControllerDidStartPictureInPicture(controller)
        delegate.pictureInPictureControllerWillStopPictureInPicture(controller)
        let callback = await withCheckedContinuation { done in
            delegate.pictureInPictureController(controller, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler: {
                done.resume(returning: $0)
            })
        }
        let restored = await delegate.pictureInPictureController(controller)
        delegate.pictureInPictureControllerDidStopPictureInPicture(controller)
        #expect(callback && restored && controller.playerLayer === layer)
        let stop = AVPictureInPictureController.pictureInPictureButtonStopImage
        let alternate = AVPictureInPictureController.pictureInPictureButtonStopImage(compatibleWith: UITraitCollection())
        #expect(stop.size == alternate.size && stop.size.width > 0 && alternate.renderingMode == .alwaysTemplate)
    }

    @Test func decodedRoutePickerRendersAtItsIntrinsicSize() throws {
        let picker = try #require(AVRoutePickerView(coder: NSCoder()))
        let delegate = DefaultPlaybackDelegate()
        picker.delegate = delegate
        picker.frame = CGRect(origin: .zero, size: picker.intrinsicContentSize)
        delegate.routePickerViewWillBeginPresentingRoutes(picker)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: picker.intrinsicContentSize, format: format).image { _ in picker.draw(picker.bounds) }
        delegate.routePickerViewDidEndPresentingRoutes(picker)
        #expect(image.size == picker.intrinsicContentSize)
        #expect(picker.accessibilityTraits.contains(.button))
        #expect(picker.isAccessibilityElement && picker.gestureRecognizers?.count == 1)
        let placeholder = AVPlaybackUserInterfaceContentArtwork(size: image.size)
        let artwork = AVPlaybackUserInterfaceContentArtwork(size: image.size)
        let duplicate = try #require(artwork.copy() as? AVPlaybackUserInterfaceContentArtwork)
        #expect(duplicate.hash == artwork.hash && Set([artwork, placeholder, duplicate]).count == 1)
    }
}
}
