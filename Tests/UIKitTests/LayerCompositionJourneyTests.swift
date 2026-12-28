import Foundation
import Testing
import CoreGraphics
import QuartzCore

extension SharedStateTests {
@MainActor @Suite struct LayerCompositionJourneyTests {
    @Test func siblingOrderAndClippingControlHitTesting() {
        let parent = CALayer()
        parent.frame = CGRect(x: 0, y: 0, width: 60, height: 40)
        let a = CALayer(), b = CALayer(), c = CALayer(), d = CALayer()
        for layer in [a, b, c, d] { layer.frame = CGRect(x: 30, y: 10, width: 50, height: 20) }
        let center = CGPoint(x: 40, y: 20)
        parent.sublayers = [a]
        parent.insertSublayer(b, below: a)
        #expect(parent.hitTest(center) === a)
        parent.insertSublayer(c, above: a)
        #expect(parent.hitTest(center) === c)
        parent.replaceSublayer(c, with: d)
        #expect(parent.hitTest(center) === d)
        #expect(c.superlayer == nil)
        d.isHidden = true
        a.opacity = 0
        #expect(parent.hitTest(center) === b)
        let outside = CGPoint(x: 70, y: 20)
        #expect(!parent.contains(outside))
        #expect(parent.hitTest(outside) === b)
        parent.masksToBounds = true
        #expect(parent.hitTest(outside) == nil)
        #expect(parent.preferredFrameSize() == parent.bounds.size)
        parent.sublayers = nil
        #expect(b.superlayer == nil)
        #expect(parent.hitTest(center) === parent)
        parent.setNeedsDisplay(parent.bounds)
        #expect(parent.needsDisplay())
        parent.displayIfNeeded()
        #expect(!parent.needsDisplay())
        #expect(!CALayer.needsDisplay(forKey: "annotation"))
        #expect(CALayer.defaultValue(forKey: "annotation") == nil)
    }

    @Test func copiesOfSpecializedLayersKeepTheirRenderingParameters() {
        let shape = CAShapeLayer()
        shape.lineWidth = 7
        shape.strokeColor = .black
        let gradient = CAGradientLayer()
        gradient.colors = [CGColor.white, CGColor.black]
        gradient.startPoint = CGPoint(x: 1, y: 0)
        let replicas = CAReplicatorLayer()
        replicas.instanceCount = 4
        replicas.instanceTransform = CATransform3DTranslate(CATransform3D(), 20, 0, 0)
        let copiedShape = CAShapeLayer(layer: shape)
        let copiedGradient = CAGradientLayer(layer: gradient)
        let copiedReplicas = CAReplicatorLayer(layer: replicas)
        copiedReplicas.sublayers = [copiedShape, copiedGradient]
        shape.lineWidth = 2
        #expect(copiedShape.lineWidth == 7)
        #expect(copiedShape.strokeColor == .black)
        #expect(copiedGradient.colors?.count == 2)
        #expect(copiedGradient.startPoint == gradient.startPoint)
        #expect(copiedReplicas.instanceCount == 4)
        #expect(CATransform3DEqualToTransform(copiedReplicas.instanceTransform, replicas.instanceTransform))
    }

    @Test func matrixCompositionSurvivesProjectionAndInversion() {
        let translated = CATransform3DTranslate(CATransform3D(), 10, 20, 0)
        let scaled = CATransform3DScale(translated, 2, 3, 1)
        let rotated = CATransform3DRotate(scaled, .pi / 2, 0, 0, 1)
        #expect(CATransform3DIsAffine(rotated))
        #expect(!CATransform3DIsAffine(CATransform3DTranslate(rotated, 0, 0, 2)))
        #expect(Array(translated.columnMajorForShader.suffix(4)) == [10, 20, 0, 1])
        let point = CGPoint(x: 3, y: 5)
        let projected = rotated.apply(to: point)
        #expect(projected == point.applying(CATransform3DGetAffineTransform(rotated)))
        let original = CATransform3DInvert(rotated).apply(to: projected)
        #expect(abs(original.x - point.x) < 0.0001)
        #expect(abs(original.y - point.y) < 0.0001)
    }

    @Test func aTransactionConfiguresImplicitActionsAndAnimationCopies() throws {
        let timing = CAMediaTimingFunction(controlPoints: 0.25, 0.5, 0.75, 1)
        var control: [Float] = [0, 0]
        timing.getControlPoint(at: 1, values: &control)
        #expect(control == [0.25, 0.5])
        CATransaction.lock()
        CATransaction.begin()
        defer {
            CATransaction.commit()
            CATransaction.unlock()
        }
        CATransaction.setAnimationDuration(1.5)
        CATransaction.setAnimationTimingFunction(timing)
        CATransaction.setCompletionBlock({})
        #expect(CATransaction.completionBlock() != nil)
        let layer = CALayer()
        let action = try #require(layer.action(forKey: "opacity") as? CABasicAnimation)
        #expect(action.duration == 1.5)
        #expect(action.timingFunction === timing)
        action.setValue(2.0, forKey: "duration")
        action.setValue("detail", forKey: "tag")
        #expect(action.shouldArchiveValue(forKey: "duration"))
        #expect(CAAnimation.defaultValue(forKey: "speed") as? Float == 1)
        let copied = try #require(action.copy() as? CABasicAnimation)
        let mutable = try #require(action.mutableCopy() as? CABasicAnimation)
        #expect(copied.value(forKey: "duration") as? Double == 2)
        #expect(mutable.value(forKey: "tag") as? String == "detail")
        mutable.duration = 4
        #expect(action.duration == 2)
        let track = CAKeyframeAnimation(keyPath: "transform")
        track.rotationMode = CAAnimationRotationMode(rawValue: "auto")
        track.valueFunction = CAValueFunction(name: CAValueFunctionName(rawValue: "rotateZ"))
        #expect(track.rotationMode == .rotateAuto)
        #expect(track.valueFunction?.name == .rotateZ)
        let range = CAFrameRateRange(minimum: 30, maximum: 60)
        #expect(range.isEqual(to: CAFrameRateRange(minimum: 30, maximum: 60, preferred: nil)))
    }
}
}
