import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

private final class FakeAccessibility: AccessibilityService {
    var settings = AccessibilitySettings()
    var announced: [String] = []
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) { announced.append(text) }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AccessibilitySettingsTests {
    @Test func fontScaleMapsToContentSizeCategories() {
        #expect(UIContentSizeCategory._category(fontScale: 1) == .large)
        #expect(UIContentSizeCategory._category(fontScale: 0.85) == .small)
        #expect(UIContentSizeCategory._category(fontScale: 1.15) == .extraLarge)
        #expect(UIContentSizeCategory._category(fontScale: 1.3) == .extraExtraLarge)
        #expect(UIContentSizeCategory._category(fontScale: 1.5) == .extraExtraExtraLarge)
        #expect(UIContentSizeCategory._category(fontScale: 1.8) == .accessibilityMedium)
        #expect(UIContentSizeCategory._category(fontScale: 2) == .accessibilityLarge)
        #expect(UIContentSizeCategory._category(fontScale: 3.5) == .accessibilityExtraExtraExtraLarge)
    }

    @Test func contentSizeCategoriesAreOrdered() {
        #expect(UIContentSizeCategory.small < .large)
        #expect(UIContentSizeCategory.accessibilityMedium > .extraExtraExtraLarge)
        #expect(UIContentSizeCategory.large >= .large)
        #expect(UIContentSizeCategory.accessibilityMedium.isAccessibilityCategory)
        #expect(!UIContentSizeCategory.extraExtraExtraLarge.isAccessibilityCategory)
    }

    @Test func preferredFontsScaleWithTheCategory() {
        func body(_ category: UIContentSizeCategory) -> CGFloat {
            UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category)).pointSize
        }
        #expect(body(.large) == 17)
        #expect(body(.extraExtraExtraLarge) == 23)
        #expect(body(.accessibilityMedium) == 28)
        #expect(body(.small) == 15)
        let title = UIFont.preferredFont(forTextStyle: .title1, compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraLarge))
        #expect(title.pointSize == (28 * 19 / 17.0).rounded())
    }

    @Test func settingsComeFromTheServiceAndPostChanges() {
        let platform = HeadlessPlatform(), service = FakeAccessibility()
        platform.accessibility = service
        Platforms.current = platform
        defer {
            // Leave the defaults for other tests.
            service.settings = AccessibilitySettings()
            _AccessibilityState.refresh(posting: true)
        }
        _AccessibilityState.refresh(posting: false)
        #expect(!UIAccessibility.isVoiceOverRunning)
        #expect(UIScreen.main.traitCollection.preferredContentSizeCategory == .large)

        var names: [NSNotification.Name] = []
        var newCategory: String?
        let watched = [UIAccessibility.voiceOverStatusDidChangeNotification, UIAccessibility.reduceMotionStatusDidChangeNotification,
                       UIAccessibility.boldTextStatusDidChangeNotification, UIContentSizeCategory.didChangeNotification]
        let observers = watched.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                names.append(note.name)
                if let value = note.userInfo?[UIContentSizeCategory.newValueUserInfoKey] as? String { newCategory = value }
            }
        }
        defer { for o in observers { NotificationCenter.default.removeObserver(o) } }

        service.settings = AccessibilitySettings(isScreenReaderRunning: true, isReduceMotionEnabled: true, isBoldTextEnabled: true,
                                                 fontScale: 1.3)
        _AccessibilityState.refresh(posting: true)
        #expect(names == watched)
        #expect(newCategory == UIContentSizeCategory.extraExtraLarge.rawValue)
        #expect(UIAccessibility.isVoiceOverRunning)
        #expect(UIAccessibility.isReduceMotionEnabled)
        #expect(UIAccessibility.isBoldTextEnabled)
        #expect(!UIAccessibility.isDarkerSystemColorsEnabled)
        #expect(!UIAccessibility.isInvertColorsEnabled)
        #expect(UIScreen.main.traitCollection.preferredContentSizeCategory == .extraExtraLarge)
        #expect(UITraitCollection.current.preferredContentSizeCategory == .extraExtraLarge)
        // Bold text makes preferred fonts one weight heavier; the category makes them larger.
        let body = UIFont.preferredFont(forTextStyle: .body)
        #expect(body.pointSize == 21)

        // Nothing changed: nothing posted.
        names = []
        _AccessibilityState.refresh(posting: true)
        #expect(names.isEmpty)
    }

    @Test func announcementsGoToTheService() {
        let platform = HeadlessPlatform(), service = FakeAccessibility()
        platform.accessibility = service
        Platforms.current = platform
        UIAccessibility.post(notification: .announcement, argument: "Saved")
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: "Done"))
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        UIAccessibility.post(notification: .announcement, argument: nil)
        #expect(service.announced == ["Saved", "Done"])
    }

    @Test func withoutAServiceSettingsAreTheDefaults() {
        Platforms.current = HeadlessPlatform()
        _AccessibilityState.refresh(posting: false)
        #expect(!UIAccessibility.isVoiceOverRunning)
        #expect(!UIAccessibility.isReduceMotionEnabled)
        #expect(UIApplication().preferredContentSizeCategory == .large)
    }
}
}
