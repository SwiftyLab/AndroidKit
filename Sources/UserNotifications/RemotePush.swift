import Foundation

// Remote notifications. Android delivers push through a push service's SDK: a `RemotePushProvider` connects one.
// The default, `FirebaseRemotePushProvider`, uses Firebase Cloud Messaging when the app depends on its library. A
// provider registers for a token, and hands each message it gets to `RemotePush.receive(_:)`, which turns it into an
// APNs-style user info dictionary, tells the app delegate
// (`application(_:didReceiveRemoteNotification:fetchCompletionHandler:)`), runs the service extension for
// `mutable-content`, and shows the alert through the notification center.

/// Changes a remote notification's content before it shows (for `mutable-content` pushes): register a factory in
/// `RemotePush.serviceExtension`. It runs in the app's process, not in an extension.
open class UNNotificationServiceExtension: NSObject {
    public override init() { super.init() }

    /// Call the handler with the content to show, within `RemotePush.serviceExtensionTimeLimit` seconds. By
    /// default, the request's own content.
    open func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        contentHandler(request.content)
    }

    /// The time limit is up: call the content handler now with the best content you have.
    open func serviceExtensionTimeWillExpire() {}
}

/// A message from the push service, as its SDK gives it (FCM's `RemoteMessage`): the data, and the notification
/// part when the message has one.
public struct RemotePushMessage: Sendable {
    /// The notification part of a message (FCM's `RemoteMessage.Notification`).
    public struct Notification: Hashable, Sendable {
        public var title: String?
        public var body: String?
        public var sound: String?
        /// Messages with the same tag replace each other; it becomes the `thread-id`.
        public var tag: String?
        /// Becomes the `category`.
        public var clickAction: String?

        public init(title: String? = nil, body: String? = nil, sound: String? = nil, tag: String? = nil, clickAction: String? = nil) {
            self.title = title
            self.body = body
            self.sound = sound
            self.tag = tag
            self.clickAction = clickAction
        }
    }

    public var data: [String: String]
    public var notification: Notification?
    /// The notification request's identifier when set; otherwise a new UUID.
    public var messageID: String?

    public init(data: [String: String], notification: Notification? = nil, messageID: String? = nil) {
        self.data = data
        self.notification = notification
        self.messageID = messageID
    }
}

/// A push service: FCM, say, through its Android SDK.
public protocol RemotePushProvider: AnyObject {
    /// Gets the device's push token (FCM's registration token as UTF-8 bytes, say) or fails. Called on the main thread;
    /// call the completion on any thread.
    func register(completion: @escaping (Result<Data, any Error>) -> Void)
    func unregister()
}

/// Where remote notifications come in.
public enum RemotePush {
    /// The push service `UIApplication.registerForRemoteNotifications()` uses: `FirebaseRemotePushProvider` by
    /// default. Without one, registering fails.
    nonisolated(unsafe) public static var provider: (any RemotePushProvider)? = FirebaseRemotePushProvider()

    /// Makes the extension that changes `mutable-content` notifications before they show.
    nonisolated(unsafe) public static var serviceExtension: (() -> UNNotificationServiceExtension)?

    /// How long the service extension has before `serviceExtensionTimeWillExpire()` (30 seconds, as on iOS).
    nonisolated(unsafe) public static var serviceExtensionTimeLimit: TimeInterval = 30

    /// UIKit's hook: tells the app delegate, and calls the completion when it's done.
    nonisolated(unsafe) package static var _remoteNotificationHandler: (([AnyHashable: Any], @escaping () -> Void) -> Void)?

    /// Data keys the push service adds for itself, left out of the user info.
    static func isServiceKey(_ key: String) -> Bool {
        key.hasPrefix("google.") || key.hasPrefix("gcm.") || ["from", "collapse_key", "message_type"].contains(key)
    }

