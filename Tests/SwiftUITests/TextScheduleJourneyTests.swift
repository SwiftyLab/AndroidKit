import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct TextScheduleJourneyTests {
    private let origin = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let locale = Locale(identifier: "en_US")

    @Test func stopwatchAndCountdownRoundInOppositeDirections() {
        let end = origin.addingTimeInterval(120)
        let pause = origin.addingTimeInterval(62)
        let now = pause.addingTimeInterval(0.25)
        let clock: SystemFormatStyle.Timer = .timer(countingDownIn: origin..<end)
        let watch: SystemFormatStyle.Stopwatch = .stopwatch(startingAt: origin, maxPrecision: .seconds(1))
        let remaining = clock.locale(locale)
        let elapsed = watch.locale(locale)
        #expect(remaining.discreteInput(before: now) == pause)
        #expect(remaining.discreteInput(before: origin) == nil)
        #expect(remaining.discreteInput(before: end.addingTimeInterval(5)) == end)
        #expect(elapsed.discreteInput(before: now) == pause)
        #expect(elapsed.discreteInput(before: origin) == nil)
        let key: LocalizedStringKey = "Remaining \(now, format: remaining)"
        let host = Hosted(VStack {
            Text(key)
            Text(now, format: elapsed)
            Text(timerInterval: origin...end, pauseTime: pause, countsDown: true, showsHours: true)
            Text(timerInterval: origin...end, pauseTime: pause, countsDown: false, showsHours: false)
        })
        #expect(host.texts == ["Remaining 0:58", "1:02", "0:00:58", "1:02"])
    }

    @Test func calendarTransitionsReportBothDiscreteAndContinuousNeighbors() throws {
        let calendar = Calendar(identifier: .gregorian)
        let delta: SystemFormatStyle.DateOffset = .offset(to: origin, allowedFields: [.minute], sign: .always())
        let relative: SystemFormatStyle.DateReference = .reference(to: origin, allowedFields: [.minute])
        let offset = delta.locale(locale).calendar(calendar)
        let reference = relative.locale(locale).calendar(calendar)
        let minute = origin.addingTimeInterval(60)
        let after = minute.addingTimeInterval(60)
        #expect(offset.discreteInput(before: minute) == origin)
        #expect(offset.discreteInput(after: minute) == after)
        #expect(reference.discreteInput(before: minute) == origin)
        #expect(reference.discreteInput(after: minute) == after)
        let previous = try #require(offset.input(before: minute))
        let next = try #require(offset.input(after: minute))
        #expect(origin < previous && previous < minute && minute < next && next < after)
        #expect(reference.input(before: minute) == previous && reference.input(after: minute) == next)
        let host = Hosted(VStack {
            Text(after, format: offset)
            Text(after, format: reference)
        })
        #expect(host.texts == ["+2 minutes", "2 minutes ago"])
    }

    @Test func dateRangesAndInterpolatedLabelsUseTheSameTimeZone() throws {
        let end = origin.addingTimeInterval(7200)
        let interval = DateInterval(start: origin, end: end)
        let range = origin...end
        let key: LocalizedStringKey = "When \(interval)"
        let rangeKey: LocalizedStringKey = "When \(range)"
        let time: LocalizedStringKey = "At \(origin, style: .time)"
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "HH:mm"
        let formatted: LocalizedStringKey = "UTC \(origin as NSDate, formatter: formatter)"
        let host = Hosted(VStack {
            Text(interval)
            Text(range)
            Text(key)
            Text(rangeKey)
            Text(origin, style: .time)
            Text(time)
            Text(formatted)
        })
        let values = host.texts
        try #require(values.count == 7)
        #expect(!values[0].isEmpty && values[0] == values[1])
        #expect(values[2] == values[3] && values[2] == "When " + values[0])
        #expect(values[5] == "At " + values[4])
        #expect(values[6] == "UTC 13:46")
    }

    @Test func typographicModifiersKeepMixedLocalizedContentReadable() {
        let name = "Blueberry"[...]
        let price = NumberFormatter()
        price.locale = locale
        price.minimumFractionDigits = 2
        price.maximumFractionDigits = 2
        let rate = NSNumber(value: 3.5)
        let count: IntegerFormatStyle<Int> = .number
        let label: LocalizedStringKey = "\(name) \(Text("pie")) \(AttributedString("slice"))"
        let total: LocalizedStringKey = "\(2, format: count) at \(rate, formatter: price)"
        let measure: LocalizedStringKey = "Weight \(0.5)"
        let title = Text(label).fontWeight(.semibold).fontDesign(.monospaced).fontWidth(.condensed)
            .bold(true).italic().underline(true, color: .red).strikethrough(false, color: .blue)
            .tracking(1).baselineOffset(2)
        let detail = Text(total).italic(false).monospaced(true).kerning(1)
            .underline(false, pattern: .dot, color: .red)
            .strikethrough(true, pattern: .dash, color: .blue)
        let host = Hosted(VStack {
            title
            detail
            Text(measure)
        })
        #expect(host.texts == ["Blueberry pie slice", "2 at 3.50", "Weight 0.500000"])
    }

    @Test func dateRangesShowTimesWithinADayAndDaysBeyondIt() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = try #require(calendar.date(from: DateComponents(year: 2024, month: 3, day: 5, hour: 9, minute: 30)))
        func range(_ seconds: TimeInterval, from date: Date = start) -> String {
            _formattedDateInterval(date...date.addingTimeInterval(seconds), locale: Locale(identifier: "en_US"),
                                   timeZone: calendar.timeZone)
        }
        let nine = start.addingTimeInterval(-1800)
        #expect(range(6300) == "9:30\u{2013}11:15\u{202F}AM")
        #expect(range(0) == "9:30\u{2013}9:30\u{202F}AM")
        #expect(range(18_000, from: nine) == "9:00\u{202F}AM\u{2013}2:00\u{202F}PM")
        #expect(range(86_340, from: nine) == "9:00\u{2013}8:59\u{202F}AM")
        #expect(range(7200, from: nine.addingTimeInterval(50_400)) == "11:00\u{202F}PM\u{2013}1:00\u{202F}AM")
        #expect(range(86_400) == "Mar 5 \u{2013} Mar 6")
        #expect(range(172_800) == "Mar 5 \u{2013} Mar 7")
        let december = try #require(calendar.date(from: DateComponents(year: 2024, month: 12, day: 30)))
        #expect(range(259_200, from: december) == "Dec 30 \u{2013} Jan 2")
    }
}
}
