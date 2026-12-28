import Foundation
import Testing
import UIKitPlatform
@testable import UserNotifications

extension UserNotificationsTests {
    @Test func missingPlatformDeclinesAuthorizationAndRestoresCategoriesOnReconnect() async throws {
        UserNotificationServiceOverride.service = nil
        defer { UserNotificationServiceOverride.service = fake }
        let granted = try await center.requestAuthorization(options: [.alert])
        #expect(!granted)
        #expect(await center.deliveredNotifications().isEmpty)
        let category = UNNotificationCategory(identifier: "draft", actions: [], intentIdentifiers: [])
        center.setNotificationCategories([category])
        let restored = FakeNotificationService()
        UserNotificationServiceOverride.service = restored
        let allowed = try await center.requestAuthorization(options: [.alert])
        #expect(allowed)
        #expect(restored.categories.first?["id"] as? String == "draft")
    }

    @Test func unsortedDeliveriesDiscardBadDataAndRespondWithDefaultAction() async {
        let older = json(["id": "older", "content": ["title": "Draft"]])
        let newer = json(["id": "newer", "content": ["title": "Ready"]])
        fake.delivered = [["payload": newer, "date": 5000], ["payload": "bad"], ["payload": older, "date": 1000]]
        let visible = await center.deliveredNotifications()
        #expect(visible.map { $0.request.identifier } == ["older", "newer"])
        let delegate = HandlerDelegate()
        center.delegate = delegate
        defer { center.delegate = nil }
        fake.onResponse?(json(["payload": older]))
        await waitUntil { !delegate.responses.isEmpty }
        #expect(delegate.responses == [UNNotificationDefaultActionIdentifier])
    }
}
