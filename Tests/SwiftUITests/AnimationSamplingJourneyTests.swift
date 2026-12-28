import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private enum SampleCount: AnimationStateKey {
    static let defaultValue = 0
}

private struct StepAnimation: CustomAnimation {
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        context.state[SampleCount.self] += 1
        guard time < 1 else { return nil }
        return value.scaled(by: time < 0.5 ? 0.25 : 0.75)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct AnimationSamplingJourneyTests {
    @Test func aCustomCurvePreservesItsStateAndReachesTheMountedShape() throws {
        let animation = Animation(StepAnimation())
        var context = AnimationContext<Double>()
        #expect(context.state[SampleCount.self] == 0)
        let start = animation.animate(value: 80.0, time: 0.1, context: &context)
        let end = animation.animate(value: 80.0, time: 0.8, context: &context)
        let finished = animation.animate(value: 80.0, time: 1.1, context: &context)
        #expect(context.state[SampleCount.self] == 3)
        #expect(finished == nil)
        #expect(animation.velocity(value: 80.0, time: 0.2, context: context) == nil)
        let merge = animation.shouldMerge(previous: .linear, value: 80.0, time: 0.2, context: &context)
        #expect(!merge)
        let other = context.withState(AnimationState<Float>())
        #expect(other.state[SampleCount.self] == 0)
        #expect(other.environment.isEnabled == context.environment.isEnabled)
        #expect(Set([animation, Animation(StepAnimation()), Animation.linear]).count == 2)
        #expect(animation.customMirror.children.first?.label == "base")
        let first = try #require(start)
        let second = try #require(end)
        let hosted = Hosted(VStack {
            Color.red.frame(width: CGFloat(first), height: 10)
            Color.blue.frame(width: CGFloat(second), height: 10)
        })
        #expect(hosted.shapeFrames().map(\.width) == [20, 60])
    }

    @Test func speedDelayRepeatAndLogicalCompletionUseTheSameClock() throws {
        let curve = Animation.linear(duration: 2)
        var context = AnimationContext<Double>()
        func check(_ animation: Animation, at t: Double, equals expected: Double) throws {
            let sample = animation.animate(value: 100.0, time: t, context: &context)
            let value = try #require(sample)
            #expect(abs(value - expected) < 0.01)
        }
        let delayed = curve.speed(2).delay(1)
        try check(delayed, at: 0.5, equals: 0)
        try check(delayed, at: 1.5, equals: 50)
        try check(curve.speed(0), at: 5, equals: 0)
        let repeated = curve.repeatCount(2)
        try check(repeated, at: 0.5, equals: 25)
        try check(repeated, at: 2.5, equals: 75)
        let finished = repeated.animate(value: 100.0, time: 4, context: &context)
        #expect(finished == nil)
        try check(curve.repeatForever(autoreverses: false), at: 20.5, equals: 25)
        #expect(repeated.duration == 4)
        let early = curve.logicallyComplete(after: 1)
        try check(early, at: 0.5, equals: 25)
        #expect(!context.isLogicallyComplete)
        try check(early, at: 1.5, equals: 75)
        #expect(context.isLogicallyComplete)
        let velocity = try #require(curve.velocity(value: 100.0, time: 1, context: context))
        #expect(abs(velocity - 50) < 0.01)
    }

    @Test func interpolatingSpringsRetainTheirVelocityAndCanTakeOverAnAnimation() throws {
        let animations: [Animation] = [
            .smooth, .snappy, .bouncy, .interactiveSpring, .spring(.bouncy),
            .interactiveSpring(duration: 0.4, extraBounce: 0.1),
            .interpolatingSpring, .interpolatingSpring(.smooth, initialVelocity: 1),
            .interpolatingSpring(stiffness: 150, damping: 20),
            .interpolatingSpring(duration: 0.5, bounce: 0.2, initialVelocity: 1)
        ]
        for animation in animations {
            var context = AnimationContext<Double>()
            let value = animation.animate(value: 50.0, time: 0.02, context: &context)
            let velocity = animation.velocity(value: 50.0, time: 0.02, context: context)
            #expect(try #require(value) > 0)
            #expect(try #require(velocity) > 0)
            let merge = animation.shouldMerge(previous: .linear, value: 50.0, time: 0.02, context: &context)
            #expect(merge)
        }
        let spring = Spring.bouncy(duration: 1, extraBounce: 0.1)
        let force = spring.force(fromValue: Angle.zero, toValue: Angle.radians(3), position: Angle.radians(1), velocity: Angle.zero)
        #expect(force.radians == spring.force(target: 3.0, position: 1.0, velocity: 0.0))
        #expect(spring.settlingDuration(fromValue: Angle.zero, toValue: Angle.radians(2),
                                        initialVelocity: Angle.zero, epsilon: 0.001) > 0)
    }

    @Test func vectorInterpolationDrivesLayoutDimensions() throws {
        typealias Dimensions = AnimatableValues<Double, CGFloat>
        var dimensions = Dimensions.zero
        let target = Dimensions(60, 80)
        dimensions += target
        dimensions -= Dimensions(20, 20)
        dimensions.interpolate(towards: target, amount: 0.5)
        #expect(dimensions == Dimensions(50, 70))
        #expect(dimensions.magnitudeSquared == 7400)
        let (width, height): (Double, CGFloat) = dimensions.value
        let hosted = Hosted(Color.green.frame(width: CGFloat(width), height: height))
        #expect(hosted.shapeFrames().first?.size == CGSize(width: 50, height: 70))
    }

    @Test func keyframeBranchAndLoopBuildersSampleTheChosenPath() {
        for forward in [true, false] {
            let timeline = KeyframeTimeline(initialValue: 0.0) {
                KeyframeTrack {
                    for target in [10.0, 20.0] {
                        LinearKeyframe(target, duration: 1)
                    }
                    if forward {
                        LinearKeyframe(40.0, duration: 1)
                    } else {
                        LinearKeyframe(0.0, duration: 1)
                    }
                }
            }
            #expect(timeline.duration == 3)
            #expect(abs(timeline.value(time: 1.5) - 15) < 0.01)
            let width = timeline.value(time: 2.5)
            let hosted = Hosted(Color.blue.frame(width: CGFloat(width), height: 10))
            #expect(hosted.shapeFrames().first?.width == (forward ? 30 : 10))
        }
    }
}
}
