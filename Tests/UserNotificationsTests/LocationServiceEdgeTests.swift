import CoreLocation
import Foundation
import Testing
@testable import UserNotifications

extension UserNotificationsTests {
    @Test func invalidRegionsAreNotScheduledAndARejectedWatchCanBeRemoved() async throws {
        final class RejectingBackend: UNProximityBackend {
            var attempted = [String]()
            var stopped = [String]()
            func startMonitoring(requestIdentifier: String, geofence: UNGeofence, repeats: Bool) -> Bool {
                attempted.append(requestIdentifier)
                return false
            }
            func stopMonitoring(requestIdentifiers: [String]) { stopped += requestIdentifiers }
        }
        let invalid = UNLocationNotificationTrigger(region: CLRegion(), repeats: false)
        try await center.add(UNNotificationRequest(identifier: "missing", content: content(), trigger: invalid))
        #expect(fake.scheduled.isEmpty)
        let backend = RejectingBackend()
        UNLocationNotificationTrigger.proximityBackend = backend
        defer {
            UNLocationNotificationTrigger.proximityBackend = nil
            center.removeAllPendingNotificationRequests()
        }
        try await center.add(UNNotificationRequest(identifier: "invalid", content: content(), trigger: invalid))
        #expect(backend.attempted.isEmpty)
        let circle = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 2, longitude: 4), radius: 20, identifier: "area")
        let trigger = UNLocationNotificationTrigger(region: circle, repeats: true)
        try await center.add(UNNotificationRequest(identifier: "area", content: content(), trigger: trigger))
        #expect(backend.attempted == ["area"])
        #expect(fake.scheduled.isEmpty && fake.presented.isEmpty)
        fake.cancelled.removeAll()
        center.removePendingNotificationRequests(withIdentifiers: ["area"])
        // The center removes the request immediately and forwards the cancellation on the main queue.
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(backend.stopped == ["area"])
        #expect(fake.cancelled == ["area"])
        #expect(!center.pendingNow().contains { $0.identifier == "area" })
    }

    @Test func notificationAttachmentTypeHintsOverrideAFileExtensionBeforeStorage() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data([137, 80, 78, 71]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(throws: UNError(.attachmentUnrecognizedType)) {
            try UNNotificationAttachment(identifier: "file", url: file)
        }
        let hint = [UNNotificationAttachmentOptionsTypeHintKey: "public.png"]
        let attachment = try UNNotificationAttachment(identifier: "png", url: file, options: hint)
        #expect(attachment._isImage && attachment.type == "public.png")
        let legacy = UNNotificationAttachment(identifier: "legacy", url: file, type: "")
        #expect(!legacy._isImage)
    }
}