    /// Turns a push service message into the user info an APNs push would have:
    ///
    /// - An `aps` data value holding a JSON object is taken as the `aps` dictionary as it is.
    /// - Otherwise `aps` is built from these data keys, which are then left out of the custom keys: `title`,
    ///   `subtitle` and `body` (the `alert` dictionary, falling back to the notification part's title and body),
    ///   `badge` (a number), `sound` (else the notification part's), `category` or `click_action` (else the
    ///   notification part's click action), `thread-id` or `thread_id` (else the notification part's tag),
    ///   `mutable-content` or `mutable_content` and `content-available` or `content_available` (`1` or `true` give
    ///   `1`), `interruption-level`, `relevance-score` and `target-content-id`.
    /// - Every other key is a custom key at the top level. A value holding a JSON object or array becomes that
    ///   object or array; other values stay strings.
    /// - The push service's own keys (`google.*`, `gcm.*`, `from`, `collapse_key`, `message_type`) are dropped.
    public static func userInfo(from message: RemotePushMessage) -> [AnyHashable: Any] {
        var data = message.data.filter { !isServiceKey($0.key) }
        var userInfo: [AnyHashable: Any] = [:]
        func take(_ keys: String...) -> String? {
            for key in keys { if let value = data.removeValue(forKey: key) { return value } }
            return nil
        }
        func flag(_ text: String?) -> Bool { ["1", "true", "yes"].contains(text?.lowercased() ?? "") }

        if let raw = data["aps"], let aps = jsonValue(raw) as? [String: Any] {
            data["aps"] = nil
            userInfo["aps"] = aps
        } else {
            var aps: [String: Any] = [:]
            var alert: [String: Any] = [:]
            if let title = take("title") ?? message.notification?.title { alert["title"] = title }
            if let subtitle = take("subtitle") { alert["subtitle"] = subtitle }
            if let body = take("body") ?? message.notification?.body { alert["body"] = body }
            if !alert.isEmpty { aps["alert"] = alert }
            if let badge = take("badge") { aps["badge"] = Int(badge.trimmingCharacters(in: .whitespaces)) ?? 0 }
            if let sound = take("sound") ?? message.notification?.sound { aps["sound"] = sound }
            if let category = take("category", "click_action") ?? message.notification?.clickAction { aps["category"] = category }
            if let thread = take("thread-id", "thread_id") ?? message.notification?.tag { aps["thread-id"] = thread }
            if flag(take("mutable-content", "mutable_content")) { aps["mutable-content"] = 1 }
            if flag(take("content-available", "content_available")) { aps["content-available"] = 1 }
            if let level = take("interruption-level") { aps["interruption-level"] = level }
            if let score = take("relevance-score"), let value = Double(score) { aps["relevance-score"] = value }
            if let target = take("target-content-id") { aps["target-content-id"] = target }
            userInfo["aps"] = aps
        }
        for (key, value) in data { userInfo[key] = jsonValue(value) ?? value }
        return userInfo
    }

