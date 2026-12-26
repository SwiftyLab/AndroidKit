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

// The edit menu: iOS's horizontal bar of commands (Cut, Copy, Paste...) that points at a selection or a
// point, drawn by UIKit. UIEditMenuInteraction shows it for any view; text fields and text views show it
// for their selection (TextSelectionUI.swift).

@preconcurrency @MainActor open class UIEditMenuConfiguration: NSObject {
    let _identifier: AnyHashable
    let _sourcePoint: CGPoint

    public override init() {
        _identifier = AnyHashable(UUID())
        _sourcePoint = .zero
        super.init()
    }

    init(_identifier identifier: AnyHashable?, sourcePoint: CGPoint) {
        _identifier = identifier ?? AnyHashable(UUID())
        _sourcePoint = sourcePoint
        super.init()
    }

    @preconcurrency @MainActor public convenience init(identifier: AnyHashable?, sourcePoint: CGPoint) {
        self.init(_identifier: identifier, sourcePoint: sourcePoint)
    }

    @preconcurrency @MainActor public var identifier: AnyHashable { _identifier }
    open var sourcePoint: CGPoint { _sourcePoint }
    open var preferredArrowDirection: UIEditMenuArrowDirection = .automatic

    // MARK: @generated stubs begin UIEditMenuConfiguration
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIEditMenuInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIEditMenuInteractionDelegate)?
    private weak var _view: UIView?
    private var configuration: UIEditMenuConfiguration?
    private var menuView: _EditMenuView?

    public override init() { super.init() }

    public init(delegate: (any UIEditMenuInteractionDelegate)?) {
        _delegate = delegate
        super.init()
    }

    open var delegate: (any UIEditMenuInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }
    open func willMove(to view: UIView?) { if view == nil { dismissMenu() } }
    open func didMove(to view: UIView?) { _view = view }

    /// The point the visible menu is for, in `view`'s coordinates.
    @discardableResult open func location(in view: UIView?) -> CGPoint {
        guard let source = _view, let configuration else { return .zero }
        return source.convert(configuration.sourcePoint, to: view)
    }

    /// Shows the menu for a configuration: the delegate's menu (given the standard edit actions the responder
    /// chain can perform from the view), pointing at the delegate's target rect or the source point.
    open func presentEditMenu(with configuration: UIEditMenuConfiguration) {
        guard let view = _view, let window = view.window else { return }
        dismissMenu()
        self.configuration = configuration
        let suggested = _StandardEditAction.suggestedMenu(for: view)
        let menu = delegate?.editMenuInteraction(self, menuFor: configuration, suggestedActions: suggested.children) ?? suggested
        guard !_EditMenuView.leaves(of: menu).isEmpty else { return }
        let target = targetRect(for: configuration, in: view)
        let menuView = _EditMenuView(menu: menu, target: view.convert(target, to: window), in: window,
                                     preferredArrow: configuration.preferredArrowDirection)
        menuView.responderView = view
        menuView.sender = self
        self.menuView = menuView
        let animator = _ContextMenuAnimator(previewViewController: nil)
        delegate?.editMenuInteraction(self, willPresentMenuFor: configuration, animator: animator)
        menuView.willDismiss = { [weak self] in
            guard let self, let configuration = self.configuration else { return }
            let animator = _ContextMenuAnimator(previewViewController: nil)
            self.delegate?.editMenuInteraction(self, willDismissMenuFor: configuration, animator: animator)
            animator.runAnimations(duration: 0.15)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { MainActor.assumeIsolated { animator.runCompletions() } }
        }
        menuView.didDismiss = { [weak self, weak menuView] in
            guard let self, self.menuView === menuView else { return }
            self.menuView = nil
            self.configuration = nil
        }
        menuView.present()
        animator.runAnimations(duration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { MainActor.assumeIsolated { animator.runCompletions() } }
    }

    private func targetRect(for configuration: UIEditMenuConfiguration, in view: UIView) -> CGRect {
        if let d = delegate, let rect = _OptionalRequirement.probe({ d.editMenuInteraction(self, targetRectFor: configuration) }), !rect.isNull {
            return rect
        }
        return CGRect(origin: configuration.sourcePoint, size: .zero)
    }

    open func dismissMenu() { menuView?.dismiss(animated: true) }

    /// Asks the delegate for the menu again and shows it in place.
    open func reloadVisibleMenu() {
        guard let configuration, let view = _view, let menuView else { return }
        let suggested = _StandardEditAction.suggestedMenu(for: view)
        let menu = delegate?.editMenuInteraction(self, menuFor: configuration, suggestedActions: suggested.children) ?? suggested
        menuView.replaceMenu(menu)
    }

    /// Moves the menu to the delegate's current target rect.
    open func updateVisibleMenuPosition(animated: Bool) {
        guard let configuration, let view = _view, let window = view.window, let menuView else { return }
        let target = view.convert(targetRect(for: configuration, in: view), to: window)
        if animated { UIView.animate(withDuration: 0.2, delay: 0, options: .allowUserInteraction) { menuView.move(to: target) } } else { menuView.move(to: target) }
    }

    // MARK: @generated stubs begin UIEditMenuInteraction
    // MARK: @generated stubs end
}

