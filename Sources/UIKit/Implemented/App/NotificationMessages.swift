import Foundation
import CoreGraphics
import UIKitFoundationShims

// UIKit's typed notification messages (iOS 26): each `…Message` stands for one of UIKit's classic
// notifications, and `NotificationCenter.MessageIdentifier` names it for `addObserver(of:for:using:)`.
//
// On Apple platforms Foundation converts between the two forms through `name`, `makeMessage(_:)` and
// `makeNotification(_:)`. The open-source Foundation on Android has the typed API but not that bridge, so
// UIKit adds the half it needs: `_MessageBridge` observes each classic name and posts the typed message
// built from it, so UIKit's own posts (and an app's classic posts) reach typed observers. A message an app
// posts in the typed form reaches typed observers only (see docs/uikit/limits.md).
//
// The bridge starts the first time an app names a message through its identifier (`.keyboardWillShow`), not
// at launch: Android's Foundation hands typed messages to catch-all classic observers
// (`addObserver(forName: nil, ...)`), which then trap casting them to `Notification`, so an app that never
// uses typed messages never gets one posted.

/// Posts the typed message for every classic UIKit notification.
@MainActor enum _MessageBridge {
    nonisolated(unsafe) private static var installed = false
    nonisolated(unsafe) private static var tokens: [any NSObjectProtocol] = []

