import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

// Hovering pointers: Android's hover events (a mouse, a touchpad, or a stylus near the screen) drive
// UIHoverGestureRecognizer, hover styles (highlight and lift effects), tool tips and pointer interactions.

// MARK: Hover styles and effects

public protocol UIHoverEffect {}

public struct UIHoverHighlightEffect: UIHoverEffect {
    public init() {}
    public static var highlight: UIHoverHighlightEffect { UIHoverHighlightEffect() }
}

public struct UIHoverLiftEffect: UIHoverEffect {
    public init() {}
    public static var lift: UIHoverLiftEffect { UIHoverLiftEffect() }
}

public struct UIHoverAutomaticEffect: UIHoverEffect {
    public init() {}
    public static var automatic: UIHoverAutomaticEffect { UIHoverAutomaticEffect() }
}

extension UIHoverEffect where Self == UIHoverAutomaticEffect {
    public static var automatic: UIHoverAutomaticEffect { UIHoverAutomaticEffect() }
}

extension UIHoverEffect where Self == UIHoverHighlightEffect {
    public static var highlight: UIHoverHighlightEffect { UIHoverHighlightEffect() }
}

extension UIHoverEffect where Self == UIHoverLiftEffect {
    public static var lift: UIHoverLiftEffect { UIHoverLiftEffect() }
}

/// How a view reacts while a pointer hovers over it (`UIView.hoverStyle`): a highlight drawn over the view's
/// shape, or a lift (scaled up with a shadow).
@preconcurrency @MainActor open class UIHoverStyle: NSObject {
    @preconcurrency @MainActor public var effect: any UIHoverEffect
    @preconcurrency @MainActor public var shape: UIShape?
    open var isEnabled = true

    init(_effect: any UIHoverEffect, shape: UIShape?) {
        effect = _effect
        self.shape = shape
        super.init()
    }

    @preconcurrency @MainActor public convenience init(effect: some UIHoverEffect, shape: UIShape? = nil) {
        self.init(_effect: effect, shape: shape)
    }

    @preconcurrency @MainActor public convenience init(shape: UIShape? = nil) {
        self.init(_effect: UIHoverAutomaticEffect(), shape: shape)
    }

    /// The effect as drawn: automatic is a highlight, as for most views on iPadOS.
    var _isLift: Bool {
        if effect is UIHoverLiftEffect { return true }
        if let pointer = effect as? UIPointerEffect, case .lift = pointer { return true }
        return false
    }
}

/// Draws a view's hover effect.
@MainActor enum _HoverEffects {
    static let highlightName = "_UIHoverHighlight"

    static func show(_ style: UIHoverStyle, on view: UIView) {
        hide(on: view)
        guard style.isEnabled else { return }
        // A view that draws nothing behind its content (a plain button) has nothing to cast a shadow from: its
        // shape shows as a highlight that lifts with it.
        let castsShadow = drawsBackground(view)
        if style._isLift {
            var offsets: [String: Any] = ["transform.scale": CGFloat(0.06)]
            if castsShadow {
                offsets["shadowOpacity"] = CGFloat(0.25)
                offsets["shadowRadius"] = CGFloat(10)
                offsets["shadowOffset.height"] = CGFloat(4)
            }
            view._extras.hoverOffsets = offsets
            _MotionEffects.refresh(view)
        }
        if !style._isLift || !castsShadow {
            let layer = CAShapeLayer()
            layer.name = highlightName
            layer.frame = view.bounds
            layer.path = shapePath(style.shape, in: view).cgPath
            layer.fillColor = UIColor.label.withAlphaComponent(0.1).resolvedColor(with: view.traitCollection).cgColor
            view.layer.addSublayer(layer)
        }
    }

    static func hide(on view: UIView) {
        for sub in view.layer.sublayers ?? [] where sub.name == highlightName { sub.removeFromSuperlayer() }
        if view._viewExtras?.hoverOffsets != nil {
            view._viewExtras?.hoverOffsets = nil
            _MotionEffects.refresh(view)
        }
    }

