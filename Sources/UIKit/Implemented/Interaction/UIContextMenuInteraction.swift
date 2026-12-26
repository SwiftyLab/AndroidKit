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

// Context menus: a long press (or a touch, for a control showing its menu as its primary action) asks the
// delegate for a configuration, lifts a preview and shows the menu (MenuPresentation.swift).

@preconcurrency @MainActor open class UIContextMenuConfiguration: NSObject {
    let _identifier: any NSCopying
    let _previewProvider: UIContextMenuContentPreviewProvider?
    let _actionProvider: UIContextMenuActionProvider?

    public override init() {
        _identifier = NSString(string: UUID().uuidString)
        _previewProvider = nil
        _actionProvider = nil
        super.init()
    }

    init(_identifier identifier: (any NSCopying)?, previewProvider: UIContextMenuContentPreviewProvider?, actionProvider: UIContextMenuActionProvider?) {
        _identifier = identifier ?? NSString(string: UUID().uuidString)
        _previewProvider = previewProvider
        _actionProvider = actionProvider
        super.init()
    }

    @preconcurrency @MainActor public convenience init(identifier: (any NSCopying)? = nil, previewProvider: UIContextMenuContentPreviewProvider? = nil, actionProvider: UIContextMenuActionProvider? = nil) {
        self.init(_identifier: identifier, previewProvider: previewProvider, actionProvider: actionProvider)
    }

    open var identifier: any NSCopying { _identifier }
    /// Android shows elements in the order given whatever this says.
    open var preferredMenuElementOrder: UIContextMenuConfiguration.ElementOrder = .automatic
    /// Stored: Android doesn't drag several items with a menu.
    open var badgeCount = 0
    open var allowsTypeSelect = false
    open var secondaryItemIdentifiers: Set<AnyHashable> = []

