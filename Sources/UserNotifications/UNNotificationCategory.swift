import Foundation

// Categories and their actions. Android shows a category's actions as the notification's action buttons (it has
// room for three), a text input action as a button with a RemoteInput reply field, and sends the dismiss action
// when the category asks for it (`customDismissAction`), through the notification's delete intent.

/// The identifier of the response to tapping the notification itself.
public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier"
/// The identifier of the response to dismissing the notification (for categories with `.customDismissAction`).
public let UNNotificationDismissActionIdentifier = "com.apple.UNNotificationDismissActionIdentifier"

public struct UNNotificationActionOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// Kept: Android has no lock-screen authentication for actions.
    public static let authenticationRequired = UNNotificationActionOptions(rawValue: 1 << 0)
    /// Kept: Android shows destructive actions like the others.
    public static let destructive = UNNotificationActionOptions(rawValue: 1 << 1)
    /// Opens the app; without it the action runs in the background (delivered at once when the app runs, else the
    /// next time it becomes active).
    public static let foreground = UNNotificationActionOptions(rawValue: 1 << 2)
}

/// An icon for an action. Kept: Android's notification actions don't show icons on most devices.
open class UNNotificationActionIcon: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _templateImageName: String?
    let _systemImageName: String?

    init(template: String?, system: String?) {
        _templateImageName = template
        _systemImageName = system
        super.init()
    }

    public convenience init(templateImageName: String) { self.init(template: templateImageName, system: nil) }
    public convenience init(systemImageName: String) { self.init(template: nil, system: systemImageName) }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationActionIcon else { return false }
        return _templateImageName == other._templateImageName && _systemImageName == other._systemImageName
    }

    open override var hash: Int { (_templateImageName ?? _systemImageName ?? "").hashValue }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) {
        coder.encode(_templateImageName, forKey: "template")
        coder.encode(_systemImageName, forKey: "system")
    }
    public required convenience init?(coder: NSCoder) {
        self.init(template: coder.decodeObject(forKey: "template") as? String, system: coder.decodeObject(forKey: "system") as? String)
    }
}

/// A button on a notification of some category.
open class UNNotificationAction: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let identifier: String
    public let title: String
    public let options: UNNotificationActionOptions
    public let icon: UNNotificationActionIcon?

    public init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?) {
        self.identifier = identifier
        self.title = title
        self.options = options
        self.icon = icon
        super.init()
    }

    /// An action without an icon.
    public convenience init(identifier: String, title: String, options: UNNotificationActionOptions = []) {
        self.init(identifier: identifier, title: title, options: options, icon: nil)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationAction, type(of: other) == type(of: self) else { return false }
        return identifier == other.identifier && title == other.title && options == other.options && icon == other.icon
    }

    open override var hash: Int { identifier.hashValue ^ title.hashValue }

    open override var description: String {
        "<\(type(of: self)): identifier: \(identifier), title: \(title), options: \(options.rawValue)>"
    }

    var _json: [String: Any] {
        var json: [String: Any] = [
            "id": identifier, "title": title, "foreground": options.contains(.foreground),
            "destructive": options.contains(.destructive), "auth": options.contains(.authenticationRequired), "text": false
        ]
        if let name = icon?._templateImageName { json["templateImage"] = name }
        if let name = icon?._systemImageName { json["systemImage"] = name }
        return json
    }

    static func _make(_ json: [String: Any]) -> UNNotificationAction? {
        guard let id = json["id"] as? String else { return nil }
        var options: UNNotificationActionOptions = []
        if json["foreground"] as? Bool == true { options.insert(.foreground) }
        if json["destructive"] as? Bool == true { options.insert(.destructive) }
        if json["auth"] as? Bool == true { options.insert(.authenticationRequired) }
        let title = (json["title"] as? String) ?? ""
        let icon = (json["templateImage"] as? String).map(UNNotificationActionIcon.init(templateImageName:))
            ?? (json["systemImage"] as? String).map(UNNotificationActionIcon.init(systemImageName:))
        if json["text"] as? Bool == true {
            return UNTextInputNotificationAction(identifier: id, title: title, options: options, icon: icon,
                                                 textInputButtonTitle: (json["button"] as? String) ?? "",
                                                 textInputPlaceholder: (json["placeholder"] as? String) ?? "")
        }
        return UNNotificationAction(identifier: id, title: title, options: options, icon: icon)
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_json), forKey: "UNAction") }
    public required init?(coder: NSCoder) {
        guard let json = (coder.decodeObject(forKey: "UNAction") as? String).flatMap(_UNCoding.object),
              let made = UNNotificationAction._make(json) else { return nil }
        identifier = made.identifier
        title = made.title
        options = made.options
        icon = made.icon
        super.init()
    }
}

/// An action that asks for text: Android shows a reply field (RemoteInput) whose hint is the placeholder. The
/// response is a `UNTextInputNotificationResponse`.
open class UNTextInputNotificationAction: UNNotificationAction, @unchecked Sendable {
    /// Kept: Android's reply field has its own send button.
    public let textInputButtonTitle: String
    public let textInputPlaceholder: String

