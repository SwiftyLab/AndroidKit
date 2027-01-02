import Foundation
import UIKit
import AVFoundation

/// Hears about a player view controller's full-screen, Picture in Picture and interstitial changes. Android has no
/// full-screen presentation or interstitials here; Picture in Picture is reported when the controller starts it on
/// its own (`canStartPictureInPictureAutomaticallyFromInline`).
@preconcurrency @MainActor public protocol AVPlayerViewControllerDelegate: AnyObject {
    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willBeginFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator)
    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator)
    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerWillStopPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool
    func playerViewController(_ playerViewController: AVPlayerViewController, failedToStartPictureInPictureWithError error: any Error)
    func playerViewController(_ playerViewController: AVPlayerViewController,
                              restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void)
    func playerViewControllerRestoreUserInterfaceForPictureInPictureStop(_ playerViewController: AVPlayerViewController) async -> Bool
    func playerViewController(_ playerViewController: AVPlayerViewController,
                              restoreUserInterfaceForFullScreenExitWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void)
    func playerViewControllerRestoreUserInterfaceForFullScreenExit(_ playerViewController: AVPlayerViewController) async -> Bool
    func playerViewController(_ playerViewController: AVPlayerViewController, willPresent interstitial: AVInterstitialTimeRange)
    func playerViewController(_ playerViewController: AVPlayerViewController, didPresent interstitial: AVInterstitialTimeRange)
}

extension AVPlayerViewControllerDelegate {
    public func playerViewController(_ playerViewController: AVPlayerViewController,
                                     willBeginFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator) {}
    public func playerViewController(_ playerViewController: AVPlayerViewController,
                                     willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator) {}
    public func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerWillStopPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool { true }
    public func playerViewController(_ playerViewController: AVPlayerViewController, failedToStartPictureInPictureWithError error: any Error) {}
    public func playerViewController(_ playerViewController: AVPlayerViewController,
                                     restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        completionHandler(true)
    }
    public func playerViewControllerRestoreUserInterfaceForPictureInPictureStop(_ playerViewController: AVPlayerViewController) async -> Bool { true }
    public func playerViewController(_ playerViewController: AVPlayerViewController,
                                     restoreUserInterfaceForFullScreenExitWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        completionHandler(true)
    }
    public func playerViewControllerRestoreUserInterfaceForFullScreenExit(_ playerViewController: AVPlayerViewController) async -> Bool { true }
    public func playerViewController(_ playerViewController: AVPlayerViewController, willPresent interstitial: AVInterstitialTimeRange) {}
    public func playerViewController(_ playerViewController: AVPlayerViewController, didPresent interstitial: AVInterstitialTimeRange) {}
}

/// The view an `AVPlayerViewController` shows its video in.
final class _AVPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// Shows a player's video full size in its view, with simple controls: a tap plays or pauses, and a bar along
/// the bottom shows where playback is (while `showsPlaybackControls`). There's no full-screen button, Picture in
/// Picture button, AirPlay or subtitle menu; with `allowsPictureInPicturePlayback` and
/// `canStartPictureInPictureAutomaticallyFromInline`, the app goes into Picture in Picture as the user leaves it
/// while the video plays (see `AVPictureInPictureController`). The video is an Android view over UIKit's drawing (see `AVPlayerLayer`), so
/// `contentOverlayView` and the controls are drawn under it, visible only where the video doesn't cover them
/// (the letterbox bars, with the default gravity).
@preconcurrency @MainActor open class AVPlayerViewController: UIViewController {
    open var player: AVPlayer? {
        didSet {
            _playerView?.playerLayer.player = player
            _observePlayer()
        }
    }

    open var showsPlaybackControls = true { didSet { _controls?.isHidden = !showsPlaybackControls } }
    open var videoGravity: AVLayerVideoGravity = .resizeAspect { didSet { _playerView?.playerLayer.videoGravity = videoGravity } }
    open weak var delegate: (any AVPlayerViewControllerDelegate)?
    open var entersFullScreenWhenPlaybackBegins = false
    open var exitsFullScreenWhenPlaybackEnds = false
    open var allowsPictureInPicturePlayback = false { didSet { _updatePictureInPicture() } }
    open var canStartPictureInPictureAutomaticallyFromInline = false { didSet { _updatePictureInPicture() } }
    open var updatesNowPlayingInfoCenter = true
    open var requiresLinearPlayback = false
    open var showsTimecodes = false
    open var allowsVideoFrameAnalysis = false
    /// The speeds the controller offers; selecting one with `selectSpeed(_:)` plays at its rate.
    open var speeds: [AVPlaybackSpeed] = AVPlaybackSpeed.systemDefaultSpeeds
    /// The speed last selected, or the one of `speeds` matching the player's `defaultRate`.
    open var selectedSpeed: AVPlaybackSpeed? {
        if let _selectedSpeed { return _selectedSpeed }
        let rate = player?.defaultRate ?? 1
        return speeds.first { $0.rate == rate }
    }
    private var _selectedSpeed: AVPlaybackSpeed?
    /// Plays at the speed's rate from now on: the player's `defaultRate` becomes it, and a playing player
    /// changes rate at once.
    open func selectSpeed(_ speed: AVPlaybackSpeed) {
        _selectedSpeed = speed
        guard let player else { return }
        player.defaultRate = speed.rate
        if player.rate != 0 { player.rate = speed.rate }
    }
    /// Kept: Android's video view shows what the decoder gives it.
    open var preferredDisplayDynamicRange: AVDisplayDynamicRange = .automatic
    /// Kept: the video is drawn by Android's player, not through pixel buffers.
    open var pixelBufferAttributes: [String: Any]?
    /// Kept: Android's player doesn't analyze frames.
    open var videoFrameAnalysisTypes: AVVideoFrameAnalysisType = .default
    /// Visual Look Up's toggle.
    @available(Android, unavailable, message: "Not available on Android: Visual Look Up is an Apple service")
    open var toggleLookupAction: UIAction { UIAction { _ in } }
    open var isReadyForDisplay: Bool { _playerView?.playerLayer.isReadyForDisplay ?? false }
    open var videoBounds: CGRect {
        guard let view = _playerView else { return .zero }
        return view.playerLayer.videoRect
    }
    /// Over the video's area; see the class's notes on what's drawn over the video.
    open private(set) var contentOverlayView: UIView?

