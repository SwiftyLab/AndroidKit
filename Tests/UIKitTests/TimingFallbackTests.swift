import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing

extension SharedStateTests {
    @MainActor @Suite struct TimingFallbackTests {
        @Test func invalidTimingValuesPreserveTheInstalledAnimationSchedule() throws {
            let layer = CALayer()
            layer.speed = 0
            layer.timeOffset = 2
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0)
            fade.toValue = Float(1)
            fade.beginTime = 1
            fade.duration = 2
            fade.timingFunction = CAMediaTimingFunction(name: .linear)
            fade.speed = 0.5
            fade.repeatCount = 2
            fade.timeOffset = 0.5
            for key in ["beginTime", "speed", "repeatCount", "timeOffset"] {
                fade.setValue("invalid", forKey: key)
            }
            layer.add(fade, forKey: "fade")
            defer { layer.removeAllAnimations() }
            let installed = try #require(layer.animation(forKey: "fade"))
            #expect(installed.beginTime == 1 && installed.timeOffset == 0.5)
            #expect(installed.repeatCount == 2 && installed.speed == 0.5)
            #expect(layer.presentation()?.opacity == 0.5)
        }

        @Test func scalarArrayInterpolationPreservesFractionalStops() {
            let start: [CGFloat] = [0, 0.25, 1]
            let end: [CGFloat] = [0, 0.75, 1]
            let interpolated = _CAValueMath.interpolate(start, end, 0.5)
            #expect(interpolated as? [CGFloat] == [0, 0.5, 1])
            #expect(_fromVector([], like: Double(2)) as? Double == 0)
        }
    }
}
