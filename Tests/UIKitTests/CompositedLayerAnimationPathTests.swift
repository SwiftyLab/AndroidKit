import CoreGraphics
import Foundation
@testable import QuartzCore
import Rasterizer
import Testing

extension SharedStateTests {
    @MainActor @Suite struct CompositedLayerAnimationPathTests {
        private func tween(_ key: String, from: Any?, to: Any?) -> CABasicAnimation {
            let animation = CABasicAnimation(keyPath: key)
            animation.beginTime = 1
            animation.duration = 4
            animation.fromValue = from
            animation.toValue = to
            animation.fillMode = .both
            return animation
        }

        @Test func movingGradientStopsInterpolateColorAndRefreshTheRasterizedPixels() throws {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let gradient = CAGradientLayer()
            gradient.frame = CGRect(x: 0, y: 0, width: 5, height: 1)
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
            let red = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
            let blue = CGColor(red: 0, green: 0, blue: 1, alpha: 1)
            let from = [CGColor.black, red, CGColor.white]
            let to = [CGColor.black, blue, CGColor.white]
            gradient.colors = to
            gradient.locations = [0, 0.75, 1]
            gradient.add(tween("colors", from: from, to: to), forKey: "ink")
            gradient.add(tween("locations", from: [0.0, 0.25, 1.0], to: [0.0, 0.75, 1.0]), forKey: "stops")
            defer { gradient.removeAllAnimations() }
            let initial = try #require(gradient._renderNode(at: 1)?.contents?.texture)
            let middle = try #require(gradient._renderNode(at: 3)?.contents?.texture)
            let unchanged = try #require(gradient._renderNode(at: 3)?.contents?.texture)
            let final = try #require(gradient._renderNode(at: 5)?.contents?.texture)
            #expect(initial.id != middle.id && middle.id != final.id)
            #expect(middle.id == unchanged.id)
            let pixels = middle.bitmap.pixels
            try #require(pixels.count == 20)
            #expect(Array(pixels[8..<12]) == [128, 0, 128, 255])
            #expect(pixels[12] > pixels[8] && pixels[13] > 0 && pixels[14] > pixels[10])
            #expect(initial.bitmap.pixels[8] > initial.bitmap.pixels[10])
            #expect(final.bitmap.pixels[10] > final.bitmap.pixels[8])
            #expect(gradient.locations?.map(\.doubleValue) == [0.0, 0.75, 1.0])
        }

        @Test func animatedReplicaSpacingAndTintApplyToEveryCopyWithoutChangingTheSource() throws {
            let copies = CAReplicatorLayer()
            copies.bounds = CGRect(x: 0, y: 0, width: 80, height: 20)
            copies.instanceCount = 3
            copies.instanceColor = CGColor.white
            copies.instanceDelay = 0.5
            let dot = CALayer()
            dot.frame = CGRect(x: 3, y: 1, width: 8, height: 8)
            dot.backgroundColor = .white
            copies.addSublayer(dot)
            dot.add(tween("opacity", from: 0.0, to: 1.0), forKey: "appear")
            let offset = tween("instanceTransform", from: CATransform3DMakeTranslation(8, 0, 0),
                               to: CATransform3DMakeTranslation(24, 0, 0))
            copies.add(offset, forKey: "spacing")
            copies.add(tween("instanceRedOffset", from: 0.0, to: -0.5), forKey: "tint")
            copies.add(tween("instanceColor", from: CGColor.white,
                             to: CGColor(red: 1, green: 0, blue: 1, alpha: 1)), forKey: "color")
            defer {
                copies.removeAllAnimations()
                dot.removeAllAnimations()
            }
            let result = try #require(copies._renderNode(at: 3))
            try #require(result.children.count == 3)
            for (index, child) in result.children.enumerated() {
                #expect(child.transform.apply(0, 0) == SIMD2<Float>(3 + Float(index) * 16, 1))
                #expect(child.opacity == 0.5 - Float(index) * 0.125)
                #expect(child.colorMultiplier == SIMD4<Float>(1 - Float(index) * 0.25, 0.5, 1, 1))
            }
            #expect(dot.opacity == 1 && copies.instanceRedOffset == 0)
            #expect(dot.frame.origin == CGPoint(x: 3, y: 1))
        }

