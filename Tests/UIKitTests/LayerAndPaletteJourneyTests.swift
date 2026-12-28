import Foundation
import CoreImage
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LayerAndPaletteJourneyTests {
        private final class DefaultDelegate: NSObject, CALayerDelegate, CAAnimationDelegate {}

        @Test func restoredLayersDrawAndUseTheDefaultActionPolicy() throws {
            let decoder = NSCoder()
            let root = try #require(CALayer(coder: decoder))
            let gradient = try #require(CAGradientLayer(coder: decoder))
            let shape = try #require(CAShapeLayer(coder: decoder))
            let text = try #require(CATextLayer(coder: decoder))
            let replicas = try #require(CAReplicatorLayer(coder: decoder))
            let delegate = DefaultDelegate()
            root.delegate = delegate
            root.bounds = CGRect(x: 0, y: 0, width: 30, height: 20)
            for child in [gradient, shape, text, replicas] as [CALayer] {
                root.addSublayer(child)
            }
            root.layoutSublayers()
            root.display()
            #expect(root.contents != nil && root.sublayers?.count == 4)
            #expect(delegate.action(for: root, forKey: "opacity") == nil)
            let opacity = root.opacity
            NSNull().run(forKey: "opacity", object: root, arguments: nil)
            #expect(root.opacity == opacity)
            let animation = try #require(CASpringAnimation(coder: decoder))
            delegate.animationDidStart(animation)
            delegate.animationDidStop(animation, finished: false)
            #expect(CAAnimation(coder: decoder) != nil && animation.duration >= 0)
            var ticks = 0
            let link = CADisplayLink { _ in ticks += 1 }
            link.add(to: .main, forMode: .common)
            link.remove(from: .main, forMode: .common)
            CADisplayLink._tick(timestamp: CACurrentMediaTime(), duration: 1.0 / 60)
            #expect(ticks == 0)
        }

        @Test func paintSystemColorsIntoSwatches() throws {
            let palette: [UIColor] = [
                .lightGray, .gray, .cyan, .magenta, .lightText, .darkText, .systemTeal, .systemIndigo,
                .systemBrown, .systemCyan, .systemGray5, .systemGray6, .quaternaryLabel,
                .tertiarySystemBackground, .tertiarySystemGroupedBackground, .groupTableViewBackground,
                .quaternarySystemFill, UIColor(), UIColor(displayP3Red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
            ]
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let width = CGFloat(palette.count) * 4
            let swatches = UIGraphicsImageRenderer(size: CGSize(width: width, height: 4), format: format).image { context in
                for (index, color) in palette.enumerated() {
                    color.set()
                    context.fill(CGRect(x: CGFloat(index) * 4, y: 0, width: 4, height: 4))
                }
            }
            let image = try #require(CIImage(image: swatches, options: nil))
            #expect(image.extent.width == width && image.extent.height == 4)
            #expect(UIColor.cyan != UIColor.magenta && UIColor.lightGray != UIColor.gray)
        }

        @Test func restoringFontAttributesAndChangingFacesPreservesScale() throws {
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            archive.encode("Roboto", forKey: "family")
            archive.encode("Roboto-Regular", forKey: "name")
            archive.encode(16.0, forKey: "size")
            archive.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            defer { decoder.finishDecoding() }
            let descriptor = try #require(UIFontDescriptor(coder: decoder))
            #expect(descriptor.pointSize == 16 && descriptor.fontAttributes[.family] as? String == "Roboto")
            let matrix = CGAffineTransform(scaleX: 1.2, y: 1)
            let named = UIFontDescriptor(name: descriptor.postscriptName, matrix: matrix)
            #expect(named.matrix == matrix && UIFontDescriptor().matrix == .identity)
            let face = descriptor.withMatrix(matrix).withFamily("Roboto").withFace("Regular")
            #expect(face.matrix == matrix && face.pointSize == 16)
            let clone = UIFontDescriptor(fontAttributes: face.fontAttributes)
            #expect(face.isEqual(clone) && face.hash == clone.hash)
            let matches = descriptor.matchingFontDescriptors(withMandatoryKeys: [.family])
            #expect(matches.allSatisfy { !$0.postscriptName.isEmpty })
            let font = UIFont.systemFont(ofSize: UIFont.labelFontSize, weight: .medium, width: .condensed)
            #expect(UIFont.Weight.light < .medium && UIFont.Width.condensed < .expanded)
            #expect(font.capHeight >= font.xHeight && font.xHeight > 0)
            #expect(UIFont.smallSystemFontSize < UIFont.buttonFontSize && UIFont().pointSize >= 0)
            let metrics = UIFontMetrics()
            #expect(metrics.scaledFont(for: font, maximumPointSize: 10).pointSize <= 10)
            #expect(metrics.scaledValue(for: 10) > 0)
        }
    }
}
