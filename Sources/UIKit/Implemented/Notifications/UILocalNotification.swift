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
import UIKitPlatform

// The deprecated local notifications (UILocalNotification and the UIUserNotification settings) over Android's
// notifications: AlarmManager fires them at their date through AndroidKit's receiver, which posts them (or
// hands them to the app while it's in the foreground, as iOS does).

public let UILocalNotificationDefaultSoundName: String = "UILocalNotificationDefaultSoundName"
public let UIUserNotificationActionResponseTypedTextKey: String = "UIUserNotificationActionResponseTypedTextKey"
public let UIUserNotificationTextInputActionButtonTitleKey: String = "UIUserNotificationTextInputActionButtonTitleKey"

/// A notification scheduled with `UIApplication.scheduleLocalNotification(_:)`. Android shows the title and
/// body, and plays the default sound when `soundName` is set (custom sounds aren't supported). The badge
/// number, launch image, alert action, category actions and region triggers have no Android counterpart:
/// they're kept, and a notification with a region and no fire date isn't scheduled. Tapping the notification
/// opens the app and calls `application(_:didReceive:)`, as does one firing while the app is in the
/// foreground (which isn't shown then).
@preconcurrency @MainActor open class UILocalNotification: NSObject, NSCopying {
    /// The identifier the notification is scheduled under.
    var _identifier = UUID().uuidString

    open var fireDate: Date?
    open var timeZone: TimeZone?
    open var repeatInterval: NSCalendar.Unit = []
    open var repeatCalendar: Calendar?
    open var region: CLRegion?
    open var regionTriggersOnce = true
    open var alertBody: String?
    open var hasAction = true
    open var alertAction: String?
    open var alertLaunchImage: String?
    open var alertTitle: String?
    open var soundName: String?
    open var applicationIconBadgeNumber = 0
    open var userInfo: [AnyHashable: Any]?
    open var category: String?

    public override init() { super.init() }

    public required init?(coder: NSCoder) {
        super.init()
        fireDate = coder.decodeObject(forKey: "fireDate") as? Date
        alertBody = coder.decodeObject(forKey: "alertBody") as? String
        alertTitle = coder.decodeObject(forKey: "alertTitle") as? String
        soundName = coder.decodeObject(forKey: "soundName") as? String
        category = coder.decodeObject(forKey: "category") as? String
        repeatInterval = NSCalendar.Unit(rawValue: UInt(coder.decodeInteger(forKey: "repeatInterval")))
        applicationIconBadgeNumber = coder.decodeInteger(forKey: "applicationIconBadgeNumber")
    }

    nonisolated public func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = UILocalNotification()
            copy._apply(_payload)
            // What JSON can't carry.
            copy.region = region
            copy.repeatCalendar = repeatCalendar
            copy.userInfo = userInfo
            return copy
        }
    }

    /// The notification as JSON-friendly values (what the Android notification carries back).
    var _payload: [String: Any] {
        var p: [String: Any] = ["id": _identifier, "hasAction": hasAction, "badge": applicationIconBadgeNumber,
                                "repeat": repeatInterval.rawValue, "regionOnce": regionTriggersOnce]
        p["fire"] = fireDate?.timeIntervalSince1970
        p["timeZone"] = timeZone?.identifier
        p["body"] = alertBody
        p["action"] = alertAction
        p["launchImage"] = alertLaunchImage
        p["title"] = alertTitle
        p["sound"] = soundName
        p["category"] = category
        if let info = userInfo, let plist = Self._jsonSafe(info) { p["userInfo"] = plist }
        return p
    }

    func _apply(_ p: [String: Any]) {
        _identifier = (p["id"] as? String) ?? _identifier
        fireDate = (p["fire"] as? Double).map(Date.init(timeIntervalSince1970:))
        timeZone = (p["timeZone"] as? String).flatMap(TimeZone.init(identifier:))
        alertBody = p["body"] as? String
        alertAction = p["action"] as? String
        alertLaunchImage = p["launchImage"] as? String
        alertTitle = p["title"] as? String
        soundName = p["sound"] as? String
        category = p["category"] as? String
        hasAction = (p["hasAction"] as? Bool) ?? true
        applicationIconBadgeNumber = (p["badge"] as? Int) ?? 0
        repeatInterval = NSCalendar.Unit(rawValue: (p["repeat"] as? UInt) ?? UInt((p["repeat"] as? Int) ?? 0))
        regionTriggersOnce = (p["regionOnce"] as? Bool) ?? true
        userInfo = (p["userInfo"] as? [String: Any]).map { Dictionary(uniqueKeysWithValues: $0.map { (AnyHashable($0.key), $0.value) }) }
    }

    /// The user info's entries JSON can carry (string keys; strings, numbers, booleans, arrays, dictionaries).
    static func _jsonSafe(_ info: [AnyHashable: Any]) -> [String: Any]? {
        var result: [String: Any] = [:]
        for (key, value) in info {
            guard let k = key.base as? String, JSONSerialization.isValidJSONObject([value]) else { continue }
            result[k] = value
        }
        return result
    }

    static func _make(from json: String) -> UILocalNotification? {
        guard let p = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return nil }
        let n = UILocalNotification()
        n._apply(p)
        return n
    }

    // MARK: @generated stubs begin UILocalNotification
    // MARK: @generated stubs end
}

