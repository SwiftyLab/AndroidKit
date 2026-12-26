import Foundation
import UIKitPlatform

// The app's notification center, over the platform's UserNotificationService (UIKitPlatform; AndroidKit's
// UserNotificationBridge.java on Android). Pending requests and categories are kept in user defaults, so they
// survive relaunches; the platform keeps its own copy of what it needs to post while the app isn't running.

/// Hears about notifications that arrive while the app is in front and about the user's responses. Every method
/// is optional. Each one with a completion handler has an `async` form; implement either. The center calls them on
/// the main thread, and they're main-actor isolated, so a main-actor type (an app delegate, say) can conform in
/// Swift 6; a type that isn't isolated conforms as well.
public protocol UNUserNotificationCenterDelegate: AnyObject {
    /// A notification came due while the app is in front: return how to show it (nothing shows by default).
    @preconcurrency @MainActor func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                           withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void)
    @preconcurrency @MainActor func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions
    /// The user tapped a notification, chose one of its actions or dismissed it.
    @preconcurrency @MainActor func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                           withCompletionHandler completionHandler: @escaping () -> Void)
    @preconcurrency @MainActor func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async
    /// The system's notification settings for the app opened the app's own (see `providesAppNotificationSettings`).
    @preconcurrency @MainActor func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?)
}

extension UNUserNotificationCenterDelegate {
    @preconcurrency @MainActor public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                                  withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let call = _UNAsyncCall { await self.userNotificationCenter(center, willPresent: notification) }
        let done = _UNHandler(completionHandler)
        Task { @MainActor in done.run(await call.run()) }
    }

    @preconcurrency @MainActor public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }

    @preconcurrency @MainActor public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                                  withCompletionHandler completionHandler: @escaping () -> Void) {
        let call = _UNAsyncCall { await self.userNotificationCenter(center, didReceive: response) }
        let done = _UNHandler<Void> { _ in completionHandler() }
        Task { @MainActor in
            await call.run()
            done.run(())
        }
    }

    @preconcurrency @MainActor public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {}

    @preconcurrency @MainActor public func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {}
}

/// Carries a completion handler into a main-actor task.
struct _UNHandler<T>: @unchecked Sendable {
    let run: (T) -> Void
    init(_ run: @escaping (T) -> Void) { self.run = run }
}

/// Carries a delegate's async method into a main-actor task (the delegate needn't be `Sendable`).
struct _UNAsyncCall<T>: @unchecked Sendable {
    let run: () async -> T
    init(_ run: @escaping () async -> T) { self.run = run }
}

/// The app's notifications: permission, scheduling, the delivered list, categories and the badge. Thread-safe;
/// completion handlers run on the main queue.
open class UNUserNotificationCenter: NSObject, @unchecked Sendable {
    private static let shared = UNUserNotificationCenter()

    /// The app's center (there's one per app).
    open class func current() -> UNUserNotificationCenter { shared }

    static let pendingKey = "UserNotifications.pending"
    static let categoriesKey = "UserNotifications.categories"
    static let badgeKey = "UserNotifications.badge"
    static let providesSettingsKey = "UserNotifications.providesAppNotificationSettings"

    private let lock = NSLock()
    private weak var _delegate: (any UNUserNotificationCenterDelegate)?
    /// Requests added and still to fire, with the date each was added. Loaded from user defaults on first use.
    private var _pending: [String: UNNotificationRequest]?
    /// Responses that came before there was a delegate to give them to.
    private var _undeliveredResponses: [String] = []
    private weak var _installed: AnyObject?
    private var _appActive = false
    private var _warnedNoService = false

    private override init() { super.init() }

    /// Forgets what's in memory (as a relaunch would) and the installed service, for tests.
    func _resetForTesting() {
        lock.withLock {
            _pending = nil
            _undeliveredResponses = []
            _installed = nil
            _appActive = false
        }
        _responseQueue = []
        _responding = false
    }

