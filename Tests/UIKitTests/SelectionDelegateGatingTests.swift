import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SelectionDelegateGatingTests {
        @MainActor private final class CalendarGate: NSObject, UICalendarSelectionMultiDateDelegate,
                                                      UICalendarSelectionWeekOfYearDelegate {
            var allowsRemoval = false
            var blockedWeek: Int?
            var selected: [Int] = []
            var removed: [Int] = []
            var weeks: [Int] = []
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, canSelectDate date: DateComponents) -> Bool {
                date.day != 15
            }
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, canDeselectDate date: DateComponents) -> Bool {
                allowsRemoval
            }
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didSelectDate date: DateComponents) {
                if let day = date.day { selected.append(day) }
            }
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didDeselectDate date: DateComponents) {
                if let day = date.day { removed.append(day) }
            }
            func week(ofYearSelection selection: UICalendarSelectionWeekOfYear, canSelectWeekOfYear date: DateComponents?) -> Bool {
                date?.weekOfYear != blockedWeek
            }
            func week(ofYearSelection selection: UICalendarSelectionWeekOfYear, didSelectWeekOfYear date: DateComponents?) {
                if let week = date?.weekOfYear { weeks.append(week) }
            }
        }

        @Test func switchingBetweenIndividualDatesAndWeeksRechecksTheDelegate() throws {
            useTestFonts()
            let calendar = UICalendarView(frame: CGRect(x: 0, y: 0, width: 360, height: 450))
            calendar.calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")
            calendar.visibleDateComponents = DateComponents(year: 2026, month: 12)
            let delegate = CalendarGate()
            let grid = calendar._grid
            let monday = _Day(year: 2026, month: 12, day: 14)
            let tuesday = _Day(year: 2026, month: 12, day: 15)
            calendar.selectionBehavior = UICalendarSelection()
            #expect(grid.daysView.canPick(monday))
            grid.onTapDay?(monday)
            #expect(!grid.isDaySelected(monday))

            let multiple = UICalendarSelectionMultiDate(delegate: delegate)
            calendar.selectionBehavior = multiple
            #expect(!grid.daysView.canPick(tuesday))
            #expect(grid.daysView.canPick(monday))
            grid.onTapDay?(monday)
            #expect(grid.isDaySelected(monday) && !grid.daysView.canPick(monday))
            delegate.allowsRemoval = true
            multiple.updateSelectableDates()
            #expect(grid.daysView.canPick(monday))
            grid.onTapDay?(monday)
            #expect(delegate.selected == [14] && delegate.removed == [14])
            #expect(multiple.selectedDates.isEmpty && !grid.isDaySelected(monday))

            let weeks = UICalendarSelectionWeekOfYear(delegate: delegate)
            calendar.selectionBehavior = weeks
            #expect(grid.daysView.canPick(monday))
            grid.onTapDay?(monday)
            let week = try #require(weeks.selectedWeekOfYear?.weekOfYear)
            delegate.blockedWeek = week
            weeks.updateSelectableDates()
            #expect(!grid.daysView.canPick(tuesday))
            #expect(grid.daysView.canPick(_Day(year: 2026, month: 12, day: 21)))
            #expect(delegate.weeks == [week])
        }

        @MainActor private final class PressGate: NSObject, UIGestureRecognizerDelegate, @preconcurrency SelectorPerforming {
            var approved = false
            var checks = 0
            var actions: [String] = []

            func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
                checks += 1
                return approved
            }
            func perform(_ selector: Selector, with object: Any?) { actions.append(selector.name) }
        }

        @Test func pressFilteringPrecedesDelegateAndRemovingTargetsKeepsIndependentSelectors() {
            let gesture = UITapGestureRecognizer()
            let gate = PressGate()
            let observer = PressGate()
            gesture.delegate = gate
            let select = UIPress(phase: .began, type: .select, timestamp: 1, key: UIKey(), responder: nil, window: nil)
            gesture.allowedPressTypes = []
            #expect(!gesture._shouldReceive(select) && gate.checks == 0)
            gesture.allowedPressTypes = [NSNumber(value: select.type.rawValue)]
            #expect(!gesture._shouldReceive(select))
            gate.approved = true
            #expect(gesture._shouldReceive(select) && gate.checks == 2)
            gesture.addTarget(gate, action: "first:")
            gesture.addTarget(gate, action: "second:")
            gesture.addTarget(observer, action: "first:")
            gesture.removeTarget(gate, action: "first:")
            gesture.state = .ended
            #expect(gate.actions == ["second:"] && observer.actions == ["first:"])
        }

        @Test func ignoringAPointerTouchReleasesThePrimaryButtonAndUnblocksDependentGestures() {
            let pointer = UITouch()
            pointer.type = .indirectPointer
            let event = UIEvent()
            let primary = UIGestureRecognizer()
            let follower = UIGestureRecognizer()
            follower.require(toFail: primary)
            follower.require(toFail: primary)
            pointer._gestureRecognizers = [primary, follower]
            primary._deliver([pointer], event: event)
            follower._deliver([pointer], event: event)
            #expect(primary.buttonMask == .primary && pointer._gestureRecognizers.count == 2)
            follower.state = .ended
            #expect(follower.state == .possible)
            primary.ignore(pointer, for: event)
            #expect(primary.buttonMask.isEmpty && primary.numberOfTouches == 0)
            #expect(pointer._gestureRecognizers.count == 1)
            primary.state = .failed
            #expect(follower.state == .ended)
        }
    }
}