    public init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?,
                textInputButtonTitle: String, textInputPlaceholder: String) {
        self.textInputButtonTitle = textInputButtonTitle
        self.textInputPlaceholder = textInputPlaceholder
        super.init(identifier: identifier, title: title, options: options, icon: icon)
    }

    public convenience init(identifier: String, title: String, options: UNNotificationActionOptions = [],
                            textInputButtonTitle: String, textInputPlaceholder: String) {
        self.init(identifier: identifier, title: title, options: options, icon: nil,
                  textInputButtonTitle: textInputButtonTitle, textInputPlaceholder: textInputPlaceholder)
    }

    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNAction") as? String).flatMap(_UNCoding.object)
        textInputButtonTitle = (json?["button"] as? String) ?? ""
        textInputPlaceholder = (json?["placeholder"] as? String) ?? ""
        super.init(coder: coder)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard super.isEqual(object), let other = object as? UNTextInputNotificationAction else { return false }
        return textInputButtonTitle == other.textInputButtonTitle && textInputPlaceholder == other.textInputPlaceholder
    }

    override var _json: [String: Any] {
        var json = super._json
        json["text"] = true
        json["button"] = textInputButtonTitle
        json["placeholder"] = textInputPlaceholder
        return json
    }
}

public struct UNNotificationCategoryOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// Sends `UNNotificationDismissActionIdentifier` to the delegate when the user dismisses the notification.
    public static let customDismissAction = UNNotificationCategoryOptions(rawValue: 1 << 0)
    /// Kept (no CarPlay).
    public static let allowInCarPlay = UNNotificationCategoryOptions(rawValue: 1 << 1)
    /// Kept: Android's lock screen redaction is the user's setting.
    public static let hiddenPreviewsShowTitle = UNNotificationCategoryOptions(rawValue: 1 << 2)
    /// Kept.
    public static let hiddenPreviewsShowSubtitle = UNNotificationCategoryOptions(rawValue: 1 << 3)
    /// Kept.
    @available(*, deprecated, message: "Announcement is always allowed")
    public static let allowAnnouncement = UNNotificationCategoryOptions(rawValue: 1 << 4)
}

/// A kind of notification, with the actions its notifications offer. A notification takes its category from its
/// content's `categoryIdentifier`.
open class UNNotificationCategory: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let identifier: String
    public let actions: [UNNotificationAction]
    /// Kept (Siri intents).
    public let intentIdentifiers: [String]
    public let options: UNNotificationCategoryOptions
    /// Kept.
    public let hiddenPreviewsBodyPlaceholder: String
    /// Kept: Android summarizes grouped notifications itself.
    public let categorySummaryFormat: String

    init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions,
         placeholder: String?, summary: String?) {
        self.identifier = identifier
        self.actions = actions
        self.intentIdentifiers = intentIdentifiers
        self.options = options
        hiddenPreviewsBodyPlaceholder = placeholder ?? ""
        categorySummaryFormat = summary ?? ""
        super.init()
    }

    public convenience init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String],
                            options: UNNotificationCategoryOptions = []) {
        self.init(identifier: identifier, actions: actions, intentIdentifiers: intentIdentifiers, options: options, placeholder: nil, summary: nil)
    }

    public convenience init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String],
                            hiddenPreviewsBodyPlaceholder: String, options: UNNotificationCategoryOptions = []) {
        self.init(identifier: identifier, actions: actions, intentIdentifiers: intentIdentifiers, options: options,
                  placeholder: hiddenPreviewsBodyPlaceholder, summary: nil)
    }

    public convenience init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String],
                            hiddenPreviewsBodyPlaceholder: String?, categorySummaryFormat: String?, options: UNNotificationCategoryOptions = []) {
        self.init(identifier: identifier, actions: actions, intentIdentifiers: intentIdentifiers, options: options,
                  placeholder: hiddenPreviewsBodyPlaceholder, summary: categorySummaryFormat)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationCategory else { return false }
        return identifier == other.identifier && actions == other.actions && intentIdentifiers == other.intentIdentifiers
            && options == other.options && hiddenPreviewsBodyPlaceholder == other.hiddenPreviewsBodyPlaceholder
            && categorySummaryFormat == other.categorySummaryFormat
    }

    open override var hash: Int { identifier.hashValue }

    open override var description: String {
        "<UNNotificationCategory: identifier: \(identifier), actions: \(actions), options: \(options.rawValue)>"
    }

    /// What the platform keeps to build the notification's buttons.
    var _platformJSON: [String: Any] {
        ["id": identifier, "dismiss": options.contains(.customDismissAction), "actions": actions.map(\._json)]
    }

    var _json: [String: Any] {
        ["id": identifier, "actions": actions.map(\._json), "intents": intentIdentifiers, "options": options.rawValue,
         "placeholder": hiddenPreviewsBodyPlaceholder, "summary": categorySummaryFormat]
    }

    static func _make(_ json: [String: Any]) -> UNNotificationCategory? {
        guard let id = json["id"] as? String else { return nil }
        let actions = ((json["actions"] as? [[String: Any]]) ?? []).compactMap(UNNotificationAction._make)
        return UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: (json["intents"] as? [String]) ?? [],
                                      options: UNNotificationCategoryOptions(rawValue: UInt((json["options"] as? Int) ?? 0)),
                                      placeholder: json["placeholder"] as? String, summary: json["summary"] as? String)
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_json), forKey: "UNCategory") }
    public required convenience init?(coder: NSCoder) {
        guard let json = (coder.decodeObject(forKey: "UNCategory") as? String).flatMap(_UNCoding.object),
              let made = UNNotificationCategory._make(json) else { return nil }
        self.init(identifier: made.identifier, actions: made.actions, intentIdentifiers: made.intentIdentifiers, options: made.options,
                  placeholder: made.hiddenPreviewsBodyPlaceholder, summary: made.categorySummaryFormat)
    }
}
