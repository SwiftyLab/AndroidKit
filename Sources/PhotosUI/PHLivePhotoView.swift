import Foundation
import AVFoundation
import CoreGraphics
import Photos
import QuartzCore
import UIKit

/// Hears when a Live Photo view plays. Each method is optional.
@MainActor @preconcurrency public protocol PHLivePhotoViewDelegate: NSObjectProtocol {
    func livePhotoView(_ livePhotoView: PHLivePhotoView, canBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) -> Bool
    func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle)
    func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle)
    func livePhotoView(_ livePhotoView: PHLivePhotoView, extraMinimumTouchDurationFor touch: UITouch,
                       with playbackStyle: PHLivePhotoViewPlaybackStyle) -> TimeInterval
}

extension PHLivePhotoViewDelegate {
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, canBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) -> Bool { true }
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {}
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {}
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, extraMinimumTouchDurationFor touch: UITouch,
                              with playbackStyle: PHLivePhotoViewPlaybackStyle) -> TimeInterval { 0 }
}

/// The video layer's view.
final class _PHLivePhotoPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// Shows a Live Photo's still, and plays its video while it's pressed (`playbackGestureRecognizer`) or when asked
/// to. The video plays through AVFoundation's player, an Android view over UIKit's drawing (see `AVPlayerLayer`).
/// The still is drawn with the view's `contentMode`.
@MainActor open class PHLivePhotoView: UIView {
    open weak var delegate: (any PHLivePhotoViewDelegate)?

    private let imageView = UIImageView()
    private let playerView = _PHLivePhotoPlayerView()
    private var player: AVPlayer?
    private var endObserver: (any NSObjectProtocol)?
    private var hintEnd: DispatchWorkItem?
    /// The style of the playback under way, if one is.
    open private(set) var _playingStyle: PHLivePhotoViewPlaybackStyle?

    /// How long a hint plays, in seconds.
    static let hintDuration: TimeInterval = 1

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        clipsToBounds = true
        imageView.contentMode = contentMode
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)
        playerView.frame = bounds
        playerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        playerView.isHidden = true
        playerView.isUserInteractionEnabled = false
        addSubview(playerView)
        addGestureRecognizer(playbackGestureRecognizer)
    }

    /// The Live Photo shown. Setting it stops playback.
    open var livePhoto: PHLivePhoto? {
        didSet {
            guard livePhoto !== oldValue else { return }
            stopPlayback()
            imageView.image = livePhoto?._stillImage
        }
    }

    /// The part of the Live Photo shown, in the unit square.
    open var contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1) {
        didSet { imageView.layer.contentsRect = contentsRect }
    }

    /// Plays without sound.
    open var isMuted = false {
        didSet { player?.isMuted = isMuted || _playingStyle == .hint }
    }

    open override var contentMode: UIView.ContentMode {
        didSet {
            imageView.contentMode = contentMode
            playerView.playerLayer.videoGravity = Self.gravity(for: contentMode)
        }
    }

    /// A press: plays the whole video while it's held.
    open var playbackGestureRecognizer: UIGestureRecognizer { _playbackGesture }

    private lazy var _playbackGesture: UIGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer { [weak self] r in self?._pressed(r as! UILongPressGestureRecognizer) }
        recognizer.minimumPressDuration = 0.2
        return recognizer
    }()

    func _pressed(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began: startPlayback(with: .full)
        case .ended, .cancelled, .failed: stopPlayback()
        default: break
        }
    }

    /// Plays the video: all of it with sound (`.full`), or a short part without sound (`.hint`), unless the
    /// delegate says no. The still shows again at the end.
    open func startPlayback(with playbackStyle: PHLivePhotoViewPlaybackStyle) {
        guard let livePhoto, playbackStyle != .undefined else { return }
        guard delegate?.livePhotoView(self, canBeginPlaybackWith: playbackStyle) ?? true else { return }
        if _playingStyle != nil { stopPlayback() }
        delegate?.livePhotoView(self, willBeginPlaybackWith: playbackStyle)
        _playingStyle = playbackStyle
        let item = AVPlayerItem(url: livePhoto._videoURL)
        let player = AVPlayer(playerItem: item)
        player.isMuted = isMuted || playbackStyle == .hint
        self.player = player
        playerView.playerLayer.videoGravity = Self.gravity(for: contentMode)
        playerView.playerLayer.player = player
        playerView.isHidden = false
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item,
                                                             queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopPlayback() }
        }
        if playbackStyle == .hint {
            // A moment around the still.
            let start = max(0, (livePhoto._photoTime ?? 0) - Self.hintDuration / 2)
            if start > 0 { player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
            let end = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.stopPlayback() } }
            hintEnd = end
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hintDuration, execute: end)
        }
        player.play()
    }

    /// Stops the video and shows the still; the delegate hears the playback ended.
    open func stopPlayback() {
        guard let style = _playingStyle else { return }
        _playingStyle = nil
        hintEnd?.cancel()
        hintEnd = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player?.pause()
        playerView.playerLayer.player = nil
        playerView.isHidden = true
        player = nil
        delegate?.livePhotoView(self, didEndPlaybackWith: style)
    }

    static func gravity(for mode: UIView.ContentMode) -> AVLayerVideoGravity {
        switch mode {
        case .scaleAspectFill: return .resizeAspectFill
        case .scaleToFill: return .resize
        default: return .resizeAspect
        }
    }

    /// The badge that marks a Live Photo: concentric rings, struck through for `.liveOff`, white with a shadow to
    /// go over the photo for `.overContent`.
    open class func livePhotoBadgeImage(options badgeOptions: PHLivePhotoBadgeOptions = []) -> UIImage {
        let side: CGFloat = 24
        let overContent = badgeOptions.contains(.overContent)
        let color: UIColor = overContent ? .white : .darkGray
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        return renderer.image { context in
            let cg = context.cgContext
            if overContent { cg.setShadow(offset: .zero, blur: 2, color: UIColor.black.withAlphaComponent(0.5).cgColor) }
            color.setFill()
            color.setStroke()
            let center = CGPoint(x: side / 2, y: side / 2)
            UIBezierPath(ovalIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)).fill()
            let inner = UIBezierPath(ovalIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
            inner.lineWidth = 1.5
            inner.stroke()
            let outer = UIBezierPath(ovalIn: CGRect(x: 1.5, y: 1.5, width: side - 3, height: side - 3))
            outer.lineWidth = 1.5
            cg.setLineDash(phase: 0, lengths: [1.5, 2])
            outer.stroke()
            cg.setLineDash(phase: 0, lengths: [])
            if badgeOptions.contains(.liveOff) {
                let slash = UIBezierPath()
                slash.move(to: CGPoint(x: 3, y: 3))
                slash.addLine(to: CGPoint(x: side - 3, y: side - 3))
                slash.lineWidth = 2
                slash.stroke()
            }
        }
    }
}
