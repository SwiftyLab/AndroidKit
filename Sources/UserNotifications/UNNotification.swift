import CoreLocation
import Foundation

// Requests, delivered notifications, responses and settings.

/// A notification to schedule: its content and when it fires (nil fires at once).
open class UNNotificationRequest: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let identifier: String
    public let content: UNNotificationContent
    public let trigger: UNNotificationTrigger?

    /// Keeps a copy of the content, as iOS does, so changing it afterwards doesn't change the request.
    /// `required`, as on iOS this is an Objective-C factory initializer that `self.init(...)` can call through a
    /// metatype, e.g. from a static factory method in an extension.
    public required init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {
        self.identifier = identifier
        self.content = (content.copy() as? UNNotificationContent) ?? content
        self.trigger = trigger
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationRequest else { return false }
        return identifier == other.identifier && content == other.content
    }

    open override var hash: Int { identifier.hashValue }

    open override var description: String {
        "<UNNotificationRequest: identifier: \(identifier), content: \(content), trigger: \(trigger.map { "\($0)" } ?? "(null)")>"
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_UNCoding.requestJSON(self)), forKey: "UNRequest") }
    public required init?(coder: NSCoder) {
        let made = (coder.decodeObject(forKey: "UNRequest") as? String).flatMap(_UNCoding.object).flatMap(_UNCoding.request)
        identifier = made?.identifier ?? ""
        content = made?.content ?? UNNotificationContent()
        trigger = made?.trigger
        super.init()
    }
}

/// A notification the system delivered.
open class UNNotification: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _date: Date
    let _request: UNNotificationRequest

    init(date: Date, request: UNNotificationRequest) {
        _date = date
        _request = request
        super.init()
    }

    open var date: Date { _date }
    open var request: UNNotificationRequest { _request }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotification else { return false }
        return date == other.date && request == other.request
    }

    open override var hash: Int { request.identifier.hashValue }

    /// What `os_log("%@", notification)` and `print` show.
    open override var description: String { "<UNNotification: date: \(date), request: \(request)>" }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) {
        coder.encode(_UNCoding.text(["date": date.timeIntervalSince1970, "request": _UNCoding.requestJSON(request)]), forKey: "UNNotification")
    }

    /// Decodes what `encode(with:)` wrote; a coder without it gives an empty notification (never nil), which is
    /// what subclasses made for tests rely on.
    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNNotification") as? String).flatMap(_UNCoding.object)
        _date = Date(timeIntervalSince1970: (json?["date"] as? Double) ?? 0)
        _request = (json?["request"] as? [String: Any]).flatMap(_UNCoding.request)
            ?? UNNotificationRequest(identifier: "", content: UNNotificationContent(), trigger: nil)
        super.init()
    }
}

/// What the user did with a notification: tapped it (`UNNotificationDefaultActionIdentifier`), dismissed it
/// (`UNNotificationDismissActionIdentifier`) or chose one of its category's actions.
open class UNNotificationResponse: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _notification: UNNotification
    let _actionIdentifier: String

    init(notification: UNNotification, actionIdentifier: String) {
        _notification = notification
        _actionIdentifier = actionIdentifier
        super.init()
    }

    open var notification: UNNotification { _notification }
    open var actionIdentifier: String { _actionIdentifier }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override var description: String {
        "<\(type(of: self)): actionIdentifier: \(actionIdentifier), notification: \(notification)>"
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) {
        coder.encode(_UNCoding.text(["action": actionIdentifier]), forKey: "UNResponse")
        notification.encode(with: coder)
    }

    /// Decodes what `encode(with:)` wrote; a coder without it gives a default-action response to an empty
    /// notification (never nil), so test subclasses can be made with a coder that holds nothing.
    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNResponse") as? String).flatMap(_UNCoding.object)
        _actionIdentifier = (json?["action"] as? String) ?? UNNotificationDefaultActionIdentifier
        _notification = UNNotification(coder: coder) ?? UNNotification(date: Date(timeIntervalSince1970: 0),
                                                                      request: UNNotificationRequest(identifier: "", content: UNNotificationContent(), trigger: nil))
        super.init()
    }
}

/// The response to a text input action, with what the user typed.
open class UNTextInputNotificationResponse: UNNotificationResponse, @unchecked Sendable {
    let _userText: String

    init(notification: UNNotification, actionIdentifier: String, userText: String) {
        _userText = userText
        super.init(notification: notification, actionIdentifier: actionIdentifier)
    }

    open var userText: String { _userText }

    open override func encode(with coder: NSCoder) {
        super.encode(with: coder)
        coder.encode(userText, forKey: "UNUserText")
    }

