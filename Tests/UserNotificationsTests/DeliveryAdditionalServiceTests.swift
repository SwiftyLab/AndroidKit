import Foundation
import Testing
import UIKitPlatform
@testable import UserNotifications

private final class InterruptedDeliveryService: UserNotificationService {
    var authorizationStatus = 2
    var onDeliverWhileActive: ((String) -> Void)?
    var onResponse: ((String) -> Void)?
    func schedule(spec: String) -> Bool { false }
    func cancelScheduled(identifiers: [String]) {}
    func present(spec: String) {}
    func deliveredNotifications() -> String { #"[{"id":"draft","payload":"# }
    func removeDelivered(identifiers: [String]?) {}
    func setCategories(_ json: String) {}
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func setAppActive(_ active: Bool) {}
    func takeResponses() -> [String] { [] }
}

extension UserNotificationsTests {
    @Test func incompleteDeliveryListDoesNotPreventReconnectingToTheOriginalService() async {
        UserNotificationServiceOverride.service = InterruptedDeliveryService()
        defer { UserNotificationServiceOverride.service = fake }
        let deliveries = await center.deliveredNotifications()
        #expect(deliveries.isEmpty)
        UserNotificationServiceOverride.service = fake
        center.removeDeliveredNotifications(withIdentifiers: ["draft"])
        await waitUntil { fake.removedDelivered == ["draft"] }
        #expect(fake.removedDelivered == ["draft"])
    }

    @Test func expiredServiceExtensionCanDeliverTextAfterItsPreviewWasDeleted() async {
        final class DelayedPreview: UNNotificationServiceExtension {
            var show: ((UNNotificationContent) -> Void)?
            override func didReceive(_ request: UNNotificationRequest,
                                     withContentHandler handler: @escaping (UNNotificationContent) -> Void) {
                show = handler
            }
            override func serviceExtensionTimeWillExpire() {
                let updated = UNMutableNotificationContent()
                updated.title = "Preview expired"
                let missing = UNUserNotificationCenter.attachmentsDirectory.appendingPathComponent(UUID().uuidString + ".png")
                updated.attachments = [UNNotificationAttachment(identifier: "preview", url: missing, type: "public.png")]
                show?(updated)
                show = nil
            }
        }
        let limit = RemotePush.serviceExtensionTimeLimit
        defer {
            RemotePush.serviceExtension = nil
            RemotePush.serviceExtensionTimeLimit = limit
        }
        RemotePush.serviceExtensionTimeLimit = 0
        RemotePush.serviceExtension = { DelayedPreview() }
        RemotePush.receive(RemotePushMessage(data: ["title": "Original", "mutable-content": "1"], messageID: "preview"))
        await waitUntil { !fake.presented.isEmpty }
        #expect(fake.presented.count == 1)
        #expect(fake.presented.first?["title"] as? String == "Preview expired")
        #expect(fake.presented.first?["id"] as? String == "preview")
    }

    @Test func unresponsiveExtensionDeliversTheOriginalOnlyOnce() async throws {
        final class StalledPreview: UNNotificationServiceExtension {
            var reply: ((UNNotificationContent) -> Void)?
            var expirations = 0

            override func didReceive(_ request: UNNotificationRequest,
                                     withContentHandler handler: @escaping (UNNotificationContent) -> Void) {
                reply = handler
            }

            override func serviceExtensionTimeWillExpire() { expirations += 1 }
        }
        let stalled = StalledPreview()
        let limit = RemotePush.serviceExtensionTimeLimit
        defer {
            RemotePush.serviceExtension = nil
            RemotePush.serviceExtensionTimeLimit = limit
        }
        RemotePush.serviceExtensionTimeLimit = 0
        RemotePush.serviceExtension = { stalled }
        RemotePush.receive(RemotePushMessage(data: ["title": "Original", "mutable-content": "1"], messageID: "stalled"))
        // Wait for delivery rather than relying on the timer firing on a particular turn.
        await waitUntil { !fake.presented.isEmpty }
        try #require(stalled.expirations == 1 && fake.presented.count == 1)
        #expect(fake.presented.first?["title"] as? String == "Original")
        #expect(fake.presented.first?["id"] as? String == "stalled")
        let reply = try #require(stalled.reply)
        reply(content("Too late"))
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(fake.presented.count == 1)
        #expect(fake.presented.first?["title"] as? String == "Original")
    }
}