/// Scheduling, the list of scheduled notifications (kept in user defaults), delivery and permission.
@MainActor enum _LocalNotifications {
    static let storeKey = "UIKit.scheduledLocalNotifications"
    static var settings: UIUserNotificationSettings?
    /// The service the delivery handler was installed on (a new activity brings a new service).
    private static weak var installed: AnyObject?

    static var service: (any LocalNotificationService)? {
        let s = _DocumentPlatform.notifications
        if let s, installed !== s {
            installed = s
            s.onDeliverWhileActive = { payload in MainActor.assumeIsolated { deliver(payload) } }
            s.setAppActive(UIApplication._shared?.applicationState == .active)
        }
        return s
    }

    private static var store: [String: String] {
        get { (UserDefaults.standard.dictionary(forKey: storeKey) as? [String: String]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: storeKey) }
    }

    /// When a notification fires: its date, taken as wall-clock time in the current time zone when it has
    /// a time zone (a "floating" date, as on iOS).
    static func fireDate(_ n: UILocalNotification) -> Date {
        guard let date = n.fireDate else { return Date() }
        guard let zone = n.timeZone else { return date }
        var from = Calendar(identifier: .gregorian)
        from.timeZone = zone
        var to = Calendar(identifier: .gregorian)
        to.timeZone = .current
        let parts = from.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
        return to.date(from: parts) ?? date
    }

    static func schedule(_ n: UILocalNotification, now: Bool = false) {
        if n.fireDate == nil, n.region != nil, !now {
            _DocumentPlatform.log("UILocalNotification: region triggers aren't supported on Android; not scheduled")
            return
        }
        guard let service else {
            _DocumentPlatform.log("local notifications need AndroidKit's NotificationBridge (hasCode=\"true\")")
            return
        }
        // iOS schedules a copy, so scheduling one object again (say with a new fire date) adds another
        // notification rather than replacing the first, and presenting it now leaves its scheduled one alone.
        // The copy keeps the object's identifier the first time, so cancelling the object cancels it.
        var payload = n._payload
        let stored = store
        var identifier = n._identifier
        if now || stored[identifier] != nil {
            identifier = UUID().uuidString
            payload["id"] = identifier
        }
        let json = String(decoding: (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8), as: UTF8.self)
        let date = now ? Date() : fireDate(n)
        let request = LocalNotificationRequest(identifier: identifier, title: n.alertTitle, body: n.alertBody,
                                               fireDate: date.timeIntervalSince1970, repeatInterval: now ? 0 : n.repeatInterval.rawValue,
                                               playsSound: n.soundName != nil, payload: json)
        guard service.schedule(request) else { return }
        if !now { store[identifier] = json }
    }

