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

// Menus: UIMenu and its elements (UIAction and UIMenuElement are in UIControl.swift), deferred elements,
// commands and key commands. They're drawn by _MenuView (MenuView.swift) when a button, a bar button item, a
// context menu interaction or an edit menu shows them.

@preconcurrency @MainActor open class UIMenu: UIMenuElement {
    var _identifier = UIMenu.Identifier("com.apple.menu.dynamic." + UUID().uuidString)
    var _options: UIMenu.Options = []
    var _children: [UIMenuElement] = []

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    @preconcurrency @MainActor public convenience init(title: String = "", image: UIImage? = nil, identifier: UIMenu.Identifier? = nil, options: UIMenu.Options = [], children: [UIMenuElement] = []) {
        self.init(title: title, subtitle: nil, image: image, preferredImageVisibility: .automatic, identifier: identifier, options: options,
                  preferredElementSize: .automatic, children: children)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, identifier: UIMenu.Identifier? = nil, options: UIMenu.Options = [], children: [UIMenuElement] = []) {
        self.init(title: title, subtitle: subtitle, image: image, preferredImageVisibility: .automatic, identifier: identifier, options: options,
                  preferredElementSize: .automatic, children: children)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, identifier: UIMenu.Identifier? = nil, options: UIMenu.Options = [], preferredElementSize: UIMenu.ElementSize = .automatic, children: [UIMenuElement] = []) {
        self.init(title: title, subtitle: subtitle, image: image, preferredImageVisibility: .automatic, identifier: identifier, options: options,
                  preferredElementSize: preferredElementSize, children: children)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, identifier: UIMenu.Identifier? = nil, options: UIMenu.Options = [], preferredElementSize: UIMenu.ElementSize = .automatic, children: [UIMenuElement] = []) {
        self.init()
        _title = title
        _subtitle = subtitle
        _image = image
        self.preferredImageVisibility = preferredImageVisibility
        if let identifier { _identifier = identifier }
        _options = options
        self.preferredElementSize = preferredElementSize
        _children = children
    }

    open var children: [UIMenuElement] { _children }
    open var identifier: UIMenu.Identifier { _identifier }
    open var options: UIMenu.Options { _options }
    /// How big the menu's elements are drawn when it's shown inline: `.small` and `.medium` lay them out in
    /// a row of tiles, `.large` (and `.automatic`) as full-width rows.
    open var preferredElementSize: UIMenu.ElementSize = .automatic
    open var displayPreferences: UIMenuDisplayPreferences?

    /// A copy of the menu with other children.
    @discardableResult open func replacingChildren(_ newChildren: [UIMenuElement]) -> UIMenu {
        let menu = UIMenu(title: title, subtitle: subtitle, image: image, preferredImageVisibility: preferredImageVisibility,
                          identifier: identifier, options: options, preferredElementSize: preferredElementSize, children: newChildren)
        menu.displayPreferences = displayPreferences
        menu.accessibilityIdentifier = accessibilityIdentifier
        return menu
    }

    /// The elements in the `.on` state: the menu's own leaves and those of its inline submenus.
    open var selectedElements: [UIMenuElement] {
        var result: [UIMenuElement] = []
        for child in _children {
            if let leaf = child as? any UIMenuLeaf, leaf.state == .on { result.append(child) }
            if let sub = child as? UIMenu, sub.options.contains(.displayInline) { result += sub.selectedElements }
        }
        return result
    }

    // MARK: @generated stubs begin UIMenu
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIMenuDisplayPreferences: NSObject {
    /// How many lines a title may wrap to; 0 means the system's default (two).
    open var maximumNumberOfTitleLines = 0

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    // MARK: @generated stubs begin UIMenuDisplayPreferences
    // MARK: @generated stubs end
}

/// Elements that are made when the menu shows them. The provider is called with a completion that takes the
/// elements; the menu shows a loading row until then. Cached ones keep their elements after the first time.
@preconcurrency @MainActor open class UIDeferredMenuElement: UIMenuElement {
    typealias _Provider = (@escaping ([UIMenuElement]) -> Void) -> Void
    var _provider: _Provider?
    var _cachesElements = true
    var _cachedElements: [UIMenuElement]?
    var _identifier = UIDeferredMenuElement.Identifier(UUID().uuidString)
    /// For `usingFocus`: the elements come from the responder chain's `provider(for:)`.
    var _usesFocus = false

