import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class Slot {
    var selection: Int
    init(_ initial: Int) { selection = initial }
    var binding: Binding<Int> { Binding(get: { self.selection }, set: { self.selection = $0 }) }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct PickerBindingTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let end = Date(timeIntervalSince1970: 1_800_086_400)

    @Test func pickerStylesSetTheNativeModeAndForwardChanges() async throws {
        var selected = start
        var changes = 0
        let selection = Binding<Date>(get: { selected }, set: { selected = $0; changes += 1 })
        let locale = Locale(identifier: "en_US")
        let zone = try #require(TimeZone(secondsFromGMT: 0))
        let views: [(AnyView, UIDatePickerStyle, UIDatePicker.Mode)] = [
            (AnyView(DatePicker("Start", selection: selection, in: start...end).datePickerStyle(.automatic)), .compact, .dateAndTime),
            (AnyView(DatePicker("Start", selection: selection, in: start...end, displayedComponents: .date)
                .datePickerStyle(.graphical)), .inline, .date),
            (AnyView(DatePicker("Start", selection: selection, in: start...end, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)), .wheels, .time),
            (AnyView(DatePicker("Start", selection: selection, in: start...end).datePickerStyle(.compact)), .compact, .dateAndTime),
        ]
        for (view, style, mode) in views {
            changes = 0
            selected = start
            let hosted = Hosted(view.environment(\.locale, locale).environment(\.timeZone, zone).tint(.red))
            await hosted.settle()
            let picker = try #require(hosted.all(UIDatePicker.self).first)
            #expect(picker.preferredDatePickerStyle == style && picker.datePickerMode == mode)
            #expect(picker.minimumDate == start && picker.maximumDate == end)
            #expect(picker.locale == locale && picker.timeZone == zone)
            #expect(picker.date == start)
            picker.setDate(end, animated: false)
            picker.sendActions(for: .valueChanged)
            picker.sendActions(for: .valueChanged)
            #expect(selected == end && changes == 1)
        }
    }

    @Test func hidingTheLabelLeavesAnAccessibleDisabledControl() async throws {
        let hosted = Hosted(DatePicker(selection: .constant(start), in: start...) {
            Text("Not editable")
        }.labelsHidden().disabled(true))
        await hosted.settle()
        let picker = try #require(hosted.all(UIDatePicker.self).first)
        #expect(!picker.isEnabled && picker.window === hosted.window)
        #expect(hosted.frame(of: "Not editable") == nil)
        #expect(picker.minimumDate == start && picker.maximumDate == nil)
    }

    @Test func titlesAndBoundsAreTheSameAcrossDatePickerOverloads() {
        let key: LocalizedStringKey = "Dates"
        let resource = LocalizedStringResource("Dates")
        let title = "Dates" as String
        let date = Binding.constant(start)
        let dates = Binding.constant(Set<DateComponents>())
        let single: [[DatePicker<Text>]] = [
            [.init(key, selection: date), .init(resource, selection: date), .init(title, selection: date)],
            [.init(key, selection: date, in: start...), .init(resource, selection: date, in: start...), .init(title, selection: date, in: start...)],
            [.init(key, selection: date, in: ...end), .init(resource, selection: date, in: ...end), .init(title, selection: date, in: ...end)],
            [.init(key, selection: date, in: start...end), .init(resource, selection: date, in: start...end), .init(title, selection: date, in: start...end)],
        ]
        let multiple: [[MultiDatePicker<Text>]] = [
            [.init(key, selection: dates), .init(resource, selection: dates), .init(title, selection: dates)],
            [.init(key, selection: dates, in: start...), .init(resource, selection: dates, in: start...), .init(title, selection: dates, in: start...)],
            [.init(key, selection: dates, in: ..<end), .init(resource, selection: dates, in: ..<end), .init(title, selection: dates, in: ..<end)],
            [.init(key, selection: dates, in: start..<end), .init(resource, selection: dates, in: start..<end), .init(title, selection: dates, in: start..<end)],
        ]
        let bounds: [(Date?, Date?)] = [(nil, nil), (start, nil), (nil, end), (start, end)]
        for (index, (lower, upper)) in bounds.enumerated() {
            for picker in single[index] {
                #expect(picker.minimumDate == lower && picker.maximumDate == upper)
                #expect(picker.label.plainString(in: EnvironmentValues()) == title)
            }
            for picker in multiple[index] {
                #expect(picker.lower == lower && picker.upper == upper)
                #expect(picker.label.plainString(in: EnvironmentValues()) == title)
            }
        }
    }

    @Test func multiDatePickerHonorsTheHalfOpenRangeIncludingLeapDay() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let lower = try #require(calendar.date(from: DateComponents(year: 2096, month: 2, day: 27)))
        let upper = try #require(calendar.date(from: DateComponents(year: 2096, month: 3, day: 1)))
        var days = Set<DateComponents>()
        let binding = Binding(get: { days }, set: { days = $0 })
        let hosted = Hosted(MultiDatePicker("Days", selection: binding, in: lower..<upper)
            .environment(\.calendar, calendar).environment(\.locale, Locale(identifier: "en_US")))
        await hosted.settle()
        await hosted.tap(text: "26")
        #expect(days.isEmpty)
        await hosted.tap(text: "27")
        await hosted.tap(text: "29")
        #expect(days.compactMap(\.day).sorted() == [27, 29])
        #expect(days.allSatisfy { $0.year == 2096 && $0.month == 2 })
        await hosted.tap(text: "27")
        #expect(days.compactMap(\.day) == [29])
    }

    @Test func choosingASegmentWritesAllSourceBindings() async throws {
        let slots = [Slot(2), Slot(1)]
        let hosted = Hosted(Picker("Session", sources: slots, selection: \.binding) {
            Text("Morning").tag(1)
            Text("Afternoon").tag(2)
            Text("Evening").tag(3)
        } currentValueLabel: {
            Text("Chosen session")
        }.pickerStyle(.segmented))
        await hosted.settle()
        let picker = try #require(hosted.all(UISegmentedControl.self).first)
        #expect(picker.numberOfSegments == 3 && picker.selectedSegmentIndex == 1)
        picker.selectedSegmentIndex = 2
        picker.sendActions(for: .valueChanged)
        #expect(slots.map(\.selection) == [3, 3])
    }
}
}
