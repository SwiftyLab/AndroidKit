import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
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

// The paste button and paste configurations, and the pasteboard's notification messages.

/// The types a responder accepts from the pasteboard.
@preconcurrency @MainActor open class UIPasteConfiguration: NSObject {
    open var acceptableTypeIdentifiers: [String] = []

    public override init() { super.init() }

    public convenience init(acceptableTypeIdentifiers: [String]) {
        self.init()
        self.acceptableTypeIdentifiers = acceptableTypeIdentifiers
    }

    public convenience init(forAccepting aClass: any NSItemProviderReading.Type) {
        self.init()
        addTypeIdentifiers(forAccepting: aClass)
    }

    public required init?(coder: NSCoder) {
        acceptableTypeIdentifiers = (coder.decodeObject(forKey: "acceptableTypeIdentifiers") as? [String]) ?? []
        super.init()
    }

    open func addAcceptableTypeIdentifiers(_ acceptableTypeIdentifiers: [String]) {
        for id in acceptableTypeIdentifiers where !self.acceptableTypeIdentifiers.contains(id) { self.acceptableTypeIdentifiers.append(id) }
    }

    open func addTypeIdentifiers(forAccepting aClass: any NSItemProviderReading.Type) {
        addAcceptableTypeIdentifiers(aClass.readableTypeIdentifiersForItemProvider)
    }

    /// Whether a provider has a type the configuration takes.
    func _accepts(_ provider: NSItemProvider) -> Bool {
        acceptableTypeIdentifiers.contains { provider.hasItemConformingToTypeIdentifier($0) }
    }

    // MARK: @generated stubs begin UIPasteConfiguration
    // MARK: @generated stubs end
}

/// A button that pastes the general pasteboard's contents into its target: it's enabled while the pasteboard
/// has something of a type the target's `pasteConfiguration` accepts (text, for text fields and views), and a
/// tap pastes (see `_paste()`). Android has no paste permission
/// prompt to skip, so this is a button over the pasteboard.
@preconcurrency @MainActor open class UIPasteControl: UIControl {
    private let _configuration: Configuration
    private let _button = UIButton(type: .system)
    static let _clipboardMayBeReadable = Notification.Name("_UIPasteControlClipboardMayBeReadable")
    private var _observers: [NSObjectProtocol] = []
    var _observerCount: Int { _observers.count }

    public init(configuration: Configuration) {
        _configuration = configuration
        super.init(frame: .zero)
        _setUp()
    }

    public override init(frame: CGRect) {
        _configuration = Configuration()
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        _configuration = Configuration()
        super.init(coder: coder)
        _setUp()
    }

    open var configuration: Configuration { _configuration }

    open weak var target: (any UIPasteConfigurationSupporting)? { didSet { _refresh() } }

