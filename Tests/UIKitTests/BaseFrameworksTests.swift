import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit
import Rasterizer
import UIKitPlatform

/// The rows of `bitmap` (top first) that have any ink.
private func inkedRows(_ bitmap: Bitmap) -> [Int] {
    let width = bitmap.width, pixels = bitmap.pixels
    return (0..<bitmap.height).filter { (y: Int) -> Bool in
        (0..<width).contains { (x: Int) -> Bool in pixels[(y * width + x) * 4 + 3] > 0 }
    }
}

/// Code written as for iOS, which must compile unchanged.
private enum IOSStyle {
    static func spacing(at section: NSInteger) -> CGFloat { CGFloat(section) * 2 }

    static func decoded(_ string: NSString) -> NSString {
        CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, string as CFString, "" as NSString) as NSString
    }

    static func version(_ info: [String: Any]) -> String? { info[kCFBundleVersionKey as String] as? String }

    static func lines(_ text: NSAttributedString, in size: CGSize) -> [CTLine] {
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, text.length), path, nil)
        return (CTFrameGetLines(frame) as? [CTLine]) ?? []
    }

    /// The font through a bridged dictionary, looked up by CoreText's key name.
    static func font(of run: CTRun) -> UIFont? {
        let bridged: NSDictionary = CTRunGetAttributes(run) as NSDictionary
        return bridged[kCTFontAttributeName as NSAttributedString.Key] as? UIFont
    }

    /// The font through a string-keyed Swift dictionary.
    static func fontByName(of run: CTRun) -> UIFont? {
        (CTRunGetAttributes(run) as? [String: Any])?[kCTFontAttributeName as String] as? UIFont
    }

    /// Results that iOS code commonly drops: C functions are discardable.
    static func measureForSideEffects(_ line: CTLine) -> CGFloat {
        var ascent: CGFloat = 0
        CTLineGetTypographicBounds(line, &ascent, nil, nil)
        return ascent
    }

    /// A run kept after its line is gone.
    static func firstRun(of text: NSAttributedString) -> CTRun? {
        (CTLineGetGlyphRuns(CTLineCreateWithAttributedString(text)) as? [CTRun])?.first
    }

    static func textLayer(_ text: NSAttributedString, frame: CGRect) -> CATextLayer {
        let layer = CATextLayer()
        layer.frame = frame
        layer.contentsScale = 2
        layer.foregroundColor = UIColor.black.cgColor
        layer.opacity = 0
        layer.string = text
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        layer.add(fade, forKey: "fade")
        layer.opacity = 1
        return layer
    }
}

extension SharedStateTests {
/// The CoreFoundation names, `NSInteger`, CoreText's lines and frames, and `CATextLayer`.
@MainActor @Suite(.serialized) struct BaseFrameworksTests {
    let platform = HeadlessPlatform()

    init() {
        Platforms.current = platform
        _Fonts._collection = nil
    }

    private let font = UIFont.systemFont(ofSize: 17)
    private var sentence: NSAttributedString {
        NSAttributedString(string: "The quick brown fox jumps over the lazy dog", attributes: [.font: font, .foregroundColor: UIColor.black])
    }