    /// A JSON object or array in the text, else nil.
    static func jsonValue(_ text: String) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{") || trimmed.hasPrefix("[") else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))
    }

    /// The content an APNs-style user info shows: the `aps` alert (a string is the body), badge, sound, category,
    /// thread, interruption level, relevance and target content identifier, with the whole dictionary as user info.
    public static func content(fromUserInfo userInfo: [AnyHashable: Any]) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.userInfo = userInfo
        guard let aps = userInfo["aps"] as? [String: Any] else { return content }
        switch aps["alert"] {
        case let text as String:
            content.body = text
        case let alert as [String: Any]:
            content.title = (alert["title"] as? String) ?? ""
            content.subtitle = (alert["subtitle"] as? String) ?? ""
            content.body = (alert["body"] as? String) ?? ""
        default:
            break
        }
        if let badge = number(aps["badge"]) { content.badge = NSNumber(value: Int(badge)) }
        switch aps["sound"] {
        case let name as String:
            content.sound = name == "default" || name.isEmpty ? .default : UNNotificationSound(named: UNNotificationSoundName(name))
        case let sound as [String: Any]:
            let name = (sound["name"] as? String) ?? "default"
            let volume = Float(number(sound["volume"]) ?? 1)
            if number(sound["critical"]) == 1 {
                content.sound = name == "default" ? .defaultCriticalSound(withAudioVolume: volume)
                    : .criticalSoundNamed(UNNotificationSoundName(name), withAudioVolume: volume)
            } else {
                content.sound = name == "default" ? .default : UNNotificationSound(named: UNNotificationSoundName(name))
            }
        default:
            break
        }
        content.categoryIdentifier = (aps["category"] as? String) ?? ""
        content.threadIdentifier = (aps["thread-id"] as? String) ?? ""
        content.targetContentIdentifier = aps["target-content-id"] as? String
        if let score = number(aps["relevance-score"]) { content.relevanceScore = score }
        switch aps["interruption-level"] as? String {
        case "passive": content.interruptionLevel = .passive
        case "time-sensitive": content.interruptionLevel = .timeSensitive
        case "critical": content.interruptionLevel = .critical
        default: break
        }
        return content
    }

    /// Shows a push as iOS does: in front, the center's delegate decides (its `.badge` sets the badge); otherwise
    /// the badge is set and the alert, if there is one, posted.
    static func deliver(_ request: UNNotificationRequest, visible: Bool) {
        let center = UNUserNotificationCenter.current()
        if center.isAppActive {
            center._present(UNNotification(date: Date(), request: request), badgeOnly: !visible)
            return
        }
        if let badge = request.content.badge { center.setBadgeCount(badge.intValue) }
        if visible { center._deliver(request, date: Date()) }
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as Int: Double(n)
        case let n as Double: n
        case let n as NSNumber: n.doubleValue
        case let s as String: Double(s)
        default: nil
        }
    }

    /// Hands a message from the push service to the app, on the main thread: the app delegate hears about it when
    /// the app is in front or the message has `content-available`; one with an alert, badge or sound is shown
    /// through the notification center (to its delegate's `willPresent` while the app is in front), after the
    /// service extension when it has `mutable-content`. The completion runs once the app delegate is done.
    public static func receive(_ message: RemotePushMessage, completion: (() -> Void)? = nil) {
        let userInfo = userInfo(from: message)
        let identifier = message.messageID ?? UUID().uuidString
        UNUserNotificationCenter._onMain { _receive(userInfo, identifier: identifier, completion: completion) }
    }

    static func _receive(_ userInfo: [AnyHashable: Any], identifier: String, completion: (() -> Void)?) {
        let center = UNUserNotificationCenter.current()
        let aps = (userInfo["aps"] as? [String: Any]) ?? [:]
        if number(aps["content-available"]) == 1 || center.isAppActive, let handler = _remoteNotificationHandler {
            handler(userInfo) { completion?() }
        } else {
            completion?()
        }
        let visible = aps["alert"] != nil || aps["sound"] != nil
        guard visible || number(aps["badge"]) != nil else { return }
        let request = UNNotificationRequest(identifier: identifier, content: content(fromUserInfo: userInfo), trigger: UNPushNotificationTrigger())
        guard visible, number(aps["mutable-content"]) == 1, let make = serviceExtension else {
            deliver(request, visible: visible)
            return
        }
        let ext = make()
        var shown = false
        let show: (UNNotificationContent) -> Void = { content in
            UNUserNotificationCenter._onMain {
                guard !shown else { return }
                shown = true
                let changed = UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
                deliver((try? UNUserNotificationCenter.storingAttachments(changed)) ?? changed, visible: true)
            }
        }
        ext.didReceive(request, withContentHandler: show)
        let limit = serviceExtensionTimeLimit
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) {
            guard !shown else { return }
            ext.serviceExtensionTimeWillExpire()
            // An extension that still hasn't answered shows the original, as iOS does.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { show(request.content) }
        }
    }
}
