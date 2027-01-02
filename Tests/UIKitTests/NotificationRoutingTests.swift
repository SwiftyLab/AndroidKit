import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct NotificationRoutingTests {
    // Use the same route the classic observer invokes. Posting raw lifecycle notifications to the
    // shared center would also trigger unrelated app observers left alive by another test.
    private func route<M: NotificationCenter.MainActorMessage & _UIKitMessage>(
        _ identifier: NotificationCenter.BaseMessageIdentifier<M>, _ message: M, _ name: Notification.Name,
        _ encode: @escaping @MainActor (M) -> Notification
    ) throws {
        let notification = encode(message)
        #expect(notification.name == name)
        #expect(M.makeMessage(Notification(name: Notification.Name("unrelated"))) == nil)
        let handler = try #require(_MessageBridge.routes.first { $0.0 == name })
        let center = NotificationCenter.default
        var received: [Notification] = []
        let token = center.addObserver(of: M.Subject.self, for: identifier) { received.append(encode($0)) }
        defer { center.removeObserver(token) }
        handler.1(notification)
        try #require(received.count == 1)
        let result = received[0]
        #expect(result.name == name)
        #expect(result.object as AnyObject? === notification.object as AnyObject?)
        let expected = notification.userInfo ?? [:], actual = result.userInfo ?? [:]
        #expect(Set(actual.keys) == Set(expected.keys))
        for (key, value) in expected {
            if key == AnyHashable(UIResponder.keyboardFrameBeginUserInfoKey) || key == AnyHashable(UIResponder.keyboardFrameEndUserInfoKey) {
                #expect((actual[key] as? NSValue)?.cgRectValue == (value as? NSValue)?.cgRectValue)
            } else {
                let object = try #require(value as? NSObject)
                #expect(object.isEqual(actual[key]), "Changed \(name.rawValue) field \(key)")
            }
        }
    }

    @Test func accessibilityRoutes() throws {
        try route(.assistiveTouchStatusDidChange, UIAccessibility.AssistiveTouchStatusDidChangeMessage(),
                  UIAccessibility.assistiveTouchStatusDidChangeNotification, UIAccessibility.AssistiveTouchStatusDidChangeMessage.makeNotification)
        try route(.boldTextStatusDidChange, UIAccessibility.BoldTextStatusDidChangeMessage(),
                  UIAccessibility.boldTextStatusDidChangeNotification, UIAccessibility.BoldTextStatusDidChangeMessage.makeNotification)
        try route(.buttonShapesEnabledStatusDidChange, UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage(),
                  UIAccessibility.buttonShapesEnabledStatusDidChangeNotification, UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage.makeNotification)
        try route(.closedCaptioningStatusDidChange, UIAccessibility.ClosedCaptioningStatusDidChangeMessage(),
                  UIAccessibility.closedCaptioningStatusDidChangeNotification, UIAccessibility.ClosedCaptioningStatusDidChangeMessage.makeNotification)
        try route(.darkerSystemColorsStatusDidChange, UIAccessibility.DarkerSystemColorsStatusDidChangeMessage(),
                  UIAccessibility.darkerSystemColorsStatusDidChangeNotification, UIAccessibility.DarkerSystemColorsStatusDidChangeMessage.makeNotification)
        try route(.grayscaleStatusDidChange, UIAccessibility.GrayscaleStatusDidChangeMessage(),
                  UIAccessibility.grayscaleStatusDidChangeNotification, UIAccessibility.GrayscaleStatusDidChangeMessage.makeNotification)
        try route(.guidedAccessStatusDidChange, UIAccessibility.GuidedAccessStatusDidChangeMessage(),
                  UIAccessibility.guidedAccessStatusDidChangeNotification, UIAccessibility.GuidedAccessStatusDidChangeMessage.makeNotification)
        try route(.hearingDevicePairedEarDidChange, UIAccessibility.HearingDevicePairedEarDidChangeMessage(),
                  UIAccessibility.hearingDevicePairedEarDidChangeNotification, UIAccessibility.HearingDevicePairedEarDidChangeMessage.makeNotification)
        try route(.invertColorsStatusDidChange, UIAccessibility.InvertColorsStatusDidChangeMessage(),
                  UIAccessibility.invertColorsStatusDidChangeNotification, UIAccessibility.InvertColorsStatusDidChangeMessage.makeNotification)
        try route(.monoAudioStatusDidChange, UIAccessibility.MonoAudioStatusDidChangeMessage(),
                  UIAccessibility.monoAudioStatusDidChangeNotification, UIAccessibility.MonoAudioStatusDidChangeMessage.makeNotification)
        try route(.reduceMotionStatusDidChange, UIAccessibility.ReduceMotionStatusDidChangeMessage(),
                  UIAccessibility.reduceMotionStatusDidChangeNotification, UIAccessibility.ReduceMotionStatusDidChangeMessage.makeNotification)
        try route(.reduceTransparencyStatusDidChange, UIAccessibility.ReduceTransparencyStatusDidChangeMessage(),
                  UIAccessibility.reduceTransparencyStatusDidChangeNotification, UIAccessibility.ReduceTransparencyStatusDidChangeMessage.makeNotification)
        try route(.shakeToUndoDidChange, UIAccessibility.ShakeToUndoDidChangeMessage(),
                  UIAccessibility.shakeToUndoDidChangeNotification, UIAccessibility.ShakeToUndoDidChangeMessage.makeNotification)
        try route(.speakScreenStatusDidChange, UIAccessibility.SpeakScreenStatusDidChangeMessage(),
                  UIAccessibility.speakScreenStatusDidChangeNotification, UIAccessibility.SpeakScreenStatusDidChangeMessage.makeNotification)
        try route(.speakSelectionStatusDidChange, UIAccessibility.SpeakSelectionStatusDidChangeMessage(),
                  UIAccessibility.speakSelectionStatusDidChangeNotification, UIAccessibility.SpeakSelectionStatusDidChangeMessage.makeNotification)
        try route(.switchControlStatusDidChange, UIAccessibility.SwitchControlStatusDidChangeMessage(),
                  UIAccessibility.switchControlStatusDidChangeNotification, UIAccessibility.SwitchControlStatusDidChangeMessage.makeNotification)
        try route(.voiceOverStatusDidChange, UIAccessibility.VoiceOverStatusDidChangeMessage(),
                  UIAccessibility.voiceOverStatusDidChangeNotification, UIAccessibility.VoiceOverStatusDidChangeMessage.makeNotification)
        try route(.announcementDidFinish, UIAccessibility.AnnouncementDidFinishMessage(announcement: "Ready", wasSuccessful: true),
                  UIAccessibility.announcementDidFinishNotification, UIAccessibility.AnnouncementDidFinishMessage.makeNotification)
        try route(.elementFocused, UIAccessibility.ElementFocusedMessage(element: UIView()),
                  UIAccessibility.elementFocusedNotification, UIAccessibility.ElementFocusedMessage.makeNotification)
    }

    @Test func applicationRoutes() throws {
        try route(.backgroundRefreshStatusDidChange, UIApplication.BackgroundRefreshStatusDidChangeMessage(),
                  UIApplication.backgroundRefreshStatusDidChangeNotification, UIApplication.BackgroundRefreshStatusDidChangeMessage.makeNotification)
        try route(.didBecomeActive, UIApplication.DidBecomeActiveMessage(),
                  UIApplication.didBecomeActiveNotification, UIApplication.DidBecomeActiveMessage.makeNotification)
        try route(.didEnterBackground, UIApplication.DidEnterBackgroundMessage(),
                  UIApplication.didEnterBackgroundNotification, UIApplication.DidEnterBackgroundMessage.makeNotification)
        try route(.didFinishLaunching, UIApplication.DidFinishLaunchingMessage(),
                  UIApplication.didFinishLaunchingNotification, UIApplication.DidFinishLaunchingMessage.makeNotification)
        try route(.didReceiveMemoryWarning, UIApplication.DidReceiveMemoryWarningMessage(),
                  UIApplication.didReceiveMemoryWarningNotification, UIApplication.DidReceiveMemoryWarningMessage.makeNotification)
        try route(.protectedDataDidBecomeAvailable, UIApplication.ProtectedDataDidBecomeAvailableMessage(),
                  UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.ProtectedDataDidBecomeAvailableMessage.makeNotification)
        try route(.protectedDataWillBecomeUnavailable, UIApplication.ProtectedDataWillBecomeUnavailableMessage(),
                  UIApplication.protectedDataWillBecomeUnavailableNotification, UIApplication.ProtectedDataWillBecomeUnavailableMessage.makeNotification)
        try route(.significantTimeChange, UIApplication.SignificantTimeChangeMessage(),
                  UIApplication.significantTimeChangeNotification, UIApplication.SignificantTimeChangeMessage.makeNotification)
        try route(.systemPrefersReducedResourceUsageDidChange, UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage(),
                  UIApplication.systemPrefersReducedResourceUsageDidChangeNotification, UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage.makeNotification)
        try route(.userDidTakeScreenshot, UIApplication.UserDidTakeScreenshotMessage(),
                  UIApplication.userDidTakeScreenshotNotification, UIApplication.UserDidTakeScreenshotMessage.makeNotification)
        try route(.willEnterForeground, UIApplication.WillEnterForegroundMessage(),
                  UIApplication.willEnterForegroundNotification, UIApplication.WillEnterForegroundMessage.makeNotification)
        try route(.willResignActive, UIApplication.WillResignActiveMessage(),
                  UIApplication.willResignActiveNotification, UIApplication.WillResignActiveMessage.makeNotification)
        try route(.willTerminate, UIApplication.WillTerminateMessage(),
                  UIApplication.willTerminateNotification, UIApplication.WillTerminateMessage.makeNotification)
    }

    @Test func contentSizeCategoryRoutes() throws {
        try route(.contentSizeCategoryDidChange, UIContentSizeCategory.DidChangeMessage(contentSize: UIContentSizeCategory.extraLarge.rawValue, screen: UIScreen.main),
                  UIContentSizeCategory.didChangeNotification, UIContentSizeCategory.DidChangeMessage.makeNotification)
    }

    @Test func deviceRoutes() throws {
        try route(.batteryLevelDidChange, UIDevice.BatteryLevelDidChangeMessage(),
                  UIDevice.batteryLevelDidChangeNotification, UIDevice.BatteryLevelDidChangeMessage.makeNotification)
        try route(.batteryStateDidChange, UIDevice.BatteryStateDidChangeMessage(),
                  UIDevice.batteryStateDidChangeNotification, UIDevice.BatteryStateDidChangeMessage.makeNotification)
        try route(.orientationDidChange, UIDevice.OrientationDidChangeMessage(),
                  UIDevice.orientationDidChangeNotification, UIDevice.OrientationDidChangeMessage.makeNotification)
        try route(.proximityStateDidChange, UIDevice.ProximityStateDidChangeMessage(),
                  UIDevice.proximityStateDidChangeNotification, UIDevice.ProximityStateDidChangeMessage.makeNotification)
    }

    @Test func documentRoutes() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("draft.txt")
        let document = UIDocument(fileURL: url)
        try route(.stateChanged, UIDocument.StateChangedMessage(document: document),
                  UIDocument.stateChangedNotification, UIDocument.StateChangedMessage.makeNotification)
    }

    @Test func focusSystemRoutes() throws {
        try route(.didUpdate, UIFocusSystem.DidUpdateMessage(updateContext: UIFocusUpdateContext(), animationCoordinator: nil, focusSystem: _FocusEngine.system),
                  UIFocusSystem.didUpdateNotification, UIFocusSystem.DidUpdateMessage.makeNotification)
        try route(.movementDidFail, UIFocusSystem.MovementDidFailMessage(updateContext: UIFocusUpdateContext(), focusSystem: _FocusEngine.system),
                  UIFocusSystem.movementDidFailNotification, UIFocusSystem.MovementDidFailMessage.makeNotification)
    }

    @Test func pasteboardRoutes() throws {
        try route(.changed, UIPasteboard.ChangedMessage(typesAdded: ["public.png"], typesRemoved: ["public.jpeg"]),
                  UIPasteboard.changedNotification, UIPasteboard.ChangedMessage.makeNotification)
        try route(.removed, UIPasteboard.RemovedMessage(),
                  UIPasteboard.removedNotification, UIPasteboard.RemovedMessage.makeNotification)
    }

    @Test func pointerLockStateRoutes() throws {
        let configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
        let session = UISceneSession(role: .windowApplication, configuration: configuration)
        let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
        try route(.didChange, UIPointerLockState.DidChangeMessage(scene: scene, pointerLockState: UIPointerLockState()),
                  UIPointerLockState.didChangeNotification, UIPointerLockState.DidChangeMessage.makeNotification)
    }

    @Test func responderRoutes() throws {
        try route(.keyboardDidChangeFrame, UIResponder.KeyboardDidChangeFrameMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardDidChangeFrameNotification, UIResponder.KeyboardDidChangeFrameMessage.makeNotification)
        try route(.keyboardDidHide, UIResponder.KeyboardDidHideMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardDidHideNotification, UIResponder.KeyboardDidHideMessage.makeNotification)
        try route(.keyboardDidShow, UIResponder.KeyboardDidShowMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardDidShowNotification, UIResponder.KeyboardDidShowMessage.makeNotification)
        try route(.keyboardWillChangeFrame, UIResponder.KeyboardWillChangeFrameMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardWillChangeFrameNotification, UIResponder.KeyboardWillChangeFrameMessage.makeNotification)
        try route(.keyboardWillHide, UIResponder.KeyboardWillHideMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardWillHideNotification, UIResponder.KeyboardWillHideMessage.makeNotification)
        try route(.keyboardWillShow, UIResponder.KeyboardWillShowMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 120, width: 300, height: 80),
                        animationDuration: 0.5, animationCurve: .linear, isLocal: false, screen: UIScreen.main),
                  UIResponder.keyboardWillShowNotification, UIResponder.KeyboardWillShowMessage.makeNotification)
    }

    @Test func sceneRoutes() throws {
        let configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
        let session = UISceneSession(role: .windowApplication, configuration: configuration)
        let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
        try route(.didActivate, UIScene.DidActivateMessage(scene: scene),
                  UIScene.didActivateNotification, UIScene.DidActivateMessage.makeNotification)
        try route(.didEnterBackground, UIScene.DidEnterBackgroundMessage(scene: scene),
                  UIScene.didEnterBackgroundNotification, UIScene.DidEnterBackgroundMessage.makeNotification)
        try route(.systemProtectionDidChange, UIScene.SystemProtectionDidChangeMessage(scene: scene),
                  UIScene.systemProtectionDidChangeNotification, UIScene.SystemProtectionDidChangeMessage.makeNotification)
        try route(.willConnect, UIScene.WillConnectMessage(scene: scene),
                  UIScene.willConnectNotification, UIScene.WillConnectMessage.makeNotification)
        try route(.willDeactivate, UIScene.WillDeactivateMessage(scene: scene),
                  UIScene.willDeactivateNotification, UIScene.WillDeactivateMessage.makeNotification)
        try route(.willEnterForeground, UIScene.WillEnterForegroundMessage(scene: scene),
                  UIScene.willEnterForegroundNotification, UIScene.WillEnterForegroundMessage.makeNotification)
    }

    @Test func screenRoutes() throws {
        try route(.brightnessDidChange, UIScreen.BrightnessDidChangeMessage(screen: UIScreen.main),
                  UIScreen.brightnessDidChangeNotification, UIScreen.BrightnessDidChangeMessage.makeNotification)
        try route(.capturedDidChange, UIScreen.CapturedDidChangeMessage(screen: UIScreen.main),
                  UIScreen.capturedDidChangeNotification, UIScreen.CapturedDidChangeMessage.makeNotification)
        try route(.modeDidChange, UIScreen.ModeDidChangeMessage(screen: UIScreen.main),
                  UIScreen.modeDidChangeNotification, UIScreen.ModeDidChangeMessage.makeNotification)
        try route(.referenceDisplayModeStatusDidChange, UIScreen.ReferenceDisplayModeStatusDidChangeMessage(screen: UIScreen.main),
                  UIScreen.referenceDisplayModeStatusDidChangeNotification, UIScreen.ReferenceDisplayModeStatusDidChangeMessage.makeNotification)
    }

    @Test func tableViewRoutes() throws {
        try route(.selectionDidChange, UITableView.SelectionDidChangeMessage(tableView: UITableView()),
                  UITableView.selectionDidChangeNotification, UITableView.SelectionDidChangeMessage.makeNotification)
    }

    @Test func textFieldRoutes() throws {
        try route(.textDidBeginEditing, UITextField.TextDidBeginEditingMessage(textField: UITextField()),
                  UITextField.textDidBeginEditingNotification, UITextField.TextDidBeginEditingMessage.makeNotification)
        try route(.textDidChange, UITextField.TextDidChangeMessage(textField: UITextField()),
                  UITextField.textDidChangeNotification, UITextField.TextDidChangeMessage.makeNotification)
        try route(.textDidEndEditing, UITextField.TextDidEndEditingMessage(reason: .committed, textField: UITextField()),
                  UITextField.textDidEndEditingNotification, UITextField.TextDidEndEditingMessage.makeNotification)
    }

    @Test func textInputModeRoutes() throws {
        try route(.currentInputModeDidChange, UITextInputMode.CurrentInputModeDidChangeMessage(),
                  UITextInputMode.currentInputModeDidChangeNotification, UITextInputMode.CurrentInputModeDidChangeMessage.makeNotification)
    }

    @Test func textViewRoutes() throws {
        try route(.textDidBeginEditing, UITextView.TextDidBeginEditingMessage(textView: UITextView()),
                  UITextView.textDidBeginEditingNotification, UITextView.TextDidBeginEditingMessage.makeNotification)
        try route(.textDidChange, UITextView.TextDidChangeMessage(textView: UITextView()),
                  UITextView.textDidChangeNotification, UITextView.TextDidChangeMessage.makeNotification)
        try route(.textDidEndEditing, UITextView.TextDidEndEditingMessage(textView: UITextView()),
                  UITextView.textDidEndEditingNotification, UITextView.TextDidEndEditingMessage.makeNotification)
    }

    @Test func viewControllerRoutes() throws {
        try route(.showDetailTargetDidChange, UIViewController.ShowDetailTargetDidChangeMessage(viewController: UIViewController()),
                  UIViewController.showDetailTargetDidChangeNotification, UIViewController.ShowDetailTargetDidChangeMessage.makeNotification)
    }

    @Test func windowRoutes() throws {
        try route(.didBecomeHidden, UIWindow.DidBecomeHiddenMessage(window: UIWindow()),
                  UIWindow.didBecomeHiddenNotification, UIWindow.DidBecomeHiddenMessage.makeNotification)
        try route(.didBecomeKey, UIWindow.DidBecomeKeyMessage(window: UIWindow()),
                  UIWindow.didBecomeKeyNotification, UIWindow.DidBecomeKeyMessage.makeNotification)
        try route(.didBecomeVisible, UIWindow.DidBecomeVisibleMessage(window: UIWindow()),
                  UIWindow.didBecomeVisibleNotification, UIWindow.DidBecomeVisibleMessage.makeNotification)
        try route(.didResignKey, UIWindow.DidResignKeyMessage(window: UIWindow()),
                  UIWindow.didResignKeyNotification, UIWindow.DidResignKeyMessage.makeNotification)
    }

    @Test func movingADocumentKeepsTheOldLocation() async throws {
        let old = URL(fileURLWithPath: "/previous.txt")
        let document = UIDocument(fileURL: URL(fileURLWithPath: "/current.txt"))
        typealias Move = UIDocument.DidMoveToWritableLocationMessage
        let note = Move.makeNotification(Move(document: document, oldURL: old))
        #expect(note.name == UIDocument.didMoveToWritableLocationNotification)
        #expect(Move.makeMessage(Notification(name: note.name, object: document)) == nil)
        let handler = try #require(_MessageBridge.routes.first { $0.0 == note.name })
        let center = NotificationCenter.default
        let (stream, continuation) = AsyncStream<Move>.makeStream()
        let token = center.addObserver(of: UIDocument.self, for: .didMoveToWritableLocation) { message in
            continuation.yield(message)
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
        }
        defer {
            timeout.cancel()
            continuation.finish()
            center.removeObserver(token)
        }
        handler.1(note)
        var iterator = stream.makeAsyncIterator()
        let message = await iterator.next()
        #expect(message?.document === document && message?.oldURL == old)
    }
}
}
