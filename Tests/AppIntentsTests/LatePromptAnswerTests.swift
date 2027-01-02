@testable import AppIntents
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension InteractiveIntentJourneyTests {
    @Test func aLateAnswerCannotCommitTextAfterThePromptIsReleased() async throws {
        let previousApp = UIApplication._shared
        let previousPlatform = Platforms.current
        let animated = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        Platforms.current = HeadlessPlatform()
        UIApplication._shared = UIApplication()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 710))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            UIApplication._shared = previousApp
            Platforms.current = previousPlatform
            UIView.setAnimationsEnabled(animated)
        }
        let pending = Task { @MainActor in
            try await IntentParameter<Int>(title: "Stops").requestValue("Number of stops")
        }
        // Waits with a deadline: a fixed number of yields can run out on a busy machine.
        let deadline = ContinuousClock.now + .seconds(10)
        while root.presentedViewController == nil, ContinuousClock.now < deadline { await Task.yield() }
        var alert = root.presentedViewController as? UIAlertController
        weak var displayed = alert
        alert?.textFields?.first?.text = "12"
        let action = try #require(alert?.actions.first(where: { $0.title == "OK" }))
        // Retain just the action, as a pending input event would. Programmatic dismissal
        // does not perform any of the alert's actions.
        root.dismiss(animated: false)
        alert = nil
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(displayed == nil)
        let answer = try #require(action._handler)
        answer(action)
        do {
            _ = try await pending.value
            Issue.record("A dismissed prompt must not supply a value")
        } catch let error as AppIntentError {
            #expect(error.reason == .invalidValue)
            #expect(error.dialog.map { String(localized: $0.full) } == "Number of stops")
        }
    }
}
