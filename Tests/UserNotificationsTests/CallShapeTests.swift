import CoreLocation
import Foundation
import Testing
import UserNotifications

// Code written the way iOS apps use UserNotifications, which must compile unchanged: a scheduling protocol the
// center conforms to, completion handler and async forms, delegates, categories, service extensions and casts.

protocol NotificationScheduling {
    func add(_ request: UNNotificationRequest) async throws
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func removePendingNotificationRequests(withIdentifiers: [String])
}

extension UNUserNotificationCenter: NotificationScheduling {}

protocol HasRequest {
    var request: UNNotificationRequest { get }
}

extension UNNotification: HasRequest {}

final class ShapeDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier { _ = response.notification.request.content.userInfo }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {}

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }
}

final class ShapeService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var best: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else {
            contentHandler(request.content)
            return
        }
        best = content
        handler = contentHandler
        content.categoryIdentifier = "edited"
        contentHandler(content)
    }

    override func serviceExtensionTimeWillExpire() {
        if let best, let handler { handler(best) }
    }
}

enum Shapes {
    static let options: UNAuthorizationOptions = [.alert, .sound, .badge, .providesAppNotificationSettings]

    static func clearBadge() {
        UNUserNotificationCenter.current().setBadgeCount(0)
    }

    static func register() {
        UNUserNotificationCenter.current().requestAuthorization(options: options) { granted, error in
            _ = (granted, error)
        }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional: break
            case .denied, .notDetermined, .ephemeral: break
            @unknown default: break
            }
        }
    }

    static func ask(_ center: UNUserNotificationCenter) async throws -> Bool {
        guard try await center.requestAuthorization(options: [.alert, .sound]) else { return false }
        return true
    }

    static func categories() async -> Set<UNNotificationCategory> {
        let open = UNNotificationAction(identifier: "open", title: "Open", options: .foreground)
        let plain = UNNotificationAction(identifier: "plain", title: "Plain")
        let category = UNNotificationCategory(identifier: "c", actions: [open, plain], intentIdentifiers: [], options: .customDismissAction)
        let copied = UNNotificationCategory(identifier: category.identifier, actions: category.actions, intentIdentifiers: category.intentIdentifiers,
                                            hiddenPreviewsBodyPlaceholder: category.hiddenPreviewsBodyPlaceholder,
                                            categorySummaryFormat: category.categorySummaryFormat,
                                            options: category.options.union(.customDismissAction))
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories(Set([category, copied, UNNotificationCategory(identifier: "x", actions: [], intentIdentifiers: [])]))
        return await center.notificationCategories()
    }

    static func request(region: CLRegion, photo: URL) throws -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Title"
        content.body = "Body"
        content.sound = .default
        content.userInfo = ["p": ["k": "v"], "t": 32]
        content.attachments = [try UNNotificationAttachment(identifier: "", url: photo, options: nil)]
        let trigger: UNNotificationTrigger = UNLocationNotificationTrigger(region: region, repeats: false)
        return UNNotificationRequest(identifier: "id", content: content, trigger: trigger)
    }

    static func timed() -> UNNotificationRequest {
        UNNotificationRequest(identifier: "t", content: UNMutableNotificationContent(),
                              trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
    }

    static func isLocation(_ notification: UNNotification) -> Bool {
        notification.request.trigger is UNLocationNotificationTrigger
    }

    static func schedule(_ scheduler: some NotificationScheduling, _ request: UNNotificationRequest) async throws {
        try await scheduler.add(request)
        _ = await scheduler.pendingNotificationRequests()
        scheduler.removePendingNotificationRequests(withIdentifiers: [request.identifier])
    }
}

// Static factories in extensions that build through `self.init`, which iOS allows for these Objective-C classes'
// initializers, so they must be `required` here.
extension UNNotificationRequest {
    static func made(id: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) -> UNNotificationRequest {
        self.init(identifier: id, content: content, trigger: trigger)
    }
}

extension UNNotificationContent {
    static func blank() -> Self { self.init() }
}

extension UNMutableNotificationContent {
    static func titled(_ title: String) -> Self {
        let content = self.init()
        content.title = title
        return content
    }
}

extension UNTimeIntervalNotificationTrigger {
    static func inSeconds(_ seconds: TimeInterval) -> Self { self.init(timeInterval: seconds, repeats: false) }
}

extension UNCalendarNotificationTrigger {
    static func daily(hour: Int) -> Self { self.init(dateMatching: DateComponents(hour: hour), repeats: true) }
}

extension UNLocationNotificationTrigger {
    static func entering(_ region: CLRegion) -> Self { self.init(region: region, repeats: false) }
}

@Suite struct CallShapeTests {
    @Test func factoriesBuildThroughSelfInit() {
        let content = UNMutableNotificationContent.titled("Hi")
        let request = UNNotificationRequest.made(id: "f", content: content, trigger: UNTimeIntervalNotificationTrigger.inSeconds(5))
        #expect(request.identifier == "f")
        #expect(request.content.title == "Hi")
        #expect(UNNotificationContent.blank().title == "")
        #expect((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 5)
        #expect(UNCalendarNotificationTrigger.daily(hour: 9).dateComponents.hour == 9)
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 1, longitude: 2), radius: 100, identifier: "r")
        #expect(UNLocationNotificationTrigger.entering(region).region.identifier == "r")
    }

    @Test func appStyleCodeCompiles() throws {
        let delegate = ShapeDelegate()
        _ = delegate as UNUserNotificationCenterDelegate
        let request = Shapes.timed()
        #expect((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 5)
        #expect(UNUserNotificationCenter.current() is NotificationScheduling)
    }
}