/// The edit menu's bar: a rounded platter of titled commands separated by hairlines, with an arrow at the
/// target, paging with chevrons when they don't fit, and a submenu's elements replacing the bar's.
final class _EditMenuView: UIView {
    static var active: [_EditMenuView] = []

    @discardableResult
    static func dismissAll(in window: UIWindow? = nil, animated: Bool) -> Bool {
        let showing = active.filter { !$0.isDismissing && (window == nil || $0.window === window) }
        for v in showing { v.dismiss(animated: animated) }
        return !showing.isEmpty
    }

    private static let arrowSize = CGSize(width: 16, height: 8)
    private var style: UITheme.Controls.EditMenu { traitCollection.theme._control(\.editMenu) }
    private var appliedStyle: UITheme.Controls.EditMenu?

    /// The menus shown, innermost last (a submenu replaces its parent's elements).
    private var stack: [UIMenu]
    private var target: CGRect
    private let preferredArrow: UIEditMenuArrowDirection
    private let platter = UIView()
    private let arrow = _EditMenuArrowView()
    private var items: [(view: UIView, element: UIMenuElement?, kind: ItemKind)] = []
    private var page = 0
    private var pages: [[UIMenuElement]] = []
    private var highlighted: UIView?
    private(set) var isDismissing = false
    var sender: Any?
    var commandTarget: Any?
    /// Where commands without a target start looking for one.
    weak var responderView: UIResponder?
    var willDismiss: (() -> Void)?
    var didDismiss: (() -> Void)?
    private weak var hostWindow: UIWindow?

    enum ItemKind { case element, next, previous, back }

    init(menu: UIMenu, target: CGRect, in window: UIWindow, preferredArrow: UIEditMenuArrowDirection = .automatic) {
        stack = [menu]
        self.target = target
        self.preferredArrow = preferredArrow
        hostWindow = window
        super.init(frame: .zero)
        platter.clipsToBounds = true
        addSubview(platter)
        addSubview(arrow)
        accessibilityViewIsModal = false
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    /// The elements a menu shows on the bar: its leaves, with inline submenus' leaves in place and other
    /// submenus as one element.
    static func leaves(of menu: UIMenu) -> [UIMenuElement] {
        var result: [UIMenuElement] = []
        for child in menu.children {
            if let leaf = child as? any UIMenuLeaf, leaf.attributes.contains(.hidden) { continue }
            if let sub = child as? UIMenu, sub.options.contains(.displayInline) { result += leaves(of: sub) } else if !(child is UIDeferredMenuElement) { result.append(child) }
        }
        return result
    }

    func present() {
        guard let window = hostWindow else { return }
        _EditMenuView.dismissAll(animated: false)
        let host = _EditMenuHost.host(in: window)
        host.addSubview(self)
        Self.active.append(self)
        page = 0
        rebuild()
        alpha = 0
        transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.15, delay: 0, options: .allowUserInteraction) {
            self.alpha = 1
            self.transform = .identity
        }
    }

