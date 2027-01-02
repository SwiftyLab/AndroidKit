import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform

// UIAccessibility's status properties, notifications to assistive technologies and Guided Access, from the
// platform's `AccessibilityService` and `AccessibilityStatusService` (JNI on Android). Settings Android has no
// counterpart for report what iOS reports with the setting off; see docs/uikit/limits.md.

extension UIAccessibility {
    // MARK: Status

    /// TalkBack (or another screen reader that explores by touch) is on.
    @preconcurrency @MainActor public static var isVoiceOverRunning: Bool { _AccessibilityState.current.isScreenReaderRunning }
    /// Switch Access is on.
    @preconcurrency @MainActor public static var isSwitchControlRunning: Bool { _AccessibilityState.currentStatus.isSwitchControlRunning }
    /// The Accessibility Menu, Android's floating menu of shortcuts, is on.
    @preconcurrency @MainActor public static var isAssistiveTouchRunning: Bool { _AccessibilityState.currentStatus.isAssistiveTouchRunning }
    /// Select to Speak is on: it reads the screen, or what the user selects, aloud.
    @preconcurrency @MainActor public static var isSpeakScreenEnabled: Bool { _AccessibilityState.currentStatus.isSpeakScreenEnabled }
    @preconcurrency @MainActor public static var isSpeakSelectionEnabled: Bool { _AccessibilityState.currentStatus.isSpeakScreenEnabled }
    /// "Remove animations" is on (Android's animator duration scale is 0).
    @preconcurrency @MainActor public static var isReduceMotionEnabled: Bool { _AccessibilityState.current.isReduceMotionEnabled }
    /// iOS prefers cross-fades whenever Reduce Motion is on (its default); Android has no separate switch.
    @preconcurrency @MainActor public static var prefersCrossFadeTransitions: Bool { _AccessibilityState.current.isReduceMotionEnabled }
    /// Android's bold text setting (API 31 and later).
    @preconcurrency @MainActor public static var isBoldTextEnabled: Bool { _AccessibilityState.current.isBoldTextEnabled }
    /// High contrast text.
    @preconcurrency @MainActor public static var isDarkerSystemColorsEnabled: Bool {
        _AccessibilityState.current.isDarkerSystemColorsEnabled || _AccessibilityState.currentStatus.isHighContrastTextEnabled
    }
    /// Color inversion.
    @preconcurrency @MainActor public static var isInvertColorsEnabled: Bool {
        _AccessibilityState.current.isInvertColorsEnabled || _AccessibilityState.currentStatus.isInvertColorsEnabled
    }
    /// Color correction in its grayscale mode.
    @preconcurrency @MainActor public static var isGrayscaleEnabled: Bool { _AccessibilityState.currentStatus.isGrayscaleEnabled }
    /// Color correction for a color deficiency: the app shouldn't tell things apart by color alone.
    @preconcurrency @MainActor public static var shouldDifferentiateWithoutColor: Bool { _AccessibilityState.currentStatus.isDifferentiateWithoutColorEnabled }
    /// Captions (Android's caption preferences).
    @preconcurrency @MainActor public static var isClosedCaptioningEnabled: Bool { _AccessibilityState.currentStatus.isClosedCaptioningEnabled }
    /// Mono audio.
    @preconcurrency @MainActor public static var isMonoAudioEnabled: Bool { _AccessibilityState.currentStatus.isMonoAudioEnabled }
    /// The app's screen is pinned, Android's counterpart of Guided Access.
    @preconcurrency @MainActor public static var isGuidedAccessEnabled: Bool { _AccessibilityState.currentStatus.isScreenPinned }

    // Settings Android doesn't have: what iOS reports while they're off.
    /// Android has no reduce-transparency setting.
    @preconcurrency @MainActor public static var isReduceTransparencyEnabled: Bool { false }
    /// Android has no shake-to-undo gesture.
    @preconcurrency @MainActor public static var isShakeToUndoEnabled: Bool { false }
    /// Android has no system-wide switch for autoplaying video, so autoplay is allowed, as iOS's default.
    @preconcurrency @MainActor public static var isVideoAutoplayEnabled: Bool { true }
    /// Android has no on/off labels for switches.
    @preconcurrency @MainActor public static var isOnOffSwitchLabelsEnabled: Bool { false }
    /// Android has no button shapes setting.
    @preconcurrency @MainActor public static var buttonShapesEnabled: Bool { false }
    /// No Made for iPhone hearing device is paired.
    @preconcurrency @MainActor public static var hearingDevicePairedEar: UIAccessibility.HearingDeviceEar { [] }

    // MARK: Notifications to assistive technologies

    /// `.announcement` speaks its string (or attributed string) through TalkBack, and posts
    /// `announcementDidFinishNotification` once it has probably been spoken (Android doesn't say when speech
    /// ends: the time is estimated from its length), or as unsuccessful when another announcement interrupts it.
    /// `.screenChanged` tells the screen reader a new screen appeared and moves its focus to the argument (an
    /// element, or the first element inside a view) or else the first element. `.layoutChanged` tells it the
    /// elements changed and moves the focus only when there's an argument. `.pageScrolled` speaks its string.
    /// Screen and layout changes are sent with the next tree, so new elements exist by then.
    /// `.pauseAssistiveTechnology` and `.resumeAssistiveTechnology` do nothing: Switch Access can't be paused.
    @preconcurrency @MainActor public static func post(notification: UIAccessibility.Notification, argument: Any?) {
        switch notification {
        case .announcement:
            let text = (argument as? String) ?? (argument as? NSAttributedString)?.string
            guard let text, !text.isEmpty else { return }
            _Announcements.speak(text)
        case .pageScrolled:
            let text = (argument as? String) ?? (argument as? NSAttributedString)?.string
            guard let text, !text.isEmpty else { return }
            Platforms.current?.accessibility?.announce(text)
        case .screenChanged, .layoutChanged:
            _AccessibilityTree.shared.post(notification, argument: argument)
            if notification == .screenChanged { _FocusEngine.screenDidChange() }
        default:
            break
        }
    }