    /// Each classic name and how its message is posted.
    nonisolated(unsafe) static let routes: [(Notification.Name, @MainActor (Notification) -> Void)] = [
        (UIAccessibility.AssistiveTouchStatusDidChangeMessage.name, { post(UIAccessibility.AssistiveTouchStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.BoldTextStatusDidChangeMessage.name, { post(UIAccessibility.BoldTextStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage.name, { post(UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.ClosedCaptioningStatusDidChangeMessage.name, { post(UIAccessibility.ClosedCaptioningStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.DarkerSystemColorsStatusDidChangeMessage.name, { post(UIAccessibility.DarkerSystemColorsStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.GrayscaleStatusDidChangeMessage.name, { post(UIAccessibility.GrayscaleStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.GuidedAccessStatusDidChangeMessage.name, { post(UIAccessibility.GuidedAccessStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.HearingDevicePairedEarDidChangeMessage.name, { post(UIAccessibility.HearingDevicePairedEarDidChangeMessage.self, $0) }),
        (UIAccessibility.InvertColorsStatusDidChangeMessage.name, { post(UIAccessibility.InvertColorsStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.MonoAudioStatusDidChangeMessage.name, { post(UIAccessibility.MonoAudioStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.ReduceMotionStatusDidChangeMessage.name, { post(UIAccessibility.ReduceMotionStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.ReduceTransparencyStatusDidChangeMessage.name, { post(UIAccessibility.ReduceTransparencyStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.ShakeToUndoDidChangeMessage.name, { post(UIAccessibility.ShakeToUndoDidChangeMessage.self, $0) }),
        (UIAccessibility.SpeakScreenStatusDidChangeMessage.name, { post(UIAccessibility.SpeakScreenStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.SpeakSelectionStatusDidChangeMessage.name, { post(UIAccessibility.SpeakSelectionStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.SwitchControlStatusDidChangeMessage.name, { post(UIAccessibility.SwitchControlStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.VoiceOverStatusDidChangeMessage.name, { post(UIAccessibility.VoiceOverStatusDidChangeMessage.self, $0) }),
        (UIAccessibility.AnnouncementDidFinishMessage.name, { post(UIAccessibility.AnnouncementDidFinishMessage.self, $0) }),
        (UIAccessibility.ElementFocusedMessage.name, { post(UIAccessibility.ElementFocusedMessage.self, $0) }),
        (UIApplication.BackgroundRefreshStatusDidChangeMessage.name, { post(UIApplication.BackgroundRefreshStatusDidChangeMessage.self, $0) }),
        (UIApplication.DidBecomeActiveMessage.name, { post(UIApplication.DidBecomeActiveMessage.self, $0) }),
        (UIApplication.DidEnterBackgroundMessage.name, { post(UIApplication.DidEnterBackgroundMessage.self, $0) }),
        (UIApplication.DidFinishLaunchingMessage.name, { post(UIApplication.DidFinishLaunchingMessage.self, $0) }),
        (UIApplication.DidReceiveMemoryWarningMessage.name, { post(UIApplication.DidReceiveMemoryWarningMessage.self, $0) }),
        (UIApplication.ProtectedDataDidBecomeAvailableMessage.name, { post(UIApplication.ProtectedDataDidBecomeAvailableMessage.self, $0) }),
        (UIApplication.ProtectedDataWillBecomeUnavailableMessage.name, { post(UIApplication.ProtectedDataWillBecomeUnavailableMessage.self, $0) }),
        (UIApplication.SignificantTimeChangeMessage.name, { post(UIApplication.SignificantTimeChangeMessage.self, $0) }),
        (UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage.name, { post(UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage.self, $0) }),
        (UIApplication.UserDidTakeScreenshotMessage.name, { post(UIApplication.UserDidTakeScreenshotMessage.self, $0) }),
        (UIApplication.WillEnterForegroundMessage.name, { post(UIApplication.WillEnterForegroundMessage.self, $0) }),
        (UIApplication.WillResignActiveMessage.name, { post(UIApplication.WillResignActiveMessage.self, $0) }),
        (UIApplication.WillTerminateMessage.name, { post(UIApplication.WillTerminateMessage.self, $0) }),
        (UIContentSizeCategory.DidChangeMessage.name, { post(UIContentSizeCategory.DidChangeMessage.self, $0) }),
        (UIDevice.BatteryLevelDidChangeMessage.name, { post(UIDevice.BatteryLevelDidChangeMessage.self, $0) }),
        (UIDevice.BatteryStateDidChangeMessage.name, { post(UIDevice.BatteryStateDidChangeMessage.self, $0) }),
        (UIDevice.OrientationDidChangeMessage.name, { post(UIDevice.OrientationDidChangeMessage.self, $0) }),
        (UIDevice.ProximityStateDidChangeMessage.name, { post(UIDevice.ProximityStateDidChangeMessage.self, $0) }),
        (UIDocument.StateChangedMessage.name, { post(UIDocument.StateChangedMessage.self, $0) }),
        (UIDocument.DidMoveToWritableLocationMessage.name, { post(UIDocument.DidMoveToWritableLocationMessage.self, $0) }),
        (UIFocusSystem.DidUpdateMessage.name, { post(UIFocusSystem.DidUpdateMessage.self, $0) }),
        (UIFocusSystem.MovementDidFailMessage.name, { post(UIFocusSystem.MovementDidFailMessage.self, $0) }),
        (UIPasteboard.ChangedMessage.name, { post(UIPasteboard.ChangedMessage.self, $0) }),
        (UIPasteboard.RemovedMessage.name, { post(UIPasteboard.RemovedMessage.self, $0) }),
        (UIPointerLockState.DidChangeMessage.name, { post(UIPointerLockState.DidChangeMessage.self, $0) }),
        (UIResponder.KeyboardDidChangeFrameMessage.name, { post(UIResponder.KeyboardDidChangeFrameMessage.self, $0) }),
        (UIResponder.KeyboardDidHideMessage.name, { post(UIResponder.KeyboardDidHideMessage.self, $0) }),
        (UIResponder.KeyboardDidShowMessage.name, { post(UIResponder.KeyboardDidShowMessage.self, $0) }),
        (UIResponder.KeyboardWillChangeFrameMessage.name, { post(UIResponder.KeyboardWillChangeFrameMessage.self, $0) }),
        (UIResponder.KeyboardWillHideMessage.name, { post(UIResponder.KeyboardWillHideMessage.self, $0) }),
        (UIResponder.KeyboardWillShowMessage.name, { post(UIResponder.KeyboardWillShowMessage.self, $0) }),
        (UIScene.DidActivateMessage.name, { post(UIScene.DidActivateMessage.self, $0) }),
        (UIScene.DidEnterBackgroundMessage.name, { post(UIScene.DidEnterBackgroundMessage.self, $0) }),
        (UIScene.SystemProtectionDidChangeMessage.name, { post(UIScene.SystemProtectionDidChangeMessage.self, $0) }),
        (UIScene.WillConnectMessage.name, { post(UIScene.WillConnectMessage.self, $0) }),
        (UIScene.WillDeactivateMessage.name, { post(UIScene.WillDeactivateMessage.self, $0) }),
        (UIScene.WillEnterForegroundMessage.name, { post(UIScene.WillEnterForegroundMessage.self, $0) }),
        (UIScreen.BrightnessDidChangeMessage.name, { post(UIScreen.BrightnessDidChangeMessage.self, $0) }),
        (UIScreen.CapturedDidChangeMessage.name, { post(UIScreen.CapturedDidChangeMessage.self, $0) }),
        (UIScreen.ModeDidChangeMessage.name, { post(UIScreen.ModeDidChangeMessage.self, $0) }),
        (UIScreen.ReferenceDisplayModeStatusDidChangeMessage.name, { post(UIScreen.ReferenceDisplayModeStatusDidChangeMessage.self, $0) }),
        (UITableView.SelectionDidChangeMessage.name, { post(UITableView.SelectionDidChangeMessage.self, $0) }),
        (UITextField.TextDidBeginEditingMessage.name, { post(UITextField.TextDidBeginEditingMessage.self, $0) }),
        (UITextField.TextDidChangeMessage.name, { post(UITextField.TextDidChangeMessage.self, $0) }),
        (UITextField.TextDidEndEditingMessage.name, { post(UITextField.TextDidEndEditingMessage.self, $0) }),
        (UITextInputMode.CurrentInputModeDidChangeMessage.name, { post(UITextInputMode.CurrentInputModeDidChangeMessage.self, $0) }),
        (UITextView.TextDidBeginEditingMessage.name, { post(UITextView.TextDidBeginEditingMessage.self, $0) }),
        (UITextView.TextDidChangeMessage.name, { post(UITextView.TextDidChangeMessage.self, $0) }),
        (UITextView.TextDidEndEditingMessage.name, { post(UITextView.TextDidEndEditingMessage.self, $0) }),
        (UIViewController.ShowDetailTargetDidChangeMessage.name, { post(UIViewController.ShowDetailTargetDidChangeMessage.self, $0) }),
        (UIWindow.DidBecomeHiddenMessage.name, { post(UIWindow.DidBecomeHiddenMessage.self, $0) }),
        (UIWindow.DidBecomeKeyMessage.name, { post(UIWindow.DidBecomeKeyMessage.self, $0) }),
        (UIWindow.DidBecomeVisibleMessage.name, { post(UIWindow.DidBecomeVisibleMessage.self, $0) }),
        (UIWindow.DidResignKeyMessage.name, { post(UIWindow.DidResignKeyMessage.self, $0) }),
    ]

    /// Starts bridging. Each message identifier calls it; later calls do nothing.
    nonisolated static func install() {
        guard !installed else { return }
        installed = true
        let center = NotificationCenter.default
        for (name, route) in routes {
            tokens.append(center.addObserver(forName: name, object: nil, queue: nil) { notification in
                let box = _UncheckedNotification(notification)
                if _MainQueue.isCurrent {
                    MainActor.assumeIsolated { route(box.notification) }
                } else {
                    DispatchQueue.main.async { MainActor.assumeIsolated { route(box.notification) } }
                }
            })
        }
    }

    static func post<M: NotificationCenter.MainActorMessage & _UIKitMessage>(_ type: M.Type, _ notification: Notification) {
        guard let message = M.makeMessage(notification) else { return }
        if M._postsWithSubject, let object = notification.object {
            M._post(message, subject: object as AnyObject)
        } else {
            NotificationCenter.default.post(message)
        }
    }

    static func post<M: NotificationCenter.AsyncMessage & _UIKitAsyncMessage>(_ type: M.Type, _ notification: Notification) {
        guard let message = M.makeMessage(notification) else { return }
        M._post(message)
    }

    // Helpers for the conversions.
    static func bool(_ value: Any?) -> Bool { (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false }

    static func compact(_ info: [AnyHashable: Any?]) -> [AnyHashable: Any] { info.compactMapValues { $0 } }

    struct KeyboardInfo { var begin, end: CGRect; var duration: TimeInterval; var curve: UIView.AnimationCurve; var isLocal: Bool; var screen: UIScreen }

    static func keyboard(_ notification: Notification) -> KeyboardInfo? {
        let info = notification.userInfo ?? [:]
        func rect(_ key: String) -> CGRect { (info[key] as? NSValue)?.cgRectValue ?? (info[key] as? CGRect) ?? .zero }
        func number(_ key: String) -> NSNumber? { info[key] as? NSNumber }
        let curve = (number(UIResponder.keyboardAnimationCurveUserInfoKey)?.intValue ?? (info[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int))
            .flatMap(UIView.AnimationCurve.init(rawValue:)) ?? .easeInOut
        let duration = number(UIResponder.keyboardAnimationDurationUserInfoKey)?.doubleValue ?? (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0
        let isLocal = info[UIResponder.keyboardIsLocalUserInfoKey].map(bool) ?? true
        return KeyboardInfo(begin: rect(UIResponder.keyboardFrameBeginUserInfoKey), end: rect(UIResponder.keyboardFrameEndUserInfoKey),
                            duration: duration, curve: curve, isLocal: isLocal, screen: notification.object as? UIScreen ?? UIScreen.main)
    }

    static func keyboardInfo(begin: CGRect, end: CGRect, duration: TimeInterval, curve: UIView.AnimationCurve, isLocal: Bool) -> [AnyHashable: Any] {
        [UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: begin), UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: end),
         UIResponder.keyboardAnimationDurationUserInfoKey: NSNumber(value: duration),
         UIResponder.keyboardAnimationCurveUserInfoKey: NSNumber(value: curve.rawValue), UIResponder.keyboardIsLocalUserInfoKey: NSNumber(value: isLocal)]
    }
}

/// A notification handed to the main queue (its object and userInfo are main-actor UIKit values).
private struct _UncheckedNotification: @unchecked Sendable {
    let notification: Notification
    init(_ notification: Notification) { self.notification = notification }
}

/// How the bridge posts a message: with its subject when the subject is an object.
@MainActor protocol _UIKitMessage {
    static func makeMessage(_ notification: Foundation.Notification) -> Self?
    static var _postsWithSubject: Bool { get }
    static func _post(_ message: Self, subject: AnyObject)
}

protocol _UIKitAsyncMessage: Sendable {
    static func makeMessage(_ notification: Foundation.Notification) -> Self?
    static func _post(_ message: Self)
}

private func info(_ notification: Notification) -> [AnyHashable: Any] { notification.userInfo ?? [:] }

extension UIAccessibility {
    public struct AssistiveTouchStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.assistiveTouchStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct BoldTextStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.boldTextStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct ButtonShapesEnabledStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.buttonShapesEnabledStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct ClosedCaptioningStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.closedCaptioningStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct DarkerSystemColorsStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.darkerSystemColorsStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct GrayscaleStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.grayscaleStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct GuidedAccessStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.guidedAccessStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct HearingDevicePairedEarDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.hearingDevicePairedEarDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct InvertColorsStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.invertColorsStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct MonoAudioStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.monoAudioStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct ReduceMotionStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.reduceMotionStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct ReduceTransparencyStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.reduceTransparencyStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct ShakeToUndoDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.shakeToUndoDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct SpeakScreenStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.speakScreenStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct SpeakSelectionStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.speakSelectionStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct SwitchControlStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.switchControlStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct VoiceOverStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public init() {}
        public static var name: Foundation.Notification.Name { UIAccessibility.voiceOverStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

    public struct AnnouncementDidFinishMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public var announcement: String
        public var wasSuccessful: Bool
        public init(announcement: String, wasSuccessful: Bool) {
            self.announcement = announcement
            self.wasSuccessful = wasSuccessful
        }
        public static var name: Foundation.Notification.Name { UIAccessibility.announcementDidFinishNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (info(notification)[UIAccessibility.announcementStringValueUserInfoKey] as? String).map {
                Self(announcement: $0, wasSuccessful: _MessageBridge.bool(info(notification)[UIAccessibility.announcementWasSuccessfulUserInfoKey]))
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil, userInfo: [UIAccessibility.announcementStringValueUserInfoKey: message.announcement,
                                                         UIAccessibility.announcementWasSuccessfulUserInfoKey: NSNumber(value: message.wasSuccessful)])
        }
    }

    public struct ElementFocusedMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIAccessibility
        public var element: AnyObject?
        public init(element: AnyObject?) {
            self.element = element
        }
        public static var name: Foundation.Notification.Name { UIAccessibility.elementFocusedNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self(element: info(notification)[UIAccessibility.focusedElementUserInfoKey].map { $0 as AnyObject })
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil, userInfo: message.element.map { [UIAccessibility.focusedElementUserInfoKey: $0] })
        }
    }

}

extension UIApplication {
    public struct BackgroundRefreshStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.backgroundRefreshStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct DidBecomeActiveMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.didBecomeActiveNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct DidEnterBackgroundMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.didEnterBackgroundNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct DidFinishLaunchingMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.didFinishLaunchingNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct DidReceiveMemoryWarningMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.didReceiveMemoryWarningNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct ProtectedDataDidBecomeAvailableMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.protectedDataDidBecomeAvailableNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct ProtectedDataWillBecomeUnavailableMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.protectedDataWillBecomeUnavailableNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct SignificantTimeChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.significantTimeChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct SystemPrefersReducedResourceUsageDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.systemPrefersReducedResourceUsageDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct UserDidTakeScreenshotMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.userDidTakeScreenshotNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct WillEnterForegroundMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.willEnterForegroundNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct WillResignActiveMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.willResignActiveNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

    public struct WillTerminateMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIApplication
        public init() {}
        public static var name: Foundation.Notification.Name { UIApplication.willTerminateNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIApplication._shared)
        }
    }

}

extension UIContentSizeCategory {
    public struct DidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var contentSize: String
        public var screen: UIScreen
        public init(contentSize: String, screen: UIScreen) {
            self.contentSize = contentSize
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIContentSizeCategory.didChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (info(notification)[UIContentSizeCategory.newValueUserInfoKey] as? String).map {
                Self(contentSize: $0, screen: notification.object as? UIScreen ?? UIScreen.main)
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: [UIContentSizeCategory.newValueUserInfoKey: message.contentSize])
        }
    }

}

extension UIDevice {
    public struct BatteryLevelDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIDevice
        public init() {}
        public static var name: Foundation.Notification.Name { UIDevice.batteryLevelDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIDevice._current)
        }
    }

    public struct BatteryStateDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIDevice
        public init() {}
        public static var name: Foundation.Notification.Name { UIDevice.batteryStateDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIDevice._current)
        }
    }

    public struct OrientationDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIDevice
        public init() {}
        public static var name: Foundation.Notification.Name { UIDevice.orientationDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIDevice._current)
        }
    }

    public struct ProximityStateDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIDevice
        public init() {}
        public static var name: Foundation.Notification.Name { UIDevice.proximityStateDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIDevice._current)
        }
    }

}

extension UIDocument {
    public struct StateChangedMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIDocument
        public var document: UIDocument
        public init(document: UIDocument) {
            self.document = document
        }
        public static var name: Foundation.Notification.Name { UIDocument.stateChangedNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIDocument).map { Self(document: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.document)
        }
    }

    public struct DidMoveToWritableLocationMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = UIDocument
        public var document: UIDocument
        public var oldURL: URL
        public init(document: UIDocument, oldURL: URL) {
            self.document = document
            self.oldURL = oldURL
        }
        public static var name: Foundation.Notification.Name { UIDocument.didMoveToWritableLocationNotification }
        public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIDocument).flatMap { document in
                (info(notification)[UIDocument.didMoveToWritableLocationOldURLKey] as? URL).map { Self(document: document, oldURL: $0) }
            }
        }
        public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.document, userInfo: [UIDocument.didMoveToWritableLocationOldURLKey: message.oldURL])
        }
    }

}

extension UIFocusSystem {
    public struct DidUpdateMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIFocusSystem
        public var updateContext: UIFocusUpdateContext?
        public var animationCoordinator: UIFocusAnimationCoordinator?
        public var focusSystem: UIFocusSystem
        public init(updateContext: UIFocusUpdateContext?, animationCoordinator: UIFocusAnimationCoordinator?, focusSystem: UIFocusSystem) {
            self.updateContext = updateContext
            self.animationCoordinator = animationCoordinator
            self.focusSystem = focusSystem
        }
        public static var name: Foundation.Notification.Name { UIFocusSystem.didUpdateNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIFocusSystem).map {
                Self(updateContext: info(notification)[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext,
                     animationCoordinator: info(notification)[UIFocusSystem.animationCoordinatorUserInfoKey] as? UIFocusAnimationCoordinator, focusSystem: $0)
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.focusSystem, userInfo: _MessageBridge.compact([
            UIFocusSystem.focusUpdateContextUserInfoKey: message.updateContext, UIFocusSystem.animationCoordinatorUserInfoKey: message.animationCoordinator]))
        }
    }

    public struct MovementDidFailMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIFocusSystem
        public var updateContext: UIFocusUpdateContext?
        public var focusSystem: UIFocusSystem
        public init(updateContext: UIFocusUpdateContext?, focusSystem: UIFocusSystem) {
            self.updateContext = updateContext
            self.focusSystem = focusSystem
        }
        public static var name: Foundation.Notification.Name { UIFocusSystem.movementDidFailNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIFocusSystem).map {
                Self(updateContext: info(notification)[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext, focusSystem: $0)
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.focusSystem, userInfo: _MessageBridge.compact([
            UIFocusSystem.focusUpdateContextUserInfoKey: message.updateContext]))
        }
    }

}

extension UIPasteboard {
    public struct ChangedMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIPasteboard
        public var typesAdded: [String]
        public var typesRemoved: [String]
        public init(typesAdded: [String], typesRemoved: [String]) {
            self.typesAdded = typesAdded
            self.typesRemoved = typesRemoved
        }
        public static var name: Foundation.Notification.Name { UIPasteboard.changedNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self(typesAdded: info(notification)[UIPasteboard.changedTypesAddedUserInfoKey] as? [String] ?? [],
                 typesRemoved: info(notification)[UIPasteboard.changedTypesRemovedUserInfoKey] as? [String] ?? [])
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIPasteboard.general, userInfo: [UIPasteboard.changedTypesAddedUserInfoKey: message.typesAdded,
                                                                         UIPasteboard.changedTypesRemovedUserInfoKey: message.typesRemoved])
        }
    }

    public struct RemovedMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIPasteboard
        public init() {}
        public static var name: Foundation.Notification.Name { UIPasteboard.removedNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: UIPasteboard.general)
        }
    }

}

extension UIPointerLockState {
    public struct DidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIPointerLockState
        public var scene: UIScene
        public var pointerLockState: UIPointerLockState
        public init(scene: UIScene, pointerLockState: UIPointerLockState) {
            self.scene = scene
            self.pointerLockState = pointerLockState
        }
        public static var name: Foundation.Notification.Name { UIPointerLockState.didChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIPointerLockState).flatMap { state in
                (info(notification)[UIPointerLockState.sceneUserInfoKey] as? UIScene).map { Self(scene: $0, pointerLockState: state) }
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.pointerLockState, userInfo: [UIPointerLockState.sceneUserInfoKey: message.scene])
        }
    }

}

extension UIResponder {
    public struct KeyboardDidChangeFrameMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardDidChangeFrameNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

    public struct KeyboardDidHideMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardDidHideNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

    public struct KeyboardDidShowMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardDidShowNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

    public struct KeyboardWillChangeFrameMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardWillChangeFrameNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

    public struct KeyboardWillHideMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardWillHideNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

    public struct KeyboardWillShowMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var beginFrame: CGRect
        public var endFrame: CGRect
        public var animationDuration: TimeInterval
        public var animationCurve: UIView.AnimationCurve
        public var isLocal: Bool
        public var screen: UIScreen
        public init(beginFrame: CGRect, endFrame: CGRect, animationDuration: TimeInterval, animationCurve: UIView.AnimationCurve, isLocal: Bool, screen: UIScreen) {
            self.beginFrame = beginFrame
            self.endFrame = endFrame
            self.animationDuration = animationDuration
            self.animationCurve = animationCurve
            self.isLocal = isLocal
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIResponder.keyboardWillShowNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return _MessageBridge.keyboard(notification).map { Self(beginFrame: $0.begin, endFrame: $0.end, animationDuration: $0.duration, animationCurve: $0.curve, isLocal: $0.isLocal, screen: $0.screen) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen, userInfo: _MessageBridge.keyboardInfo(begin: message.beginFrame, end: message.endFrame,
            duration: message.animationDuration, curve: message.animationCurve, isLocal: message.isLocal))
        }
    }

}

extension UIScene {
    public struct DidActivateMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.didActivateNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