    /// Whether the view, or a subview that fills it, has a background or an image of its own.
    static func drawsBackground(_ view: UIView) -> Bool {
        func draws(_ v: UIView) -> Bool {
            guard !v.isHidden, v.alpha > 0 else { return false }
            if let color = v.backgroundColor, color.resolvedColor(with: v.traitCollection).cgColor.alpha > 0 { return true }
            return v is UIImageView && (v as? UIImageView)?.image != nil || v is UIVisualEffectView
        }
        return draws(view) || view.subviews.contains {
            $0.frame.width >= view.bounds.width * 0.9 && $0.frame.height >= view.bounds.height * 0.9 && draws($0)
        }
    }

    static func shapePath(_ shape: UIShape?, in view: UIView) -> UIBezierPath {
        let rect = CGRect(origin: .zero, size: view.bounds.size)
        if let shape { return shape._resolved(in: rect).path }
        return UIBezierPath(roundedRect: rect, cornerRadius: view.layer.cornerRadius)
    }
}

// MARK: Pointer styles

extension UIPointerEffect {
    public var preview: UITargetedPreview {
        switch self {
        case .automatic(let p), .highlight(let p), .lift(let p): return p
        case .hover(let p, _, _, _): return p
        }
    }
}

extension UIPointerShape {
    public static var defaultCornerRadius: CGFloat { 8 }
}

/// A pointer's look over a region. Android draws the system's mouse pointer, so a style picks its icon
/// (an I-beam for a vertical beam, none for `hidden()`), and effects draw as hover effects.
@preconcurrency @MainActor open class UIPointerStyle: UIHoverStyle {
    enum _Kind { case system, hidden, effect(UIPointerEffect, UIPointerShape?), shape(UIPointerShape, UIAxis) }
    var _kind: _Kind = .system
    open var accessories: [UIPointerAccessory] = []

    override init(_effect: any UIHoverEffect, shape: UIShape?) {
        super.init(_effect: _effect, shape: shape)
    }

    @discardableResult open class func hidden() -> Self {
        let style = UIPointerStyle(_effect: UIHoverAutomaticEffect(), shape: nil)
        style._kind = .hidden
        return style as! Self
    }

    @discardableResult open class func system() -> Self { UIPointerStyle(_effect: UIHoverAutomaticEffect(), shape: nil) as! Self }

    @preconcurrency @MainActor public convenience init(effect: UIPointerEffect, shape: UIPointerShape? = nil) {
        self.init(_effect: effect, shape: shape.flatMap(UIPointerStyle._uiShape))
        _kind = .effect(effect, shape)
    }

    @preconcurrency @MainActor public convenience init(shape: UIPointerShape, constrainedAxes: UIAxis = []) {
        self.init(_effect: UIHoverAutomaticEffect(), shape: nil)
        _kind = .shape(shape, constrainedAxes)
    }

    static func _uiShape(_ shape: UIPointerShape) -> UIShape? {
        switch shape {
        case .roundedRect(let rect, let radius): return .fixedRect(rect, cornerRadius: radius)
        case .path(let path): return .path(path)
        case .horizontalBeam, .verticalBeam: return nil
        }
    }

    /// The system pointer icon for the style.
    var _icon: PointerIcon {
        switch _kind {
        case .hidden: return .hidden
        case .shape(.verticalBeam, _), .effect(_, .verticalBeam?): return .text
        case .shape(.horizontalBeam, _), .effect(_, .horizontalBeam?): return .resizeVertical
        case .effect: return .hand
        default: return .arrow
        }
    }
}

@preconcurrency @MainActor open class UIPointerAccessory: NSObject {
    @preconcurrency @MainActor public let shape: UIPointerShape
    let _position: Position
    open var orientationMatchesAngle = false

    @preconcurrency @MainActor public init(_ shape: UIPointerShape, position: UIPointerAccessory.Position) {
        self.shape = shape
        _position = position
        super.init()
    }

