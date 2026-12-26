import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
import Compositor
import Rasterizer
import Observation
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

// UIView's less common state and behaviour: snapshots drawn by the compositor, corner configurations, tint
// dimming under presentations, content size limits, iOS 26's property updates (`updateProperties()`, with
// Observation tracking) and `@Invalidating`, layout regions, tracking layout guides and reserved regions.

/// Storage for what few views use, made on first use (`UIView._extras`).
@MainActor final class _ViewExtras {
    var clearsContextBeforeDrawing = true
    var motionEffects: [UIMotionEffect] = []
    var hoverStyle: UIHoverStyle?
    /// The hover lift's values, added to the layer with the motion effects' (UIHover.swift).
    var hoverOffsets: [String: Any]?
    var cornerConfiguration: UICornerConfiguration?
    var minimumContentSizeCategory: UIContentSizeCategory?
    var maximumContentSizeCategory: UIContentSizeCategory?
    var hasContentSizeLimits: Bool { minimumContentSizeCategory != nil || maximumContentSizeCategory != nil }
    /// `setNeedsUpdateProperties()` was called (or the view hasn't had its first update yet).
    var needsUpdateProperties = false
    /// A sheet, alert or popover above dims the view's tint (`_TintDimming`).
    var dimmedByPresentation = false
    /// Guides made by `layoutGuide(for:)` for regions without a system guide, with their constraints.
    var regionGuides: [UIView.LayoutRegion: (guide: UILayoutGuide, constraints: [NSLayoutConstraint])] = [:]
}

/// Work after a view's `layoutSubviews()`: corner configurations, region guides, tracking guides.
@MainActor enum _ViewExtrasLayout {
    static func didLayout(_ view: UIView) {
        if let extras = view._viewExtras {
            if let configuration = extras.cornerConfiguration {
                _CornerResolver.apply(_CornerResolver.radii(of: view, configuration), to: view.layer)
            }
            for (region, entry) in extras.regionGuides { view._updateRegionGuide(entry, region: region) }
        }
        if view._alStorage != nil {
            for guide in view.layoutGuides { (guide as? UITrackingLayoutGuide)?._updateTracking() }
        }
    }
}

// MARK: Snapshots

extension UIView {
    /// The view's layers drawn by the compositor, as on screen (corners, borders, shadows, transforms and
    /// opacity of the subviews), into a bitmap of `rect` (in the view's bounds coordinates) at `scale`.
    func _renderedImage(of rect: CGRect, scale: CGFloat, afterScreenUpdates: Bool) -> CGImage? {
        if afterScreenUpdates || layer.needsLayout() { layoutIfNeeded() }
        CATransaction.flush()
        let width = Int((rect.width * scale).rounded(.up)), height = Int((rect.height * scale).rounded(.up))
        guard width > 0, height > 0, width * height <= 64_000_000 else { return nil }
        guard var node = layer._renderNode(at: CACurrentMediaTime()) else {
            return CGImage(bitmap: Bitmap(width: width, height: height))
        }
        // The view itself, untransformed, with the rect's origin at the image's.
        node.transform = Matrix4.translation(Float(-rect.minX), Float(-rect.minY), 0)
        node.opacity = 1
        let items = DrawList.make(node, scale: Float(scale), viewport: SIMD2(Float(width), Float(height)))
        var bitmap = Bitmap(width: width, height: height)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        return CGImage(bitmap: bitmap)
    }

    var _snapshotScale: CGFloat { window?.screen.scale ?? UIScreen.main.scale }

    func _snapshotView(afterScreenUpdates: Bool) -> UIView? {
        let snapshot = UIView(frame: CGRect(origin: .zero, size: bounds.size))
        snapshot.isUserInteractionEnabled = false
        let scale = _snapshotScale
        if let image = _renderedImage(of: bounds, scale: scale, afterScreenUpdates: afterScreenUpdates) {
            snapshot.layer.contents = image
            snapshot.layer.contentsScale = scale
        }
        return snapshot
    }

