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

/// An alert or action sheet, drawn as iOS draws them: an alert is a centred rounded box with its title,
/// message and text fields, and its actions side by side (two short ones, cancel on the left) or stacked
/// (cancel last); an action sheet rises from the bottom with its cancel action in a separate group, or shows
/// in a popover in regular widths. The preferred action is bold (else the cancel action), destructive
/// actions are red. Tapping an action dismisses the controller, then calls the action's handler.
@MainActor open class UIAlertController: UIViewController, UISpringLoadedInteractionSupporting {
    private var _preferredStyle: UIAlertController.Style = .alert
    private var _actions: [UIAlertAction] = []
    private var _textFields: [UITextField] = []
    /// The action (or Return) that ends the alert, once chosen.
    var _chosenAction: UIAlertAction?
    private var _handled = false

    public convenience init(title: String?, message: String?, preferredStyle: UIAlertController.Style) {
        self.init(nibName: nil, bundle: nil)
        self.title = title
        self.message = message
        _preferredStyle = preferredStyle
        modalPresentationStyle = .custom
    }

    open override var title: String? { didSet { _alertView?._reload() } }
    open var message: String? { didSet { _alertView?._reload() } }
    open var preferredStyle: UIAlertController.Style { _preferredStyle }
    open var actions: [UIAlertAction] { _actions }
    /// The action Return triggers, shown bold.
    open var preferredAction: UIAlertAction? { didSet { _alertView?._reload() } }
    open var textFields: [UITextField]? { _textFields.isEmpty ? nil : _textFields }
    open var severity: UIAlertControllerSeverity = .default
    open var isSpringLoaded = false

    open func addAction(_ action: UIAlertAction) {
        if action.style == .cancel, _actions.contains(where: { $0.style == .cancel }) {
            Platforms.current?.log(.error, "UIKit: UIAlertController can only have one action with a style of UIAlertActionStyleCancel")
            return
        }
        action._alert = self
        _actions.append(action)
        _alertView?._reload()
    }

    open func addTextField(configurationHandler: ((UITextField) -> Void)? = nil) {
        guard _preferredStyle == .alert else {
            Platforms.current?.log(.error, "UIKit: text fields can only be added to an alert controller of style UIAlertControllerStyleAlert")
            return
        }
        let field = _AlertTextField(frame: CGRect(x: 0, y: 0, width: 238, height: 30))
        field.font = .preferredFont(forTextStyle: .subheadline)
        field.backgroundColor = UIColor(dynamicProvider: { t in
            t.userInterfaceStyle == .dark ? UIColor(red: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1) : .white
        })
        field.layer.cornerRadius = 7
        field.layer.borderWidth = 0.5
        field.layer.borderColor = UIColor.opaqueSeparator.cgColor
        field.addAction(UIAction { [weak self] _ in self?._returnPressed() }, for: .primaryActionTriggered)
        _textFields.append(field)
        configurationHandler?(field)
        _alertView?._reload()
    }

    // MARK: Presentation

    /// How the alert presents: an action sheet is a popover in regular widths, everything else this
    /// controller's own presentation.
    var _presentationStyle: UIModalPresentationStyle {
        let traits = UIScreen.main.traitCollection
        if _preferredStyle == .actionSheet, traits.horizontalSizeClass == .regular, traits.verticalSizeClass == .regular { return .popover }
        return .custom
    }

    var _alertView: _AlertView? { viewIfLoaded as? _AlertView }

    open override func loadView() {
        let v = _AlertView(frame: .zero)
        v._controller = self
        view = v
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        _handled = false
        _chosenAction = nil
        _alertView?._mode = _presentationStyle == .popover ? .popover : (_preferredStyle == .alert ? .alert : .sheet)
        _alertView?._reload()
        if _presentationStyle == .popover, let v = _alertView {
            preferredContentSize = v.sizeThatFits(CGSize(width: 304, height: UIScreen.main.bounds.height))
        }
    }