    @preconcurrency @MainActor public class func arrow(_ position: UIPointerAccessory.Position) -> Self {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: -4, y: 3))
        path.addLine(to: CGPoint(x: 0, y: -3))
        path.addLine(to: CGPoint(x: 4, y: 3))
        path.close()
        return UIPointerAccessory(.path(path), position: position) as! Self
    }

    public struct Position: Sendable {
        public var offset: CGFloat
        public var angle: CGFloat
        public static var defaultOffset: CGFloat { 8 }
        public init(offset: CGFloat = Position.defaultOffset, angle: CGFloat = 0) {
            self.offset = offset
            self.angle = angle
        }
        public static var top: UIPointerAccessory.Position { Position(angle: 0) }
        public static var topRight: UIPointerAccessory.Position { Position(angle: .pi / 4) }
        public static var right: UIPointerAccessory.Position { Position(angle: .pi / 2) }
        public static var bottomRight: UIPointerAccessory.Position { Position(angle: 3 * .pi / 4) }
        public static var bottom: UIPointerAccessory.Position { Position(angle: .pi) }
        public static var bottomLeft: UIPointerAccessory.Position { Position(angle: 5 * .pi / 4) }
        public static var left: UIPointerAccessory.Position { Position(angle: 3 * .pi / 2) }
        public static var topLeft: UIPointerAccessory.Position { Position(angle: 7 * .pi / 4) }
    }
}

@preconcurrency @MainActor open class UIPointerRegion: NSObject {
    @preconcurrency @MainActor public let identifier: AnyHashable?
    open private(set) var rect: CGRect
    open var latchingAxes: UIAxis = []

    @preconcurrency @MainActor public init(rect: CGRect, identifier: AnyHashable? = nil) {
        self.rect = rect
        self.identifier = identifier
        super.init()
    }
}

@preconcurrency @MainActor open class UIPointerRegionRequest: NSObject {
    open private(set) var location: CGPoint
    open private(set) var modifiers: UIKeyModifierFlags

    init(location: CGPoint, modifiers: UIKeyModifierFlags) {
        self.location = location
        self.modifiers = modifiers
        super.init()
    }
}

/// Pointer lock (games capturing the mouse) isn't available to UIKit apps here: never locked, as on an iPad
/// without a pointer.
@preconcurrency @MainActor open class UIPointerLockState: NSObject {
    open var isLocked: Bool { false }

    // MARK: @generated stubs begin UIPointerLockState
    // MARK: @generated stubs end
}

extension UIPointerLockState {
    nonisolated public static let didChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIPointerLockStateDidChangeNotification")
    nonisolated public static let sceneUserInfoKey: String = "scene"
}

// MARK: Tool tips

@preconcurrency @MainActor open class UIToolTipConfiguration: NSObject {
    open private(set) var toolTip: String
    @preconcurrency @MainActor public let sourceRect: CGRect?

    init(_toolTip: String, sourceRect: CGRect?) {
        toolTip = _toolTip
        self.sourceRect = sourceRect
        super.init()
    }

    public convenience init(toolTip: String) { self.init(_toolTip: toolTip, sourceRect: nil) }
    public convenience init(toolTip: String, in sourceRect: CGRect) { self.init(_toolTip: toolTip, sourceRect: sourceRect) }
}

/// Shows a tool tip when a pointer rests on the view for a moment.
@preconcurrency @MainActor open class UIToolTipInteraction: NSObject, UIInteraction {
    open var defaultToolTip: String?
    open weak var delegate: (any UIToolTipInteractionDelegate)?
    open var isEnabled = true
    private weak var _view: UIView?