    /// A snapshot of part of the view that stretches between its cap insets when resized.
    func _resizableSnapshotView(from rect: CGRect, afterScreenUpdates: Bool, withCapInsets capInsets: UIEdgeInsets) -> UIView? {
        let scale = _snapshotScale
        let source = CGRect(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY, width: rect.width, height: rect.height)
        guard let image = _renderedImage(of: source, scale: scale, afterScreenUpdates: afterScreenUpdates) else {
            return UIView(frame: CGRect(origin: .zero, size: rect.size))
        }
        let resizable = UIImage(cgImage: image, scale: scale, orientation: .up).resizableImage(withCapInsets: capInsets, resizingMode: .stretch)
        let view = UIImageView(image: resizable)
        view.frame = CGRect(origin: .zero, size: rect.size)
        view.isUserInteractionEnabled = false
        return view
    }

    /// Draws the view's hierarchy, as on screen, into the current graphics context, scaled to `rect`.
    func _drawHierarchy(in rect: CGRect, afterScreenUpdates: Bool) -> Bool {
        guard let context = UIGraphicsGetCurrentContext(), bounds.width > 0, bounds.height > 0 else { return false }
        let scale = max(context._backingScale, 1) * max(rect.width / bounds.width, rect.height / bounds.height)
        guard let image = _renderedImage(of: bounds, scale: scale, afterScreenUpdates: afterScreenUpdates) else { return false }
        context.saveGState()
        // CGContext draws images bottom-up; the UIKit context is flipped.
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
        return true
    }
}

extension CGContext {
    /// Device pixels per unit of the context's user space (a renderer's scale).
    var _backingScale: CGFloat {
        let t = ctm
        return max(abs(t.a), abs(t.d), 1)
    }
}

// MARK: Corners

extension UIView {
    /// iOS 26's corner configuration: fixed, concentric or capsule corners, resolved at each layout.
    @preconcurrency @MainActor public var cornerConfiguration: UICornerConfiguration {
        get { _viewExtras?.cornerConfiguration ?? .corners(radius: .fixed(Double(layer.cornerRadius))) }
        set {
            _extras.cornerConfiguration = newValue
            _CornerResolver.apply(_CornerResolver.radii(of: self, newValue), to: layer)
            setNeedsLayout()
        }
    }

    func _effectiveCornerRadius(_ corner: UIRectCorner) -> CGFloat {
        let order: [UIRectCorner] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
        let radii: [CGFloat]
        if let configuration = _viewExtras?.cornerConfiguration {
            radii = _CornerResolver.radii(of: self, configuration)
        } else {
            let masks: [CACornerMask] = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            radii = masks.map { layer.maskedCorners.contains($0) ? layer.cornerRadius : 0 }
        }
        let wanted = zip(order, radii).filter { corner.contains($0.0) }.map(\.1)
        return wanted.max() ?? 0
    }
}

// MARK: Content size limits

extension UIView {
    /// The traits with the content size category held between this view's limits and its ancestors'.
    func _limitingContentSize(_ traits: UITraitCollection) -> UITraitCollection {
        let category = traits.preferredContentSizeCategory
        guard category != .unspecified else { return traits }
        var limited = category
        if let minimum = _viewExtras?.minimumContentSizeCategory, limited < minimum { limited = minimum }
        if let maximum = _viewExtras?.maximumContentSizeCategory, maximum < limited { limited = maximum }
        guard limited != category else { return traits }
        return traits.modifyingTraits { $0.preferredContentSizeCategory = limited }
    }

    var _contentSizeLimitsDescription: String {
        var parts: [String] = []
        var v: UIView? = self
        while let current = v {
            if let e = current._viewExtras, e.hasContentSizeLimits {
                let min = e.minimumContentSizeCategory?.rawValue ?? "none", max = e.maximumContentSizeCategory?.rawValue ?? "none"
                parts.append("<\(type(of: current)): \(ObjectIdentifier(current))> minimum: \(min), maximum: \(max)")
            }
            v = current.superview
        }
        return parts.isEmpty ? "No content size category limits applied" : parts.joined(separator: "\n")
    }
}

// MARK: Tint dimming

extension UIView {
    var _effectiveTintAdjustmentMode: UIView.TintAdjustmentMode {
        var v: UIView? = self
        while let current = v {
            if current._tintAdjustmentMode != .automatic { return current._tintAdjustmentMode }
            if current._viewExtras?.dimmedByPresentation == true { return .dimmed }
            v = current.superview
        }
        return .normal
    }
}

/// Dims the tint of what a sheet, alert or popover covers, as iOS does: the views behind a presentation's
/// dimming view (its lower siblings, and theirs up to the window) report `.dimmed` and a gray tint.
@MainActor enum _TintDimming {
    private static var dimmed: [WeakBox<UIView>] = []