    private func _setUp() {
        var config = UIButton.Configuration.filled()
        let mode = _configuration.displayMode
        if mode != .iconOnly { config.title = "Paste" }
        if mode == .iconAndLabel || mode == .iconOnly { config.image = UIImage(systemName: "doc.on.clipboard") }
        if mode == .arrowAndLabel { config.image = UIImage(systemName: "arrow.right.doc.on.clipboard") }
        config.imagePlacement = _configuration.imagePlacement
        config.imagePadding = 6
        config.baseBackgroundColor = _configuration.baseBackgroundColor
        config.baseForegroundColor = _configuration.baseForegroundColor
        config.cornerStyle = _configuration.cornerStyle
        if _configuration.cornerRadius > 0 {
            config.cornerStyle = .fixed
            config.background.cornerRadius = _configuration.cornerRadius
        }
        _button.configuration = config
        _button.accessibilityLabel = "Paste"
        _button.frame = bounds
        _button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        _button.addAction(UIAction { [weak self] _ in self?._paste() }, for: .primaryActionTriggered)
        addSubview(_button)
        if _Appearance.isMakingProxy { return }
        let center = NotificationCenter.default
        for name in [UIPasteboard.changedNotification, UIApplication.didBecomeActiveNotification, Self._clipboardMayBeReadable] {
            _observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?._refresh() }
            })
        }
        _refresh()
    }

    deinit {
        MainActor.assumeIsolated { for o in _observers { NotificationCenter.default.removeObserver(o) } }
    }

    open override var intrinsicContentSize: CGSize { _button.intrinsicContentSize }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { _button.sizeThatFits(size) }

    /// The pasteboard's types, judged without reading another app's clip (which shows Android's notice).
    private var _availableTypes: [String] {
        let board = UIPasteboard.general
        var types: [String] = []
        if board.hasStrings { types.append(UTType.utf8PlainText.identifier) }
        if board.hasImages { types.append(UTType.png.identifier) }
        if board.hasColors { types.append("com.apple.uikit.color") }
        return types
    }

    /// What the target takes: its paste configuration's types, or text for text fields and views.
    private var _accepted: [String] {
        if let types = target?.pasteConfiguration?.acceptableTypeIdentifiers, !types.isEmpty { return types }
        if target is UITextField || target is UITextView { return [UTType.plainText.identifier] }
        return []
    }

    func _refresh() {
        let accepted = _accepted
        guard !accepted.isEmpty else {
            isEnabled = false
            _button.isEnabled = false
            return
        }
        let available = _availableTypes
        let enabled = available.contains { have in
            let h = UTType(have)
            return accepted.contains { want in
                guard let w = UTType(want), let h else { return want == have }
                // Text may be a URL the target wants.
                return h.conforms(to: w) || (w.conforms(to: .url) && h.conforms(to: .text))
            }
        }
        isEnabled = enabled
        _button.isEnabled = enabled
    }

    /// Pastes into the target. Text fields and views paste as their Paste command does; another responder that
    /// can perform `paste(_:)` gets that; otherwise the target's `paste(itemProviders:)` is called.
    func _paste() {
        guard let target else { return }
        let accepted = _accepted
        let providers = UIPasteboard.general.itemProviders.filter { p in accepted.contains { p.hasItemConformingToTypeIdentifier($0) } }
        guard !providers.isEmpty else { return }
        if let can = _OptionalRequirement.probe({ target.canPaste(providers) }), !can { return }
        if let field = target as? UITextField {
            if !field.isFirstResponder { field.becomeFirstResponder() }
            field.paste(self)
        } else if let textView = target as? UITextView {
            if !textView.isFirstResponder { textView.becomeFirstResponder() }
            textView.paste(self)
        } else if let responder = target as? UIResponder, responder.canPerformAction("paste:", withSender: self) {
            responder.paste(self)
        } else {
            target.paste(itemProviders: providers)
        }
        sendActions(for: .primaryActionTriggered)
    }

    // MARK: @generated stubs begin UIPasteControl
    // MARK: @generated stubs end
}

extension UIPasteControl {
    /// How a paste control looks.
    @preconcurrency @MainActor open class Configuration: NSObject {
        open var displayMode: DisplayMode = .iconAndLabel
        open var cornerRadius: CGFloat = 0
        @preconcurrency @MainActor public var cornerStyle: UIButton.Configuration.CornerStyle = .dynamic
        open var imagePlacement: NSDirectionalRectEdge = .leading
        open var baseForegroundColor: UIColor?
        open var baseBackgroundColor: UIColor?

        public override init() { super.init() }

        public required init?(coder: NSCoder) {
            displayMode = DisplayMode(rawValue: UInt(coder.decodeInteger(forKey: "displayMode"))) ?? .iconAndLabel
            cornerRadius = CGFloat(coder.decodeDouble(forKey: "cornerRadius"))
            super.init()
        }

        // MARK: @generated stubs begin UIPasteControl.Configuration
        // MARK: @generated stubs end
    }
}
