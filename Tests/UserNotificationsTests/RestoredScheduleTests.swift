import CoreLocation
import Foundation
import Testing
@testable import UserNotifications

private final class ArchivedArea: CLRegion, CustomReflectable, @unchecked Sendable {
    struct Point { let latitude: Int = 12; let longitude: Float = -3.5 }
    var customMirror: Mirror {
        Mirror(self, children: ["_center": Point(), "_radius": 75], ancestorRepresentation: .suppressed)
    }
}

extension UserNotificationsTests {
    @Test func dataOnlyMessagesWithoutAnAlertEnvelopeFinishWithoutBeingDisplayed() {
        var completions = 0
        for payload: [AnyHashable: Any] in [["draft": 7], ["aps": "malformed"]] {
            RemotePush._receive(payload, identifier: "draft") { completions += 1 }
        }
        #expect(completions == 2)
        #expect(fake.presented.isEmpty && fake.scheduled.isEmpty)
        #expect(center.pendingNow().isEmpty)
    }

    @Test func restoredCalendarRequestsUseSavedFireDatesAndRetainUnknownDates() throws {
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 10), repeats: false)
        let interval = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false, start: .distantPast)
        let daily = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 10), repeats: true)
        let entries: [(String, UNNotificationTrigger)] = [
            ("old", trigger), ("later", trigger), ("untracked", trigger), ("daily", daily), ("expired", interval),
        ]
        var pending: [String: String] = [:]
        for (id, alarm) in entries {
            let request = UNNotificationRequest(identifier: id, content: content(id), trigger: alarm)
            pending[id] = _UNCoding.text(_UNCoding.requestJSON(request))
            #expect(request.trigger === alarm)
        }
        let defaults = UserDefaults.standard
        defer {
            defaults.removeObject(forKey: UNUserNotificationCenter.pendingKey)
            defaults.removeObject(forKey: UNUserNotificationCenter.fireDatesKey)
            center._resetForTesting()
        }
        defaults.set(pending, forKey: UNUserNotificationCenter.pendingKey)
        defaults.set(["old": 1.0, "later": Date.distantFuture.timeIntervalSince1970, "daily": 2.0],
                     forKey: UNUserNotificationCenter.fireDatesKey)
        center._resetForTesting()
        #expect(center.pendingNow().map(\.identifier) == ["daily", "later", "untracked"])
        let remaining = try #require(defaults.dictionary(forKey: UNUserNotificationCenter.fireDatesKey))
        #expect(remaining["old"] == nil && remaining["later"] != nil)
        center._resetForTesting()
        #expect(center.pendingNow().map(\.identifier) == ["daily", "later", "untracked"])
        #expect(fake.scheduled.isEmpty && fake.presented.isEmpty)
    }

    @Test func legacyCircularRegionsWithoutDirectionFlagsRestoreBothCrossings() throws {
        let trigger = UNLocationNotificationTrigger(region: ArchivedArea(), repeats: true)
        let request = UNNotificationRequest(identifier: "area", content: content(), trigger: trigger)
        let restored = try #require(_UNCoding.request(_UNCoding.requestJSON(request)))
        let region = try #require((restored.trigger as? UNLocationNotificationTrigger)?.region as? CLCircularRegion)
        #expect(region.center.latitude == 12 && region.center.longitude == -3.5)
        #expect(region.radius == 75)
        #expect(region.notifyOnEntry && region.notifyOnExit)
    }
}