    final class WeakBox<T: AnyObject> {
        weak var value: T?
        init(_ value: T) { self.value = value }
    }

    /// A desaturated tint: the color's luminance as a gray, at its alpha.
    static func dimmed(_ color: UIColor) -> UIColor {
        UIColor { traits in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            _ = color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            let gray = min(1, max(0, 0.299 * r + 0.587 * g + 0.114 * b))
            return UIColor(white: gray, alpha: a)
        }
    }

    /// Dimming views on screen (sheets', alerts' and popovers').
    private static var dimmingViews: [WeakBox<UIView>] = []

    /// A dimming view came or went (`_DimmingView.didMoveToWindow`).
    static func dimmingViewMoved(_ view: UIView) {
        dimmingViews.removeAll { $0.value == nil || $0.value === view }
        if view.window != nil { dimmingViews.append(WeakBox(view)) }
        refresh()
    }

    /// Works out again which views are dimmed: those below a dimming view (its lower siblings, and theirs up to
    /// the window).
    static func refresh() {
        var next: [UIView] = []
        for box in dimmingViews {
            guard let dimming = box.value, dimming.window != nil, !dimming.isHidden else { continue }
            var node: UIView = dimming
            while let parent = node.superview {
                guard let index = parent.subviews.firstIndex(where: { $0 === node }) else { break }
                for below in parent.subviews[..<index] where !(below is _DimmingView) && !next.contains(where: { $0 === below }) {
                    next.append(below)
                }
                if parent is UIWindow { break }
                node = parent
            }
        }
        let previous = dimmed.compactMap(\.value)
        for view in previous where !next.contains(where: { $0 === view }) { set(view, false) }
        for view in next where !previous.contains(where: { $0 === view }) { set(view, true) }
        dimmed = next.map { WeakBox($0) }
    }

    private static func set(_ view: UIView, _ value: Bool) {
        let before = view._effectiveTintAdjustmentMode
        view._extras.dimmedByPresentation = value
        if view._effectiveTintAdjustmentMode != before { view._tintColorChanged(all: true) }
    }
}

// MARK: Property updates

/// iOS 26's update-properties pass: `setNeedsUpdateProperties()` marks a view, and `updateProperties()` runs
/// before its next layout (top-down), or sooner from the main queue. Observable objects read in
/// `updateProperties()` mark the view again when they change, as on iOS. Every view gets one update before its
/// first layout.
@MainActor enum _PropertyUpdates {
    private static var pending: [_TintDimming.WeakBox<UIView>] = []
    private static var scheduled = false

    final class ViewRef: @unchecked Sendable {
        weak var view: UIView?
        init(_ view: UIView) { self.view = view }
    }

    static func setNeedsUpdate(_ view: UIView) {
        let extras = view._extras
        guard !extras.needsUpdateProperties else { return }
        extras.needsUpdateProperties = true
        pending.append(.init(view))
        guard !scheduled else { return }
        scheduled = true
        Platforms.current?.requestFrame()
        DispatchQueue.main.async { MainActor.assumeIsolated { flush() } }
    }

    /// Runs the pending updates, parents before children.
    static func flush() {
        scheduled = false
        let views = pending.compactMap(\.value)
        pending = []
        func depth(_ v: UIView) -> Int {
            var d = 0, s = v.superview
            while let x = s { d += 1; s = x.superview }
            return d
        }
        for view in views.sorted(by: { depth($0) < depth($1) }) { updateIfNeeded(view) }
    }

    /// Before a view lays out: its first update, or a pending one.
    static func layoutWillRun(_ view: UIView) {
        if !view._didInitialPropertyUpdate || view._viewExtras?.needsUpdateProperties == true { run(view) }
    }

    static func updateIfNeeded(_ view: UIView) {
        guard view._viewExtras?.needsUpdateProperties == true else { return }
        run(view)
    }

    private static var updating: Set<ObjectIdentifier> = []

    private static func run(_ view: UIView) {
        let id = ObjectIdentifier(view)
        guard !updating.contains(id) else { return }
        view._viewExtras?.needsUpdateProperties = false
        view._didInitialPropertyUpdate = true
        updating.insert(id)
        defer { updating.remove(id) }
        let ref = ViewRef(view)
        withObservationTracking {
            view.traitCollection.performAsCurrent { view.updateProperties() }
        } onChange: {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { ref.view?.setNeedsUpdateProperties() }
            }
        }
    }
}

