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

// The deprecated UIAlertView and UIActionSheet, shown through UIAlertController (as iOS 8 and later do):
// the buttons become actions in index order, and the delegate hears the click and the dismissal once the
// controller has gone. A shown alert view or action sheet keeps itself alive until it's dismissed.

/// The topmost controller of a window (the key window by default), to present an alert from.
@MainActor func _topPresentingController(in window: UIWindow? = nil) -> UIViewController? {
    let app = UIApplication._shared
    var vc = (window ?? app?.keyWindow ?? app?._windows.first { !$0.isHidden })?.rootViewController
    while let shown = vc?._presentation.presented { vc = shown }
    return vc
}

/// A deprecated alert, shown as a `UIAlertController` of style `.alert`.
@preconcurrency @MainActor open class UIAlertView: UIView {
    private var _title = ""
    private var _buttons: [String] = []
    private var _alert: UIAlertController?
    /// Weak, as on iOS; it's a `UIAlertViewDelegate`.
    open weak var delegate: AnyObject?
    open var message: String? { didSet { _alert?.message = message } }
    open var title: String {
        get { _title }
        set { _title = newValue; _alert?.title = newValue }
    }
    open var cancelButtonIndex = -1
    open var alertViewStyle: UIAlertViewStyle = .default

    public override init(frame: CGRect) { super.init(frame: frame) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(title: String?, message: String?, delegate: Any?, cancelButtonTitle: String?) {
        self.init(frame: .zero)
        _title = title ?? ""
        self.message = message
        self.delegate = delegate.map { $0 as AnyObject }
        if let cancelButtonTitle { cancelButtonIndex = addButton(withTitle: cancelButtonTitle) }
    }

    @preconcurrency @MainActor public convenience init(title: String, message: String, delegate: (any UIAlertViewDelegate)?, cancelButtonTitle: String?,
                                       otherButtonTitles firstButtonTitle: String, _ moreButtonTitles: String...) {
        self.init(title: title, message: message, delegate: delegate as Any?, cancelButtonTitle: cancelButtonTitle)
        addButton(withTitle: firstButtonTitle)
        for t in moreButtonTitles { addButton(withTitle: t) }
    }

    private var _delegate: (any UIAlertViewDelegate)? { delegate as? any UIAlertViewDelegate }

    @discardableResult open func addButton(withTitle title: String?) -> Int {
        _buttons.append(title ?? "")
        return _buttons.count - 1
    }

    open var numberOfButtons: Int { _buttons.count }
    @discardableResult open func buttonTitle(at buttonIndex: Int) -> String? {
        _buttons.indices.contains(buttonIndex) ? _buttons[buttonIndex] : nil
    }
    open var firstOtherButtonIndex: Int { _buttons.indices.first { $0 != cancelButtonIndex } ?? -1 }
    open var isVisible: Bool { _alert?.presentingViewController != nil }

    /// The text fields `alertViewStyle` asks for (nil for the default style or an index past them).
    @discardableResult open func textField(at textFieldIndex: Int) -> UITextField? {
        let fields = _controller().textFields ?? []
        return fields.indices.contains(textFieldIndex) ? fields[textFieldIndex] : nil
    }

    /// The controller that shows the alert, made with the text fields the style asks for.
    private func _controller() -> UIAlertController {
        if let _alert { return _alert }
        let c = UIAlertController(title: _title.isEmpty ? nil : _title, message: message, preferredStyle: .alert)
        switch alertViewStyle {
        case .plainTextInput: c.addTextField()
        case .secureTextInput: c.addTextField { $0.isSecureTextEntry = true }
        case .loginAndPasswordInput:
            c.addTextField { $0.placeholder = "Login" }
            c.addTextField { $0.placeholder = "Password"; $0.isSecureTextEntry = true }
        default: break
        }
        for f in c.textFields ?? [] {
            f.addAction(UIAction { [weak self] _ in self?._updateFirstOtherButton() }, for: .editingChanged)
        }
        _alert = c
        return c
    }

    /// `alertViewShouldEnableFirstOtherButton(_:)`, when the delegate answers it.
    private func _updateFirstOtherButton() {
        guard let c = _alert, let d = _delegate, let i = c.actions.firstIndex(where: { $0._buttonIndex == firstOtherButtonIndex }) else { return }
        if let enabled = _OptionalRequirement.probe({ d.alertViewShouldEnableFirstOtherButton(self) }) { c.actions[i].isEnabled = enabled }
    }

    open func show() {
        let c = _controller()
        guard !isVisible else { return }
        guard let presenter = _topPresentingController() else {
            Platforms.current?.log(.warning, "UIKit: UIAlertView.show() needs a window with a root view controller")
            return
        }
        c.title = _title.isEmpty ? nil : _title
        c.message = message
        if c.actions.isEmpty {
            for (i, t) in _buttons.enumerated() {
                // The handler keeps this alert view alive while it shows, as iOS does.
                let action = UIAlertAction(title: t, style: i == cancelButtonIndex ? .cancel : .default) { _ in self._clicked(i) }
                action._buttonIndex = i
                c.addAction(action)
            }
        }
        _updateFirstOtherButton()
        _delegate?.willPresent(self)
        presenter.present(c, animated: true) { [weak self] in
            guard let self else { return }
            self._delegate?.didPresent(self)
        }
    }

    /// A button was tapped (the alert has gone): the delegate hears the click and the dismissal.
    private func _clicked(_ index: Int) {
        let d = _delegate
        d?.alertView(self, clickedButtonAt: index)
        d?.alertView(self, willDismissWithButtonIndex: index)
        d?.alertView(self, didDismissWithButtonIndex: index)
        _alert = nil
    }

    open func dismiss(withClickedButtonIndex buttonIndex: Int, animated: Bool) {
        guard let c = _alert, c.presentingViewController != nil else { return }
        let d = _delegate
        d?.alertView(self, willDismissWithButtonIndex: buttonIndex)
        c.dismiss(animated: animated) {
            d?.alertView(self, didDismissWithButtonIndex: buttonIndex)
            self._alert = nil
        }
    }

    // MARK: @generated stubs begin UIAlertView
    // MARK: @generated stubs end
}

/// A deprecated action sheet, shown as a `UIAlertController` of style `.actionSheet` (a popover from its
/// source in regular widths).
@preconcurrency @MainActor open class UIActionSheet: UIView {
    private var _title = ""
    private var _buttons: [String] = []
    private var _alert: UIAlertController?
    open weak var delegate: (any UIActionSheetDelegate)?
    open var title: String {
        get { _title }
        set { _title = newValue; _alert?.title = newValue.isEmpty ? nil : newValue }
    }
    open var cancelButtonIndex = -1
    open var destructiveButtonIndex = -1
    open var actionSheetStyle: UIActionSheetStyle = .automatic