    // MARK: @generated stubs begin UIContextMenuConfiguration
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIPreviewParameters: NSObject {
    /// The color behind the preview's view; nil for the default (clear).
    open var backgroundColor: UIColor!
    /// The visible shape; its bounding box is used, with its corner rounding approximated.
    open var visiblePath: UIBezierPath?
    open var shadowPath: UIBezierPath?
    var _textLineRects: [CGRect] = []

    public override init() { super.init() }

    public convenience init(textLineRects: [NSValue]) {
        self.init()
        _textLineRects = textLineRects.map(\.cgRectValue)
    }

    // MARK: @generated stubs begin UIPreviewParameters
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIPreviewTarget: NSObject {
    let _container: UIView?
    let _center: CGPoint
    let _transform: CGAffineTransform

    public override init() {
        _container = nil
        _center = .zero
        _transform = .identity
        super.init()
    }

    public init(container: UIView, center: CGPoint, transform: CGAffineTransform) {
        _container = container
        _center = center
        _transform = transform
        super.init()
    }

    public convenience init(container: UIView, center: CGPoint) {
        self.init(container: container, center: center, transform: .identity)
    }

    open var container: UIView { _container ?? UIView() }
    open var center: CGPoint { _center }
    open var transform: CGAffineTransform { _transform }

    // MARK: @generated stubs begin UIPreviewTarget
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UITargetedPreview: NSObject {
    let _view: UIView
    let _parameters: UIPreviewParameters
    let _target: UIPreviewTarget?

    public override init() {
        _view = UIView()
        _parameters = UIPreviewParameters()
        _target = nil
        super.init()
    }

    public init(view: UIView, parameters: UIPreviewParameters, target: UIPreviewTarget) {
        _view = view
        _parameters = parameters
        _target = target
        super.init()
    }

    /// The view must be in a window: the preview stands in for it where it is.
    public convenience init(view: UIView, parameters: UIPreviewParameters) {
        self.init(_view: view, parameters: parameters)
    }

    public convenience init(view: UIView) {
        self.init(_view: view, parameters: UIPreviewParameters())
    }

    init(_view view: UIView, parameters: UIPreviewParameters) {
        _view = view
        _parameters = parameters
        _target = nil
        super.init()
    }

    open var view: UIView { _view }
    open var parameters: UIPreviewParameters { _parameters }
    /// Where the preview sits: given, or the view's own place in its superview.
    open var target: UIPreviewTarget {
        if let _target { return _target }
        guard let superview = _view.superview else { return UIPreviewTarget(container: _view, center: CGPoint(x: _view.bounds.midX, y: _view.bounds.midY)) }
        return UIPreviewTarget(container: superview, center: _view.center)
    }
    open var size: CGSize { _parameters.visiblePath?.bounds.size ?? _view.bounds.size }

    @discardableResult open func retargetedPreview(with newTarget: UIPreviewTarget) -> UITargetedPreview {
        UITargetedPreview(view: _view, parameters: _parameters, target: newTarget)
    }

    // MARK: @generated stubs begin UITargetedPreview
    // MARK: @generated stubs end
}

/// The animator a context menu hands its delegate: animations run alongside the menu's own, completions
/// once it has finished appearing, going away or committing.
final class _ContextMenuAnimator: NSObject, UIContextMenuInteractionCommitAnimating, UIEditMenuInteractionAnimating {
    private var animations: [() -> Void] = []
    private var completions: [() -> Void] = []
    let previewViewController: UIViewController?
    var preferredCommitStyle: UIContextMenuInteractionCommitStyle = .dismiss

    init(previewViewController: UIViewController?) {
        self.previewViewController = previewViewController
        super.init()
    }

    func addAnimations(_ animations: @escaping () -> Void) { self.animations.append(animations) }
    func addCompletion(_ completion: @escaping () -> Void) { completions.append(completion) }

    func runAnimations(duration: TimeInterval = 0.25) {
        let pending = animations
        animations = []
        guard !pending.isEmpty else { return }
        UIView.animate(withDuration: duration, delay: 0, options: .allowUserInteraction) { for a in pending { a() } }
    }

    func runCompletions() {
        let pending = completions
        completions = []
        for c in pending { c() }
    }
}

/// Decides, as the long press is about to begin, whether there's a menu to show.
final class _ContextMenuGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var interaction: UIContextMenuInteraction?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        interaction?._prepare(gestureRecognizer) ?? false
    }
}

/// A control showing its menu as its primary action: begins as the finger comes down, so the control's own
/// tracking never starts, and follows the finger so it can slide onto an element and lift to choose it.
final class _MenuPrimaryActionRecognizer: UIGestureRecognizer {
    weak var interaction: UIContextMenuInteraction?

    override func _shouldReceive(_ touch: UITouch, event: UIEvent? = nil) -> Bool {
        guard let control = view as? UIControl, control.showsMenuAsPrimaryAction, control.isEnabled,
              control.isContextMenuInteractionEnabled, _touches.isEmpty else { return false }
        return super._shouldReceive(touch, event: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if state == .possible { state = .began }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { state = .changed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if state == .began || state == .changed { state = .ended } else { state = .failed }
    }
}

@preconcurrency @MainActor open class UIContextMenuInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIContextMenuInteractionDelegate)?
    private weak var _view: UIView?
    private let gestureDelegate = _ContextMenuGestureDelegate()
    private lazy var longPress: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer { [weak self] in self?._handle($0) }
        recognizer.minimumPressDuration = 0.5
        recognizer.delegate = gestureDelegate
        recognizer.name = "com.apple.UIKit.contextMenuInteraction"
        return recognizer
    }()
    private lazy var primaryAction: _MenuPrimaryActionRecognizer = {
        let recognizer = _MenuPrimaryActionRecognizer { [weak self] in self?._handle($0) }
        recognizer.interaction = self
        recognizer.delegate = gestureDelegate
        recognizer.name = "com.apple.UIKit.menuPrimaryAction"
        return recognizer
    }()
    /// Where the menu was asked for, in the view.
    private var _location = CGPoint.zero
    private var pendingConfiguration: UIContextMenuConfiguration?
    private(set) var _configuration: UIContextMenuConfiguration?
    private(set) var _presentation: _MenuPresentation?
    private var trackingStart: CGPoint?
    private var tracking = false
    private var previewController: UIViewController?
    /// A delegate UIKit made for the interaction (a list's), kept alive by it.
    var _retainedDelegate: AnyObject?