    /// Dismissed by the user without an action (a tap outside an action sheet's popover): that's the cancel
    /// action's handler. Dismissed by the app, no handler runs, as on iOS.
    func _dismissedByUser() {
        guard !_handled, _chosenAction == nil else { return }
        _handled = true
        if let cancel = _actions.first(where: { $0.style == .cancel }) { cancel._handler?(cancel) }
    }

    /// Runs an action: dismisses the controller, then calls the handler.
    func _perform(_ action: UIAlertAction) {
        guard action.isEnabled, _chosenAction == nil, presentingViewController != nil else { return }
        _chosenAction = action
        _dismissPresented(animated: true, byUser: false) { [weak self] in
            guard let self, !self._handled else { return }
            self._handled = true
            action._handler?(action)
        }
    }

    /// The cancel action, for the back gesture, Escape and taps outside an action sheet. Returns whether
    /// there was one.
    @discardableResult func _performCancel() -> Bool {
        guard let cancel = _actions.first(where: { $0.style == .cancel }) else { return false }
        _perform(cancel)
        return true
    }

    private func _returnPressed() {
        let target = preferredAction ?? (_actions.count == 1 ? _actions[0] : nil)
        if let target, target.isEnabled { _perform(target) }
    }

    func _focusFirstField() {
        _ = _textFields.first?.becomeFirstResponder()
    }

    // MARK: @generated stubs begin UIAlertController
    // MARK: @generated stubs end
}

/// An action in an alert: a title, a style and what tapping it does.
@MainActor open class UIAlertAction: NSObject, UIAccessibilityIdentification {
    private let _title: String?
    private let _style: UIAlertAction.Style
    let _handler: ((UIAlertAction) -> Void)?
    weak var _alert: UIAlertController?
    /// The button index of a deprecated UIAlertView or UIActionSheet this action stands for.
    var _buttonIndex = -1

    init(_title: String?, style: UIAlertAction.Style, handler: ((UIAlertAction) -> Void)?) {
        self._title = _title
        self._style = style
        self._handler = handler
        super.init()
    }

    public convenience init(title: String?, style: UIAlertAction.Style, handler: ((UIAlertAction) -> Void)? = nil) {
        self.init(_title: title, style: style, handler: handler)
    }

    open var title: String? { _title }
    open var style: UIAlertAction.Style { _style }
    open var isEnabled = true { didSet { if isEnabled != oldValue { _alert?._alertView?._reload() } } }
    @MainActor open var accessibilityIdentifier: String? { didSet { _alert?._alertView?._reload() } }

    // MARK: @generated stubs begin UIAlertAction
    // MARK: @generated stubs end
}

// MARK: - Views

/// A text field in an alert: its text inset from the rounded border.
final class _AlertTextField: UITextField {
    override func textRect(forBounds bounds: CGRect) -> CGRect {
        super.textRect(forBounds: bounds).insetBy(dx: 6, dy: 0)
    }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
}

/// The colors iOS's alerts use (their blurred material, flattened).
enum _AlertColors {
    static let background = UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 37 / 255, green: 37 / 255, blue: 39 / 255, alpha: 1)
            : UIColor(red: 242 / 255, green: 242 / 255, blue: 242 / 255, alpha: 1)
    })
    static let cancelBackground = UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 44 / 255, green: 44 / 255, blue: 46 / 255, alpha: 1) : .white
    })
    static let highlight = UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.1) : UIColor(white: 0, alpha: 0.1)
    })
}

/// A button for an action: its title in the action's style, a highlight while touched.
final class _AlertActionButton: UIControl {
    let label = UILabel()
    let action: UIAlertAction
    private let base: UIColor?