    public override init() { super.init() }
    public init(defaultToolTip: String) {
        self.defaultToolTip = defaultToolTip
        super.init()
    }

    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    /// The configuration at a point in the view: the delegate's, else the default tool tip's.
    func _configuration(at point: CGPoint) -> UIToolTipConfiguration? {
        guard isEnabled else { return nil }
        if let delegate, let configuration = delegate.toolTipInteraction(self, configurationAt: point) { return configuration }
        guard let text = defaultToolTip, !text.isEmpty else { return nil }
        return UIToolTipConfiguration(toolTip: text)
    }

    // MARK: @generated stubs begin UIToolTipInteraction
    // MARK: @generated stubs end
}

/// The tool tip's bubble.
final class _ToolTipView: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .preferredFont(forTextStyle: .footnote)
        textColor = .label
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 6
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.separator.cgColor
        layer.masksToBounds = true
        textAlignment = .center
        numberOfLines = 0
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: Routing

extension _AppHost: PlatformScrollClient {
    nonisolated func platformScroll(_ scroll: PlatformScroll) -> Bool {
        MainActor.assumeIsolated {
            _WheelScrolling.handle(scroll, windows: UIApplication._shared?.windows ?? [], scale: UIScreen.main.scale)
        }
    }
}

/// Scrolls with the mouse wheel: the innermost scroll view under the pointer with room left that way.
@MainActor enum _WheelScrolling {
    /// How far one notch goes, as in Android's own scrolling views.
    static let distance: CGFloat = 64

    static func handle(_ scroll: PlatformScroll, windows: [UIWindow], scale: CGFloat) -> Bool {
        let point = CGPoint(x: CGFloat(scroll.x) / scale, y: CGFloat(scroll.y) / scale)
        guard let (window, local) = _HoverRouter.window(at: point, in: windows) else { return false }
        let dx = CGFloat(scroll.horizontal) * distance, dy = -CGFloat(scroll.vertical) * distance
        var v = window.hitTest(local, with: nil)
        while let view = v {
            v = view.superview
            guard let target = view as? UIScrollView, target.isScrollEnabled else { continue }
            let old = target.contentOffset, lo = target._minOffset, hi = target._maxOffset
            let new = CGPoint(x: dx == 0 ? old.x : min(max(old.x + dx, lo.x), hi.x), y: dy == 0 ? old.y : min(max(old.y + dy, lo.y), hi.y))
            guard new != old else { continue }
            target.setContentOffset(new, animated: false)
            target.flashScrollIndicators()
            return true
        }
        return false
    }
}

extension _AppHost: PlatformHoverClient {
    nonisolated func platformHover(_ hover: PlatformHover) {
        MainActor.assumeIsolated {
            _HoverRouter.shared.handle(hover, windows: UIApplication._shared?.windows ?? [], scale: UIScreen.main.scale)
        }
    }
}

/// Tracks what a hovering pointer is over, and tells hover recognizers, hover styles, tool tips and pointer
/// interactions.
@MainActor final class _HoverRouter {
    static let shared = _HoverRouter()
    /// How long the pointer rests before a tool tip shows.
    static let toolTipDelay = 0.6

    /// The views under the pointer, innermost first.
    private(set) var hovered: [UIView] = []
    private(set) var location: CGPoint = .zero
    private weak var window: UIWindow?
    private weak var styledView: UIView?
    private weak var pointerView: UIView?
    private var pointerRegion: UIPointerRegion?
    /// The icon last asked of the platform (`UIPointerStyle`).
    private(set) var pointerIcon: PointerIcon = .arrow
    private(set) var toolTipView: _ToolTipView?
    /// Pending tool tip; a dispatch work item, as `Timer` doesn't fire on Android's looper.
    private var toolTipTimer: DispatchWorkItem?
    private var toolTipAnchor: CGPoint = .zero
    var modifiers: UIKeyModifierFlags = []
    /// Tests set a service here.
    var pointerIconOverride: (any PointerIconService)?

