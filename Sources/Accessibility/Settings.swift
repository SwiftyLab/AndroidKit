// The accessibility settings iOS's Accessibility framework reports, read from the platform's accessibility service
// (JNI on Android, see UIKit's accessibility status) on any thread, and opening the Settings pages for them. Settings
// Android has no counterpart for report what iOS reports with the setting off.
import Foundation
import UIKit
import UIKitPlatform

/// The user's accessibility settings.
public struct AccessibilitySettings {
    public init() {}

    /// A page of Settings `openSettings(for:)` shows.
    public enum Feature: Int, @unchecked Sendable {
        case personalVoiceAllowAppsToRequestToUse = 1
        case allowAppsToAddAudioToCalls
        case assistiveTouch
        case assistiveTouchDevices
        case dwellControl
        case captionStyles
    }

    static var platformSettings: UIKitPlatform.AccessibilitySettings {
        Platforms.current?.accessibility?.currentSettings() ?? UIKitPlatform.AccessibilitySettings()
    }

    /// Whether images may animate: false while Android's "Remove animations" is on, the setting Android has for it.
    public static var animatedImagesEnabled: Bool {
        _AccessibilityForwarding.install()
        return !platformSettings.isReduceMotionEnabled
    }

    /// Posted when `animatedImagesEnabled` changes (with UIKit's reduce motion notification).
    public static var animatedImagesEnabledDidChangeNotification: Notification.Name {
        _AccessibilityForwarding.install()
        return Notification.Name("AXAnimatedImagesEnabledDidChangeNotification")
    }

    /// Whether an assistive service (TalkBack, Switch Access, …) reads the app's elements now.
    public static var isApplicationAccessibilityEnabled: Bool {
        _AccessibilityForwarding.install()
        return Platforms.current?.accessibility?.exposesElements ?? false
    }

    /// Posted when `isApplicationAccessibilityEnabled` may have changed: when UIKit sees an assistive service start
    /// or stop.
    public static let applicationAccessibilityEnabledDidChangeNotification: NSNotification.Name = {
        _AccessibilityForwarding.install()
        return NSNotification.Name("AXApplicationAccessibilityEnabledDidChangeNotification")
    }()

    /// Android has no Assistive Access mode.
    public static var isAssistiveAccessEnabled: Bool { false }
    /// Android has no reduce highlighting effects setting.
    public static var isReduceHighlightingEffectsEnabled: Bool { false }
    public static let reduceHighlightingEffectsEnabledDidChangeNotification =
        NSNotification.Name("AXReduceHighlightingEffectsEnabledDidChangeNotification")
    /// Android has no setting asking for buttons instead of sliders.
    public static var prefersActionSliderAlternative: Bool { false }
    public static let prefersActionSliderAlternativeDidChangeNotification =
        NSNotification.Name("AXPrefersActionSliderAlternativeDidChangeNotification")
    /// Android has no setting for laying out vertical text horizontally.
    public static var prefersHorizontalTextLayout: Bool { false }
    public static var prefersHorizontalTextLayoutDidChangeNotification: Notification.Name {
        Notification.Name("AXPrefersHorizontalTextLayoutDidChangeNotification")
    }
    /// Android has no setting for a cursor that doesn't blink.
    public static var prefersNonBlinkingTextInsertionIndicator: Bool { false }
    public static let prefersNonBlinkingTextInsertionIndicatorDidChangeNotification =
        NSNotification.Name("AXPrefersNonBlinkingTextInsertionIndicatorDidChangeNotification")
    /// Android has no setting for borders around buttons.
    public static var showBordersEnabled: Bool { false }
    public static let showBordersEnabledStatusDidChangeNotification =
        NSNotification.Name("AXShowBordersEnabledStatusDidChangeNotification")

    /// The Android Settings page for a feature: captions have their own; AssistiveTouch (Android's Accessibility
    /// Menu), its pointer devices and dwell control (Android's autoclick) are on the accessibility page. Personal
    /// Voice and adding audio to calls have no Android counterpart.
    static func settingsAction(for feature: Feature) -> String? {
        switch feature {
        case .captionStyles: "android.settings.CAPTIONING_SETTINGS"
        case .assistiveTouch, .assistiveTouchDevices, .dwellControl: "android.settings.ACCESSIBILITY_SETTINGS"
        case .personalVoiceAllowAppsToRequestToUse, .allowAppsToAddAudioToCalls: nil
        }
    }

    /// Whether `openSettings(for:)` can show the feature's page.
    public static func canOpenSettings(for feature: AccessibilitySettings.Feature) -> Bool {
        guard let action = settingsAction(for: feature) else { return false }
        guard let service = SystemPlatforms.current?.system as? any SystemSettingsService else { return false }
        return service.canOpenSystemSettings(action: action)
    }

    /// Shows the feature's Settings page. Throws when Android has no page for it or none could be shown.
    public static func openSettings(for feature: AccessibilitySettings.Feature) async throws {
        guard let action = settingsAction(for: feature),
              let service = SystemPlatforms.current?.system as? any SystemSettingsService else {
            throw NSError(domain: "AXSettingsErrorDomain", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Android has no settings page for this feature"])
        }
        let opened = await MainActor.run { service.openSystemSettings(action: action) }
        if !opened {
            throw NSError(domain: "AXSettingsErrorDomain", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "The settings page couldn't be shown"])
        }
    }
}

extension AccessibilitySettings {
    /// The typed form of `applicationAccessibilityEnabledDidChangeNotification`.
    public struct ApplicationAccessibilityEnabledDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = AccessibilitySettings
        public init() {}
        public static var name: Notification.Name { AccessibilitySettings.applicationAccessibilityEnabledDidChangeNotification }