    func dismiss(animated: Bool) {
        guard !isDismissing else { return }
        isDismissing = true
        willDismiss?()
        let finish = { [weak self] in
            guard let self else { return }
            self.removeFromSuperview()
            Self.active.removeAll { $0 === self }
            self.didDismiss?()
        }
        guard animated, window != nil else { finish(); return }
        UIView.animate(withDuration: 0.15, animations: { self.alpha = 0 }, completion: { _ in finish() })
    }

    func replaceMenu(_ menu: UIMenu) {
        stack = [menu]
        page = 0
        rebuild()
    }

    func move(to target: CGRect) {
        self.target = target
        rebuild()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if let appliedStyle, appliedStyle != style { rebuild() }
    }

    // MARK: Layout

    private func applyStyle() {
        let theme = traitCollection.theme, style = style
        appliedStyle = style
        style.shadow.apply(to: layer)
        platter.backgroundColor = style.background.dynamic
        platter.layer.cornerRadius = theme.shapes.radius(style.corner, for: CGSize(width: 1000, height: style.height))
        // The shadow has the corners of the layer it's on.
        layer.cornerRadius = style.showsArrow ? 0 : platter.layer.cornerRadius
        arrow.color = style.background.dynamic
        arrow.isHidden = !style.showsArrow
    }

    private func makeLabel(_ text: String, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = style.title._font
        label.textColor = color
        label.textAlignment = .center
        return label
    }

    private func itemWidth(_ element: UIMenuElement) -> CGFloat {
        if element.title.isEmpty, element.image != nil { return max(44, style.minimumItemWidth) }
        let label = makeLabel(element.title, color: .label)
        return max(style.minimumItemWidth, ceil(label.sizeThatFits(CGSize(width: 1000, height: 100)).width) + 2 * style.padding)
    }

    /// Splits the elements into pages that fit the window, with room for the paging chevrons.
    private func paginate(_ elements: [UIMenuElement], maxWidth: CGFloat) -> [[UIMenuElement]] {
        let chevron: CGFloat = 36
        var pages: [[UIMenuElement]] = []
        var current: [UIMenuElement] = []
        var width: CGFloat = 0
        for e in elements {
            let w = itemWidth(e)
            let reserve = chevron * (pages.isEmpty ? 1 : 2)
            if !current.isEmpty, width + w + reserve > maxWidth {
                pages.append(current)
                current = []
                width = 0
            }
            current.append(e)
            width += w
        }
        if !current.isEmpty { pages.append(current) }
        // One page needs no chevrons, so it may use the whole width.
        if pages.count == 2, elements.reduce(0, { $0 + itemWidth($1) }) <= maxWidth { return [elements] }
        return pages
    }

