import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform

// Accessibility settings, from the platform's `AccessibilityService` (JNI on Android) when there is one,
// else the defaults. The elements TalkBack reads are built in Accessibility.swift.

/// The settings UIKit last read, and the notifications for changes.
@MainActor enum _AccessibilityState {
    /// Set on the main thread; fonts and traits read them on any.
    nonisolated static var settings: AccessibilitySettings {
        get { settingsBox.value }
        set { settingsBox.value = newValue }
    }
    nonisolated static var status: AccessibilityStatus {
        get { statusBox.value }
        set { statusBox.value = newValue }
    }
    nonisolated private static let settingsBox = _Locked(AccessibilitySettings())
    nonisolated private static let statusBox = _Locked(AccessibilityStatus())
    nonisolated(unsafe) private static var hasRead = false

    /// The settings, read from the platform on first use.
    static var current: AccessibilitySettings {
        if !hasRead { refresh(posting: false) }
        return settings
    }

    /// The rest of the status (UIKitPlatform's AccessibilityStatus.swift), read with the settings.
    static var currentStatus: AccessibilityStatus {
        if !hasRead { refresh(posting: false) }
        return status
    }

    /// The content size category the font scale stands for.
    nonisolated static var contentSizeCategory: UIContentSizeCategory {
        UIContentSizeCategory._category(fontScale: settings.fontScale)
    }

    /// Reads the settings again. With `posting`, posts UIKit's notification for each one that changed, and
    /// updates the screen's traits for a new content size category. The platform calls it as the app
    /// launches, returns to the foreground or regains focus, on configuration changes, and when an
    /// accessibility service starts or stops: Android has no callback for most of these settings.
    static func refresh(posting: Bool) {
        hasRead = true
        let old = settings, oldStatus = status
        let new = Platforms.current?.accessibility?.currentSettings() ?? AccessibilitySettings()
        let newStatus = (Platforms.current?.accessibility as? AccessibilityStatusService)?.currentStatus() ?? AccessibilityStatus()
        guard new != old || newStatus != oldStatus else { return }
        settings = new
        status = newStatus
        guard posting else { return }
        let center = NotificationCenter.default
        func post(_ changed: Bool, _ name: NSNotification.Name) {
            if changed { center.post(name: name, object: nil) }
        }
        func changed<T: Equatable>(_ key: KeyPath<AccessibilityStatus, T>) -> Bool { newStatus[keyPath: key] != oldStatus[keyPath: key] }
        post(new.isScreenReaderRunning != old.isScreenReaderRunning, UIAccessibility.voiceOverStatusDidChangeNotification)
        post(new.isScreenReaderRunning != old.isScreenReaderRunning, NSNotification.Name(UIAccessibilityVoiceOverStatusChanged))
        post(new.isReduceMotionEnabled != old.isReduceMotionEnabled, UIAccessibility.reduceMotionStatusDidChangeNotification)
        post(new.isReduceMotionEnabled != old.isReduceMotionEnabled, UIAccessibility.prefersCrossFadeTransitionsStatusDidChange)
        post(new.isBoldTextEnabled != old.isBoldTextEnabled, UIAccessibility.boldTextStatusDidChangeNotification)
        post(changed(\.isSwitchControlRunning), UIAccessibility.switchControlStatusDidChangeNotification)
        post(changed(\.isAssistiveTouchRunning), UIAccessibility.assistiveTouchStatusDidChangeNotification)
        post(changed(\.isSpeakScreenEnabled), UIAccessibility.speakScreenStatusDidChangeNotification)
        post(changed(\.isSpeakScreenEnabled), UIAccessibility.speakSelectionStatusDidChangeNotification)
        post(changed(\.isGrayscaleEnabled), UIAccessibility.grayscaleStatusDidChangeNotification)
        post(changed(\.isDifferentiateWithoutColorEnabled), UIAccessibility.differentiateWithoutColorDidChangeNotification)
        post(changed(\.isInvertColorsEnabled) || new.isInvertColorsEnabled != old.isInvertColorsEnabled,
             UIAccessibility.invertColorsStatusDidChangeNotification)
        post(changed(\.isHighContrastTextEnabled) || new.isDarkerSystemColorsEnabled != old.isDarkerSystemColorsEnabled,
             UIAccessibility.darkerSystemColorsStatusDidChangeNotification)
        post(changed(\.isClosedCaptioningEnabled), UIAccessibility.closedCaptioningStatusDidChangeNotification)
        post(changed(\.isMonoAudioEnabled), UIAccessibility.monoAudioStatusDidChangeNotification)
        post(changed(\.isScreenPinned), UIAccessibility.guidedAccessStatusDidChangeNotification)
        let category = UIContentSizeCategory._category(fontScale: new.fontScale)
        let oldCategory = UIContentSizeCategory._category(fontScale: old.fontScale)
        let categoryChanged = category != oldCategory
        let traits = UIScreen.main.traitCollection
        // The screen's traits carry the text size, the contrast (darker system colors) and the legibility weight.
        let boldChanged = new.isBoldTextEnabled != old.isBoldTextEnabled
        let contrastChanged = (new.isDarkerSystemColorsEnabled || newStatus.isHighContrastTextEnabled)
            != (old.isDarkerSystemColorsEnabled || oldStatus.isHighContrastTextEnabled)
        let traitsChanged = categoryChanged || boldChanged || contrastChanged
        if traitsChanged { UIScreen.main._update(UIScreen.main._display) }
        // Views that adjust for the content size category take their new fonts (bold text changes the
        // preferred fonts' weight too) before anyone hears of the change.
        if categoryChanged || boldChanged { _ContentSizeCategoryAdjusters.update() }
        if traitsChanged {
            for w in UIApplication._shared?._windows ?? [] { w._setNeedsLayoutRecursively() }
            _TraitChanges.notify(from: traits)
        }
        if categoryChanged {
            center.post(name: UIContentSizeCategory.didChangeNotification, object: UIApplication._shared,
                        userInfo: [UIContentSizeCategory.newValueUserInfoKey: category.rawValue])
        }
        // The large content viewer works at accessibility text sizes only.
        if category.isAccessibilityCategory != oldCategory.isAccessibilityCategory {
            center.post(name: UILargeContentViewerInteraction.enabledStatusDidChangeNotification, object: nil)
        }
    }
}

