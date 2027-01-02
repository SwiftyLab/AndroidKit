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

// Custom input views, as on iOS: a first responder whose `inputView` (or `inputViewController`) is set gets
// that view at the bottom of the screen instead of the system keyboard, and one with an `inputAccessoryView`
// (or `inputAccessoryViewController`) gets it on top of the keyboard, or at the bottom of the screen while the
// keyboard is hidden. They live in their own window above the app's, like iOS's keyboard window, and the
// keyboard notifications, `keyboardLayoutGuide` and everything else that follows the keyboard see the
// keyboard's frame with them included. Android's back gesture hides a custom input view (the responder stays
// first responder, and a tap on it brings the view back), as it hides the system keyboard.

/// A view with the keyboard's background, for input and accessory views.
@preconcurrency @MainActor open class UIInputView: UIView {
    private var _style: UIInputView.Style = .default

    public init(frame: CGRect, inputViewStyle: UIInputView.Style) {
        _style = inputViewStyle
        super.init(frame: frame)
        _applyStyle()
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _applyStyle()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _applyStyle()
    }

    open var inputViewStyle: UIInputView.Style { _style }

    /// When on, the view's height comes from its constraints rather than its frame.
    open var allowsSelfSizing = false

    /// The keyboard's background: light gray, or dark gray in dark mode.
    static var keyboardBackground: UIColor { UIColor._system((209, 212, 217, 1), (43, 43, 45, 1)) }

    private func _applyStyle() {
        _withoutAppearanceTracking { backgroundColor = _style == .keyboard ? Self.keyboardBackground : .clear }
    }

    // MARK: @generated stubs begin UIInputView
    // MARK: @generated stubs end
}

/// A view controller that provides a custom input view, through a responder's `inputViewController`. On iOS
/// it's also the base of keyboard extensions, which Android doesn't load: here it works inside the app, its
/// `textDocumentProxy` editing the first responder. There's one input mode (the app's own), so it never needs
/// an input mode switch key and `advanceToNextInputMode()` does nothing.
@preconcurrency @MainActor open class UIInputViewController: UIViewController, UITextInputDelegate {
    private lazy var _proxy = _TextDocumentProxy(controller: self)

    open override func loadView() {
        let view = UIInputView(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 260), inputViewStyle: .keyboard)
        self.view = view
    }

    /// Edits the first responder's text.
    open var textDocumentProxy: any UITextDocumentProxy { _proxy }

    /// The language the input view types in; stored, as only a keyboard extension's is shown by the system.
    open var primaryLanguage: String?
    open var hasDictationKey = false
    /// False: this isn't a keyboard extension, so it has no extension's "full access".
    open var hasFullAccess: Bool { false }
    /// False: there's no other input mode to switch to from here.
    open var needsInputModeSwitchKey: Bool { false }

    /// Ends editing, which hides the input view.
    open func dismissKeyboard() {
        _ = (UIResponder._firstResponder as? UIView)?._resignEditing(force: false) ?? UIResponder._firstResponder?.resignFirstResponder()
    }

    /// Does nothing: the app's input view is the only input mode it can switch to.
    open func advanceToNextInputMode() {}
    open func handleInputModeList(from view: UIView, with event: UIEvent) {}

    /// Calls back with an empty lexicon: Android doesn't share the user's text replacements or contacts this way.
    open func requestSupplementaryLexicon(completion completionHandler: @escaping (UILexicon) -> Void) {
        DispatchQueue.main.async { completionHandler(UILexicon(entries: [])) }
    }

    // UITextInputDelegate: told when the proxy edits the document. Subclasses override.
    open func selectionWillChange(_ textInput: (any UITextInput)?) {}
    open func selectionDidChange(_ textInput: (any UITextInput)?) {}
    open func textWillChange(_ textInput: (any UITextInput)?) {}
    open func textDidChange(_ textInput: (any UITextInput)?) {}
    open func conversationContext(_ context: UIConversationContext?, didChange textInput: (any UITextInput)?) {}

    // MARK: @generated stubs begin UIInputViewController
    // MARK: @generated stubs end
}

/// The document an input view controller edits: the first responder, through UITextInput (or UIKeyInput).
final class _TextDocumentProxy: NSObject, UITextDocumentProxy {
    private weak var controller: UIInputViewController?
    private let identifier = UUID()

