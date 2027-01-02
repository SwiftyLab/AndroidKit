import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct SelectionFeedbackPanel: View {
    let selection: Int
    let report: (String) -> Void
    var body: some View {
        Text("Result \(selection)")
            .sensoryFeedback(trigger: selection) {
                report("selection")
                return .selection
            }
            .sensoryFeedback(trigger: selection) { before, after in
                report("\(before) to \(after)")
                return after < before ? .warning : nil
            }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct PointerAndAccessibilityActionTests {
        @Test func pointerEntryMovementAndExitUseTheTargetsCoordinateSpace() throws {
            var hovered: [Bool] = []
            var points: [CGPoint] = []
            var exits = 0
            let host = Hosted(Text("See details").padding(20)
                .onHover { hovered.append($0) }
                .onContinuousHover(coordinateSpace: CoordinateSpace.local) { phase in
                    switch phase {
                    case .active(let point): points.append(point)
                    case .ended: exits += 1
                    }
                })
            let router = _HoverRouter.shared
            router._reset()
            defer { router._reset() }
            let label = try #require(host.frame(of: "See details"))
            let x = Float(label.midX), y = Float(label.midY)
            router.handle(PlatformHover(phase: .entered, x: x, y: y, timestamp: 1), windows: [host.window], scale: 1)
            router.handle(PlatformHover(phase: .moved, x: x + 5, y: y, timestamp: 2), windows: [host.window], scale: 1)
            router.handle(PlatformHover(phase: .exited, x: x + 5, y: y, timestamp: 3), windows: [host.window], scale: 1)
            #expect(hovered == [true, false])
            try #require(points.count == 2)
            #expect(abs(points[1].x - points[0].x - 5) < 0.01)
            #expect(points[1].y == points[0].y)
            #expect(exits == 1)
        }

        @Test func accessibilityActivationUsesTheCustomActionOrTheUnderlyingButton() throws {
            var events: [String] = []
            let host = Hosted(VStack {
                Button("Checkout") { events.append("checkout") }
                    .accessibilityLabel(Text("Continue"))
                Button("Cancel") { events.append("ignored") }
                    .accessibilityLabel(Text("Review"))
                    .accessibilityAction { events.append("review") }
                    .accessibilityAction(action: { events.append("extra") }) { Image(systemName: "plus") }
            })
            let wrappers = host.all(_AccessibilityView.self)
            let checkout = try #require(wrappers.first { $0.accessibilityLabel == "Continue" })
            let review = try #require(wrappers.first { $0.accessibilityLabel == "Review" })
            let activateCheckout = try #require(checkout.accessibilityActivateBlock)
            let activateReview = try #require(review.accessibilityActivateBlock)
            #expect(activateCheckout())
            #expect(activateReview())
            #expect(events == ["checkout", "review"])
            #expect(review.accessibilityCustomActions?.first?.name == "")
        }

        @Test func changingSelectionOnlyRequestsFeedbackWhenTheValueChanges() async {
            var changes: [String] = []
            func panel(_ selection: Int) -> SelectionFeedbackPanel {
                SelectionFeedbackPanel(selection: selection) { changes.append($0) }
            }
            let host = Hosted(panel(3))
            await host.settle()
            #expect(changes.isEmpty)
            host.controller.rootView = panel(1)
            await host.settle()
            #expect(changes.sorted() == ["3 to 1", "selection"])
            host.controller.rootView = panel(1)
            await host.settle()
            #expect(changes.count == 2)
            host.controller.rootView = panel(2)
            await host.settle()
            #expect(changes.sorted() == ["1 to 2", "3 to 1", "selection", "selection"])
            #expect(host.texts == ["Result 2"])
        }
    }
}
