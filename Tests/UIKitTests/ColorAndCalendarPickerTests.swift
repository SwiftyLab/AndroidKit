import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ColorAndCalendarPickerTests {
        private final class ColorDelegate: NSObject, UIColorPickerViewControllerDelegate {
            var changes: [Bool] = []
            var finished = 0
            func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
                changes.append(continuously)
            }
            func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) { finished += 1 }
        }

        @Test func colorControlsStaySynchronizedAcrossModesAndCommitOncePerDrag() throws {
            useTestFonts()
            let picker = UIColorPickerViewController()
            let delegate = ColorDelegate()
            picker.delegate = delegate
            picker.title = nil
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 750))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            root.present(picker, animated: false)
            let palette = try #require(picker.view as? _ColorPickerView)
            palette.layoutIfNeeded()
            #expect(palette.titleLabel.text == "Colors")
            #expect(delegate.changes.isEmpty)
            for (index, target) in [palette.grid, palette.spectrum].enumerated() {
                palette.modes.selectedSegmentIndex = index
                palette.modes.sendActions(for: .valueChanged)
                palette.layoutIfNeeded()
                #expect(!target.isHidden && palette.sliders.isHidden)
                let touch = UITouch(id: 11)
                touch.view = target
                touch.window = window
                touch._location = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: window)
                let tap = try #require(target.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
                let pan = try #require(target.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
                tap._lastTouches = [touch]
                tap.state = .ended
                pan._lastTouches = [touch]
                pan.state = .began
                touch._location.x += 40
                pan.state = .changed
                pan.state = .ended
                #expect(Array(delegate.changes.suffix(4)) == [false, true, true, false])
                let swatch = try #require(palette.swatch.backgroundColor)
                #expect(swatch._isClose(to: picker.selectedColor))
                let rendering = UIGraphicsImageRenderer(size: target.bounds.size).image { _ in target.draw(target.bounds) }
                #expect(rendering.size.width > 0)
            }
            palette.modes.selectedSegmentIndex = 2
            palette.modes.sendActions(for: .valueChanged)
            palette.layoutIfNeeded()
            #expect(palette.grid.isHidden && palette.spectrum.isHidden && !palette.sliders.isHidden)
            let sliders = palette.sliders.subviews.compactMap { $0 as? UISlider }
            #expect(sliders.count == 3)
            for (slider, value) in zip(sliders, [Float(255), 128, 0]) {
                slider.value = value
                slider.sendActions(for: .valueChanged)
                slider.sendActions(for: .touchUpOutside)
            }
            palette.opacity.value = 0.5
            palette.opacity.sendActions(for: .valueChanged)
            palette.opacity.sendActions(for: .touchUpInside)
            #expect(Array(delegate.changes.suffix(4)) == [true, false, true, false])
            #expect(picker.selectedColor._isClose(to: UIColor(red: 1, green: 0.5, blue: 0, alpha: 0.5)))
            #expect(palette.opacityValue.text == "50%")
            picker.supportsAlpha = false
            palette.layoutIfNeeded()
            #expect(palette.opacity.isHidden)
            let close = try #require(palette.subviews.compactMap { $0 as? UIButton }.first)
            UIView.performWithoutAnimation { close.sendActions(for: .touchUpInside) }
            root._transitionCoordinator?.completeTransition(true)
            #expect(delegate.finished == 1)
            #expect(root.presentedViewController == nil)
        }

        private final class CalendarDelegate: NSObject, UICalendarViewDelegate, UICalendarSelectionSingleDateDelegate {
            var chosen: [Int] = []
            func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
                if let day = dateComponents?.day { chosen.append(day) }
            }
            let marker = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 4))
            func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
                switch dateComponents.day {
                case 1: return .default()
                case 2: return .image(UIImage(systemName: "plus"))
                case 3: return .customView { [marker] in marker }
                default: return nil
                }
            }
            func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
                dateComponents?.day != 5
            }
        }

        @Test func leapMonthDecorationsAndAccessibilityFollowTheVisibleMonth() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
            window.isHidden = false
            defer { window.isHidden = true }
            let calendar = UICalendarView()
            calendar.calendar = Calendar(identifier: .gregorian)
            calendar.locale = Locale(identifier: "en_US")
            let delegate = CalendarDelegate()
            calendar.delegate = delegate
            let selection = UICalendarSelectionSingleDate(delegate: delegate)
            calendar.selectionBehavior = selection
            calendar.frame = CGRect(x: 0, y: 60, width: 360, height: 420)
            window.addSubview(calendar)
            calendar.visibleDateComponents = DateComponents(year: 2028, month: 2)
            window.layoutIfNeeded()
            let grid = calendar._grid
            let days = grid.daysView
            let image = UIGraphicsImageRenderer(size: days.bounds.size).image { _ in days.draw(days.bounds) }
            #expect(image.size.height > 0 && delegate.marker.superview === days)
            let leap = try #require(days.accessibilityElements?.last as? UIAccessibilityElement)
            #expect(leap.accessibilityActivate())
            #expect(selection.selectedDate?.day == 29)
            let refreshed = try #require(days.accessibilityElements?.last as? UIAccessibilityElement)
            #expect(refreshed === leap && refreshed.accessibilityTraits.contains(.selected))
            let blocked = try #require(days.accessibilityElements?.compactMap { $0 as? UIAccessibilityElement }.first {
                $0.accessibilityTraits.contains(.notEnabled)
            })
            #expect(!blocked.accessibilityActivate() && selection.selectedDate?.day == 29)
            #expect(delegate.chosen == [29])
            let pan = try #require(days.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            pan.setTranslation(CGPoint(x: -70, y: 1), in: days)
            pan.state = .began
            pan.state = .ended
            #expect(calendar.visibleDateComponents.month == 3)
            #expect(!leap.accessibilityActivate())
            grid.previousButton.sendActions(for: .touchUpInside)
            #expect(calendar.visibleDateComponents.month == 2)
            grid.titleControl.isHighlighted = true
            #expect(grid.titleControl.alpha < 1)
            grid.titleControl.isHighlighted = false
            grid.titleControl.sendActions(for: .touchUpInside)
            window.layoutIfNeeded()
            #expect(grid.isExpanded)
            grid.titleControl.sendActions(for: .touchUpInside)
            #expect(!grid.isExpanded)
        }
    }
}