    init(controller: UIInputViewController) {
        self.controller = controller
        super.init()
    }

    private var keyInput: (any UIKeyInput)? { UIResponder._firstResponder as? any UIKeyInput }
    private var textInput: (any UITextInput)? { UIResponder._firstResponder as? any UITextInput }

    private func editing(_ body: () -> Void) {
        let input = textInput
        controller?.textWillChange(input)
        body()
        controller?.textDidChange(input)
    }

    var hasText: Bool { keyInput?.hasText ?? false }
    func insertText(_ text: String) { editing { keyInput?.insertText(text) } }
    func deleteBackward() { editing { keyInput?.deleteBackward() } }

    var documentContextBeforeInput: String? {
        guard let t = textInput, let sel = t.selectedTextRange,
              let r = t.textRange(from: t.beginningOfDocument, to: sel.start) else { return nil }
        return t.text(in: r)
    }

    var documentContextAfterInput: String? {
        guard let t = textInput, let sel = t.selectedTextRange,
              let r = t.textRange(from: sel.end, to: t.endOfDocument) else { return nil }
        return t.text(in: r)
    }

    var selectedText: String? {
        guard let t = textInput, let sel = t.selectedTextRange, !sel.isEmpty else { return nil }
        return t.text(in: sel)
    }

    var documentInputMode: UITextInputMode? { _InputModes.current }
    var documentIdentifier: UUID { identifier }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        guard let t = textInput, let sel = t.selectedTextRange else { return }
        let from = offset < 0 ? sel.start : sel.end
        guard let p = t.position(from: from, offset: offset) else { return }
        controller?.selectionWillChange(t)
        t.selectedTextRange = t.textRange(from: p, to: p)
        controller?.selectionDidChange(t)
    }

    func setMarkedText(_ markedText: String, selectedRange: NSRange) {
        editing { textInput?.setMarkedText(markedText, selectedRange: selectedRange) }
    }

    func unmarkText() { textInput?.unmarkText() }
}

// MARK: - Showing input views

/// The window input and accessory views show in, above the app's windows.
final class _InputViewsWindow: UIWindow {
    override var canBecomeKey: Bool { false }
}

/// Shows the first responder's input and accessory views, and works out the keyboard's height with them.
@MainActor final class _InputViews {
    static let shared = _InputViews()

    /// The system keyboard's height, as the platform last reported it.
    private(set) var systemHeight: CGFloat = 0
    /// Set when the back gesture hid a custom input view; cleared when the responder asks for it again.
    var hiddenByUser = false
    private var window: _InputViewsWindow?
    private var shownInput: UIView?
    private var shownAccessory: UIView?
    private weak var inputController: UIInputViewController?
    private var inputHeight: CGFloat = 0
    private var accessoryHeight: CGFloat = 0
    private var lastFrame: CGRect = .zero

    /// The custom input view a responder asks for, if any.
    static func inputView(of responder: UIResponder?) -> UIView? {
        guard let responder else { return nil }
        if let controller = responder.inputViewController { return controller.view }
        return responder.inputView
    }

    static func accessoryView(of responder: UIResponder?) -> UIView? {
        guard let responder else { return nil }
        if let controller = responder.inputAccessoryViewController { return controller.view }
        return responder.inputAccessoryView
    }

    /// Whether the responder replaces the system keyboard with its own input view.
    static func replacesKeyboard(_ responder: UIResponder?) -> Bool {
        guard let responder else { return false }
        return responder.inputViewController != nil || responder.inputView != nil
    }

    /// Whether the responder shows anything at the bottom of the screen (a keyboard or its own views).
    static func wantsViews(_ responder: UIResponder?) -> Bool {
        replacesKeyboard(responder) || accessoryView(of: responder) != nil
    }

    var showsCustomInput: Bool { shownInput != nil && !hiddenByUser }

