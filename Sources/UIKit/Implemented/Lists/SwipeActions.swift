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

// MARK: - UIContextualAction

/// One button revealed by swiping a row: a title and/or image on a colored background. Tapping it (or a
/// full swipe, for the first action) runs the handler, which calls the completion when it's done.
@preconcurrency @MainActor open class UIContextualAction: NSObject {
    public typealias Handler = (UIContextualAction, UIView, @escaping (Bool) -> Void) -> Void

    public enum Style: Int, Sendable {
        case normal = 0
        case destructive = 1
    }

    private let _style: UIContextualAction.Style
    private let _handler: UIContextualAction.Handler
    private var _backgroundColor: UIColor?

    public convenience init(style: UIContextualAction.Style, title: String?, handler: @escaping UIContextualAction.Handler) {
        self.init(_style: style, title: title, handler: handler)
    }

    init(_style style: UIContextualAction.Style, title: String?, handler: @escaping UIContextualAction.Handler) {
        _style = style
        _handler = handler
        self.title = title
        super.init()
    }

    open var style: UIContextualAction.Style { _style }
    open var handler: UIContextualAction.Handler { _handler }
    open var title: String?
    open var image: UIImage?

    // The informal accessibility protocol, which iOS gives every NSObject: an action isn't a UIResponder here, so
    // it gets the properties its button reads. The label defaults to the title.
    open var isAccessibilityElement = false
    open var accessibilityLabel: String?
    open var accessibilityHint: String?
    open var accessibilityValue: String?

    /// Red for destructive actions and gray for normal ones, unless set.
    open var backgroundColor: UIColor! {
        get { _backgroundColor ?? (_style == .destructive ? .systemRed : .systemGray) }
        set { _backgroundColor = newValue }
    }

    /// The background and what's on it, in the theme's colors unless the app set the background.
    func _colors(_ style: UITheme.Controls.List) -> (background: UIColor, content: UIColor) {
        if let own = _backgroundColor { return (own, .white) }
        return _style == .destructive ? (style.swipeDestructive.dynamic, style.swipeDestructiveContent.dynamic)
            : (style.swipeAction.dynamic, style.swipeContent.dynamic)
    }
}

// MARK: - UISwipeActionsConfiguration

/// The actions a row reveals when swiped from one edge, first action nearest that edge.
@preconcurrency @MainActor open class UISwipeActionsConfiguration: NSObject {
    private let _actions: [UIContextualAction]

    public convenience init(actions: [UIContextualAction]) { self.init(_actions: actions) }

    init(_actions actions: [UIContextualAction]) {
        _actions = actions
        super.init()
    }

    open var actions: [UIContextualAction] { _actions }

    // The informal accessibility protocol, which iOS gives every NSObject: apps set these on a configuration, and
    // its actions' buttons are what the screen reader reads.
    open var accessibilityLabel: String?
    open var accessibilityHint: String?

    /// Whether swiping far enough runs the first action without a tap.
    open var performsFirstActionWithFullSwipe = true
}

// MARK: - Swipe tracking

/// What a table or list collection view (or SwiftUI's list) tells the swipe controller about its rows.
@MainActor package protocol _UISwipeActionsOwner: UIScrollView {
    func _swipeConfiguration(at indexPath: IndexPath, leading: Bool) -> UISwipeActionsConfiguration?
    func _swipeIndexPath(at point: CGPoint) -> IndexPath?
    func _swipeCell(at indexPath: IndexPath) -> UIView?
    func _swipeStateDidChange(_ cell: UIView, swiped: Bool)
}

@MainActor final class _UISwipeActionsPanGestureRecognizer: UIPanGestureRecognizer {}