    public struct DidEnterBackgroundMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.didEnterBackgroundNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

    public struct SystemProtectionDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.systemProtectionDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

    public struct WillConnectMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.willConnectNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

    public struct WillDeactivateMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.willDeactivateNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

    public struct WillEnterForegroundMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScene
        public var scene: UIScene
        public init(scene: UIScene) {
            self.scene = scene
        }
        public static var name: Foundation.Notification.Name { UIScene.willEnterForegroundNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScene).map { Self(scene: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.scene)
        }
    }

}

extension UIScreen {
    public struct BrightnessDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var screen: UIScreen
        public init(screen: UIScreen) {
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIScreen.brightnessDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScreen).map { Self(screen: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen)
        }
    }

    public struct CapturedDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var screen: UIScreen
        public init(screen: UIScreen) {
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIScreen.capturedDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScreen).map { Self(screen: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen)
        }
    }

    public struct ModeDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var screen: UIScreen
        public init(screen: UIScreen) {
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIScreen.modeDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScreen).map { Self(screen: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen)
        }
    }

    public struct ReferenceDisplayModeStatusDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIScreen
        public var screen: UIScreen
        public init(screen: UIScreen) {
            self.screen = screen
        }
        public static var name: Foundation.Notification.Name { UIScreen.referenceDisplayModeStatusDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIScreen).map { Self(screen: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.screen)
        }
    }

}