    /// A notification's contents without its identifier, to match copies as iOS's `isEqual:` does.
    private static func contentKey(_ payload: [String: Any]) -> String? {
        var p = payload
        p["id"] = nil
        guard let data = try? JSONSerialization.data(withJSONObject: p, options: [.sortedKeys]) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// Cancels the notification scheduled from this object (or a copy of it from `scheduledLocalNotifications`),
    /// and any other scheduled with the same contents.
    static func cancel(_ n: UILocalNotification) {
        let key = contentKey(n._payload)
        var ids: Set<String> = [n._identifier]
        for (id, json) in store {
            guard let p = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { continue }
            if key != nil, contentKey(p) == key { ids.insert(id) }
        }
        var kept = store
        for id in ids {
            service?.cancel(identifier: id)
            kept[id] = nil
        }
        store = kept
    }

    static func cancelAll() {
        for id in store.keys { service?.cancel(identifier: id) }
        store = [:]
    }

    /// The scheduled notifications that are still to fire (or repeat).
    static var scheduled: [UILocalNotification] {
        var kept = store
        var result: [UILocalNotification] = []
        for (id, json) in store.sorted(by: { $0.key < $1.key }) {
            guard let n = UILocalNotification._make(from: json) else { kept[id] = nil; continue }
            if n.repeatInterval.isEmpty, fireDate(n) < Date() { kept[id] = nil; continue }
            result.append(n)
        }
        if kept.count != store.count { store = kept }
        return result.sorted { fireDate($0) < fireDate($1) }
    }

    static func setScheduled(_ list: [UILocalNotification]?) {
        cancelAll()
        for n in list ?? [] { schedule(n) }
    }

    /// Calls the app delegate with a notification's payload.
    static func deliver(_ payload: String) {
        guard let app = UIApplication._shared, let n = UILocalNotification._make(from: payload) else { return }
        if n.repeatInterval.isEmpty { store[n._identifier] = nil }
        app.delegate?.application(app, didReceive: n)
    }

    /// The notification the user tapped to launch the app, for the launch options (taken once, so it isn't
    /// delivered again when the app becomes active: on iOS a cold launch gets it only in the launch options).
    static func takeLaunchNotification() -> UILocalNotification? {
        guard let payload = service?.takeOpenedNotification(), let n = UILocalNotification._make(from: payload) else { return nil }
        if n.repeatInterval.isEmpty { store[n._identifier] = nil }
        return n
    }

    static func applicationDidBecomeActive() {
        guard let service else { return }
        service.setAppActive(true)
        if let payload = service.takeOpenedNotification() { deliver(payload) }
    }

    static func applicationWillResignActive() {
        _DocumentPlatform.notifications?.setAppActive(false)
    }

    /// Asks for permission to post notifications; the app delegate gets the settings that were granted.
    static func register(_ requested: UIUserNotificationSettings) {
        let report: (Bool) -> Void = { granted in
            MainActor.assumeIsolated {
                let granted = granted ? requested : UIUserNotificationSettings(types: [], categories: requested.categories)
                settings = granted
                guard let app = UIApplication._shared else { return }
                app.delegate?.application(app, didRegister: granted)
            }
        }
        guard let service else {
            DispatchQueue.main.async { report(false) }
            return
        }
        service.requestAuthorization { granted in
            if Thread.isMainThread { report(granted) } else { DispatchQueue.main.async { report(granted) } }
        }
    }

    static var current: UIUserNotificationSettings? {
        guard let service = _DocumentPlatform.notifications else { return settings }
        if !service.areNotificationsEnabled { return UIUserNotificationSettings(types: [], categories: settings?.categories) }
        return settings ?? UIUserNotificationSettings(types: [.alert, .sound], categories: nil)
    }
}

/// The kinds of notification the app may show and its categories of actions.
@preconcurrency @MainActor open class UIUserNotificationSettings: NSObject {
    private var _types: UIUserNotificationType = []
    private var _categories: Set<UIUserNotificationCategory>?

