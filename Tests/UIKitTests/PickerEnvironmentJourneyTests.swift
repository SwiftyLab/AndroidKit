import Foundation
import UIKitPlatform
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PickerEnvironmentJourneyTests {
        @Test func switchingBetweenDayAndWeekSelectionPreservesCalendarPreferences() throws {
            let picker = try #require(UICalendarView(coder: NSCoder()))
            picker.calendar = Calendar(identifier: .gregorian)
            picker.locale = Locale(identifier: "en_GB")
            picker.timeZone = TimeZone(secondsFromGMT: 0)
            picker.fontDesign = .rounded
            #expect(picker.calendar.identifier == .gregorian && picker.locale.identifier == "en_GB")
            #expect(picker.timeZone?.secondsFromGMT() == 0 && picker.fontDesign == .rounded)
            #expect(picker.sizeThatFits(CGSize(width: 320, height: 500)).height > 0)
            let date = DateComponents(year: 2026, month: 9, day: 14)
            let single = UICalendarSelectionSingleDate()
            picker.selectionBehavior = single
            single.selectedDate = date
            single.updateSelectableDates()
            #expect(single.selectedDate?.day == 14)
            let multiple = UICalendarSelectionMultiDate()
            picker.selectionBehavior = multiple
            multiple.selectedDates = [date]
            #expect(multiple.delegate == nil && multiple.selectedDates == [date])
            multiple.setSelectedDates([], animated: false)
            #expect(multiple.selectedDates.isEmpty)
            let week = UICalendarSelectionWeekOfYear()
            picker.selectionBehavior = week
            week.selectedWeekOfYear = DateComponents(weekOfYear: 38, yearForWeekOfYear: 2026)
            #expect(week.delegate == nil && week.selectedWeekOfYear?.weekOfYear == 38)
            week.setSelected(nil, animated: false)
            #expect(week.selectedWeekOfYear == nil)
            let wheel = try #require(UIPickerView(coder: NSCoder()))
            wheel.traitCollectionDidChange(nil)
            #expect(wheel.sizeThatFits(CGSize(width: 300, height: 300)).height > 0)
            let time = try #require(UIDatePicker(coder: NSCoder()))
            let initial = time.date
            time.touchesMoved([], with: UIEvent())
            time.touchesEnded([], with: UIEvent())
            #expect(time.date == initial)
        }

        @Test func searchSuggestionsCarryAttributedLabelsToATokenField() throws {
            let label = NSAttributedString(string: "East")
            let suggestion = UISearchSuggestionItem(localizedAttributedSuggestion: label, localizedDescription: "Area", iconImage: .add)
            #expect(suggestion.localizedSuggestion == "East" && suggestion.iconImage != nil)
            let plain = UISearchSuggestionItem(localizedAttributedSuggestion: label)
            #expect(plain.localizedAttributedSuggestion == label && UISearchSuggestionItem().localizedSuggestion == nil)
            let detailed = UISearchSuggestionItem(localizedAttributedSuggestion: label, localizedDescription: "Area")
            #expect(detailed.localizedDescription == "Area")
            let field = try #require(UISearchTextField(coder: NSCoder()))
            field.accessibilityTraits = .selected
            field.accessibilityValue = "Area"
            #expect(field.accessibilityTraits.contains([.selected, .searchField]) && field.accessibilityValue == "Area")
            field.insertToken(UISearchToken(), at: 0)
            #expect(field.offset(from: field.beginningOfDocument, to: field.positionOfToken(at: 0)) == 0)
            #expect(field.intrinsicContentSize.height > 0)
        }

        @Test func applicationSuspendsInteractionUntilAllRequestsFinish() async throws {
            let previous = UIApplication._shared
            let app = try #require(UIApplication(coder: NSCoder()))
            UIApplication._shared = app
            defer { UIApplication._shared = previous }
            app.beginIgnoringInteractionEvents()
            app.beginIgnoringInteractionEvents()
            app.endIgnoringInteractionEvents()
            #expect(app.isIgnoringInteractionEvents)
            app.endIgnoringInteractionEvents()
            #expect(!app.isIgnoringInteractionEvents)
            let icon = UIApplicationShortcutIcon(templateImageName: "clip")
            #expect(Set([icon, UIApplicationShortcutIcon(templateImageName: "clip")]).count == 1)
            let url = try #require(URL(string: "example-unhandled://draft"))
            #expect(!app.openURL(url))
            let opened = await withCheckedContinuation { continuation in
                UIScene().open(url, options: nil) { continuation.resume(returning: $0) }
            }
            #expect(!opened)
            let existingService = DocumentServicesOverride.notifications
            let existingStore = UserDefaults.standard.object(forKey: _LocalNotifications.storeKey)
            let service = FakeNotifications()
            DocumentServicesOverride.notifications = service
            defer {
                app.scheduledLocalNotifications = nil
                UserDefaults.standard.set(existingStore, forKey: _LocalNotifications.storeKey)
                DocumentServicesOverride.notifications = existingService
            }
            let alarm = UILocalNotification()
            alarm.alertBody = "Reminder"
            alarm.fireDate = Date(timeIntervalSinceNow: 3600)
            app.scheduledLocalNotifications = [alarm]
            #expect(app.scheduledLocalNotifications?.first?.alertBody == "Reminder")
        }

        @Test func orientationAndAccessibilityReflectDeviceCapabilities() {
            let device = UIDevice.current
            #expect(device.localizedModel == device.model && device.isMultitaskingSupported)
            device.isProximityMonitoringEnabled = true
            #expect(!device.isProximityMonitoringEnabled && !device.proximityState)
            let monitoring = device.isBatteryMonitoringEnabled
            device.isBatteryMonitoringEnabled = true
            #expect(device.isBatteryMonitoringEnabled)
            device.isBatteryMonitoringEnabled = monitoring
            #expect(UIDeviceOrientation.portraitUpsideDown.isPortrait && UIInterfaceOrientation.portrait.isPortrait)
            #expect(UIDeviceOrientation.landscapeLeft.isLandscape && UIDeviceOrientation.landscapeRight.isValidInterfaceOrientation)
            #expect(UIDeviceOrientation.faceUp.isFlat && !UIDeviceOrientation.faceDown.isValidInterfaceOrientation)
            #expect(UIAccessibilityElement(coder: NSCoder()) != nil)
            #expect(UILargeContentViewerInteraction(delegate: nil).delegate == nil)
            #expect(UIContentSizeCategory.small <= .large)
        }
    }
}