// MARK: Invalidations

extension UIView {
    public enum Invalidations: Sendable {}
}

extension UIView.Invalidations {
    /// `setNeedsUpdateConfiguration()` on buttons and cells.
    public struct Configuration: UIViewInvalidating {
        public static var configuration: UIView.Invalidations.Configuration { .init() }
        public init() {}
        public func invalidate(view: UIView) {
            MainActor.assumeIsolated {
                if let button = view as? UIButton { button.setNeedsUpdateConfiguration() }
                else if let cell = view as? UICollectionViewCell { cell.setNeedsUpdateConfiguration() }
                else if let cell = view as? UITableViewCell { cell.setNeedsUpdateConfiguration() }
            }
        }
    }

    /// `setNeedsUpdateConstraints()`.
    public struct Constraints: UIViewInvalidating {
        public static var constraints: UIView.Invalidations.Constraints { .init() }
        public init() {}
        public func invalidate(view: UIView) { MainActor.assumeIsolated { view.setNeedsUpdateConstraints() } }
    }

    /// `setNeedsDisplay()`.
    public struct Display: UIViewInvalidating {
        public static var display: UIView.Invalidations.Display { .init() }
        public init() {}
        public func invalidate(view: UIView) { MainActor.assumeIsolated { view.setNeedsDisplay() } }
    }

    /// `invalidateIntrinsicContentSize()`.
    public struct IntrinsicContentSize: UIViewInvalidating {
        public init() {}
        public static var intrinsicContentSize: UIView.Invalidations.IntrinsicContentSize { .init() }
        public func invalidate(view: UIView) { MainActor.assumeIsolated { view.invalidateIntrinsicContentSize() } }
    }

    /// `setNeedsLayout()`.
    public struct Layout: UIViewInvalidating {
        public init() {}
        public func invalidate(view: UIView) { MainActor.assumeIsolated { view.setNeedsLayout() } }
        public static var layout: UIView.Invalidations.Layout { .init() }
    }

    /// `setNeedsUpdateProperties()`.
    public struct Properties: UIViewInvalidating {
        public init() {}
        public func invalidate(view: UIView) { MainActor.assumeIsolated { view.setNeedsUpdateProperties() } }
        public static var properties: UIView.Invalidations.Properties { .init() }
    }

    /// Two invalidations, in order.
    public struct Tuple<Invalidation1, Invalidation2>: UIViewInvalidating where Invalidation1 : UIViewInvalidating, Invalidation2 : UIViewInvalidating {
        let first: Invalidation1, second: Invalidation2
        public init(_ invalidation1: Invalidation1, _ invalidation2: Invalidation2) {
            first = invalidation1
            second = invalidation2
        }
        public func invalidate(view: UIView) {
            first.invalidate(view: view)
            second.invalidate(view: view)
        }
    }
}

extension UIViewInvalidating where Self == UIView.Invalidations.Configuration {
    public static var configuration: UIView.Invalidations.Configuration { .init() }
}
extension UIViewInvalidating where Self == UIView.Invalidations.Constraints {
    public static var constraints: UIView.Invalidations.Constraints { .init() }
}
extension UIViewInvalidating where Self == UIView.Invalidations.Display {
    public static var display: UIView.Invalidations.Display { .init() }
}
extension UIViewInvalidating where Self == UIView.Invalidations.IntrinsicContentSize {
    public static var intrinsicContentSize: UIView.Invalidations.IntrinsicContentSize { .init() }
}
extension UIViewInvalidating where Self == UIView.Invalidations.Layout {
    public static var layout: UIView.Invalidations.Layout { .init() }
}
extension UIViewInvalidating where Self == UIView.Invalidations.Properties {
    public static var properties: UIView.Invalidations.Properties { .init() }
}

// MARK: Layout regions

extension UIView {
    /// iOS 26's named layout regions. With no window controls or rounded window corners on Android,
    /// `cornerAdaptation` changes nothing.
    public struct LayoutRegion: Hashable, Equatable {
        enum _Kind: Hashable {
            case safeArea, margins, readableContent
            /// A bar along an edge (`UIRectEdge` raw value, after resolving leading and trailing), `extent` deep.
            case bar(edge: UInt, directional: Bool, extent: CGFloat?)
        }
        let _kind: _Kind
        let _adaptation: UIView.LayoutRegion.AdaptivityAxis?