extension UIContentSizeCategory {
    /// The categories from smallest to largest.
    static let _ordered: [UIContentSizeCategory] = [
        .extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge,
        .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge, .accessibilityExtraExtraLarge,
        .accessibilityExtraExtraExtraLarge,
    ]

    /// iOS's body text size in each category, which other text styles scale with.
    static let _bodySizes: [CGFloat] = [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]

    private var _index: Int? { Self._ordered.firstIndex(of: self) }

    /// The category for Android's font scale: its steps 0.85, 1 (the default), 1.15, 1.3, 1.5, 1.8 and 2 are
    /// Small, Large (iOS's default), XL, XXL, XXXL, AX Medium and AX Large.
    static func _category(fontScale: Float) -> UIContentSizeCategory {
        let limits: [(Float, UIContentSizeCategory)] = [
            (0.8, .extraSmall), (0.95, .small), (1.08, .large), (1.22, .extraLarge), (1.4, .extraExtraLarge),
            (1.65, .extraExtraExtraLarge), (1.9, .accessibilityMedium), (2.1, .accessibilityLarge),
            (2.4, .accessibilityExtraLarge), (2.8, .accessibilityExtraExtraLarge),
        ]
        return limits.first { fontScale < $0.0 }?.1 ?? .accessibilityExtraExtraExtraLarge
    }

    /// How much larger text is in this category than in Large; 1 for Large and unspecified.
    var _fontScale: CGFloat {
        guard let i = _index else { return 1 }
        return Self._bodySizes[i] / 17
    }

    public var isAccessibilityCategory: Bool { (_index ?? 0) >= 7 }

    public static func < (left: UIContentSizeCategory, right: UIContentSizeCategory) -> Bool {
        (left._index ?? -1) < (right._index ?? -1)
    }
    public static func <= (left: UIContentSizeCategory, right: UIContentSizeCategory) -> Bool {
        (left._index ?? -1) <= (right._index ?? -1)
    }
    public static func > (left: UIContentSizeCategory, right: UIContentSizeCategory) -> Bool {
        (left._index ?? -1) > (right._index ?? -1)
    }
    public static func >= (left: UIContentSizeCategory, right: UIContentSizeCategory) -> Bool {
        (left._index ?? -1) >= (right._index ?? -1)
    }
}