extension UITableView {
    public struct SelectionDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITableView
        public var tableView: UITableView
        public init(tableView: UITableView) {
            self.tableView = tableView
        }
        public static var name: Foundation.Notification.Name { UITableView.selectionDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITableView).map { Self(tableView: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.tableView)
        }
    }

}

extension UITextField {
    public struct TextDidBeginEditingMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextField
        public var textField: UITextField
        public init(textField: UITextField) {
            self.textField = textField
        }
        public static var name: Foundation.Notification.Name { UITextField.textDidBeginEditingNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextField).map { Self(textField: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textField)
        }
    }

    public struct TextDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextField
        public var textField: UITextField
        public init(textField: UITextField) {
            self.textField = textField
        }
        public static var name: Foundation.Notification.Name { UITextField.textDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextField).map { Self(textField: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textField)
        }
    }

    public struct TextDidEndEditingMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextField
        public var reason: UITextField.DidEndEditingReason?
        public var textField: UITextField
        public init(reason: UITextField.DidEndEditingReason?, textField: UITextField) {
            self.reason = reason
            self.textField = textField
        }
        public static var name: Foundation.Notification.Name { UITextField.textDidEndEditingNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextField).map {
                Self(reason: (info(notification)[UITextField.didEndEditingReasonUserInfoKey] as? Int).flatMap(UITextField.DidEndEditingReason.init(rawValue:))
                    ?? (info(notification)[UITextField.didEndEditingReasonUserInfoKey] as? NSNumber).flatMap { UITextField.DidEndEditingReason(rawValue: $0.intValue) },
                     textField: $0)
            }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textField,
                     userInfo: message.reason.map { [UITextField.didEndEditingReasonUserInfoKey: NSNumber(value: $0.rawValue)] })
        }
    }

}

