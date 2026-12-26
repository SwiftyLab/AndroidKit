import CoreLocation
import Foundation
import Testing
import UIKitPlatform
@testable import UserNotifications

// The notification center over a fake platform service, the value types, triggers, categories, and remote
// push translation. The center is one per process and keeps state in user defaults, so the suite runs serially
// and resets it before each test.

final class FakeNotificationService: UserNotificationService {
    var scheduled: [[String: Any]] = []
    var cancelled: [String] = []
    var presented: [[String: Any]] = []
    var delivered: [[String: Any]] = []
    var removedDelivered: [String]? = []
    var categories: [[String: Any]] = []
    var authorizationStatus = 0
    var grants = true
    var active = false
    var queuedResponses: [String] = []
    var onDeliverWhileActive: ((String) -> Void)?
    var onResponse: ((String) -> Void)?

    static func object(_ text: String) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    func schedule(spec: String) -> Bool {
        scheduled.append(Self.object(spec))
        return true
    }
    func cancelScheduled(identifiers: [String]) { cancelled += identifiers }
    func present(spec: String) { presented.append(Self.object(spec)) }
    func deliveredNotifications() -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: delivered), as: UTF8.self)
    }
    func removeDelivered(identifiers: [String]?) { removedDelivered = identifiers }
    func setCategories(_ json: String) {
        categories = ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]]) ?? []
    }
    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        authorizationStatus = grants ? 2 : 1
        completion(grants)
    }
    func setAppActive(_ active: Bool) { self.active = active }
    func takeResponses() -> [String] {
        defer { queuedResponses = [] }
        return queuedResponses
    }
    var fired: [String] = []
    func takeFired() -> [String] {
        defer { fired = [] }
        return fired
    }
}

/// Records what the center tells it, through the async forms of the delegate methods.
final class AsyncDelegate: UNUserNotificationCenterDelegate {
    var presentation: UNNotificationPresentationOptions = []
    var presented: [UNNotification] = []
    var responses: [UNNotificationResponse] = []
    var openedSettings: [UNNotification?] = []

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        presented.append(notification)
        return presentation
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        responses.append(response)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        openedSettings.append(notification)
    }
}

/// The completion handler forms.
final class HandlerDelegate: UNUserNotificationCenterDelegate {
    var presented = 0
    var responses: [String] = []

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        presented += 1
        completionHandler([.list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        responses.append(response.actionIdentifier)
        completionHandler()
    }
}

/// A circular region that reports entering only, as the tests' location triggers watch.
func entryCircle(latitude: Double, longitude: Double, radius: Double) -> CLCircularRegion {
    let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), radius: radius,
                                  identifier: "circle")
    region.notifyOnExit = false
    return region
}

/// A region subclass of AndroidKit's own shape: the center reads a geofence from its stored properties.
final class StoredCircle: CLRegion {
    struct Point { var latitude: Double; var longitude: Double }
    let center: Point
    let radius: Double

    init(latitude: Double, longitude: Double, radius: Double) {
        center = Point(latitude: latitude, longitude: longitude)
        self.radius = radius
        super.init()
        notifyOnExit = false
    }
}

/// A coder that holds nothing, as tests make responses with.
final class EmptyCoder: NSCoder {
    override var allowsKeyedCoding: Bool { true }
    override func decodeObject(forKey key: String) -> Any? { nil }
    override func decodeInteger(forKey key: String) -> Int { 0 }
    override func decodeBool(forKey key: String) -> Bool { false }
}

/// A response with an action identifier of the test's choosing.
final class StubResponse: UNNotificationResponse {
    private let identifier: String
    override var actionIdentifier: String { identifier }

    init(actionIdentifier: String) {
        identifier = actionIdentifier
        super.init(coder: EmptyCoder())!
    }

    required init?(coder: NSCoder) {
        identifier = UNNotificationDefaultActionIdentifier
        super.init(coder: coder)
    }
}

@MainActor
func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
}

func json(_ object: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
}

@MainActor @Suite(.serialized)
struct UserNotificationsTests {
    let center = UNUserNotificationCenter.current()
    let fake = FakeNotificationService()

