import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// MARK: - Menu elements and actions

@preconcurrency @MainActor open class UIMenuElement: NSObject, UIAccessibilityIdentification {
    var _title = ""
    var _subtitle: String?
    var _image: UIImage?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    open var title: String { _title }
    open var subtitle: String? { get { _subtitle } set { _subtitle = newValue } }
    open var image: UIImage? { _image }
    open var preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic
    open var highlightStateUpdateHandler: ((UIMenuElement, Bool) -> Void)?
    open var accessibilityIdentifier: String?

    // MARK: @generated stubs begin UIMenuElement
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIAction: UIMenuElement, UIMenuLeaf {
    let _handler: UIActionHandler
    var _identifier: UIAction.Identifier
    var _sender: Any?

    init(_handler handler: @escaping UIActionHandler, identifier: UIAction.Identifier?) {
        _handler = handler
        _identifier = identifier ?? UIAction.Identifier(UUID().uuidString)
        super.init()
    }

    public required init?(coder: NSCoder) {
        _handler = { _ in }
        _identifier = UIAction.Identifier(UUID().uuidString)
        super.init(coder: coder)
    }

    public convenience init(title: String = "", image: UIImage? = nil, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off, handler: @escaping UIActionHandler) {
        self.init(title: title, subtitle: nil, image: image, selectedImage: nil, preferredImageVisibility: .automatic, identifier: identifier,
                  discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state, handler: handler)
    }

    public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off, handler: @escaping UIActionHandler) {
        self.init(title: title, subtitle: subtitle, image: image, selectedImage: nil, preferredImageVisibility: .automatic, identifier: identifier,
                  discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state, handler: handler)
    }

    public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off, handler: @escaping UIActionHandler) {
        self.init(title: title, subtitle: subtitle, image: image, selectedImage: selectedImage, preferredImageVisibility: .automatic, identifier: identifier,
                  discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state, handler: handler)
    }

    public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off, handler: @escaping UIActionHandler) {
        self.init(_handler: handler, identifier: identifier)
        _title = title
        _subtitle = subtitle
        _image = image
        self.selectedImage = selectedImage
        self.preferredImageVisibility = preferredImageVisibility
        self.discoverabilityTitle = discoverabilityTitle
        self.attributes = attributes
        self.state = state
    }

    open override var title: String { get { _title } set { _title = newValue } }
    open override var image: UIImage? { get { _image } set { _image = newValue } }
    open var selectedImage: UIImage?
    open var discoverabilityTitle: String?
    open var attributes: UIMenuElement.Attributes = []
    open var state: UIMenuElement.State = .off
    open var repeatBehavior: UIMenuElement.RepeatBehavior = .automatic
    open var identifier: UIAction.Identifier { _identifier }
    /// The control (or other object) that sent the action, while its handler runs.
    open var sender: Any? { _sender }

    /// Runs the handler with `sender` set.
    func _perform(sender: Any?) {
        let previous = _sender
        _sender = sender
        _handler(self)
        _sender = previous
    }

    open func performWithSender(_ sender: Any?, target: Any?) { _perform(sender: sender) }

    /// Unsupported: Android has no Live Text camera input, so the action is disabled and does nothing, as on
    /// an iOS device without it.
    @discardableResult open class func captureTextFromCamera(responder: any UIResponder & UIKeyInput, identifier: UIAction.Identifier?) -> Self {
        let action = Self(coder: NSCoder())!
        action._title = "Scan Text"
        action._image = UIImage(systemName: "text.viewfinder")
        if let identifier { action._identifier = identifier }
        action.attributes = [.disabled]
        return action
    }

    /// The element that sent the action (a bar button item or view), while its handler runs.
    open var presentationSourceItem: (any UIPopoverPresentationControllerSourceItem)? { _sender as? any UIPopoverPresentationControllerSourceItem }

    // MARK: @generated stubs begin UIAction
    // MARK: @generated stubs end
}

// MARK: - UIControl