/// Swipes a row sideways to reveal its actions: the row slides over a view of action buttons laid behind
/// it (a sibling, so the row's own background moves with it). A long enough swipe runs the first action.
@MainActor package final class _UISwipeActionsController: NSObject, UIGestureRecognizerDelegate {
    private weak var owner: (any _UISwipeActionsOwner)?
    private let pan = _UISwipeActionsPanGestureRecognizer(target: nil, action: nil)

    private(set) var indexPath: IndexPath?
    private weak var cell: UIView?
    private var leading = false
    private var configuration: UISwipeActionsConfiguration?
    private var actionsView: _UISwipeActionsView?
    private var marginCovers: [UIView] = []
    /// How far the row is moved (positive: to the right, revealing leading actions).
    private(set) var offset: CGFloat = 0
    private var startOffset: CGFloat = 0
    private var fullSwipeArmed = false

    package init(owner: any _UISwipeActionsOwner) {
        self.owner = owner
        super.init()
        pan.delegate = self
        pan.addTarget { [weak self] g in self?._handle(g) }
        owner.addGestureRecognizer(pan)
    }

    package var isOpen: Bool { indexPath != nil }

    /// Whether the touch is on the revealed actions: the actions view spans the whole row behind it, so a
    /// touch on the part of the row still showing isn't (it closes the actions, as on iOS).
    package func contains(_ touch: UITouch) -> Bool {
        guard let v = actionsView, v.superview != nil, v.bounds.contains(touch.location(in: v)) else { return false }
        if let cell, cell.bounds.contains(touch.location(in: cell)) { return false }
        return true
    }

    /// While a row's actions show, a touch anywhere else in the list is the list's, which closes them: the other
    /// rows' own controls (a delete button, a reorder grip) don't act on it.
    package func hitTest(_ point: CGPoint, hit: UIView?) -> UIView? {
        guard isOpen, let owner, let hit, hit !== owner, let v = actionsView, v.superview != nil else { return hit }
        if let cell, cell.bounds.contains(cell.convert(point, from: owner)) { return owner }
        return v.bounds.contains(v.convert(point, from: owner)) ? hit : owner
    }

    /// The row's frame moved by the swipe, for the owner placing its cells.
    package func displacement(for view: UIView) -> CGFloat { view === cell ? offset : 0 }

    // MARK: Gesture

    package func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let owner, !owner._listIsEditing else { return false }
        let t = pan.translation(in: owner)
        guard abs(t.x) > abs(t.y) else { return false }
        if isOpen { return true }
        let p = pan.location(in: owner)
        guard let ip = owner._swipeIndexPath(at: CGPoint(x: p.x - t.x, y: p.y - t.y)) else { return false }
        let wantLeading = t.x > 0
        guard let config = owner._swipeConfiguration(at: ip, leading: wantLeading), !config.actions.isEmpty,
              let cell = owner._swipeCell(at: ip) else { return false }
        _open(ip, cell: cell, leading: wantLeading, configuration: config)
        return true
    }

    private func _open(_ ip: IndexPath, cell: UIView, leading: Bool, configuration: UISwipeActionsConfiguration) {
        indexPath = ip
        self.cell = cell
        self.leading = leading
        self.configuration = configuration
        let v = actionsView ?? _UISwipeActionsView()
        v.controller = self
        v.configure(configuration.actions, leading: leading, style: _ListLook.of(cell).style)
        actionsView = v
        if let container = cell.superview { container.insertSubview(v, belowSubview: cell) }
        v.frame = _actionsFrame(of: cell)
        // Behind a row that's a segment, the actions have its resting corners.
        v.layer._setListCorners(_cornerRadii(of: cell))
        _coverMargins(beside: cell)
        owner?._swipeStateDidChange(cell, swiped: true)
    }

    /// In an inset list (inset-grouped tables and lists) the row slides under the list's margins rather
    /// than across them: views in the list's background color cover the margins beside the row. Lists
    /// with a background view, or without an opaque background color, go without.
    private func _coverMargins(beside cell: UIView) {
        _removeMarginCovers()
        guard let owner, let container = cell.superview, container === owner, let color = owner.backgroundColor else { return }
        var alpha: CGFloat = 0
        guard color.resolvedColor(with: owner.traitCollection).getRed(nil, green: nil, blue: nil, alpha: &alpha), alpha >= 1,
              (owner as? UITableView)?.backgroundView == nil, (owner as? UICollectionView)?.backgroundView == nil else { return }
        // A pixel taller than the row, to cover its antialiased edges (and its separator) too.
        let resting = _restingFrame(of: cell).insetBy(dx: 0, dy: -_hairline)
        let b = owner.bounds
        for strip in [CGRect(x: b.minX, y: resting.minY, width: resting.minX - b.minX, height: resting.height),
                      CGRect(x: resting.maxX, y: resting.minY, width: b.maxX - resting.maxX, height: resting.height)] where strip.width > 0.5 {
            let cover = UIView(frame: strip)
            cover.backgroundColor = color
            cover.isUserInteractionEnabled = false
            container.insertSubview(cover, aboveSubview: cell)
            marginCovers.append(cover)
        }
    }

    private func _removeMarginCovers() {
        for v in marginCovers { v.removeFromSuperview() }
        marginCovers = []
    }

    /// One device pixel. A row's edges needn't fall on whole pixels (a self-sized row's height seldom does),
    /// and its antialiased edge would let the actions behind it show through as a colored line.
    private var _hairline: CGFloat { 1 / (owner?.window?.screen.scale ?? UIScreen.main.scale) }

    /// Where the actions go: behind the row at rest, a pixel short of its top and bottom edges.
    private func _actionsFrame(of cell: UIView) -> CGRect { _restingFrame(of: cell).insetBy(dx: 0, dy: _hairline) }

    private func _cornerRadii(of cell: UIView) -> SIMD4<Float>? {
        cell.layer._cornerRadii ?? (cell as? UITableViewCell)?._backgroundRadii
    }

    /// The row's frame without the swipe.
    private func _restingFrame(of cell: UIView) -> CGRect { cell.frame.offsetBy(dx: -offset, dy: 0) }

    private var openWidth: CGFloat { actionsView?.totalWidth ?? 0 }

    private func _handle(_ g: UIGestureRecognizer) {
        guard let owner, let cell else { return }
        switch g.state {
        case .began:
            startOffset = offset
        case .changed:
            let t = pan.translation(in: owner).x
            var o = startOffset + t
            // The row moves only toward the side it was opened from.
            o = leading ? max(0, o) : min(0, o)
            let width = cell.bounds.width
            let fullAllowed = configuration?.performsFirstActionWithFullSwipe == true
            if abs(o) > openWidth && !fullAllowed {
                // Past the buttons it resists, as on iOS.
                let extra = abs(o) - openWidth
                o = (openWidth + extra * 0.25) * (o < 0 ? -1 : 1)
            }
            let armed = fullAllowed && abs(o) > max(openWidth + 40, width * 0.6)
            if armed != fullSwipeArmed {
                fullSwipeArmed = armed
                UIView.animate(withDuration: 0.2, delay: 0, options: .allowUserInteraction) { self._setOffset(o) }
            } else {
                _setOffset(o)
            }
        case .ended:
            let v = pan.velocity(in: owner).x
            if fullSwipeArmed, let first = configuration?.actions.first {
                fullSwipeArmed = false
                let width = cell.bounds.width
                UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { self._setOffset(self.leading ? width : -width) }
                _perform(first)
            } else if abs(offset) > openWidth / 2 || (leading ? v > 300 : v < -300) {
                UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction) { self._setOffset(self.leading ? self.openWidth : -self.openWidth) }
            } else {
                close(animated: true)
            }
        case .cancelled, .failed:
            close(animated: true)
        default:
            break
        }
    }

    private func _setOffset(_ o: CGFloat) {
        guard let cell else { return }
        let resting = _restingFrame(of: cell)
        offset = o
        cell.frame = resting.offsetBy(dx: o, dy: 0)
        actionsView?.frame = resting.insetBy(dx: 0, dy: _hairline)
        actionsView?.reveal(abs(o), fullSwipe: fullSwipeArmed)
    }

    /// Opens the trailing (or leading) actions of a row without a swipe (a delete accessory's tap).
    package func reveal(at ip: IndexPath, leading: Bool) {
        guard let owner, !isOpen, let config = owner._swipeConfiguration(at: ip, leading: leading), !config.actions.isEmpty,
              let cell = owner._swipeCell(at: ip) else { return }
        _open(ip, cell: cell, leading: leading, configuration: config)
        UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction) { self._setOffset(leading ? self.openWidth : -self.openWidth) }
    }

    package func close(animated: Bool) {
        guard isOpen else { return }
        let cell = self.cell
        let view = actionsView
        let covers = marginCovers
        marginCovers = []
        let finish = {
            view?.removeFromSuperview()
            for v in covers { v.removeFromSuperview() }
        }
        if animated, cell != nil {
            UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: { self._setOffset(0) }) { _ in
                for v in covers { v.removeFromSuperview() }
                if !self.isOpen { finish() }
            }
        } else {
            _setOffset(0)
            finish()
        }
        indexPath = nil
        configuration = nil
        fullSwipeArmed = false
        offset = 0
        if let cell { owner?._swipeStateDidChange(cell, swiped: false) }
        self.cell = nil
    }

    /// Runs an action's handler; the row closes when it calls the completion (a destructive action that
    /// succeeded leaves it to the app to delete the row).
    package func _perform(_ action: UIContextualAction) {
        guard let view = actionsView else { return }
        let source = view.button(for: action) ?? view
        action.handler(action, source) { [weak self] _ in
            self?.close(animated: true)
        }
    }
}

