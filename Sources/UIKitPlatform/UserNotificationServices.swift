// The system notifications behind the UserNotifications module (UNUserNotificationCenter): scheduling, posting,
// actions, the delivered list and permission. Additive, like DocumentServices: a platform that has them adopts
// `UserNotificationServicesProviding` (NDKPlatform does, through AndroidKit's UserNotificationBridge.java).
//
// Everything crosses as JSON text, so the Java side can keep and post notifications while the app isn't running:
//
// - A schedule `spec` is an object with `id`, `title`, `subtitle`, `body`, `sound` (Boolean), `silent` (Boolean),
//   `badge` (number, absent for none), `category`, `thread`, `image` (a file path), `fire` (milliseconds since
//   1970; absent for location triggers), `interval` (milliseconds between repeats), `calendar` (an object with
//   `year`, `month`, `day`, `hour`, `minute`, `second` and `weekday` (1 = Sunday), for calendar repeats),
//   `geofence` (`latitude`, `longitude`, `radius` in metres, `entry`, `exit`, `repeats`) and `payload` (UserNotifications'
//   own JSON of the request, handed back unread).
// - A delivery is `{"payload": ..., "date": <ms>}`, and a response adds `"action"` (the action's identifier) and,
//   for a text input action, `"text"`.
// - Categories are an array of `{"id", "dismiss" (Boolean: send the dismiss action), "actions": [{"id", "title",
//   "foreground", "destructive", "text" (Boolean), "button", "placeholder"}]}`.

/// Android's notifications, for UNUserNotificationCenter.
public protocol UserNotificationService: AnyObject {
    /// Schedules a notification (replacing one with the same identifier), or posts it at once when its `fire` time
    /// has passed. Returns false when the system refused it (no alarm or location service, say).
    func schedule(spec: String) -> Bool
    /// Cancels scheduled notifications (their alarms and geofences); delivered ones stay.
    func cancelScheduled(identifiers: [String])
    /// Shows a notification now, whether or not the app is in front (a foreground presentation).
    func present(spec: String)
    /// The notifications on show, as a JSON array of deliveries.
    func deliveredNotifications() -> String
    /// Removes delivered notifications; nil removes all of the app's.
    func removeDelivered(identifiers: [String]?)
    /// Keeps the categories (JSON) where the system side finds them when it posts.
    func setCategories(_ json: String)
    /// 0 when the user hasn't been asked, 1 when notifications are off, 2 when they're allowed.
    var authorizationStatus: Int { get }
    /// Asks for `POST_NOTIFICATIONS` where it's a runtime permission; the completion gets whether notifications are allowed.
    func requestAuthorization(completion: @escaping (Bool) -> Void)
    /// Called with a delivery's JSON when one of the app's notifications comes due while the app is in front (it
    /// isn't shown then: the center asks its delegate).
    var onDeliverWhileActive: ((String) -> Void)? { get set }
    /// Called with a response's JSON when the user acts on a notification while the app runs.
    var onResponse: ((String) -> Void)? { get set }
    /// Whether the app is in the foreground, which decides between posting and delivering.
    func setAppActive(_ active: Bool)
    /// The responses that came while the app wasn't running or listening (the tap that opened the app among them),
    /// as JSON, once. A response of `{"settings": true}` means the system's notification settings opened the app.
    func takeResponses() -> [String]
    /// The identifiers of the requests that fired for the last time without the app hearing (a location trigger
    /// that doesn't repeat, firing while the app isn't in front), once. They're no longer pending.
    func takeFired() -> [String]
}

extension UserNotificationService {
    public func takeFired() -> [String] { [] }
}

/// A platform with system notifications.
public protocol UserNotificationServicesProviding: AnyObject {
    var userNotifications: (any UserNotificationService)? { get }
}

/// A notification service that takes precedence over the platform's, e.g. a fake in tests.
public enum UserNotificationServiceOverride {
    nonisolated(unsafe) public static var service: (any UserNotificationService)?

    /// The override, else the current platform's service.
    public static var current: (any UserNotificationService)? {
        service ?? (Platforms.current as? any UserNotificationServicesProviding)?.userNotifications
    }
}