    /// Set it before the app finishes launching to hear about the response that launched the app.
    open var delegate: (any UNUserNotificationCenterDelegate)? {
        get { lock.withLock { _delegate } }
        set {
            lock.withLock { _delegate = newValue }
            if newValue != nil { UNUserNotificationCenter._onMain { self._flushResponses() } }
        }
    }

    /// False: Android has no notification content extensions.
    open var supportsContentExtensions: Bool { false }

    // MARK: Platform

    /// The platform's service, with this center's callbacks installed on it.
    var service: (any UserNotificationService)? {
        guard let s = UserNotificationServiceOverride.current else { return nil }
        let fresh = lock.withLock { () -> Bool in
            guard _installed !== s else { return false }
            _installed = s
            return true
        }
        if fresh {
            s.onDeliverWhileActive = { [weak self] json in UNUserNotificationCenter._onMain { self?._handleDelivery(json) } }
            s.onResponse = { [weak self] json in UNUserNotificationCenter._onMain { self?._handleResponse(json) } }
            s.setCategories(_UNCoding.text(categoriesStore.map(\._platformJSON)))
            s.setAppActive(lock.withLock { _appActive })
        }
        return s
    }

    static func _onMain(_ body: @escaping () -> Void) {
        if Thread.isMainThread { body() } else { DispatchQueue.main.async(execute: body) }
    }

    private func warnNoService() {
        let warn = lock.withLock { () -> Bool in
            defer { _warnedNoService = true }
            return !_warnedNoService
        }
        if warn { Platforms.current?.log(.warning, "UserNotifications: no notification service (AndroidKit's UserNotificationBridge in the APK?); notifications won't show") }
    }

    private func log(_ message: String) { Platforms.current?.log(.warning, "UserNotifications: \(message)") }

    // MARK: Authorization

    /// Asks for permission to post notifications: Android 13's `POST_NOTIFICATIONS` dialog, once. The completion
    /// gets whether notifications are allowed (`granted`), and no error.
    open func requestAuthorization(options: UNAuthorizationOptions = [], completionHandler: @escaping (Bool, (any Error)?) -> Void) {
        UserDefaults.standard.set(options.contains(.providesAppNotificationSettings), forKey: Self.providesSettingsKey)
        UNUserNotificationCenter._onMain {
            guard let service = self.service else {
                self.warnNoService()
                DispatchQueue.main.async { completionHandler(false, nil) }
                return
            }
            service.requestAuthorization { granted in DispatchQueue.main.async { completionHandler(granted, nil) } }
        }
    }

    open func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool {
        let box = _UNBox<Bool>()
        return await withCheckedContinuation { continuation in
            box.continuation = continuation
            requestAuthorization(options: options) { granted, _ in box.continuation?.resume(returning: granted); box.continuation = nil }
        }
    }

    open func getNotificationSettings(completionHandler: @escaping (UNNotificationSettings) -> Void) {
        UNUserNotificationCenter._onMain {
            let settings = self._settings()
            DispatchQueue.main.async { completionHandler(settings) }
        }
    }

    open func notificationSettings() async -> UNNotificationSettings {
        await withCheckedContinuation { continuation in
            getNotificationSettings { continuation.resume(returning: $0) }
        }
    }

    func _settings() -> UNNotificationSettings {
        let status: UNAuthorizationStatus
        switch service?.authorizationStatus {
        case 2: status = .authorized
        case 0: status = .notDetermined
        default: status = .denied
        }
        return UNNotificationSettings(authorizationStatus: status,
                                      providesAppNotificationSettings: UserDefaults.standard.bool(forKey: Self.providesSettingsKey))
    }

    // MARK: Categories

