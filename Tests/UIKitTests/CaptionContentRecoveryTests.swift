@testable import CoreText
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct CaptionContentRecoveryTests {
        init() { useTestFonts() }

        @Test func coreTextTabsAndColorCarriersDrawWithoutRewritingSource() throws {
            let previous = _CTTextEngines.current
            _CTTextEngines.current = _UIKitTextEngine.shared
            defer { _CTTextEngines.current = previous }
            var stops: [Any] = [CTTextTabCreate(.left, 75, nil), CTTextTabCreate(.right, 165, nil)]
            let style = withUnsafePointer(to: &stops) { pointer in
                var setting = CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<[Any]>.size,
                                                       value: UnsafeRawPointer(pointer))
                return CTParagraphStyleCreate(&setting, 1)
            }
            let normalized = _UIKitTextEngine.paragraphStyle(style)
            #expect(normalized.tabStops.map(\.location) == [75, 165])
            #expect(normalized.tabStops.map(\.alignment) == [.left, .right])
            let font = CTFont(.system, size: 16)
            let key = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
            let text = NSMutableAttributedString(string: "Gate\tEast\t4", attributes: [
                .font: font, .paragraphStyle: style, key: UIColor.red
            ])
            text.addAttribute(key, value: UIColor.blue.cgColor, range: NSRange(location: 10, length: 1))
            let line = CTLineCreateWithAttributedString(text)
            #expect(abs(CTLineGetOffsetForStringIndex(line, 5, nil) - 75) < 1)
            let runs = CTLineGetGlyphRuns(line).compactMap { $0 as? CTRun }
            try #require(runs.count == 2)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 195, height: 60)).image { context in
                context.cgContext.textPosition = CGPoint(x: 8, y: 35)
                for run in runs { CTRunDraw(run, context.cgContext, CFRange()) }
            }
            let pixels = try #require(image.cgImage?.bitmap.pixels)
            #expect(pixels.contains { $0 > 0 })
            #expect(text.attribute(.font, at: 0, effectiveRange: nil) as? CTFont === font)
            #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
        }

        @Test func clippingWithoutTokenAndRecoveringFromAnUndersizedFrame() throws {
            let text = NSAttributedString(string: "Evening service to Harbor Junction", attributes: [
                .font: UIFont.systemFont(ofSize: 16)
            ])
            let setter = CTFramesetterCreateWithAttributedString(text)
            let range = CFRange(location: 8, length: text.length - 8)
            var fit = CFRange()
            let tooSmall = CTFramesetterSuggestFrameSizeWithConstraints(setter, range, nil,
                CGSize(width: 110, height: 1), &fit)
            #expect(tooSmall == .zero)
            #expect(fit.location == 8 && fit.length == 0)
            let actual = CTFramesetterSuggestFrameSizeWithConstraints(setter, range, nil,
                CGSize(width: 110, height: 250), &fit)
            #expect(actual.height > 1 && fit.length == range.length)
            let line = CTLineCreateWithAttributedString(text)
            let limit = CTLineGetTypographicBounds(line, nil, nil, nil) / 2
            let start = try #require(CTLineCreateTruncatedLine(line, limit, .start, nil))
            let end = try #require(CTLineCreateTruncatedLine(line, limit, .end, nil))
            #expect(!start.string.string.isEmpty && text.string.hasSuffix(start.string.string))
            #expect(!end.string.string.isEmpty && text.string.hasPrefix(end.string.string))
            #expect(start.string.length < text.length && end.string.length < text.length)
            let ruby = CTRubyAnnotationCreateWithAttributes(.center, .auto, .before, "port", [:])
            #expect(CTRubyAnnotationGetTextForPosition(ruby, .before) == "port")
            #expect(CTRubyAnnotationGetSizeFactor(ruby) == 0.5)
        }

        @Test func wrappedTextOnlyTruncatesWhenTheLastLineDoesNotFit() throws {
            let engine = _UIKitTextEngine.shared
            let attrs = engine.attributes(font: "MissingFixtureFace-900", fontSize: 14, color: UIColor.blue.cgColor)
            #expect((attrs[.font] as? UIFont)?.pointSize == 14)
            let text = NSAttributedString(string: "Find the steps near the entrance to the park", attributes: attrs)
            func render(height: CGFloat, truncation: Int) throws -> Data {
                let style = _CTTextBoxStyle(wrapped: true, truncation: truncation, alignment: 1)
                let bounds = CGRect(x: 0, y: 0, width: 105, height: height)
                let output = UIGraphicsImageRenderer(size: bounds.size).image { context in
                    engine.drawText(text, in: bounds, style: style, in: context.cgContext)
                }
                return try #require(output.pngData())
            }
            let full = try render(height: 180, truncation: 0)
            let fitting = try render(height: 180, truncation: 2)
            #expect(full == fitting)
            let clipped = try render(height: 25, truncation: 0)
            let shortened = try render(height: 25, truncation: 2)
            #expect(clipped != shortened)
            var spec = _CTFontSpec.system(size: 19)
            spec.textStyle = UIFont.TextStyle.headline.rawValue
            let styled = try #require(engine.font(for: spec) as? UIFont)
            #expect(styled._textStyle == .headline && styled.pointSize == 19)
        }
    }
}
