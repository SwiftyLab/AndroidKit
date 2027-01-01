import Compositor
import CoreGraphics
import Foundation
import UIKitFoundationShims

/// A filter on a layer's flattened drawing (`CALayer._filters`), an Android addition behind SwiftUI's color filters
/// and blur.
public typealias _CALayerFilter = LayerFilter
/// The color matrix of a `_CALayerFilter`, on straight colors.
public typealias _CAColorMatrix = ColorMatrix

/// The pixel format a layer's backing store asks for. Layers here always draw 8-bit RGBA, whatever the format says.
public struct CALayerContentsFormat: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let RGBA8Uint = Self(rawValue: "RGBA8")
    public static let RGBA16Float = Self(rawValue: "RGBAh")
    public static let gray8Uint = Self(rawValue: "Gray8")
    /// Deep color when the screen can show it: on iOS, `RGBA16Float` on wide-color displays.
    public static let automatic = Self(rawValue: "Automatic")
}

public struct CALayerContentsGravity: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let center = Self(rawValue: "center")
    public static let top = Self(rawValue: "top")
    public static let bottom = Self(rawValue: "bottom")
    public static let left = Self(rawValue: "left")
    public static let right = Self(rawValue: "right")
    public static let topLeft = Self(rawValue: "topLeft")
    public static let topRight = Self(rawValue: "topRight")
    public static let bottomLeft = Self(rawValue: "bottomLeft")
    public static let bottomRight = Self(rawValue: "bottomRight")
    public static let resize = Self(rawValue: "resize")
    public static let resizeAspect = Self(rawValue: "resizeAspect")
    public static let resizeAspectFill = Self(rawValue: "resizeAspectFill")
}

public struct CALayerCornerCurve: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let circular = Self(rawValue: "circular")
    public static let continuous = Self(rawValue: "continuous")
}

public struct CALayerContentsFilter: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let nearest = Self(rawValue: "nearest")
    public static let linear = Self(rawValue: "linear")
    public static let trilinear = Self(rawValue: "trilinear")
}

public struct CACornerMask: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let layerMinXMinYCorner = CACornerMask(rawValue: 1 << 0)
    public static let layerMaxXMinYCorner = CACornerMask(rawValue: 1 << 1)
    public static let layerMinXMaxYCorner = CACornerMask(rawValue: 1 << 2)
    public static let layerMaxXMaxYCorner = CACornerMask(rawValue: 1 << 3)
}

public struct CAEdgeAntialiasingMask: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let layerLeftEdge = Self(rawValue: 1 << 0)
    public static let layerRightEdge = Self(rawValue: 1 << 1)
    public static let layerBottomEdge = Self(rawValue: 1 << 2)
    public static let layerTopEdge = Self(rawValue: 1 << 3)
}

public protocol CAAction {
    func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?)
}

extension NSNull: CAAction {
    public func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {}
}

public protocol CALayerDelegate: AnyObject {
    /// Return true if you filled the layer's contents yourself (iOS: implementing `display(_:)`).
    func display(_ layer: CALayer)
    func draw(_ layer: CALayer, in ctx: CGContext)
    func layerWillDraw(_ layer: CALayer)
    func layoutSublayers(of layer: CALayer)
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)?
}

extension CALayerDelegate {
    public func display(_ layer: CALayer) { layer._displayByDrawing() }
    public func draw(_ layer: CALayer, in ctx: CGContext) {}
    public func layerWillDraw(_ layer: CALayer) {}
    public func layoutSublayers(of layer: CALayer) {}
    public func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { nil }
}

/// A node in the layer tree the compositor draws. Geometry, appearance and contents are read straight
/// from here every frame; changes mark the tree dirty so a frame gets scheduled.
open class CALayer: NSObject, CAMediaTiming, @unchecked Sendable {
    // MARK: Geometry

    open var bounds: CGRect = .zero {
        didSet {
            guard bounds != oldValue else { return }
            CALayer._willAnimate(self, "bounds", oldValue)
            if bounds.size != oldValue.size {
                if needsDisplayOnBoundsChange { setNeedsDisplay() }
                setNeedsLayout()
                superlayer?._sublayersDidChange()
            }
            CALayer.markDirty()
        }
    }
    open var position: CGPoint = .zero { didSet { CALayer._willAnimate(self, "position", oldValue); if position != oldValue { CALayer.markDirty() } } }
    open var zPosition: CGFloat = 0 { didSet { CALayer._willAnimate(self, "zPosition", oldValue); CALayer.markDirty() } }
    open var anchorPoint = CGPoint(x: 0.5, y: 0.5) { didSet { CALayer._willAnimate(self, "anchorPoint", oldValue); CALayer.markDirty() } }
    open var anchorPointZ: CGFloat = 0
    open var transform: CATransform3D = CATransform3DIdentity { didSet { CALayer._willAnimate(self, "transform", oldValue); CALayer.markDirty() } }
    open var sublayerTransform: CATransform3D = CATransform3DIdentity { didSet { CALayer._willAnimate(self, "sublayerTransform", oldValue); CALayer.markDirty() } }
    open var isGeometryFlipped = false
    open var isDoubleSided = true

