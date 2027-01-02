import CoreText
import Foundation
import Testing
import TextEngine
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct ArtworkContentRecoveryTests {
        init() { useTestFonts() }

        @Test func fallbackResolvesRepeatedFacesBySlantAndWeightBeforeLayingOutTheCaption() throws {
            let collection = _Fonts.collection
            let installed = try #require(collection.sources.first { collection.open($0)?.hasGlyph(for: "A") == true })
            var regular = installed
            regular.family = "Transit"
            regular.weight = 400
            regular.italic = false
            var heavy = regular
            heavy.weight = 700
            let fonts = FontCollection(sources: [regular, heavy], defaultFamily: "Transit")
            let regularFace = try #require(fonts.open(regular))
            let heavyFace = try #require(fonts.open(heavy))
            #expect(fonts.face(family: "Unlisted", weight: 400) === regularFace)
            #expect(fonts.fallback(for: "A", weight: 650) === heavyFace)
            #expect(fonts.fallback(for: "A", weight: 650, italic: true) === regularFace)
            let layout = TextLayout.make([
                TextSpan(text: "A\n", face: heavyFace, size: 24, tag: 1),
                TextSpan(text: "A", face: regularFace, size: 14, tag: 2)
            ], fonts: fonts)
            #expect(layout.lines.count == 2)
            var tags = [Int]()
            layout.forEachGlyph { face, _, glyph, _, tag in
                #expect(face === (tag == 1 ? heavyFace : regularFace))
                #expect(glyph == face.glyph(for: "A"))
                tags.append(tag)
            }
            #expect(tags == [1, 2])
        }

        @Test func familySubstitutionRejectsMissingCopiesAndKeepsRequestedSize() throws {
            let family = try #require(UIFont.familyNames.first { !$0.isEmpty && !$0.contains("-") })
            let semibold = try #require(UIFont(name: family + "-DemiBoldItalic", size: 19))
            #expect(semibold._weight == 600 && semibold._italic)
            #expect(UIFont(name: "", size: 19) == nil)
            let missing = "MissingFamilyForCaption"
            let descriptor = CTFontDescriptorCreateWithAttributes([
                kCTFontFamilyNameAttribute as String: missing, kCTFontSizeAttribute as String: 19
            ])
            let resolved = CTFontCreateWithFontDescriptor(descriptor, 0, nil)
            #expect(CTFontGetSize(resolved) == 19)
            #expect(CTFontCopyFamilyName(resolved) != missing)
            #expect(CTFontDescriptorCreateCopyWithFamily(descriptor, missing) == nil)
            #expect(CTFontCreateCopyWithFamily(resolved, 20, nil, missing) == nil)
            let changed = try #require(CTFontDescriptorCreateCopyWithSymbolicTraits(descriptor, .traitBold, .traitBold))
            let bold = CTFontCreateWithFontDescriptor(changed, 0, nil)
            #expect(CTFontGetSymbolicTraits(bold).contains(.traitBold))
            #expect(!CTFontGetSymbolicTraits(resolved).contains(.traitBold))
        }

        @Test func tiledBadgeKeepsCornersAndFillsItsSinglePixelCenter() throws {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let base = UIGraphicsImageRenderer(size: CGSize(width: 3, height: 3), format: format).image { context in
                context.cgContext.setFillColor(UIColor.red.cgColor)
                context.cgContext.fill(CGRect(x: 0, y: 0, width: 3, height: 3))
                context.cgContext.setFillColor(UIColor.blue.cgColor)
                context.cgContext.fill(CGRect(x: 1, y: 1, width: 1, height: 1))
            }
            let cg = try #require(base.cgImage)
            let same = UIImage(cgImage: cg)
            let flipped = UIImage(cgImage: cg, scale: 1, orientation: .down)
            #expect(same.isEqual(base) && !same.isEqual(flipped))
            let empty = UIImage()
            #expect(Set([same, base, flipped, empty]).count == 3)
            let insets = UIEdgeInsets(top: 1, left: 1, bottom: 1, right: 1)
            let badge = base.resizableImage(withCapInsets: insets, resizingMode: .tile)
            let bounds = CGRect(x: 0, y: 0, width: 20, height: 12)
            let result = UIGraphicsImageRenderer(size: bounds.size, format: format).image { _ in badge.draw(in: bounds) }
            let bitmap = try #require(result.cgImage?.bitmap)
            func pixel(_ x: Int, _ y: Int) -> [UInt8] {
                let start = (y * bitmap.width + x) * 4
                return Array(bitmap.pixels[start..<(start + 4)])
            }
            try #require(bitmap.width == 20 && bitmap.height == 12)
            #expect(pixel(0, 0) == pixel(19, 11))
            #expect(pixel(1, 1) == pixel(10, 6))
            #expect(pixel(10, 6) != pixel(0, 0))
        }
    }
}
