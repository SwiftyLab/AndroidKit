import UIKitPlatform

extension EKCalendar {
    /// A calendar made from the provider's description, for EventKitUI. AndroidKit only.
    @_spi(AndroidKit) public convenience init(_info info: CalendarInfo, eventStore: EKEventStore) {
        self.init(info: info, eventStore: eventStore)
    }
}
