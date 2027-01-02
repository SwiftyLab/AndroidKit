import Foundation
import Testing
import UserNotifications

// Actions made with and without icons, and notification strings localized through the main bundle.

@Suite struct ActionAndLocalizationTests {
    @Test func actionsWithoutAnIconHaveNone() {
        let plain = UNNotificationAction(identifier: "open", title: "Open")
        #expect(plain.icon == nil)
        #expect(plain.options == [])
        let foreground = UNNotificationAction(identifier: "open", title: "Open", options: .foreground)
        #expect(foreground.options == .foreground)
        let icon = UNNotificationActionIcon(systemImageName: "star")
        let starred = UNNotificationAction(identifier: "open", title: "Open", options: .foreground, icon: icon)
        #expect(starred.icon == icon)
        #expect(starred != foreground)
        #expect(UNNotificationAction(identifier: "open", title: "Open", options: .foreground) == foreground)
    }

    @Test func notificationStringsFallBackToTheKeyAndFormatArguments() {
        // The test bundle has no strings: the key is the format, as `localizedString(forKey:value:table:)` gives.
        #expect(NSString.localizedUserNotificationString(forKey: "Plain key", arguments: nil) == "Plain key")
        #expect(NSString.localizedUserNotificationString(forKey: "Plain key", arguments: []) == "Plain key")
        #expect(NSString.localizedUserNotificationString(forKey: "%@ sent %d photos", arguments: ["Sam", 3]) == "Sam sent 3 photos")
        #expect(NSString.localizedUserNotificationString(forKey: "%.1f km", arguments: [2.25 as Double]) == "2.2 km"
                    || NSString.localizedUserNotificationString(forKey: "%.1f km", arguments: [2.25 as Double]) == "2.3 km")
    }
}