        public static func safeArea(cornerAdaptation: UIView.LayoutRegion.AdaptivityAxis? = nil) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .safeArea, _adaptation: cornerAdaptation)
        }
        public static func margins(cornerAdaptation: UIView.LayoutRegion.AdaptivityAxis? = nil) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .margins, _adaptation: cornerAdaptation)
        }
        public static func readableContent(cornerAdaptation: UIView.LayoutRegion.AdaptivityAxis? = nil) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .readableContent, _adaptation: cornerAdaptation)
        }
        public static func bar(onEdge edge: NSDirectionalRectEdge) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .bar(edge: edge.rawValue, directional: true, extent: nil), _adaptation: nil)
        }
        public static func bar(onEdge edge: UIRectEdge) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .bar(edge: edge.rawValue, directional: false, extent: nil), _adaptation: nil)
        }
        public static func bar(onEdge edge: NSDirectionalRectEdge, extent: CGFloat) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .bar(edge: edge.rawValue, directional: true, extent: extent), _adaptation: nil)
        }
        public static func bar(onEdge edge: UIRectEdge, extent: CGFloat) -> UIView.LayoutRegion {
            LayoutRegion(_kind: .bar(edge: edge.rawValue, directional: false, extent: extent), _adaptation: nil)
        }
    }

    /// Insets from the view's bounds to the region. A bar region spans the safe area along its edge, from the
    /// view's edge (bars run under the system bars) to `extent` past the safe area's edge, or the whole safe
    /// area without an extent.
    @preconcurrency @MainActor public func edgeInsets(for region: UIView.LayoutRegion) -> UIEdgeInsets {
        switch region._kind {
        case .safeArea: return safeAreaInsets
        case .margins: return layoutMargins
        case .readableContent:
            let frame = readableContentGuide.layoutFrame
            guard frame.width > 0 || frame.height > 0 else { return layoutMargins }
            return UIEdgeInsets(top: frame.minY - bounds.minY, left: frame.minX - bounds.minX,
                                bottom: bounds.maxY - frame.maxY, right: bounds.maxX - frame.maxX)
        case .bar(let raw, let directional, let extent):
            let safe = safeAreaInsets
            var edge = UIRectEdge(rawValue: raw)
            if directional {
                let d = NSDirectionalRectEdge(rawValue: raw), rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
                edge = []
                if d.contains(.top) { edge.insert(.top) }
                if d.contains(.bottom) { edge.insert(.bottom) }
                if d.contains(.leading) { edge.insert(rtl ? .right : .left) }
                if d.contains(.trailing) { edge.insert(rtl ? .left : .right) }
            }
            var insets = safe
            let h = bounds.height, w = bounds.width
            if edge.contains(.top) { insets.top = 0; if let extent { insets.bottom = max(0, h - safe.top - extent) } }
            if edge.contains(.bottom) { insets.bottom = 0; if let extent { insets.top = max(0, h - safe.bottom - extent) } }
            if edge.contains(.left) { insets.left = 0; if let extent { insets.right = max(0, w - safe.left - extent) } }
            if edge.contains(.right) { insets.right = 0; if let extent { insets.left = max(0, w - safe.right - extent) } }
            return insets
        }
    }

    @preconcurrency @MainActor public func directionalEdgeInsets(for region: UIView.LayoutRegion) -> NSDirectionalEdgeInsets {
        let i = edgeInsets(for: region)
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        return NSDirectionalEdgeInsets(top: i.top, leading: rtl ? i.right : i.left, bottom: i.bottom, trailing: rtl ? i.left : i.right)
    }

    /// A guide for the region: the safe area, margins or readable content guide, or one kept at the region's
    /// insets as the view lays out.
    @preconcurrency @MainActor public func layoutGuide(for region: UIView.LayoutRegion) -> UILayoutGuide {
        switch region._kind {
        case .safeArea: return safeAreaLayoutGuide
        case .margins: return layoutMarginsGuide
        case .readableContent: return readableContentGuide
        case .bar:
            if let entry = _viewExtras?.regionGuides[region] { return entry.guide }
            let guide = UILayoutGuide()
            guide.identifier = "UIViewLayoutRegionGuide"
            addLayoutGuide(guide)
            let i = edgeInsets(for: region)
            let constraints = [
                guide.topAnchor.constraint(equalTo: topAnchor, constant: i.top),
                guide.leftAnchor.constraint(equalTo: leftAnchor, constant: i.left),
                bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: i.bottom),
                rightAnchor.constraint(equalTo: guide.rightAnchor, constant: i.right),
            ]
            NSLayoutConstraint.activate(constraints)
            _extras.regionGuides[region] = (guide, constraints)
            return guide
        }
    }

    func _updateRegionGuide(_ entry: (guide: UILayoutGuide, constraints: [NSLayoutConstraint]), region: UIView.LayoutRegion) {
        let i = edgeInsets(for: region)
        let values = [i.top, i.left, i.bottom, i.right]
        for (c, v) in zip(entry.constraints, values) where c.constant != v { c.constant = v }
    }

    /// Hinges and other parts of the screen content should avoid. Android reports none to native code (a
    /// foldable's hinge is only in Jetpack WindowManager), so there are none, as on a device without them.
    @preconcurrency @MainActor public func reservedRegions(kind: UIView.ReservedRegion.Kind, options: UIView.ReservedRegion.QueryOptions = []) -> [UIView.ReservedRegion] {
        []
    }

    public struct ReservedRegion: Equatable, Hashable, Identifiable {
        public var frame: CGRect { _frame }
        public var id: UIView.ReservedRegion.ID { _id }
        public var isActive: Bool { _isActive }
        public var kind: UIView.ReservedRegion.Kind { _kind }
        public var margins: UIEdgeInsets { _margins }
        let _frame: CGRect
        let _id: UIView.ReservedRegion.ID
        let _isActive: Bool
        let _kind: UIView.ReservedRegion.Kind
        let _margins: UIEdgeInsets
        public static func == (a: ReservedRegion, b: ReservedRegion) -> Bool {
            a._id == b._id && a._frame == b._frame && a._isActive == b._isActive && a._kind == b._kind && a._margins == b._margins
        }
        public func hash(into hasher: inout Hasher) { hasher.combine(_id); hasher.combine(_kind) }
    }
}

