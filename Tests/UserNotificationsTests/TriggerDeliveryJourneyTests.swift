import CoreLocation
import Foundation
import Testing
@testable import UserNotifications

@Suite struct TriggerDeliveryJourneyTests {
    private func restored<T: UNNotificationTrigger>(_ trigger: T) throws -> T {
        #expect(T.supportsSecureCoding)
        #expect(trigger.copy() as? T === trigger)
        let data = try NSKeyedArchiver.archivedData(withRootObject: trigger, requiringSecureCoding: true)
        let result = try #require(NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? T)
        #expect(result.repeats == trigger.repeats)
        return result
    }

    @Test func triggersPreserveSchedulingAndRegionData() throws {
        let remote = try restored(UNPushNotificationTrigger())
        #expect(!remote.repeats)
        let timer = try restored(UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: true))
        #expect(timer.timeInterval == 600)
        let date = DateComponents(hour: 12, minute: 45, weekday: 2)
        let reminder = try restored(UNCalendarNotificationTrigger(dateMatching: date, repeats: true))
        #expect(reminder.dateComponents.hour == 12 && reminder.dateComponents.minute == 45)
        #expect(reminder.dateComponents.weekday == 2)
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 4, longitude: 15),
                                      radius: 180, identifier: "office")
        region.notifyOnExit = false
        let location = try restored(UNLocationNotificationTrigger(region: region, repeats: false))
        let fence = try #require(UNLocationNotificationTrigger.geofence(of: location.region))
        #expect(fence == UNGeofence(latitude: 4, longitude: 15, radius: 180, notifyOnExit: false))
    }

    @Test func errorsBridgeToStableNotificationCodes() {
        let codes = [UNError.notificationsNotAllowed, UNError.attachmentInvalidURL, UNError.attachmentUnrecognizedType,
                     UNError.attachmentInvalidFileSize, UNError.attachmentNotInDataStore,
                     UNError.attachmentMoveIntoDataStoreFailed, UNError.attachmentCorrupt,
                     UNError.notificationInvalidNoDate, UNError.notificationInvalidNoContent,
                     UNError.contentProvidingObjectNotAllowed, UNError.contentProvidingInvalid, UNError.badgeInputInvalid]
        let errors = codes.map(UNError.init)
        #expect(errors.map(\.errorCode) == [1, 100, 101, 102, 103, 104, 105, 1400, 1401, 1500, 1501, 1600])
        #expect(UNError.errorDomain == UNErrorDomain)
        for error in errors {
            let bridged = error as NSError
            #expect(bridged.code == error.errorCode && bridged.domain == UNErrorDomain)
            #expect(error.errorUserInfo.isEmpty)
        }
    }
}

extension UserNotificationsTests {
    private final class DefaultDelegate: NSObject, UNUserNotificationCenterDelegate {}

    @Test func defaultDeliveryJourneyTests() async {
        let extensionHandler = UNNotificationServiceExtension()
        let content = UNMutableNotificationContent()
        content.body = "New reminder"
        content.sound = .defaultRingtone
        let request = UNNotificationRequest(identifier: "reminder", content: content, trigger: nil)
        content.sound = .default
        #expect(request.content.sound == .defaultRingtone && request.content.sound != content.sound)
        var submissions: [String] = []
        extensionHandler.didReceive(request) { submissions.append($0.body) }
        extensionHandler.serviceExtensionTimeWillExpire()
        #expect(submissions == ["New reminder"])
        let delegate = DefaultDelegate()
        let notification = UNNotification(date: Date(timeIntervalSince1970: 500), request: request)
        let presentation = await delegate.userNotificationCenter(center, willPresent: notification)
        #expect(presentation.isEmpty)
        let response = UNNotificationResponse(notification: notification, actionIdentifier: "view")
        await delegate.userNotificationCenter(center, didReceive: response)
        delegate.userNotificationCenter(center, openSettingsFor: notification)
        #expect(fake.scheduled.isEmpty)
    }
}