    init(action: UIAlertAction, font: UIFont, color: UIColor, background: UIColor?) {
        self.action = action
        base = background
        super.init(frame: .zero)
        backgroundColor = background
        label.text = action.title
        label.font = font
        label.textColor = color
        label.textAlignment = .center
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        addSubview(label)
        isEnabled = action.isEnabled
        isAccessibilityElement = true
        accessibilityLabel = action.title
        accessibilityTraits = action.isEnabled ? .button : [.button, .notEnabled]
        accessibilityIdentifier = action.accessibilityIdentifier
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? _AlertColors.highlight.resolvedColor(with: traitCollection).blended(over: base) : base }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 12, dy: 0)
    }
}

extension UIColor {
    /// This (translucent) color over `base`, or itself without one.
    fileprivate func blended(over base: UIColor?) -> UIColor {
        guard let base else { return self }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        base.resolvedColor(with: UITraitCollection.current).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 * a1 + r2 * (1 - a1), green: g1 * a1 + g2 * (1 - a1), blue: b1 * a1 + b2 * (1 - a1), alpha: max(a2, a1))
    }
}

/// The alert's view: the box (or the action sheet's groups), laid out by hand.
final class _AlertView: UIView {
    enum Mode { case alert, sheet, popover }
    weak var _controller: UIAlertController?
    var _mode: Mode = .alert

    private let group = UIView()
    private let cancelGroup = UIView()
    private let headerScroll = UIScrollView()
    private let buttonScroll = UIScrollView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private var fieldViews: [UITextField] = []
    private var buttons: [_AlertActionButton] = []
    private var cancelButton: _AlertActionButton?
    private var separators: [UIView] = []
    /// Two short actions side by side.
    private var sideBySide = false

    static let alertWidth: CGFloat = 270
    static let sheetRowHeight: CGFloat = 57
    static let alertRowHeight: CGFloat = 44

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        group.clipsToBounds = true
        cancelGroup.clipsToBounds = true
        addSubview(group)
        addSubview(cancelGroup)
        group.addSubview(headerScroll)
        group.addSubview(buttonScroll)
        headerScroll.addSubview(titleLabel)
        headerScroll.addSubview(messageLabel)
        for l in [titleLabel, messageLabel] {
            l.numberOfLines = 0
            l.textAlignment = .center
        }
        titleLabel.accessibilityTraits = .header
        headerScroll.showsVerticalScrollIndicator = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Rebuilds the labels, fields and buttons from the controller.
    func _reload() {
        guard let c = _controller else { return }
        let sheet = _mode != .alert
        group.backgroundColor = _mode == .popover ? .clear : _AlertColors.background
        group.layer.cornerRadius = _mode == .popover ? 0 : (sheet ? 13 : 14)
        cancelGroup.backgroundColor = _AlertColors.cancelBackground
        cancelGroup.layer.cornerRadius = 13
        cancelGroup.isHidden = !(_mode == .sheet && c.actions.contains { $0.style == .cancel })

        titleLabel.text = c.title
        titleLabel.isHidden = (c.title ?? "").isEmpty
        messageLabel.text = c.message
        messageLabel.isHidden = (c.message ?? "").isEmpty
        if sheet {
            titleLabel.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize, weight: .semibold)
            messageLabel.font = .preferredFont(forTextStyle: .footnote)
            titleLabel.textColor = .secondaryLabel
            messageLabel.textColor = .secondaryLabel
        } else {
            titleLabel.font = .preferredFont(forTextStyle: .headline)
            messageLabel.font = .preferredFont(forTextStyle: .footnote)
            titleLabel.textColor = .label
            messageLabel.textColor = .label
        }

        for f in fieldViews where !(c.textFields ?? []).contains(where: { $0 === f }) { f.removeFromSuperview() }
        fieldViews = c.textFields ?? []
        for f in fieldViews where f.superview !== headerScroll { headerScroll.addSubview(f) }