    @Test func coreFoundationNamesAndNSInteger() {
        #expect(IOSStyle.spacing(at: 3) == 6)
        let n: NSUInteger = 4
        #expect(n == UInt(4))
        #expect(IOSStyle.decoded("a%20b%2Fc") == "a b/c")
        // Escapes to keep stay escaped; nil keeps them all; invalid UTF-8 gives nil.
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "a%20b%2Fc", "/") == "a b%2Fc")
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "a%20b", nil) == "a%20b")
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "%FF", "") == nil)
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "100%", "") == "100%")
        // A sign isn't a hex digit: such escapes stay as they are.
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "x%+5y%-1z", "") == "x%+5y%-1z")
        #expect(CFURLCreateStringByReplacingPercentEscapes(kCFAllocatorDefault, "%4a%4A", "") == "JJ")
        #expect(IOSStyle.version(["CFBundleVersion": "42"]) == "42")
        let range = CFRangeMake(2, 5)
        #expect(range.location == 2 && range.length == 5)
        #expect(CFRange() == CFRange(location: 0, length: 0))
    }

    /// A gray color's red, green and blue are all its gray: `CGColor.black` (gray 0, alpha 1) draws black, as a
    /// layer's default shadow color does, not blue.
    @Test func grayColorsGiveTheirGrayToEveryChannel() throws {
        #expect(CGColor.black.rgba == (0, 0, 0, 1))
        #expect(CGColor(gray: 0.5, alpha: 0.25).rgba == (0.5, 0.5, 0.5, 0.25))
        #expect(CGColor.black.copy(alpha: 0.1)?.components == [0, 0, 0, 0.1])
        let shadow = try #require(CALayer().shadowColor)
        #expect(shadow.rgba == (0, 0, 0, 1))
    }

    @Test func framesetterBreaksLinesLikeLabels() throws {
        let text = sentence
        let lines = IOSStyle.lines(text, in: CGSize(width: 120, height: 1000))
        #expect(lines.count > 1)
        // The lines cover the string, in order and without gaps.
        var next = 0
        for line in lines {
            let range = CTLineGetStringRange(line)
            #expect(range.location == next)
            next = range.location + range.length
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            #expect(width > 0 && width <= 120.5)
            #expect(abs(ascent - font.ascender) < 0.5 && abs(descent + font.descender) < 0.5)
            let runs = try #require(CTLineGetGlyphRuns(line) as? [CTRun])
            #expect(runs.count == 1)
            #expect(IOSStyle.font(of: runs[0]) === font)
            #expect(CTRunGetStringRange(runs[0]).length == range.length)
        }
        #expect(next == text.length)
        // The same breaks as a label's text layout.
        let label = UILabel()
        label.numberOfLines = 0
        label.attributedText = text
        let fitted = label.sizeThatFits(CGSize(width: 120, height: 1000))
        #expect(abs(fitted.height - CGFloat(lines.count) * font.lineHeight) < 2)
    }

    @Test func frameOriginsFitAndSuggestedSize() {
        let text = sentence
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        // Only the lines that fit: two lines' height holds two.
        let path = CGPath(rect: CGRect(x: 10, y: 20, width: 120, height: font.lineHeight * 2 + 1), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
        let lines = CTFrameGetLines(frame) as! [CTLine]
        #expect(lines.count == 2)
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), &origins)
        // Baselines with y up from the bottom of the box: the first line is highest.
        #expect(origins[0].y > origins[1].y)
        #expect(abs(origins[0].y - (font.lineHeight * 2 + 1 - font.ascender)) < 1)
        let visible = CTFrameGetVisibleStringRange(frame)
        #expect(visible.location == 0 && visible.length < text.length)

        var fit = CFRange()
        let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(), nil, CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude), &fit)
        #expect(fit.length == text.length)
        let bounding = text.boundingRect(with: CGSize(width: 120, height: 1000), options: .usesLineFragmentOrigin, context: nil)
        #expect(abs(size.height - bounding.height) < 2)
        #expect(size.width <= 120.5)
    }

    @Test func runsSplitAtAttributeChangesAndLinesMeasure() throws {
        let bold = UIFont.boldSystemFont(ofSize: 20)
        let text = NSMutableAttributedString(string: "Hello ", attributes: [.font: font])
        text.append(NSAttributedString(string: "world", attributes: [.font: bold]))
        let line = CTLineCreateWithAttributedString(text)
        let runs = try #require(CTLineGetGlyphRuns(line) as? [CTRun])
        #expect(runs.count == 2)
        #expect(IOSStyle.font(of: runs[1]) === bold)
        var ascent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, nil, nil)
        #expect(abs(CGFloat(width) - text.size().width) < 1)
        #expect(abs(ascent - bold.ascender) < 0.5)
        let first = CTRunGetTypographicBounds(runs[0], CFRange(), nil, nil, nil)
        let second = CTRunGetTypographicBounds(runs[1], CFRange(), nil, nil, nil)
        #expect(abs(first + second - width) < 1)
        // Carets: the start is at 0 and the boundary between the runs where the first run ends.
        #expect(CTLineGetOffsetForStringIndex(line, 0, nil) == 0)
        #expect(abs(CTLineGetOffsetForStringIndex(line, 6, nil) - CGFloat(first)) < 1)
        #expect(CTLineGetStringIndexForPosition(line, CGPoint(x: CGFloat(first) + 0.5, y: 0)) == 6)
        #expect(CTLineGetGlyphCount(line) == 11)
    }

    @Test func runsOutliveTheirLineAndHaveStringKeyedAttributes() throws {
        let text = NSAttributedString(string: "Measured", attributes: [.font: font])
        let run = try #require(IOSStyle.firstRun(of: text))
        let whole = CTRunGetTypographicBounds(run, CFRange(), nil, nil, nil)
        let part = CTRunGetTypographicBounds(run, CFRangeMake(0, 4), nil, nil, nil)
        #expect(part > 0 && part < whole)
        #expect(IOSStyle.fontByName(of: run) === font)
        #expect(IOSStyle.font(of: run) === font)
        #expect(abs(IOSStyle.measureForSideEffects(CTLineCreateWithAttributedString(text)) - font.ascender) < 0.5)
    }

    @Test func lineDrawsUprightAtTheTextPosition() throws {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Hg", attributes: [.font: font, .foregroundColor: UIColor.black]))
        let ctx = try #require(CGContext(data: nil, width: 60, height: 60, bitsPerComponent: 8, bytesPerRow: 240,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
        // A bitmap context's user space has y up: a baseline 20 points from the bottom.
        ctx.textPosition = CGPoint(x: 4, y: 20)
        CTLineDraw(line, ctx)
        let rows = inkedRows(try #require(ctx.makeImage()).bitmap)
        let baselineRow = 60 - 20
        #expect(!rows.isEmpty)
        // The capital rises above the baseline and the descender drops a little below it.
        #expect(rows.first! < baselineRow - 8)
        #expect(rows.last! > baselineRow && rows.last! < baselineRow + 8)
    }

    @Test func textLayerDefaultsAndKeyValueCoding() {
        let layer = CATextLayer()
        #expect(layer.fontSize == 36)
        #expect(layer.foregroundColor == CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        #expect(layer.alignmentMode == .natural && layer.truncationMode == .none && !layer.isWrapped)
        layer.setValue(20, forKey: "fontSize")
        layer.setValue("center", forKey: "alignmentMode")
        layer.setValue("Hi", forKey: "string")
        #expect(layer.fontSize == 20 && layer.alignmentMode == .center)
        #expect(layer.value(forKey: "string") as? String == "Hi")
        let copy = CATextLayer(layer: layer)
        #expect(copy.fontSize == 20 && copy.string as? String == "Hi")
    }

    @Test func textLayerDrawsItsStringIntoItsContents() throws {
        _UIKitTextEngine.install()
        let layer = CATextLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 60)
        layer.fontSize = 20
        layer.foregroundColor = UIColor.red.cgColor
        #expect(layer._renderNode(at: CACurrentMediaTime())?.contents == nil)
        layer.string = "Hello"
        let contents = try #require(layer._renderNode(at: CACurrentMediaTime())?.contents)
        let bitmap = contents.texture.bitmap
        #expect(bitmap.width == 200 && bitmap.height == 60)
        let rows = inkedRows(bitmap)
        #expect(!rows.isEmpty && rows.last! < 30)
        // Red ink: the plain string takes the layer's color.
        let inked = stride(from: 0, to: bitmap.pixels.count, by: 4).first { bitmap.pixels[$0 + 3] > 200 }
        let i = try #require(inked)
        #expect(bitmap.pixels[i] > 200 && bitmap.pixels[i + 1] < 60)
        // The same contents until something changes.
        #expect(layer._renderNode(at: CACurrentMediaTime())?.contents?.texture.id == contents.texture.id)
        layer.fontSize = 30
        #expect(layer._renderNode(at: CACurrentMediaTime())?.contents?.texture.id != contents.texture.id)
    }

    @Test func textLayerWrapsAlignsAndTruncates() throws {
        _UIKitTextEngine.install()
        func ink(_ configure: (CATextLayer) -> Void) throws -> (rows: [Int], columns: [Int]) {
            let layer = CATextLayer()
            layer.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            layer.fontSize = 16
            layer.string = "one two three four five six"
            configure(layer)
            let bitmap = try #require(layer._renderNode(at: CACurrentMediaTime())?.contents).texture.bitmap
            let width = bitmap.width, pixels = bitmap.pixels
            let columns = (0..<width).filter { (x: Int) -> Bool in
                (0..<bitmap.height).contains { (y: Int) -> Bool in pixels[(y * width + x) * 4 + 3] > 0 }
            }
            return (inkedRows(bitmap), columns)
        }
        let single = try ink { _ in }
        let wrapped = try ink { $0.isWrapped = true }
        #expect(wrapped.rows.last! > single.rows.last! + 10)
        let limited = try ink {
            $0.font = "MissingTextLayerFamily"
            $0.isWrapped = true
            $0.truncationMode = .end
            $0.bounds.size.height = 25
        }
        #expect(!limited.rows.isEmpty && limited.rows.count < wrapped.rows.count)
        let fitting = try ink {
            $0.isWrapped = true
            $0.truncationMode = .end
        }
        #expect(fitting.rows == wrapped.rows && fitting.columns == wrapped.columns)
        let centered = try ink { $0.string = "Hi"; $0.alignmentMode = .center }
        let left = try ink { $0.string = "Hi" }
        #expect(centered.columns.first! > left.columns.first! + 20)
        // Truncated at the width: the ellipsis keeps the line inside the bounds.
        let truncated = try ink { $0.truncationMode = .end }
        #expect(truncated.columns.last! < 100)
        #expect(truncated.rows == single.rows || truncated.rows.count <= single.rows.count + 2)
    }

    @Test func textLayerWithAnAttributedStringAndRenderInContext() throws {
        let text = NSAttributedString(string: "Fade", attributes: [.font: font, .foregroundColor: UIColor.blue])
        let layer = IOSStyle.textLayer(text, frame: CGRect(x: 0, y: 0, width: 100, height: 30))
        #expect(layer.animation(forKey: "fade") != nil)
        let ctx = try #require(CGContext(data: nil, width: 100, height: 30, bitsPerComponent: 8, bytesPerRow: 400,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
        // UIKit's drawing orientation: y down from the top.
        ctx.translateBy(x: 0, y: 30)
        ctx.scaleBy(x: 1, y: -1)
        layer.render(in: ctx)
        let bitmap = try #require(ctx.makeImage()).bitmap
        let rows = inkedRows(bitmap)
        #expect(!rows.isEmpty && rows.first! < 10)
        // The attributed string's own color, not the layer's.
        let i = try #require(stride(from: 0, to: bitmap.pixels.count, by: 4).first { bitmap.pixels[$0 + 3] > 200 })
        #expect(bitmap.pixels[i + 2] > 200 && bitmap.pixels[i] < 60)
    }
}
}
