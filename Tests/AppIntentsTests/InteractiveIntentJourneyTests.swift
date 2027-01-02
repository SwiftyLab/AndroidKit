@testable import AppIntents
import Foundation
@testable import QuartzCore
import Testing
@testable import UIKit
import UIKitPlatform

private struct ApproveDelivery: AppIntent, UndoableIntent {
    static let title: LocalizedStringResource = "Approve delivery"
    func perform() async throws -> some IntentResult { .result() }
}

@MainActor @Suite(.serialized, .sharedState) struct InteractiveIntentJourneyTests {
    private func withWindow(_ operation: (UIViewController) async throws -> Void) async throws {
        let previousApp = UIApplication._shared
        let previousPlatform = Platforms.current
        Platforms.current = HeadlessPlatform()
        UIApplication._shared = UIApplication()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 800))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            UIApplication._shared = previousApp
            Platforms.current = previousPlatform
        }
        try await operation(root)
    }

    private func animate() {
        let start = CACurrentMediaTime()
        for frame in 0...60 {
            let time = start + Double(frame) / 60
            CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: time)
        }
    }

    private func respond<T: Sendable>(_ root: UIViewController, title: String, button: String,
                                      style: UIAlertAction.Style = .default, entry: String? = nil,
                                      operation: @escaping @MainActor () async throws -> T) async throws -> T {
        let task = Task { @MainActor in try await operation() }
        // Waits for the alert with a deadline: a fixed number of yields can run out on a busy machine before
        // the operation's task presents it.
        let clock = ContinuousClock(), deadline = clock.now + .seconds(10)
        while root.presentedViewController == nil, clock.now < deadline { await Task.yield() }
        let alert = try #require(root.presentedViewController as? UIAlertController)
        animate()
        #expect(alert.title == title)
        if let entry {
            let input = try #require(alert.textFields?.first)
            input.text = entry
        }
        let choice = try #require(alert.actions.first { $0.title == button })
        #expect(choice.style == style)
        alert._perform(choice)
        animate()
        let value = try await task.value
        #expect(root.presentedViewController == nil)
        return value
    }

    @Test func requestParameterThenConfirmOrChooseAnAlternative() async throws {
        try await withWindow { root in
            let parameter = IntentParameter<Int>(title: "Boxes", inclusiveRange: (1, 8))
            let context = parameter._context
            let count = try await respond(root, title: "Quantity", button: "OK", entry: "4") {
                try await context.requestValue("Quantity")
            }
            #expect(count == 4)
            let alternative = try await respond(root, title: "Choose", button: "6") {
                try await context.requestDisambiguation(among: [count, 6], dialog: "Choose")
            }
            #expect(alternative == 6)
            let confirmed = try await respond(root, title: "Ready?", button: "Yes") {
                try await context.requestConfirmation(for: alternative, dialog: "Ready?")
            }
            #expect(confirmed)
            if confirmed { parameter.wrappedValue = alternative }
            #expect(parameter.valueState == .set(6))
            #expect(parameter.needsValueError("Missing") == context.needsValueError("Missing"))
            let issue = parameter.needsDisambiguationError(among: [4, 6], dialog: "Choose")
            #expect(issue == context.needsDisambiguationError(among: [4, 6], dialog: "Choose"))
            #expect(issue.localizedDescription == "Choose")
        }
    }

    @Test func choicesKeepTheirStyleAndReturnAnExplicitCancellation() async throws {
        try await withWindow { root in
            let action = ApproveDelivery()
            #expect(action.undoManager === root.undoManager)
            let options: [IntentChoiceOption] = [.init(title: "Wait"), .init(title: "Remove", style: .destructive), .cancel]
            let remove = try await respond(root, title: "Action", button: "Remove", style: .destructive) {
                try await action.requestChoice(between: options, dialog: "Action")
            }
            #expect(remove == options[1] && remove != IntentChoiceOption(title: "Remove"))
            let cancel = try await respond(root, title: "Action", button: "Cancel", style: .cancel) {
                try await action.requestChoice(between: options, dialog: "Action")
            }
            #expect(cancel == .cancel)
            let wait = try await respond(root, title: "Action", button: "Wait") {
                try await action.requestChoice(between: [options[0]], dialog: "Action")
            }
            #expect(wait == options[0])
        }
    }

    @Test func confirmationOverloadsRespectTheDialogAndButtonTitle() async throws {
        try await withWindow { root in
            let intent = ApproveDelivery()
            let result: IntentResultContainer<Never, Never, Never, IntentDialog> = .result(dialog: "Ready?")
            try await respond(root, title: "Approve delivery", button: "Continue") {
                try await intent.requestConfirmation()
            }
            try await respond(root, title: "Ready?", button: "Check In") {
                try await intent.requestConfirmation(result: result, confirmationActionName: .checkIn)
            }
            try await respond(root, title: "Ready?", button: "Send") {
                try await intent.requestConfirmation(output: result, confirmationActionName: .send)
            }
            let remove = ConfirmationActionName.custom(acceptLabel: "Discard", acceptAlternatives: [],
                                                       denyLabel: "Keep", denyAlternatives: [], destructive: true)
            try await respond(root, title: "Remove?", button: "Discard", style: .destructive) {
                try await intent.requestConfirmation(actionName: remove, dialog: "Remove?", snippetIntent: EmptySnippetIntent())
            }
        }
    }

    @Test func standardConfirmationLabelsSplitOnlyWordBoundaries() {
        let actions: [ConfirmationActionName] = [
            .add, .addData, .book, .buy, .call, .checkIn, .continue, .create, .do, .download, .filter, .find,
            .get, .go, .log, .open, .order, .pay, .play, .playSound, .post, .request, .run, .search, .send, .set,
            .share, .start, .startNavigation, .toggle, .turnOff, .turnOn, .view
        ]
        #expect(actions.map(\.label) == [
            "Add", "Add Data", "Book", "Buy", "Call", "Check In", "Continue", "Create", "Do", "Download", "Filter", "Find",
            "Get", "Go", "Log", "Open", "Order", "Pay", "Play", "Play Sound", "Post", "Request", "Run", "Search", "Send", "Set",
            "Share", "Start", "Start Navigation", "Toggle", "Turn Off", "Turn On", "View"
        ])
        #expect(actions.allSatisfy { !$0.isDestructive && $0.denyLabel == nil })
    }
}
