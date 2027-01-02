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

// iOS 26's scroll edge effects: where floating elements (a view marked with a
// UIScrollEdgeElementContainerInteraction) sit over a scroll view's edge, content scrolled under them fades
// out (soft) or is covered (hard), so the elements stay legible. Bars here draw their own backgrounds, so
// only containers marked with the interaction get the effect.

/// One edge's effect (`UIScrollView.topEdgeEffect` and the others).
@preconcurrency @MainActor open class UIScrollEdgeEffect: NSObject {
    let _edge: UIRectEdge
    weak var _scrollView: UIScrollView?

    init(_edge: UIRectEdge, scrollView: UIScrollView) {
        self._edge = _edge
        _scrollView = scrollView
        super.init()
    }

    open var isHidden = false { didSet { _scrollView.map(_ScrollEdgeEffects.update) } }
    open var style: UIScrollEdgeEffect.Style = .automatic { didSet { _scrollView.map(_ScrollEdgeEffects.update) } }
}

extension UIScrollEdgeEffect {
    @preconcurrency @MainActor open class Style: NSObject {
        let _name: String
        init(_name: String) {
            self._name = _name
            super.init()
        }
        private static let _automatic = Style(_name: "automatic")
        private static let _soft = Style(_name: "soft")
        private static let _hard = Style(_name: "hard")
        /// Soft, as on iPhone.
        open class var automatic: UIScrollEdgeEffect.Style { _automatic }
        /// Content fades out toward the edge.
        open class var soft: UIScrollEdgeEffect.Style { _soft }
        /// Content is covered up to the elements, with a dividing line.
        open class var hard: UIScrollEdgeEffect.Style { _hard }
        open override var description: String { "UIScrollEdgeEffect.Style.\(_name)" }
    }
}

extension UIScrollView {
    func _edgeEffect(_ edge: UIRectEdge) -> UIScrollEdgeEffect {
        if let effect = _edgeEffects.first(where: { $0._edge == edge }) { return effect }
        let effect = UIScrollEdgeEffect(_edge: edge, scrollView: self)
        _edgeEffects.append(effect)
        return effect
    }
}

/// Marks a view as holding elements that float over a scroll view's edge (buttons over the bottom of a
/// list, say): the scroll view's edge effect covers the content behind it.
@preconcurrency @MainActor open class UIScrollEdgeElementContainerInteraction: NSObject, UIInteraction {
    open var edge: UIRectEdge = .bottom { didSet { _changed() } }
    open weak var scrollView: UIScrollView? {
        didSet {
            if let old = oldValue, old !== scrollView { _ScrollEdgeEffects.update(old) }
            _changed()
        }
    }
    private weak var _view: UIView?
    open var view: UIView? { _view }

    public override init() { super.init() }

    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) {
        _view = view
        if view == nil { _ScrollEdgeEffects.unregister(self) } else { _ScrollEdgeEffects.register(self) }
        _changed()
    }

    private func _changed() {
        if _view != nil { _ScrollEdgeEffects.register(self) }
        if let scrollView { _ScrollEdgeEffects.update(scrollView) }
    }

    // MARK: @generated stubs begin UIScrollEdgeElementContainerInteraction
    // MARK: @generated stubs end
}

/// Draws the edge effects as gradient layers along a scroll view's visible edges.
@MainActor enum _ScrollEdgeEffects {
    private static var containers: [_TintDimming.WeakBox<UIScrollEdgeElementContainerInteraction>] = []
    static let layerName = "_UIScrollEdgeEffect"
    /// How far past the elements the soft fade reaches.
    static let fadeLength: CGFloat = 16

    static func register(_ interaction: UIScrollEdgeElementContainerInteraction) {
        containers.removeAll { $0.value == nil }
        if !containers.contains(where: { $0.value === interaction }) { containers.append(.init(interaction)) }
    }

    static func unregister(_ interaction: UIScrollEdgeElementContainerInteraction) {
        containers.removeAll { $0.value == nil || $0.value === interaction }
        if let scrollView = interaction.scrollView { update(scrollView) }
    }

    /// How far each edge's elements reach into the scroll view's visible area (0 where there are none).
    static func extents(for scrollView: UIScrollView) -> [(UIRectEdge, CGFloat)] {
        var result: [(UIRectEdge, CGFloat)] = []
        let visible = scrollView.bounds
        for box in containers {
            guard let interaction = box.value, interaction.scrollView === scrollView, let view = interaction.view,
                  view.window != nil, view.window === scrollView.window, !view.isHidden else { continue }
            let frame = scrollView.convert(view.bounds, from: view)
            for edge in [UIRectEdge.top, .left, .bottom, .right] where interaction.edge.contains(edge) {
                let extent: CGFloat
                switch edge {
                case .top: extent = frame.maxY - visible.minY
                case .bottom: extent = visible.maxY - frame.minY
                case .left: extent = frame.maxX - visible.minX
                default: extent = visible.maxX - frame.minX
                }
                guard extent > 0 else { continue }
                if let i = result.firstIndex(where: { $0.0 == edge }) { result[i].1 = max(result[i].1, extent) } else { result.append((edge, extent)) }
            }
        }
        return result
    }

