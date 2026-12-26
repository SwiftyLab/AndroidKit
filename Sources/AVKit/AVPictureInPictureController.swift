import Foundation
import UIKit
import UIKitPlatform
import AVFoundation

// Picture in Picture. Android's own Picture in Picture shrinks a whole activity, which for a UIKit app is the whole
// app window, not a player layer: while it's active, the controller's player fills the window (and a video call's
// content view controller covers it), so the small window shows the video as on iOS. It needs the activity to
// declare `android:supportsPictureInPicture="true"` in the manifest; without that, or on a device without the
// feature, `isPictureInPictureSupported()` is false and starting tells the delegate it failed with
// `AVKitError.pictureInPictureStartFailed`, as on an iOS device without it.

/// Hears about a Picture in Picture controller's changes, on the main queue. Restoring the user interface is asked
/// for when the app comes back full screen (the user expanded the small window, or `stopPictureInPicture()`), not
/// when the user dismisses it.
public protocol AVPictureInPictureControllerDelegate: NSObjectProtocol {
    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error)
    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController) async -> Bool
}

extension AVPictureInPictureControllerDelegate {
    public func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                           failedToStartPictureInPictureWithError error: any Error) {}
    public func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                           restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        completionHandler(true)
    }
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController) async -> Bool { true }
}

/// The view controller a video call shows in Picture in Picture. On Android it's an ordinary view controller.
@preconcurrency @MainActor open class AVPictureInPictureVideoCallViewController: UIViewController {}

/// Controls Picture in Picture for a player layer or a video call's view. See the file's notes: on Android the whole
/// app goes into the small window, which the video fills.
open class AVPictureInPictureController: NSObject, @unchecked Sendable {
    /// What a Picture in Picture controller shows: a player layer, or a video call's view.
    open class ContentSource: NSObject, @unchecked Sendable {
        public let playerLayer: AVPlayerLayer?
        public private(set) weak var activeVideoCallSourceView: UIView?
        let _videoCallContentViewController: AVPictureInPictureVideoCallViewController?

        public init(playerLayer: AVPlayerLayer) {
            self.playerLayer = playerLayer
            _videoCallContentViewController = nil
            super.init()
        }

        @MainActor public init(activeVideoCallSourceView sourceView: UIView, contentViewController: AVPictureInPictureVideoCallViewController) {
            playerLayer = nil
            activeVideoCallSourceView = sourceView
            _videoCallContentViewController = contentViewController
            super.init()
        }

        /// The video call's view controller; a new, empty one for a player layer's source, as there's none.
        @MainActor open var activeVideoCallContentViewController: AVPictureInPictureVideoCallViewController {
            _videoCallContentViewController ?? AVPictureInPictureVideoCallViewController()
        }
    }

    /// Whether the device has Picture in Picture and the app's activity declares `supportsPictureInPicture`.
    open class func isPictureInPictureSupported() -> Bool {
        _onMain { PictureInPictureOverride.current?.isSupported ?? false }
    }

    open var contentSource: AVPictureInPictureController.ContentSource? {
        didSet { _updateAutoEnter() }
    }
    open weak var delegate: (any AVPictureInPictureControllerDelegate)?
    open var requiresLinearPlayback = false
    /// Whether the app goes into Picture in Picture on its own as the user leaves it while the video plays
    /// (`PictureInPictureParams.setAutoEnterEnabled` on Android 12 and later; on Android 11, AndroidKit's
    /// UIKitActivity enters as the user leaves).
    open var canStartPictureInPictureAutomaticallyFromInline = false {
        didSet {
            if canStartPictureInPictureAutomaticallyFromInline { Self._automatic.append(Weak(self)) }
            _updateAutoEnter()
        }
    }
    private let _initialLayer: AVPlayerLayer

    public init(contentSource: AVPictureInPictureController.ContentSource) {
        self.contentSource = contentSource
        _initialLayer = contentSource.playerLayer ?? AVPlayerLayer()
        super.init()
    }

    /// A controller for the layer. iOS returns nil where Picture in Picture isn't supported only on some older
    /// systems; here, as on current iOS, it's always made.
    public convenience init?(playerLayer: AVPlayerLayer) {
        self.init(contentSource: ContentSource(playerLayer: playerLayer))
    }

    deinit {
        _autoTimer?.cancel()
    }