    public convenience init(_ elementProvider: @escaping (@escaping ([UIMenuElement]) -> Void) -> Void) {
        self.init()
        _provider = elementProvider
    }

    @discardableResult open class func uncached(_ elementProvider: @escaping (@escaping ([UIMenuElement]) -> Void) -> Void) -> Self {
        let element = self.init(coder: NSCoder())!
        element._provider = elementProvider
        element._cachesElements = false
        return element
    }

    @discardableResult open class func usingFocus(identifier: UIDeferredMenuElement.Identifier, shouldCacheItems: Bool) -> Self {
        let element = self.init(coder: NSCoder())!
        element._identifier = identifier
        element._usesFocus = true
        element._cachesElements = shouldCacheItems
        return element
    }

    open var identifier: UIDeferredMenuElement.Identifier { _identifier }

    /// Asks for the elements (or answers from the cache); `completion` may run at once or later.
    func _load(_ completion: @escaping ([UIMenuElement]) -> Void) {
        if _cachesElements, let cached = _cachedElements { completion(cached); return }
        var provider = _provider
        if _usesFocus {
            var responder: UIResponder? = UIResponder._firstResponder ?? UIApplication._shared?.keyWindow
            while let r = responder, provider == nil {
                provider = r.provider(for: self)?._provider
                responder = r.next
            }
        }
        guard let provider else { completion([]); return }
        provider { [weak self] elements in
            if let self, self._cachesElements { self._cachedElements = elements }
            completion(elements)
        }
    }

    // MARK: @generated stubs begin UIDeferredMenuElement
    // MARK: @generated stubs end
}

extension UIDeferredMenuElement {
    /// What a responder hands a focus-based deferred element (`usingFocus`) from `provider(for:)`.
    @preconcurrency @MainActor open class Provider: NSObject {
        var _provider: ((@escaping ([UIMenuElement]) -> Void) -> Void)?

        public override init() { super.init() }

        public convenience init(_ elementProvider: @escaping (@escaping ([UIMenuElement]) -> Void) -> Void) {
            self.init()
            _provider = elementProvider
        }