    open func affineTransform() -> CGAffineTransform { CATransform3DGetAffineTransform(transform) }
    open func setAffineTransform(_ m: CGAffineTransform) { transform = CATransform3DMakeAffineTransform(m) }

    /// The bounding box in the superlayer's coordinates, as on iOS (undefined for non-affine transforms).
    open var frame: CGRect {
        get {
            let t = affineTransform()
            let origin = CGPoint(x: -bounds.width * anchorPoint.x, y: -bounds.height * anchorPoint.y)
            let local = CGRect(origin: origin, size: bounds.size).applying(t)
            return local.offsetBy(dx: position.x, dy: position.y)
        }
        set {
            let t = affineTransform()
            if t.isIdentity {
                bounds.size = newValue.size
                position = CGPoint(x: newValue.minX + anchorPoint.x * newValue.width,
                                   y: newValue.minY + anchorPoint.y * newValue.height)
            } else {
                // With a transform, iOS keeps the transform and fits the center; do the same.
                position = CGPoint(x: newValue.midX + (anchorPoint.x - 0.5) * newValue.width,
                                   y: newValue.midY + (anchorPoint.y - 0.5) * newValue.height)
            }
        }
    }

    // MARK: Hierarchy

    open private(set) weak var superlayer: CALayer?
    private var _sublayers: [CALayer] = []
    open var sublayers: [CALayer]? {
        get { _sublayers.isEmpty ? nil : _sublayers }
        set {
            for l in _sublayers { l.superlayer = nil }
            _sublayers = []
            for l in newValue ?? [] { addSublayer(l) }
        }
    }
    open weak var delegate: (any CALayerDelegate)?
    open var mask: CALayer? { didSet { CALayer.markDirty() } }
    open var name: String?

    open func addSublayer(_ layer: CALayer) { insertSublayer(layer, at: UInt32(_sublayers.count)) }
    open func insertSublayer(_ layer: CALayer, at idx: UInt32) {
        if layer.superlayer === self, let i = _sublayers.firstIndex(where: { $0 === layer }) {
            _sublayers.remove(at: i)
            _sublayers.insert(layer, at: min(Int(idx), _sublayers.count))
            _sublayersDidChange()
            CALayer.markDirty()
            return
        }
        layer.removeFromSuperlayer()
        _sublayers.insert(layer, at: min(Int(idx), _sublayers.count))
        layer.superlayer = self
        setNeedsLayout()
        CALayer.markDirty()
    }
    open func insertSublayer(_ layer: CALayer, below sibling: CALayer?) {
        let i = sibling.flatMap { s in _sublayers.firstIndex { $0 === s } } ?? 0
        insertSublayer(layer, at: UInt32(i))
    }
    open func insertSublayer(_ layer: CALayer, above sibling: CALayer?) {
        let i = sibling.flatMap { s in _sublayers.firstIndex { $0 === s }.map { $0 + 1 } } ?? _sublayers.count
        insertSublayer(layer, at: UInt32(i))
    }
    open func replaceSublayer(_ old: CALayer, with new: CALayer) {
        guard let i = _sublayers.firstIndex(where: { $0 === old }) else { return }
        old.removeFromSuperlayer()
        insertSublayer(new, at: UInt32(i))
    }
    open func removeFromSuperlayer() {
        guard let s = superlayer else { return }
        s._sublayers.removeAll { $0 === self }
        superlayer = nil
        s.setNeedsLayout()
        CALayer.markDirty()
    }

    // MARK: Appearance

