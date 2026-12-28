import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing

extension SharedStateTests {
@MainActor @Suite struct LayerAnimationSamplingTests {
    private func midpoint(_ layer: CALayer, key: String, from: Any, to: Any) {
        layer.speed = 0
        layer.timeOffset = 2
        let animation = CABasicAnimation(keyPath: key)
        animation.beginTime = 1
        animation.duration = 2
        animation.fromValue = from
        animation.toValue = to
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(animation, forKey: key)
    }

    @Test func presentationCopiesKeepSeparateGradientShapeAndTextValues() throws {
        let depth = CATransaction.depth
        CATransaction.begin()
        defer { CATransaction.commit() }
        #expect(CATransaction.depth == depth + 1)
        CATransaction.setDisableActions(true)
        let gradient = CAGradientLayer()
        gradient.bounds = CGRect(x: 0, y: 0, width: 30, height: 10)
        gradient._setModelValue("colors", [CGColor.black, CGColor.white])
        gradient._setModelValue("locations", [0.2, 0.8])
        gradient._setModelValue("startPoint", CGPoint.zero)
        gradient._setModelValue("endPoint", CGPoint(x: 1, y: 1))
        #expect((gradient._modelValue("colors") as? [CGColor])?.count == 2)
        #expect(gradient._isAnimatableExtraKey("locations"))
        midpoint(gradient, key: "locations", from: [0.0, 0.5], to: [0.5, 1.0])
        let rendered = try #require(gradient.presentation())
        let stops = try #require(rendered.locations)
        try #require(stops.count == 2)
        #expect(abs(stops[0].doubleValue - 0.25) < 0.001)
        #expect(abs(stops[1].doubleValue - 0.75) < 0.001)
        #expect(rendered.model() === gradient && gradient.locations?.first?.doubleValue == 0.2)
        gradient.removeAllAnimations()

        let shape = CAShapeLayer()
        shape._setModelValue("strokeColor", CGColor.black)
        shape._setModelValue("lineWidth", 3)
        shape._setModelValue("strokeStart", 0.1)
        shape._setModelValue("strokeEnd", 0.9)
        midpoint(shape, key: "lineWidth", from: 2, to: 6)
        let stroke = try #require(shape.presentation())
        #expect(stroke.strokeColor == .black && abs(stroke.lineWidth - 4) < 0.001)
        #expect(shape._modelValue("lineWidth") as? CGFloat == 3)
        shape.removeAllAnimations()

        let text = CATextLayer()
        text.string = "Loading"
        text.fontSize = 12
        midpoint(text, key: "fontSize", from: 12, to: 24)
        let title = try #require(text.presentation())
        #expect(abs(title.fontSize - 18) < 0.001)
        #expect(title.model() === text && text.fontSize == 12)
        text.removeAllAnimations()
    }

    @Test func replicationPropertiesSurviveALayerCopy() {
        let dots = CAReplicatorLayer()
        let delta = CATransform3DMakeTranslation(8, 0, 0)
        dots.instanceCount = 4
        dots.instanceDelay = 0.125
        dots.instanceTransform = delta
        dots.instanceColor = CGColor.white
        dots.instanceRedOffset = -0.125
        dots.instanceAlphaOffset = -0.25
        let copy = CAReplicatorLayer(layer: dots)
        #expect(copy.instanceCount == 4 && copy.instanceDelay == 0.125)
        #expect(copy.instanceTransform.m41 == 8 && copy.instanceColor == .white)
        #expect(copy.instanceRedOffset == -0.125 && copy.instanceAlphaOffset == -0.25)
    }

    @Test func samplingAPathRecoversTangentAndReverseDirection() throws {
        let frames = CAKeyframeAnimation(keyPath: "position")
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 10, y: 0))
        path.addLine(to: CGPoint(x: 10, y: 10))
        frames.path = path
        frames.calculationMode = .paced
        frames.rotationMode = .rotateAuto
        #expect(frames._keyframeValue(0.25) as? CGPoint == CGPoint(x: 5, y: 0))
        let forward = try #require(frames._pathAngle(0.75))
        #expect(abs(forward - .pi / 2) < 0.001)
        frames.rotationMode = .rotateAutoReverse
        let reverse = try #require(frames._pathAngle(0.75))
        #expect(abs(reverse - forward - .pi) < 0.001)
        frames.path = nil
        #expect(frames._pathAngle(1) == nil)
    }

    @Test func splinesRespectKeyTimesPacingAndRepeatedValues() throws {
        let frames = CAKeyframeAnimation(keyPath: "position")
        frames.values = [0, 10, 20, 30].map { CGPoint(x: $0, y: 0) }
        frames.keyTimes = [0, 0.25, 0.75, 1]
        frames.calculationMode = .discrete
        #expect(frames._keyframeValue(0.8) as? CGPoint == CGPoint(x: 20, y: 0))
        for mode in [CAAnimationCalculationMode.cubic, .cubicPaced] {
            frames.calculationMode = mode
            let middle = try #require(frames._keyframeValue(0.5) as? CGPoint)
            #expect(abs(middle.x - 15) < 0.001)
        }
        frames.values = [CGPoint.zero, CGPoint.zero, CGPoint.zero]
        #expect(frames._keyframeValue(0.4) as? CGPoint == CGPoint.zero)
    }

    @Test func additiveGeometryAndTransformFunctionsPreserveUnits() throws {
        let start = NSValue(rect: CGRect(x: 2, y: 4, width: 10, height: 8))
        let end = NSValue(rect: CGRect(x: 6, y: 8, width: 12, height: 16))
        let mid = _CAValueMath.interpolate(start, end, 0.5) as? CGRect
        #expect(mid == CGRect(x: 4, y: 6, width: 11, height: 12))
        let size = NSValue(size: CGSize(width: 4, height: 6))
        #expect(_CAValueMath.add(size, size) as? CGSize == CGSize(width: 8, height: 12))
        let translate = try #require(CAValueFunction(name: .translate))
        let offset = try #require(translate._transform([3, 5, 7]))
        #expect(offset.m41 == 3 && offset.m42 == 5 && offset.m43 == 7)
        let scale = try #require(CAValueFunction(name: .scale))
        let uniform = try #require(scale._transform(2))
        #expect(uniform.m11 == 2 && uniform.m22 == 2 && uniform.m33 == 2)
        #expect(_CAValueMath.subtract(offset, CATransform3DMakeScale(0, 0, 0)) == nil)
    }
}
}
