import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing

extension SharedStateTests {
    @MainActor @Suite struct ShapeAnimationRenderingTests {
        @Test func sampledDashPatternAndEllipticalShadowRenderTogether() throws {
            CATransaction.begin()
            defer { CATransaction.commit() }
            CATransaction.setDisableActions(true)
            let layer = CAShapeLayer()
            layer.bounds = CGRect(x: 0, y: 0, width: 32, height: 24)
            layer.strokeColor = .white
            layer.fillColor = nil
            layer.lineWidth = 2
            layer.path = CGPath(ellipseIn: layer.bounds.insetBy(dx: 2, dy: 2), transform: nil)
            layer.shadowOpacity = 0.8
            layer.shadowColor = .black
            layer.shadowPath = layer.path
            layer.setValue([2, 4], forKey: "lineDashPattern")
            layer.speed = 0
            layer.timeOffset = 2
            let animation = CABasicAnimation(keyPath: "lineDashPattern")
            animation.fromValue = [2.0, 4.0]
            animation.toValue = [6.0, 2.0]
            animation.duration = 2
            animation.beginTime = 1
            animation.timingFunction = CAMediaTimingFunction(name: .linear)
            layer.add(animation, forKey: nil)
            defer { layer.removeAllAnimations() }
            let copy = try #require(layer.presentation())
            #expect(copy.lineDashPattern == [4, 3])
            #expect(layer.lineDashPattern == [2, 4])
            let node = try #require(layer._renderNode(at: 2))
            #expect(node.shadow?.cornerRadius == 10)
            #expect(node.contents?.texture.bitmap.pixels.contains(where: { $0 != 0 }) == true)
        }

        @Test func mistypedTimingKeysPreserveTheAnimationSchedule() {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.duration = 2
            animation.beginTime = 3
            animation.timeOffset = 0.5
            animation.speed = -2
            animation.repeatCount = 4
            animation.autoreverses = true
            for key in ["duration", "beginTime", "timeOffset", "speed", "repeatCount", "autoreverses"] {
                animation.setValue(NSNull(), forKey: key)
            }
            #expect(animation.duration == 2 && animation.beginTime == 3 && animation.timeOffset == 0.5)
            #expect(animation.speed == -2 && animation.repeatCount == 4 && animation.autoreverses)
            #expect(animation.value(forKey: "unregistered") == nil)
        }
    }
}
