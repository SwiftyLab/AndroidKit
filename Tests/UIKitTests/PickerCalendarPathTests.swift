import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PickerCalendarPathTests {
        private var calendar: Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            return calendar
        }

        private func makePicker(in window: UIWindow) -> UIDatePicker {
            useTestFonts()
            let picker = UIDatePicker(frame: CGRect(x: 10, y: 50, width: 360, height: 440))
            picker.locale = Locale(identifier: "en_US")
            picker.calendar = calendar
            picker.timeZone = calendar.timeZone
            picker.datePickerMode = .dateAndTime
            picker.preferredDatePickerStyle = .inline
            window.addSubview(picker)
            window.isHidden = false
            window.layoutIfNeeded()
            return picker
        }

        @Test func inlineDateAndTimeControlsTakePrecedenceOverTheParentTapGesture() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 800))
            let picker = makePicker(in: window)
            defer {
                _PickerPopover.current?.dismiss(animated: false)
                window.isHidden = true
            }
            let instant = try #require(calendar.date(from: DateComponents(year: 2028, month: 2, day: 19, hour: 8,
                                                                           minute: 30, second: 45)))
            picker.minuteInterval = 15
            picker.date = instant
            #expect(picker.date == instant.addingTimeInterval(-45))
            let inline = try #require(picker._content as? _DatePickerInline)
            let grid = inline.grid
            let pill = try #require(inline.subviews.compactMap { $0 as? _DatePickerPill }.first)
            let ancestorTap = UITapGestureRecognizer(target: nil, action: nil)
            window.addGestureRecognizer(ancestorTap)
            let controls: [UIControl] = [grid.previousButton, grid.titleControl, grid.nextButton, pill]
            for control in controls {
                ancestorTap.numberOfTapsRequired = 1
                #expect(!control.gestureRecognizerShouldBegin(ancestorTap))
                ancestorTap.numberOfTapsRequired = 2
                #expect(control.gestureRecognizerShouldBegin(ancestorTap))
            }
            _TraitChanges.visit(window, nil)
            window.overrideUserInterfaceStyle = .dark
            _TraitChanges.visit(window, nil)
            #expect(controls.allSatisfy { $0.traitCollection.userInterfaceStyle == .dark })
            grid.titleControl.sendActions(for: .touchUpInside)
            window.layoutIfNeeded()
            #expect(grid.daysView.isHidden && grid.isExpanded)
            let columns = try #require(grid.subviews.compactMap { $0 as? UIPickerView }.first)
            columns.selectRow(2, inComponent: 0, animated: false)
            columns.delegate?.pickerView(columns, didSelectRow: 2, inComponent: 0)
            grid.titleControl.sendActions(for: .touchUpInside)
            window.layoutIfNeeded()
            #expect(!grid.daysView.isHidden && grid.month == 3)
            var edits: [Date] = []
            picker.addAction(UIAction { [weak picker] _ in
                if let picker { edits.append(picker.date) }
            }, for: .valueChanged)
            let first = try #require(grid.daysView.accessibilityElements?.first as? UIAccessibilityElement)
            #expect(first.accessibilityActivate())
            let expected = try #require(calendar.date(from: DateComponents(year: 2028, month: 3, day: 1, hour: 8, minute: 30)))
            #expect(edits == [expected])
            pill.sendActions(for: .touchUpInside)
            let timePicker = try #require((_PickerPopover.current?.content as? _PopoverContent)?.inner as? UIDatePicker)
            #expect(timePicker.datePickerMode == .time)
            let wheels = try #require(timePicker._content as? _DatePickerWheels)
            wheels.accessibilityElements = []
            #expect(wheels.accessibilityElements?.first as? UIPickerView === wheels.wheels)
            let component = try #require(wheels.columns.firstIndex(of: .minute))
            let row = wheels.wheels.selectedRow(inComponent: component) + 1
            wheels.wheels.selectRow(row, inComponent: component, animated: false)
            wheels.pickerView(wheels.wheels, didSelectRow: row, inComponent: component)
            #expect(edits == [expected, expected.addingTimeInterval(900)])
            #expect(picker.date == timePicker.date)
        }

        @Test func oneSidedBoundsSurviveCalendarRebuildsAndDisableOnlyOutOfRangeDays() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 800))
            let picker = makePicker(in: window)
            defer { window.isHidden = true }
            let limit = try #require(calendar.date(from: DateComponents(year: 2028, month: 2, day: 14)))
            picker.date = limit
            picker.maximumDate = limit
            let capped = try #require(picker._content as? _DatePickerInline)
            #expect(capped.grid.availableRange?.start == .distantPast)
            #expect(!capped.grid.nextButton.isEnabled && capped.grid.previousButton.isEnabled)
            let later = _Day(year: 2028, month: 2, day: 15)
            let earlier = _Day(year: 2028, month: 2, day: 13)
            #expect(!capped.grid.daysView.canPick(later) && capped.grid.daysView.canPick(earlier))
            picker.maximumDate = nil
            picker.minimumDate = limit
            let floored = try #require(picker._content as? _DatePickerInline)
            #expect(floored.grid.availableRange?.end == .distantFuture)
            #expect(floored.grid.nextButton.isEnabled && !floored.grid.previousButton.isEnabled)
            #expect(floored.grid.daysView.canPick(later) && !floored.grid.daysView.canPick(earlier))
            picker.maximumDate = limit.addingTimeInterval(-86400)
            let unrestricted = try #require(picker._content as? _DatePickerInline)
            #expect(unrestricted.grid.availableRange == nil)
            #expect(unrestricted.grid.daysView.canPick(later) && unrestricted.grid.daysView.canPick(earlier))
        }
    }
}