    init() {
        for key in [UNUserNotificationCenter.pendingKey, UNUserNotificationCenter.categoriesKey, UNUserNotificationCenter.badgeKey,
                    UNUserNotificationCenter.providesSettingsKey, UNUserNotificationCenter.fireDatesKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        UserNotificationServiceOverride.service = fake
        UNLocationNotificationTrigger.proximityBackend = nil
        RemotePush.serviceExtension = nil
        RemotePush._remoteNotificationHandler = nil
        center.delegate = nil
        center._resetForTesting()
        center._applicationWillResignActive()
    }

    func content(_ title: String = "Title", body: String = "Body") -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        return c
    }

    // MARK: Values

    @Test func contentCopiesAreIndependentAndKeepTheirKind() throws {
        let c = content()
        c.subtitle = "Sub"
        c.badge = 3
        c.sound = .default
        c.userInfo = ["k": "v", "n": 2]
        c.categoryIdentifier = "cat"
        c.threadIdentifier = "thread"
        let frozen = try #require(c.copy() as? UNNotificationContent)
        #expect(!(frozen is UNMutableNotificationContent))
        let mutable = try #require(frozen.mutableCopy() as? UNMutableNotificationContent)
        mutable.title = "Changed"
        #expect(frozen.title == "Title")
        #expect(mutable.subtitle == "Sub" && mutable.badge == 3 && mutable.categoryIdentifier == "cat")
        #expect(mutable.userInfo["n"] as? Int == 2)
        #expect(mutable.sound == UNNotificationSound.default)

        let request = UNNotificationRequest(identifier: "r", content: c, trigger: nil)
        c.title = "Later"
        #expect(request.content.title == "Title")
    }

    @Test func notificationsDescribeThemselvesForLogging() {
        let request = UNNotificationRequest(identifier: "logged", content: content("Hello"), trigger: nil)
        let notification = UNNotification(date: Date(timeIntervalSince1970: 0), request: request)
        let response = UNNotificationResponse(notification: notification, actionIdentifier: "open")
        let args: [CVarArg] = [notification, response]
        let text = String(format: "%@ / %@", arguments: args)
        #expect(text.contains("logged"))
        #expect(text.contains("\"Hello\""))
        #expect(text.contains("actionIdentifier: open"))
    }

    @Test func responsesCanBeSubclassedWithAnEmptyCoder() {
        let response = StubResponse(actionIdentifier: UNNotificationDismissActionIdentifier)
        #expect(response.actionIdentifier == UNNotificationDismissActionIdentifier)
        #expect(response.notification.request.identifier == "")
        #expect(UNNotification(coder: EmptyCoder()) != nil)
    }