        for b in buttons { b.removeFromSuperview() }
        cancelButton?.removeFromSuperview()
        for s in separators { s.removeFromSuperview() }
        buttons = []
        cancelButton = nil
        separators = []
        let bold = c.preferredAction ?? (c.actions.contains { $0.style == .cancel } && c.preferredAction == nil ? c.actions.first { $0.style == .cancel } : nil)
        let body = UIFont.preferredFont(forTextStyle: sheet ? .title3 : .body)
        func make(_ action: UIAlertAction, background: UIColor?) -> _AlertActionButton {
            let font = action === bold ? UIFont.systemFont(ofSize: body.pointSize, weight: .semibold) : body
            let color: UIColor = !action.isEnabled ? .tertiaryLabel : (action.style == .destructive ? .systemRed : (tintColor ?? .systemBlue))
            let button = _AlertActionButton(action: action, font: font, color: color, background: background)
            button.addAction(UIAction { [weak c] _ in c?._perform(action) }, for: .touchUpInside)
            return button
        }
        var ordered = c.actions.filter { $0.style != .cancel }
        let cancel = c.actions.first { $0.style == .cancel }
        if _mode == .sheet, let cancel {
            let b = make(cancel, background: nil)
            cancelGroup.addSubview(b)
            cancelButton = b
        } else if let cancel, _mode != .popover {
            // An alert: cancel on the left of two, else last.
            if ordered.count == 1 { ordered.insert(cancel, at: 0) } else { ordered.append(cancel) }
        }
        for a in ordered {
            let b = make(a, background: nil)
            buttonScroll.addSubview(b)
            buttons.append(b)
        }
        sideBySide = false
        if _mode == .alert, buttons.count == 2 {
            let half = (Self.alertWidth - 0.5) / 2 - 24
            sideBySide = buttons.allSatisfy { $0.label.sizeThatFits(CGSize(width: 1000, height: 44)).width <= half }
        }
        let separatorCount = max(0, buttons.count - (sideBySide ? 1 : 0)) + (sideBySide ? 1 : 0)
        let showsHeader = !titleLabel.isHidden || !messageLabel.isHidden || !fieldViews.isEmpty
        let rowSeparators = sideBySide ? 2 : buttons.count - (showsHeader ? 0 : 1)
        for _ in 0..<max(0, max(separatorCount, rowSeparators)) {
            let s = UIView()
            s.backgroundColor = .separator
            s.isUserInteractionEnabled = false
            buttonScroll.addSubview(s)
            separators.append(s)
        }
        setNeedsLayout()
    }

    // MARK: Layout

    private struct Metrics {
        var width: CGFloat
        var header: CGFloat
        var buttons: CGFloat
        var cancel: CGFloat
    }

    /// The header's height at a width (labels and fields), laying them out at `apply`.
    private func layoutHeader(width: CGFloat, apply: Bool) -> CGFloat {
        let sheet = _mode != .alert
        let side: CGFloat = 16
        let inner = width - 2 * side
        var y: CGFloat = sheet ? 14 : 20
        var any = false
        if !titleLabel.isHidden {
            let h = ceil(titleLabel.sizeThatFits(CGSize(width: inner, height: .greatestFiniteMagnitude)).height)
            if apply { titleLabel.frame = CGRect(x: side, y: y, width: inner, height: h) }
            y += h
            any = true
        }
        if !messageLabel.isHidden {
            if any { y += sheet ? 4 : 3 }
            let h = ceil(messageLabel.sizeThatFits(CGSize(width: inner, height: .greatestFiniteMagnitude)).height)
            if apply { messageLabel.frame = CGRect(x: side, y: y, width: inner, height: h) }
            y += h
            any = true
        }
        for (i, f) in fieldViews.enumerated() {
            y += i == 0 ? (any ? 16 : 0) : 8
            let h = max(30, ceil((f.font?.lineHeight ?? 17) + 12))
            if apply { f.frame = CGRect(x: side, y: y, width: inner, height: h) }
            y += h
            any = true
        }
        guard any else { return 0 }
        return y + (sheet ? 14 : (fieldViews.isEmpty ? 20 : 16))
    }

    private var rowHeight: CGFloat { _mode == .alert ? Self.alertRowHeight : Self.sheetRowHeight }

    private func metrics(width: CGFloat) -> Metrics {
        let header = layoutHeader(width: width, apply: false)
        let rows = sideBySide ? 1 : buttons.count
        let buttonsHeight = CGFloat(rows) * rowHeight + (header > 0 || !sideBySide ? CGFloat(rows) * 0.5 : 0)
        let cancel: CGFloat = cancelButton != nil ? Self.sheetRowHeight + 8 : 0
        return Metrics(width: width, header: header, buttons: rows == 0 ? 0 : buttonsHeight, cancel: cancel)
    }

    /// The width the content takes in a space of `size`.
    private func contentWidth(for size: CGSize) -> CGFloat {
        switch _mode {
        case .alert: return Self.alertWidth
        case .sheet: return min(size.width, 414)
        case .popover: return size.width
        }
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let w = contentWidth(for: size)
        let m = metrics(width: w)
        return CGSize(width: w, height: min(size.height, m.header + m.buttons + m.cancel))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let m = metrics(width: w)
        let available = bounds.height - m.cancel
        // When it doesn't all fit, the header scrolls first; the actions keep at least half.
        var buttonsVisible = m.buttons, headerVisible = m.header
        if m.header + m.buttons > available {
            buttonsVisible = min(m.buttons, max(available - m.header, available / 2))
            headerVisible = max(0, available - buttonsVisible)
        }
        group.frame = CGRect(x: 0, y: 0, width: w, height: headerVisible + buttonsVisible)
        headerScroll.frame = CGRect(x: 0, y: 0, width: w, height: headerVisible)
        headerScroll.contentSize = CGSize(width: w, height: layoutHeader(width: w, apply: true))
        buttonScroll.frame = CGRect(x: 0, y: headerVisible, width: w, height: buttonsVisible)
        buttonScroll.contentSize = CGSize(width: w, height: m.buttons)
        let line: CGFloat = 0.5
        var si = 0
        func separator(_ frame: CGRect) {
            guard si < separators.count else { return }
            separators[si].frame = frame
            si += 1
        }
        if sideBySide {
            let half = (w - line) / 2
            separator(CGRect(x: 0, y: 0, width: w, height: line))
            separator(CGRect(x: half, y: line, width: line, height: rowHeight))
            buttons[0].frame = CGRect(x: 0, y: line, width: half, height: rowHeight)
            buttons[1].frame = CGRect(x: half + line, y: line, width: w - half - line, height: rowHeight)
        } else {
            var y: CGFloat = 0
            for (i, b) in buttons.enumerated() {
                if i > 0 || m.header > 0 {
                    separator(CGRect(x: 0, y: y, width: w, height: line))
                    y += line
                }
                b.frame = CGRect(x: 0, y: y, width: w, height: rowHeight)
                y += rowHeight
            }
        }
        for s in separators[si...] { s.frame = .zero }
        if let cancel = cancelButton {
            cancelGroup.frame = CGRect(x: 0, y: group.frame.maxY + 8, width: w, height: Self.sheetRowHeight)
            cancel.frame = cancelGroup.bounds
        }
    }

    // MARK: Accessibility

    override func accessibilityPerformEscape() -> Bool {
        _controller?._performCancel() ?? false
    }

    /// The element VoiceOver/TalkBack starts at: the title, else the message, else the first action.
    var _firstElement: Any? {
        if !titleLabel.isHidden { return titleLabel }
        if !messageLabel.isHidden { return messageLabel }
        return buttons.first ?? cancelButton
    }
}