    /// Whether content lies under an edge: scrolled past its resting position there.
    static func contentIsUnder(_ edge: UIRectEdge, in scrollView: UIScrollView) -> Bool {
        let o = scrollView.contentOffset, inset = scrollView.adjustedContentInset, size = scrollView.bounds.size
        let content = scrollView.contentSize
        switch edge {
        case .top: return o.y > -inset.top + 0.5
        case .left: return o.x > -inset.left + 0.5
        case .bottom: return o.y + size.height < content.height + inset.bottom - 0.5
        default: return o.x + size.width < content.width + inset.right - 0.5
        }
    }

    /// Scroll views that have effect layers now, so scrolling the many without any doesn't scan their sublayers.
    private(set) static var layered: Set<ObjectIdentifier> = []

    static func update(_ scrollView: UIScrollView) {
        let id = ObjectIdentifier(scrollView)
        // Runs on every scroll: nothing to do for a scroll view without containers or effect layers.
        guard layered.contains(id) || containers.contains(where: { $0.value?.scrollView === scrollView }) else { return }
        let existing = (scrollView.layer.sublayers ?? []).filter { $0.name?.hasPrefix(layerName) == true }
        defer {
            if scrollView.layer.sublayers?.contains(where: { $0.name?.hasPrefix(layerName) == true }) == true { layered.insert(id) } else { layered.remove(id) }
        }
        let extents = containers.isEmpty ? [] : extents(for: scrollView)
        guard !extents.isEmpty || !existing.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        var kept: [CALayer] = []
        for (edge, extent) in extents {
            let effect = scrollView._edgeEffects.first { $0._edge == edge }
            guard effect?.isHidden != true, contentIsUnder(edge, in: scrollView) else { continue }
            let name = layerName + ".\(edge.rawValue)"
            let layer = (existing.first { $0.name == name } as? CAGradientLayer) ?? {
                let made = CAGradientLayer()
                made.name = name
                return made
            }()
            configure(layer, edge: edge, extent: extent, hard: effect?.style === UIScrollEdgeEffect.Style.hard, in: scrollView)
            // Above the content and any other sublayers.
            if layer.superlayer !== scrollView.layer || scrollView.layer.sublayers?.last !== layer {
                layer.removeFromSuperlayer()
                scrollView.layer.addSublayer(layer)
            }
            kept.append(layer)
        }
        for layer in existing where !kept.contains(where: { $0 === layer }) { layer.removeFromSuperlayer() }
    }

    private static func configure(_ layer: CAGradientLayer, edge: UIRectEdge, extent: CGFloat, hard: Bool, in scrollView: UIScrollView) {
        let b = scrollView.bounds
        let depth = min(hard ? extent : extent + fadeLength, edge == .top || edge == .bottom ? b.height : b.width)
        let background = (scrollView.backgroundColor ?? .systemBackground).resolvedColor(with: scrollView.traitCollection)
        let solid = background.withAlphaComponent(1).cgColor, clear = background.withAlphaComponent(0).cgColor
        let frame: CGRect
        switch edge {
        case .top:
            frame = CGRect(x: b.minX, y: b.minY, width: b.width, height: depth)
            layer.startPoint = CGPoint(x: 0.5, y: 0); layer.endPoint = CGPoint(x: 0.5, y: 1)
        case .bottom:
            frame = CGRect(x: b.minX, y: b.maxY - depth, width: b.width, height: depth)
            layer.startPoint = CGPoint(x: 0.5, y: 1); layer.endPoint = CGPoint(x: 0.5, y: 0)
        case .left:
            frame = CGRect(x: b.minX, y: b.minY, width: depth, height: b.height)
            layer.startPoint = CGPoint(x: 0, y: 0.5); layer.endPoint = CGPoint(x: 1, y: 0.5)
        default:
            frame = CGRect(x: b.maxX - depth, y: b.minY, width: depth, height: b.height)
            layer.startPoint = CGPoint(x: 1, y: 0.5); layer.endPoint = CGPoint(x: 0, y: 0.5)
        }
        layer.frame = frame
        if hard {
            let line = UIColor.separator.resolvedColor(with: scrollView.traitCollection).cgColor
            layer.colors = [solid, solid, line]
            layer.locations = [0, NSNumber(value: Double(max(0, 1 - 1 / max(depth, 1)))), 1]
        } else {
            // Opaque behind the elements' first half, fading out past them.
            let solidEnd = depth > 0 ? Double(extent / 2 / depth) : 0
            layer.colors = [solid, solid, clear]
            layer.locations = [0, NSNumber(value: solidEnd), 1]
        }
    }
}

// MARK: Background extension

/// Extends its content view's look under the safe area's edges (iOS 26's background extension effect, which
/// mirrors and blurs the content there). Here the content is laid out inside the safe area, and the parts
/// beyond it show the content view's background color (no mirrored blur).
@preconcurrency @MainActor open class UIBackgroundExtensionView: UIView {
    open var contentView: UIView? {
        didSet {
            guard contentView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let contentView { addSubview(contentView) }
            setNeedsLayout()
        }
    }
    /// Whether the content view is placed in the safe area (else the app places it).
    open var automaticallyPlacesContentView = true { didSet { setNeedsLayout() } }
    private let _extension = UIView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _extension.isUserInteractionEnabled = false
        addSubview(_extension)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _extension.isUserInteractionEnabled = false
        addSubview(_extension)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _extension.frame = bounds
        guard let contentView else { return }
        if automaticallyPlacesContentView { contentView.frame = bounds.inset(by: safeAreaInsets) }
        // The extension shows the content's background color behind it, out to the edges.
        _extension.backgroundColor = contentView.backgroundColor
        sendSubviewToBack(_extension)
    }
}
