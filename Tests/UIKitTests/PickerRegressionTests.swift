import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

@MainActor private final class FixedRows: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
    var titleCalls = 0
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 20 }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        titleCalls += 1
        return "Row \(row)"
    }
}

@MainActor private final class SearchLog: NSObject, UISearchBarDelegate {
    var texts: [String] = []
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { texts.append(searchText) }
}

@MainActor private final class ScopeLog: NSObject, UISearchBarDelegate {
    var calls: [String] = []
    func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) { calls.append("scope \(selectedScope)") }
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) { calls.append("cancel") }
}

@MainActor private final class SingleDateLog: NSObject, UICalendarSelectionSingleDateDelegate {
    var selected: [Int?] = []
    var allowsClearing = true
    func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
        selected.append(dateComponents?.day)
    }
    func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
        dateComponents != nil || allowsClearing
    }
}

@MainActor private func utc() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

@MainActor private func makeWindow() -> UIWindow {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    window.isHidden = false
    return window
}

@MainActor private func makeDatePicker(_ window: UIWindow, mode: UIDatePicker.Mode, style: UIDatePickerStyle) -> UIDatePicker {
    let picker = UIDatePicker()
    picker.locale = Locale(identifier: "en_US")
    picker.calendar = utc()
    picker.timeZone = TimeZone(identifier: "UTC")
    picker.datePickerMode = mode
    picker.preferredDatePickerStyle = style
    picker.frame = CGRect(x: 20, y: 100, width: 360, height: picker.intrinsicContentSize.height)
    window.addSubview(picker)
    window.layoutIfNeeded()
    return picker
}

extension SharedStateTests {
/// Regression tests for the pickers, the calendar view and the search bar.
@MainActor @Suite(.serialized) struct PickerRegressionTests {
    @Test func resizingAPickerKeepsItsSelectedRowCentred() {
        let rows = FixedRows()
        let window = makeWindow()
        let picker = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
        picker.dataSource = rows
        picker.delegate = rows
        window.addSubview(picker)
        window.layoutIfNeeded()
        picker.selectRow(7, inComponent: 0, animated: false)
        for height: CGFloat in [160, 300, 120] {
            picker.frame.size.height = height
            window.layoutIfNeeded()
            let wheel = picker._wheels[0]
            #expect(picker.selectedRow(inComponent: 0) == 7)
            #expect(wheel.centeredRow == 7)
            // The selected row's view sits in the middle of the wheel.
            let view = picker.view(forRow: 7, forComponent: 0)
            #expect(abs((view?.center.y ?? 0) - wheel.contentOffset.y - height / 2) < 0.5)
        }
    }

    @Test func layoutWithNothingNewDoesNotMakeTheRowsAgain() {
        let rows = FixedRows()
        let window = makeWindow()
        let picker = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
        picker.dataSource = rows
        picker.delegate = rows
        window.addSubview(picker)
        window.layoutIfNeeded()
        let calls = rows.titleCalls
        let first = picker.view(forRow: 0, forComponent: 0)
        picker._wheels[0].setNeedsLayout()
        picker.setNeedsLayout()
        window.layoutIfNeeded()
        #expect(rows.titleCalls == calls)
        #expect(picker.view(forRow: 0, forComponent: 0) === first)
        // A reload does.
        picker.reloadAllComponents()
        #expect(rows.titleCalls > calls)
    }

