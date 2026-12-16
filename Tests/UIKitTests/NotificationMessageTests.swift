import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// UIKit's typed notification messages: classic posts reach typed observers, and each message converts to and
/// from its notification.
@MainActor @Suite(.serialized) struct NotificationMessageTests {
    init() { _MessageBridge.install() }

    @Test func everyMessageHasARoute() {
        #expect(_MessageBridge.routes.count == 73)
        #expect(Set(_MessageBridge.routes.map(\.0.rawValue)).count == 73)
    }

    @Test func keyboardNotificationsReachTypedObservers() {
        var messages: [UIResponder.KeyboardWillShowMessage] = []
        let token = NotificationCenter.default.addObserver(of: UIScreen.self, for: .keyboardWillShow) { messages.append($0) }
        defer { NotificationCenter.default.removeObserver(token) }
        let pairs = _KeyboardFrames.notifications(from: 0, to: 300, in: CGRect(x: 0, y: 0, width: 400, height: 800))
        for (name, info) in pairs { NotificationCenter.default.post(name: name, object: nil, userInfo: info) }
        #expect(messages.count == 1)
        #expect(messages.first?.endFrame == CGRect(x: 0, y: 500, width: 400, height: 300))
        #expect(messages.first?.beginFrame == CGRect(x: 0, y: 800, width: 400, height: 300))
        #expect(messages.first?.animationDuration == 0.25)
        #expect(messages.first?.isLocal == true)
        #expect(messages.first?.screen === UIScreen.main)
        // And back.
        if let message = messages.first {
            let note = UIResponder.KeyboardWillShowMessage.makeNotification(message)
            #expect(note.name == UIResponder.keyboardWillShowNotification)
            #expect((note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue == message.endFrame)
        }
    }

    @Test func objectMessagesCarryTheirSubject() {
        let field = UITextField(), other = UITextField()
        var changes: [UITextField] = []
        let token = NotificationCenter.default.addObserver(of: field, for: .textDidChange) { (message: UITextField.TextDidChangeMessage) in
            changes.append(message.textField)
        }
        defer { NotificationCenter.default.removeObserver(token) }
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: field)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: other)
        #expect(changes.count == 1)
        #expect(changes.first === field)

        var ended: [UITextField.TextDidEndEditingMessage] = []
        let endToken = NotificationCenter.default.addObserver(of: UITextField.self, for: .textDidEndEditing) { ended.append($0) }
        defer { NotificationCenter.default.removeObserver(endToken) }
        NotificationCenter.default.post(name: UITextField.textDidEndEditingNotification, object: field,
                                        userInfo: [UITextField.didEndEditingReasonUserInfoKey: UITextField.DidEndEditingReason.committed.rawValue])
        #expect(ended.first?.reason == .committed)
        #expect(ended.first?.textField === field)
    }

    @Test func accessibilityStatusMessages() {
        var count = 0
        let token = NotificationCenter.default.addObserver(of: UIAccessibility.self, for: .voiceOverStatusDidChange) { (_: UIAccessibility.VoiceOverStatusDidChangeMessage) in
            count += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }
        NotificationCenter.default.post(name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
        #expect(count == 1)
        #expect(UIAccessibility.VoiceOverStatusDidChangeMessage.name == UIAccessibility.voiceOverStatusDidChangeNotification)
        #expect(UIAccessibility.VoiceOverStatusDidChangeMessage.makeMessage(Notification(name: UIAccessibility.voiceOverStatusDidChangeNotification)) != nil)

        let element = UIView()
        var focused: [AnyObject?] = []
        let focusToken = NotificationCenter.default.addObserver(of: UIAccessibility.self, for: .elementFocused) { focused.append($0.element) }
        defer { NotificationCenter.default.removeObserver(focusToken) }
        NotificationCenter.default.post(name: UIAccessibility.elementFocusedNotification, object: nil,
                                        userInfo: [UIAccessibility.focusedElementUserInfoKey: element])
        #expect(focused.count == 1)
        #expect(focused.first.flatMap { $0 } === element)
    }

    @Test func messagesConvertBothWays() {
        let screen = UIScreen.main
        let size = UIContentSizeCategory.DidChangeMessage(contentSize: UIContentSizeCategory.extraLarge.rawValue, screen: screen)
        let note = UIContentSizeCategory.DidChangeMessage.makeNotification(size)
        #expect(note.name == UIContentSizeCategory.didChangeNotification)
        #expect(UIContentSizeCategory.DidChangeMessage.makeMessage(note)?.contentSize == UIContentSizeCategory.extraLarge.rawValue)

        let pasteboard = UIPasteboard.ChangedMessage(typesAdded: ["public.utf8-plain-text"], typesRemoved: [])
        #expect(UIPasteboard.ChangedMessage.makeMessage(UIPasteboard.ChangedMessage.makeNotification(pasteboard))?.typesAdded == ["public.utf8-plain-text"])

        let window = UIWindow()
        #expect(UIWindow.DidBecomeKeyMessage.makeMessage(UIWindow.DidBecomeKeyMessage.makeNotification(UIWindow.DidBecomeKeyMessage(window: window)))?.window === window)
        // A notification without the object a message needs makes no message.
        #expect(UIWindow.DidBecomeKeyMessage.makeMessage(Notification(name: UIWindow.didBecomeKeyNotification)) == nil)

        let announcement = UIAccessibility.AnnouncementDidFinishMessage(announcement: "Saved", wasSuccessful: true)
        let back = UIAccessibility.AnnouncementDidFinishMessage.makeMessage(UIAccessibility.AnnouncementDidFinishMessage.makeNotification(announcement))
        #expect(back?.announcement == "Saved" && back?.wasSuccessful == true)

        let system = _FocusEngine.system
        let context = UIFocusUpdateContext()
        let focus = UIFocusSystem.DidUpdateMessage(updateContext: context, animationCoordinator: nil, focusSystem: system)
        #expect(UIFocusSystem.DidUpdateMessage.makeMessage(UIFocusSystem.DidUpdateMessage.makeNotification(focus))?.updateContext === context)
    }

    @Test func applicationMessagesFollowLifecycleNotifications() {
        var active = 0
        let token = NotificationCenter.default.addObserver(of: UIApplication.self, for: .didBecomeActive) { (_: UIApplication.DidBecomeActiveMessage) in
            active += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(active == 1)
    }

    @Test func typedPostsReachTypedObserversOnly() {
        var typed = 0, classic = 0
        let token = NotificationCenter.default.addObserver(of: UIDevice.self, for: .orientationDidChange) { (_: UIDevice.OrientationDidChangeMessage) in
            typed += 1
        }
        let classicToken = NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: nil) { _ in
            classic += 1
        }
        defer {
            NotificationCenter.default.removeObserver(token)
            NotificationCenter.default.removeObserver(classicToken)
        }
        NotificationCenter.default.post(UIDevice.OrientationDidChangeMessage(), subject: UIDevice.current)
        #expect(typed == 1)
        #expect(classic == 0)
    }
}
}
