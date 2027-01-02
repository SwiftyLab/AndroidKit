// lint-allow: internals: keyframe sampling between frames; rewrite through presentation() when the test clock can reach those times.
import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing

extension SharedStateTests {
    @MainActor @Suite struct LayerScheduleAnimationPathTests {
        private func pausedTile() -> CALayer {
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: 24, height: 12)
            layer.position = CGPoint(x: 20, y: 14)
            layer.speed = 0
            layer.timeOffset = 1
            return layer
        }

        @Test func cumulativeRelativeChangesBeginEachCycleAtThePreviousEndpoint() throws {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let layer = pausedTile()
            let step = CABasicAnimation(keyPath: "position.x")
            step.byValue = 8.0
            step.beginTime = 1
            step.duration = 2
            step.repeatCount = 3
            step.isCumulative = true
            step.fillMode = .forwards
            step.isRemovedOnCompletion = false
            layer.add(step, forKey: "horizontal")
            let lift = CABasicAnimation(keyPath: "position.y")
            lift.fromValue = 10.0
            lift.byValue = -4.0
            lift.beginTime = 1
            lift.duration = 2
            lift.repeatCount = 3
            lift.isCumulative = true
            lift.fillMode = .forwards
            lift.isRemovedOnCompletion = false
            layer.add(lift, forKey: "vertical")
            defer { layer.removeAllAnimations() }
            for (time, x, y) in [(2.0, 24, 8), (4, 32, 4), (6, 40, 0), (7, 44, -2)] {
                layer.timeOffset = time
                let presentation = try #require(layer.presentation())
                #expect(presentation.position == CGPoint(x: x, y: y))
                #expect(layer.position == CGPoint(x: 20, y: 14))
            }
        }

        @Test func cumulativeKeyframesUseTheirOwnDeltaAndReverseSpeedRewindsIt() throws {
            let move = CAKeyframeAnimation(keyPath: "position")
            move.values = [CGPoint(x: 3, y: 1), CGPoint(x: 5, y: 4), CGPoint(x: 10, y: 2)]
            move.keyTimes = [0, 0.5, 1]
            move.beginTime = 10
            move.duration = 2
            move.repeatCount = 3
            move.timeOffset = 6
            move.speed = -1
            move.isCumulative = true
            move.fillMode = .both
            #expect(!move._isFinished(at: 9))
            #expect(!move._isFinished(at: 15))
            #expect(move._isFinished(at: 16))
            let layer = pausedTile()
            layer.add(move, forKey: "rewind")
            defer { layer.removeAllAnimations() }
            for (time, x, y) in [(10.0, 24, 4), (11, 19, 6), (13, 12, 5), (15, 5, 4), (16, 3, 1)] {
                layer.timeOffset = time
                let presentation = try #require(layer.presentation())
                #expect(presentation.position == CGPoint(x: x, y: y))
            }
        }

        @Test func explicitPathTimesAllocateLongerToTheShorterSegment() throws {
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 10, y: 0))
            path.addLine(to: CGPoint(x: 10, y: 30))
            path.addLine(to: CGPoint(x: 30, y: 30))
            let follow = CAKeyframeAnimation(keyPath: "position")
            follow.path = path
            follow.keyTimes = [0, 0.5, 0.75, 1]
            follow.rotationMode = .rotateAuto
            follow.duration = 8
            follow.beginTime = 1
            follow.fillMode = .both
            let layer = pausedTile()
            layer.add(follow, forKey: "track")
            defer { layer.removeAllAnimations() }
            for (time, x, y) in [(1.0, 0, 0), (3, 5, 0), (6, 10, 15), (8, 20, 30), (9, 30, 30)] {
                layer.timeOffset = time
                let node = try #require(layer._renderNode(at: 0))
                let center = node.transform.apply(12, 6)
                #expect(abs(center.x - Float(x)) < 0.001 && abs(center.y - Float(y)) < 0.001)
                if time == 6 {
                    #expect(abs(node.transform[0, 0]) < 0.001)
                    #expect(abs(node.transform[0, 1] - 1) < 0.001)
                }
            }
            follow.calculationMode = .discrete
            #expect(follow._keyframeValue(0.625) as? CGPoint == CGPoint(x: 10, y: 0))
            #expect(follow._keyframeValue(0.875) as? CGPoint == CGPoint(x: 10, y: 30))
            follow.calculationMode = .paced
            #expect(follow._keyframeValue(0.5) as? CGPoint == CGPoint(x: 10, y: 20))
        }

        @Test func missingAndRepeatedVerticesLeaveThePathStationary() throws {
            let path = CGMutablePath()
            let follow = CAKeyframeAnimation(keyPath: "position")
            follow.rotationMode = .rotateAuto
            follow.path = path
            #expect(follow._keyframeValue(0.5) == nil)
            #expect(follow._pathAngle(0.5) == nil)
            #expect(_PathSampler(path).point(at: 0.5) == .zero)
            let anchor = CGPoint(x: 4, y: 9)
            path.move(to: anchor)
            let stationary = CAKeyframeAnimation(keyPath: "position")
            stationary.path = path
            #expect(stationary._keyframeValue(0.5) as? CGPoint == anchor)
            path.addLine(to: anchor)
            path.addLine(to: anchor)
            let repeated = _PathSampler(path)
            #expect(repeated.point(at: 0.25) == anchor)
            #expect(repeated.angle(at: 0.75) == 0)
        }

        @Test func cubicSplineTensionChangesTheCurveWithoutMovingTheVertices() throws {
            let frames = CAKeyframeAnimation(keyPath: "position.x")
            frames.values = [0.0, 10.0, 20.0, 30.0]
            frames.calculationMode = .cubic
            frames.keyTimes = [0, 0.25, 0.75, 1]
            frames.tensionValues = [0, 1, 1]
            frames.continuityValues = [0, 0.5]
            frames.biasValues = [0, -0.25, 0.25]
            let quarter = try #require(_cgScalar(frames._keyframeValue(0.375)))
            #expect(abs(quarter - 11.5625) < 0.001)
            #expect(_cgScalar(frames._keyframeValue(0.75)) == 20)
            frames.tensionValues = nil
            frames.continuityValues = nil
            frames.biasValues = nil
            let linear = try #require(_cgScalar(frames._keyframeValue(0.375)))
            #expect(abs(linear - 12.5) < 0.001)
        }
    }
}
