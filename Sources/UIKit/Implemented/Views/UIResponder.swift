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

@preconcurrency @MainActor open class UIResponder: NSObject, UIActivityItemsConfigurationProviding, UIResponderStandardEditActions, UIPasteConfigurationSupporting, UIUserActivityRestoring {
    public override init() { super.init() }

    /// Required, as on iOS (UIResponder adopts NSCoding there). Android has no archives to decode; UIKit
    /// uses it to make the app and scene delegates, which inherit it: `Self(coder: NSCoder())`.
    public required init?(coder: NSCoder) { super.init() }

    /// The next responder: a view's view controller or superview, a controller's view's superview,
    /// the window's scene or application. Subclasses override it, as on iOS.
    open var next: UIResponder? { nil }

    /// Hears of changes to key paths this responder observes with `addObserver(_:forKeyPath:options:context:)`
    /// (see `KeyValueObserving`). Override it, as on iOS, where it's NSObject's. Does nothing by default.
    nonisolated open func observeValue(
        forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {}

    // MARK: First responder

    nonisolated(unsafe) static weak var _firstResponder: UIResponder?

    open var canBecomeFirstResponder: Bool { false }
    open var canResignFirstResponder: Bool { true }
    open var isFirstResponder: Bool { UIResponder._firstResponder === self }

    /// A responder adopting UIKeyInput shows the soft keyboard while it's first responder, and asking it
    /// again shows the keyboard again if the user hid it.
    @discardableResult
    open func becomeFirstResponder() -> Bool {
        let session = _TextInputSession.shared
        if isFirstResponder {
            session.reshowKeyboard()
            return true
        }
        guard canBecomeFirstResponder else { return false }
        if let current = UIResponder._firstResponder {
            session.isSwitchingResponders = true
            let resigned = current.resignFirstResponder()
            session.isSwitchingResponders = false
            guard resigned else { return false }
        }
        UIResponder._firstResponder = self
        session.firstResponderDidChange()
        return true
    }

    @discardableResult
    open func resignFirstResponder() -> Bool {
        guard canResignFirstResponder else { return false }
        if isFirstResponder {
            UIResponder._firstResponder = nil
            _TextInputSession.shared.firstResponderDidChange()
        }
        return true
    }

    open func reloadInputViews() {
        if isFirstResponder { _TextInputSession.shared.reloadInputViews() }
    }

    // MARK: Touches: unhandled ones travel up the chain

    open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { next?.touchesBegan(touches, with: event) }
    open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { next?.touchesMoved(touches, with: event) }
    open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { next?.touchesEnded(touches, with: event) }
    open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { next?.touchesCancelled(touches, with: event) }

    // Presses (keys) likewise; one that no responder handles may type text (see _KeyRouter).
    open func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let next { next.pressesBegan(presses, with: event) } else { _KeyRouter.pressReachedEnd = true }
    }
    open func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let next { next.pressesEnded(presses, with: event) } else { _KeyRouter.pressReachedEnd = true }
    }
    open func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let next { next.pressesChanged(presses, with: event) } else { _KeyRouter.pressReachedEnd = true }
    }
    open func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let next { next.pressesCancelled(presses, with: event) } else { _KeyRouter.pressReachedEnd = true }
    }

    // MARK: Actions

    open func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // The standard edit actions below do nothing unless overridden, so a responder offers them only by
        // overriding this too.
        if _StandardEditAction.isStandard(action) { return false }
        // Live Text camera input is unsupported on Android.
        if action == Selector("captureTextFromCamera:") { return false }
        return (self as? SelectorPerforming) != nil
    }

    // The standard edit actions (UIResponderStandardEditActions) the edit menu and keyboard shortcuts send,
    // as overridable members. They do nothing here; text fields and text views implement them, and other
    // responders override them along with `canPerformAction(_:withSender:)` (see Interaction/EditActions.swift).
    open func cut(_ sender: Any?) {}
    open func copy(_ sender: Any?) {}
    open func paste(_ sender: Any?) {}
    open func select(_ sender: Any?) {}
    open func selectAll(_ sender: Any?) {}
    open func delete(_ sender: Any?) {}
    // Formatting actions, which text fields and text views with `allowsEditingTextAttributes` implement.
    open func toggleBoldface(_ sender: Any?) {}
    open func toggleItalics(_ sender: Any?) {}
    open func toggleUnderline(_ sender: Any?) {}
    open func increaseSize(_ sender: Any?) {}
    open func decreaseSize(_ sender: Any?) {}
    open func alignLeft(_ sender: Any?) {}
    open func alignCenter(_ sender: Any?) {}
    open func alignRight(_ sender: Any?) {}
    open func alignJustified(_ sender: Any?) {}
    open func updateTextAttributes(conversionHandler: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {}

    /// Whether the edit-gesture shortcuts (three-finger undo on iOS) apply; Android has none, so it's only read.
    open var editingInteractionConfiguration: UIEditingInteractionConfiguration { .default }
    /// Keyboard shortcuts this responder offers (see `_KeyCommandRouter`).
    open var keyCommands: [UIKeyCommand]? { nil }
    /// Lets a responder update a command (its title, state or attributes) before it's shown or performed.
    open func validate(_ command: UICommand) {}
    /// Adds to or changes the main menu, whose commands hardware keyboard shortcuts perform (Interaction/MenuSystem.swift).
    open func buildMenu(with builder: any UIMenuBuilder) {}
    /// The elements of a focus-based deferred menu element (`UIDeferredMenuElement.usingFocus`).
    @discardableResult open func provider(for deferredElement: UIDeferredMenuElement) -> UIDeferredMenuElement.Provider? { nil }

    open func target(forAction action: Selector, withSender sender: Any?) -> Any? {
        var r: UIResponder? = self
        while let current = r {
            if current.canPerformAction(action, withSender: sender) { return current }
            r = current.next
        }
        return nil
    }

    open var undoManager: UndoManager? { next?.undoManager }
    open var inputView: UIView? { nil }
    // Input views and modes (Text/InputViews.swift, Text/TextInputModes.swift).
    open var inputAccessoryView: UIView? { nil }
    open var inputViewController: UIInputViewController? { nil }
    open var inputAccessoryViewController: UIInputViewController? { nil }
    private var _inputAssistantItem: UITextInputAssistantItem?
    open var inputAssistantItem: UITextInputAssistantItem {
        if let item = _inputAssistantItem { return item }
        let item = UITextInputAssistantItem()
        _inputAssistantItem = item
        return item
    }
    /// The keyboard's current input mode for a text responder; nil for others.
    open var textInputMode: UITextInputMode? { self is any UIKeyInput ? _InputModes.current : nil }
    /// Input modes aren't remembered per identifier on Android, so this is nil unless overridden.
    open var textInputContextIdentifier: String? { nil }
    open class func clearTextInputContextIdentifier(_ identifier: String) {}

    // MARK: Accessibility
    // UIKit's informal accessibility protocol, which iOS adds to NSObject. Values set here live in
    // `_axStorage`; the defaults (a label's text, a button's traits, a view's frame) and the tree TalkBack
    // reads are in Implemented/App/Accessibility.swift. A `…Block` property, when set, answers for its property.

    var _axStorage: _AccessibilityStorage?

    open var isAccessibilityElement: Bool { get { _ax("isElement") ?? _axDefaultIsElement } set { _axSet("isElement", newValue) } }
    open var isAccessibilityElementBlock: AXBoolReturnBlock? { get { _ax("isElementBlock") } set { _axSet("isElementBlock", newValue) } }
    open var accessibilityLabel: String? { get { _ax("label") ?? _axDefaultLabel } set { _axSet("label", newValue) } }
    open var accessibilityLabelBlock: AXStringReturnBlock? { get { _ax("labelBlock") } set { _axSet("labelBlock", newValue) } }
    open var accessibilityAttributedLabel: NSAttributedString? { get { _axAttributed("attributedLabel", accessibilityLabel) } set { _axSet("attributedLabel", newValue); accessibilityLabel = newValue?.string } }
    open var accessibilityAttributedLabelBlock: AXAttributedStringReturnBlock? { get { _ax("attributedLabelBlock") } set { _axSet("attributedLabelBlock", newValue) } }
    open var accessibilityHint: String? { get { _ax("hint") } set { _axSet("hint", newValue) } }
    open var accessibilityHintBlock: AXStringReturnBlock? { get { _ax("hintBlock") } set { _axSet("hintBlock", newValue) } }
    open var accessibilityAttributedHint: NSAttributedString? { get { _axAttributed("attributedHint", accessibilityHint) } set { _axSet("attributedHint", newValue); accessibilityHint = newValue?.string } }
    open var accessibilityAttributedHintBlock: AXAttributedStringReturnBlock? { get { _ax("attributedHintBlock") } set { _axSet("attributedHintBlock", newValue) } }
    open var accessibilityValue: String? { get { _ax("value") ?? _axDefaultValue } set { _axSet("value", newValue) } }
    open var accessibilityValueBlock: AXStringReturnBlock? { get { _ax("valueBlock") } set { _axSet("valueBlock", newValue) } }
    open var accessibilityAttributedValue: NSAttributedString? { get { _axAttributed("attributedValue", accessibilityValue) } set { _axSet("attributedValue", newValue); accessibilityValue = newValue?.string } }
    open var accessibilityAttributedValueBlock: AXAttributedStringReturnBlock? { get { _ax("attributedValueBlock") } set { _axSet("attributedValueBlock", newValue) } }
    open var accessibilityTraits: UIAccessibilityTraits { get { _ax("traits") ?? _axDefaultTraits } set { _axSet("traits", newValue) } }
    open var accessibilityTraitsBlock: AXTraitsReturnBlock? { get { _ax("traitsBlock") } set { _axSet("traitsBlock", newValue) } }
    open var accessibilityFrame: CGRect { get { _ax("frame") ?? _axDefaultFrame } set { _axSet("frame", newValue) } }
    open var accessibilityFrameBlock: AXRectReturnBlock? { get { _ax("frameBlock") } set { _axSet("frameBlock", newValue) } }
    open var accessibilityPath: UIBezierPath? { get { _ax("path") } set { _axSet("path", newValue) } }
    open var accessibilityPathBlock: AXPathReturnBlock? { get { _ax("pathBlock") } set { _axSet("pathBlock", newValue) } }
    open var accessibilityActivationPoint: CGPoint { get { _ax("activationPoint") ?? CGPoint(x: accessibilityFrame.midX, y: accessibilityFrame.midY) } set { _axSet("activationPoint", newValue) } }
    open var accessibilityActivationPointBlock: AXPointReturnBlock? { get { _ax("activationPointBlock") } set { _axSet("activationPointBlock", newValue) } }
    open var accessibilityLanguage: String? { get { _ax("language") } set { _axSet("language", newValue) } }
    open var accessibilityLanguageBlock: AXStringReturnBlock? { get { _ax("languageBlock") } set { _axSet("languageBlock", newValue) } }
    open var accessibilityElementsHidden: Bool { get { _ax("elementsHidden") ?? false } set { _axSet("elementsHidden", newValue) } }
    open var accessibilityElementsHiddenBlock: AXBoolReturnBlock? { get { _ax("elementsHiddenBlock") } set { _axSet("elementsHiddenBlock", newValue) } }
    open var accessibilityViewIsModal: Bool { get { _ax("viewIsModal") ?? false } set { _axSet("viewIsModal", newValue) } }
    open var accessibilityViewIsModalBlock: AXBoolReturnBlock? { get { _ax("viewIsModalBlock") } set { _axSet("viewIsModalBlock", newValue) } }
    open var shouldGroupAccessibilityChildren: Bool { get { _ax("shouldGroupChildren") ?? false } set { _axSet("shouldGroupChildren", newValue) } }
    open var accessibilityShouldGroupAccessibilityChildrenBlock: AXBoolReturnBlock? { get { _ax("shouldGroupChildrenBlock") } set { _axSet("shouldGroupChildrenBlock", newValue) } }
    open var accessibilityRespondsToUserInteraction: Bool { get { _ax("respondsToUserInteraction") ?? _axDefaultRespondsToUserInteraction } set { _axSet("respondsToUserInteraction", newValue) } }
    open var accessibilityRespondsToUserInteractionBlock: AXBoolReturnBlock? { get { _ax("respondsToUserInteractionBlock") } set { _axSet("respondsToUserInteractionBlock", newValue) } }
    open var accessibilityNavigationStyle: UIAccessibilityNavigationStyle { get { _ax("navigationStyle") ?? .automatic } set { _axSet("navigationStyle", newValue) } }
    open var accessibilityNavigationStyleBlock: AXNavigationStyleReturnBlock? { get { _ax("navigationStyleBlock") } set { _axSet("navigationStyleBlock", newValue) } }
    open var accessibilityContainerType: UIAccessibilityContainerType { get { _ax("containerType") ?? .none } set { _axSet("containerType", newValue) } }
    open var accessibilityContainerTypeBlock: AXContainerTypeReturnBlock? { get { _ax("containerTypeBlock") } set { _axSet("containerTypeBlock", newValue) } }
    open var accessibilityTextualContext: UIAccessibilityTextualContext? { get { _ax("textualContext") } set { _axSet("textualContext", newValue) } }
    open var accessibilityTextualContextBlock: AXTextualContextReturnBlock? { get { _ax("textualContextBlock") } set { _axSet("textualContextBlock", newValue) } }
    open var accessibilityExpandedStatus: UIAccessibility.ExpandedStatus {
        get { (_ax("expandedStatusBlock") as (@MainActor @Sendable () -> UIAccessibility.ExpandedStatus)?)?() ?? _ax("expandedStatus") ?? .unsupported }
        set { _axSet("expandedStatus", newValue) }
    }
    // `@preconcurrency` on the member too, not only from the class: otherwise, in a build that isn't whole-module,
    // subclasses in this module's other files refer to it by a symbol that keeps the closure's `@MainActor @Sendable`,
    // which the definition's symbol drops. (Subclasses in other modules aren't affected.)
    @preconcurrency open var accessibilityExpandedStatusBlock: (@MainActor @Sendable () -> UIAccessibility.ExpandedStatus)? { get { _ax("expandedStatusBlock") } set { _axSet("expandedStatusBlock", newValue) } }
    open var accessibilityDirectTouchOptions: UIAccessibility.DirectTouchOptions { get { _ax("directTouchOptions") ?? [] } set { _axSet("directTouchOptions", newValue) } }
    open var accessibilityUserInputLabels: [String]! { get { _ax("userInputLabels") ?? [] } set { _axSet("userInputLabels", newValue) } }
    open var accessibilityUserInputLabelsBlock: AXStringArrayReturnBlock? { get { _ax("userInputLabelsBlock") } set { _axSet("userInputLabelsBlock", newValue) } }
    open var accessibilityAttributedUserInputLabels: [NSAttributedString]! { get { accessibilityUserInputLabels.map { NSAttributedString(string: $0) } } set { accessibilityUserInputLabels = newValue?.map(\.string) } }
    open var accessibilityAttributedUserInputLabelsBlock: AXAttributedStringArrayReturnBlock? { get { _ax("attributedUserInputLabelsBlock") } set { _axSet("attributedUserInputLabelsBlock", newValue) } }
    open var accessibilityIdentifierBlock: AXStringReturnBlock? { get { _ax("identifierBlock") } set { _axSet("identifierBlock", newValue) } }
    open var accessibilityCustomActions: [UIAccessibilityCustomAction]? { get { _ax("customActions") } set { _axSet("customActions", newValue) } }
    open var accessibilityCustomActionsBlock: AXCustomActionsReturnBlock? { get { _ax("customActionsBlock") } set { _axSet("customActionsBlock", newValue) } }
    open var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? { get { _ax("customRotors") } set { _axSet("customRotors", newValue) } }
    open var accessibilityCustomRotorsBlock: AXCustomRotorsReturnBlock? { get { _ax("customRotorsBlock") } set { _axSet("customRotorsBlock", newValue) } }
    open var accessibilityDragSourceDescriptors: [UIAccessibilityLocationDescriptor]? { get { _ax("dragSourceDescriptors") } set { _axSet("dragSourceDescriptors", newValue) } }
    open var accessibilityDropPointDescriptors: [UIAccessibilityLocationDescriptor]? { get { _ax("dropPointDescriptors") } set { _axSet("dropPointDescriptors", newValue) } }
    open var accessibilityNextTextNavigationElement: Any? { get { _ax("nextTextNavigationElement") } set { _axSet("nextTextNavigationElement", newValue) } }
    open var accessibilityNextTextNavigationElementBlock: AXObjectReturnBlock? { get { _ax("nextTextNavigationElementBlock") } set { _axSet("nextTextNavigationElementBlock", newValue) } }
    open var accessibilityPreviousTextNavigationElement: Any? { get { _ax("previousTextNavigationElement") } set { _axSet("previousTextNavigationElement", newValue) } }
    open var accessibilityPreviousTextNavigationElementBlock: AXObjectReturnBlock? { get { _ax("previousTextNavigationElementBlock") } set { _axSet("previousTextNavigationElementBlock", newValue) } }
    open var accessibilityTextInputResponder: (any UITextInput)? { get { _ax("textInputResponder") ?? (self as? any UITextInput) } set { _axSet("textInputResponder", newValue) } }
    open var accessibilityTextInputResponderBlock: AXUITextInputReturnBlock? { get { _ax("textInputResponderBlock") } set { _axSet("textInputResponderBlock", newValue) } }
    open var accessibilityHeaderElementsBlock: AXArrayReturnBlock? { get { _ax("headerElementsBlock") } set { _axSet("headerElementsBlock", newValue) } }

    // Containers: `accessibilityElements`, or the count and index methods a subclass overrides.
    open var accessibilityElements: [Any]? { get { _ax("elements") } set { _axSet("elements", newValue) } }
    open var accessibilityElementsBlock: AXArrayReturnBlock? { get { _ax("elementsBlock") } set { _axSet("elementsBlock", newValue) } }
    open var automationElements: [Any]? { get { _ax("automationElements") ?? accessibilityElements } set { _axSet("automationElements", newValue) } }
    open var automationElementsBlock: AXArrayReturnBlock? { get { _ax("automationElementsBlock") } set { _axSet("automationElementsBlock", newValue) } }
    @discardableResult open func accessibilityElementCount() -> Int { accessibilityElements?.count ?? 0 }
    @discardableResult open func accessibilityElement(at index: Int) -> Any? {
        guard let elements = accessibilityElements, elements.indices.contains(index) else { return nil }
        return elements[index]
    }
    @discardableResult open func index(ofAccessibilityElement element: Any) -> Int {
        accessibilityElements?.firstIndex { ($0 as AnyObject) === (element as AnyObject) } ?? NSNotFound
    }

    // Actions. Returning false lets the default happen (see `_AccessibilityActions`).
    @discardableResult open func accessibilityActivate() -> Bool { (_ax("activateBlock") as AXBoolReturnBlock?)?() ?? false }
    open var accessibilityActivateBlock: AXBoolReturnBlock? { get { _ax("activateBlock") } set { _axSet("activateBlock", newValue) } }
    open func accessibilityIncrement() { (_ax("incrementBlock") as AXVoidReturnBlock?)?() }
    open var accessibilityIncrementBlock: AXVoidReturnBlock? { get { _ax("incrementBlock") } set { _axSet("incrementBlock", newValue) } }
    open func accessibilityDecrement() { (_ax("decrementBlock") as AXVoidReturnBlock?)?() }
    open var accessibilityDecrementBlock: AXVoidReturnBlock? { get { _ax("decrementBlock") } set { _axSet("decrementBlock", newValue) } }
    @discardableResult open func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool { false }
    @discardableResult open func accessibilityPerformEscape() -> Bool { (_ax("performEscapeBlock") as AXBoolReturnBlock?)?() ?? false }
    open var accessibilityPerformEscapeBlock: AXBoolReturnBlock? { get { _ax("performEscapeBlock") } set { _axSet("performEscapeBlock", newValue) } }
    @discardableResult open func accessibilityPerformMagicTap() -> Bool { (_ax("magicTapBlock") as AXBoolReturnBlock?)?() ?? false }
    open var accessibilityMagicTapBlock: AXBoolReturnBlock? { get { _ax("magicTapBlock") } set { _axSet("magicTapBlock", newValue) } }
    @discardableResult open func accessibilityZoomIn(at point: CGPoint) -> Bool { false }
    @discardableResult open func accessibilityZoomOut(at point: CGPoint) -> Bool { false }
    @discardableResult open func accessibilityHitTest(_ point: CGPoint, event: UIEvent?) -> Any? { _axHitTest(point) }

    // The screen reader's focus.
    open func accessibilityElementDidBecomeFocused() {}
    open func accessibilityElementDidLoseFocus() {}
    @discardableResult open func accessibilityElementIsFocused() -> Bool { _AccessibilityTree.shared.focusedObject === self }
    @discardableResult open func accessibilityAssistiveTechnologyFocusedIdentifiers() -> Set<UIAccessibility.AssistiveTechnologyIdentifier>? {
        accessibilityElementIsFocused() ? [.notificationVoiceOver] : nil
    }

    /// The activity that describes what the responder shows; a scene's is what its delegate's
    /// `stateRestorationActivity(for:)` usually returns.
    open var userActivity: NSUserActivity?
    open func updateUserActivityState(_ activity: NSUserActivity) {}
    open func restoreUserActivityState(_ activity: NSUserActivity) {}

    // MARK: Less common members (UIResponder+Extras.swift)

    var _responderExtras: _ResponderExtras?

    /// Called on objects a document compiled by Tools/IBCodegen made, once all of them are connected (see UINib).
    open func awakeFromNib() {}
    /// Called on a view a compiled document made, once its properties and subviews are set and before its
    /// superview gets it: what it returns takes its place in the document (its superview, constraints and
    /// outlets). iOS declares this on NSObject, for every decoded object; here it's on responders, and only
    /// views are asked. `coder` is the one the view was initialized with.
    open func awakeAfter(using coder: NSCoder) -> Any? { self }
    open func prepareForInterfaceBuilder() {}
    /// Stored; what the share sheet and drag offer for the responder.
    open var activityItemsConfiguration: (any UIActivityItemsConfigurationReading)? {
        get { _responderExtras?.activityItemsConfiguration }
        set { _responderStorage.activityItemsConfiguration = newValue }
    }
    /// Unsupported: Android has no Live Text camera input, so this does nothing and
    /// `canPerformAction(_:withSender:)` declines it, as iOS does on a device without it.
    open func captureTextFromCamera(_ sender: Any?) {}
    /// Shakes (detected from the accelerometer while the app is active) go to the first responder, or the key
    /// window, and travel up the responder chain (UIResponder+Extras.swift).
    open func motionBegan(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { next?.motionBegan(motion, with: event) }
    open func motionCancelled(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { next?.motionCancelled(motion, with: event) }
    /// At the end of the chain an unhandled shake offers shake to undo.
    open func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if let next { next.motionEnded(motion, with: event) } else { _ShakeToEdit.chainEnded(motion) }
    }
    /// Media keys (play, pause, next, ...) after `beginReceivingRemoteControlEvents()`.
    open func remoteControlReceived(with event: UIEvent?) { next?.remoteControlReceived(with: event) }
    /// Never called: Android reports no estimated touch properties to update later.
    open func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {}
    open var pasteConfiguration: UIPasteConfiguration? {
        get { _responderExtras?.pasteConfiguration }
        set { _responderStorage.pasteConfiguration = newValue }
    }
    /// Whether the paste configuration takes any of the items.
    open func canPaste(_ itemProviders: [NSItemProvider]) -> Bool {
        guard let types = pasteConfiguration?.acceptableTypeIdentifiers, !types.isEmpty else { return self is UITextField || self is UITextView }
        return itemProviders.contains { provider in types.contains { provider.hasItemConformingToTypeIdentifier($0) } }
    }
    /// Override to take pasted items (from a paste control).
    open func paste(itemProviders: [NSItemProvider]) {}

    // MARK: @generated stubs begin UIResponder
    nonisolated public static let keyboardAnimationCurveUserInfoKey: String = "UIKeyboardAnimationCurveUserInfoKey"
    nonisolated public static let keyboardAnimationDurationUserInfoKey: String = "UIKeyboardAnimationDurationUserInfoKey"
    nonisolated public static let keyboardDidChangeFrameNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardDidChangeFrameNotification")
    nonisolated public static let keyboardDidHideNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardDidHideNotification")
    nonisolated public static let keyboardDidShowNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardDidShowNotification")
    nonisolated public static let keyboardFrameBeginUserInfoKey: String = "UIKeyboardFrameBeginUserInfoKey"
    nonisolated public static let keyboardFrameEndUserInfoKey: String = "UIKeyboardFrameEndUserInfoKey"
    nonisolated public static let keyboardIsLocalUserInfoKey: String = "UIKeyboardIsLocalUserInfoKey"
    nonisolated public static let keyboardWillChangeFrameNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardWillChangeFrameNotification")
    nonisolated public static let keyboardWillHideNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardWillHideNotification")
    nonisolated public static let keyboardWillShowNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIKeyboardWillShowNotification")
    // MARK: @generated stubs end
}