    @Test func aDatePickersPartsAreReachableByTheScreenReader() {
        let window = makeWindow()
        let wheels = makeDatePicker(window, mode: .date, style: .wheels)
        wheels.date = utc().date(from: DateComponents(year: 2026, month: 12, day: 14))!
        #expect(!wheels.isAccessibilityElement)
        var elements = _AccessibilityTree.elements(in: window).map(\.object)
        let columns = elements.compactMap { $0 as? _PickerWheel }
        #expect(columns.count == 3)
        // Each wheel says what it is and reads its value without a position among the repeated rows.
        #expect(columns.map(\.accessibilityLabel) == ["Month", "Day", "Year"])
        #expect(columns.map(\.accessibilityValue) == ["December", "14", "2026"])
        #expect(columns.allSatisfy { $0.accessibilityTraits.contains(.adjustable) })
        columns[1].accessibilityIncrement()
        #expect(wheels.date == utc().date(from: DateComponents(year: 2026, month: 12, day: 15))!)
        wheels.removeFromSuperview()

        let compact = makeDatePicker(window, mode: .dateAndTime, style: .compact)
        elements = _AccessibilityTree.elements(in: window).map(\.object)
        #expect(elements.compactMap { $0 as? _DatePickerPill }.count == 2)
        #expect(!elements.contains { $0 === compact })
        compact.removeFromSuperview()

        let inline = makeDatePicker(window, mode: .date, style: .inline)
        inline.date = utc().date(from: DateComponents(year: 2026, month: 12, day: 14))!
        elements = _AccessibilityTree.elements(in: window).map(\.object)
        #expect(elements.compactMap { $0 as? _CalendarDayElement }.count == 31)
        #expect(elements.contains { $0 is _CalendarTitleControl })
    }

    @Test func aPickerViewsOwnWheelsStillReadTheirPosition() {
        let rows = FixedRows()
        let window = makeWindow()
        let picker = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
        picker.dataSource = rows
        picker.delegate = rows
        window.addSubview(picker)
        window.layoutIfNeeded()
        #expect(picker._wheels[0].accessibilityValue == "Row 0, 1 of 20")
    }

    @Test func aDatePickerWithoutATimeZoneUsesItsCalendars() {
        let picker = UIDatePicker()
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        picker.calendar = tokyo
        #expect(picker.timeZone == nil)
        #expect(picker._cal.timeZone.identifier == "Asia/Tokyo")
        picker.timeZone = TimeZone(identifier: "America/New_York")
        #expect(picker._cal.timeZone.identifier == "America/New_York")
    }

    @Test func aMinimumAfterTheMaximumIsIgnored() {
        let window = makeWindow()
        let picker = makeDatePicker(window, mode: .date, style: .inline)
        let cal = utc()
        let day = cal.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        picker.minimumDate = cal.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        picker.maximumDate = cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        picker.date = day
        #expect(picker.date == day)
        #expect(picker.minimumDate != nil && picker.maximumDate != nil)
        let grid = (picker._content as! _DatePickerInline).grid
        #expect(grid.availableRange == nil)
        #expect(grid.daysView.canPick(_Day(year: 2026, month: 12, day: 20)))
        // A valid range limits again.
        picker.maximumDate = cal.date(from: DateComponents(year: 2027, month: 2, day: 1))!
        #expect(picker.date == cal.date(from: DateComponents(year: 2027, month: 1, day: 1))!)
    }

    @Test func tappingTheSelectedDateClearsItUnlessTheDelegateRefuses() {
        let window = makeWindow()
        let view = UICalendarView()
        view.calendar = utc()
        view.locale = Locale(identifier: "en_US")
        view.frame = CGRect(x: 0, y: 0, width: 360, height: view.intrinsicContentSize.height)
        window.addSubview(view)
        view.visibleDateComponents = DateComponents(year: 2026, month: 12)
        let log = SingleDateLog()
        let selection = UICalendarSelectionSingleDate(delegate: log)
        view.selectionBehavior = selection
        let day = _Day(year: 2026, month: 12, day: 14)
        view._grid.onTapDay?(day)
        view._grid.onTapDay?(day)
        #expect(selection.selectedDate == nil)
        #expect(log.selected == [14, nil])
        log.allowsClearing = false
        view._grid.onTapDay?(day)
        view._grid.onTapDay?(day)
        #expect(selection.selectedDate?.day == 14)
        #expect(log.selected == [14, nil, 14])
    }

