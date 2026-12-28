import CoreGraphics
import Dispatch
import Foundation
@testable import QuartzCore
import Testing

extension SharedStateTests {
    @MainActor @Suite struct CompositionAnimationPathTests {
        private func finishQueueTurn() async {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        @Test func implicitTransactionResetsItsSettingsAndCompletesOnceAfterDrawing() async throws {
            await finishQueueTurn()
            try #require(CATransaction.depth == 0)
            var completed = 0
            CATransaction.setValue("detail", forKey: "previewName")
            CATransaction.setCompletionBlock { completed += 1 }
            CATransaction.begin()
            #expect(CATransaction.value(forKey: "previewName") as? String == "detail")
            CATransaction.setValue("summary", forKey: "previewName")
            #expect(CATransaction.value(forKey: "previewName") as? String == "summary")
            CATransaction.commit()
            #expect(CATransaction.value(forKey: "previewName") as? String == "detail")
            #expect(completed == 0)
            await finishQueueTurn()
            #expect(CATransaction.value(forKey: "previewName") == nil)
            CATransaction._runCompletions()
            CATransaction._runCompletions()
            #expect(completed == 1)
        }

        @Test func portalHidesTheOriginalAndMirrorsItsAnimationAtThePreviewScale() throws {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let root = CALayer()
            root.frame = CGRect(x: 10, y: 20, width: 200, height: 160)
            let source = CALayer()
            source.frame = CGRect(x: 20, y: 24, width: 20, height: 10)
            source.backgroundColor = .white
            source._isHiddenOutsidePortal = true
            let preview = CALayer()
            preview.frame = CGRect(x: 60, y: 60, width: 100, height: 50)
            preview._portalSource = source
            let backdrop = CALayer()
            backdrop.frame = root.bounds
            root.addSublayer(source)
            root.insertSublayer(preview, above: nil)
            root.insertSublayer(backdrop, below: nil)
            #expect(root.sublayers?.first === backdrop)
            #expect(root.sublayers?.last === preview)
            #expect(source.convert(CGPoint(x: 30, y: 44), from: nil) == .zero)
            #expect(source.convert(CGRect(x: 30, y: 44, width: 20, height: 10), from: nil) == source.bounds)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.beginTime = 1
            fade.duration = 4
            source.add(fade, forKey: "reveal")
            defer { source.removeAllAnimations() }
            #expect(source._renderNode(at: 3) == nil)
            let rendered = try #require(root._renderNode(at: 3))
            try #require(rendered.children.count == 2)
            let mirror = try #require(rendered.children.last?.children.first)
            #expect(mirror.transform.apply(20, 10) == SIMD2<Float>(100, 50))
            #expect(mirror.opacity == 0.5)
            #expect(source.opacity == 1)
            preview._portalSource = nil
            source._isHiddenOutsidePortal = false
            #expect(root._renderNode(at: 4)?.children.count == 3)
        }

        @Test func absentGroupChildrenAndUnknownKeysDoNotOverrideModelProperties() throws {
            let layer = CALayer()
            layer.speed = 0
            layer.timeOffset = 2
            let group = CAAnimationGroup()
            group.duration = 2
            group.beginTime = 1
            #expect(group._rootKeys.isEmpty)
            #expect(!group._drives("opacity"))
            layer.add(group, forKey: "dim")
            defer { layer.removeAllAnimations() }
            #expect(layer._applyAnimations("opacity", to: Float(0.75), at: 2) as? Float == 0.75)
            #expect(layer.value(forKey: "previewName") == nil)
            let unnamed = CABasicAnimation(keyPath: "")
            #expect(unnamed._rootKeys == [""])
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.duration = 2
            fade.fromValue = 1.0
            fade.toValue = 0.25
            for key in ["beginTime", "speed", "timeOffset", "repeatCount"] {
                fade.setValue("unexpected", forKey: key)
            }
            #expect(fade.beginTime == 0 && fade.speed == 1)
            #expect(fade.timeOffset == 0 && fade.repeatCount == 0)
            group.animations = [unnamed, fade]
            layer.add(group, forKey: "dim")
            #expect(layer.presentation()?.opacity == 0.625)
            #expect(layer.opacity == 1)
        }

        @Test func perspectiveAndSingularTransformsBothInterpolateAtHalfTime() throws {
            let layer = CALayer()
            layer.speed = 0
            layer.timeOffset = 2
            let tilt = CABasicAnimation(keyPath: "transform")
            tilt.beginTime = 1
            tilt.duration = 2
            tilt.fromValue = CATransform3DIdentity
            var endpoint = CATransform3DIdentity
            endpoint.m34 = -0.004
            tilt.toValue = endpoint
            layer.add(tilt, forKey: "tilt")
            defer { layer.removeAllAnimations() }
            let perspective = try #require(layer.presentation()?.transform)
            #expect(abs(perspective.m34 + 0.002) < 0.00001)
            tilt.toValue = CATransform3DMakeScale(0, 2, 0)
            layer.add(tilt, forKey: "tilt")
            let scaled = try #require(layer.presentation()?.transform)
            #expect(scaled.m11 == 0.5 && scaled.m22 == 1.5 && scaled.m33 == 0.5)
            #expect(CATransform3DIsIdentity(layer.transform))
            let affine = _CAValueMath.interpolate(CGAffineTransform.identity,
                                                   CGAffineTransform(translationX: 18, y: 8), 0.5)
            #expect(affine as? CGAffineTransform == CGAffineTransform(translationX: 9, y: 4))
            let scale = try #require(CAValueFunction(name: .scale))
            let missing = try #require(scale._transform(nil))
            #expect(CATransform3DIsIdentity(missing))
        }

        @Test func retargetingImplicitOpacityUsesTheCurrentPresentation() throws {
            let layer = CALayer()
            layer.speed = 0
            layer.timeOffset = 1
            let saved = CALayer._implicitAnimation
            CATransaction.begin()
            CATransaction.setDisableActions(false)
            defer {
                CALayer._implicitAnimation = saved
                layer.removeAllAnimations()
                CATransaction.commit()
            }
            let implicit = _ImplicitAnimation(duration: 2, timing: CAMediaTimingFunction(name: .linear))
            CALayer._implicitAnimation = implicit
            layer.opacity = 0.5
            CALayer._implicitAnimation = nil
            layer.timeOffset = 2
            let midpoint = try #require(layer.presentation()?.opacity)
            #expect(abs(midpoint - 0.75) < 0.0001)
            CALayer._implicitAnimation = implicit
            layer.opacity = 0.25
            CALayer._implicitAnimation = nil
            #expect(layer.opacity == 0.25)
            #expect(layer.presentation()?.opacity == midpoint)
            layer.timeOffset = 3
            let retargeted = try #require(layer.presentation()?.opacity)
            #expect(abs(retargeted - 0.5) < 0.0001)
        }
    }
}