extension UIView.ReservedRegion {
    public struct ID: Equatable, Hashable {
        let _value: Int
        public var customMirror: Mirror { Mirror(self, children: ["value": _value]) }
        public var debugDescription: String { "ReservedRegion.ID(\(_value))" }
        public var description: String { "\(_value)" }
    }

    public struct Kind: Equatable, Hashable {
        let _name: String
        public var customMirror: Mirror { Mirror(self, children: ["name": _name]) }
        public var debugDescription: String { "ReservedRegion.Kind.\(_name)" }
        public var description: String { _name }
        /// Where the screen folds or divides (a hinge).
        public static var division: UIView.ReservedRegion.Kind { Kind(_name: "division") }
        /// Where something covers the screen (a camera housing).
        public static var occlusion: UIView.ReservedRegion.Kind { Kind(_name: "occlusion") }
    }
}

// MARK: Tracking layout guide

/// A layout guide that turns sets of constraints on and off as it nears or leaves its owning view's edges
/// (`UIKeyboardLayoutGuide` is one). The sets update after each layout of the owning view.
@preconcurrency @MainActor open class UITrackingLayoutGuide: UILayoutGuide {
    private var _near: [UInt: [NSLayoutConstraint]] = [:]
    private var _away: [UInt: [NSLayoutConstraint]] = [:]

    @discardableResult open func constraints(activeWhenAwayFrom edge: NSDirectionalRectEdge) -> [NSLayoutConstraint] { _away[edge.rawValue] ?? [] }
    @discardableResult open func constraints(activeWhenNearEdge edge: NSDirectionalRectEdge) -> [NSLayoutConstraint] { _near[edge.rawValue] ?? [] }

    open func removeAllTrackedConstraints() {
        for c in _near.values.flatMap({ $0 }) + _away.values.flatMap({ $0 }) where c.isActive { c.isActive = false }
        _near = [:]
        _away = [:]
    }

    open func setConstraints(_ trackingConstraints: [NSLayoutConstraint], activeWhenAwayFrom edge: NSDirectionalRectEdge) {
        for c in _away[edge.rawValue] ?? [] where !trackingConstraints.contains(where: { $0 === c }) { c.isActive = false }
        _away[edge.rawValue] = trackingConstraints
        _updateTracking()
    }