extension UITextInputMode {
    public struct CurrentInputModeDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextInputMode
        public init() {}
        public static var name: Foundation.Notification.Name { UITextInputMode.currentInputModeDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return Self()
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: nil)
        }
    }

}

extension UITextView {
    public struct TextDidBeginEditingMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextView
        public var textView: UITextView
        public init(textView: UITextView) {
            self.textView = textView
        }
        public static var name: Foundation.Notification.Name { UITextView.textDidBeginEditingNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextView).map { Self(textView: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textView)
        }
    }

    public struct TextDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextView
        public var textView: UITextView
        public init(textView: UITextView) {
            self.textView = textView
        }
        public static var name: Foundation.Notification.Name { UITextView.textDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextView).map { Self(textView: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textView)
        }
    }

    public struct TextDidEndEditingMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UITextView
        public var textView: UITextView
        public init(textView: UITextView) {
            self.textView = textView
        }
        public static var name: Foundation.Notification.Name { UITextView.textDidEndEditingNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UITextView).map { Self(textView: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.textView)
        }
    }

}

extension UIViewController {
    public struct ShowDetailTargetDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIViewController
        public var viewController: UIViewController
        public init(viewController: UIViewController) {
            self.viewController = viewController
        }
        public static var name: Foundation.Notification.Name { UIViewController.showDetailTargetDidChangeNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIViewController).map { Self(viewController: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.viewController)
        }
    }

}