// MARK: - Presentation

/// Presents an alert (centred, over a dimmed background, above the keyboard) or an action sheet (from the
/// bottom; a tap outside it is its cancel action).
@MainActor final class _AlertPresentationController: UIPresentationController {
    private var _dimming: _DimmingView?
    private var alert: UIAlertController? { presentedViewController as? UIAlertController }
    private var isSheet: Bool { alert?.preferredStyle == .actionSheet }

    override var _usesCustomAnimator: Bool { false }
    override var _accessibilityFocus: Any? { (alert?.view as? _AlertView)?._firstElement }

    override func _containerDidInstall(_ container: UIView) {
        let dimming = _DimmingView(frame: container.bounds)
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dimming.onTap = { [weak self] in
            guard let self, self.isSheet else { return }
            self.alert?._performCancel()
        }
        container.addSubview(dimming)
        _dimming = dimming
    }

    override func _tearDownContainer() {
        super._tearDownContainer()
        _dimming = nil
    }

    override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView, let view = presentedView else { return .zero }
        let b = container.bounds
        let safe = container.window?.safeAreaInsets ?? .zero
        let keyboard = _KeyboardFrames.height
        if isSheet {
            let available = CGSize(width: b.width - max(safe.left, safe.right) * 2 - 16, height: b.height - safe.top - max(safe.bottom, 8) - 8 - 8)
            let size = view.sizeThatFits(available)
            let bottom = b.maxY - max(safe.bottom, 8) - (safe.bottom > 0 ? 0 : 0)
            return CGRect(x: (b.width - size.width) / 2, y: bottom - size.height, width: size.width, height: size.height).integral
        }
        let top = safe.top + 10, bottom = b.maxY - max(safe.bottom, keyboard) - 10
        let size = view.sizeThatFits(CGSize(width: b.width - 40, height: max(100, bottom - top)))
        return CGRect(x: (b.width - size.width) / 2, y: top + max(0, (bottom - top - size.height) / 2),
                      width: size.width, height: size.height).integral
    }

    override func _layoutContainer(_ container: _PresentationContainerView) {
        _dimming?.frame = container.bounds
        guard let view = presentedView, view.superview === container else { return }
        if let t = _presented._presentation.transition, !t._isFinished, !t._isSizeTransition { return }
        view.frame = frameOfPresentedViewInContainerView
    }

    override func _handleBackGesture() {
        // Android's back is the cancel action; an alert without one stays, as iOS's can't be dismissed.
        alert?._performCancel()
    }

    override func _transitionDuration(presenting: Bool) -> TimeInterval {
        isSheet ? (presenting ? 0.4 : 0.3) : (presenting ? 0.3 : 0.2)
    }

    override var _transitionOptions: UIView.AnimationOptions { [.curveEaseOut] }

    override func _transitionWillAnimate(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = _container, let view = presentedView, presenting else { return }
        container.addSubview(view)
        UIView.performWithoutAnimation {
            view.frame = frameOfPresentedViewInContainerView
            view.layoutIfNeeded()
            _dimming?.alpha = 0
            if isSheet {
                view.frame.origin.y = container.bounds.maxY
            } else {
                view.alpha = 0
                view.transform = CGAffineTransform(scaleX: 1.15, y: 1.15)
            }
        }
        alert?._focusFirstField()
    }

    override func _transitionAnimations(presenting: Bool, context: any UIViewControllerContextTransitioning) {
        guard let container = _container, let view = presentedView else { return }
        _dimming?.alpha = presenting ? 0.2 : 0
        if isSheet {
            view.frame.origin.y = presenting ? frameOfPresentedViewInContainerView.minY : container.bounds.maxY
        } else if presenting {
            view.alpha = 1
            view.transform = .identity
        } else {
            view.alpha = 0
        }
    }

    override func _transitionDidEnd(presenting: Bool, completed: Bool) {
        UIView.performWithoutAnimation {
            presentedView?.transform = .identity
            if presenting == completed { presentedView?.alpha = 1 }
        }
    }

    override func dismissalTransitionWillBegin() {
        super.dismissalTransitionWillBegin()
        // The keyboard goes with the alert.
        for f in alert?.textFields ?? [] where f.isFirstResponder { _ = f.resignFirstResponder() }
    }
}