    @Test func attachmentsCheckTheirFile() throws {
        let missing = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("missing-\(UUID().uuidString).png")
        #expect(throws: UNError.self) { try UNNotificationAttachment(identifier: "a", url: missing) }
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("attach-\(UUID().uuidString).png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: file)
        let attachment = try UNNotificationAttachment(identifier: "img", url: file, options: nil)
        #expect(attachment.type == "public.png")
        let text = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("attach-\(UUID().uuidString).txt")
        try Data("hi".utf8).write(to: text)
        do {
            _ = try UNNotificationAttachment(identifier: "t", url: text)
            Issue.record("a text file isn't an attachment")
        } catch let error as UNError {
            #expect(error.code == .attachmentUnrecognizedType)
        }
    }

    // MARK: Triggers

    @Test func timeIntervalTriggersCountFromWhenTheyStart() throws {
        let start = Date().addingTimeInterval(-150)
        let once = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false, start: start)
        #expect(abs(try #require(once.nextTriggerDate()).timeIntervalSince(start.addingTimeInterval(60))) < 0.001)
        let repeating = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: true, start: start)
        let next = try #require(repeating.nextTriggerDate())
        #expect(abs(next.timeIntervalSince(start.addingTimeInterval(180))) < 0.001)
    }

    @Test func calendarTriggersZeroTheSmallerUnits() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let from = calendar.date(from: DateComponents(year: 2030, month: 5, day: 10, hour: 10, minute: 15, second: 20))!
        var nine = DateComponents(hour: 9)
        nine.calendar = calendar
        nine.timeZone = calendar.timeZone
        let daily = try #require(UNCalendarNotificationTrigger(dateMatching: nine, repeats: true)._nextDate(after: from))
        #expect(calendar.dateComponents([.day, .hour, .minute, .second], from: daily) == DateComponents(day: 11, hour: 9, minute: 0, second: 0))

        var halfPast = DateComponents(minute: 30)
        halfPast.calendar = calendar
        halfPast.timeZone = calendar.timeZone
        let hourly = try #require(UNCalendarNotificationTrigger(dateMatching: halfPast, repeats: true)._nextDate(after: from))
        #expect(calendar.dateComponents([.hour, .minute, .second], from: hourly) == DateComponents(hour: 10, minute: 30, second: 0))

        var monday = DateComponents(hour: 8, weekday: 2)
        monday.calendar = calendar
        monday.timeZone = calendar.timeZone
        let weekly = try #require(UNCalendarNotificationTrigger(dateMatching: monday, repeats: true)._nextDate(after: from))
        #expect(calendar.component(.weekday, from: weekly) == 2)
        #expect(calendar.dateComponents([.hour, .minute], from: weekly) == DateComponents(hour: 8, minute: 0))
    }

    @Test func locationTriggersReadTheRegionsCircle() throws {
        let region = entryCircle(latitude: 51.5, longitude: -0.12, radius: 250)
        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
        let fence = try #require(trigger._geofence)
        #expect(fence == UNGeofence(latitude: 51.5, longitude: -0.12, radius: 250, notifyOnEntry: true, notifyOnExit: false))
        #expect(UNLocationNotificationTrigger.geofence(of: StoredCircle(latitude: 51.5, longitude: -0.12, radius: 250)) == fence)
        #expect(UNLocationNotificationTrigger.geofence(of: CLRegion()) == nil)
    }

    // MARK: Center

    @Test func addingSchedulesWithThePlatformAndListsPending() async throws {
        let c = content()
        c.subtitle = "Sub"
        c.badge = 4
        c.sound = .default
        c.categoryIdentifier = "reminder"
        c.threadIdentifier = "group"
        c.userInfo = ["id": 7]
        try await center.add(UNNotificationRequest(identifier: "later", content: c,
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 120, repeats: true)))
        var daily = DateComponents()
        daily.hour = 9
        try await center.add(UNNotificationRequest(identifier: "daily", content: content(),
                                                   trigger: UNCalendarNotificationTrigger(dateMatching: daily, repeats: true)))

        #expect(fake.scheduled.count == 2)
        let spec = try #require(fake.scheduled.first)
        #expect(spec["id"] as? String == "later")
        #expect(spec["title"] as? String == "Title" && spec["subtitle"] as? String == "Sub" && spec["body"] as? String == "Body")
        #expect(spec["badge"] as? Int == 4 && spec["sound"] as? Bool == true && spec["silent"] as? Bool == false)
        #expect(spec["category"] as? String == "reminder" && spec["thread"] as? String == "group")
        #expect(spec["interval"] as? Int == 120_000)
        let fire = try #require(spec["fire"] as? Double)
        #expect(abs(fire / 1000 - Date().addingTimeInterval(120).timeIntervalSince1970) < 5)
        #expect((fake.scheduled[1]["calendar"] as? [String: Any])?["hour"] as? Int == 9)

        let pending = await center.pendingNotificationRequests()
        #expect(pending.map(\.identifier) == ["daily", "later"])
        let later = try #require(pending.last)
        #expect(later.content.userInfo["id"] as? Int == 7)
        #expect((later.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 120)

        center.removePendingNotificationRequests(withIdentifiers: ["later"])
        await waitUntil { !fake.cancelled.isEmpty }
        #expect(fake.cancelled == ["later"])
        #expect(await center.pendingNotificationRequests().map(\.identifier) == ["daily"])
        center.removeAllPendingNotificationRequests()
        #expect(await center.pendingNotificationRequests().isEmpty)
    }

    @Test func pendingRequestsSurviveARelaunch() async throws {
        try await center.add(UNNotificationRequest(identifier: "kept", content: content("Kept"),
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)))
        center._resetForTesting()
        let pending = await center.pendingNotificationRequests()
        #expect(pending.first?.content.title == "Kept")
    }

    @Test func passedRequestsLeaveThePendingList() async throws {
        try await center.add(UNNotificationRequest(identifier: "soon", content: content(),
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.05, repeats: false)))
        // Waits for it to fire rather than guessing how long that takes on a loaded machine.
        let deadline = Date().addingTimeInterval(10)
        while await !center.pendingNotificationRequests().isEmpty && Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(await center.pendingNotificationRequests().isEmpty)
    }

    @Test func locationRequestsCarryTheirGeofence() async throws {
        let region = entryCircle(latitude: 40.7, longitude: -74, radius: 100)
        try await center.add(UNNotificationRequest(identifier: "near", content: content(),
                                                   trigger: UNLocationNotificationTrigger(region: region, repeats: true)))
        let fence = try #require(fake.scheduled.first?["geofence"] as? [String: Any])
        #expect(fence["latitude"] as? Double == 40.7 && fence["radius"] as? Double == 100)
        #expect(fence["entry"] as? Bool == true && fence["exit"] as? Bool == false && fence["repeats"] as? Bool == true)
        #expect(fake.scheduled.first?["fire"] == nil)
    }

    @Test func locationRequestsThePlatformFiredLeaveThePendingList() async throws {
        let region = entryCircle(latitude: 10, longitude: 20, radius: 50)
        try await center.add(UNNotificationRequest(identifier: "once", content: content(),
                                                   trigger: UNLocationNotificationTrigger(region: region, repeats: false)))
        try await center.add(UNNotificationRequest(identifier: "always", content: content(),
                                                   trigger: UNLocationNotificationTrigger(region: region, repeats: true)))
        #expect(await center.pendingNotificationRequests().map(\.identifier) == ["always", "once"])
        fake.fired = ["once", "always"]
        #expect(await center.pendingNotificationRequests().map(\.identifier) == ["always"])
        #expect(fake.fired.isEmpty)
    }

    @Test func aReusedTriggerDoesntMoveEarlierRequests() async throws {
        // Long enough that the second can't fire before it's checked, however slow the machine (TSan); the wait for
        // the first is for it to have fired, not a guess at how long that takes.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        try await center.add(UNNotificationRequest(identifier: "first", content: content(), trigger: trigger))
        let deadline = Date().addingTimeInterval(10)
        while await !center.pendingNotificationRequests().isEmpty && Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(await center.pendingNotificationRequests().isEmpty)
        try await center.add(UNNotificationRequest(identifier: "second", content: content(), trigger: trigger))
        // The first has fired; adding the second with the same trigger object doesn't bring it back.
        #expect(await center.pendingNotificationRequests().map(\.identifier) == ["second"])
    }

    @Test func storedAttachmentsArentCopiedAgain() async throws {
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("again-\(UUID().uuidString).png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: file)
        let c = content()
        c.attachments = [try UNNotificationAttachment(identifier: "img", url: file)]
        let first = try UNUserNotificationCenter.storingAttachments(UNNotificationRequest(identifier: "a", content: c, trigger: nil))
        let folders = try FileManager.default.contentsOfDirectory(atPath: UNUserNotificationCenter.attachmentsDirectory.path).count
        let second = try UNUserNotificationCenter.storingAttachments(first)
        #expect(second.content.attachments.first?.url == first.content.attachments.first?.url)
        #expect(try FileManager.default.contentsOfDirectory(atPath: UNUserNotificationCenter.attachmentsDirectory.path).count == folders)
    }

    @Test func aProximityBackendReplacesThePlatforms() async throws {
        final class Backend: UNProximityBackend {
            var watched: [String: UNGeofence] = [:]
            func startMonitoring(requestIdentifier: String, geofence: UNGeofence, repeats: Bool) -> Bool {
                watched[requestIdentifier] = geofence
                return true
            }
            func stopMonitoring(requestIdentifiers: [String]) { for id in requestIdentifiers { watched[id] = nil } }
        }
        let backend = Backend()
        UNLocationNotificationTrigger.proximityBackend = backend
        defer { UNLocationNotificationTrigger.proximityBackend = nil }
        try await center.add(UNNotificationRequest(identifier: "fence", content: content("Arrived"),
                                                   trigger: UNLocationNotificationTrigger(region: entryCircle(latitude: 1, longitude: 2, radius: 3), repeats: false)))
        #expect(fake.scheduled.isEmpty)
        #expect(backend.watched["fence"]?.radius == 3)
        center.proximityTriggered(requestIdentifier: "fence")
        await waitUntil { !fake.presented.isEmpty }
        #expect(fake.presented.first?["title"] as? String == "Arrived")
        #expect(await center.pendingNotificationRequests().isEmpty)
    }

    @Test func attachmentsAreCopiedIntoTheCentersFolder() async throws {
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("photo-\(UUID().uuidString).jpg")
        try Data([0xFF, 0xD8, 0xFF]).write(to: file)
        let c = content()
        c.attachments = [try UNNotificationAttachment(identifier: "photo", url: file)]
        try await center.add(UNNotificationRequest(identifier: "pic", content: c,
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 300, repeats: false)))
        let image = try #require(fake.scheduled.first?["image"] as? String)
        #expect(image != file.path && image.hasPrefix(UNUserNotificationCenter.attachmentsDirectory.path))
        #expect(FileManager.default.fileExists(atPath: image) && FileManager.default.fileExists(atPath: file.path))
    }

    @Test func impossibleCalendarTriggersFail() async {
        var never = DateComponents()
        never.year = 2001
        do {
            try await center.add(UNNotificationRequest(identifier: "never", content: content(),
                                                       trigger: UNCalendarNotificationTrigger(dateMatching: never, repeats: false)))
            Issue.record("Expected an error")
        } catch {
            #expect((error as? UNError)?.code == .notificationInvalidNoDate)
        }
    }

    @Test func categoriesReachThePlatformAsActions() async throws {
        let open = UNNotificationAction(identifier: "open", title: "Open", options: .foreground)
        let reply = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Message")
        let chat = UNNotificationCategory(identifier: "chat", actions: [open, reply], intentIdentifiers: [], options: .customDismissAction)
        let plain = UNNotificationCategory(identifier: "plain", actions: [], intentIdentifiers: [])
        center.setNotificationCategories([chat, plain])
        let back = await center.notificationCategories()
        #expect(back == [chat, plain])
        let platform = try #require(fake.categories.first)
        #expect(platform["id"] as? String == "chat" && platform["dismiss"] as? Bool == true)
        let actions = try #require(platform["actions"] as? [[String: Any]])
        #expect(actions[0]["foreground"] as? Bool == true && actions[0]["text"] as? Bool == false)
        #expect(actions[1]["text"] as? Bool == true && actions[1]["placeholder"] as? String == "Message")
    }

    @Test func authorizationAndSettingsFollowThePlatform() async throws {
        #expect(await center.notificationSettings().authorizationStatus == .notDetermined)
        let granted = try await center.requestAuthorization(options: [.alert, .sound, .providesAppNotificationSettings])
        #expect(granted)
        let settings = await center.notificationSettings()
        #expect(settings.authorizationStatus == .authorized && settings.alertSetting == .enabled)
        #expect(settings.providesAppNotificationSettings)
        fake.authorizationStatus = 1
        #expect(await center.notificationSettings().authorizationStatus == .denied)
    }

    @Test func badgeCountsMustNotBeNegative() async throws {
        await #expect(throws: UNError.self) { try await center.setBadgeCount(-1) }
        try await center.setBadgeCount(5)
        #expect(center.badgeCount == 5)
        try await center.add(UNNotificationRequest(identifier: "b", content: content(),
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 100, repeats: false)))
        #expect(fake.scheduled.first?["badge"] as? Int == 5)
    }

    @Test func deliveredNotificationsComeFromThePlatform() async throws {
        let payload = json(["id": "shown", "content": ["title": "On screen"]])
        fake.delivered = [["payload": payload, "date": 1_000_000.0]]
        let delivered = await center.deliveredNotifications()
        #expect(delivered.first?.request.identifier == "shown")
        #expect(delivered.first?.request.content.title == "On screen")
        #expect(delivered.first?.date == Date(timeIntervalSince1970: 1000))
        center.removeDeliveredNotifications(withIdentifiers: ["shown"])
        await waitUntil { fake.removedDelivered == ["shown"] }
        #expect(fake.removedDelivered == ["shown"])
        center.removeAllDeliveredNotifications()
        await waitUntil { fake.removedDelivered == nil }
        #expect(fake.removedDelivered == nil)
    }

    // MARK: Delegate

    @Test func foregroundDeliveriesAskTheDelegate() async throws {
        let delegate = AsyncDelegate()
        delegate.presentation = [.banner, .sound]
        center.delegate = delegate
        _ = center.service
        let c = content("Now")
        c.sound = .default
        let request = UNNotificationRequest(identifier: "now", content: c, trigger: nil)
        fake.onDeliverWhileActive?(json(["payload": json(_UNCoding.requestJSON(request)), "date": 5000.0]))
        await waitUntil { !fake.presented.isEmpty }
        #expect(delegate.presented.first?.request.content.title == "Now")
        #expect(fake.presented.first?["sound"] as? Bool == true)

        delegate.presentation = []
        fake.onDeliverWhileActive?(json(["payload": json(_UNCoding.requestJSON(request)), "date": 6000.0]))
        await waitUntil { delegate.presented.count == 2 }
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(fake.presented.count == 1)
    }

    @Test func requestsWithoutTriggerGoToTheDelegateWhileActive() async throws {
        let delegate = HandlerDelegate()
        center.delegate = delegate
        center._applicationDidBecomeActive()
        try await center.add(UNNotificationRequest(identifier: "instant", content: content(), trigger: nil))
        #expect(delegate.presented == 1)
        #expect(fake.presented.count == 1)
        #expect(fake.scheduled.isEmpty)
    }

    @Test func responsesReachTheDelegate() async throws {
        let delegate = AsyncDelegate()
        center.delegate = delegate
        _ = center.service
        let request = UNNotificationRequest(identifier: "tap", content: content(), trigger: nil)
        let payload = json(_UNCoding.requestJSON(request))
        fake.onResponse?(json(["payload": payload, "date": 1.0, "action": UNNotificationDefaultActionIdentifier]))
        fake.onResponse?(json(["payload": payload, "date": 1.0, "action": "reply", "text": "On my way"]))
        await waitUntil { delegate.responses.count == 2 }
        #expect(delegate.responses.first?.actionIdentifier == UNNotificationDefaultActionIdentifier)
        let typed = try #require(delegate.responses.last as? UNTextInputNotificationResponse)
        #expect(typed.userText == "On my way" && typed.actionIdentifier == "reply")
        #expect(typed.notification.request.identifier == "tap")

        fake.onResponse?(json(["settings": true]))
        await waitUntil { !delegate.openedSettings.isEmpty }
        #expect(delegate.openedSettings.count == 1)
    }

    @Test func responsesWaitForADelegate() async throws {
        let request = UNNotificationRequest(identifier: "cold", content: content(), trigger: nil)
        fake.queuedResponses = [json(["payload": json(_UNCoding.requestJSON(request)), "date": 1.0, "action": "later"])]
        center._applicationDidBecomeActive()
        let delegate = HandlerDelegate()
        center.delegate = delegate
        await waitUntil { !delegate.responses.isEmpty }
        #expect(delegate.responses == ["later"])
        #expect(fake.active)
    }

    // MARK: Remote push

    @Test func dataMessagesBecomeAPNsUserInfo() throws {
        let message = RemotePushMessage(data: [
            "title": "Parcel shipped", "body": "Arrives tomorrow", "subtitle": "Now", "badge": "2", "sound": "default",
            "category": "shipping", "thread_id": "orders", "mutable_content": "1", "content-available": "true",
            "itemId": "42", "details": "{\"kind\":\"x\",\"n\":3}", "tags": "[\"a\",\"b\"]",
            "google.message_id": "0:1", "gcm.n.e": "1", "from": "123", "collapse_key": "k",
        ])
        let info = RemotePush.userInfo(from: message)
        let aps = try #require(info["aps"] as? [String: Any])
        let alert = try #require(aps["alert"] as? [String: Any])
        #expect(alert["title"] as? String == "Parcel shipped" && alert["body"] as? String == "Arrives tomorrow" && alert["subtitle"] as? String == "Now")
        #expect(aps["badge"] as? Int == 2 && aps["sound"] as? String == "default" && aps["category"] as? String == "shipping")
        #expect(aps["thread-id"] as? String == "orders" && aps["mutable-content"] as? Int == 1 && aps["content-available"] as? Int == 1)
        #expect(info["itemId"] as? String == "42")
        #expect((info["details"] as? [String: Any])?["n"] as? Int == 3)
        #expect((info["tags"] as? [String]) == ["a", "b"])
        #expect(info.keys.count == 4)
        #expect(info["from"] == nil && info["google.message_id"] == nil)
    }

    @Test func anAPSValueIsTakenAsItIs() throws {
        let aps = "{\"alert\":\"Hi\",\"badge\":1,\"sound\":{\"name\":\"bell.caf\",\"critical\":1,\"volume\":0.5}}"
        let info = RemotePush.userInfo(from: RemotePushMessage(data: ["aps": aps, "extra": "1"],
                                                               notification: .init(title: "Ignored")))
        #expect((info["aps"] as? [String: Any])?["alert"] as? String == "Hi")
        let content = RemotePush.content(fromUserInfo: info)
        #expect(content.body == "Hi" && content.title == "" && content.badge == 1)
        #expect(content.sound == UNNotificationSound.criticalSoundNamed(UNNotificationSoundName("bell.caf"), withAudioVolume: 0.5))
        #expect(content.userInfo["extra"] as? String == "1")
    }

    @Test func theNotificationPartFillsIn() throws {
        let info = RemotePush.userInfo(from: RemotePushMessage(data: ["k": "v"],
                                                               notification: .init(title: "T", body: "B", sound: "s", tag: "g", clickAction: "c")))
        let content = RemotePush.content(fromUserInfo: info)
        #expect(content.title == "T" && content.body == "B" && content.threadIdentifier == "g" && content.categoryIdentifier == "c")
        #expect(content.sound == UNNotificationSound(named: UNNotificationSoundName("s")))
    }

    @Test func remotePushesShowThroughTheServiceExtension() async throws {
        final class Rewriter: UNNotificationServiceExtension {
            override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
                let changed = request.content.mutableCopy() as! UNMutableNotificationContent
                changed.title = "[\(changed.title)]"
                contentHandler(changed)
            }
        }
        RemotePush.serviceExtension = { Rewriter() }
        var delegateHeard: [AnyHashable: Any]?
        RemotePush._remoteNotificationHandler = { info, done in
            delegateHeard = info
            done()
        }
        // Shown either way: directly while the app is in the background, through the delegate while it's in front.
        let delegate = AsyncDelegate()
        delegate.presentation = [.banner]
        center.delegate = delegate
        _ = center.service
        RemotePush.receive(RemotePushMessage(data: ["title": "Hello", "mutable-content": "1", "content-available": "1"], messageID: "m1"))
        await waitUntil { !fake.presented.isEmpty }
        #expect(fake.presented.first?["title"] as? String == "[Hello]")
        #expect(fake.presented.first?["id"] as? String == "m1")
        #expect(delegateHeard?["aps"] != nil)
        let payload = try #require(fake.presented.first?["payload"] as? String)
        #expect(payload.contains("\"push\""))
    }

    @Test func aPushsBadgeFollowsThePresentationInFront() async throws {
        let delegate = AsyncDelegate()
        center.delegate = delegate
        try await center.setBadgeCount(0)
        RemotePush.receive(RemotePushMessage(data: ["badge": "4"]))
        await waitUntil { center.badgeCount == 4 }
        #expect(center.badgeCount == 4)
        #expect(fake.presented.isEmpty)

        center._applicationDidBecomeActive()
        RemotePush.receive(RemotePushMessage(data: ["title": "Hi", "badge": "6"]))
        await waitUntil { delegate.presented.count == 1 }
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(center.badgeCount == 4)

        delegate.presentation = [.badge]
        RemotePush.receive(RemotePushMessage(data: ["badge": "7"]))
        await waitUntil { center.badgeCount == 7 }
        #expect(center.badgeCount == 7)
        #expect(delegate.presented.count == 2)
        #expect(fake.presented.isEmpty)
    }

    @Test func silentPushesOnlyReachTheAppDelegate() async throws {
        var heard = 0
        RemotePush._remoteNotificationHandler = { _, done in
            heard += 1
            done()
        }
        RemotePush.receive(RemotePushMessage(data: ["content_available": "1", "sync": "all"]))
        await waitUntil { heard == 1 }
        #expect(heard == 1)
        #expect(fake.presented.isEmpty)
    }
}