    public convenience init(types: UIUserNotificationType, categories: Set<UIUserNotificationCategory>?) {
        self.init()
        _types = types
        _categories = categories
    }

    open var types: UIUserNotificationType { _types }
    open var categories: Set<UIUserNotificationCategory>? { _categories }

    // MARK: @generated stubs begin UIUserNotificationSettings
    // MARK: @generated stubs end
}

/// A group of actions for a notification category. Kept as data: Android's notifications here show no actions.
@preconcurrency @MainActor open class UIUserNotificationCategory: NSObject {
    var _identifier: String?
    var _actions: [UIUserNotificationActionContext: [UIUserNotificationAction]] = [:]

    public override init() { super.init() }

    public required init?(coder: NSCoder) {
        _identifier = coder.decodeObject(forKey: "identifier") as? String
        super.init()
    }

    open var identifier: String? { _identifier }

    @discardableResult open func actions(for context: UIUserNotificationActionContext) -> [UIUserNotificationAction]? {
        _actions[context] ?? (context == .minimal ? _actions[.default].map { Array($0.prefix(2)) } : nil)
    }

    // MARK: @generated stubs begin UIUserNotificationCategory
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIMutableUserNotificationCategory: UIUserNotificationCategory {
    open override var identifier: String? {
        get { _identifier }
        set { _identifier = newValue }
    }

    open func setActions(_ actions: [UIUserNotificationAction]?, for context: UIUserNotificationActionContext) {
        _actions[context] = actions
    }

    // MARK: @generated stubs begin UIMutableUserNotificationCategory
    // MARK: @generated stubs end
}

/// An action for a notification category. Kept as data.
@preconcurrency @MainActor open class UIUserNotificationAction: NSObject {
    var _identifier: String?
    var _title: String?
    var _behavior: UIUserNotificationActionBehavior = .default
    var _parameters: [AnyHashable: Any] = [:]
    var _activationMode: UIUserNotificationActivationMode = .foreground
    var _authenticationRequired = false
    var _destructive = false

    public override init() { super.init() }

    public required init?(coder: NSCoder) {
        _identifier = coder.decodeObject(forKey: "identifier") as? String
        _title = coder.decodeObject(forKey: "title") as? String
        super.init()
    }

    open var identifier: String? { _identifier }
    open var title: String? { _title }
    open var behavior: UIUserNotificationActionBehavior { _behavior }
    open var parameters: [AnyHashable: Any] { _parameters }
    open var activationMode: UIUserNotificationActivationMode { _activationMode }
    open var isAuthenticationRequired: Bool { _authenticationRequired }
    open var isDestructive: Bool { _destructive }

    // MARK: @generated stubs begin UIUserNotificationAction
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIMutableUserNotificationAction: UIUserNotificationAction {
    open override var identifier: String? { get { _identifier } set { _identifier = newValue } }
    open override var title: String? { get { _title } set { _title = newValue } }
    open override var behavior: UIUserNotificationActionBehavior { get { _behavior } set { _behavior = newValue } }
    open override var parameters: [AnyHashable: Any] { get { _parameters } set { _parameters = newValue } }
    open override var activationMode: UIUserNotificationActivationMode { get { _activationMode } set { _activationMode = newValue } }
    open override var isAuthenticationRequired: Bool { get { _authenticationRequired } set { _authenticationRequired = newValue } }
    open override var isDestructive: Bool { get { _destructive } set { _destructive = newValue } }

    // MARK: @generated stubs begin UIMutableUserNotificationAction
    // MARK: @generated stubs end
}

extension UNNotificationResponse {
    /// The scene the notification's response goes to: the app's foreground active scene (Android shows an
    /// app's notifications per app, not per window).
    @preconcurrency @MainActor public var targetScene: UIScene? {
        let scenes = UIApplication._shared?.connectedScenes ?? []
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}