    open var isHidden = false { didSet { CALayer.markDirty() } }
    /// UIKit's context menu preview: the layer also draws this layer's tree, at its own origin and scaled to
    /// its bounds, as a live mirror (see `_renderNode`).
    public weak var _portalSource: CALayer? { didSet { CALayer.markDirty() } }
    /// Hidden everywhere but in a portal (a context menu's lifted source).
    public var _isHiddenOutsidePortal = false { didSet { CALayer.markDirty() } }
    nonisolated(unsafe) static var _drawingPortal = 0
    open var masksToBounds = false { didSet { CALayer.markDirty() } }
    open var opacity: Float = 1 { didSet { CALayer._willAnimate(self, "opacity", oldValue); CALayer.markDirty() } }
    open var backgroundColor: CGColor? { didSet { CALayer._willAnimate(self, "backgroundColor", oldValue); CALayer.markDirty() } }
    open var cornerRadius: CGFloat = 0 { didSet { CALayer._willAnimate(self, "cornerRadius", oldValue); CALayer.markDirty() } }
    open var maskedCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner] {
        didSet { CALayer.markDirty() }
    }
    /// Separate radii for the corners (top-left, top-right, bottom-right, bottom-left), which UIKit's
    /// `cornerConfiguration` sets; nil uses `cornerRadius` and `maskedCorners`.
    public var _cornerRadii: SIMD4<Float>? { didSet { CALayer.markDirty() } }
    /// Draws with the superlayer's corners (its presented `cornerRadius`, `maskedCorners` and `_cornerRadii`) in
    /// place of its own: UIKit's visual effect view shapes its tint and glass rim to the effect view's corners.
    public var _usesSuperlayerCorners = false { didSet { CALayer.markDirty() } }
    /// Draws the shadow only outside the layer's shape, so it doesn't darken a translucent background: UIKit's
    /// glass, whose shadow on iOS never shows through the material.
    public var _shadowExcludesShape = false { didSet { CALayer.markDirty() } }
    /// Motion-effect values added to the presented ones (UIKit's UIMotionEffect; Presentation.swift).
    public var _motionOffsets: [String: Any]? { didSet { CALayer.markDirty() } }
    open var cornerCurve: CALayerCornerCurve = .circular
    open var borderWidth: CGFloat = 0 { didSet { CALayer._willAnimate(self, "borderWidth", oldValue); CALayer.markDirty() } }
    open var borderColor: CGColor? = CGColor.black { didSet { CALayer._willAnimate(self, "borderColor", oldValue); CALayer.markDirty() } }
    open var shadowColor: CGColor? = CGColor.black { didSet { CALayer._willAnimate(self, "shadowColor", oldValue); CALayer.markDirty() } }
    open var shadowOpacity: Float = 0 { didSet { CALayer._willAnimate(self, "shadowOpacity", oldValue); CALayer.markDirty() } }
    open var shadowOffset = CGSize(width: 0, height: -3) { didSet { CALayer._willAnimate(self, "shadowOffset", oldValue); CALayer.markDirty() } }
    open var shadowRadius: CGFloat = 3 { didSet { CALayer._willAnimate(self, "shadowRadius", oldValue); CALayer.markDirty() } }
    open var shadowPath: CGPath? { didSet { CALayer._willAnimate(self, "shadowPath", oldValue); CALayer.markDirty() } }
    open var isOpaque = false
    open var allowsEdgeAntialiasing = false
    open var allowsGroupOpacity = true
    open var edgeAntialiasingMask: CAEdgeAntialiasingMask = [.layerLeftEdge, .layerRightEdge, .layerBottomEdge, .layerTopEdge]
    open var shouldRasterize = false
    open var rasterizationScale: CGFloat = 1
    open var drawsAsynchronously = false
    open var actions: [String: any CAAction]?
    open var style: [AnyHashable: Any]?
    open var compositingFilter: Any?
    open var filters: [Any]?
    open var backgroundFilters: [Any]?
    open var minificationFilter: CALayerContentsFilter = .linear
    open var magnificationFilter: CALayerContentsFilter = .linear
    open var minificationFilterBias: Float = 0
    open var wantsExtendedDynamicRangeContent = false

    // MARK: Contents

    /// A `CGImage`, or nil. (iOS also takes IOSurfaces; Android has none.)
    open var contents: Any? {
        didSet {
            contentsVersion &+= 1
            // Only images crossfade; nil to an image (a first draw) doesn't animate.
            if oldValue is CGImage, contents is CGImage { CALayer._willAnimate(self, "contents", oldValue) }
            CALayer.markDirty()
        }
    }
    open var contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { CALayer._willAnimate(self, "contentsRect", oldValue); CALayer.markDirty() } }
    open var contentsCenter = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { CALayer.markDirty() } }
    open var contentsGravity: CALayerContentsGravity = .resize { didSet { CALayer.markDirty() } }
    open var contentsScale: CGFloat = 1 { didSet { CALayer.markDirty() } }
    open var contentsFormat: CALayerContentsFormat = .RGBA8Uint
    open var needsDisplayOnBoundsChange = false
    /// Bumped whenever `contents` changes, so the compositor knows to re-upload its texture.
    public private(set) var contentsVersion = 0

    private var _needsDisplay = false
    private var _isDisplaying = false
    private var _needsLayout = false

    /// As on iOS, asking a layer to display again while it draws (a view that changes its own text or colours
    /// in `draw(_:)`) does nothing: the drawing under way is the update.
    open func setNeedsDisplay() {
        guard !_needsDisplay, !_isDisplaying else { return }
        _needsDisplay = true
        CALayer.pendingDisplay.append(Weak(self))
        CALayer.markDirty()
    }
    open func setNeedsDisplay(_ r: CGRect) { setNeedsDisplay() }
    open func needsDisplay() -> Bool { _needsDisplay }
    open class func needsDisplay(forKey key: String) -> Bool { false }
    open func displayIfNeeded() {
        guard _needsDisplay else { return }
        _needsDisplay = false
        _isDisplaying = true
        defer { _isDisplaying = false }
        display()
    }

    /// Fills `contents`: the delegate's `display(_:)` if it has one (its default draws), else `draw(in:)`.
    open func display() {
        if let delegate { delegate.display(self) } else { _displayByDrawing() }
    }

    /// Draws into a fresh backing image through `draw(in:)` and makes it the contents.
    public func _displayByDrawing() {
        let scale = max(contentsScale, 1)
        let w = Int((bounds.width * scale).rounded(.up)), h = Int((bounds.height * scale).rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0) else {
            contents = nil
            return
        }
        // Draw in the layer's own coordinates: y down from the bounds origin, in points.
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
        delegate?.layerWillDraw(self)
        let before = CALayer.drawCount
        draw(in: ctx)
        // Nothing drew (no override, or a delegate without `draw(_:in:)`): no contents, like iOS.
        contents = CALayer.drawCount == before ? nil : ctx.makeImage()
    }

    /// Override to draw; the default asks the delegate.
    open func draw(in ctx: CGContext) {
        if let delegate {
            CALayer.drawCount += 1
            delegate.draw(self, in: ctx)
        }
    }

    /// Lets a delegate's default `draw(_:in:)` (or UIView's default `draw(_:)`) say it drew nothing.
    public static func _didNotDraw() { drawCount -= 1 }
    nonisolated(unsafe) static var drawCount = 0

    open func render(in ctx: CGContext) {
        ctx.saveGState()
        if let bg = backgroundColor { ctx.setFillColor(bg); ctx.fill(bounds) }
        if let image = contents as? CGImage {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: bounds.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(image, in: CGRect(origin: .zero, size: bounds.size))
            ctx.restoreGState()
        }
        draw(in: ctx)
        for s in _sublayers where !s.isHidden {
            ctx.saveGState()
            ctx.translateBy(x: s.frame.minX - bounds.minX, y: s.frame.minY - bounds.minY)
            s.render(in: ctx)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    // MARK: Layout

    open func setNeedsLayout() {
        guard !_needsLayout else { return }
        _needsLayout = true
        CALayer.markDirty()
    }
    /// A sublayer's size or place in the order changed. A change the layout makes itself doesn't ask for another one: a
    /// layout that sizes a view twice, as a subclass's does after `super`, or orders its subviews would never come to rest.
    private func _sublayersDidChange() {
        if !_isLayingOut { setNeedsLayout() }
    }
    private var _isLayingOut = false
    open func needsLayout() -> Bool { _needsLayout }
    open func layoutIfNeeded() {
        // Lay out from the topmost ancestor that needs it, then down. As on iOS, an ancestor in the middle of its own
        // layout isn't laid out again from inside it (a collection view's data source laying out the cell it was
        // asked for, while adding that cell marked the collection view again): it finishes first, and the next
        // pass picks up what it still needs.
        var root = self
        while let s = root.superlayer, s.needsLayout(), !s._isLayingOut { root = s }
        root._layoutTree()
    }
    func _layoutTree() {
        // As on iOS, a layer isn't laid out again from inside its own layout: the mark waits for the next pass. (An app
        // can, in `viewDidLayoutSubviews`, lay out an ancestor at once that marks this layer again, without end.)
        if _needsLayout, !_isLayingOut {
            _needsLayout = false
            _isLayingOut = true
            layoutSublayers()
            _isLayingOut = false
        }
        for s in _sublayers { s._layoutTree() }
    }
    open func layoutSublayers() {
        delegate?.layoutSublayers(of: self)
    }
    open func preferredFrameSize() -> CGSize { bounds.size }
    open class func defaultValue(forKey key: String) -> Any? { nil }
    open class func defaultAction(forKey event: String) -> (any CAAction)? { nil }
    /// The action for a change, searched as on iOS: the delegate (`NSNull` stops the search, nil goes on), the
    /// `actions` dictionary, `style`'s actions, `defaultAction(forKey:)`, then the implicit animation every
    /// animatable property has, which follows the current `CATransaction`'s duration and timing function.
    open func action(forKey event: String) -> (any CAAction)? {
        if let delegate, let a = delegate.action(for: self, forKey: event) { return a }
        if let a = actions?[event] { return a }
        if let styleActions = style?["actions"] as? [String: any CAAction], let a = styleActions[event] { return a }
        if let a = type(of: self).defaultAction(forKey: event) { return a }
        guard type(of: self)._implicitlyAnimatableKeys.contains(event) || _isAnimatableExtraKey(event) else { return nil }
        let anim = CABasicAnimation(keyPath: event)
        anim.duration = CATransaction.animationDuration()
        anim.timingFunction = CATransaction.animationTimingFunction() ?? CAMediaTimingFunction(name: .default)
        return anim
    }

    static let _implicitlyAnimatableKeys: Set<String> = [
        "bounds", "position", "zPosition", "anchorPoint", "transform", "sublayerTransform", "opacity", "backgroundColor",
        "cornerRadius", "borderWidth", "borderColor", "shadowColor", "shadowOpacity", "shadowOffset", "shadowRadius",
        "shadowPath", "contents", "contentsRect", "backdropBlurRadius", "backdropSaturation",
    ]
    /// Subclasses' animatable keys (a shape layer's `strokeEnd`, a gradient's `colors`).
    func _isAnimatableExtraKey(_ key: String) -> Bool { false }

    // MARK: Coordinates

    /// Transform from this layer's coordinates to its superlayer's (affine part).
    public var _toSuperlayer: CGAffineTransform {
        let ap = CGPoint(x: bounds.minX + anchorPoint.x * bounds.width, y: bounds.minY + anchorPoint.y * bounds.height)
        return CGAffineTransform(translationX: -ap.x, y: -ap.y)
            .concatenating(affineTransform())
            .concatenating(CGAffineTransform(translationX: position.x, y: position.y))
    }

    /// `sublayerTransform`'s affine part, which applies around the anchor point as `transform` does.
    private var _toSublayers: CGAffineTransform {
        guard !CATransform3DIsIdentity(sublayerTransform) else { return .identity }
        let ap = CGPoint(x: bounds.minX + anchorPoint.x * bounds.width, y: bounds.minY + anchorPoint.y * bounds.height)
        return CGAffineTransform(translationX: -ap.x, y: -ap.y).concatenating(CATransform3DGetAffineTransform(sublayerTransform))
            .concatenating(CGAffineTransform(translationX: ap.x, y: ap.y))
    }

    /// Transform from this layer's coordinates to the root layer's.
    public var _toRoot: CGAffineTransform {
        var t = _toSuperlayer
        var l = superlayer
        while let s = l {
            t = t.concatenating(s._toSublayers).concatenating(s._toSuperlayer)
            l = s.superlayer
        }
        return t
    }

    open func convert(_ p: CGPoint, from l: CALayer?) -> CGPoint {
        let fromRoot = (l?._toRoot ?? .identity)
        return p.applying(fromRoot).applying(_toRoot.inverted())
    }
    open func convert(_ p: CGPoint, to l: CALayer?) -> CGPoint {
        p.applying(_toRoot).applying((l?._toRoot ?? .identity).inverted())
    }
    open func convert(_ r: CGRect, from l: CALayer?) -> CGRect {
        r.applying(l?._toRoot ?? .identity).applying(_toRoot.inverted())
    }
    open func convert(_ r: CGRect, to l: CALayer?) -> CGRect {
        r.applying(_toRoot).applying((l?._toRoot ?? .identity).inverted())
    }
    /// Converts between layers' local times, which each layer's `beginTime`, `speed` and `timeOffset` shift
    /// and scale from its superlayer's (nil: `CACurrentMediaTime()`'s timeline), as on iOS.
    open func convertTime(_ t: CFTimeInterval, from l: CALayer?) -> CFTimeInterval { _localTime(l?._globalTime(t) ?? t) }
    open func convertTime(_ t: CFTimeInterval, to l: CALayer?) -> CFTimeInterval {
        let global = _globalTime(t)
        return l?._localTime(global) ?? global
    }

    /// Whether the layer's own timing leaves its superlayer's time unchanged.
    var _hasDefaultTiming: Bool { beginTime == 0 && speed == 1 && timeOffset == 0 }
    /// The layer's time for its superlayer's time `t`.
    func _timeFromParent(_ t: CFTimeInterval) -> CFTimeInterval {
        _hasDefaultTiming ? t : (t - beginTime) * CFTimeInterval(speed) + timeOffset
    }
    /// The layer's local time for a time on `CACurrentMediaTime()`'s timeline.
    func _localTime(_ global: CFTimeInterval) -> CFTimeInterval {
        var chain: [CALayer] = []
        var l: CALayer? = self
        while let x = l { if !x._hasDefaultTiming { chain.append(x) }; l = x.superlayer }
        var t = global
        for x in chain.reversed() { t = x._timeFromParent(t) }
        return t
    }
    /// The time on `CACurrentMediaTime()`'s timeline for the layer's local time `t` (a paused layer's
    /// time maps to its own begin time).
    func _globalTime(_ local: CFTimeInterval) -> CFTimeInterval {
        var t = local
        var l: CALayer? = self
        while let x = l {
            if !x._hasDefaultTiming {
                t = x.speed == 0 ? x.beginTime : (t - x.timeOffset) / CFTimeInterval(x.speed) + x.beginTime
            }
            l = x.superlayer
        }
        return t
    }
    /// Whether this layer or one above it has a speed of 0, which stops its animations' clocks.
    var _isTimePaused: Bool {
        var l: CALayer? = self
        while let x = l { if x.speed == 0 { return true }; l = x.superlayer }
        return false
    }

    /// The deepest visible layer containing `p` (in the superlayer's coordinates).
    open func hitTest(_ p: CGPoint) -> CALayer? {
        guard !isHidden, opacity > 0 else { return nil }
        let local = p.applying(_toSuperlayer.inverted())
        if masksToBounds && !contains(local) { return nil }
        let inner = local.applying(_toSublayers.inverted())
        for s in _sublayers.reversed() {
            if let hit = s.hitTest(inner) { return hit }
        }
        return contains(local) ? self : nil
    }
    open func contains(_ p: CGPoint) -> Bool { bounds.contains(p) }

    // MARK: Animations

    var animationsByKey: [(String, CAAnimation)] = []
    deinit {
        // Animations of a layer that goes away end unfinished, so whoever waits on them hears about it.
        var pending = false
        for (_, a) in animationsByKey where !a._stopped { CALayer.pendingStops.append(a); pending = true }
        // A frame has to come for them to be told.
        if pending { CALayer.markDirty() }
    }

    open func add(_ anim: CAAnimation, forKey key: String?) {
        let k = key ?? UUID().uuidString
        // The layer keeps its own copy, as on iOS; an unset begin time means now.
        let copy = anim._copy()
        if copy.beginTime == 0 { copy.beginTime = _localTime(CACurrentMediaTime()) }
        copy._started = false
        copy._stopped = false
        copy._stopHandlers = anim._stopHandlers
        if let t = copy as? CATransition { t._before = _lastRendered }
        // An animation replaced under the same key stops unfinished.
        if let i = animationsByKey.firstIndex(where: { $0.0 == k }) {
            let old = animationsByKey.remove(at: i).1
            if !old._stopped { CALayer.pendingStops.append(old) }
        }
        animationsByKey.append((k, copy))
        CATransaction._noteAdded(copy)
        CALayer.animating.insert(ObjectIdentifier(self))
        CALayer.animatingLayers[ObjectIdentifier(self)] = Weak(self)
        CALayer.animationsNeedFrames = true
        CALayer.markDirty()
        CALayer.scheduleFallbackAdvance()
    }
    open func removeAllAnimations() {
        for (_, a) in animationsByKey where !a._stopped { CALayer.pendingStops.append(a) }
        animationsByKey.removeAll()
        CALayer.markDirty()
        CALayer.scheduleFallbackAdvance()
    }
    open func removeAnimation(forKey key: String) {
        guard let i = animationsByKey.firstIndex(where: { $0.0 == key }) else { return }
        let a = animationsByKey.remove(at: i).1
        if !a._stopped { CALayer.pendingStops.append(a) }
        CALayer.markDirty()
        CALayer.scheduleFallbackAdvance()
    }
    open func animationKeys() -> [String]? { animationsByKey.isEmpty ? nil : animationsByKey.map(\.0) }
    open func animation(forKey key: String) -> CAAnimation? { animationsByKey.first { $0.0 == key }?.1 }

    /// A copy of the layer showing what's on screen now: its animatable properties with the animations in
    /// flight applied. Without animations, the layer itself (iOS returns a copy then too). The copy has no
    /// sublayers; `model()` on it returns this layer.
    open func presentation() -> Self? {
        guard !animationsByKey.isEmpty else { return self }
        let copy = type(of: self).init()
        copy._copyProperties(from: self)
        let now = _localTime(CACurrentMediaTime())
        let s = _presentedValues(at: now)
        copy.bounds = s.bounds; copy.position = s.position; copy.zPosition = s.zPosition; copy.anchorPoint = s.anchorPoint
        copy.transform = s.transform; copy.sublayerTransform = s.sublayerTransform; copy.opacity = s.opacity
        copy.backgroundColor = s.backgroundColor; copy.cornerRadius = s.cornerRadius; copy.borderWidth = s.borderWidth
        copy.borderColor = s.borderColor; copy.shadowColor = s.shadowColor; copy.shadowOpacity = s.shadowOpacity
        copy.shadowOffset = s.shadowOffset; copy.shadowRadius = s.shadowRadius; copy.shadowPath = s.shadowPath
        copy.contentsRect = s.contentsRect
        _copyPresentedExtras(to: copy, at: now)
        copy._model = self
        return copy
    }
    open func model() -> Self { (_model as? Self) ?? self }
    weak var _model: CALayer?

    /// Copies the properties `init(layer:)` copies. Subclasses add theirs.
    func _copyProperties(from l: CALayer) {
        bounds = l.bounds; position = l.position; anchorPoint = l.anchorPoint; anchorPointZ = l.anchorPointZ
        transform = l.transform; sublayerTransform = l.sublayerTransform; zPosition = l.zPosition
        opacity = l.opacity; backgroundColor = l.backgroundColor; contents = l.contents; contentsRect = l.contentsRect
        contentsCenter = l.contentsCenter; contentsGravity = l.contentsGravity; contentsScale = l.contentsScale
        cornerRadius = l.cornerRadius; maskedCorners = l.maskedCorners; cornerCurve = l.cornerCurve; _cornerRadii = l._cornerRadii
        borderWidth = l.borderWidth; borderColor = l.borderColor; masksToBounds = l.masksToBounds; isHidden = l.isHidden
        shadowColor = l.shadowColor; shadowOpacity = l.shadowOpacity; shadowOffset = l.shadowOffset
        shadowRadius = l.shadowRadius; shadowPath = l.shadowPath; isDoubleSided = l.isDoubleSided
        name = l.name; style = l.style; actions = l.actions; _otherValues = l._otherValues
        _backdropBlurRadius = l._backdropBlurRadius; _backdropSaturation = l._backdropSaturation
        _filters = l._filters; _isolatesGroup = l._isolatesGroup
        _usesSuperlayerCorners = l._usesSuperlayerCorners
        _shadowExcludesShape = l._shadowExcludesShape
        beginTime = l.beginTime; duration = l.duration; speed = l.speed; timeOffset = l.timeOffset
    }
    /// Puts a subclass's presented animatable values on a presentation copy.
    func _copyPresentedExtras(to copy: CALayer, at time: CFTimeInterval) {}

    // MARK: Hooks the subclasses override (declared here: members of extensions can't be overridden)

    func _modelValue(_ key: String) -> Any? { _baseModelValue(key) }
    func _setModelValue(_ key: String, _ value: Any?) { _baseSetModelValue(key, value) }
    func _renderSublayers(at time: CFTimeInterval, sublayerMatrix: Matrix4?, into children: inout [RenderNode]) {
        _baseRenderSublayers(at: time, sublayerMatrix: sublayerMatrix, into: &children)
    }
    /// Contents the layer makes itself (shape and gradient layers draw their own), or nil to use `contents`.
    func _dynamicContents(at time: CFTimeInterval, bounds: CGRect) -> RenderNode.Contents? { nil }

    /// Whether the layer draws its `mask` into its own contents, so the render tree needn't clip to the mask.
    var _drawsMaskItself: Bool { false }

    /// Key-value coding for layers: the animatable properties by name (and key path, e.g.
    /// `transform.rotation.z`), and any other key as stored data, as on iOS.
    open func value(forKey key: String) -> Any? { _modelValue(key) ?? type(of: self).defaultValue(forKey: key) }
    open func setValue(_ value: Any?, forKey key: String) { _setModelValue(key, value) }
    open func value(forKeyPath keyPath: String) -> Any? { value(forKey: keyPath) }
    open func setValue(_ value: Any?, forKeyPath keyPath: String) { setValue(value, forKey: keyPath) }

    // MARK: State for animations and rendering

    /// Whether the layer has been drawn in a frame: implicit animations start only after that.
    var _isCommitted = false
    /// The node the layer was drawn as in the last frame, which transitions start from.
    var _lastRendered: RenderNode?
    /// Values stored under keys the layer has no property for.
    var _otherValues: [String: Any] = [:]
    /// Android addition behind `UIVisualEffectView`: blurs what's behind the layer by this radius (points)
    /// and scales its saturation, before the layer's own background and contents draw over it.
    public var _backdropBlurRadius: CGFloat = 0 { didSet { CALayer._willAnimate(self, "backdropBlurRadius", oldValue); CALayer.markDirty() } }
    public var _backdropSaturation: CGFloat = 1 { didSet { CALayer._willAnimate(self, "backdropSaturation", oldValue); CALayer.markDirty() } }
    /// Android addition behind SwiftUI's color filters and blur: filters on everything the layer draws (its
    /// background, contents, sublayers and border), flattened into an image first, in order. The layer's opacity
    /// applies after them. Animates inside a `UIView` animation when the old and new lists have the same kinds.
    public var _filters: [_CALayerFilter] = [] {
        didSet {
            guard _filters != oldValue else { return }
            CALayer._willAnimate(self, "_filters", oldValue)
            CALayer.markDirty()
        }
    }
    /// Android addition behind SwiftUI's `compositingGroup` and `drawingGroup`: the layer and its sublayers are
    /// flattened before the layer's opacity applies, so overlapping sublayers don't show through each other.
    public var _isolatesGroup = false { didSet { if _isolatesGroup != oldValue { CALayer.markDirty() } } }

    // MARK: CAMediaTiming

    /// The layer's timing (with `speed` and `timeOffset`) shifts and scales its animations' clock and its
    /// sublayers'; setting `speed` to 0 pauses them, as on iOS. `duration`, `repeatCount`, `repeatDuration`,
    /// `autoreverses` and `fillMode` are stored only.
    open var beginTime: CFTimeInterval = 0 { didSet { CALayer.markDirty() } }
    open var duration: CFTimeInterval = 0
    open var speed: Float = 1 { didSet { CALayer.markDirty() } }
    open var timeOffset: CFTimeInterval = 0 { didSet { CALayer.markDirty() } }
    open var repeatCount: Float = 0
    open var repeatDuration: CFTimeInterval = 0
    open var autoreverses = false
    open var fillMode: CAMediaTimingFillMode = .removed

    // MARK: Init

    /// Required, so `UIView.layerClass` can make a layer of any subclass.
    public required override init() { super.init() }
    /// Copies another layer's properties (not its sublayers or animations), as iOS does for presentation
    /// copies. Subclasses override it to copy their own.
    public init(layer: Any) {
        super.init()
        if let l = layer as? CALayer { _copyProperties(from: l) }
    }
    public required init?(coder: NSCoder) { super.init() }

    // MARK: Frame scheduling

    struct Weak { weak var layer: CALayer?; init(_ l: CALayer) { layer = l } }
    nonisolated(unsafe) static var pendingDisplay: [Weak] = []
    /// Called when anything visible changes, so the platform schedules a frame.
    nonisolated(unsafe) public static var onDirty: (() -> Void)?
    nonisolated(unsafe) public static private(set) var isDirty = false
    static func markDirty() {
        if !isDirty { isDirty = true; onDirty?() }
        // A change may resume paused animations (speed, timeOffset): the fallback looks again.
        if !fallbackScheduled, !animatingLayers.isEmpty { scheduleFallbackAdvance() }
    }

    /// Runs pending display (contents drawing) for layers that asked for it. Part of `CATransaction.flush()`.
    static func displayPending() {
        while !pendingDisplay.isEmpty {
            let batch = pendingDisplay
            pendingDisplay = []
            for w in batch { w.layer?.displayIfNeeded() }
        }
    }

    /// The compositor calls this once it has drawn the current state.
    public static func _clearDirty() { isDirty = false }
}
