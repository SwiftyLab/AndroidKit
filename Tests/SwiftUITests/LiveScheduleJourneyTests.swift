import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct LiveScheduleJourneyTests {
    @Test func schedulesStartAtRequestedInstantAndAdvanceAcrossMinuteBoundary() {
        let start = Date(timeIntervalSinceReferenceDate: 119)
        let minutes: EveryMinuteTimelineSchedule = .everyMinute
        let dates = Array(minutes.entries(from: start, mode: .normal).prefix(3))
        #expect(dates.map(\.timeIntervalSinceReferenceDate) == [119, 120, 180])
        let explicit: ExplicitTimelineSchedule<[Date]> = .explicit(dates)
        #expect(explicit._nextDate(after: start) == dates[1])
        let animation: AnimationTimelineSchedule = .animation
        let frames = Array(animation.entries(from: start, mode: .lowFrequency).prefix(3))
        #expect(frames.map(\.timeIntervalSinceReferenceDate) == [119, 120, 121])
        var refreshes = 0
        let context = TimelineViewDefaultContext(date: start, cadence: .minutes) { refreshes += 1 }
        context.invalidateTimelineContent()
        #expect(refreshes == 1)
    }

    @Test func conditionAndLoopKeyframesReachTheRequestedEndpoints() {
        for smooth in [true, false] {
            let timeline = KeyframeTimeline(initialValue: 0.0) {
                MoveKeyframe(2.0).body
                if smooth {
                    CubicKeyframe(4.0, duration: 1).body
                } else {
                    LinearKeyframe(6.0, duration: 1).body
                }
                for value in [8.0, 10.0] { LinearKeyframe(value, duration: 1) }
                SpringKeyframe(12.0, duration: 1).body
            }
            #expect(timeline.duration == 4)
            #expect(timeline.value(time: 1) == (smooth ? 4 : 6))
            #expect(timeline.value(time: 2.5) == 9)
            // The last spring inherits the preceding linear segment's velocity and settles asymptotically.
            let endpoint = Spring().value(fromValue: 10.0, toValue: 12.0, initialVelocity: 2.0, time: 1)
            #expect(abs(timeline.value(time: 5) - endpoint) < 1e-8)
            #expect(abs(endpoint - 12) < 0.001)
        }
        typealias Branch = KeyframeTrackContentBuilder<Double>.Conditional<Double, LinearKeyframe<Double>, MoveKeyframe<Double>>
        let branch: Branch = KeyframesBuilder<Double>.buildEither(second: MoveKeyframe(3.0))
        let single = KeyframeTimeline(initialValue: 0.0) { branch.body }
        #expect(single.value(time: 0) == 3)
        let empty = KeyframeTrackContentBuilder<Double>.buildBlock()
        #expect(empty._keyframeSegments().isEmpty)
        let stationary = KeyframeTimeline(initialValue: 8.0) { KeyframesBuilder<Double>.buildBlock() }
        #expect(stationary.duration == 0 && stationary.value(time: 2) == 8)
    }

    @Test func pausedKeyframesAndPhasesMountTheirInitialValues() async {
        let hosted = Hosted(VStack {
            Color.purple.geometryGroup().keyframeAnimator(initialValue: 24.0, repeating: false) { content, size in
                content.frame(width: CGFloat(size), height: 20)
            } keyframes: { value in
                LinearKeyframe(value + 20, duration: 0.5)
            }
            PhaseAnimator(["Still", "Changing"], trigger: 0) { value in Text(value) }
        })
        await hosted.settle()
        #expect(hosted.shapeFrames().first?.width == 24)
        #expect(hosted.texts.contains("Still"))
        #expect(!hosted.texts.contains("Changing"))
    }

    @Test func timingCurvesAndSpringConfigurationsMapToAnimationSamples() throws {
        func halfway(_ animation: Animation) throws -> Double {
            var context = AnimationContext<Double>()
            let sample = animation.animate(value: 100.0, time: 0.5, context: &context)
            return try #require(sample)
        }
        let slow = try halfway(.easeIn(duration: 1))
        let quick = try halfway(.easeOut(duration: 1))
        let straight = try halfway(.timingCurve(0, 0, 1, 1, duration: 1))
        #expect(slow < straight && straight < quick)
        #expect(abs(straight - 50) < 0.001)
        let spring = Spring(response: 0.8, dampingRatio: 0.75)
        #expect(abs(spring.duration - 0.8) < 0.001)
        let response = Animation.spring(response: 0.8, dampingFraction: 0.75)
        let bounce = Animation.spring(duration: 0.8, bounce: 0.25)
        let first = try halfway(response)
        let second = try halfway(bounce)
        #expect(abs(first - second) < 0.001)
        var box = CGRect(x: 6, y: 8, width: 40, height: 30)
        box.animatableData.scale(by: straight / 100)
        #expect(abs(box.origin.x - 3) < 0.001 && abs(box.origin.y - 4) < 0.001)
        #expect(abs(box.width - 20) < 0.001 && abs(box.height - 15) < 0.001)
    }

    @Test func animationCompletionRunsAfterTheCounterChange() async {
        let animation = Animation.easeOut(duration: 0.5)
        let transaction = Transaction(animation: animation)
        #expect(transaction.animation == animation)
        let hosted = Hosted(Text("9").contentTransition(.numericText(countsDown: true))
            .animation(animation).transaction { $0.disablesAnimations = true })
        let result: Int = await withCheckedContinuation { continuation in
            var count = 9
            withAnimation(animation, completionCriteria: .logicallyComplete) {
                count -= 1
            } completion: {
                continuation.resume(returning: count)
            }
        }
        let next = Hosted(Text("\(result)").contentTransition(.numericText(value: Double(result))))
        #expect(hosted.texts.contains("9") && next.texts.contains("8"))
    }
}
}
