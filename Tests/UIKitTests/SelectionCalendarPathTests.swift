import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SelectionCalendarPathTests {
        // Leave all the optional permission methods to their defaults.
        private final class SelectionLog: NSObject, UICalendarSelectionMultiDateDelegate, UICalendarSelectionWeekOfYearDelegate {
            var toggles: [Int] = []
            var weeks: [Int] = []
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didSelectDate dateComponents: DateComponents) {
                if let day = dateComponents.day { toggles.append(day) }
            }
            func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didDeselectDate dateComponents: DateComponents) {
                if let day = dateComponents.day { toggles.append(-day) }
            }
            func week(ofYearSelection selection: UICalendarSelectionWeekOfYear, didSelectWeekOfYear week: DateComponents?) {
                if let number = week?.weekOfYear { weeks.append(number) }
            }
        }

        @Test func switchingFromMultipleDatesToWeeksReusesAccessibleDaysWithoutStaleSelection() throws {
            useTestFonts()
            let view = UICalendarView(frame: CGRect(x: 0, y: 0, width: 360, height: 430))
            view.calendar = Calendar(identifier: .gregorian)
            view.locale = Locale(identifier: "en_US")
            view.timeZone = TimeZone(secondsFromGMT: 0)
            view.setVisibleDateComponents(DateComponents(year: 2028), animated: false)
            view.layoutIfNeeded()
            #expect(view.visibleDateComponents.month == 1 && view.visibleDateComponents.year == 2028)
            let log = SelectionLog()
            let multi = UICalendarSelectionMultiDate(delegate: log)
            multi.selectedDates = [DateComponents(year: 2028, month: 1)]
            view.selectionBehavior = multi
            let days = view._grid.daysView
            func accessibleDay(_ day: Int) throws -> _CalendarDayElement {
                let elements = days.accessibilityElements?.compactMap { $0 as? _CalendarDayElement }
                return try #require(elements?.first { $0.day.day == day })
            }
            let first = try accessibleDay(1)
            #expect(first.accessibilityTraits.contains(.selected))
            #expect(first.accessibilityActivate())
            let ninth = try accessibleDay(9)
            #expect(ninth.accessibilityActivate())
            let tenth = try accessibleDay(10)
            #expect(tenth.accessibilityActivate())
            #expect(log.toggles == [-1, 9, 10])
            #expect(multi.selectedDates.compactMap(\.day) == [9, 10])
            let selected = try accessibleDay(9)
            #expect(selected === ninth && selected.accessibilityTraits.contains(.selected))

            let weekly = UICalendarSelectionWeekOfYear(delegate: log)
            view.selectionBehavior = weekly
            let reset = try accessibleDay(9)
            #expect(reset === ninth && !reset.accessibilityTraits.contains(.selected))
            #expect(reset.accessibilityActivate())
            #expect(tenth.accessibilityActivate())
            let week = try #require(weekly.selectedWeekOfYear)
            let number = try #require(week.weekOfYear)
            #expect(log.weeks == [number])
            let following = try accessibleDay(17)
            #expect(following.accessibilityActivate())
            #expect(log.weeks == [number, number + 1])
            view.setVisibleDateComponents(week, animated: false)
            #expect(view.visibleDateComponents.year == 2028 && view.visibleDateComponents.month == 1)
            #expect(multi.selectedDates.compactMap(\.day) == [9, 10])
        }

        @Test func unselectedMonthRendersAndDetachedAccessibleElementsCannotTriggerNewSelections() throws {
            useTestFonts()
            let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 350, height: 380))
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = nil
            grid.calendar = calendar
            grid.setMonth(year: 2028, month: 2, notify: false)
            grid.layoutIfNeeded()
            let days = grid.daysView
            let renderer = UIGraphicsImageRenderer(size: days.bounds.size)
            let month = renderer.image { _ in days.draw(days.bounds) }
            #expect(month.pngData() != renderer.image { _ in }.pngData())
            days.accessibilityElements = []
            let elements = try #require(days.accessibilityElements as? [_CalendarDayElement])
            try #require(elements.count == 29)
            #expect(elements.allSatisfy { !$0.accessibilityTraits.contains(.selected) })
            var taps: [Int] = []
            grid.onTapDay = { taps.append($0.day) }
            let last = try #require(elements.last)
            #expect(last.accessibilityActivate())
            last.accessibilityContainer = nil
            #expect(!last.accessibilityActivate())
            #expect(taps == [29])
            let pan = try #require(days.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            pan.setTranslation(CGPoint(x: 4, y: 40), in: days)
            #expect(!days.gestureRecognizerShouldBegin(pan))
            pan.setTranslation(CGPoint(x: 15, y: 2), in: days)
            pan.state = .began
            pan.state = .ended
            #expect(grid.month == 2)
        }
    }
}
