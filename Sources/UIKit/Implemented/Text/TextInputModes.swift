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

// Input modes, assistant items, the input context, password rules and the other small text input types.

// MARK: - Input modes

/// A keyboard language. Android's input method has subtypes, one per language the user enabled; each is an
/// input mode here, the current one first (read through `TextServicesService.inputLanguages()`). Without the
/// service there's one mode, in the app's preferred language.
@preconcurrency @MainActor open class UITextInputMode: NSObject {
    private var _primaryLanguage: String?

    init(primaryLanguage: String?) {
        _primaryLanguage = primaryLanguage
        super.init()
    }

    public override init() { super.init() }

    public required init?(coder: NSCoder) { super.init() }

    /// The language, as a BCP 47 tag (`en-US`), as on iOS.
    open var primaryLanguage: String? { _primaryLanguage }

    open class var activeInputModes: [UITextInputMode] { _InputModes.active }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UITextInputMode else { return false }
        return other === self || MainActor.assumeIsolated { other._primaryLanguage == _primaryLanguage }
    }

    open override var hash: Int { MainActor.assumeIsolated { _primaryLanguage?.hashValue ?? 0 } }

    nonisolated public static let currentInputModeDidChangeNotification: NSNotification.Name =
        NSNotification.Name(rawValue: "UITextInputCurrentInputModeDidChangeNotification")

    // MARK: @generated stubs begin UITextInputMode
    // MARK: @generated stubs end
}

/// The input modes, read from the input method when the keyboard shows (Android tells apps nothing when the
/// user switches languages). Reading them takes several calls to Android's input method service, which can take
/// seconds to answer while the system is busy (starting TalkBack, say), so it happens off the main thread: text
/// input goes on with the last answer, or the app's preferred language before the first one.
@MainActor enum _InputModes {
    /// The last answer; nil before the first one (and in tests that start from there).
    static var languages: [String]?
    private static let queue = DispatchQueue(label: "UIKit.input-modes")
    private static var isReading = false
    /// The keyboard came up again during a read: read once more after it.
    private static var readsAgain = false
    private static var completions: [() -> Void] = []

    static var active: [UITextInputMode] {
        // The app asks before the first answer: it gets the real one, so this waits for it.
        let langs = languages ?? store(TextServices.current?.inputLanguages() ?? [])
        return langs.map { UITextInputMode(primaryLanguage: $0) }
    }

    static var current: UITextInputMode? { active.first }

    /// The current mode's language, without making mode objects or waiting; nil before the first answer, which
    /// this asks for.
    static var currentLanguage: String? {
        if languages == nil, !isReading { refresh() }
        return languages?.first
    }

    @discardableResult
    private static func store(_ new: [String]) -> [String] {
        let langs = new.isEmpty ? [Locale.preferredLanguages.first ?? "en-US"] : new
        let before = languages?.first
        languages = langs
        if before != langs.first { _TextSpelling.languageDidChange() }
        return langs
    }

    /// The keyboard came up: reads the languages again, and posts the change notification when the current
    /// one changed. `completion` runs on the main thread once the languages are up to date.
    static func refresh(completion: (() -> Void)? = nil) {
        if let completion { completions.append(completion) }
        guard !isReading else { readsAgain = true; return }
        guard let service = TextServices.current else { return finish([]) }
        isReading = true
        nonisolated(unsafe) let reader = service
        queue.async {
            let new = reader.inputLanguages()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    isReading = false
                    // Services that were replaced meanwhile (tests) don't count.
                    guard !readsAgain, TextServices.current === reader else { readsAgain = false; return refresh() }
                    finish(new)
                }
            }
        }
    }

    private static func finish(_ new: [String]) {
        let before = languages?.first
        let after = store(new).first
        if before != nil, before != after {
            NotificationCenter.default.post(name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)
        }
        let done = completions
        completions = []
        for completion in done { completion() }
    }
}

// MARK: - Assistant item

/// The bar button groups iPad shows in the shortcuts bar above the keyboard. Android's keyboards have no such
/// bar, so the groups are kept and not shown, as on iPhone.
@preconcurrency @MainActor open class UITextInputAssistantItem: NSObject {
    open var allowsHidingShortcuts = true
    open var leadingBarButtonGroups: [UIBarButtonItemGroup] = []
    open var trailingBarButtonGroups: [UIBarButtonItemGroup] = []

    override init() { super.init() }

    // MARK: @generated stubs begin UITextInputAssistantItem
    // MARK: @generated stubs end
}

// MARK: - Input context

/// What input the app expects: kept for the app to read back. Android's input method isn't told.
open class UITextInputContext: NSObject {
    nonisolated(unsafe) private static let shared = UITextInputContext()

    @discardableResult
    open class func current() -> UITextInputContext! { shared }

    open var isPencilInputExpected = false
    open var isDictationInputExpected = false
    open var isHardwareKeyboardInputExpected = false

    // MARK: @generated stubs begin UITextInputContext
    // MARK: @generated stubs end
}

// MARK: - Password rules

/// Password rules for the system's strong password suggestions. Android's autofill doesn't take Apple's rules
/// format, so the descriptor is only kept.
@preconcurrency @MainActor open class UITextInputPasswordRules: NSObject {
    private var _descriptor = ""