extension UIWindow {
    public struct DidBecomeHiddenMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIWindow
        public var window: UIWindow
        public init(window: UIWindow) {
            self.window = window
        }
        public static var name: Foundation.Notification.Name { UIWindow.didBecomeHiddenNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIWindow).map { Self(window: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.window)
        }
    }

    public struct DidBecomeKeyMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIWindow
        public var window: UIWindow
        public init(window: UIWindow) {
            self.window = window
        }
        public static var name: Foundation.Notification.Name { UIWindow.didBecomeKeyNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIWindow).map { Self(window: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.window)
        }
    }

    public struct DidBecomeVisibleMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIWindow
        public var window: UIWindow
        public init(window: UIWindow) {
            self.window = window
        }
        public static var name: Foundation.Notification.Name { UIWindow.didBecomeVisibleNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIWindow).map { Self(window: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.window)
        }
    }

    public struct DidResignKeyMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = UIWindow
        public var window: UIWindow
        public init(window: UIWindow) {
            self.window = window
        }
        public static var name: Foundation.Notification.Name { UIWindow.didResignKeyNotification }
        @preconcurrency @MainActor public static func makeMessage(_ notification: Foundation.Notification) -> Self? {
            guard notification.name == name else { return nil }
            return (notification.object as? UIWindow).map { Self(window: $0) }
        }
        @preconcurrency @MainActor public static func makeNotification(_ message: Self) -> Foundation.Notification {
            Foundation.Notification(name: name, object: message.window)
        }
    }

}

extension UIAccessibility.AssistiveTouchStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.BoldTextStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ClosedCaptioningStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.DarkerSystemColorsStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.GrayscaleStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.GuidedAccessStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.HearingDevicePairedEarDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.InvertColorsStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.MonoAudioStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ReduceMotionStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ReduceTransparencyStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ShakeToUndoDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.SpeakScreenStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.SpeakSelectionStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.SwitchControlStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.VoiceOverStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.AnnouncementDidFinishMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIAccessibility.ElementFocusedMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { false }
    static func _post(_ message: Self, subject: AnyObject) { NotificationCenter.default.post(message) }
}