    /// The content source's player layer (or the one it started with).
    open var playerLayer: AVPlayerLayer { contentSource?.playerLayer ?? _initialLayer }

    /// Whether starting would work now: supported, allowed for the app (Android's settings let the user turn it
    /// off), with something to show (a player with an item, or a video call's view), and not active already.
    open var isPictureInPicturePossible: Bool {
        Self._onMain {
            guard !_active, !_starting, let service = PictureInPictureOverride.current, service.isSupported, service.isAllowed
            else { return false }
            return _hasContent
        }
    }

    open var isPictureInPictureActive: Bool { _active }
    /// False: Android doesn't suspend Picture in Picture.
    open var isPictureInPictureSuspended: Bool { false }

    /// Asks Android to put the app in Picture in Picture. The delegate hears `willStart` at once, then `didStart` once
    /// the app is in the small window, or `failedToStart` with `AVKitError.pictureInPictureStartFailed`.
    open func startPictureInPicture() {
        Self._async { [self] in
            guard !_active, !_starting else { return }
            guard isPictureInPicturePossible, let service = PictureInPictureOverride.current else {
                delegate?.pictureInPictureController(self, failedToStartPictureInPictureWithError: AVKitError(.pictureInPictureStartFailed))
                return
            }
            Self._listen(to: service)
            _starting = true
            Self._current = self
            delegate?.pictureInPictureControllerWillStartPictureInPicture(self)
            _showContent(true)
            let size = _contentSize
            if !service.enter(width: Int(size.width), height: Int(size.height)) {
                _starting = false
                Self._current = nil
                _showContent(false)
                delegate?.pictureInPictureController(self, failedToStartPictureInPictureWithError: AVKitError(.pictureInPictureStartFailed))
            }
        }
    }

    /// Brings the app back full screen, ending Picture in Picture: the delegate hears `willStop`, is asked to restore
    /// the user interface, then hears `didStop`.
    open func stopPictureInPicture() {
        Self._async { [self] in
            guard _active, !_stopping, let service = PictureInPictureOverride.current else { return }
            _stopping = true
            delegate?.pictureInPictureControllerWillStopPictureInPicture(self)
            service.expand()
        }
    }

    /// Does nothing: the small window shows the app itself, whose player is up to date.
    open func invalidatePlaybackState() {}

    // MARK: State

    private var _active = false
    private var _starting = false
    private var _stopping = false
    /// The video call content view controller's view, while it covers the window.
    private var _coveringView: UIView?
    private var _autoTimer: DispatchSourceTimer?
    /// What this controller last told Android about entering on its own; nil before it said anything.
    private var _autoEnterSet: Bool?

    private struct Weak {
        weak var controller: AVPictureInPictureController?
        init(_ controller: AVPictureInPictureController) { self.controller = controller }
    }

    /// The controller in Picture in Picture, or starting it.
    nonisolated(unsafe) private static weak var _current: AVPictureInPictureController?
    /// Controllers that may start on their own, the latest last.
    nonisolated(unsafe) private static var _automatic: [Weak] = []
    /// The service whose events are routed here.
    nonisolated(unsafe) private static weak var _listening: AnyObject?

    private var _isVideoCall: Bool {
        guard let source = contentSource else { return false }
        return source.playerLayer == nil
    }

    private var _hasContent: Bool {
        if _isVideoCall { return contentSource?.activeVideoCallSourceView != nil }
        return playerLayer.player?.currentItem != nil
    }

    private var _contentSize: CGSize {
        if _isVideoCall { return contentSource?.activeVideoCallSourceView?.bounds.size ?? .zero }
        return playerLayer.player?.currentItem?.presentationSize ?? .zero
    }

    /// Fills the window with the video, or the video call's content, while in the small window.
    private func _showContent(_ show: Bool) {
        guard _isVideoCall, let source = contentSource else {
            playerLayer.player?._fillsWindow = show
            return
        }
        MainActor.assumeIsolated {
            if show, _coveringView == nil, let window = source.activeVideoCallSourceView?.window {
                let view: UIView = source.activeVideoCallContentViewController.view
                view.frame = window.bounds
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                window.addSubview(view)
                _coveringView = view
            } else if !show {
                _coveringView?.removeFromSuperview()
                _coveringView = nil
            }
        }
    }

    private static func _listen(to service: any PictureInPictureService) {
        guard service !== _listening else { return }
        _listening = service
        service.onEvent = { event in AVPictureInPictureController._handle(event) }
    }