    public override init() {
        super.init()
        gestureDelegate.interaction = self
    }

    public init(delegate: any UIContextMenuInteractionDelegate) {
        _delegate = delegate
        super.init()
        gestureDelegate.interaction = self
    }

    open var delegate: (any UIContextMenuInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }

    open func willMove(to view: UIView?) {
        if let old = _view {
            old.removeGestureRecognizer(longPress)
            old.removeGestureRecognizer(primaryAction)
        }
    }

    open func didMove(to view: UIView?) {
        _view = view
        guard let view else { return }
        view.addGestureRecognizer(longPress)
        if view is UIControl { view.addGestureRecognizer(primaryAction) }
    }

    @discardableResult open func location(in view: UIView?) -> CGPoint {
        guard let source = _view else { return _location }
        return source.convert(_location, to: view)
    }

    /// `.rich` while a menu with a preview shows, `.compact` while one without does.
    open var menuAppearance: UIContextMenuInteraction.appearance {
        guard let p = _presentation, !p.isDismissing else { return .unknown }
        return p.preview != nil ? .rich : .compact
    }

    open func dismissMenu() { _presentation?.dismiss() }

    open func updateVisibleMenu(_ block: (UIMenu) -> UIMenu) {
        guard let p = _presentation, let panel = p.panel else { return }
        p.replaceMenu(block(panel.rootMenu))
    }

    // MARK: Showing

    /// The recognizer is about to begin: is there a menu?
    func _prepare(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let view = _view, view.window != nil, _presentation?.isDismissing ?? true, !_MenuPresentation.active.contains(where: { !$0.isDismissing }) else { return false }
        if recognizer === longPress, let control = view as? UIControl, control.showsMenuAsPrimaryAction { return false }
        _location = recognizer.location(in: view)
        pendingConfiguration = delegate?.contextMenuInteraction(self, configurationForMenuAtLocation: _location)
        return pendingConfiguration != nil
    }

    /// Shows the menu without a touch (an accessibility service activating a control whose menu is its
    /// primary action); false when there's none to show.
    func _presentWithoutTouch(asControlMenu: Bool) -> Bool {
        guard let view = _view, view.window != nil, _presentation?.isDismissing ?? true,
              !_MenuPresentation.active.contains(where: { !$0.isDismissing }) else { return false }
        _location = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        guard let configuration = delegate?.contextMenuInteraction(self, configurationForMenuAtLocation: _location) else { return false }
        tracking = false
        trackingStart = nil
        _present(configuration, asControlMenu: asControlMenu)
        return _presentation != nil
    }