    public override init(frame: CGRect) { super.init(frame: frame) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public init(title: String?, delegate: (any UIActionSheetDelegate)?, cancelButtonTitle: String?, destructiveButtonTitle: String?) {
        super.init(frame: .zero)
        _setUp(title: title, delegate: delegate, cancel: cancelButtonTitle, destructive: destructiveButtonTitle, others: [])
    }

    @preconcurrency @MainActor public convenience init(title: String?, delegate: (any UIActionSheetDelegate)?, cancelButtonTitle: String?,
                                       destructiveButtonTitle: String?, otherButtonTitles firstButtonTitle: String, _ moreButtonTitles: String...) {
        self.init(frame: .zero)
        _setUp(title: title, delegate: delegate, cancel: cancelButtonTitle, destructive: destructiveButtonTitle,
               others: [firstButtonTitle] + moreButtonTitles)
    }

    /// The destructive button first, then the others, then cancel, as iOS numbers them.
    private func _setUp(title: String?, delegate: (any UIActionSheetDelegate)?, cancel: String?, destructive: String?, others: [String]) {
        _title = title ?? ""
        self.delegate = delegate
        if let destructive { destructiveButtonIndex = addButton(withTitle: destructive) }
        for t in others { addButton(withTitle: t) }
        if let cancel { cancelButtonIndex = addButton(withTitle: cancel) }
    }

    @discardableResult open func addButton(withTitle title: String?) -> Int {
        _buttons.append(title ?? "")
        return _buttons.count - 1
    }

    open var numberOfButtons: Int { _buttons.count }
    @discardableResult open func buttonTitle(at buttonIndex: Int) -> String? {
        _buttons.indices.contains(buttonIndex) ? _buttons[buttonIndex] : nil
    }
    open var firstOtherButtonIndex: Int {
        _buttons.indices.first { $0 != cancelButtonIndex && $0 != destructiveButtonIndex } ?? -1
    }
    open var isVisible: Bool { _alert?.presentingViewController != nil }

    open func show(in view: UIView) { _show(window: view.window) { $0.sourceView = view; $0.sourceRect = view.bounds } }
    open func show(from view: UITabBar) { show(in: view) }
    open func show(from view: UIToolbar) { show(in: view) }
    open func show(from item: UIBarButtonItem, animated: Bool) { _show(window: nil, animated: animated) { $0.barButtonItem = item } }
    open func show(from rect: CGRect, in view: UIView, animated: Bool) {
        _show(window: view.window, animated: animated) { $0.sourceView = view; $0.sourceRect = rect }
    }

    private func _show(window: UIWindow?, animated: Bool = true, source: (UIPopoverPresentationController) -> Void) {
        guard !isVisible else { return }
        guard let presenter = _topPresentingController(in: window) else {
            Platforms.current?.log(.warning, "UIKit: UIActionSheet needs a window with a root view controller to show in")
            return
        }
        let c = UIAlertController(title: _title.isEmpty ? nil : _title, message: nil, preferredStyle: .actionSheet)
        for (i, t) in _buttons.enumerated() {
            let style: UIAlertAction.Style = i == cancelButtonIndex ? .cancel : (i == destructiveButtonIndex ? .destructive : .default)
            // The handler keeps this action sheet alive while it shows, as iOS does.
            let action = UIAlertAction(title: t, style: style) { _ in self._clicked(i) }
            action._buttonIndex = i
            c.addAction(action)
        }
        if let popover = c.popoverPresentationController { source(popover) }
        _alert = c
        delegate?.willPresent(self)
        presenter.present(c, animated: animated) { [weak self] in
            guard let self else { return }
            self.delegate?.didPresent(self)
        }
    }

    private func _clicked(_ index: Int) {
        let d = delegate
        d?.actionSheet(self, clickedButtonAt: index)
        d?.actionSheet(self, willDismissWithButtonIndex: index)
        d?.actionSheet(self, didDismissWithButtonIndex: index)
        _alert = nil
    }

    open func dismiss(withClickedButtonIndex buttonIndex: Int, animated: Bool) {
        guard let c = _alert, c.presentingViewController != nil else { return }
        let d = delegate
        d?.actionSheet(self, willDismissWithButtonIndex: buttonIndex)
        c.dismiss(animated: animated) {
            d?.actionSheet(self, didDismissWithButtonIndex: buttonIndex)
            self._alert = nil
        }
    }

    // MARK: @generated stubs begin UIActionSheet
    // MARK: @generated stubs end
}