    func rebuild() {
        guard let window = hostWindow, let menu = stack.last else { return }
        applyStyle()
        let style = style, height = style.height
        for v in platter.subviews { v.removeFromSuperview() }
        items = []
        highlighted = nil
        let safe = window.bounds.inset(by: window.safeAreaInsets).insetBy(dx: 8, dy: 8)._clearingKeyboard(in: window.bounds)
        let elements = Self.leaves(of: menu)
        pages = paginate(elements, maxWidth: safe.width)
        page = min(page, max(0, pages.count - 1))
        var row: [(UIView, UIMenuElement?, ItemKind, CGFloat)] = []
        func chevron(_ glyph: _MenuGlyphView.Glyph, _ kind: ItemKind) {
            let g = _MenuGlyphView(glyph, frame: CGRect(x: 0, y: 0, width: 14, height: 14))
            g.color = style.content.dynamic
            let box = UIView()
            box.isUserInteractionEnabled = false
            box.addSubview(g)
            box.isAccessibilityElement = true
            box.accessibilityLabel = kind == .next ? "More" : "Back"
            box.accessibilityTraits = .button
            row.append((box, nil, kind, 36))
        }
        if stack.count > 1 { chevron(.chevronLeft, .back) }
        if page > 0 { chevron(.chevronLeft, .previous) }
        for e in pages.isEmpty ? [] : pages[page] {
            let disabled = (e as? any UIMenuLeaf)?.attributes.contains(.disabled) ?? false
            let destructive = ((e as? any UIMenuLeaf)?.attributes.contains(.destructive) ?? false) || ((e as? UIMenu)?.options.contains(.destructive) ?? false)
            let color = (disabled ? style.disabledContent : destructive ? style.destructive : style.content).dynamic
            let view: UIView
            if e.title.isEmpty, let image = e.image {
                let iv = UIImageView(image: image)
                iv.tintColor = color
                iv.contentMode = .center
                view = iv
            } else {
                view = makeLabel(e.title, color: color)
            }
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = true
            view.accessibilityLabel = e.title
            view.accessibilityTraits = disabled ? [.button, .notEnabled] : .button
            row.append((view, e, .element, itemWidth(e)))
        }
        if page < pages.count - 1 { chevron(.chevronRight, .next) }
        let total = row.reduce(0) { $0 + $1.3 }
        var x: CGFloat = 0
        for (i, item) in row.enumerated() {
            if i > 0, let separator = style.separator {
                let line = UIView(frame: CGRect(x: x, y: 0, width: 1 / max(1, UIScreen.main.scale), height: height))
                line.backgroundColor = separator.dynamic
                platter.addSubview(line)
            }
            item.0.frame = CGRect(x: x, y: 0, width: item.3, height: height)
            if let g = item.0.subviews.first as? _MenuGlyphView { g.frame = CGRect(x: (item.3 - 14) / 2, y: (height - 14) / 2, width: 14, height: 14) }
            platter.addSubview(item.0)
            items.append((item.0, item.1, item.2))
            x += item.3
        }
        // Above the target, pointing down at it; below when there's no room above.
        let arrowH = style.showsArrow ? Self.arrowSize.height : 0
        let full = height + arrowH
        let roomAbove = target.minY - 6 - full >= safe.minY
        let below: Bool
        switch preferredArrow {
        case .up: below = true
        case .down: below = false
        default: below = !roomAbove
        }
        let width = min(total, safe.width)
        var left = target.midX - width / 2
        left = max(safe.minX, min(left, safe.maxX - width))
        // Below a text selection, clear its end handle's knob.
        let top = below ? min(target.maxY + 6, safe.maxY - full) : max(safe.minY, target.minY - 6 - full)
        transform = .identity
        frame = CGRect(x: left, y: top, width: width, height: full)
        platter.frame = CGRect(x: 0, y: below ? arrowH : 0, width: width, height: height)
        layer.shadowPath = nil
        let ax = max(14, min(target.midX - left, width - 14))
        arrow.pointsUp = below
        arrow.frame = CGRect(x: ax - Self.arrowSize.width / 2, y: below ? 0 : height - 0.5,
                             width: Self.arrowSize.width, height: arrowH + 0.5)
    }

    /// The titles of the elements on the bar's current page.
    var visibleTitles: [String] { items.compactMap { $0.element?.title } }

    /// Where an element (by title) is on the bar, in window coordinates.
    func frameOfItem(titled title: String) -> CGRect? {
        guard let item = items.first(where: { $0.element?.title == title }) else { return nil }
        return item.view.convert(item.view.bounds, to: nil)
    }

    // MARK: Touches

    private func item(at point: CGPoint) -> (view: UIView, element: UIMenuElement?, kind: ItemKind)? {
        let p = convert(point, to: platter)
        return items.first { $0.view.frame.contains(p) }
    }