    private func _handle(_ recognizer: UIGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard let configuration = pendingConfiguration else { return }
            pendingConfiguration = nil
            trackingStart = recognizer.location(in: nil)
            tracking = recognizer === primaryAction
            _present(configuration, asControlMenu: recognizer === primaryAction || (_view is UIControl))
        case .changed:
            guard let p = _presentation, let start = trackingStart else { return }
            let point = recognizer.location(in: nil)
            // The finger first has to move off the point it pressed, so lifting in place keeps the menu open.
            if !tracking, hypot(point.x - start.x, point.y - start.y) > 10 { tracking = true }
            if tracking { p.track(windowPoint: point, ended: false) }
        case .ended:
            if tracking, let p = _presentation { p.track(windowPoint: recognizer.location(in: nil), ended: true) }
            tracking = false
            trackingStart = nil
        default:
            tracking = false
            trackingStart = nil
        }
    }

    /// Shows the configuration's menu: from a control, attached to it with no preview or dimming; otherwise
    /// with the preview lifted over a dimmed window.
    func _present(_ configuration: UIContextMenuConfiguration, asControlMenu: Bool) {
        guard let view = _view, let window = view.window else { return }
        let menu = configuration._actionProvider?([])
        var preview: _MenuPreview?
        previewController = nil
        if !asControlMenu {
            let sourceFrame = view.convert(view.bounds, to: window)
            // The per-item method (iOS 16) first, then the one it replaced.
            if let targeted = delegate?.contextMenuInteraction(self, configuration: configuration, highlightPreviewForItemWithIdentifier: configuration.identifier)
                ?? delegate?.contextMenuInteraction(self, previewForHighlightingMenuWithConfiguration: configuration) {
                preview = Self.preview(for: targeted, in: window)
            } else if let controller = configuration._previewProvider?() {
                previewController = controller
                var size = controller.preferredContentSize
                if size.width <= 0 || size.height <= 0 {
                    let w = window.bounds.width - 32
                    size = CGSize(width: w, height: min(window.bounds.height * 0.5, w))
                }
                controller.loadViewIfNeeded()
                preview = _MenuPreview(view: controller.view, size: size, origin: sourceFrame, cornerRadius: 13,
                                       backgroundColor: controller.view.backgroundColor ?? .systemBackground)
            } else {
                preview = _MenuPreview(view: _PortalView(source: view), size: view.bounds.size, origin: sourceFrame,
                                       cornerRadius: max(10, view.layer.cornerRadius), backgroundColor: nil, hiddenSource: view)
            }
        }
        // Nothing to show at all.
        if menu == nil, preview == nil { return }
        let sourceRect = view.convert(view.bounds, to: window)
        let presentation = _MenuPresentation(menu: menu, in: window, sourceRect: sourceRect, preview: preview, dims: !asControlMenu)
        // A bar button item's menu actions have the item as their sender, as on iOS, not the button showing it.
        presentation.sender = (view as? _BarButton)?._item ?? view
        presentation.commandResponder = view
        _configuration = configuration
        _presentation = presentation
        let control = view as? UIControl
        presentation.didPerform = { [weak control] element in control?._menuDidPerform(element) }
        if preview != nil {
            presentation.previewTapped = { [weak self] in self?._commitPreview() }
        }
        presentation.willDismiss = { [weak self] in
            guard let self, let configuration = self._configuration else { return }
            let animator = _ContextMenuAnimator(previewViewController: self.previewController)
            self.delegate?.contextMenuInteraction(self, willEndFor: configuration, animator: animator)
            animator.runAnimations()
            self._endAnimator = animator
        }
        presentation.didDismiss = { [weak self] in
            guard let self else { return }
            self._presentation = nil
            self._configuration = nil
            self.previewController = nil
            self._endAnimator?.runCompletions()
            self._endAnimator = nil
        }
        // A control tells its targets its menu is about to show, as on iOS.
        if asControlMenu { control?.sendActions(for: .menuActionTriggered) }
        let animator = _ContextMenuAnimator(previewViewController: previewController)
        delegate?.contextMenuInteraction(self, willDisplayMenuFor: configuration, animator: animator)
        presentation.present(in: window)
        animator.runAnimations()
        if !asControlMenu { _Haptics.perform(.impact(style: UIImpactFeedbackGenerator.FeedbackStyle.medium.rawValue, intensity: 1)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { MainActor.assumeIsolated { animator.runCompletions() } }
    }

    private var _endAnimator: _ContextMenuAnimator?

    /// A tap on the preview: the delegate commits it (usually showing the preview's view controller).
    private func _commitPreview() {
        guard let p = _presentation, let configuration = _configuration else { return }
        let animator = _ContextMenuAnimator(previewViewController: previewController)
        delegate?.contextMenuInteraction(self, willPerformPreviewActionForMenuWith: configuration, animator: animator)
        p.dismiss(animated: true) {
            animator.runAnimations()
            animator.runCompletions()
        }
    }

    /// A targeted preview's view: mirrored where it is if it's in a window, else shown at its target.
    static func preview(for targeted: UITargetedPreview, in window: UIWindow) -> _MenuPreview {
        let view = targeted.view
        let path = targeted.parameters.visiblePath
        let radius = path.map { min($0.bounds.width, $0.bounds.height) > 0 ? 13 : 0 } ?? max(10, view.layer.cornerRadius)
        let background = targeted.parameters.backgroundColor
        if view.window != nil {
            let frame = view.convert(view.bounds, to: window)
            return _MenuPreview(view: _PortalView(source: view), size: view.bounds.size, origin: frame, cornerRadius: radius,
                                backgroundColor: background, hiddenSource: view)
        }
        let target = targeted.target
        let center = target.container.convert(target.center, to: window)
        let size = view.bounds.size
        return _MenuPreview(view: view, size: size,
                            origin: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height),
                            cornerRadius: radius, backgroundColor: background)
    }

    // MARK: @generated stubs begin UIContextMenuInteraction
    // MARK: @generated stubs end
}