    /// The first responder changed or reloaded its input views: shows its views (or none when `visible` is false).
    func update(visible: Bool) {
        let responder = visible ? UIResponder._firstResponder : nil
        let input = Self.inputView(of: responder)
        let accessory = Self.accessoryView(of: responder)
        let controller = responder?.inputViewController
        if input !== shownInput {
            if let old = inputController, old !== controller { old.beginAppearanceTransition(false, animated: true) }
            shownInput?.removeFromSuperview()
            if let old = inputController, old !== controller { old.endAppearanceTransition() }
            shownInput = input
            if let controller, controller !== inputController { controller.beginAppearanceTransition(true, animated: true) }
            if let input { container.addSubview(input) }
            if let controller, controller !== inputController { controller.endAppearanceTransition() }
            inputController = controller
        }
        if accessory !== shownAccessory {
            shownAccessory?.removeFromSuperview()
            shownAccessory = accessory
            if let accessory { container.addSubview(accessory) }
        }
        _KeyboardFrames.refresh()
    }

    private var container: UIView {
        if let window { return window }
        let w = _InputViewsWindow(frame: CGRect(x: 0, y: UIScreen.main.bounds.maxY, width: UIScreen.main.bounds.width, height: 0))
        w.windowLevel = UIWindow.Level(rawValue: 10_000_000)
        w.backgroundColor = .clear
        w.clipsToBounds = true
        window = w
        return w
    }

    /// The back gesture: hides a shown custom input view. Returns whether it did.
    func handleBack() -> Bool {
        guard showsCustomInput else { return false }
        hiddenByUser = true
        _KeyboardFrames.refresh()
        return true
    }

    /// The keyboard's height with the input and accessory views, laying them out for a screen. `system` is the
    /// system keyboard's height.
    func keyboardHeight(system: CGFloat, screen: CGRect) -> CGFloat {
        systemHeight = system
        let width = screen.width
        let safeBottom = UIScreen.main._safeAreaInsets.bottom
        let custom = showsCustomInput
        inputHeight = custom ? Self.measure(shownInput!, width: width, default: 216) : 0
        accessoryHeight = shownAccessory.map { Self.measure($0, width: width, default: 44) } ?? 0
        let keyboard = custom ? inputHeight + safeBottom : system
        let pad = keyboard == 0 && accessoryHeight > 0 ? safeBottom : 0
        let total = keyboard + accessoryHeight + pad
        guard total > 0 || window != nil else { return total }
        layout(screen: screen, total: total, keyboard: keyboard, custom: custom)
        return total
    }

    private func layout(screen: CGRect, total: CGFloat, keyboard: CGFloat, custom: Bool) {
        guard let window = container as? _InputViewsWindow else { return }
        let frame = CGRect(x: screen.minX, y: screen.maxY - total, width: screen.width, height: total)
        // The keyboard's background behind a custom input view, under the home indicator too.
        window.backgroundColor = custom ? (shownInput?.backgroundColor == nil ? UIInputView.keyboardBackground : .clear) : .clear
        if let accessory = shownAccessory {
            accessory.frame = CGRect(x: 0, y: 0, width: screen.width, height: accessoryHeight)
        }
        if let input = shownInput {
            input.isHidden = !custom
            input.frame = CGRect(x: 0, y: accessoryHeight, width: screen.width, height: inputHeight)
        }
        let hidden = total == 0
        if frame != lastFrame {
            let wasHidden = window.isHidden || lastFrame.height == 0
            lastFrame = frame
            if wasHidden, !hidden {
                window.frame = frame.offsetBy(dx: 0, dy: total)
                window.isHidden = false
                UIView.animate(withDuration: _KeyboardFrames.animationDuration, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                    window.frame = frame
                }
            } else if hidden {
                window.isHidden = true
                window.frame = frame
            } else {
                window.frame = frame
            }
        }
        window.layoutIfNeeded()
    }

    /// A view's height: its frame's, else what its constraints or intrinsic size ask for at the width.
    static func measure(_ view: UIView, width: CGFloat, default fallback: CGFloat) -> CGFloat {
        let selfSizing = (view as? UIInputView)?.allowsSelfSizing ?? false
        if view.frame.height > 0, !selfSizing { return view.frame.height }
        let fitted = view.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required,
                                                  verticalFittingPriority: .fittingSizeLevel).height
        if fitted > 0 { return fitted }
        let intrinsic = view.intrinsicContentSize.height
        return intrinsic > 0 ? intrinsic : fallback
    }
}

/// Android's back gesture, for what text services put on screen: a custom input view hides, then the find bar
/// closes.
@MainActor enum _TextServicesBack {
    static func handle() -> Bool {
        if _InputViews.shared.handleBack() { return true }
        return _FindNavigator.handleBack()
    }
}