    public convenience init(descriptor passwordRulesDescriptor: String) {
        self.init()
        _descriptor = passwordRulesDescriptor
    }

    public override init() { super.init() }

    public required init?(coder: NSCoder) { super.init() }

    open var passwordRulesDescriptor: String { _descriptor }

    // MARK: @generated stubs begin UITextInputPasswordRules
    // MARK: @generated stubs end
}

// MARK: - Dictation, lexicons, smart replies

/// A dictated phrase and the other ways it could have been heard. Dictation reaches UIKit as the input
/// method's committed text, so UIKit never makes one.
@preconcurrency @MainActor open class UIDictationPhrase: NSObject {
    private let _text: String
    private let _alternatives: [String]?

    init(text: String, alternativeInterpretations: [String]? = nil) {
        _text = text
        _alternatives = alternativeInterpretations
        super.init()
    }

    open var text: String { _text }
    open var alternativeInterpretations: [String]? { _alternatives }

    // MARK: @generated stubs begin UIDictationPhrase
    // MARK: @generated stubs end
}

/// Word pairs (the user's text replacements, contact names) a custom keyboard can autocorrect with.
@preconcurrency @MainActor open class UILexicon: NSObject {
    private let _entries: [UILexiconEntry]

    init(entries: [UILexiconEntry]) {
        _entries = entries
        super.init()
    }

    open var entries: [UILexiconEntry] { _entries }

    // MARK: @generated stubs begin UILexicon
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UILexiconEntry: NSObject {
    private let _documentText: String
    private let _userInput: String

    init(documentText: String, userInput: String) {
        _documentText = documentText
        _userInput = userInput
        super.init()
    }

    open var documentText: String { _documentText }
    open var userInput: String { _userInput }

    // MARK: @generated stubs begin UILexiconEntry
    // MARK: @generated stubs end
}

/// A reply the keyboard suggests. Android's input methods don't hand suggestions to apps, so UIKit never
/// makes one.
open class UISmartReplySuggestion: UIInputSuggestion {
    private var _smartReply = ""

    convenience init(smartReply: String) {
        self.init()
        _smartReply = smartReply
    }

    open var smartReply: String { _smartReply }

    // MARK: @generated stubs begin UISmartReplySuggestion
    // MARK: @generated stubs end
}

// MARK: - Keyboard enums

extension UIKeyboardType {
    /// The old name of `.asciiCapable`.
    public static var alphabet: UIKeyboardType { .asciiCapable }
}

extension UIKeyboardAppearance {
    /// The old name of `.dark`.
    public static var alert: UIKeyboardAppearance { .dark }
}

extension UIKeyboardHIDUsage {
    public static var keyboardHangul: UIKeyboardHIDUsage { .keyboardLANG1 }
    public static var keyboardKanaSwitch: UIKeyboardHIDUsage { .keyboardLANG1 }
    public static var keyboardHanja: UIKeyboardHIDUsage { .keyboardLANG2 }
    public static var keyboardAlphanumericSwitch: UIKeyboardHIDUsage { .keyboardLANG2 }
    public static var keyboardKatakana: UIKeyboardHIDUsage { .keyboardLANG3 }
    public static var keyboardHiragana: UIKeyboardHIDUsage { .keyboardLANG4 }
    public static var keyboardZenkakuHankakuKanji: UIKeyboardHIDUsage { .keyboardLANG5 }
}

// MARK: - Constants

/// The property list of the Share command in menus.
public var UICommandTagShare: String { "com.apple.command-tag.share" }
/// The Find pasteboard's name. iOS 10 removed the pasteboard; here it's a named pasteboard like any other.
public var UIPasteboardNameFind: String { "com.apple.UIKit.pboard.find" }

// MARK: - Notification messages

// MARK: - Reference library

/// The system dictionary's definition of a term. Android has no dictionary apps can show, so as on iOS without
/// a dictionary installed, `dictionaryHasDefinition(forTerm:)` is false and the controller says that no
/// definition was found, with a Done button that dismisses it.
@preconcurrency @MainActor open class UIReferenceLibraryViewController: UIViewController {
    private var _term = ""

    @discardableResult
    open class func dictionaryHasDefinition(forTerm term: String) -> Bool { false }

    public init(term: String) {
        _term = term
        super.init(nibName: nil, bundle: nil)
        title = term
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init(coder: NSCoder) { super.init(coder: coder)! }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let title = UILabel()
        title.text = _term
        title.font = .boldSystemFont(ofSize: 28)
        title.textAlignment = .center
        let message = UILabel()
        message.text = "No definition found."
        message.textColor = .secondaryLabel
        message.textAlignment = .center
        let done = UIButton(type: .system)
        done.setTitle("Done", for: .normal)
        done.titleLabel?.font = .boldSystemFont(ofSize: 17)
        done.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        for v in [title, message, done] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            done.topAnchor.constraint(equalTo: guide.topAnchor, constant: 8),
            done.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
            title.centerYAnchor.constraint(equalTo: guide.centerYAnchor, constant: -20),
            title.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            title.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            message.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            message.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            message.trailingAnchor.constraint(equalTo: title.trailingAnchor),
        ])
    }

    // MARK: @generated stubs begin UIReferenceLibraryViewController
    // MARK: @generated stubs end
}