    open func setConstraints(_ trackingConstraints: [NSLayoutConstraint], activeWhenNearEdge edge: NSDirectionalRectEdge) {
        for c in _near[edge.rawValue] ?? [] where !trackingConstraints.contains(where: { $0 === c }) { c.isActive = false }
        _near[edge.rawValue] = trackingConstraints
        _updateTracking()
    }

    /// Whether the guide touches each of its owning view's edges, within a point.
    func _isNear(_ edge: NSDirectionalRectEdge) -> Bool? {
        guard let owner = owningView else { return nil }
        let frame = layoutFrame, b = owner.bounds
        let rtl = owner.effectiveUserInterfaceLayoutDirection == .rightToLeft
        switch edge {
        case .top: return frame.minY <= b.minY + 1
        case .bottom: return frame.maxY >= b.maxY - 1
        case .leading: return rtl ? frame.maxX >= b.maxX - 1 : frame.minX <= b.minX + 1
        case .trailing: return rtl ? frame.minX <= b.minX + 1 : frame.maxX >= b.maxX - 1
        default: return nil
        }
    }

    func _updateTracking() {
        let edges = Set(_near.keys).union(_away.keys)
        var activate: [NSLayoutConstraint] = [], deactivate: [NSLayoutConstraint] = []
        for raw in edges {
            // A set of edges is near when the guide is near all of them.
            let parts = [NSDirectionalRectEdge.top, .leading, .bottom, .trailing].filter { raw & $0.rawValue != 0 }
            let nearness = parts.map { _isNear($0) }
            guard !nearness.contains(where: { $0 == nil }) else { continue }
            let near = nearness.allSatisfy { $0 == true }
            let on = near ? _near[raw] ?? [] : _away[raw] ?? []
            let off = near ? _away[raw] ?? [] : _near[raw] ?? []
            activate += on.filter { !$0.isActive }
            deactivate += off.filter { $0.isActive }
        }
        if !deactivate.isEmpty { NSLayoutConstraint.deactivate(deactivate) }
        if !activate.isEmpty { NSLayoutConstraint.activate(activate) }
    }

    // MARK: @generated stubs begin UITrackingLayoutGuide
    // MARK: @generated stubs end
}

// MARK: Configuration state

public struct UIViewConfigurationState: Hashable, Equatable, UIConfigurationState {
    public var traitCollection: UITraitCollection
    public var isDisabled = false
    public var isHighlighted = false
    public var isSelected = false
    public var isFocused = false
    public var isPinned = false
    private var _custom: [UIConfigurationStateCustomKey: AnyHashable] = [:]

    public init(traitCollection: UITraitCollection) { self.traitCollection = traitCollection }

    public subscript(key: UIConfigurationStateCustomKey) -> AnyHashable? {
        get { _custom[key] }
        set { _custom[key] = newValue }
    }

    public var description: String {
        var flags: [String] = []
        if isSelected { flags.append("selected") }
        if isHighlighted { flags.append("highlighted") }
        if isDisabled { flags.append("disabled") }
        if isFocused { flags.append("focused") }
        if isPinned { flags.append("pinned") }
        return "<UIViewConfigurationState: \(flags.isEmpty ? "normal" : flags.joined(separator: ", "))>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["isSelected": isSelected, "isHighlighted": isHighlighted, "isDisabled": isDisabled,
                                "isFocused": isFocused, "isPinned": isPinned])
    }
}

// MARK: @Invalidating

extension UIView {
    /// A view property that invalidates the view (layout, display, constraints, ...) when set to a different
    /// value. Only usable on UIView subclasses, as on iOS.
    @propertyWrapper public struct Invalidating<Value, InvalidationType> where Value : Equatable, InvalidationType : UIViewInvalidating {
        var _value: Value
        let _invalidation: InvalidationType

        @available(*, unavailable, message: "@Invalidating can only be used on UIView subclasses")
        public var wrappedValue: Value {
            get { fatalError("@Invalidating can only be used on UIView subclasses") }
            set { fatalError("@Invalidating can only be used on UIView subclasses") }
        }

        init(_wrappedValue: Value, _invalidation: InvalidationType) {
            _value = _wrappedValue
            self._invalidation = _invalidation
        }

        @preconcurrency @MainActor public static subscript<EnclosingSelf: UIView>(
            _enclosingInstance instance: EnclosingSelf,
            wrapped wrappedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Value>,
            storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Invalidating<Value, InvalidationType>>
        ) -> Value {
            get { instance[keyPath: storageKeyPath]._value }
            set {
                let old = instance[keyPath: storageKeyPath]._value
                instance[keyPath: storageKeyPath]._value = newValue
                if old != newValue { instance[keyPath: storageKeyPath]._invalidation.invalidate(view: instance) }
            }
        }