    @Test func monthAndYearWheelsStayInTheAvailableRange() {
        let window = makeWindow()
        let view = UICalendarView()
        let cal = utc()
        view.calendar = cal
        view.locale = Locale(identifier: "en_US")
        view.frame = CGRect(x: 0, y: 0, width: 360, height: view.intrinsicContentSize.height)
        window.addSubview(view)
        view.visibleDateComponents = DateComponents(year: 2026, month: 6)
        view.availableDateRange = DateInterval(start: cal.date(from: DateComponents(year: 2026, month: 3, day: 10))!,
                                               end: cal.date(from: DateComponents(year: 2026, month: 9, day: 20))!)
        let grid = view._grid
        grid.toggleExpanded()
        let picker = grid.subviews.compactMap { $0 as? UIPickerView }.first!
        // January is before the range: the calendar goes to March, and so does the wheel.
        picker.selectRow(0, inComponent: 0, animated: false)
        picker.delegate?.pickerView(picker, didSelectRow: 0, inComponent: 0)
        #expect(view.visibleDateComponents.month == 3)
        #expect(picker.selectedRow(inComponent: 0) == 2)
        picker.selectRow(11, inComponent: 0, animated: false)
        picker.delegate?.pickerView(picker, didSelectRow: 11, inComponent: 0)
        #expect(view.visibleDateComponents.month == 9)
        #expect(picker.selectedRow(inComponent: 0) == 8)
        // December to January crosses the year for the range check.
        grid.toggleExpanded()
        view.availableDateRange = DateInterval(start: .distantPast, end: cal.date(from: DateComponents(year: 2026, month: 12, day: 31))!)
        view.visibleDateComponents = DateComponents(year: 2026, month: 12)
        #expect(!grid.canShowMonth(offset: 1))
        #expect(grid.canShowMonth(offset: -12))
    }