    public required init?(coder: NSCoder) {
        _userText = (coder.decodeObject(forKey: "UNUserText") as? String) ?? ""
        super.init(coder: coder)
    }
}

// MARK: Authorization and settings

public struct UNAuthorizationOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let badge = UNAuthorizationOptions(rawValue: 1 << 0)
    public static let sound = UNAuthorizationOptions(rawValue: 1 << 1)
    public static let alert = UNAuthorizationOptions(rawValue: 1 << 2)
    public static let carPlay = UNAuthorizationOptions(rawValue: 1 << 3)
    public static let criticalAlert = UNAuthorizationOptions(rawValue: 1 << 4)
    /// The app opens its own notification settings from the system's (see `openSettingsFor` in
    /// docs/frameworks/usernotifications.md).
    public static let providesAppNotificationSettings = UNAuthorizationOptions(rawValue: 1 << 5)
    /// Asks like the others: Android has no quiet, provisional permission.
    public static let provisional = UNAuthorizationOptions(rawValue: 1 << 6)
    @available(*, deprecated, message: "Announcement authorization is always included")
    public static let announcement = UNAuthorizationOptions(rawValue: 1 << 7)
    @available(*, deprecated, message: "Use time-sensitive entitlement")
    public static let timeSensitive = UNAuthorizationOptions(rawValue: 1 << 8)
}

public enum UNAuthorizationStatus: Int, Sendable {
    case notDetermined = 0, denied, authorized, provisional, ephemeral
}

public enum UNNotificationSetting: Int, Sendable {
    case notSupported = 0, disabled, enabled
}

public enum UNAlertStyle: Int, Sendable {
    case none = 0, banner, alert
}

public enum UNShowPreviewsSetting: Int, Sendable {
    case always = 0, whenAuthenticated, never
}

/// What the app may do with notifications. On Android only the authorization is the user's choice; the other
/// settings follow from it (enabled when authorized), CarPlay, critical alerts and announcements aren't supported,
/// and previews are always shown.
open class UNNotificationSettings: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let authorizationStatus: UNAuthorizationStatus
    public let providesAppNotificationSettings: Bool

    init(authorizationStatus: UNAuthorizationStatus, providesAppNotificationSettings: Bool) {
        self.authorizationStatus = authorizationStatus
        self.providesAppNotificationSettings = providesAppNotificationSettings
        super.init()
    }

    private var _allowed: UNNotificationSetting { authorizationStatus == .authorized ? .enabled : .disabled }
    open var soundSetting: UNNotificationSetting { _allowed }
    open var badgeSetting: UNNotificationSetting { _allowed }
    open var alertSetting: UNNotificationSetting { _allowed }
    open var notificationCenterSetting: UNNotificationSetting { _allowed }
    open var lockScreenSetting: UNNotificationSetting { _allowed }
    open var carPlaySetting: UNNotificationSetting { .notSupported }
    open var alertStyle: UNAlertStyle { authorizationStatus == .authorized ? .banner : .none }
    open var showPreviewsSetting: UNShowPreviewsSetting { .always }
    open var criticalAlertSetting: UNNotificationSetting { .notSupported }
    open var announcementSetting: UNNotificationSetting { .notSupported }
    open var timeSensitiveSetting: UNNotificationSetting { .notSupported }
    open var scheduledDeliverySetting: UNNotificationSetting { .notSupported }
    open var directMessagesSetting: UNNotificationSetting { .notSupported }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override var description: String {
        "<UNNotificationSettings: authorizationStatus: \(authorizationStatus), alertSetting: \(alertSetting)>"
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) {
        coder.encode(authorizationStatus.rawValue, forKey: "status")
        coder.encode(providesAppNotificationSettings, forKey: "providesSettings")
    }
    public required init?(coder: NSCoder) {
        authorizationStatus = UNAuthorizationStatus(rawValue: coder.decodeInteger(forKey: "status")) ?? .notDetermined
        providesAppNotificationSettings = coder.decodeBool(forKey: "providesSettings")
        super.init()
    }
}

/// How to show a notification that arrives while the app is in front (what the delegate's `willPresent` returns).
/// Any of `.banner`, `.list`, `.alert` and `.sound` posts it; with none of them it isn't shown.
public struct UNNotificationPresentationOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let badge = UNNotificationPresentationOptions(rawValue: 1 << 0)
    public static let sound = UNNotificationPresentationOptions(rawValue: 1 << 1)
    @available(*, deprecated, message: "Use .list or .banner instead")
    public static let alert = UNNotificationPresentationOptions(rawValue: 1 << 2)
    public static let list = UNNotificationPresentationOptions(rawValue: 1 << 3)
    public static let banner = UNNotificationPresentationOptions(rawValue: 1 << 4)
}