@preconcurrency @MainActor open class UIControl: UIView, UIContextMenuInteractionDelegate {
    private struct TargetAction {
        weak var object: AnyObject?
        /// Value-type targets (rare) are held strongly.
        var value: Any?
        var action: Selector
        var events: UIControl.Event
        var target: Any? { object ?? value }
    }

    private var _actions: [(action: UIAction, events: UIControl.Event)] = []
    private var _targets: [TargetAction] = []
    private var _tracking = false
    private var _touchInside = false

    public override init(frame: CGRect) { super.init(frame: frame) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(frame: CGRect, primaryAction: UIAction?) {
        self.init(frame: frame)
        if let primaryAction { addAction(primaryAction, for: .primaryActionTriggered) }
    }

    // MARK: State

    open var isEnabled = true { didSet { if isEnabled != oldValue { _controlStateDidChange() } } }
    open var isSelected = false { didSet { if isSelected != oldValue { _controlStateDidChange() } } }
    open var isHighlighted = false { didSet { if isHighlighted != oldValue { _controlStateDidChange() } } }

    open var state: UIControl.State {
        var s: UIControl.State = []
        if isHighlighted { s.insert(.highlighted) }
        if !isEnabled { s.insert(.disabled) }
        if isSelected { s.insert(.selected) }
        return s
    }

    /// Whether a pointer is over the control (Views/UIHover.swift).
    var _isHovered = false { didSet { if _isHovered != oldValue { _pointerOrFocusDidChange() } } }

    /// Controls that look pressed until the finger lifts, however far it strays.
    var _staysPressedWhileTracking: Bool { false }
    /// Whether such a control is being tracked. `isHighlighted` covers the touches inside.
    private(set) var _isHeld = false {
        didSet { if _isHeld != oldValue, !isHighlighted, _staysPressedWhileTracking { _controlStateDidChange() } }
    }

    /// Subclasses refresh their appearance here (UIButton re-reads its per-state values).
    func _controlStateDidChange() { setNeedsLayout() }

    open var contentHorizontalAlignment: UIControl.ContentHorizontalAlignment = .center { didSet { setNeedsLayout() } }
    open var contentVerticalAlignment: UIControl.ContentVerticalAlignment = .center { didSet { setNeedsLayout() } }

    open var effectiveContentHorizontalAlignment: UIControl.ContentHorizontalAlignment {
        let rtl = traitCollection.layoutDirection == .rightToLeft
        switch contentHorizontalAlignment {
        case .leading: return rtl ? .right : .left
        case .trailing: return rtl ? .left : .right
        default: return contentHorizontalAlignment
        }
    }

    open var isTracking: Bool { _tracking }
    open var isTouchInside: Bool { _touchInside }

    open var showsMenuAsPrimaryAction = false
    open var isContextMenuInteractionEnabled = false { didSet { if isContextMenuInteractionEnabled != oldValue { _contextMenuEnabledDidChange() } } }
    /// The menu the control shows (a button's or bar button's `menu`), and the interaction that shows it
    /// (Interaction/UIContextMenuInteraction.swift).
    var _controlMenu: UIMenu?
    var _contextMenuInteractionStorage: UIContextMenuInteraction?
    /// Setting a tool tip adds a `UIToolTipInteraction` that shows it when a pointer rests on the control.
    open var toolTip: String? {
        didSet {
            guard toolTip != nil || _toolTipInteraction != nil else { return }
            let interaction = _toolTipInteraction ?? {
                let made = UIToolTipInteraction()
                _toolTipInteraction = made
                addInteraction(made)
                return made
            }()
            interaction.defaultToolTip = toolTip
        }
    }
    private var _toolTipInteraction: UIToolTipInteraction?
    open var toolTipInteraction: UIToolTipInteraction? { _toolTipInteraction }
    /// Stored; symbol images in controls don't animate their changes here.
    open var isSymbolAnimationEnabled = false

    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isEnabled else { return nil }
        return super.hitTest(point, with: event)
    }