    private func setHighlight(_ view: UIView?) {
        guard view !== highlighted else { return }
        let hasRipples = traitCollection.theme._motion(\.ripples)
        if let highlighted { _Ripple.release(highlighted); highlighted.backgroundColor = .clear }
        highlighted = view
        guard let view else { return }
        if hasRipples { _Ripple.press(view, color: style.highlight.dynamic) } else { view.backgroundColor = style.highlight.dynamic }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        setHighlight(item(at: t.location(in: self))?.view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        setHighlight(item(at: t.location(in: self))?.view)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { setHighlight(nil) }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        setHighlight(nil)
        guard let t = touches.first, let hit = item(at: t.location(in: self)) else { return }
        choose(hit)
    }

    private func choose(_ hit: (view: UIView, element: UIMenuElement?, kind: ItemKind)) {
        switch hit.kind {
        case .next: page += 1; rebuild()
        case .previous: page -= 1; rebuild()
        case .back: stack.removeLast(); page = 0; rebuild()
        case .element:
            guard let element = hit.element else { return }
            if let sub = element as? UIMenu {
                stack.append(sub)
                page = 0
                rebuild()
                return
            }
            if let leaf = element as? any UIMenuLeaf, leaf.attributes.contains(.disabled) { return }
            let keepsOpen = (element as? any UIMenuLeaf)?.attributes.contains(.keepsMenuPresented) ?? false
            if !keepsOpen { dismiss(animated: true) }
            var target = commandTarget
            if target == nil, let command = element as? UICommand, let responder = responderView {
                // Commands go up the responder chain from the menu's view, which may not be first responder.
                target = responder.target(forAction: command.action, withSender: command)
            }
            _MenuPresentation.perform(element, sender: sender, target: target)
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }
}

/// The arrow under (or over) the edit menu's platter.
final class _EditMenuArrowView: UIView {
    var color: UIColor = .white { didSet { setNeedsDisplay() } }
    var pointsUp = false { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(color.cgColor)
        let b = bounds
        if pointsUp {
            ctx.addLines(between: [CGPoint(x: 0, y: b.maxY), CGPoint(x: b.midX, y: 0), CGPoint(x: b.maxX, y: b.maxY)])
        } else {
            ctx.addLines(between: [CGPoint(x: 0, y: 0), CGPoint(x: b.midX, y: b.maxY), CGPoint(x: b.maxX, y: 0)])
        }
        ctx.closePath()
        ctx.fillPath()
    }
}

/// A full-window layer over the window's content that holds edit menus and text selection handles' touch
/// areas. It takes no touches itself: a touch on the edit menu or a selection handle goes to them, and any
/// other touch passes through to the views below (and closes the edit menu, as on iOS).
final class _EditMenuHost: UIView {
    /// Text selections whose handles this host routes touches to.
    var handleOwners: [() -> _TextSelectionUI?] = []

    static func host(in window: UIWindow) -> _EditMenuHost {
        let host = window.subviews.compactMap { $0 as? _EditMenuHost }.first ?? _EditMenuHost(frame: window.bounds)
        if host.superview !== window || window.subviews.last !== host {
            window.addSubview(host)
        }
        host.frame = window.bounds
        return host
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// Whether the last touch to begin anywhere closed an edit menu (so a tap on a text field's caret that
    /// closed it doesn't open it again).
    static var lastTouchClosedMenu = false

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden else { return nil }
        for sub in subviews.reversed() where !sub.isHidden {
            if let hit = sub.hitTest(convert(point, to: sub), with: event) { Self.lastTouchClosedMenu = false; return hit }
        }
        if let handle = _TextSelectionUI.active?.handleTouchView(at: point, in: self) {
            Self.lastTouchClosedMenu = false
            return handle
        }
        // A touch anywhere else closes the edit menu and goes on to the views below.
        let closing = _EditMenuView.active.contains { !$0.isDismissing }
        Self.lastTouchClosedMenu = closing
        if closing {
            DispatchQueue.main.async { MainActor.assumeIsolated { _ = _EditMenuView.dismissAll(animated: true) } }
        }
        return nil
    }
}