extension UIScrollView {
    /// Whether the table or collection view is editing (swipes don't start then).
    @MainActor var _listIsEditing: Bool {
        if let t = self as? UITableView { return t.isEditing }
        if let c = self as? UICollectionView { return c.isEditing }
        return false
    }
}

// MARK: - Action buttons

/// The buttons behind a swiped row, laid out from the side it was swiped from.
@MainActor final class _UISwipeActionsView: UIView {
    weak var controller: _UISwipeActionsController?
    private var buttons: [_UISwipeActionButton] = []
    private var leading = false

    private var color: UIColor?
    /// The action beside the row, which shows around the row's round corners where rows are segments.
    private var innerColor: UIColor?

    func configure(_ actions: [UIContextualAction], leading: Bool, style: UITheme.Controls.List) {
        self.leading = leading
        for b in buttons { b.removeFromSuperview() }
        buttons = actions.map { action in
            let b = _UISwipeActionButton(action: action, style: style)
            b.addAction(UIAction { [weak self, weak action] _ in
                guard let self, let action else { return }
                self.controller?._perform(action)
            }, for: .touchUpInside)
            addSubview(b)
            return b
        }
        clipsToBounds = true
        color = actions.first?._colors(style).background
        innerColor = actions.last?._colors(style).background
        backgroundColor = color
    }

