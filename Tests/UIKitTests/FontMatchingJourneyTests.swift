import Foundation
import CoreText
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FontMatchingJourneyTests {
        init() { useTestFonts() }

        @Test func collectionAndDescriptorCopiesPreserveFontMetadata() throws {
            let font = CTFontCreateWithName("Roboto", 16, nil)
            let duplicate = CTFontCreateWithName("Roboto", 16, nil)
            #expect(font.isEqual(duplicate) && font.hash == duplicate.hash)
            #expect(!CTFontCopySupportedLanguages(font).isEmpty)
            let cascade = CTFontCopyDefaultCascadeListForLanguages(font, ["en"])
            #expect(cascade?.allSatisfy { $0 is CTFontDescriptor } != false)
            let features = CTFontCopyFeatures(font)
            #expect(features?.isEmpty != true && CTFontCopyFeatureSettings(font) == nil)
            let base = CTFontCopyFontDescriptor(font)
            let variation = CTFontDescriptorCreateCopyWithVariation(base, 0x77676874, 500)
            let withFeature = CTFontDescriptorCreateCopyWithFeature(variation, 1, 2)
            let attributes = CTFontDescriptorCopyAttributes(withFeature)
            #expect(attributes[kCTFontFeatureSettingsAttribute as String] != nil)
            #expect(attributes[kCTFontVariationAttribute as String] != nil)
            let varied = CTFontCreateWithFontDescriptor(withFeature, 16, nil)
            #expect(CTFontCopyVariation(varied) != nil && CTFontCopyFeatureSettings(varied)?.count == 1)
            #expect(CTFontCopyVariationAxes(varied)?.isEmpty != true)
            let collection = CTFontCollectionCreateFromAvailableFonts(nil)
            let clone = CTFontCollectionCreateCopyWithFontDescriptors(collection, nil, nil)
            #expect(collection.isEqual(clone) && clone.hash == collection.hash)
            let matches = CTFontCollectionCreateMatchingFontDescriptorsWithOptions(clone, nil)
            let names = CTFontCollectionCopyFontAttributes(clone, NSSet(object: kCTFontFamilyNameAttribute), [])
            #expect(!names.isEmpty && matches?.count == names.count)
            #expect(!CTFontManagerCopyAvailablePostScriptNames().isEmpty)
            #expect(CTFontManagerCreateFontDescriptorsFromData(Data([0]) as NSData).isEmpty)
        }

        @Test func registrationErrorsAreDeliveredForEachMissingFile() async {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ttf")
            let descriptor = CTFontDescriptorCreateWithNameAndSize("MissingFixture", 18)
            var failures: [Int] = []
            let callback: ([Any], Bool) -> Bool = { errors, done in
                if done { failures.append(errors.count) }
                return true
            }
            CTFontManagerRegisterFontURLs([url], .process, true, callback)
            CTFontManagerUnregisterFontURLs([url], .process, callback)
            CTFontManagerRegisterFontDescriptors([descriptor], .process, true, callback)
            CTFontManagerUnregisterFontDescriptors([descriptor], .process, callback)
            #expect(failures == [1, 1, 1, 1])
            #expect(!CTFontManagerRegisterFontsForURLs([url], .process, nil))
            #expect(!CTFontManagerUnregisterFontsForURLs([url], .process, nil))
            let missing: Int = await withCheckedContinuation { completion in
                CTFontManagerRequestFonts([descriptor]) { completion.resume(returning: $0.count) }
            }
            #expect(missing == 1)
            await withCheckedContinuation { done in
                let accepted = CTFontDescriptorMatchFontDescriptorsWithProgressHandler([descriptor], nil) { state, _ in
                    if state == .didFinish { done.resume() }
                    return true
                }
                #expect(accepted)
            }
        }

        private struct EmptyImage: CTAdaptiveImageProviding {
            func image(forProposedSize proposedSize: CGSize, scaleFactor: CGFloat,
                       imageOffset: UnsafeMutablePointer<CGPoint>, imageSize: UnsafeMutablePointer<CGSize>) -> CGImage? {
                imageOffset.pointee = .zero
                imageSize.pointee = proposedSize
                return nil
            }
        }

        @Test func annotatedRunAndFrameDrawInTheSameContext() throws {
            let font = CTFontCreateWithName("Roboto", 14, nil)
            let label = NSAttributedString(string: "Label", attributes: [.font: UIFont.systemFont(ofSize: 14)])
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: 110, height: 50), transform: nil)
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(label), CFRange(), path, nil)
            let line = try #require(CTFrameGetLines(frame).first as? CTLine)
            let run = try #require(CTLineGetGlyphRuns(line).first as? CTRun)
            #expect(CTFrameGetPath(frame).boundingBox == path.boundingBox && CTFrameGetStringRange(frame).location == 0)
            #expect(CTLineGetPenOffsetForFlush(line, 0.5, 110) > 0)
            let box = CTFontGetTypographicBoundsForAdaptiveImageProvider(font, EmptyImage())
            #expect(box.width > 0 && box.width == box.height)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 110, height: 50)).image { context in
                CTFrameDraw(frame, context.cgContext)
                CTRunDraw(run, context.cgContext, CFRange())
                CTFontDrawImageFromAdaptiveImageProviderAtPoint(font, EmptyImage(), .zero, context.cgContext)
            }
            #expect(image.cgImage != nil)
            let glyph = try #require(CTGlyphInfoCreateWithGlyph(1, font, "a"))
            #expect(CTGlyphInfoGetCharacterCollection(glyph) == .identityMapping)
            if let name = CTGlyphInfoGetGlyphName(glyph) {
                #expect(CTGlyphInfoCreateWithGlyphName(name, font, "a") != nil)
            }
            #expect(CTGlyphInfoCreateWithGlyphName("missing-glyph-name", font, "a") == nil)
        }

        @Test func paragraphMetadataRubyAndRunRefCon() throws {
            let tab = CTTextTabCreate(.left, 18, nil)
            #expect(CTTextTabGetOptions(tab) == nil && Set([tab, tab]).count == 1)
            let paragraph = CTParagraphStyleCreate(nil, 0)
            #expect(Set([paragraph, paragraph]).count == 1)
            var parts = Array<Unmanaged<NSString>?>(repeating: nil, count: Int(CTRubyPosition.count.rawValue))
            let ruby = CTRubyAnnotationCreate(.center, .auto, 0.5, &parts)
            let copy = CTRubyAnnotationCreateCopy(ruby)
            #expect(CTRubyAnnotationGetAlignment(copy) == .center && CTRubyAnnotationGetOverhang(copy) == .auto)
            var callbacks = CTRunDelegateCallbacks(version: kCTRunDelegateVersion1, dealloc: { _ in },
                                                    getAscent: { _ in 8 }, getDescent: { _ in 2 }, getWidth: { _ in 12 })
            var width = 12
            try withUnsafeMutablePointer(to: &width) { ref in
                let delegate = try #require(CTRunDelegateCreate(&callbacks, ref))
                #expect(CTRunDelegateGetRefCon(delegate) == UnsafeMutableRawPointer(ref))
            }
            let keys = [kCTLigatureAttributeName, kCTUnderlineStyleAttributeName, kCTUnderlineColorAttributeName,
                        kCTStrokeWidthAttributeName, kCTStrokeColorAttributeName, kCTBaselineOffsetAttributeName]
            #expect(Set(keys).count == keys.count)
            #expect(CTFontStylisticClass(rawValue: 0).isEmpty && CTUnderlineStyle(rawValue: 0).isEmpty)
            #expect(CTUnderlineStyleModifiers(rawValue: 0).isEmpty)
            let heights: [AttributedString.LineHeight] = [.variable, .tight, .leading(increase: 3)]
            #expect(heights[0] != heights[1] && heights[1] != heights[2])
        }
    }
}
