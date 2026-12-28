import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LabelDrawingMountedEdgeTests {
        @Test func descriptorWithoutASizeResolvesTextStyleAndUsesTheSystemFallbackForPlainLabels() {
            useTestFonts()
            let styled = UIFontDescriptor(fontAttributes: [.textStyle: UIFont.TextStyle.headline.rawValue])
            #expect(styled.pointSize == 0 && styled.postscriptName.isEmpty)
            let header = UILabel()
            header.text = "Travel log"
            header.font = UIFont(descriptor: styled, size: 0)
            #expect(header.font.pointSize == UIFont.preferredFont(forTextStyle: .headline).pointSize)
            let plain = UIFontDescriptor(fontAttributes: [:])
            let detail = UILabel()
            detail.text = "Travel log"
            detail.font = UIFont(descriptor: plain, size: 0)
            #expect(detail.font.pointSize == 12)
            #expect(header.intrinsicContentSize.height > 0 && detail.intrinsicContentSize.height > 0)
            let matches = plain.matchingFontDescriptors(withMandatoryKeys: nil)
            #expect(Set(matches.map(\.postscriptName)).count == matches.count)
            let unknown = UIFontDescriptor(fontAttributes: [.family: "Unknown Sans", .face: "Semibold"])
            #expect(unknown.symbolicTraits.contains(.classSansSerif))
            #expect(unknown.matchingFontDescriptors(withMandatoryKeys: nil).isEmpty)
        }

        @Test func changingFontTraitsDropsOldFaceAndKeepsTheStyleWhenRedesigned() throws {
            useTestFonts()
            let base = UIFontDescriptor(fontAttributes: [.name: "System-Bold", .size: 16])
            let italic = base.withFace("Italic")
            #expect(italic.object(forKey: .family) as? String == "System")
            #expect(italic.symbolicTraits.contains(.traitItalic))
            #expect(!italic.symbolicTraits.contains(.traitBold))
            let serif = try #require(italic.withDesign(.serif))
            #expect(serif.symbolicTraits.contains(.traitItalic))
            #expect(serif.pointSize == 16)
            let changed = try #require(italic.withSymbolicTraits(.traitBold))
            #expect(changed.object(forKey: .face) == nil)
            #expect(changed.symbolicTraits.contains(.traitBold))
            #expect(!changed.symbolicTraits.contains(.traitItalic))
            #expect(changed.withSymbolicTraits(.traitVertical) == nil)
            let original = UIFont(descriptor: base, size: 0)
            #expect(original.fontDescriptor.symbolicTraits.contains(.traitBold))
        }

        @Test func resettingTheLineDashProducesAnUnbrokenRuleWithMoreInk() throws {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 8), format: format)
            let line = UIBezierPath()
            line.move(to: CGPoint(x: 2, y: 4))
            line.addLine(to: CGPoint(x: 78, y: 4))
            line.lineWidth = 2
            func draw() -> UIImage {
                renderer.image { _ in
                    UIColor.blue.setStroke()
                    line.stroke()
                }
            }
            let pattern: [CGFloat] = [6, 4]
            line.setLineDash(pattern, count: pattern.count, phase: 1)
            let dashed = try #require(draw().cgImage)
            line.setLineDash(nil, count: 0, phase: 0)
            var count = -1
            var phase: CGFloat = -1
            line.getLineDash(nil, count: &count, phase: &phase)
            #expect(count == 0 && phase == 0)
            let solid = try #require(draw().cgImage)
            let marked = dashed.bitmap.pixels.filter { $0 > 0 }.count
            #expect(marked > 0 && solid.bitmap.pixels.filter { $0 > 0 }.count > marked)
        }
    }
}