extension UIApplication.BackgroundRefreshStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.DidBecomeActiveMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.DidEnterBackgroundMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.DidFinishLaunchingMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.DidReceiveMemoryWarningMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.ProtectedDataDidBecomeAvailableMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.ProtectedDataWillBecomeUnavailableMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.SignificantTimeChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.UserDidTakeScreenshotMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.WillEnterForegroundMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.WillResignActiveMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIApplication.WillTerminateMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIApplication { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIContentSizeCategory.DidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDevice.BatteryLevelDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIDevice { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDevice.BatteryStateDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIDevice { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDevice.OrientationDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIDevice { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDevice.ProximityStateDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIDevice { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDocument.StateChangedMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIDocument { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIDocument.DidMoveToWritableLocationMessage: _UIKitAsyncMessage {
    static func _post(_ message: Self) { NotificationCenter.default.post(message, subject: message.document) }
}

extension UIFocusSystem.DidUpdateMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIFocusSystem { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIFocusSystem.MovementDidFailMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIFocusSystem { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIPasteboard.ChangedMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIPasteboard { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIPasteboard.RemovedMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIPasteboard { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIPointerLockState.DidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIPointerLockState { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardDidChangeFrameMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardDidHideMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardDidShowMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardWillChangeFrameMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardWillHideMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIResponder.KeyboardWillShowMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.DidActivateMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.DidEnterBackgroundMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.SystemProtectionDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.WillConnectMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.WillDeactivateMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScene.WillEnterForegroundMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScene { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScreen.BrightnessDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScreen.CapturedDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScreen.ModeDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIScreen.ReferenceDisplayModeStatusDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIScreen { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITableView.SelectionDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITableView { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextField.TextDidBeginEditingMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextField { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextField.TextDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextField { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextField.TextDidEndEditingMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextField { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextInputMode.CurrentInputModeDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextInputMode { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextView.TextDidBeginEditingMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextView { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextView.TextDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextView { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UITextView.TextDidEndEditingMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UITextView { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIViewController.ShowDetailTargetDidChangeMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIViewController { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIWindow.DidBecomeHiddenMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIWindow { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIWindow.DidBecomeKeyMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIWindow { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIWindow.DidBecomeVisibleMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIWindow { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension UIWindow.DidResignKeyMessage: _UIKitMessage {
    static var _postsWithSubject: Bool { true }
    static func _post(_ message: Self, subject: AnyObject) {
        if let subject = subject as? UIWindow { NotificationCenter.default.post(message, subject: subject) } else { NotificationCenter.default.post(message) }
    }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.AssistiveTouchStatusDidChangeMessage> {
    public static var assistiveTouchStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.AssistiveTouchStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.BoldTextStatusDidChangeMessage> {
    public static var boldTextStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.BoldTextStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage> {
    public static var buttonShapesEnabledStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ClosedCaptioningStatusDidChangeMessage> {
    public static var closedCaptioningStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ClosedCaptioningStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.DarkerSystemColorsStatusDidChangeMessage> {
    public static var darkerSystemColorsStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.DarkerSystemColorsStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.GrayscaleStatusDidChangeMessage> {
    public static var grayscaleStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.GrayscaleStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.GuidedAccessStatusDidChangeMessage> {
    public static var guidedAccessStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.GuidedAccessStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.HearingDevicePairedEarDidChangeMessage> {
    public static var hearingDevicePairedEarDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.HearingDevicePairedEarDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.InvertColorsStatusDidChangeMessage> {
    public static var invertColorsStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.InvertColorsStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.MonoAudioStatusDidChangeMessage> {
    public static var monoAudioStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.MonoAudioStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ReduceMotionStatusDidChangeMessage> {
    public static var reduceMotionStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ReduceMotionStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ReduceTransparencyStatusDidChangeMessage> {
    public static var reduceTransparencyStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ReduceTransparencyStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ShakeToUndoDidChangeMessage> {
    public static var shakeToUndoDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ShakeToUndoDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.SpeakScreenStatusDidChangeMessage> {
    public static var speakScreenStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.SpeakScreenStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.SpeakSelectionStatusDidChangeMessage> {
    public static var speakSelectionStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.SpeakSelectionStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.SwitchControlStatusDidChangeMessage> {
    public static var switchControlStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.SwitchControlStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.VoiceOverStatusDidChangeMessage> {
    public static var voiceOverStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIAccessibility.VoiceOverStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.AnnouncementDidFinishMessage> {
    public static var announcementDidFinish: NotificationCenter.BaseMessageIdentifier<UIAccessibility.AnnouncementDidFinishMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIAccessibility.ElementFocusedMessage> {
    public static var elementFocused: NotificationCenter.BaseMessageIdentifier<UIAccessibility.ElementFocusedMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.BackgroundRefreshStatusDidChangeMessage> {
    public static var backgroundRefreshStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIApplication.BackgroundRefreshStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.DidBecomeActiveMessage> {
    public static var didBecomeActive: NotificationCenter.BaseMessageIdentifier<UIApplication.DidBecomeActiveMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.DidEnterBackgroundMessage> {
    public static var didEnterBackground: NotificationCenter.BaseMessageIdentifier<UIApplication.DidEnterBackgroundMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.DidFinishLaunchingMessage> {
    public static var didFinishLaunching: NotificationCenter.BaseMessageIdentifier<UIApplication.DidFinishLaunchingMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.DidReceiveMemoryWarningMessage> {
    public static var didReceiveMemoryWarning: NotificationCenter.BaseMessageIdentifier<UIApplication.DidReceiveMemoryWarningMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.ProtectedDataDidBecomeAvailableMessage> {
    public static var protectedDataDidBecomeAvailable: NotificationCenter.BaseMessageIdentifier<UIApplication.ProtectedDataDidBecomeAvailableMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.ProtectedDataWillBecomeUnavailableMessage> {
    public static var protectedDataWillBecomeUnavailable: NotificationCenter.BaseMessageIdentifier<UIApplication.ProtectedDataWillBecomeUnavailableMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.SignificantTimeChangeMessage> {
    public static var significantTimeChange: NotificationCenter.BaseMessageIdentifier<UIApplication.SignificantTimeChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage> {
    public static var systemPrefersReducedResourceUsageDidChange: NotificationCenter.BaseMessageIdentifier<UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.UserDidTakeScreenshotMessage> {
    public static var userDidTakeScreenshot: NotificationCenter.BaseMessageIdentifier<UIApplication.UserDidTakeScreenshotMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.WillEnterForegroundMessage> {
    public static var willEnterForeground: NotificationCenter.BaseMessageIdentifier<UIApplication.WillEnterForegroundMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.WillResignActiveMessage> {
    public static var willResignActive: NotificationCenter.BaseMessageIdentifier<UIApplication.WillResignActiveMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIApplication.WillTerminateMessage> {
    public static var willTerminate: NotificationCenter.BaseMessageIdentifier<UIApplication.WillTerminateMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIContentSizeCategory.DidChangeMessage> {
    public static var contentSizeCategoryDidChange: NotificationCenter.BaseMessageIdentifier<UIContentSizeCategory.DidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDevice.BatteryLevelDidChangeMessage> {
    public static var batteryLevelDidChange: NotificationCenter.BaseMessageIdentifier<UIDevice.BatteryLevelDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDevice.BatteryStateDidChangeMessage> {
    public static var batteryStateDidChange: NotificationCenter.BaseMessageIdentifier<UIDevice.BatteryStateDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDevice.OrientationDidChangeMessage> {
    public static var orientationDidChange: NotificationCenter.BaseMessageIdentifier<UIDevice.OrientationDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDevice.ProximityStateDidChangeMessage> {
    public static var proximityStateDidChange: NotificationCenter.BaseMessageIdentifier<UIDevice.ProximityStateDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDocument.StateChangedMessage> {
    public static var stateChanged: NotificationCenter.BaseMessageIdentifier<UIDocument.StateChangedMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIDocument.DidMoveToWritableLocationMessage> {
    public static var didMoveToWritableLocation: NotificationCenter.BaseMessageIdentifier<UIDocument.DidMoveToWritableLocationMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIFocusSystem.DidUpdateMessage> {
    public static var didUpdate: NotificationCenter.BaseMessageIdentifier<UIFocusSystem.DidUpdateMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIFocusSystem.MovementDidFailMessage> {
    public static var movementDidFail: NotificationCenter.BaseMessageIdentifier<UIFocusSystem.MovementDidFailMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIPasteboard.ChangedMessage> {
    public static var changed: NotificationCenter.BaseMessageIdentifier<UIPasteboard.ChangedMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIPasteboard.RemovedMessage> {
    public static var removed: NotificationCenter.BaseMessageIdentifier<UIPasteboard.RemovedMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIPointerLockState.DidChangeMessage> {
    public static var didChange: NotificationCenter.BaseMessageIdentifier<UIPointerLockState.DidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidChangeFrameMessage> {
    public static var keyboardDidChangeFrame: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidChangeFrameMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidHideMessage> {
    public static var keyboardDidHide: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidHideMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidShowMessage> {
    public static var keyboardDidShow: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardDidShowMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillChangeFrameMessage> {
    public static var keyboardWillChangeFrame: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillChangeFrameMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillHideMessage> {
    public static var keyboardWillHide: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillHideMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillShowMessage> {
    public static var keyboardWillShow: NotificationCenter.BaseMessageIdentifier<UIResponder.KeyboardWillShowMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.DidActivateMessage> {
    public static var didActivate: NotificationCenter.BaseMessageIdentifier<UIScene.DidActivateMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.DidEnterBackgroundMessage> {
    public static var didEnterBackground: NotificationCenter.BaseMessageIdentifier<UIScene.DidEnterBackgroundMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.SystemProtectionDidChangeMessage> {
    public static var systemProtectionDidChange: NotificationCenter.BaseMessageIdentifier<UIScene.SystemProtectionDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.WillConnectMessage> {
    public static var willConnect: NotificationCenter.BaseMessageIdentifier<UIScene.WillConnectMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.WillDeactivateMessage> {
    public static var willDeactivate: NotificationCenter.BaseMessageIdentifier<UIScene.WillDeactivateMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScene.WillEnterForegroundMessage> {
    public static var willEnterForeground: NotificationCenter.BaseMessageIdentifier<UIScene.WillEnterForegroundMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScreen.BrightnessDidChangeMessage> {
    public static var brightnessDidChange: NotificationCenter.BaseMessageIdentifier<UIScreen.BrightnessDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScreen.CapturedDidChangeMessage> {
    public static var capturedDidChange: NotificationCenter.BaseMessageIdentifier<UIScreen.CapturedDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScreen.ModeDidChangeMessage> {
    public static var modeDidChange: NotificationCenter.BaseMessageIdentifier<UIScreen.ModeDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIScreen.ReferenceDisplayModeStatusDidChangeMessage> {
    public static var referenceDisplayModeStatusDidChange: NotificationCenter.BaseMessageIdentifier<UIScreen.ReferenceDisplayModeStatusDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITableView.SelectionDidChangeMessage> {
    public static var selectionDidChange: NotificationCenter.BaseMessageIdentifier<UITableView.SelectionDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextField.TextDidBeginEditingMessage> {
    public static var textDidBeginEditing: NotificationCenter.BaseMessageIdentifier<UITextField.TextDidBeginEditingMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextField.TextDidChangeMessage> {
    public static var textDidChange: NotificationCenter.BaseMessageIdentifier<UITextField.TextDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextField.TextDidEndEditingMessage> {
    public static var textDidEndEditing: NotificationCenter.BaseMessageIdentifier<UITextField.TextDidEndEditingMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextInputMode.CurrentInputModeDidChangeMessage> {
    public static var currentInputModeDidChange: NotificationCenter.BaseMessageIdentifier<UITextInputMode.CurrentInputModeDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextView.TextDidBeginEditingMessage> {
    public static var textDidBeginEditing: NotificationCenter.BaseMessageIdentifier<UITextView.TextDidBeginEditingMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextView.TextDidChangeMessage> {
    public static var textDidChange: NotificationCenter.BaseMessageIdentifier<UITextView.TextDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UITextView.TextDidEndEditingMessage> {
    public static var textDidEndEditing: NotificationCenter.BaseMessageIdentifier<UITextView.TextDidEndEditingMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIViewController.ShowDetailTargetDidChangeMessage> {
    public static var showDetailTargetDidChange: NotificationCenter.BaseMessageIdentifier<UIViewController.ShowDetailTargetDidChangeMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeHiddenMessage> {
    public static var didBecomeHidden: NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeHiddenMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeKeyMessage> {
    public static var didBecomeKey: NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeKeyMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeVisibleMessage> {
    public static var didBecomeVisible: NotificationCenter.BaseMessageIdentifier<UIWindow.DidBecomeVisibleMessage> { _MessageBridge.install(); return .init() }
}

extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UIWindow.DidResignKeyMessage> {
    public static var didResignKey: NotificationCenter.BaseMessageIdentifier<UIWindow.DidResignKeyMessage> { _MessageBridge.install(); return .init() }
}
