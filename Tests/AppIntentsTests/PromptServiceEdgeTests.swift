@testable import AppIntents
import Foundation
@testable import QuartzCore
import Testing
@testable import UIKit
import UIKitPlatform

private struct CountChairs: AppIntent {
    static let title: LocalizedStringResource = "Count chairs"
    func perform() async throws -> some IntentResult { .result() }
}

extension InteractiveIntentJourneyTests {
    @MainActor @Suite struct PromptServiceEdgeTests {
        @Test func aParameterlessPredictionDefersBuildingItsDisplayTitle() throws {
            var calls = 0
            let prediction = IntentPrediction<CountChairs, ()>(displayRepresentation: {
                calls += 1
                return DisplayRepresentation(title: CountChairs.title)
            })
            #expect(calls == 0)
            let display = try #require(prediction.displayRepresentation())
            #expect(calls == 1 && String(localized: display.title) == "Count chairs")
        }

        private func finishTransition() {
            let start = CACurrentMediaTime()
            for frame in 0...60 {
                let time = start + Double(frame) / 60
                CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
                CALayer._advanceAnimations(to: time)
            }
        }

        @Test func malformedCountsAreRejectedWhenPromptingInAVisibleNonKeyWindow() async throws {
            let previousApp = UIApplication._shared
            let previousPlatform = Platforms.current
            Platforms.current = HeadlessPlatform()
            UIApplication._shared = UIApplication()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 710))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer {
                window.isHidden = true
                UIApplication._shared = previousApp
                Platforms.current = previousPlatform
            }
            #expect(_IntentPrompt.presenter() === root)
            for input in ["", "two", "3"] {
                let pending = Task { @MainActor in try await IntentParameter<Int>(title: "Chairs").requestValue() }
                // Waits with a deadline: a fixed number of yields can run out on a busy machine.
                let deadline = ContinuousClock.now + .seconds(10)
                while root.presentedViewController == nil, ContinuousClock.now < deadline { await Task.yield() }
                let alert = try #require(root.presentedViewController as? UIAlertController)
                finishTransition()
                let field = try #require(alert.textFields?.first)
                #expect(field.keyboardType == .decimalPad)
                field.text = input
                let confirm = try #require(alert.actions.first { $0.title == "OK" })
                alert._perform(confirm)
                finishTransition()
                do {
                    let value = try await pending.value
                    #expect(input == "3" && value == 3)
                } catch let error as AppIntentError {
                    #expect(input != "3" && error.reason == .invalidValue)
                }
            }
        }
    }
}
