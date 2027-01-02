@testable import AppIntents
import Foundation
@testable import QuartzCore
import Testing
@testable import UIKit
import UIKitPlatform

private enum PickupService: String, AppEnum {
    case counter, curb
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Service"
    static let caseDisplayRepresentations: [PickupService: DisplayRepresentation] = [
        .counter: "Counter", .curb: "Curbside"
    ]
}

extension InteractiveIntentJourneyTests {
    @MainActor @Suite struct TypedParameterPromptTests {
        private func finishTransition() {
            let start = CACurrentMediaTime()
            for frame in 0...60 {
                let time = start + Double(frame) / 60
                CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
                CALayer._advanceAnimations(to: time)
            }
        }

        private func answer<T: Sendable>(_ presenter: UIViewController, title: String, input: String? = nil,
                                          choice: String = "OK", request: @escaping @MainActor () async throws -> T)
            async throws -> T {
            let pending = Task { @MainActor in try await request() }
            // Waits with a deadline: a fixed number of yields can run out on a busy machine.
            let deadline = ContinuousClock.now + .seconds(10)
            while presenter.presentedViewController == nil, ContinuousClock.now < deadline { await Task.yield() }
            let alert = try #require(presenter.presentedViewController as? UIAlertController)
            finishTransition()
            #expect(alert.title == title)
            if let input {
                let field = try #require(alert.textFields?.first)
                field.text = input
            }
            let action = try #require(alert.actions.first { $0.title == choice })
            alert._perform(action)
            finishTransition()
            #expect(presenter.presentedViewController == nil)
            return try await pending.value
        }

        @Test func collectPickupPreferencesUsingParameterTitlesAndDefaultPrompts() async throws {
            let app = UIApplication._shared
            let platform = Platforms.current
            Platforms.current = HeadlessPlatform()
            UIApplication._shared = UIApplication()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 800))
            let root = UIViewController()
            window.rootViewController = root
            window.makeKeyAndVisible()
            defer {
                window.isHidden = true
                UIApplication._shared = app
                Platforms.current = platform
            }

            let customer = try await answer(root, title: "Name", input: "Taylor") {
                try await IntentParameter<String>(title: "Name").requestValue()
            }
            #expect(customer == "Taylor")
            let tip = try await answer(root, title: "Tip", input: " 2.25 ") {
                try await IntentParameter<Double>(title: "Tip").requestValue()
            }
            #expect(tip == 2.25)
            let note = try await answer(root, title: "Note", input: "Side entrance") {
                try await IntentParameter<AttributedString>(title: "Note").requestValue()
            }
            #expect(String(note.characters) == "Side entrance")
            let receipt = try await answer(root, title: "Receipt", input: " https://example.org/42 ") {
                try await IntentParameter<URL>(title: "Receipt").requestValue()
            }
            #expect(receipt.absoluteString == "https://example.org/42")
            let service = try await answer(root, title: "Pickup", choice: "Curbside") {
                try await IntentParameter<PickupService>(title: "Pickup").requestValue()
            }
            #expect(service == .curb)
            let notify = try await answer(root, title: "Notify", choice: "Yes") {
                try await IntentParameter<Bool>(title: "Notify").requestValue()
            }
            #expect(notify)
            let entrance = IntentParameter<String>(title: "Entrance")
            let options = ["North", "South"]
            let selected = try await answer(root, title: "Entrance", choice: "South") {
                try await entrance.requestDisambiguation(among: options)
            }
            #expect(selected == "South")
            #expect(entrance.needsValueError() == entrance.needsDisambiguationError(among: options))
        }
    }
}
