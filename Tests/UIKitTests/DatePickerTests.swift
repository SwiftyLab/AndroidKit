import Foundation
import Testing
@testable import UIKit

@MainActor private func gmtCalendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

@MainActor private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    gmtCalendar().date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

@MainActor private func makeDatePicker(mode: UIDatePicker.Mode, style: UIDatePickerStyle, locale: String = "en_US")
    -> (UIWindow, UIDatePicker) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    window.isHidden = false
    let picker = UIDatePicker()
    picker.locale = Locale(identifier: locale)
    picker.calendar = gmtCalendar()
    picker.timeZone = TimeZone(identifier: "UTC")
    picker.datePickerMode = mode
    picker.preferredDatePickerStyle = style
    picker.frame = CGRect(origin: CGPoint(x: 20, y: 100), size: CGSize(width: 360, height: picker.intrinsicContentSize.height))
    window.addSubview(picker)
    window.layoutIfNeeded()
    return (window, picker)
}

@MainActor private func wheels(_ picker: UIDatePicker) -> _DatePickerWheels { picker._content as! _DatePickerWheels }

/// The wheel's title for its selected row.
@MainActor private func shown(_ w: _DatePickerWheels, _ column: _DatePickerWheels.Column) -> String? {
    guard let i = w.columns.firstIndex(of: column) else { return nil }
    return w._title(column, row: w.wheels.selectedRow(inComponent: i))
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct DatePickerTests {
    @Test func defaults() {
        let picker = UIDatePicker()
        #expect(picker.datePickerMode == .dateAndTime)
        #expect(picker.preferredDatePickerStyle == .automatic)
        #expect(picker.datePickerStyle == .compact)
        #expect(picker.minuteInterval == 1)
        #expect(picker.roundsToMinuteInterval)
        #expect(picker.locale == nil)
        #expect(picker.calendar != nil)
        #expect(abs(picker.date.timeIntervalSinceNow) < 5)
        picker.datePickerMode = .countDownTimer
        #expect(picker.datePickerStyle == .wheels)
        // Intervals that don't divide an hour fall back to 1.
        picker.minuteInterval = 7
        #expect(picker.minuteInterval == 1)
        picker.minuteInterval = 15
        #expect(picker.minuteInterval == 15)
    }

    @Test func timeWheelsFollowTheLocalesClock() {
        let (_, us) = makeDatePicker(mode: .time, style: .wheels)
        us.date = date(2026, 3, 5, 14, 7)
        let w = wheels(us)
        #expect(w.columns == [.hour, .minute, .dayPeriod])
        #expect(shown(w, .hour) == "2")
        #expect(shown(w, .minute) == "07")
        #expect(shown(w, .dayPeriod) == "PM")

        let (_, gb) = makeDatePicker(mode: .time, style: .wheels, locale: "en_GB")
        gb.date = date(2026, 3, 5, 14, 7)
        let w2 = wheels(gb)
        #expect(w2.columns == [.hour, .minute])
        #expect(shown(w2, .hour) == "14")
    }

    @Test func dateWheelsUseTheLocalesOrderAndNames() {
        let (_, us) = makeDatePicker(mode: .date, style: .wheels)
        us.date = date(2026, 12, 14)
        let w = wheels(us)
        #expect(w.columns == [.month, .day, .year])
        #expect(shown(w, .month) == "December")
        #expect(shown(w, .day) == "14")
        #expect(shown(w, .year) == "2026")

        let (_, de) = makeDatePicker(mode: .date, style: .wheels, locale: "de_DE")
        de.date = date(2026, 12, 14)
        let w2 = wheels(de)
        #expect(w2.columns == [.day, .month, .year])
        #expect(shown(w2, .month) == "Dezember")

        let (_, ym) = makeDatePicker(mode: .yearAndMonth, style: .automatic)
        #expect(ym.datePickerStyle == .wheels)
        #expect(wheels(ym).columns == [.month, .year])
    }

    @Test func turningAWheelChangesTheDateAndSendsValueChanged() {
        let (_, picker) = makeDatePicker(mode: .date, style: .wheels)
        picker.date = date(2026, 1, 31)
        var changes = 0
        picker.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        let w = wheels(picker)
        let monthIndex = w.columns.firstIndex(of: .month)!
        // February: the 31st becomes the 28th.
        let row = w.wheels.selectedRow(inComponent: monthIndex) + 1
        w.wheels.selectRow(row, inComponent: monthIndex, animated: false)
        w.pickerView(w.wheels, didSelectRow: row, inComponent: monthIndex)
        #expect(changes == 1)
        #expect(picker.date == date(2026, 2, 28))
        #expect(shown(w, .day) == "28")
        // Setting the date in code sends nothing.
        picker.setDate(date(2027, 5, 1), animated: false)
        #expect(changes == 1)
        #expect(shown(w, .year) == "2027")
    }

    @Test func dateAndTimeWheelsComposeTheDayAndTime() {
        let (_, picker) = makeDatePicker(mode: .dateAndTime, style: .wheels)
        picker.date = date(2026, 6, 10, 9, 30)
        let w = wheels(picker)
        #expect(w.columns == [.dateDay, .hour, .minute, .dayPeriod])
        #expect(shown(w, .dateDay) == "Wed, Jun 10" || shown(w, .dateDay) == "Wed Jun 10")
        let dayIndex = w.columns.firstIndex(of: .dateDay)!
        let periodIndex = w.columns.firstIndex(of: .dayPeriod)!
        w.wheels.selectRow(w.wheels.selectedRow(inComponent: dayIndex) + 1, inComponent: dayIndex, animated: false)
        w.wheels.selectRow(1, inComponent: periodIndex, animated: false)
        w.pickerView(w.wheels, didSelectRow: 1, inComponent: periodIndex)
        #expect(picker.date == date(2026, 6, 11, 21, 30))
    }

    @Test func minimumAndMaximumClampTheDate() {
        let (_, picker) = makeDatePicker(mode: .date, style: .wheels)
        picker.minimumDate = date(2026, 1, 1)
        picker.maximumDate = date(2026, 12, 31)
        picker.date = date(2030, 1, 1)
        #expect(picker.date == date(2026, 12, 31))
        picker.date = date(2020, 1, 1)
        #expect(picker.date == date(2026, 1, 1))
        // A year past the maximum is greyed out, and picking it springs back.
        let w = wheels(picker)
        let yearIndex = w.columns.firstIndex(of: .year)!
        let row = w.wheels.selectedRow(inComponent: yearIndex) + 2
        let title = w.pickerView(w.wheels, attributedTitleForRow: row, forComponent: yearIndex)!
        let gray = title.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect((gray?.cgColor.alpha ?? 1) < 0.5)
        w.wheels.selectRow(row, inComponent: yearIndex, animated: false)
        w.pickerView(w.wheels, didSelectRow: row, inComponent: yearIndex)
        #expect(picker.date == date(2026, 12, 31))
        #expect(shown(w, .year) == "2026")
    }

    @Test func minuteIntervalRoundsAndSteps() {
        let (_, picker) = makeDatePicker(mode: .time, style: .wheels)
        picker.minuteInterval = 15
        picker.date = date(2026, 1, 1, 10, 53)
        #expect(picker.date == date(2026, 1, 1, 11, 0))
        let w = wheels(picker)
        #expect(w.wheels.numberOfRows(inComponent: 1) % 4 == 0)
        #expect(shown(w, .minute) == "00")
        picker.roundsToMinuteInterval = false
        picker.date = date(2026, 1, 1, 10, 52)
        #expect(picker.date == date(2026, 1, 1, 10, 52))
    }

    @Test func countDownTimer() {
        let (_, picker) = makeDatePicker(mode: .countDownTimer, style: .inline)
        #expect(picker.datePickerStyle == .wheels)
        picker.countDownDuration = 5400 + 59
        #expect(picker.countDownDuration == 5400)
        let w = wheels(picker)
        #expect(shown(w, .countDownHours) == "1")
        #expect(shown(w, .countDownMinutes) == "30")
        var changes = 0
        picker.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        // Zero springs to a minute.
        w.wheels.selectRow(w.wheels.selectedRow(inComponent: 0) - 1, inComponent: 0, animated: false)
        w.wheels.selectRow(w.wheels.selectedRow(inComponent: 1) - 30, inComponent: 1, animated: false)
        w.pickerView(w.wheels, didSelectRow: 0, inComponent: 1)
        #expect(picker.countDownDuration == 60)
        #expect(changes == 1)
    }

    @Test func inlineCalendarPicksADayAndKeepsTheTime() {
        let (_, picker) = makeDatePicker(mode: .dateAndTime, style: .inline)
        picker.date = date(2026, 12, 14, 8, 45)
        var changes = 0
        picker.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        let inline = picker._content as! _DatePickerInline
        #expect(inline.grid.year == 2026 && inline.grid.month == 12)
        #expect(inline.grid.isDaySelected(_Day(year: 2026, month: 12, day: 14)))
        inline.grid.onTapDay?(_Day(year: 2026, month: 12, day: 20))
        #expect(picker.date == date(2026, 12, 20, 8, 45))
        #expect(changes == 1)
        // The next month button.
        inline.grid.nextButton.sendActions(for: .touchUpInside)
        #expect(inline.grid.month == 1 && inline.grid.year == 2027)
        #expect(picker.intrinsicContentSize.height > inline.grid.preferredHeight)
    }

    @Test func inlineCalendarDisablesDaysOutOfRange() {
        let (_, picker) = makeDatePicker(mode: .date, style: .inline)
        picker.minimumDate = date(2026, 12, 10)
        picker.maximumDate = date(2026, 12, 20)
        picker.date = date(2026, 12, 14)
        let inline = picker._content as! _DatePickerInline
        #expect(!inline.grid.daysView.canPick(_Day(year: 2026, month: 12, day: 9)))
        #expect(inline.grid.daysView.canPick(_Day(year: 2026, month: 12, day: 10)))
        #expect(!inline.grid.daysView.canPick(_Day(year: 2026, month: 12, day: 21)))
        #expect(!inline.grid.nextButton.isEnabled)
        #expect(!inline.grid.previousButton.isEnabled)
    }

    @Test func compactButtonsOpenACardThatEditsThePicker() {
        let (window, picker) = makeDatePicker(mode: .dateAndTime, style: .compact)
        picker.date = date(2026, 12, 14, 9, 41)
        let compact = picker._content as! _DatePickerCompact
        let pills = compact.subviews.compactMap { $0 as? _DatePickerPill }
        #expect(pills.count == 2)
        #expect((pills[0].subviews.first as? UILabel)?.text == "Dec 14, 2026")
        // Newer ICU puts a narrow no-break space before AM.
        #expect((pills[1].subviews.first as? UILabel)?.text?.replacingOccurrences(of: "\u{202F}", with: " ") == "9:41 AM")
        var events: [String] = []
        picker.addAction(UIAction { _ in events.append("changed") }, for: .valueChanged)
        picker.addAction(UIAction { _ in events.append("begin") }, for: .editingDidBegin)
        picker.addAction(UIAction { _ in events.append("end") }, for: .editingDidEnd)

        pills[0].sendActions(for: .touchUpInside)
        let popover = _PickerPopover.current
        #expect(popover != nil)
        #expect(popover?.superview === window)
        let inner = (popover?.content as? _PopoverContent)?.inner as? UIDatePicker
        #expect(inner?.datePickerMode == .date)
        #expect(inner?.datePickerStyle == .inline)
        // Picking a day in the card changes the date and keeps the time.
        (inner?._content as? _DatePickerInline)?.grid.onTapDay?(_Day(year: 2026, month: 12, day: 24))
        #expect(picker.date == date(2026, 12, 24, 9, 41))
        #expect((pills[0].subviews.first as? UILabel)?.text == "Dec 24, 2026")
        popover?.dismiss(animated: false)
        #expect(_PickerPopover.current == nil)
        #expect(events == ["begin", "changed", "end"])

        // The time button opens wheels.
        pills[1].sendActions(for: .touchUpInside)
        let timePicker = (_PickerPopover.current?.content as? _PopoverContent)?.inner as? UIDatePicker
        #expect(timePicker?.datePickerMode == .time)
        #expect(timePicker?.datePickerStyle == .wheels)
        _PickerPopover.current?.dismiss(animated: false)
    }

    @Test func compactCardClosesWhenThePickerLeavesTheWindow() {
        let (window, picker) = makeDatePicker(mode: .date, style: .compact)
        var ended = 0
        picker.addAction(UIAction { _ in ended += 1 }, for: .editingDidEnd)
        let pill = (picker._content as! _DatePickerCompact).subviews.compactMap { $0 as? _DatePickerPill }[0]
        pill.sendActions(for: .touchUpInside)
        #expect(_PickerPopover.current?.superview === window)
        picker.removeFromSuperview()
        #expect(_PickerPopover.current == nil)
        #expect(!window.subviews.contains { $0 is _PickerPopover })
        #expect(ended == 1)
    }

    @Test func switchingToATimeModeRoundsTheDate() {
        let (_, picker) = makeDatePicker(mode: .date, style: .wheels)
        picker.minuteInterval = 15
        picker.date = date(2026, 1, 1, 10, 53)
        #expect(picker.date == date(2026, 1, 1, 10, 53))
        picker.datePickerMode = .time
        #expect(picker.date == date(2026, 1, 1, 11, 0))
    }
}
}
