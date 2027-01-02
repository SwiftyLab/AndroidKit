import CoreText
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct FontTypesetterJourneyTests {
        init() {
            Platforms.current = HeadlessPlatform()
            _Fonts._collection = nil
        }

        private var family: String {
            let families = _Fonts.collection.families
            return families.contains("Roboto") ? "Roboto" : families.sorted().first ?? "Roboto"
        }

        @Test func equalFacesShareAHashButDifferentSizesAreDistinct() {
            let face = CTFontCreateWithName(family, 20, nil)
            let equivalent = CTFontCreateWithName(family, 20, nil)
            #expect(face.isEqual(equivalent))
            #expect(face.hash == equivalent.hash)
            #expect(!face.isEqual(CTFontCreateWithName(family, 24, nil)))
        }

        @Test func typeIdentifiersAreDistinct() {
            let ids = [CTFontGetTypeID(), CTLineGetTypeID(), CTRunGetTypeID(), CTFontDescriptorGetTypeID(),
                       CTFontCollectionGetTypeID(), CTFramesetterGetTypeID(), CTFrameGetTypeID(),
                       CTTypesetterGetTypeID(), CTParagraphStyleGetTypeID(), CTGlyphInfoGetTypeID(),
                       CTRunDelegateGetTypeID(), CTTextTabGetTypeID(), CTRubyAnnotationGetTypeID()]
            #expect(Set(ids).count == ids.count)
            #expect(!ids.contains(0))
            #expect(CTGetCoreTextVersion() > 0)
        }

        @Test func legacyFontSelectorsKeepTheirRawValues() {
            let roles: [CTFontUIFontType] = [
                .kCTFontUserFontType, .kCTFontUserFixedPitchFontType, .kCTFontSystemFontType,
                .kCTFontEmphasizedSystemFontType, .kCTFontSmallSystemFontType, .kCTFontSmallEmphasizedSystemFontType,
                .kCTFontMiniSystemFontType, .kCTFontMiniEmphasizedSystemFontType, .kCTFontViewsFontType,
                .kCTFontApplicationFontType, .kCTFontLabelFontType, .kCTFontMenuTitleFontType,
                .kCTFontMenuItemFontType, .kCTFontMenuItemMarkFontType, .kCTFontMenuItemCmdKeyFontType,
                .kCTFontWindowTitleFontType, .kCTFontPushButtonFontType, .kCTFontUtilityWindowTitleFontType,
                .kCTFontAlertHeaderFontType, .kCTFontSystemDetailFontType, .kCTFontEmphasizedSystemDetailFontType,
                .kCTFontToolbarFontType, .kCTFontSmallToolbarFontType, .kCTFontMessageFontType,
                .kCTFontPaletteFontType, .kCTFontToolTipFontType, .kCTFontControlContentFontType
            ]
            #expect(CTFontUIFontType.kCTFontNoFontType.rawValue == UInt32.max)
            for (index, role) in roles.enumerated() {
                #expect(role.rawValue == UInt32(index))
                #expect(CTFontGetUIFontType(CTFont(role, size: 15)) == role)
            }
            let mappings: [CTCharacterCollection] = [
                .kCTIdentityMappingCharacterCollection, .kCTAdobeCNS1CharacterCollection, .kCTAdobeGB1CharacterCollection,
                .kCTAdobeJapan1CharacterCollection, .kCTAdobeJapan2CharacterCollection, .kCTAdobeKorea1CharacterCollection
            ]
            #expect(mappings.map(\.rawValue) == [0, 1, 2, 3, 4, 5])
            let orientations: [CTFontOrientation] = [
                .kCTFontDefaultOrientation, .kCTFontHorizontalOrientation, .kCTFontVerticalOrientation
            ]
            #expect(orientations == [.default, .horizontal, .vertical])
            let alignments: [CTTextAlignment] = [
                .kCTLeftTextAlignment, .kCTRightTextAlignment, .kCTCenterTextAlignment,
                .kCTJustifiedTextAlignment, .kCTNaturalTextAlignment
            ]
            #expect(alignments == [.left, .right, .center, .justified, .natural])
            #expect(CTFontManagerScope.user == .persistent)
        }

        @Test func descriptorCopiesPreserveFamilyAndKeepChangesLocal() throws {
            let font = CTFontCreateWithNameAndOptions(family, 18, nil, [])
            let descriptor = CTFontCopyFontDescriptor(font)
            let copy = CTFontDescriptorCreateCopyWithAttributes(descriptor, [:])
            #expect(copy.isEqual(descriptor))
            #expect(copy.hash == descriptor.hash)
            let renamed = try #require(CTFontDescriptorCreateCopyWithFamily(copy, family))
            #expect(CTFontDescriptorCopyLocalizedAttribute(renamed, kCTFontFamilyNameAttribute, nil) as? String == family)
            let resized = CTFontCreateWithFontDescriptorAndOptions(renamed, 22, nil, [])
            #expect(CTFontGetSize(resized) == 22)
            #expect(CTFontGetSize(CTFont(descriptor, size: 14)) == 14)
            let matrix = CGAffineTransform(scaleX: 1.5, y: 2)
            #expect(CTFontGetMatrix(CTFont(family, transform: matrix)) == matrix)
            #expect(CTFontGetMatrix(CTFont(descriptor, transform: matrix)) == matrix)
            let larger = CTFontCreateCopyWithAttributes(font, 24, nil, nil)
            #expect(CTFontGetSize(larger) == 24 && CTFontGetSize(font) == 18)
            let bold = try #require(CTFontCreateCopyWithSymbolicTraits(font, 0, nil, .traitBold, .traitBold))
            #expect(CTFontGetSymbolicTraits(bold).contains(.traitBold))
            let restored = try #require(CTFontCreateCopyWithFamily(font, 0, nil, family))
            #expect(CTFontCopyFamilyName(restored) == family)
            #expect(CTFontCopyAttribute(font, kCTFontFamilyNameAttribute) as? String == family)
            #expect(CTFontCopyDisplayName(font) == CTFontCopyFullName(font))
            #expect(CTFontCopyLocalizedName(font, kCTFontFamilyNameKey, nil) != nil)
            #expect(CTFontCopyName(font, kCTFontFamilyNameKey) != nil)
            let style = try #require(CTFontCopyName(font, kCTFontStyleNameKey))
            #expect(style == CTFontCopyName(font, kCTFontSubFamilyNameKey))
            #expect(CTFontGetBoundingBox(font).width > 0)
            #expect(CTFontGetLeading(font).isFinite && CTFontGetSlantAngle(font).isFinite)
            #expect(CTFontGetStringEncoding(font) == 0x0100)
        }

        @Test func indentationAndClusterWidthsAgreeWithRunBuffers() throws {
            let previousEngine = _CTTextEngines.current
            _UIKitTextEngine.install()
            defer { _CTTextEngines.current = previousEngine }
            let font = CTFontCreateWithName(family, 20, nil)
            let range = CFRange(location: 0, length: 5)
            let fallback = CTFontCreateForString(font, "Hello", range)
            let english = CTFontCreateForStringWithLanguage(font, "Hello", range, "en")
            #expect(fallback.isEqual(english))
            #expect(fallback.hash == english.hash)
            #expect(CTFontGetSize(CTFont(font: font, string: "Hello", range: range)) == 20)
            #expect(CTFontGetSize(CTFont(font: font, string: "Hello", range: range, language: "en")) == 20)
            let text = NSAttributedString(string: "Hello world", attributes: [.font: font])
            let setter = try #require(CTTypesetterCreateWithAttributedStringAndOptions(text, [:]))
            #expect(CTTypesetterSuggestLineBreakWithOffset(setter, 0, 80, 20) == CTTypesetterSuggestLineBreak(setter, 0, 60))
            #expect(CTTypesetterSuggestClusterBreakWithOffset(setter, 0, 80, 20) == CTTypesetterSuggestClusterBreak(setter, 0, 60))
            let line = CTTypesetterCreateLineWithOffset(setter, range, 20)
            let run = try #require((CTLineGetGlyphRuns(line) as? [CTRun])?.first)
            #expect(CTRunGetTextMatrix(run) == .identity)
            let count = CTRunGetGlyphCount(run)
            try #require(count == 5)
            var advances = Array(repeating: CGSize.zero, count: count)
            var origins = Array(repeating: CGPoint.zero, count: count)
            CTRunGetBaseAdvancesAndOrigins(run, range, &advances, &origins)
            let widths = try #require(CTRunGetAdvancesPtr(run))
            let points = try #require(CTRunGetPositionsPtr(run))
            let indices = try #require(CTRunGetStringIndicesPtr(run))
            var pen: CGFloat = 0
            for index in 0..<count {
                #expect(widths[index] == advances[index])
                #expect(points[index] == CGPoint(x: pen + origins[index].x, y: origins[index].y))
                #expect(indices[index] == index)
                pen += advances[index].width
            }
            let glyphs = try #require(CTRunGetGlyphsPtr(run))
            let bounds = CTFontGetOpticalBoundsForGlyphs(font, glyphs, nil, count, 0)
            #expect(bounds.width > 0 && bounds.height > 0)
            CTFontGetVerticalTranslationsForGlyphs(font, glyphs, &advances, count)
            #expect(advances.allSatisfy { $0.width.isFinite && $0.height.isFinite })
            #expect(CTFontGetLigatureCaretPositions(font, glyphs[0], nil, 0) == 0)
        }
    }
}