    var totalWidth: CGFloat { buttons.reduce(0) { $0 + $1.preferredWidth } }

    func button(for action: UIContextualAction) -> UIView? { buttons.first { $0.action === action } }

    /// Lays the buttons out over `width` points from the swiped edge: each takes its share; a full swipe
    /// gives the first all of it.
    func reveal(_ width: CGFloat, fullSwipe: Bool) {
        let total = max(1, totalWidth)
        let h = bounds.height
        // The first action sits at the edge the row was swiped from, the others inward.
        var edge: CGFloat = leading ? 0 : bounds.width
        for (i, b) in buttons.enumerated() {
            let w = fullSwipe ? (i == 0 ? width : 0) : b.preferredWidth / total * width
            b.frame = leading ? CGRect(x: edge, y: 0, width: w, height: h) : CGRect(x: edge - w, y: 0, width: w, height: h)
            edge += leading ? w : -w
        }
        backgroundColor = width <= 0 ? .clear : fullSwipe || layer._cornerRadii == nil ? color : innerColor
    }
}

/// One action: its image above its title (or either alone), white on the action's color.
@MainActor final class _UISwipeActionButton: UIControl {
    let action: UIContextualAction
    private let label = UILabel()
    private let imageView = UIImageView()

    init(action: UIContextualAction, style: UITheme.Controls.List) {
        self.action = action
        super.init(frame: .zero)
        let colors = action._colors(style)
        backgroundColor = colors.background
        clipsToBounds = true
        label.text = action.title
        label.font = style.swipeTitle._font
        label.textColor = colors.content
        label.textAlignment = .center
        imageView.image = action.image
        imageView.tintColor = colors.content
        imageView.contentMode = .scaleAspectFit
        if action.image != nil { addSubview(imageView) }
        if action.title?.isEmpty == false { addSubview(label) }
        isAccessibilityElement = true
        accessibilityLabel = action.accessibilityLabel ?? action.title
        accessibilityHint = action.accessibilityHint
        accessibilityValue = action.accessibilityValue
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    var preferredWidth: CGFloat {
        let text = action.title.map { _ in ceil(label.sizeThatFits(CGSize(width: 1000, height: 100)).width) } ?? 0
        return max(74, text + 30)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        // Content stays at the inner edge while the button is narrower than it wants.
        let w = preferredWidth
        let contentX = b.width >= w ? (b.width - w) / 2 : 0
        let hasImage = action.image != nil, hasTitle = action.title?.isEmpty == false
        let titleSize = hasTitle ? label.sizeThatFits(CGSize(width: w, height: b.height)) : .zero
        let imageSize: CGFloat = hasImage ? 22 : 0
        let gap: CGFloat = hasImage && hasTitle ? 4 : 0
        let block = imageSize + gap + ceil(titleSize.height)
        var y = (b.height - block) / 2
        if hasImage {
            imageView.frame = CGRect(x: contentX + (w - imageSize) / 2, y: y, width: imageSize, height: imageSize)
            y += imageSize + gap
        }
        if hasTitle { label.frame = CGRect(x: contentX, y: y, width: w, height: ceil(titleSize.height)) }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.8 : 1 }
    }
}