    func handle(_ hover: PlatformHover, windows: [UIWindow], scale: CGFloat) {
        let point = CGPoint(x: CGFloat(hover.x) / scale, y: CGFloat(hover.y) / scale)
        if hover.phase == .exited {
            update(views: [], window: nil, point: point)
            return
        }
        guard let (window, local) = Self.window(at: point, in: windows) else {
            update(views: [], window: nil, point: point)
            return
        }
        var views: [UIView] = []
        var v = window.hitTest(local, with: nil)
        while let current = v {
            views.append(current)
            v = current.superview
        }
        update(views: views, window: window, point: local)
    }

    /// The frontmost window at a point of the screen, and the point in it.
    static func window(at point: CGPoint, in windows: [UIWindow]) -> (UIWindow, CGPoint)? {
        windows.reversed().first { !$0.isHidden && $0.isUserInteractionEnabled && $0.frame.contains(point) }
            .map { ($0, CGPoint(x: point.x - $0.frame.minX, y: point.y - $0.frame.minY)) }
    }

    /// The pointer moved to `point` (window coordinates) over `views` (innermost first).
    func update(views: [UIView], window: UIWindow?, point: CGPoint) {
        let previous = hovered
        hovered = views
        self.window = window
        location = point

        // Gesture recognizers: ended on views left, began or changed on views under the pointer.
        for view in previous where !views.contains(where: { $0 === view }) {
            for case let r as UIHoverGestureRecognizer in view.gestureRecognizers ?? [] { r._hoverEnded() }
            (view as? UIControl)?._isHovered = false
        }
        for view in views {
            (view as? UIControl)?._isHovered = true
            for case let r as UIHoverGestureRecognizer in view.gestureRecognizers ?? [] where r.isEnabled {
                r._hoverMoved(in: window)
            }
        }

        // Hover style: the innermost view with one.
        let styled = views.first { $0._viewExtras?.hoverStyle?.isEnabled == true }
        if styled !== styledView {
            if let old = styledView { _HoverEffects.hide(on: old) }
            styledView = styled
            if let styled, let style = styled.hoverStyle { _HoverEffects.show(style, on: styled) }
        }

        updatePointer(views: views, point: point)
        updateToolTip(views: views, point: point)
    }

    /// A view's style changed while hovered.
    func styleChanged(on view: UIView) {
        guard view === styledView || hovered.contains(where: { $0 === view }) else { return }
        if let old = styledView { _HoverEffects.hide(on: old) }
        styledView = nil
        update(views: hovered, window: window, point: location)
    }

    // MARK: Pointer interactions

    private func updatePointer(views: [UIView], point: CGPoint) {
        var found: (UIView, UIPointerInteraction)?
        for view in views {
            if let i = view.interactions.lazy.compactMap({ $0 as? UIPointerInteraction }).first(where: \.isEnabled) {
                found = (view, i)
                break
            }
        }
        let animator = _PointerAnimator()
        guard let (view, interaction) = found else {
            exitPointerRegion(animator)
            setIcon(.arrow)
            return
        }
        let local = view.convert(point, from: window)
        let request = UIPointerRegionRequest(location: local, modifiers: modifiers)
        let fallback = UIPointerRegion(rect: view.bounds)
        // A delegate that doesn't provide regions gets the view's bounds, as on iPadOS.
        let region = interaction.delegate?.pointerInteraction(interaction, regionFor: request, defaultRegion: fallback) ?? fallback
        if view !== pointerView || region.identifier != pointerRegion?.identifier || region.rect != pointerRegion?.rect {
            exitPointerRegion(animator)
            pointerView = view
            pointerRegion = region
            interaction.delegate?.pointerInteraction(interaction, willEnter: region, animator: animator)
            animator._run()
        }
        let style = interaction.delegate?.pointerInteraction(interaction, styleFor: region)
        setIcon(style?._icon ?? (view is UITextInput ? .text : .arrow))
    }

    private func exitPointerRegion(_ animator: _PointerAnimator) {
        guard let view = pointerView, let region = pointerRegion else { return }
        pointerView = nil
        pointerRegion = nil
        if let interaction = view.interactions.lazy.compactMap({ $0 as? UIPointerInteraction }).first {
            interaction.delegate?.pointerInteraction(interaction, willExit: region, animator: animator)
            animator._run()
        }
    }

