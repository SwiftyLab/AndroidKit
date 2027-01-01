import Foundation
import CoreGraphics
import QuartzCore
import UIKit
import UIKitPlatform

/// How video fills a layer.
public struct AVLayerVideoGravity: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let resizeAspect = AVLayerVideoGravity(rawValue: "AVLayerVideoGravityResizeAspect")
    public static let resizeAspectFill = AVLayerVideoGravity(rawValue: "AVLayerVideoGravityResizeAspectFill")
    public static let resize = AVLayerVideoGravity(rawValue: "AVLayerVideoGravityResize")

    var scaling: VideoScaling {
        switch self {
        case .resizeAspectFill: return .aspectFill
        case .resize: return .fill
        default: return .aspectFit
        }
    }
}

/// Shows a player's video. AndroidKit draws UIKit into one surface, so the video is an Android view in a panel
/// window kept over the layer's frame (as `UIWebView` is): it's shown while the layer is in a visible window, not
/// hidden or transparent, and not under a presented view controller, and it's always above UIKit's drawing. It
/// isn't clipped by the layer's superlayers, corner radius or mask. Only the layer the player was given last
/// shows it.
open class AVPlayerLayer: CALayer, @unchecked Sendable {
    public required init() { super.init() }

    public override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? AVPlayerLayer { videoGravity = other.videoGravity }
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(player: AVPlayer?) {
        self.init()
        // Set it through a method: the Android build skips didSet for this assignment, which
        // would leave the player unaware of its layer.
        _setInitialPlayer(player)
    }

    private func _setInitialPlayer(_ player: AVPlayer?) {
        self.player = player
    }

    deinit {
        let timer = _timer
        DispatchQueue.main.async { timer?.cancel() }
    }

    open var player: AVPlayer? {
        didSet {
            guard oldValue !== player else { return }
            oldValue?._detach(self)
            _lastPlacement = nil
            player?._attach(self)
            _startTracking()
            _playerStateChanged()
        }
    }

    open var videoGravity: AVLayerVideoGravity = .resizeAspect {
        didSet { if oldValue != videoGravity { _lastPlacement = nil; _sync() } }
    }

    open private(set) var isReadyForDisplay = false

    /// Where the video is drawn in the layer: its size fitted or filled into the bounds.
    open var videoRect: CGRect {
        guard let size = player?.currentItem?.presentationSize, size.width > 0, size.height > 0 else { return .zero }
        switch videoGravity {
        case .resize: return bounds
        case .resizeAspectFill:
            let scale = max(bounds.width / size.width, bounds.height / size.height)
            let s = CGSize(width: size.width * scale, height: size.height * scale)
            return CGRect(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2, width: s.width, height: s.height)
        default: return AVMakeRect(aspectRatio: size, insideRect: bounds)
        }
    }

    open var pixelBufferAttributes: [String: Any]?

    func _playerStateChanged() {
        let ready = player?.currentItem?.status == .readyToPlay && (player?.currentItem?.presentationSize.width ?? 0) > 0
        if ready != isReadyForDisplay { isReadyForDisplay = ready }
    }

    // MARK: Placement

    private var _timer: DispatchSourceTimer?
    private var _lastPlacement: (x: Int, y: Int, w: Int, h: Int, visible: Bool, scaling: VideoScaling)?

    private func _startTracking() {
        guard _timer == nil, player != nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            if self.player == nil {
                self._timer?.cancel()
                self._timer = nil
                return
            }
            self._sync()
        }
        timer.resume()
        _timer = timer
    }

    /// The view whose layer tree this layer is in: the nearest layer up the tree a view draws.
    @MainActor private var _hostView: UIView? {
        var layer: CALayer? = self
        while let l = layer {
            if let view = l.delegate as? UIView { return view }
            layer = l.superlayer
        }
        return nil
    }

    /// Whether the layer can be seen: in a window, not hidden or transparent up the tree, and not under a
    /// presented view controller.
    @MainActor private func _isShown(_ view: UIView) -> Bool {
        guard let window = view.window, !window.isHidden else { return false }
        var layer: CALayer? = self
        while let l = layer {
            if l.isHidden || l.opacity <= 0.01 { return false }
            layer = l.superlayer
        }
        var top = window.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        if let top, top !== window.rootViewController, let topView = top.viewIfLoaded, !view.isDescendant(of: topView) { return false }
        return bounds.width > 0 && bounds.height > 0
    }

    /// Whether the layer can be seen, for the player choosing which of its layers shows the video.
    @MainActor var _isOnScreen: Bool {
        guard let view = _hostView else { return false }
        return _isShown(view)
    }

    /// Moves the player's native view to the layer's frame in the window's pixels, if this layer shows the player.
    func _sync(force: Bool = false) {
        guard MediaPlatform.isMainQueue else {
            DispatchQueue.main.async { [weak self] in self?._sync(force: force) }
            return
        }
        MainActor.assumeIsolated { _syncOnMain(force: force) }
    }

    @MainActor private func _syncOnMain(force: Bool) {
        guard let player, player._displayLayer === self else { return }
        var placement: (x: Int, y: Int, w: Int, h: Int, visible: Bool, scaling: VideoScaling) = (0, 0, 0, 0, false, videoGravity.scaling)
        if player._fillsWindow {
            let window = _hostView?.window
            let screen = window?.screen ?? UIScreen.main
            let size = window?.bounds.size ?? screen.bounds.size
            placement = (0, 0, Int((size.width * screen.scale).rounded()), Int((size.height * screen.scale).rounded()), true, .aspectFit)
        } else if let view = _hostView, let window = view.window, _isShown(view) {
            let scale = window.screen.scale
            let r = convert(bounds, to: window.layer)
            placement = (Int(((r.minX + window.frame.minX) * scale).rounded()), Int(((r.minY + window.frame.minY) * scale).rounded()),
                         Int((r.width * scale).rounded()), Int((r.height * scale).rounded()), true, videoGravity.scaling)
        }
        if !force, let last = _lastPlacement, last == placement { return }
        _lastPlacement = placement
        player._setFrame(x: placement.x, y: placement.y, width: placement.w, height: placement.h, visible: placement.visible,
                         scaling: placement.scaling)
    }
}