        @MainActor public static func makeMessage(_ notification: Notification) -> AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage? {
            guard notification.name == name else { return nil }
            return Self()
        }

        @MainActor public static func makeNotification(_ message: Self) -> Notification {
            Notification(name: name, object: nil)
        }
    }
}

extension NotificationCenter.MessageIdentifier
where Self == NotificationCenter.BaseMessageIdentifier<AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage> {
    public static var applicationAccessibilityEnabledDidChange: NotificationCenter.BaseMessageIdentifier<AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage> {
        _AccessibilityForwarding.installMessages()
        return .init()
    }
}

/// Reposts UIKit's accessibility notifications under the names the Accessibility framework uses. Installed the first
/// time an app reads one of the settings or notification names.
enum _AccessibilityForwarding {
    nonisolated(unsafe) private static var installed = false
    nonisolated(unsafe) private static var messagesInstalled = false
    nonisolated(unsafe) private static var tokens: [any NSObjectProtocol] = []
    private static let lock = NSLock()

    static func install() {
        lock.lock()
        defer { lock.unlock() }
        guard !installed else { return }
        installed = true
        let center = NotificationCenter.default
        let animated = Notification.Name("AXAnimatedImagesEnabledDidChangeNotification")
        let application = NSNotification.Name("AXApplicationAccessibilityEnabledDidChangeNotification")
        let deprecatedAnimated = Notification.Name("AXAnimatedImagesEnabledDidChange")
        tokens.append(center.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: nil) { _ in
            center.post(name: animated, object: nil)
            center.post(name: deprecatedAnimated, object: nil)
        })
        for source in [UIAccessibility.voiceOverStatusDidChangeNotification, UIAccessibility.switchControlStatusDidChangeNotification,
                       UIAccessibility.speakScreenStatusDidChangeNotification] {
            tokens.append(center.addObserver(forName: source, object: nil, queue: nil) { _ in
                center.post(name: application, object: nil)
            })
        }
    }

    /// Also posts the typed message for each classic post, as UIKit's message bridge does for its own.
    static func installMessages() {
        install()
        lock.lock()
        defer { lock.unlock() }
        guard !messagesInstalled else { return }
        messagesInstalled = true
        let name = NSNotification.Name("AXApplicationAccessibilityEnabledDidChangeNotification")
        tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
            let post: @MainActor () -> Void = { NotificationCenter.default.post(AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage()) }
            if Thread.isMainThread {
                MainActor.assumeIsolated { post() }
            } else {
                DispatchQueue.main.async { MainActor.assumeIsolated { post() } }
            }
        })
    }
}

// The functions and names iOS 17 had before `AccessibilitySettings`.
@available(*, deprecated, renamed: "AccessibilitySettings.prefersHorizontalTextLayout")
public func AXPrefersHorizontalTextLayout() -> Bool { AccessibilitySettings.prefersHorizontalTextLayout }

@available(*, deprecated, renamed: "AccessibilitySettings.animatedImagesEnabled")
public func AXAnimatedImagesEnabled() -> Bool { AccessibilitySettings.animatedImagesEnabled }

extension NSNotification.Name {
    @available(*, deprecated, renamed: "AccessibilitySettings.prefersHorizontalTextLayoutDidChangeNotification")
    public static var AXPrefersHorizontalTextLayoutDidChange: NSNotification.Name {
        NSNotification.Name("AXPrefersHorizontalTextLayoutDidChange")
    }

    @available(*, deprecated, renamed: "AccessibilitySettings.animatedImagesEnabledDidChangeNotification")
    public static var AXAnimatedImagesEnabledDidChange: NSNotification.Name {
        _AccessibilityForwarding.install()
        return NSNotification.Name("AXAnimatedImagesEnabledDidChange")
    }
}

/// An assistive technology, as an `AccessibilityRequest` names it.
public struct AccessibilityTechnology: Hashable, Equatable, RawRepresentable, Sendable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public static let voiceOver = AccessibilityTechnology(rawValue: "AXTechnologyVoiceOver")
    public static let switchControl = AccessibilityTechnology(rawValue: "AXTechnologySwitchControl")
    public static let voiceControl = AccessibilityTechnology(rawValue: "AXTechnologyVoiceControl")
    public static let fullKeyboardAccess = AccessibilityTechnology(rawValue: "AXTechnologyFullKeyboardAccess")
    public static let speakScreen = AccessibilityTechnology(rawValue: "AXTechnologySpeakScreen")
    public static let automation = AccessibilityTechnology(rawValue: "AXTechnologyAutomation")
    public static let hoverText = AccessibilityTechnology(rawValue: "AXTechnologyHoverText")
    public static let zoom = AccessibilityTechnology(rawValue: "AXTechnologyZoom")
}

/// The request an assistive technology is making of the app, while the app answers it.
///
/// Android doesn't say which accessibility service asks for the app's elements (UIKit gives TalkBack, Switch
/// Access and the others one tree), so there's never a current request: `current` is nil.
open class AccessibilityRequest: NSObject, NSCopying, NSSecureCoding {
    public let technology: AccessibilityTechnology

    init(technology: AccessibilityTechnology) {
        self.technology = technology
        super.init()
    }

    /// The request being answered: always nil on Android.
    open class var current: AccessibilityRequest? { nil }

    open func copy(with zone: NSZone? = nil) -> Any { AccessibilityRequest(technology: technology) }

    public static var supportsSecureCoding: Bool { true }

    open func encode(with coder: NSCoder) { coder.encode(technology.rawValue as NSString, forKey: "technology") }

    public required init?(coder: NSCoder) {
        guard let raw = coder.decodeObject(forKey: "technology") as? String else { return nil }
        technology = AccessibilityTechnology(rawValue: raw)
        super.init()
    }
}