    private func setIcon(_ icon: PointerIcon) {
        guard icon != pointerIcon else { return }
        pointerIcon = icon
        let service = pointerIconOverride ?? (Platforms.current as? any PointerIconProviding)?.pointerIcons
        service?.setPointerIcon(icon)
    }

    // MARK: Tool tips

    private func toolTipInteraction(in views: [UIView]) -> (UIView, UIToolTipInteraction)? {
        for view in views {
            if let i = view.interactions.lazy.compactMap({ $0 as? UIToolTipInteraction }).first(where: \.isEnabled) { return (view, i) }
        }
        return nil
    }

    private func updateToolTip(views: [UIView], point: CGPoint) {
        if let shown = toolTipView {
            // A shown tip stays until the pointer moves away.
            if hypot(point.x - toolTipAnchor.x, point.y - toolTipAnchor.y) > 8 || views.isEmpty {
                shown.removeFromSuperview()
                toolTipView = nil
            } else {
                return
            }
        }
        toolTipTimer?.cancel()
        toolTipTimer = nil
        guard toolTipInteraction(in: views) != nil else { return }
        let item = DispatchWorkItem { MainActor.assumeIsolated { _HoverRouter.shared.showToolTip() } }
        toolTipTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.toolTipDelay, execute: item)
    }

    /// Shows the tool tip for where the pointer rests (tests call it rather than waiting).
    func showToolTip() {
        toolTipTimer?.cancel()
        toolTipTimer = nil
        guard toolTipView == nil, let window, let (view, interaction) = toolTipInteraction(in: hovered) else { return }
        let local = view.convert(location, from: window)
        guard let configuration = interaction._configuration(at: local) else { return }
        let tip = _ToolTipView(frame: .zero)
        tip.text = configuration.toolTip
        let maxWidth = min(320, window.bounds.width - 16)
        var size = tip.sizeThatFits(CGSize(width: maxWidth - 12, height: .greatestFiniteMagnitude))
        size = CGSize(width: min(maxWidth, ceil(size.width) + 12), height: ceil(size.height) + 8)
        // Below the source rect, or the pointer, kept on screen.
        let anchor = configuration.sourceRect.map { window.convert($0, from: view) }
        var origin = CGPoint(x: (anchor?.midX ?? location.x) - size.width / 2, y: (anchor?.maxY ?? location.y + 16) + 6)
        origin.x = max(8, min(window.bounds.width - size.width - 8, origin.x))
        if origin.y + size.height > window.bounds.height - 8 { origin.y = (anchor?.minY ?? location.y) - size.height - 6 }
        tip.frame = CGRect(origin: origin, size: size)
        window.addSubview(tip)
        toolTipView = tip
        toolTipAnchor = location
    }

    var hasPendingToolTip: Bool { toolTipTimer != nil }

    /// For tests: forgets everything.
    func _reset() {
        toolTipTimer?.cancel()
        toolTipTimer = nil
        update(views: [], window: nil, point: .zero)
        toolTipView?.removeFromSuperview()
        toolTipView = nil
        pointerIcon = .arrow
        pointerIconOverride = nil
    }
}

/// Runs the animations a pointer interaction's delegate adds, at once.
@MainActor final class _PointerAnimator: NSObject, UIPointerInteractionAnimating {
    private var animations: [() -> Void] = []
    private var completions: [(Bool) -> Void] = []
    func addAnimations(_ animations: @escaping () -> Void) { self.animations.append(animations) }
    func addCompletion(_ completion: @escaping (Bool) -> Void) { completions.append(completion) }
    func _run() {
        let a = animations, c = completions
        animations = []
        completions = []
        if !a.isEmpty { UIView.animate(withDuration: 0.15) { for f in a { f() } } }
        for f in c { f(true) }
    }
}