// MARK: - Controls

extension UIControl {
    /// `isContextMenuInteractionEnabled` changed: the control gets (or loses) its context menu interaction.
    func _contextMenuEnabledDidChange() {
        if isContextMenuInteractionEnabled {
            if _contextMenuInteractionStorage == nil {
                let interaction = UIContextMenuInteraction(delegate: self)
                _contextMenuInteractionStorage = interaction
                addInteraction(interaction)
            }
        } else if let interaction = _contextMenuInteractionStorage {
            interaction.dismissMenu()
            removeInteraction(interaction)
            _contextMenuInteractionStorage = nil
        }
    }

    /// Shows the control's menu as a touch would when the menu is its primary action; false when it isn't.
    /// An accessibility activation uses it, since it sends no touches.
    func _presentMenuAsPrimaryAction() -> Bool {
        guard showsMenuAsPrimaryAction, isEnabled, isContextMenuInteractionEnabled,
              let interaction = _contextMenuInteractionStorage else { return false }
        return interaction._presentWithoutTouch(asControlMenu: true)
    }

    /// The menu a control shows (a button's `menu`), as a configuration.
    func _menuConfiguration() -> UIContextMenuConfiguration? {
        guard let menu = _controlMenu else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
    }

    /// An element of the control's menu was chosen: a pop-up button (`changesSelectionAsPrimaryAction`)
    /// shows it as its title and sends its primary action, as on iOS.
    func _menuDidPerform(_ element: UIMenuElement) {
        if let accessory = self as? _UICellAccessoryView { accessory._popUpMenuDidPerform(element); return }
        guard let button = self as? UIButton, button.changesSelectionAsPrimaryAction else { return }
        // A pop-up button's menu has exactly one element selected, whether or not it's `.singleSelection`.
        if let chosen = element as? any UIMenuLeaf, let menu = _controlMenu {
            func deselect(_ m: UIMenu) {
                for child in m.children {
                    if let leaf = child as? any UIMenuLeaf, leaf !== chosen { leaf.state = .off }
                    if let sub = child as? UIMenu { deselect(sub) }
                }
            }
            deselect(menu)
            chosen.state = .on
        }
        button._showSelectedMenuElement()
        sendActions(for: .primaryActionTriggered)
    }
}

extension UIButton {
    /// A pop-up button's title is its menu's selected element's (the first element when none is).
    func _showSelectedMenuElement() {
        guard changesSelectionAsPrimaryAction, let menu = _controlMenu else { return }
        func firstLeaf(_ m: UIMenu) -> UIMenuElement? {
            for child in m.children {
                if child is any UIMenuLeaf { return child }
                if let sub = child as? UIMenu, sub.options.contains(.displayInline), let leaf = firstLeaf(sub) { return leaf }
            }
            return nil
        }
        var selected = menu.selectedElements.first
        if selected == nil, let first = firstLeaf(menu) {
            // As on iOS, a pop-up button's menu always has an element selected.
            if let leaf = first as? any UIMenuLeaf { leaf.state = .on }
            selected = first
        }
        if let selected { setTitle(selected.title, for: .normal) }
    }
}