    static func _handle(_ event: PictureInPictureEvent) {
        switch event {
        case .entered:
            var controller = _current
            if controller == nil {
                // Android entered on its own as the user left the app.
                _automatic.removeAll { $0.controller == nil }
                controller = _automatic.last { $0.controller?.canStartPictureInPictureAutomaticallyFromInline == true }?.controller
                guard let controller else { return }
                _current = controller
                controller.delegate?.pictureInPictureControllerWillStartPictureInPicture(controller)
                controller._showContent(true)
            }
            guard let controller, !controller._active else { return }
            controller._starting = false
            controller._active = true
            controller.delegate?.pictureInPictureControllerDidStartPictureInPicture(controller)
        case .expanded, .closed:
            guard let controller = _current, controller._active else { return }
            if !controller._stopping { controller.delegate?.pictureInPictureControllerWillStopPictureInPicture(controller) }
            let finish = {
                controller._showContent(false)
                controller._active = false
                controller._stopping = false
                _current = nil
                controller.delegate?.pictureInPictureControllerDidStopPictureInPicture(controller)
            }
            if event == .closed {
                // As on iOS, closing the small window stops the video.
                controller.playerLayer.player?.pause()
                finish()
            } else if let delegate = controller.delegate {
                delegate.pictureInPictureController(controller, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler: { _ in
                    _async { finish() }
                })
            } else {
                finish()
            }
        }
    }

    /// Keeps Android's automatic entry on while the controller may start on its own and its video plays.
    private func _updateAutoEnter() {
        Self._async { [weak self] in
            guard let self else { return }
            if self.canStartPictureInPictureAutomaticallyFromInline {
                if self._autoTimer == nil {
                    let timer = DispatchSource.makeTimerSource(queue: .main)
                    timer.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(500))
                    timer.setEventHandler { [weak self] in self?._syncAutoEnter() }
                    timer.resume()
                    self._autoTimer = timer
                }
            } else {
                self._autoTimer?.cancel()
                self._autoTimer = nil
            }
            self._syncAutoEnter()
        }
    }

    private func _syncAutoEnter() {
        guard let service = PictureInPictureOverride.current else { return }
        let playing = _isVideoCall || (playerLayer.player?.rate ?? 0) != 0
        let wanted = canStartPictureInPictureAutomaticallyFromInline && playing && _hasContent
        guard wanted != (_autoEnterSet ?? false) else { return }
        _autoEnterSet = wanted
        Self._listen(to: service)
        let size = _contentSize
        service.setAutoEnter(wanted, width: Int(size.width), height: Int(size.height))
    }

    private static func _onMain<T>(_ body: () -> T) -> T {
        if MediaPlatform.isMainQueue { return body() }
        return DispatchQueue.main.sync(execute: body)
    }

    /// Runs on the main queue after the current call returns.
    private static func _async(_ body: @escaping () -> Void) {
        nonisolated(unsafe) let body = body
        DispatchQueue.main.async { body() }
    }

    /// A button image for starting Picture in Picture (a template image: a window with a smaller one inside).
    open class var pictureInPictureButtonStartImage: UIImage { pictureInPictureButtonStartImage(compatibleWith: nil) }
    /// A button image for stopping Picture in Picture.
    open class var pictureInPictureButtonStopImage: UIImage { pictureInPictureButtonStopImage(compatibleWith: nil) }

    open class func pictureInPictureButtonStartImage(compatibleWith traitCollection: UITraitCollection?) -> UIImage {
        _buttonImage(stop: false)
    }

    open class func pictureInPictureButtonStopImage(compatibleWith traitCollection: UITraitCollection?) -> UIImage {
        _buttonImage(stop: true)
    }

    static func _buttonImage(stop: Bool) -> UIImage {
        let size = CGSize(width: 22, height: 18)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setFillColor(UIColor.black.cgColor)
            cg.setLineWidth(1.5)
            cg.stroke(CGRect(x: 1, y: 1, width: 20, height: 16))
            let inner = CGRect(x: 11, y: 9, width: 8, height: 6)
            if stop {
                cg.stroke(inner)
                cg.move(to: CGPoint(x: 4, y: 4))
                cg.addLine(to: CGPoint(x: 9, y: 9))
                cg.strokePath()
            } else {
                cg.fill(inner)
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
}