    @Test func theClearButtonTellsTheSearchBarsDelegate() {
        Platforms.current = HeadlessPlatform()
        _ = UIResponder._firstResponder?.resignFirstResponder()
        let window = makeWindow()
        let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 375, height: 56))
        let log = SearchLog()
        bar.delegate = log
        window.addSubview(bar)
        window.layoutIfNeeded()
        #expect(bar.becomeFirstResponder())
        bar.searchTextField.insertText("kiwi")
        window.layoutIfNeeded()
        let clear = bar.searchTextField.subviews.first { $0 is _TextFieldClearButton } as? UIControl
        #expect(clear?.isHidden == false)
        clear?.sendActions(for: .touchUpInside)
        #expect(bar.text == "")
        #expect(log.texts == ["kiwi", ""])
        _ = bar.resignFirstResponder()
    }

    @Test func aTintSetOnTheMagnifierColorsIt() {
        let field = UISearchTextField(frame: CGRect(x: 0, y: 0, width: 300, height: 36))
        let glyph = field.leftView as! _SearchGlyphView
        let gray = glyph.color
        // The inherited tint leaves it gray.
        field.tintColor = .systemRed
        #expect(glyph.color === gray)
        field.leftView?.tintColor = .white
        #expect(glyph.color == .white)
    }

    @Test func touchesReachTheControlsInsideAScrollView() {
        Platforms.current = HeadlessPlatform()
        _ = UIResponder._firstResponder?.resignFirstResponder()
        let window = makeWindow()
        let scroll = UIScrollView(frame: window.bounds)
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let driver = ScrollTouchDriver(window: window)

        // A scope button.
        let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
        bar.scopeButtonTitles = ["All", "Tree", "Bush", "Vine"]
        bar.showsScopeBar = true
        bar.showsCancelButton = true
        let log = ScopeLog()
        bar.delegate = log
        scroll.addSubview(bar)
        window.layoutIfNeeded()
        let scope = bar.subviews.compactMap { $0 as? _SearchScopeBar }.first!
        let third = scope.convert(CGPoint(x: scope.bounds.width * 5 / 8, y: scope.bounds.midY), to: window)
        driver.tap(third)
        #expect(bar.selectedScopeButtonIndex == 2)
        #expect(log.calls == ["scope 2"])
        // The Cancel button.
        let cancel = bar.subviews.compactMap { $0 as? UIButton }.first!
        driver.tap(cancel.convert(CGPoint(x: cancel.bounds.midX, y: cancel.bounds.midY), to: window))
        #expect(log.calls == ["scope 2", "cancel"])

        // A day of a calendar view.
        let calendarView = UICalendarView()
        calendarView.calendar = utc()
        calendarView.locale = Locale(identifier: "en_US")
        calendarView.frame = CGRect(x: 20, y: 120, width: 360, height: calendarView.intrinsicContentSize.height)
        scroll.addSubview(calendarView)
        calendarView.visibleDateComponents = DateComponents(year: 2026, month: 12)
        let selection = UICalendarSelectionSingleDate(delegate: nil)
        calendarView.selectionBehavior = selection
        window.layoutIfNeeded()
        let days = calendarView._grid.daysView
        let cell = days.cellRect(for: 17)
        driver.tap(days.convert(CGPoint(x: cell.midX, y: cell.midY), to: window))
        #expect(selection.selectedDate?.day == 17)
        // The next-month button.
        let next = calendarView._grid.nextButton
        driver.tap(next.convert(CGPoint(x: next.bounds.midX, y: next.bounds.midY), to: window))
        #expect(calendarView.visibleDateComponents.month == 1 && calendarView.visibleDateComponents.year == 2027)

        // A compact date picker's button opens its card; a tap outside the card closes it.
        let picker = UIDatePicker()
        picker.locale = Locale(identifier: "en_US")
        picker.datePickerMode = .date
        picker.preferredDatePickerStyle = .compact
        picker.frame = CGRect(origin: CGPoint(x: 20, y: 640), size: picker.intrinsicContentSize)
        scroll.addSubview(picker)
        window.layoutIfNeeded()
        let pill = (picker._content as! _DatePickerCompact).subviews.compactMap { $0 as? _DatePickerPill }[0]
        driver.tap(pill.convert(CGPoint(x: pill.bounds.midX, y: pill.bounds.midY), to: window))
        let popover = _PickerPopover.current
        #expect(popover != nil)
        #expect(pill.isOpen)
        // Inside the card, away from its controls: it stays.
        if let card = popover?.card {
            driver.tap(card.convert(CGPoint(x: card.bounds.midX, y: card.bounds.maxY - 3), to: window))
            #expect(_PickerPopover.current === popover)
        }
        driver.tap(CGPoint(x: 5, y: 795))
        #expect(_PickerPopover.current == nil)
        #expect(!pill.isOpen)
        popover?.removeFromSuperview()
    }

    @Test func viewsAreReleasedAfterUse() {
        Platforms.current = HeadlessPlatform()
        let window = makeWindow()
        weak var picker: UIPickerView?
        weak var datePicker: UIDatePicker?
        weak var inlinePicker: UIDatePicker?
        weak var calendarView: UICalendarView?
        weak var searchBar: UISearchBar?
        let rows = FixedRows()
        do {
            let p = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
            p.dataSource = rows
            p.delegate = rows
            window.addSubview(p)
            let d = makeDatePicker(window, mode: .dateAndTime, style: .wheels)
            let i = makeDatePicker(window, mode: .dateAndTime, style: .inline)
            let c = UICalendarView(frame: CGRect(x: 0, y: 0, width: 360, height: 400))
            c.selectionBehavior = UICalendarSelectionSingleDate(delegate: nil)
            window.addSubview(c)
            c._grid.toggleExpanded()
            let s = UISearchBar(frame: CGRect(x: 0, y: 0, width: 375, height: 56))
            s.scopeButtonTitles = ["A", "B"]
            s.showsScopeBar = true
            window.addSubview(s)
            window.layoutIfNeeded()
            p.selectRow(3, inComponent: 0, animated: false)
            (picker, datePicker, inlinePicker, calendarView, searchBar) = (p, d, i, c, s)
            for view in [p, d, i, c, s] as [UIView] { view.removeFromSuperview() }
        }
        // Nothing but the accessibility tree's pending update may still hold them.
        _ = _AccessibilityTree.elements(in: window)
        #expect(picker == nil)
        #expect(datePicker == nil)
        #expect(inlinePicker == nil)
        #expect(calendarView == nil)
        #expect(searchBar == nil)
    }
}
}