        // MARK: @generated stubs begin UIDeferredMenuElement.Provider
        // MARK: @generated stubs end
    }
}

/// A menu element that sends an action up the responder chain (`UIApplication.sendAction(_:to:from:for:)`),
/// which reaches targets that adopt `SelectorPerforming` and the standard edit actions of responders.
@preconcurrency @MainActor open class UICommand: UIMenuElement, UIMenuLeaf {
    var _action = Selector("")
    var _propertyList: Any?
    var _alternates: [UICommandAlternate] = []
    var _sender: Any?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    @preconcurrency @MainActor public convenience init(title: String = "", image: UIImage? = nil, action: Selector, propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(title: title, subtitle: nil, image: image, selectedImage: nil, preferredImageVisibility: .automatic, action: action, propertyList: propertyList,
                  alternates: alternates, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, action: Selector, propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(title: title, subtitle: subtitle, image: image, selectedImage: nil, preferredImageVisibility: .automatic, action: action, propertyList: propertyList,
                  alternates: alternates, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, action: Selector, propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(title: title, subtitle: subtitle, image: image, selectedImage: selectedImage, preferredImageVisibility: .automatic, action: action, propertyList: propertyList,
                  alternates: alternates, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, action: Selector, propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init()
        _setUp(title: title, subtitle: subtitle, image: image, selectedImage: selectedImage, preferredImageVisibility: preferredImageVisibility,
               action: action, propertyList: propertyList, alternates: alternates, discoverabilityTitle: discoverabilityTitle,
               attributes: attributes, state: state)
    }

    func _setUp(title: String, subtitle: String?, image: UIImage?, selectedImage: UIImage?, preferredImageVisibility: UIMenuElement.ImageVisibility,
                action: Selector, propertyList: Any?, alternates: [UICommandAlternate], discoverabilityTitle: String?,
                attributes: UIMenuElement.Attributes, state: UIMenuElement.State) {
        _title = title
        _subtitle = subtitle
        _image = image
        self.selectedImage = selectedImage
        self.preferredImageVisibility = preferredImageVisibility
        _action = action
        _propertyList = propertyList
        _alternates = alternates
        self.discoverabilityTitle = discoverabilityTitle
        self.attributes = attributes
        self.state = state
    }

    open override var title: String { get { _title } set { _title = newValue } }
    open override var image: UIImage? { get { _image } set { _image = newValue } }
    open var selectedImage: UIImage?
    open var action: Selector { _action }
    open var propertyList: Any? { _propertyList }
    open var alternates: [UICommandAlternate] { _alternates }
    open var discoverabilityTitle: String?
    open var attributes: UIMenuElement.Attributes = []
    open var state: UIMenuElement.State = .off
    open var repeatBehavior: UIMenuElement.RepeatBehavior = .automatic
    /// The object that sent the command, while its action runs.
    open var sender: Any? { _sender }
    /// Android has no popovers anchored to a menu's source.
    open var presentationSourceItem: (any UIPopoverPresentationControllerSourceItem)? { nil }

    /// Sends the action to `target`, or up the responder chain from the first responder when it's nil.
    open func performWithSender(_ sender: Any?, target: Any?) {
        let previous = _sender
        _sender = sender
        defer { _sender = previous }
        UIApplication._sendAction(action, to: target, from: self)
    }

    // MARK: @generated stubs begin UICommand
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UICommandAlternate: NSObject {
    let _title: String
    let _action: Selector
    let _modifierFlags: UIKeyModifierFlags

    public override init() {
        _title = ""
        _action = Selector("")
        _modifierFlags = []
        super.init()
    }

    public required init?(coder: NSCoder) {
        _title = ""
        _action = Selector("")
        _modifierFlags = []
        super.init()
    }

    init(_title title: String, action: Selector, modifierFlags: UIKeyModifierFlags) {
        _title = title
        _action = action
        _modifierFlags = modifierFlags
        super.init()
    }

    public convenience init(title: String, action: Selector, modifierFlags: UIKeyModifierFlags) {
        self.init(_title: title, action: action, modifierFlags: modifierFlags)
    }

    open var title: String { _title }
    open var action: Selector { _action }
    open var modifierFlags: UIKeyModifierFlags { _modifierFlags }

    // MARK: @generated stubs begin UICommandAlternate
    // MARK: @generated stubs end
}

/// A hardware keyboard shortcut. A responder lists its shortcuts in `keyCommands`; when one's keys are
/// pressed, its action goes to the first responder in the chain from that responder that can perform it
/// (see `_KeyCommandRouter`).
@preconcurrency @MainActor open class UIKeyCommand: UICommand {
    var _input: String?
    var _modifierFlags: UIKeyModifierFlags = []
    /// Run in place of sending the action, for commands SwiftUI makes from its buttons and menu commands.
    package var _perform: (@MainActor () -> Void)?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(input: String, modifierFlags: UIKeyModifierFlags, action: Selector) {
        self.init(title: "", subtitle: nil, image: nil, selectedImage: nil, preferredImageVisibility: .automatic, action: action, input: input,
                  modifierFlags: modifierFlags, propertyList: nil, alternates: [], discoverabilityTitle: nil, attributes: [], state: .off)
    }

    public convenience init(input: String, modifierFlags: UIKeyModifierFlags, action: Selector, discoverabilityTitle: String) {
        self.init(title: "", subtitle: nil, image: nil, selectedImage: nil, preferredImageVisibility: .automatic, action: action, input: input,
                  modifierFlags: modifierFlags, propertyList: nil, alternates: [], discoverabilityTitle: discoverabilityTitle, attributes: [], state: .off)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", image: UIImage? = nil, action: Selector, input: String, modifierFlags: UIKeyModifierFlags = [], propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(title: title, subtitle: nil, image: image, selectedImage: nil, preferredImageVisibility: .automatic, action: action, input: input,
                  modifierFlags: modifierFlags, propertyList: propertyList, alternates: alternates, discoverabilityTitle: discoverabilityTitle,
                  attributes: attributes, state: state)
    }

    @preconcurrency @MainActor public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, action: Selector, input: String, modifierFlags: UIKeyModifierFlags = [], propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init()
        _setUp(title: title, subtitle: subtitle, image: image, selectedImage: selectedImage, preferredImageVisibility: preferredImageVisibility,
               action: action, propertyList: propertyList, alternates: alternates, discoverabilityTitle: discoverabilityTitle,
               attributes: attributes, state: state)
        _input = input
        _modifierFlags = modifierFlags
    }

    /// The key: a character (as typed with Shift for a shifted one), or one of the `input…` constants.
    open var input: String? { _input }
    open var modifierFlags: UIKeyModifierFlags { _modifierFlags }
    /// Whether the command wins over a text input's own handling of the key (arrows, Delete, Return...).
    open var wantsPriorityOverSystemBehavior = false
    /// Stored; Android doesn't localize or mirror shortcuts.
    open var allowsAutomaticLocalization = true
    open var allowsAutomaticMirroring = true

    open override var title: String { get { super.title } set { super.title = newValue } }
    open override var image: UIImage? { get { super.image } set { super.image = newValue } }
    open override var attributes: UIMenuElement.Attributes { get { super.attributes } set { super.attributes = newValue } }
    open override var discoverabilityTitle: String? { get { super.discoverabilityTitle } set { super.discoverabilityTitle = newValue } }
    open override var state: UIMenuElement.State { get { super.state } set { super.state = newValue } }
    open override var propertyList: Any? { super.propertyList }
    open override var alternates: [UICommandAlternate] { super.alternates }

    // MARK: @generated stubs begin UIKeyCommand
    nonisolated public static let f1: String = "UIKeyInputF1"
    nonisolated public static let f10: String = "UIKeyInputF10"
    nonisolated public static let f11: String = "UIKeyInputF11"
    nonisolated public static let f12: String = "UIKeyInputF12"
    nonisolated public static let f2: String = "UIKeyInputF2"
    nonisolated public static let f3: String = "UIKeyInputF3"
    nonisolated public static let f4: String = "UIKeyInputF4"
    nonisolated public static let f5: String = "UIKeyInputF5"
    nonisolated public static let f6: String = "UIKeyInputF6"
    nonisolated public static let f7: String = "UIKeyInputF7"
    nonisolated public static let f8: String = "UIKeyInputF8"
    nonisolated public static let f9: String = "UIKeyInputF9"
    nonisolated public static let inputDelete: String = "\u{8}"
    nonisolated public static let inputDownArrow: String = "UIKeyInputDownArrow"
    nonisolated public static let inputEnd: String = "UIKeyInputEnd"
    nonisolated public static let inputEscape: String = "UIKeyInputEscape"
    nonisolated public static let inputHome: String = "UIKeyInputHome"
    nonisolated public static let inputLeftArrow: String = "UIKeyInputLeftArrow"
    nonisolated public static let inputPageDown: String = "UIKeyInputPageDown"
    nonisolated public static let inputPageUp: String = "UIKeyInputPageUp"
    nonisolated public static let inputRightArrow: String = "UIKeyInputRightArrow"
    nonisolated public static let inputUpArrow: String = "UIKeyInputUpArrow"
    // MARK: @generated stubs end
}
