import Foundation
import Testing
import UserNotifications

@Suite struct NotificationArgumentWidthTests {
    @Test func compactCountersKeepTheirSignAndWidthWhenLocalized() {
        // Narrow Swift integers bridge through NSNumber. Keep them in [Any] so
        // the call site doesn't promote them to a shared integer type.
        let counts: [Any] = [UInt8(255), Int16(-12), UInt32.max]
        let message = NSString.localizedUserNotificationString(
            forKey: "%lld arrivals, %lld change, %lld total",
            arguments: counts
        )
        #expect(message == "255 arrivals, -12 change, 4294967295 total")
    }
}
