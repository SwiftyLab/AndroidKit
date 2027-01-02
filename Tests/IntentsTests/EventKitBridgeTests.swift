import EventKit
import Foundation
import Testing
@testable import Intents

// Date ranges made from EventKit recurrence rules and back, and ride options through a keyed archive.

@Suite struct EventKitBridgeTests {
    @Test func weeklyRuleRoundTrips() throws {
        let rule = EKRecurrenceRule(
            recurrenceWith: .weekly, interval: 2, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday), EKRecurrenceDayOfWeek(.friday)],
            daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil
        )
        let range = INDateComponentsRange(ekRecurrenceRule: rule)
        #expect(range.startDateComponents == nil)
        #expect(range.recurrenceRule?.frequency == .weekly)
        #expect(range.recurrenceRule?.interval == 2)
        #expect(range.recurrenceRule?.weeklyRecurrenceDays == [.monday, .friday])
        let back = try #require(range.ekRecurrenceRule())
        #expect(back.frequency == .weekly)
        #expect(back.interval == 2)
        #expect(back.daysOfTheWeek?.map(\.dayOfTheWeek) == [.monday, .friday])
    }

    @Test func rulesEventKitCantHoldGiveNil() {
        #expect(INDateComponentsRange(start: nil, end: nil).ekRecurrenceRule() == nil)
        let hourly = INDateComponentsRange(start: nil, end: nil, recurrenceRule: INRecurrenceRule(interval: 1, frequency: .hourly))
        #expect(hourly.ekRecurrenceRule() == nil)
        let monthly = INDateComponentsRange(start: nil, end: nil, recurrenceRule: INRecurrenceRule(interval: 3, frequency: .monthly))
        #expect(monthly.ekRecurrenceRule()?.frequency == .monthly)
        #expect(monthly.ekRecurrenceRule()?.interval == 3)
    }

    @Test func rideOptionArchives() throws {
        let option = INRideOption(name: "Compact", estimatedPickupDate: Date(timeIntervalSince1970: 1_000))
        option.usesMeteredFare = true
        option.disclaimerMessage = "Tolls extra"
        option.identifier = "compact-1"
        let data = try NSKeyedArchiver.archivedData(withRootObject: option, requiringSecureCoding: true)
        let read = try #require(try NSKeyedUnarchiver.unarchivedObject(ofClass: INRideOption.self, from: data))
        #expect(read.name == "Compact")
        #expect(read.estimatedPickupDate == Date(timeIntervalSince1970: 1_000))
        #expect(read.usesMeteredFare == true)
        #expect(read.disclaimerMessage == "Tolls extra")
        #expect(read.identifier == "compact-1")
        #expect(read.specialPricing == nil)
    }
}
