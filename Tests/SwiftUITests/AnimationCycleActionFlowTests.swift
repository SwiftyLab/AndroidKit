import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct AnimationCycleActionFlowTests {
        @Test func aLoopReturnsToItsInitialPhaseAndStopsWhenRemoved() async {
            var transitions: [String] = []
            let loop = PhaseAnimator(["Idle", "Busy"]) { phase in
                Text(phase)
            } animation: { next in
                transitions.append(next)
                return nil
            }
            let host = Hosted(AnyView(loop))
            await host.settle(until: { transitions.count >= 3 })
            #expect(Array(transitions.prefix(3)) == ["Busy", "Idle", "Busy"])
            host.controller.rootView = AnyView(Text("Finished"))
            await host.settle()
            #expect(host.texts == ["Finished"])
            let stoppedAt = transitions.count
            await host.finishTransitions()
            #expect(transitions.count == stoppedAt)
        }

        @Test func defaultPhaseAnimationsSupportBothRepeatingAndTriggeredContent() async {
            let repeating = PhaseAnimator(["On", "Off"]) { Text($0) }
            let automatic = Hosted(AnyView(repeating))
            await automatic.settle(until: { automatic.texts == ["Off"] })
            #expect(automatic.texts == ["Off"])
            automatic.controller.rootView = AnyView(EmptyView())
            await automatic.settle()
            func panel(_ trigger: Int) -> some View {
                PhaseAnimator(["Waiting", "Sent"], trigger: trigger) { Text($0) }
            }
            let host = Hosted(panel(0))
            await host.settle()
            #expect(host.texts == ["Waiting"])
            host.controller.rootView = panel(1)
            await host.settle(until: { host.texts == ["Sent"] })
            #expect(host.texts == ["Sent"])
            await host.settle(until: { host.texts == ["Waiting"] })
            #expect(host.texts == ["Waiting"])
        }

        @Test func typeErasedKeyframesHoldPositionAcrossAnIncompatibleTarget() throws {
            let timeline = KeyframeTimeline<Any>(initialValue: 5.0) {
                KeyframeTrack {
                    LinearKeyframe<Any>("paused", duration: 1)
                    LinearKeyframe<Any>(15.0, duration: 1)
                }
            }
            #expect(timeline.duration == 2)
            #expect(timeline.value(time: 0.5) as? Double == 5.0)
            let midpoint = try #require(timeline.value(time: 1.5) as? Double)
            #expect(abs(midpoint - 10) < 0.001)
            #expect(timeline.value(time: 2) as? Double == 15.0)
            let template = "Ready"
            #expect(_KeyframeMath.value(4.0, like: template) == template)
        }
    }
}