        public init(wrappedValue: Value, _ invalidation: InvalidationType) {
            self.init(_wrappedValue: wrappedValue, _invalidation: invalidation)
        }
        public init<InvalidationType1, InvalidationType2>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2) where InvalidationType == UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(invalidation1, invalidation2))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, InvalidationType3>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), invalidation3))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, InvalidationType5>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), invalidation5))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5, InvalidationType6>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5, _ invalidation6: InvalidationType6) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, UIView.Invalidations.Tuple<InvalidationType5, InvalidationType6>>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating, InvalidationType6 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), UIView.Invalidations.Tuple(invalidation5, invalidation6)))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5, InvalidationType6, InvalidationType7>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5, _ invalidation6: InvalidationType6, _ invalidation7: InvalidationType7) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType5, InvalidationType6>, InvalidationType7>>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating, InvalidationType6 : UIViewInvalidating, InvalidationType7 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation5, invalidation6), invalidation7)))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5, InvalidationType6, InvalidationType7, InvalidationType8>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5, _ invalidation6: InvalidationType6, _ invalidation7: InvalidationType7, _ invalidation8: InvalidationType8) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType5, InvalidationType6>, UIView.Invalidations.Tuple<InvalidationType7, InvalidationType8>>>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating, InvalidationType6 : UIViewInvalidating, InvalidationType7 : UIViewInvalidating, InvalidationType8 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation5, invalidation6), UIView.Invalidations.Tuple(invalidation7, invalidation8))))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5, InvalidationType6, InvalidationType7, InvalidationType8, InvalidationType9>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5, _ invalidation6: InvalidationType6, _ invalidation7: InvalidationType7, _ invalidation8: InvalidationType8, _ invalidation9: InvalidationType9) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType5, InvalidationType6>, UIView.Invalidations.Tuple<InvalidationType7, InvalidationType8>>>, InvalidationType9>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating, InvalidationType6 : UIViewInvalidating, InvalidationType7 : UIViewInvalidating, InvalidationType8 : UIViewInvalidating, InvalidationType9 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation5, invalidation6), UIView.Invalidations.Tuple(invalidation7, invalidation8))), invalidation9))
        }
        public init<InvalidationType1, InvalidationType2, InvalidationType3, InvalidationType4, InvalidationType5, InvalidationType6, InvalidationType7, InvalidationType8, InvalidationType9, InvalidationType10>(wrappedValue: Value, _ invalidation1: InvalidationType1, _ invalidation2: InvalidationType2, _ invalidation3: InvalidationType3, _ invalidation4: InvalidationType4, _ invalidation5: InvalidationType5, _ invalidation6: InvalidationType6, _ invalidation7: InvalidationType7, _ invalidation8: InvalidationType8, _ invalidation9: InvalidationType9, _ invalidation10: InvalidationType10) where InvalidationType == UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType1, InvalidationType2>, UIView.Invalidations.Tuple<InvalidationType3, InvalidationType4>>, UIView.Invalidations.Tuple<UIView.Invalidations.Tuple<InvalidationType5, InvalidationType6>, UIView.Invalidations.Tuple<InvalidationType7, InvalidationType8>>>, UIView.Invalidations.Tuple<InvalidationType9, InvalidationType10>>, InvalidationType1 : UIViewInvalidating, InvalidationType2 : UIViewInvalidating, InvalidationType3 : UIViewInvalidating, InvalidationType4 : UIViewInvalidating, InvalidationType5 : UIViewInvalidating, InvalidationType6 : UIViewInvalidating, InvalidationType7 : UIViewInvalidating, InvalidationType8 : UIViewInvalidating, InvalidationType9 : UIViewInvalidating, InvalidationType10 : UIViewInvalidating {
            self.init(_wrappedValue: wrappedValue, _invalidation: UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation1, invalidation2), UIView.Invalidations.Tuple(invalidation3, invalidation4)), UIView.Invalidations.Tuple(UIView.Invalidations.Tuple(invalidation5, invalidation6), UIView.Invalidations.Tuple(invalidation7, invalidation8))), UIView.Invalidations.Tuple(invalidation9, invalidation10)))
        }
    }
}