    /// A rectangle in a view's coordinates, in screen coordinates (as `accessibilityFrame` wants).
    @preconcurrency @MainActor public static func convertToScreenCoordinates(_ rect: CGRect, in view: UIView) -> CGRect {
        guard let window = view.window else { return view.convert(rect, to: nil) }
        return view.convert(rect, to: nil).offsetBy(dx: window.frame.minX, dy: window.frame.minY)
    }

    @preconcurrency @MainActor public static func convertToScreenCoordinates(_ path: UIBezierPath, in view: UIView) -> UIBezierPath {
        let origin = convertToScreenCoordinates(CGRect(origin: .zero, size: .zero), in: view).origin
        let copy = UIBezierPath(cgPath: path.cgPath)
        copy.apply(CGAffineTransform(translationX: origin.x, y: origin.y))
        return copy
    }

    /// The element the screen reader has focused. Android's assistive services share one focus, so Switch
    /// Control's is the same element while Switch Access runs.
    @preconcurrency @MainActor public static func focusedElement(using assistiveTechnologyIdentifier: UIAccessibility.AssistiveTechnologyIdentifier?) -> Any? {
        if assistiveTechnologyIdentifier == .notificationSwitchControl, !isSwitchControlRunning { return nil }
        return _AccessibilityTree.shared.focusedObject
    }

    /// Zoom follows TalkBack's focus by itself on Android; there's nothing to tell it.
    @preconcurrency @MainActor public static func zoomFocusChanged(zoomType type: UIAccessibility.ZoomType, toFrame frame: CGRect, in view: UIView) {}

    /// Android's magnification doesn't ask the user about conflicting gestures, so there's nothing to register.
    @preconcurrency @MainActor public static func registerGestureConflictWithZoom() {}

    // MARK: Guided Access (screen pinning)

    /// Pins or unpins the app's screen. As Guided Access starts this way only on a supervised device, pinning
    /// succeeds only when a device owner allowed the app to pin itself (`isLockTaskPermitted`); otherwise the
    /// handler gets false and nothing is shown. Unpinning succeeds while the screen is pinned.
    @preconcurrency @MainActor public static func requestGuidedAccessSession(enabled enable: Bool, completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        let service = Platforms.current?.accessibility as? AccessibilityStatusService
        let done = service?.setScreenPinned(enable) ?? false
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if done { _AccessibilityState.refresh(posting: true) }
                completionHandler(done)
            }
        }
    }

    /// The app hasn't any Guided Access restrictions the user could turn off: everything is allowed.
    @discardableResult @preconcurrency @MainActor public static func guidedAccessRestrictionState(forIdentifier restrictionIdentifier: String) -> UIAccessibility.GuidedAccessRestrictionState {
        .allow
    }

    /// Android doesn't let an app change accessibility features for a pinned screen, as iOS doesn't outside
    /// a managed Guided Access session: the handler gets false and a permission error.
    @preconcurrency @MainActor public static func configureForGuidedAccess(features: UIGuidedAccessAccessibilityFeature, enabled: Bool, completionHandler completion: @escaping (Bool, (any Error)?) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { completion(false, UIAccessibility.GuidedAccessError(.permissionDenied)) }
        }
    }
}

/// The name of the notification iOS posted before `UIAccessibility.voiceOverStatusDidChangeNotification`;
/// UIKit posts both.
nonisolated public var UIAccessibilityVoiceOverStatusChanged: String { "UIAccessibilityVoiceOverStatusChanged" }

/// Announcements and `announcementDidFinishNotification`.
@MainActor enum _Announcements {
    /// The announcement being spoken, and the timer that finishes it.
    private(set) static var current: (text: String, id: Int, timer: DispatchWorkItem)?
    private static var lastID = 0

    /// How long TalkBack takes to say `text`, at its default rate (about 15 characters a second).
    static func estimatedDuration(_ text: String) -> TimeInterval { max(0.6, Double(text.count) / 15 + 0.3) }

    /// Hands the text to the platform, which speaks it while a screen reader runs. As with VoiceOver, the
    /// finish notification comes only while a screen reader runs.
    static func speak(_ text: String) {
        guard let service = Platforms.current?.accessibility else { return }
        service.announce(text)
        guard UIAccessibility.isVoiceOverRunning else { return }
        if let (previous, _, timer) = current {
            current = nil
            timer.cancel()
            finish(previous, successful: false)
        }
        lastID += 1
        let id = lastID
        let timer = DispatchWorkItem { MainActor.assumeIsolated { finishCurrent(id: id) } }
        current = (text, id, timer)
        DispatchQueue.main.asyncAfter(deadline: .now() + estimatedDuration(text), execute: timer)
    }

    /// Ends the announcement being spoken (`id`: only if it is still that one), successfully.
    static func finishCurrent(id: Int? = nil) {
        guard let (text, currentID, timer) = current, id == nil || id == currentID else { return }
        current = nil
        timer.cancel()
        finish(text, successful: true)
    }

    private static func finish(_ text: String, successful: Bool) {
        NotificationCenter.default.post(name: UIAccessibility.announcementDidFinishNotification, object: nil, userInfo: [
            UIAccessibility.announcementStringValueUserInfoKey: text,
            UIAccessibility.announcementWasSuccessfulUserInfoKey: NSNumber(value: successful),
        ])
    }
}