// MARK: JSON

/// The JSON forms that pending requests are kept in and that the platform hands back.
enum _UNCoding {
    static func text(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object), let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else {
            return "{}"
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func object(_ text: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }

    /// The user info entries JSON can carry: string keys; strings, numbers, Booleans, arrays and dictionaries.
    static func jsonSafe(_ info: [AnyHashable: Any]) -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in info {
            guard let k = key.base as? String, JSONSerialization.isValidJSONObject([value]) else { continue }
            result[k] = value
        }
        return result
    }

    static func contentJSON(_ c: UNNotificationContent) -> [String: Any] {
        var json: [String: Any] = [
            "title": c._title, "subtitle": c._subtitle, "body": c._body, "category": c._categoryIdentifier,
            "thread": c._threadIdentifier, "launchImage": c._launchImageName, "userInfo": jsonSafe(c._userInfo),
            "interruption": Int(c._interruptionLevel.rawValue), "relevance": c._relevanceScore,
            "summaryArgument": c._summaryArgument, "summaryCount": c._summaryArgumentCount,
            "attachments": c._attachments.map(\._json),
        ]
        json["badge"] = c._badge?.intValue
        json["sound"] = c._sound?._json
        json["target"] = c._targetContentIdentifier
        json["filter"] = c._filterCriteria
        return json
    }

    static func apply(_ json: [String: Any], to c: UNNotificationContent) {
        c._title = (json["title"] as? String) ?? ""
        c._subtitle = (json["subtitle"] as? String) ?? ""
        c._body = (json["body"] as? String) ?? ""
        c._categoryIdentifier = (json["category"] as? String) ?? ""
        c._threadIdentifier = (json["thread"] as? String) ?? ""
        c._launchImageName = (json["launchImage"] as? String) ?? ""
        c._userInfo = ((json["userInfo"] as? [String: Any]) ?? [:]).reduce(into: [:]) { $0[AnyHashable($1.key)] = $1.value }
        c._interruptionLevel = UNNotificationInterruptionLevel(rawValue: UInt((json["interruption"] as? Int) ?? 1)) ?? .active
        c._relevanceScore = (json["relevance"] as? Double) ?? 0
        c._summaryArgument = (json["summaryArgument"] as? String) ?? ""
        c._summaryArgumentCount = (json["summaryCount"] as? Int) ?? 0
        c._attachments = ((json["attachments"] as? [[String: Any]]) ?? []).compactMap(UNNotificationAttachment._make)
        c._badge = (json["badge"] as? Int).map { NSNumber(value: $0) }
        c._sound = (json["sound"] as? [String: Any]).map(UNNotificationSound._make)
        c._targetContentIdentifier = json["target"] as? String
        c._filterCriteria = json["filter"] as? String
    }

    static func content(_ json: [String: Any]) -> UNNotificationContent {
        let c = UNNotificationContent()
        apply(json, to: c)
        return c
    }

    static func triggerJSON(_ t: UNNotificationTrigger?) -> [String: Any]? { t?._json }

    static func trigger(_ json: [String: Any]) -> UNNotificationTrigger? {
        let repeats = (json["repeats"] as? Bool) ?? false
        switch json["type"] as? String {
        case "interval":
            return UNTimeIntervalNotificationTrigger(timeInterval: (json["interval"] as? Double) ?? 1, repeats: repeats,
                                                     start: Date(timeIntervalSince1970: (json["start"] as? Double) ?? 0))
        case "calendar":
            return UNCalendarNotificationTrigger(dateMatching: UNCalendarNotificationTrigger._components((json["components"] as? [String: Any]) ?? [:]),
                                                 repeats: repeats)
        case "location":
            let geofence = (json["geofence"] as? [String: Any]).flatMap(UNGeofence.init(_json:))
            return UNLocationNotificationTrigger(region: UNLocationNotificationTrigger.region(of: geofence), geofence: geofence,
                                                 repeats: repeats)
        case "push":
            return UNPushNotificationTrigger()
        default:
            return nil
        }
    }

    static func requestJSON(_ r: UNNotificationRequest) -> [String: Any] {
        var json: [String: Any] = ["id": r.identifier, "content": contentJSON(r.content)]
        json["trigger"] = triggerJSON(r.trigger)
        return json
    }

    static func request(_ json: [String: Any]) -> UNNotificationRequest? {
        guard let id = json["id"] as? String else { return nil }
        let content = content((json["content"] as? [String: Any]) ?? [:])
        return UNNotificationRequest(identifier: id, content: content, trigger: (json["trigger"] as? [String: Any]).flatMap(trigger))
    }
}
