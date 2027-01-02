import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Shows its image as the layer's contents (no drawing pass). Template images (and symbols) are tinted with
/// the view's tint color; images with appearance variants show the one for the view's traits; resizable images
/// are drawn to the view's size (nine slices) when the content mode scales to fill; animated images play.
@preconcurrency @MainActor open class UIImageView: UIView, UIAccessibilityContentSizeCategoryImageAdjusting {
    private var _image: UIImage?
    private var _highlightedImage: UIImage?
    private var _animationTimer: DispatchSourceTimer?
    private var _animationFrame = 0
    private var _animationLoops = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        super.isUserInteractionEnabled = false
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        super.isUserInteractionEnabled = false
    }

    public init(image: UIImage?) {
        super.init(frame: CGRect(origin: .zero, size: image?.size ?? .zero))
        super.isUserInteractionEnabled = false
        self.image = image
    }

    public init(image: UIImage?, highlightedImage: UIImage?) {
        super.init(frame: CGRect(origin: .zero, size: image?.size ?? .zero))
        super.isUserInteractionEnabled = false
        _highlightedImage = highlightedImage
        self.image = image
    }

    open var image: UIImage? {
        get { _image }
        set {
            _image = newValue
            _imageFrame = 0
            _updateImageAnimation()
            _updateContents()
            invalidateIntrinsicContentSize()
        }
    }

    /// Applied on top of symbol images' own configuration.
    open var preferredSymbolConfiguration: UIImage.SymbolConfiguration? {
        didSet { _updateContents(); invalidateIntrinsicContentSize() }
    }

    // MARK: Animated images

    private var _imageTimer: DispatchSourceTimer?
    private var _imageFrame = 0

    /// Plays an animated image (`UIImage.animatedImage(with:duration:)`) while the view is in a window.
    private func _updateImageAnimation() {
        _imageTimer?.cancel()
        _imageTimer = nil
        guard window != nil, let frames = _image?._images, frames.count > 1 else { return }
        let duration = _image!.duration > 0 ? _image!.duration : Double(frames.count) / 30
        let interval = duration / Double(frames.count)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self, timer] in
            MainActor.assumeIsolated {
                // A view freed while in a window never heard `didMoveToWindow`: stop its timer here.
                guard let self else { timer.cancel(); return }
                self._imageFrame += 1
                self._updateContents()
            }
        }
        timer.resume()
        _imageTimer = timer
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateImageAnimation()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateContents()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if let image = _displayedImage, image._capInsets != .zero, bounds.size != _renderedSize { _updateContents() }
    }

    private var _renderedSize: CGSize = .zero

    open var highlightedImage: UIImage? {
        get { _highlightedImage }
        set { _highlightedImage = newValue; _updateContents() }
    }

    open var isHighlighted = false { didSet { _updateContents() } }

    open override var isUserInteractionEnabled: Bool {
        get { super.isUserInteractionEnabled }
        set { super.isUserInteractionEnabled = newValue }
    }

    open override var tintColor: UIColor! {
        get { super.tintColor }
        set { super.tintColor = newValue }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        if _displayedImage?._isTemplate == true { _updateContents() }
    }

    open override var contentMode: UIView.ContentMode {
        didSet { layer.contentsGravity = Self._gravity(contentMode) }
    }

    open var preferredImageDynamicRange: UIImage.DynamicRange = .unspecified
    open var imageDynamicRange: UIImage.DynamicRange { .standard }
    open var adjustsImageSizeForAccessibilityContentSizeCategory = false

    private var _displayedImage: UIImage? {
        if isAnimating, let frames = _animationImages, !frames.isEmpty { return frames[_animationFrame % frames.count] }
        if isHighlighted, let _highlightedImage { return _highlightedImage }
        if let frames = _image?._images, frames.count > 1 { return frames[_imageFrame % frames.count] }
        return _image
    }

    func _updateContents() {
        guard var image = _displayedImage else {
            layer.contents = nil
            return
        }
        let traits = traitCollection
        if let asset = image._asset, asset._entries.count > 1 {
            let template = image._renderingMode
            image = asset.image(with: traits)
            if template != .automatic { image = image.withRenderingMode(template) }
        }
        if let preferred = preferredSymbolConfiguration, image.isSymbolImage {
            image = image.applyingSymbolConfiguration(preferred) ?? image
        }
        layer.contentsGravity = Self._gravity(contentMode)
        layer.contentsScale = image.scale
        var cg = image._uprightCGImage
        if image._capInsets != .zero, contentMode == .scaleToFill, bounds.width > 0, bounds.height > 0 {
            // Nine slices drawn at the view's size, then shown as they are.
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            let size = bounds.size
            cg = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }.cgImage
            _renderedSize = size
        }
        if image._isTemplate, let source = cg {
            cg = _ImageAssets.tinted(source, with: tintColor.resolvedColor(with: traits))
        }
        layer.contents = cg
    }

    /// The image is the contents: there's nothing to draw.
    open override func display(_ layer: CALayer) {
        _updateContents()
    }

    static func _gravity(_ mode: UIView.ContentMode) -> CALayerContentsGravity {
        switch mode {
        case .scaleToFill, .redraw: return .resize
        case .scaleAspectFit: return .resizeAspect
        case .scaleAspectFill: return .resizeAspectFill
        case .center: return .center
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .left
        case .right: return .right
        case .topLeft: return .topLeft
        case .topRight: return .topRight
        case .bottomLeft: return .bottomLeft
        case .bottomRight: return .bottomRight
        }
    }

    open override var intrinsicContentSize: CGSize {
        _displayedImage?.size ?? CGSize(width: -1, height: -1)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { _displayedImage?.size ?? .zero }

    // MARK: Animation

    private var _animationImages: [UIImage]?
    open var animationImages: [UIImage]? {
        get { _animationImages }
        set { _animationImages = newValue; if newValue == nil { stopAnimating() } }
    }
    open var highlightedAnimationImages: [UIImage]?
    open var animationDuration: TimeInterval = 0
    open var animationRepeatCount = 0
    open private(set) var isAnimating = false

    open func startAnimating() {
        guard let frames = _animationImages, !frames.isEmpty, !isAnimating else { return }
        isAnimating = true
        _animationFrame = 0
        _animationLoops = 0
        let duration = animationDuration > 0 ? animationDuration : Double(frames.count) / 30
        // A dispatch timer rather than Timer: the main thread runs Android's looper, not a RunLoop.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let interval = duration / Double(frames.count)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self, timer] in
            MainActor.assumeIsolated {
                guard let self else { timer.cancel(); return }
                self._advanceFrame()
            }
        }
        timer.resume()
        _animationTimer = timer
        _updateContents()
    }

    private func _advanceFrame() {
        guard let frames = _animationImages, !frames.isEmpty else { stopAnimating(); return }
        _animationFrame += 1
        if _animationFrame >= frames.count {
            _animationLoops += 1
            if animationRepeatCount > 0, _animationLoops >= animationRepeatCount { stopAnimating(); return }
            _animationFrame = 0
        }
        _updateContents()
    }

    open func stopAnimating() {
        _animationTimer?.cancel()
        _animationTimer = nil
        guard isAnimating else { return }
        isAnimating = false
        _updateContents()
    }

    // MARK: Symbol effects

    // Effects play as view animations of the whole symbol (see UIImageView+SymbolEffects.swift).
    var _symbolEffectRun: _SymbolEffectRun?
    var _symbolBaseAlpha: CGFloat?

    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some DiscreteSymbolEffect & IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _addSymbolEffect(effect, options: options, animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some DiscreteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _addSymbolEffect(effect, options: options, animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func addSymbolEffect(_ effect: some IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _addSymbolEffect(effect, options: options, animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func removeAllSymbolEffects(options: SymbolEffectOptions = .default, animated: Bool = true) {
        _removeSymbolEffects(animated: animated, completion: nil)
    }
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some DiscreteSymbolEffect & IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _removeSymbolEffect(ofType: effect, animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some DiscreteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _removeSymbolEffect(ofType: effect, animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func removeSymbolEffect(ofType effect: some IndefiniteSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, animated: Bool = true, completion: UISymbolEffectCompletion? = nil) {
        _removeSymbolEffect(ofType: effect, animated: animated, completion: completion)
    }

    private func _removeSymbolEffect(ofType effect: some SymbolEffect, animated: Bool, completion: UISymbolEffectCompletion?) {
        guard let playing = _symbolEffectRun?.effect, type(of: playing) == type(of: effect) else { return }
        _removeSymbolEffects(animated: animated, completion: completion)
    }
    @preconcurrency @MainActor public func setSymbolImage(_ image: UIImage, contentTransition: some ContentTransitionSymbolEffect & SymbolEffect, options: SymbolEffectOptions = .default, completion: UISymbolEffectCompletion? = nil) {
        self.image = image
    }

    // MARK: @generated stubs begin UIImageView
    // MARK: @generated stubs end
}