        @Test func unsupportedScalarValuesKeepTheModelWhileSiblingAnimationsStillRender() throws {
            let caption = CATextLayer()
            caption.string = NSAttributedString(string: "Details")
            caption.fontSize = 16
            caption.cornerRadius = 5
            let rule = CAShapeLayer()
            rule.lineWidth = 4
            let rows = CAReplicatorLayer()
            rows.instanceCount = 2
            rows.instanceGreenOffset = -0.25
            let swatch = CALayer()
            swatch.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
            swatch.backgroundColor = .white
            rows.addSublayer(swatch)
            defer {
                caption.removeAllAnimations()
                rule.removeAllAnimations()
                rows.removeAllAnimations()
            }
            let invalid: [(CALayer, String)] = [
                (caption, "fontSize"), (caption, "cornerRadius"), (rule, "lineWidth"), (rows, "instanceGreenOffset")
            ]
            for (layer, key) in invalid {
                layer.speed = 0
                layer.timeOffset = 3
                layer.add(tween(key, from: "small", to: "large"), forKey: key)
            }
            #expect(caption._isAnimatableExtraKey("foregroundColor"))
            #expect(!caption._isAnimatableExtraKey("string"))
            caption.add(tween("foregroundColor", from: CGColor.black, to: CGColor.white), forKey: "ink")
            let text = try #require(caption.presentation())
            #expect(text.fontSize == 16 && text.cornerRadius == 5)
            #expect(text.foregroundColor?.rgba.r == 0.5)
            #expect(CATextLayer._Drawn.same(text.string, NSAttributedString(string: "Details")))
            #expect(!CATextLayer._Drawn.same(text.string, NSAttributedString(string: "Other")))
            rule.add(tween("lineDashPattern", from: [Float(4), Float(6)], to: [Float(8), Float(10)]),
                     forKey: "dashes")
            let line = try #require(rule.presentation())
            #expect(line.lineWidth == 4)
            #expect(line.lineDashPattern?.map(\.doubleValue) == [6.0, 8.0])
            let copies = try #require(rows._renderNode(at: 0))
            #expect(copies.children.count == 2)
            #expect(copies.children.last?.colorMultiplier == SIMD4<Float>(1, 0.75, 1, 1))
        }

        @Test func anImageCrossfadeUsesTheModelForTheUnspecifiedEndpoint() throws {
            let red = CGImage(bitmap: Bitmap(width: 1, height: 1, pixels: [255, 0, 0, 255]))
            let blue = CGImage(bitmap: Bitmap(width: 1, height: 1, pixels: [0, 0, 255, 255]))
            for startsFromModel in [true, false] {
                let layer = CALayer()
                layer.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
                layer.contents = startsFromModel ? red : blue
                let fade = tween("contents", from: startsFromModel ? nil : red, to: startsFromModel ? blue : nil)
                layer.add(fade, forKey: "crossfade")
                defer { layer.removeAllAnimations() }
                let frame = try #require(layer._renderNode(at: 2))
                #expect(frame.contents == nil)
                try #require(frame.children.count == 2)
                #expect(frame.children.map(\.opacity) == [0.75, 0.25])
                #expect(frame.children[0].contents?.texture.bitmap.pixels == red.bitmap.pixels)
                #expect(frame.children[1].contents?.texture.bitmap.pixels == blue.bitmap.pixels)
                let end = try #require(layer._renderNode(at: 5))
                #expect(end.children.count == 1)
                #expect(end.children.first?.contents?.texture.bitmap.pixels == blue.bitmap.pixels)
            }
        }

        @Test func pageTurnsSwitchFacesAndReverseTheirAxisForTheOppositeDirection() throws {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let turns: [(String, CATransitionSubtype?, Bool, Float)] = [
                ("pageCurl", nil, true, -1),
                ("pageUnCurl", nil, true, 1),
                ("flip", .fromLeft, false, 1),
                ("cube", .fromTop, true, 1)
            ]
            for (kind, subtype, vertical, sign) in turns {
                let page = CALayer()
                page.frame = CGRect(x: 0, y: 0, width: 80, height: 40)
                page.backgroundColor = .black
                _ = page._renderNode(at: 0)
                let transition = CATransition()
                transition.type = CATransitionType(rawValue: kind)
                transition.subtype = subtype
                transition.beginTime = 1
                transition.duration = 4
                page.add(transition, forKey: "turn")
                defer { page.removeAllAnimations() }
                page.backgroundColor = .white
                let start = try #require(page._renderNode(at: 2))
                let end = try #require(page._renderNode(at: 4))
                try #require(start.children.count == 1 && end.children.count == 1)
                let front = start.children[0], back = end.children[0]
                #expect(front.backgroundColor?.r == 0 && back.backgroundColor?.r == 1)
                let axis = vertical ? 1 : 0
                let stationary = vertical ? 0 : 1
                #expect(abs(front.transform[axis, axis] - 0.707107) < 0.001)
                #expect(abs(front.transform[stationary, stationary] - 1) < 0.001)
                #expect(abs(front.transform[axis, 2] + back.transform[axis, 2]) < 0.001)
                if vertical { #expect(front.transform[1, 2] * sign > 0) }
            }
        }
    }
}
