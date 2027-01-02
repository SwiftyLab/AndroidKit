import Foundation
import UIKit

/// Notifications for assistive technologies, which go to Android's TalkBack through UIKit's
/// `UIAccessibility.post(notification:argument:)`. `post()` may be called on any thread: off the main thread
/// the notification is posted on the main queue.
public enum AccessibilityNotification {
    /// Has the screen reader speak a message.
    public struct Announcement: Sendable {
        let text: String

        public init(_ announcement: String) { text = announcement }
        public init(_ attributedAnnouncement: AttributedString) { text = String(attributedAnnouncement.characters) }
        public init(_ announcement: NSAttributedString) { text = announcement.string }

        public func post() { AccessibilityNotification.send(.announcement, text) }
    }

    /// The screen changed a lot: the screen reader moves to the element given, or to the first element.
    public struct ScreenChanged: Sendable {
        let element: UncheckedElement?

        public init(_ element: Any? = nil) { self.element = element.map(UncheckedElement.init) }

        public func post() { AccessibilityNotification.send(.screenChanged, element?.value) }
    }

    /// Some elements changed: the screen reader moves to the element given, if any.
    public struct LayoutChanged: Sendable {
        let element: UncheckedElement?

        public init(_ element: Any? = nil) { self.element = element.map(UncheckedElement.init) }

        public func post() { AccessibilityNotification.send(.layoutChanged, element?.value) }
    }

    /// A scroll view scrolled: the screen reader speaks the message (e.g. "Page 2 of 5").
    public struct PageScrolled: Sendable {
        let text: String

        public init(_ message: String) { text = message }
        public init(_ attributedMessage: AttributedString) { text = String(attributedMessage.characters) }
        public init(_ announcement: NSAttributedString) { text = announcement.string }

        public func post() { AccessibilityNotification.send(.pageScrolled, text) }
    }

    /// An element passed between threads to be posted on the main thread.
    struct UncheckedElement: @unchecked Sendable {
        let value: Any
    }

    /// Where notifications go; tests replace it.
    nonisolated(unsafe) static var poster: @MainActor (UIAccessibility.Notification, Any?) -> Void = { notification, argument in
        UIAccessibility.post(notification: notification, argument: argument)
    }

    static func send(_ notification: UIAccessibility.Notification, _ argument: Any?) {
        let element = argument.map(UncheckedElement.init)
        if Thread.isMainThread {
            MainActor.assumeIsolated { poster(notification, element?.value) }
        } else {
            DispatchQueue.main.async { poster(notification, element?.value) }
        }
    }
}
