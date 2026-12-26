// Notification content extensions on Android: view controllers adopt the protocol, in the class or an
// extension, and nothing calls them.

import Testing
@testable import UIKit
@testable import UserNotifications
import UserNotificationsUI

@MainActor
final class PlainContentController: UIViewController {
    var received = 0
}

extension PlainContentController: UNNotificationContentExtension {
    func didReceive(_ notification: UNNotification) {
        received += 1
    }
}

@MainActor
final class ActionContentController: UIViewController, UNNotificationContentExtension {
    func didReceive(_ notification: UNNotification) {}

    func didReceive(
        _ response: UNNotificationResponse,
        completionHandler completion: @escaping (UNNotificationContentExtensionResponseOption) -> Void
    ) {
        completion(.dismiss)
    }
}

/// A delivered notification and a tap on it, as the center would hand an extension.
private func sampleNotification() -> UNNotification {
    UNNotification(date: Date(), request: UNNotificationRequest(identifier: "sample", content: UNNotificationContent(), trigger: nil))
}

private func sampleResponse() -> UNNotificationResponse {
    UNNotificationResponse(notification: sampleNotification(), actionIdentifier: UNNotificationDefaultActionIdentifier)
}

@Suite(.sharedState) @MainActor struct ContentExtensionTests {
    @Test func defaultsForTheOptionalRequirements() {
        let controller = PlainContentController()
        controller.didReceive(sampleNotification())
        #expect(controller.received == 1)
        #expect(controller.mediaPlayPauseButtonType == .none)
        #expect(controller.mediaPlayPauseButtonFrame == .zero)
        var option: UNNotificationContentExtensionResponseOption?
        controller.didReceive(sampleResponse()) { option = $0 }
        #expect(option == .dismissAndForwardAction)
    }

    @Test func overriddenResponseHandler() {
        let extensionController: any UNNotificationContentExtension = ActionContentController()
        var option: UNNotificationContentExtensionResponseOption?
        extensionController.didReceive(sampleResponse()) { option = $0 }
        #expect(option == .dismiss)
        NSExtensionContext().dismissNotificationContentExtension()
    }
}
