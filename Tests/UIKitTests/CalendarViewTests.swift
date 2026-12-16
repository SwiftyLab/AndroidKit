import Foundation
import Testing
@testable import UIKit

@MainActor private final class CalendarRecorder: NSObject, UICalendarViewDelegate, UICalendarSelectionSingleDateDelegate,
    UICalendarSelectionMultiDateDelegate, UICalendarSelectionWeekOfYearDelegate {
    var calls: [String] = []
    var decorated: [Int] = []
    var blockedDay: Int?

    func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
        decorated.append(dateComponents.day ?? 0)
        return dateComponents.day == 5 ? .default(color: .systemRed, size: .large) : nil
    }
    func calendarView(_ calendarView: UICalendarView, didChangeVisibleDateComponentsFrom previousDateComponents: DateComponents) {
        calls.append("visible from \(previousDateComponents.month ?? 0)")
    }
    func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
        dateComponents?.day != blockedDay
    }
    func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
        calls.append("single \(dateComponents?.day ?? 0)")
    }
    func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didSelectDate dateComponents: DateComponents) {
        calls.append("select \(dateComponents.day ?? 0)")
    }
    func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didDeselectDate dateComponents: DateComponents) {
        calls.append("deselect \(dateComponents.day ?? 0)")
    }
    func week(ofYearSelection selection: UICalendarSelectionWeekOfYear, didSelectWeekOfYear weekOfYearComponents: DateComponents?) {
        calls.append("week \(weekOfYearComponents?.weekOfYear ?? 0)")
    }
}

@MainActor private func makeCalendar(_ recorder: CalendarRecorder) -> (UIWindow, UICalendarView) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    window.isHidden = false
    let view = UICalendarView()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 1
    view.calendar = calendar
    view.locale = Locale(identifier: "en_US")
    view.delegate = recorder
    view.frame = CGRect(x: 0, y: 0, width: 360, height: view.intrinsicContentSize.height)
    window.addSubview(view)
    view.visibleDateComponents = DateComponents(year: 2026, month: 12)
    window.layoutIfNeeded()
    return (window, view)
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct CalendarViewTests {
    @Test func showsTheMonthWithDecorations() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        #expect(view.visibleDateComponents.year == 2026 && view.visibleDateComponents.month == 12)
        #expect(view.wantsDateDecorations)
        #expect(view.availableDateRange.start == .distantPast)
        // December 2026 starts on a Tuesday: two blanks with Sunday first.
        #expect(view._grid.leadingBlanks == 2)
        #expect(view._grid.daysInMonth == 31)
        #expect(view._grid.titleControl.title == "December 2026")
        #expect(recorder.decorated.contains(5))
        recorder.decorated = []
        view.reloadDecorations(forDateComponents: [DateComponents(year: 2026, month: 12, day: 9)], animated: false)
        #expect(recorder.decorated == [9])
        // Day elements for the screen reader.
        let elements = view._grid.daysView.accessibilityElements ?? []
        #expect(elements.count == 31)
        #expect((elements[13] as? UIAccessibilityElement)?.accessibilityLabel?.contains("December 14, 2026") == true)
    }

    @Test func singleDateSelection() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        let selection = UICalendarSelectionSingleDate(delegate: recorder)
        view.selectionBehavior = selection
        recorder.blockedDay = 13
        #expect(selection.delegate === recorder)
        #expect(!view._grid.daysView.canPick(_Day(year: 2026, month: 12, day: 13)))
        view._grid.onTapDay?(_Day(year: 2026, month: 12, day: 14))
        #expect(selection.selectedDate?.day == 14)
        #expect(recorder.calls == ["single 14"])
        // In code: no delegate call, and the month follows.
        selection.setSelected(DateComponents(year: 2027, month: 3, day: 2), animated: false)
        #expect(view.visibleDateComponents.month == 3)
        #expect(recorder.calls == ["single 14"])
        #expect(view._grid.isDaySelected(_Day(year: 2027, month: 3, day: 2)))
    }

    @Test func multiDateSelectionToggles() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        let selection = UICalendarSelectionMultiDate(delegate: recorder)
        view.selectionBehavior = selection
        view._grid.onTapDay?(_Day(year: 2026, month: 12, day: 1))
        view._grid.onTapDay?(_Day(year: 2026, month: 12, day: 2))
        view._grid.onTapDay?(_Day(year: 2026, month: 12, day: 1))
        #expect(recorder.calls == ["select 1", "select 2", "deselect 1"])
        #expect(selection.selectedDates.map(\.day) == [2])
    }

    @Test func weekOfYearSelection() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        let selection = UICalendarSelectionWeekOfYear(delegate: recorder)
        view.selectionBehavior = selection
        view._grid.onTapDay?(_Day(year: 2026, month: 12, day: 16))
        let week = selection.selectedWeekOfYear
        #expect(week?.weekOfYear != nil)
        #expect(recorder.calls.count == 1)
        let first = view._grid.selectedWeekDay()
        #expect(first == _Day(year: 2026, month: 12, day: 13))
    }

    @Test func monthNavigationAndAvailableRange() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        view._grid.nextButton.sendActions(for: .touchUpInside)
        #expect(view.visibleDateComponents.year == 2027 && view.visibleDateComponents.month == 1)
        #expect(recorder.calls == ["visible from 12"])
        view.setVisibleDateComponents(DateComponents(year: 2026, month: 6), animated: false)
        #expect(recorder.calls.count == 1)
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let start = c.date(from: DateComponents(year: 2026, month: 6, day: 10))!
        let end = c.date(from: DateComponents(year: 2026, month: 7, day: 20))!
        view.availableDateRange = DateInterval(start: start, end: end)
        #expect(!view._grid.previousButton.isEnabled)
        #expect(view._grid.nextButton.isEnabled)
        #expect(!view._grid.daysView.canPick(_Day(year: 2026, month: 6, day: 9)))
        #expect(view._grid.daysView.canPick(_Day(year: 2026, month: 6, day: 10)))
        // A range elsewhere moves the visible month into it.
        let later = c.date(from: DateComponents(year: 2030, month: 2, day: 1))!
        view.availableDateRange = DateInterval(start: later, end: later.addingTimeInterval(86400 * 40))
        #expect(view.visibleDateComponents.year == 2030 && view.visibleDateComponents.month == 2)
    }

    @Test func monthYearWheelsChangeTheMonth() {
        let recorder = CalendarRecorder()
        let (_, view) = makeCalendar(recorder)
        let grid = view._grid
        grid.titleControl.sendActions(for: .touchUpInside)
        #expect(grid.isExpanded)
        #expect(grid.daysView.isHidden)
        let picker = grid.subviews.compactMap { $0 as? UIPickerView }.first!
        #expect(picker.numberOfComponents == 2)
        // Month first in English: pick March.
        picker.selectRow(2, inComponent: 0, animated: false)
        picker.delegate?.pickerView(picker, didSelectRow: 2, inComponent: 0)
        #expect(view.visibleDateComponents.month == 3)
        grid.titleControl.sendActions(for: .touchUpInside)
        #expect(!grid.isExpanded)
    }

    @Test func decorationKinds() {
        let custom = UICalendarView.Decoration.customView { UIView() }
        if case .custom = custom._kind {} else { Issue.record("not custom") }
        let image = UICalendarView.Decoration.image(nil, color: .red, size: .small)
        if case .image(_, _, let size) = image._kind { #expect(size == .small) } else { Issue.record("not image") }
    }
}
}
