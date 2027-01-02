import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PreviewCard: Identifiable {
    var id: Int
    var title: String
}

private struct ActivityWindow: View {
    @Environment(\.scenePhase) private var phase

    var body: some View {
        switch phase {
        case .active: Text("Live")
        case .inactive: Text("Paused")
        case .background: Text("Suspended")
        }
    }
}

private struct ActivityWindowApp: App {
    var body: some Scene {
        WindowGroup { ActivityWindow() }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct PresentedContentAnimationPathTests {
        @Test func changingACoverTitleKeepsItsControllerAndChangingIdentityReplacesIt() async throws {
            let selection = State<PreviewCard?>(initialValue: PreviewCard(id: 1, title: "Summary"))
            var dismissals = 0
            func cover() -> some View {
                Text("Cards").fullScreenCover(item: selection.projectedValue, onDismiss: {
                    dismissals += 1
                }) { card in Text(card.title) }
            }

            let host = Hosted(cover())
            await host.finishTransitions()
            let summary = try #require(host.controller.presentedViewController as? UIHostingController<AnyView>)
            #expect(summary.modalPresentationStyle == .fullScreen)
            #expect(ViewInspection.text(in: summary.rootView) == "Summary")
            selection.wrappedValue = PreviewCard(id: 1, title: "Updated")
            host.controller.rootView = cover()
            await host.finishTransitions()
            #expect(host.controller.presentedViewController === summary)
            #expect(ViewInspection.text(in: summary.rootView) == "Updated")
            #expect(dismissals == 0)

            selection.wrappedValue = PreviewCard(id: 2, title: "Details")
            host.controller.rootView = cover()
            await host.finishTransitions()
            await host.finishTransitions()
            let detail = try #require(host.controller.presentedViewController as? UIHostingController<AnyView>)
            #expect(detail !== summary)
            #expect(ViewInspection.text(in: detail.rootView) == "Details")
            #expect(dismissals == 1)
            selection.wrappedValue = nil
            host.controller.rootView = cover()
            await host.settle()
            await host.finishTransitions()
            #expect(host.controller.presentedViewController == nil)
            #expect(dismissals == 2)
        }

        @Test func compactPopoverUsesFormSheetAndDismissalClearsTheSelection() async throws {
            let selection = State<PreviewCard?>(initialValue: PreviewCard(id: 7, title: "Notes"))
            let host = Hosted(Text("Cards").popover(item: selection.projectedValue) { Text($0.title) })
            await host.finishTransitions()
            let popover = try #require(host.controller.presentedViewController as? UIHostingController<AnyView>)
            #expect(popover.modalPresentationStyle == .formSheet)
            #expect(ViewInspection.text(in: popover.rootView) == "Notes")
            popover.dismiss(animated: true)
            await host.finishTransitions()
            #expect(host.controller.presentedViewController == nil)
            #expect(selection.wrappedValue == nil)
        }

        @Test func foregroundAndBackgroundNotificationsUpdateTheWindowEnvironment() async {
            let host = Hosted(AnyView(_AppRootView(app: _AppBox(app: ActivityWindowApp()))))
            let transitions: [(Notification.Name, String)] = [
                (UIApplication.didBecomeActiveNotification, "Live"),
                (UIApplication.willResignActiveNotification, "Paused"),
                (UIApplication.didEnterBackgroundNotification, "Suspended"),
                (UIApplication.willEnterForegroundNotification, "Paused"),
                (UIApplication.didBecomeActiveNotification, "Live")
            ]
            for (event, expected) in transitions {
                NotificationCenter.default.post(name: event, object: nil)
                await host.settle()
                #expect(host.texts == [expected])
            }
            host.controller.rootView = AnyView(Text("Closed"))
            await host.settle()
            #expect(host.texts == ["Closed"])
        }

        @Test func aStillEntranceAndMovingExitKeepMotionOnlyOnRemoval() {
            let transition = AsymmetricTransition(insertion: IdentityTransition.identity,
                                                   removal: OffsetTransition.offset(x: 24, y: 8))
            #expect(type(of: transition).properties.hasMotion)
            let still = AsymmetricTransition(insertion: IdentityTransition.identity, removal: OpacityTransition.opacity)
            #expect(!type(of: still).properties.hasMotion)
            let erased = AnyTransition(transition)
            let size = CGSize(width: 100, height: 48)
            for phase in [TransitionPhase.willAppear, .identity, .didDisappear] {
                let host = Hosted(erased._apply(to: Color.blue, phase: phase), size: size)
                let origin = phase == .didDisappear ? CGPoint(x: 24, y: 8) : .zero
                #expect(host.shapeFrames() == [CGRect(origin: origin, size: size)])
            }
        }

        @Test func horizontalFlicksUseTheOriginalPageUntilAnActualScrollOffsetIsAvailable() {
            let cards = (0..<7).map { CGRect(x: CGFloat($0 * 100), y: 0, width: 100, height: 48) }
            let original = ScrollTarget(rect: cards[2], anchor: nil)
            let context = ScrollTargetBehaviorContext(
                originalTarget: original, velocity: CGVector(dx: 500, dy: 0),
                contentSize: CGSize(width: 700, height: 48), containerSize: cards[0].size,
                axes: .horizontal, environment: EnvironmentValues(), alignmentRects: cards)
            let paging = AnyScrollTargetBehavior(PagingScrollTargetBehavior())
            let aligned = AnyScrollTargetBehavior(ViewAlignedScrollTargetBehavior(limitBehavior: .alwaysByOne))
            for behavior in [paging, aligned] {
                var proposal = ScrollTarget(rect: cards[6], anchor: .center)
                behavior.updateTarget(&proposal, context: context)
                #expect(proposal.rect == cards[3])
                #expect(proposal.anchor == nil)
            }

            let scroll = UIScrollView(frame: cards[0])
            scroll.contentSize = context.contentSize
            scroll.contentOffset = cards[4].origin
            let delegate = _ScrollTargetDelegate()
            delegate.axes = .horizontal
            delegate.behavior = paging
            var end = cards[6].origin
            delegate.scrollViewWillEndDragging(scroll, withVelocity: CGPoint(x: 0.5, y: 0), targetContentOffset: &end)
            #expect(end == cards[5].origin)
            delegate.behavior = aligned
            end = cards[6].origin
            delegate.scrollViewWillEndDragging(scroll, withVelocity: CGPoint(x: 0.5, y: 0), targetContentOffset: &end)
            #expect(end == cards[6].origin)
            delegate.alignmentRects = { cards }
            delegate.scrollViewWillEndDragging(scroll, withVelocity: CGPoint(x: 0.5, y: 0), targetContentOffset: &end)
            #expect(end == cards[5].origin)
        }

        @Test func animationReversesAndRestartsAtExactCycleBoundaries() throws {
            let repeated = Animation.linear(duration: 2).repeatCount(3, autoreverses: true)
            var context = AnimationContext<Double>()
            let samples: [(Double, Double)] = [(0, 0), (1, 12), (2, 0), (3, 12), (4, 0), (5, 12)]
            for (time, expected) in samples {
                let value = repeated.animate(value: 24, time: time, context: &context)
                let actual = try #require(value)
                #expect(abs(actual - expected) < 0.001)
            }
            let end = repeated.animate(value: 24, time: 6, context: &context)
            #expect(end == nil)
            var corner = Edge.Corner.Style.concentric
            #expect(corner.animatableData == .zero)
            corner.animatableData = Edge.Corner.Style.fixed(12).animatableData
            #expect(corner.radius(container: 20, inset: 2) == 18)
            #expect(corner.radius(container: 4, inset: 2) == 12)
        }
    }
}