    private var categoriesStore: Set<UNNotificationCategory> {
        guard let text = UserDefaults.standard.string(forKey: Self.categoriesKey),
              let array = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[String: Any]] else { return [] }
        return Set(array.compactMap(UNNotificationCategory._make))
    }

    /// Replaces the app's categories. Their actions become the buttons of notifications posted from now on.
    open func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        let sorted = categories.sorted { $0.identifier < $1.identifier }
        UserDefaults.standard.set(_UNCoding.text(sorted.map(\._json)), forKey: Self.categoriesKey)
        let platform = _UNCoding.text(sorted.map(\._platformJSON))
        UNUserNotificationCenter._onMain { self.service?.setCategories(platform) }
    }

    open func getNotificationCategories(completionHandler: @escaping (Set<UNNotificationCategory>) -> Void) {
        let categories = categoriesStore
        DispatchQueue.main.async { completionHandler(categories) }
    }

    open func notificationCategories() async -> Set<UNNotificationCategory> {
        await withCheckedContinuation { continuation in
            getNotificationCategories { continuation.resume(returning: $0) }
        }
    }

    // MARK: Pending requests

    private func loadPending() -> [String: UNNotificationRequest] {
        if let pending = _pending { return pending }
        var loaded: [String: UNNotificationRequest] = [:]
        for (id, text) in (UserDefaults.standard.dictionary(forKey: Self.pendingKey) as? [String: String]) ?? [:] {
            if let json = _UNCoding.object(text), let request = _UNCoding.request(json) { loaded[id] = request }
        }
        _pending = loaded
        return loaded
    }

    private func savePending(_ pending: [String: UNNotificationRequest]) {
        _pending = pending
        let fires = fireDates
        if fires.keys.contains(where: { pending[$0] == nil }) { fireDates = fires.filter { pending[$0.key] != nil } }
        UserDefaults.standard.set(pending.mapValues { _UNCoding.text(_UNCoding.requestJSON($0)) }, forKey: Self.pendingKey)
    }

    static let fireDatesKey = "UserNotifications.fireDates"

    /// When non-repeating calendar requests fire, by identifier (their triggers don't say once the date passed).
    private var fireDates: [String: Double] {
        get { (UserDefaults.standard.dictionary(forKey: Self.fireDatesKey) as? [String: Double]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.fireDatesKey) }
    }

    /// Schedules a request, replacing a pending one with the same identifier. A request without a trigger is
    /// delivered at once. Attachments are copied into the center's folder. The completion gets an error when the
    /// request can't be scheduled (a calendar trigger that never matches, an attachment that can't be copied).
    open func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (((any Error)?) -> Void)? = nil) {
        let finish: ((any Error)?) -> Void = { error in
            guard let completionHandler else { return }
            DispatchQueue.main.async { completionHandler(error) }
        }
        var stored: UNNotificationRequest
        do { stored = try Self.storingAttachments(request) } catch { finish(error); return }
        if let t = stored.trigger as? UNTimeIntervalNotificationTrigger {
            // Its own trigger, counting from now: the caller's may be reused for other requests.
            stored = UNNotificationRequest(identifier: stored.identifier, content: stored.content,
                                           trigger: UNTimeIntervalNotificationTrigger(timeInterval: t.timeInterval, repeats: t.repeats, start: Date()))
        }
        var fire: Date? = Date()
        switch stored.trigger {
        case let t as UNTimeIntervalNotificationTrigger:
            fire = t.nextTriggerDate()
        case let t as UNCalendarNotificationTrigger:
            guard let next = t.nextTriggerDate() else { finish(UNError(.notificationInvalidNoDate)); return }
            fire = next
            lock.withLock { fireDates[stored.identifier] = next.timeIntervalSince1970 }
        case is UNLocationNotificationTrigger:
            fire = nil
        default:
            break
        }
        let immediate = stored.trigger == nil || stored.trigger is UNPushNotificationTrigger
        if !immediate {
            lock.withLock {
                var pending = loadPending()
                pending[stored.identifier] = stored
                savePending(pending)
            }
        }
        UNUserNotificationCenter._onMain {
            if let location = stored.trigger as? UNLocationNotificationTrigger, let backend = UNLocationNotificationTrigger.proximityBackend {
                self.service?.cancelScheduled(identifiers: [stored.identifier])
                guard let fence = location._geofence else {
                    self.log("the region of location trigger \(stored.identifier) has no center and radius; it won't fire")
                    finish(nil)
                    return
                }
                if !backend.startMonitoring(requestIdentifier: stored.identifier, geofence: fence, repeats: location.repeats) {
                    self.log("the proximity backend couldn't watch the region of \(stored.identifier)")
                }
                finish(nil)
                return
            }
            if immediate && self.isAppActive {
                self._deliver(stored, date: Date())
                finish(nil)
                return
            }
            guard let service = self.service else {
                self.warnNoService()
                finish(nil)
                return
            }
            if stored.trigger is UNLocationNotificationTrigger, (stored.trigger as? UNLocationNotificationTrigger)?._geofence == nil {
                self.log("the region of location trigger \(stored.identifier) has no center and radius; it won't fire")
                finish(nil)
                return
            }
            if !service.schedule(spec: Self.platformSpec(stored, fire: fire)) {
                self.log("the system didn't schedule \(stored.identifier)")
            }
            finish(nil)
        }
    }

    open func add(_ request: UNNotificationRequest) async throws {
        let box = _UNBox<(any Error)?>()
        let error: (any Error)? = await withCheckedContinuation { continuation in
            box.continuation = continuation
            add(request) { error in box.continuation?.resume(returning: error); box.continuation = nil }
        }
        if let error { throw error }
    }

    open func getPendingNotificationRequests(completionHandler: @escaping ([UNNotificationRequest]) -> Void) {
        UNUserNotificationCenter._onMain {
            self._dropFired()
            let requests = self.pendingNow()
            DispatchQueue.main.async { completionHandler(requests) }
        }
    }

    /// Ends the requests the platform has fired for the last time without telling the center (a location trigger
    /// that fired while the app wasn't in front, say).
    func _dropFired() {
        guard let fired = service?.takeFired(), !fired.isEmpty else { return }
        lock.withLock {
            var pending = loadPending()
            var changed = false
            for id in fired where pending[id]?.trigger?.repeats == false {
                pending[id] = nil
                changed = true
            }
            if changed { savePending(pending) }
        }
    }

    open func pendingNotificationRequests() async -> [UNNotificationRequest] {
        await withCheckedContinuation { continuation in
            getPendingNotificationRequests { continuation.resume(returning: $0) }
        }
    }

    /// The pending requests, dropping those that have fired, by the order they were added (by identifier).
    func pendingNow() -> [UNNotificationRequest] {
        lock.withLock {
            var pending = loadPending()
            let now = Date()
            let fires = fireDates
            let fired = pending.values.filter { request in
                switch request.trigger {
                case let t as UNTimeIntervalNotificationTrigger: return !t.repeats && (t.nextTriggerDate() ?? now) <= now
                case let t as UNCalendarNotificationTrigger: return !t.repeats && (fires[request.identifier].map { $0 <= now.timeIntervalSince1970 } ?? false)
                default: return false
                }
            }
            if !fired.isEmpty {
                for request in fired { pending[request.identifier] = nil }
                savePending(pending)
            }
            return pending.values.sorted { $0.identifier < $1.identifier }
        }
    }

    open func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        lock.withLock {
            var pending = loadPending()
            for id in identifiers { pending[id] = nil }
            savePending(pending)
        }
        UNUserNotificationCenter._onMain {
            UNLocationNotificationTrigger.proximityBackend?.stopMonitoring(requestIdentifiers: identifiers)
            self.service?.cancelScheduled(identifiers: identifiers)
        }
    }

    open func removeAllPendingNotificationRequests() {
        let identifiers = lock.withLock { Array(loadPending().keys) }
        removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    // MARK: Delivered notifications

    open func getDeliveredNotifications(completionHandler: @escaping ([UNNotification]) -> Void) {
        UNUserNotificationCenter._onMain {
            let text = self.service?.deliveredNotifications() ?? "[]"
            let array = ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[String: Any]]) ?? []
            let notifications = array.compactMap(Self.notification(fromDelivery:)).sorted { $0.date < $1.date }
            DispatchQueue.main.async { completionHandler(notifications) }
        }
    }

    open func deliveredNotifications() async -> [UNNotification] {
        await withCheckedContinuation { continuation in
            getDeliveredNotifications { continuation.resume(returning: $0) }
        }
    }

    open func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter._onMain { self.service?.removeDelivered(identifiers: identifiers) }
    }

    open func removeAllDeliveredNotifications() {
        UNUserNotificationCenter._onMain { self.service?.removeDelivered(identifiers: nil) }
    }

    // MARK: Badge

    /// The badge count last set (Android's launchers show a dot, not a number).
    var badgeCount: Int { UserDefaults.standard.integer(forKey: Self.badgeKey) }

    /// UIKit's hook: keeps `UIApplication.applicationIconBadgeNumber` in step.
    nonisolated(unsafe) package static var _badgeCountChanged: ((Int) -> Void)?

    /// Keeps the count, which Android's launchers don't show (they draw a dot while notifications are on show).
    /// Notifications posted from now on carry it as their number when their content has no badge.
    open func setBadgeCount(_ newBadgeCount: Int, withCompletionHandler completionHandler: (((any Error)?) -> Void)? = nil) {
        guard newBadgeCount >= 0 else {
            if let completionHandler { DispatchQueue.main.async { completionHandler(UNError(.badgeInputInvalid)) } }
            return
        }
        UserDefaults.standard.set(newBadgeCount, forKey: Self.badgeKey)
        UNUserNotificationCenter._onMain {
            UNUserNotificationCenter._badgeCountChanged?(newBadgeCount)
            if let completionHandler { DispatchQueue.main.async { completionHandler(nil) } }
        }
    }

    open func setBadgeCount(_ newBadgeCount: Int) async throws {
        let box = _UNBox<(any Error)?>()
        let error: (any Error)? = await withCheckedContinuation { continuation in
            box.continuation = continuation
            setBadgeCount(newBadgeCount) { error in box.continuation?.resume(returning: error); box.continuation = nil }
        }
        if let error { throw error }
    }

    // MARK: Proximity

    /// For a `UNProximityBackend`: the geofence of a pending location request fired. Delivers the request (to the
    /// delegate while the app is in front, else as a notification) and, unless it repeats, ends it.
    open func proximityTriggered(requestIdentifier: String) {
        UNUserNotificationCenter._onMain {
            let request = self.lock.withLock { () -> UNNotificationRequest? in
                var pending = self.loadPending()
                guard let request = pending[requestIdentifier] else { return nil }
                if request.trigger?.repeats != true {
                    pending[requestIdentifier] = nil
                    self.savePending(pending)
                }
                return request
            }
            guard let request else { return }
            self._deliver(request, date: Date())
        }
    }

    // MARK: App lifecycle (UIKit calls these)

    var isAppActive: Bool { lock.withLock { _appActive } }

    /// The app came to the front: deliveries go to the delegate now, and the responses that came while it wasn't
    /// running (the tap that opened it among them) go to the delegate.
    package func _applicationDidBecomeActive() {
        lock.withLock { _appActive = true }
        guard let service else { return }
        service.setAppActive(true)
        _dropFired()
        for json in service.takeResponses() { _handleResponse(json) }
    }

    package func _applicationWillResignActive() {
        lock.withLock { _appActive = false }
        service?.setAppActive(false)
    }

    // MARK: Deliveries and responses

    static func notification(fromDelivery json: [String: Any]) -> UNNotification? {
        guard let text = json["payload"] as? String, let payload = _UNCoding.object(text), let request = _UNCoding.request(payload) else { return nil }
        let date = (json["date"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
        return UNNotification(date: date, request: request)
    }

    /// A request came due while the app is in front: asks the delegate how to show it.
    func _handleDelivery(_ text: String) {
        guard let json = _UNCoding.object(text), let notification = Self.notification(fromDelivery: json) else { return }
        _endIfDone(notification.request)
        _present(notification)
    }

    /// Delivers a request now: to the delegate while the app is in front, else as a notification.
    func _deliver(_ request: UNNotificationRequest, date: Date) {
        if isAppActive {
            _present(UNNotification(date: date, request: request))
        } else if let service {
            service.present(spec: Self.platformSpec(request, fire: date))
        } else {
            warnNoService()
        }
    }

    /// Asks the delegate how to show a notification that came while the app is in front. With `badgeOnly` (a
    /// push with only a badge) nothing shows whatever the delegate says; the badge is set if it says `.badge`.
    func _present(_ notification: UNNotification, badgeOnly: Bool = false) {
        guard let delegate else { return }
        MainActor.assumeIsolated {
            delegate.userNotificationCenter(self, willPresent: notification) { options in
                UNUserNotificationCenter._onMain { self._apply(options, to: notification, badgeOnly: badgeOnly) }
            }
        }
    }

    private func _apply(_ options: UNNotificationPresentationOptions, to notification: UNNotification, badgeOnly: Bool) {
        if options.contains(.badge), let badge = notification.request.content.badge { setBadgeCount(badge.intValue) }
        let shows = !options.intersection([.banner, .list, UNNotificationPresentationOptions(rawValue: 1 << 2), .sound]).isEmpty
        guard shows, !badgeOnly, let service else { return }
        service.present(spec: Self.platformSpec(notification.request, fire: notification.date, playsSound: options.contains(.sound)))
    }

    private func _endIfDone(_ request: UNNotificationRequest) {
        guard request.trigger?.repeats != true else { return }
        lock.withLock {
            var pending = loadPending()
            guard pending[request.identifier] != nil else { return }
            pending[request.identifier] = nil
            savePending(pending)
        }
    }

    /// The user acted on a notification: hands the response to the delegate (or keeps it until there is one).
    func _handleResponse(_ text: String) {
        guard let delegate else {
            lock.withLock { _undeliveredResponses.append(text) }
            return
        }
        guard let json = _UNCoding.object(text) else { return }
        if json["settings"] as? Bool == true {
            let notification = Self.notification(fromDelivery: json)
            MainActor.assumeIsolated { delegate.userNotificationCenter(self, openSettingsFor: notification) }
            return
        }
        guard let notification = Self.notification(fromDelivery: json) else { return }
        _endIfDone(notification.request)
        let action = (json["action"] as? String) ?? UNNotificationDefaultActionIdentifier
        let response: UNNotificationResponse
        if let typed = json["text"] as? String {
            response = UNTextInputNotificationResponse(notification: notification, actionIdentifier: action, userText: typed)
        } else {
            response = UNNotificationResponse(notification: notification, actionIdentifier: action)
        }
        _respond(response)
    }

    /// Responses waiting for the delegate to finish with the one before: they reach it one at a time, in order.
    private var _responseQueue: [UNNotificationResponse] = []
    private var _responding = false

    private func _respond(_ response: UNNotificationResponse) {
        _responseQueue.append(response)
        _nextResponse()
    }

    private func _nextResponse() {
        guard !_responding, !_responseQueue.isEmpty, let delegate else { return }
        _responding = true
        let response = _responseQueue.removeFirst()
        MainActor.assumeIsolated {
            delegate.userNotificationCenter(self, didReceive: response) {
                UNUserNotificationCenter._onMain {
                    self._responding = false
                    self._nextResponse()
                }
            }
        }
    }

    private func _flushResponses() {
        let queued = lock.withLock { () -> [String] in
            defer { _undeliveredResponses = [] }
            return _undeliveredResponses
        }
        for text in queued { _handleResponse(text) }
    }

    // MARK: Platform spec

    /// What the platform posts (see UserNotificationServices.swift in UIKitPlatform).
    static func platformSpec(_ request: UNNotificationRequest, fire: Date?, playsSound: Bool? = nil) -> String {
        let c = request.content
        var spec: [String: Any] = [
            "id": request.identifier, "title": c.title, "subtitle": c.subtitle, "body": c.body,
            "category": c.categoryIdentifier, "thread": c.threadIdentifier,
            "payload": _UNCoding.text(_UNCoding.requestJSON(request)),
        ]
        let sound = playsSound ?? (c.sound != nil)
        spec["sound"] = sound && c.interruptionLevel != .passive
        spec["silent"] = !sound || c.interruptionLevel == .passive
        if let badge = c.badge?.intValue {
            spec["badge"] = badge
        } else if UserDefaults.standard.object(forKey: badgeKey) != nil {
            spec["badge"] = UserDefaults.standard.integer(forKey: badgeKey)
        }
        if let image = c.attachments.first(where: \._isImage), image.url.isFileURL { spec["image"] = image.url.path }
        if let fire { spec["fire"] = Int64((fire.timeIntervalSince1970 * 1000).rounded()) }
        switch request.trigger {
        case let t as UNTimeIntervalNotificationTrigger where t.repeats:
            spec["interval"] = Int64((t.timeInterval * 1000).rounded())
        case let t as UNCalendarNotificationTrigger where t.repeats:
            var calendar: [String: Any] = [:]
            let c = t.dateComponents
            for (key, value) in [("year", c.year), ("month", c.month), ("day", c.day), ("hour", c.hour), ("minute", c.minute),
                                 ("second", c.second), ("weekday", c.weekday)] {
                if let value { calendar[key] = value }
            }
            if let zone = c.timeZone { calendar["timeZone"] = zone.identifier }
            spec["calendar"] = calendar
        case let t as UNLocationNotificationTrigger:
            if var fence = t._geofence?._json {
                fence["repeats"] = t.repeats
                spec["geofence"] = fence
            }
        default:
            break
        }
        return _UNCoding.text(spec)
    }

    // MARK: Attachments

    /// The folder attachments are copied into.
    static var attachmentsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("UserNotifications/Attachments", isDirectory: true)
    }

    /// The request with its attachments copied into the center's folder (as iOS moves them into its store).
    static func storingAttachments(_ request: UNNotificationRequest) throws -> UNNotificationRequest {
        let attachments = request.content.attachments
        guard !attachments.isEmpty else { return request }
        // Attachments already in the store stay where they are; the folder is made for the first one that isn't.
        guard attachments.contains(where: { !$0.url.path.hasPrefix(attachmentsDirectory.path) }) else {
            for attachment in attachments where !FileManager.default.fileExists(atPath: attachment.url.path) {
                throw UNError(.attachmentNotInDataStore)
            }
            return request
        }
        let folder = attachmentsDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var stored: [UNNotificationAttachment] = []
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (index, attachment) in attachments.enumerated() {
                guard FileManager.default.fileExists(atPath: attachment.url.path) else { throw UNError(.attachmentNotInDataStore) }
                if attachment.url.path.hasPrefix(attachmentsDirectory.path) {
                    stored.append(attachment)
                    continue
                }
                let target = folder.appendingPathComponent("\(index)-\(attachment.url.lastPathComponent)")
                try FileManager.default.copyItem(at: attachment.url, to: target)
                stored.append(UNNotificationAttachment(identifier: attachment.identifier, url: target, type: attachment.type))
            }
        } catch let error as UNError {
            throw error
        } catch {
            throw UNError(.attachmentMoveIntoDataStoreFailed)
        }
        let content = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content.attachments = stored
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
    }
}

/// Holds a continuation for a completion that might (wrongly) come twice.
final class _UNBox<T>: @unchecked Sendable {
    var continuation: CheckedContinuation<T, Never>?
}