    /// Controls that take touches around them where the theme has a smallest touch target.
    var _hasMinimumTouchTarget: Bool { false }

    open override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) || _hasMinimumTouchTarget && _isInTouchTarget(point)
    }

    // MARK: Targets and actions

    /// Targets made for Interface Builder actions (see InterfaceBuilder.swift), which only the control holds.
    var _retainedActionTargets: [AnyObject] = []

    open func addTarget(_ target: Any?, action: Selector, for controlEvents: UIControl.Event) {
        if let i = _targets.firstIndex(where: { _same($0.target, target) && $0.action == action }) {
            _targets[i].events.formUnion(controlEvents)
            return
        }
        let object = target.flatMap { $0 as AnyObject? }
        let isClass = target.map { type(of: $0) is AnyClass } ?? false
        _targets.append(TargetAction(object: isClass ? object : nil, value: isClass ? nil : target, action: action, events: controlEvents))
    }

    open func removeTarget(_ target: Any?, action: Selector?, for controlEvents: UIControl.Event) {
        for i in _targets.indices.reversed() where (target == nil || _same(_targets[i].target, target)) && (action == nil || _targets[i].action == action) {
            _targets[i].events.subtract(controlEvents)
            if _targets[i].events.isEmpty { _targets.remove(at: i) }
        }
    }

    open func addAction(_ action: UIAction, for controlEvents: UIControl.Event) {
        if let i = _actions.firstIndex(where: { $0.action.identifier == action.identifier }) {
            _actions[i] = (action, _actions[i].events.union(controlEvents))
            return
        }
        _actions.append((action, controlEvents))
    }

    open func removeAction(_ action: UIAction, for controlEvents: UIControl.Event) {
        removeAction(identifiedBy: action.identifier, for: controlEvents)
    }

    open func removeAction(identifiedBy actionIdentifier: UIAction.Identifier, for controlEvents: UIControl.Event) {
        for i in _actions.indices.reversed() where _actions[i].action.identifier == actionIdentifier {
            _actions[i].events.subtract(controlEvents)
            if _actions[i].events.isEmpty { _actions.remove(at: i) }
        }
    }

    open var allTargets: Set<AnyHashable> {
        Set(_targets.compactMap { ($0.target as? NSObject).map(AnyHashable.init) })
    }

    open var allControlEvents: UIControl.Event {
        _targets.reduce(_actions.reduce([]) { $0.union($1.events) }) { $0.union($1.events) }
    }

    open func actions(forTarget target: Any?, forControlEvent controlEvent: UIControl.Event) -> [String]? {
        let names = _targets.filter { _same($0.target, target) && !$0.events.isDisjoint(with: controlEvent) }.map(\.action.name)
        return names.isEmpty ? nil : names
    }

    public func enumerateEventHandlers(_ iterator: (UIAction?, (Any?, Selector)?, UIControl.Event, inout Bool) -> Void) {
        var stop = false
        for a in _actions {
            iterator(a.action, nil, a.events, &stop)
            if stop { return }
        }
        for t in _targets {
            iterator(nil, (t.target, t.action), t.events, &stop)
            if stop { return }
        }
    }

    /// Sends the actions for `controlEvents`. Target-actions get the touch event being delivered, if any (nil
    /// when the app calls this itself).
    open func sendActions(for controlEvents: UIControl.Event) {
        for a in _actions where !a.events.isDisjoint(with: controlEvents) { sendAction(a.action) }
        for t in _targets where !t.events.isDisjoint(with: controlEvents) { sendAction(t.action, to: t.target, for: UIEvent._delivering) }
    }

    open func sendAction(_ action: UIAction) { action._perform(sender: self) }

    open func sendAction(_ action: Selector, to target: Any?, for event: UIEvent?) {
        UIApplication.shared.sendAction(action, to: target, from: self, for: event)
    }

    open func performPrimaryAction() { sendActions(for: .primaryActionTriggered) }

    private func _same(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return (x as AnyObject) === (y as AnyObject)
        default: return false
        }
    }

    // MARK: Tracking

    open func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { true }
    open func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { true }
    open func endTracking(_ touch: UITouch?, with event: UIEvent?) {}
    open func cancelTracking(with event: UIEvent?) {}

    /// How far outside its bounds a touch can stray and still count as inside, as on iOS.
    private static let _slop: CGFloat = 70

    private func _inside(_ touch: UITouch) -> Bool {
        bounds.insetBy(dx: -Self._slop, dy: -Self._slop).contains(touch.location(in: self))
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        _touchInside = true
        _tracking = beginTracking(touch, with: event)
        isHighlighted = true
        _isHeld = _tracking
        if touch.tapCount > 1 { sendActions(for: .touchDownRepeat) } else { sendActions(for: .touchDown) }
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let wasInside = _touchInside
        _touchInside = _inside(touch)
        isHighlighted = _touchInside
        if _tracking { _tracking = continueTracking(touch, with: event) }
        _isHeld = _tracking
        switch (wasInside, _touchInside) {
        case (true, true): sendActions(for: .touchDragInside)
        case (false, false): sendActions(for: .touchDragOutside)
        case (true, false): sendActions(for: .touchDragExit)
        case (false, true): sendActions(for: .touchDragEnter)
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        _touchInside = _inside(touch)
        _isHeld = false
        isHighlighted = false
        if _tracking { endTracking(touch, with: event) }
        _tracking = false
        if _touchInside {
            sendActions(for: .touchUpInside)
            if !_primaryActionIsValueChange { sendActions(for: .primaryActionTriggered) }
        } else {
            sendActions(for: .touchUpOutside)
        }
    }

    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        _isHeld = false
        isHighlighted = false
        if _tracking { cancelTracking(with: event) }
        _tracking = false
        _touchInside = false
        sendActions(for: .touchCancel)
    }

    /// Value controls (switches, sliders, steppers, segmented and page controls) trigger their primary action
    /// when their value changes (`_sendValueChanged()`), not on every touch up inside, as on iOS.
    var _primaryActionIsValueChange: Bool { false }

    /// Sends `.valueChanged`, then `.primaryActionTriggered`, as a value control does when the user changes it.
    func _sendValueChanged() {
        sendActions(for: .valueChanged)
        sendActions(for: .primaryActionTriggered)
    }

    // MARK: Gesture recognizers

    /// Whether the control's default action is a one-finger single tap (`UIButton`), which wins over the same
    /// gesture recognized by an ancestor.
    var _defaultActionIsSingleTap: Bool { false }

    /// As on iOS, a one-finger single-tap recognizer on an ancestor doesn't begin when the tap lands on an
    /// enabled control whose default action is a tap: the control's action gets it instead. Recognizers on
    /// the control itself, and other gestures (double taps, pans), are unaffected.
    open override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer.view !== self, isEnabled, _defaultActionIsSingleTap,
           let tap = gestureRecognizer as? UITapGestureRecognizer,
           tap.numberOfTapsRequired == 1, tap.numberOfTouchesRequired == 1 {
            return false
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    // MARK: Context menu (UIContextMenuInteractionDelegate)

    open var contextMenuInteraction: UIContextMenuInteraction? { _contextMenuInteractionStorage }

    /// The control's menu (a button's `menu`); subclasses override to offer another.
    @discardableResult open func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        _menuConfiguration()
    }

    /// A control's menu attaches to the control without lifting a preview.
    @discardableResult open func contextMenuInteraction(_ interaction: UIContextMenuInteraction, previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    @discardableResult open func contextMenuInteraction(_ interaction: UIContextMenuInteraction, previewForDismissingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    open func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        isHighlighted = false
    }
    open func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {}
    /// Where the menu attaches: the middle of the control's bottom edge.
    @discardableResult open func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint { CGPoint(x: bounds.midX, y: bounds.maxY) }

    // MARK: @generated stubs begin UIControl
    // MARK: @generated stubs end
}