    private var _playerView: _AVPlayerView?
    private var _controls: UIView?
    private var _progress: UIProgressView?
    private var _timeObserver: Any?
    private weak var _observedPlayer: AVPlayer?
    private var _pictureInPicture: AVPictureInPictureController?
    private var _pictureInPictureRelay: _PictureInPictureRelay?

    open override func loadView() {
        let view = _AVPlayerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = videoGravity
        view.playerLayer.player = player
        let overlay = UIView()
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.isUserInteractionEnabled = false
        view.addSubview(overlay)
        contentOverlayView = overlay
        let controls = UIView()
        controls.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controls.isHidden = !showsPlaybackControls
        let progress = UIProgressView(progressViewStyle: .default)
        progress.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        controls.addSubview(progress)
        view.addSubview(controls)
        let tap = UITapGestureRecognizer()
        tap.addTarget { [weak self] _ in self?._togglePlayback() }
        controls.addGestureRecognizer(tap)
        _controls = controls
        _progress = progress
        _playerView = view
        self.view = view
        _observePlayer()
        _updatePictureInPicture()
    }

    /// The controller that starts Picture in Picture on its own, while both settings allow it.
    private func _updatePictureInPicture() {
        let wanted = allowsPictureInPicturePlayback && canStartPictureInPictureAutomaticallyFromInline
        if wanted, _pictureInPicture == nil, let view = _playerView {
            let controller = AVPictureInPictureController(contentSource: .init(playerLayer: view.playerLayer))
            let relay = _PictureInPictureRelay(self)
            controller.delegate = relay
            controller.canStartPictureInPictureAutomaticallyFromInline = true
            _pictureInPicture = controller
            _pictureInPictureRelay = relay
        } else if !wanted, let controller = _pictureInPicture {
            controller.canStartPictureInPictureAutomaticallyFromInline = false
            _pictureInPicture = nil
            _pictureInPictureRelay = nil
        }
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let view = _playerView else { return }
        contentOverlayView?.frame = view.bounds
        _controls?.frame = view.bounds
        _progress?.frame = CGRect(x: 16, y: view.bounds.height - view.safeAreaInsets.bottom - 24, width: max(0, view.bounds.width - 32), height: 4)
    }

    func _togglePlayback() {
        guard let player, showsPlaybackControls else { return }
        if player.rate > 0 { player.pause() } else { player.play() }
    }

    private func _observePlayer() {
        if let observer = _timeObserver { _observedPlayer?.removeTimeObserver(observer) }
        _timeObserver = nil
        _observedPlayer = player
        guard let player, isViewLoaded else { return }
        _timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, let duration = self.player?.currentItem?.duration, duration.isNumeric, duration.seconds > 0 else { return }
                self._progress?.progress = Float(max(0, min(1, time.seconds / duration.seconds)))
            }
        }
    }
}

/// Passes a player view controller's Picture in Picture changes to its delegate.
final class _PictureInPictureRelay: NSObject, AVPictureInPictureControllerDelegate, @unchecked Sendable {
    weak var owner: AVPlayerViewController?

    init(_ owner: AVPlayerViewController) { self.owner = owner }

    private func tell(_ body: @MainActor (AVPlayerViewController, any AVPlayerViewControllerDelegate) -> Void) {
        MainActor.assumeIsolated {
            guard let owner, let delegate = owner.delegate else { return }
            body(owner, delegate)
        }
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        tell { $1.playerViewControllerWillStartPictureInPicture($0) }
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        tell { $1.playerViewControllerDidStartPictureInPicture($0) }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error) {
        tell { $1.playerViewController($0, failedToStartPictureInPictureWithError: error) }
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        tell { $1.playerViewControllerWillStopPictureInPicture($0) }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        tell { $1.playerViewControllerDidStopPictureInPicture($0) }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        var told = false
        tell { owner, delegate in
            told = true
            delegate.playerViewController(owner, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler: completionHandler)
        }
        if !told { completionHandler(true) }
    }
}
