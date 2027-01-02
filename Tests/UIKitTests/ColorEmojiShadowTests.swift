import Foundation
import Rasterizer
import Testing
import TextEngine
@testable import UIKit

/// Android's color emoji font, copied to `build/fonts` by `make test-fonts`. Tests skip without it.
private let emojiFontPath = [ProcessInfo.processInfo.environment["TEXTENGINE_EMOJI_FONT"], "build/fonts/NotoColorEmoji.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }

/// Text shadows (`NSShadow`) fall under color glyphs too, shaped by the glyph's alpha.
@Suite struct ColorEmojiShadowTests {
    /// Draws a waving hand at 40 points into a 100×120 context with UIKit's y-down coordinates.
    private func draw(shadow: NSShadow?) throws -> Bitmap {
        let face = try #require(FontFace(path: emojiFontPath ?? ""))
        let layout = TextLayout.make([TextSpan(text: "\u{1F44B}", face: face, size: 40, tag: 0)])
        let style = _TextStyle(color: .black, backgroundColor: nil, underline: false, strikethrough: false, shadow: shadow)
        let ctx = CGContext(bitmap: Bitmap(width: 100, height: 120))
        ctx.translateBy(x: 0, y: 120)
        ctx.scaleBy(x: 1, y: -1)
        _Text.draw(_TextBlock(layout: layout, styles: [style]), at: CGPoint(x: 10, y: 10), in: ctx)
        return ctx.bitmap
    }

    /// Pixels that are clearly the shadow's red, not the emoji's colors.
    private func redPixels(_ b: Bitmap, rows: Range<Int>) -> Int {
        var count = 0
        for y in rows {
            for x in 0..<b.width {
                let i = (y * b.width + x) * 4
                if b.pixels[i] > 200 && b.pixels[i + 1] < 40 && b.pixels[i + 2] < 40 && b.pixels[i + 3] > 200 { count += 1 }
            }
        }
        return count
    }

    @Test(.enabled(if: emojiFontPath != nil))
    func adjacentColorRunsCastSeparateShadows() throws {
        let face = try #require(FontFace(path: emojiFontPath ?? ""))
        let layout = TextLayout.make([0, 1].map { TextSpan(text: "\u{1F44B}", face: face, size: 32, tag: $0) })
        let styles = [45, 95].map { offset -> _TextStyle in
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.red
            shadow.shadowOffset = CGSize(width: 0, height: CGFloat(offset))
            return _TextStyle(color: .black, backgroundColor: nil, underline: false, strikethrough: false, shadow: shadow)
        }
        let ctx = CGContext(bitmap: Bitmap(width: 120, height: 160))
        ctx.translateBy(x: 0, y: 160)
        ctx.scaleBy(x: 1, y: -1)
        _Text.draw(_TextBlock(layout: layout, styles: styles), at: CGPoint(x: 5, y: 5), in: ctx)
        #expect(redPixels(ctx.bitmap, rows: 50..<95) > 100)
        #expect(redPixels(ctx.bitmap, rows: 100..<155) > 100)
    }

    @Test(.enabled(if: emojiFontPath != nil))
    func colorGlyphsCastTheTextShadow() throws {
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.red
        shadow.shadowOffset = CGSize(width: 0, height: 50)
        let plain = try draw(shadow: nil), shadowed = try draw(shadow: shadow)
        // The emoji sits in rows 10..<60; its shadow lands 50 rows lower, below it.
        #expect(redPixels(plain, rows: 62..<120) == 0)
        #expect(redPixels(shadowed, rows: 62..<120) > 300)
        // The glyph itself is drawn over its shadow, unchanged.
        #expect(Array(plain.pixels[0..<(100 * 55 * 4)]) == Array(shadowed.pixels[0..<(100 * 55 * 4)]))
    }

    @Test(.enabled(if: emojiFontPath != nil))
    func notoEmojiDoesNotDependOnTheTextColor() throws {
        // Noto Color Emoji has no foreground paints, so it's rendered once whatever the text color.
        let face = try #require(FontFace(path: emojiFontPath ?? ""))
        let glyph = face.glyph(for: "\u{1F44B}")
        let black = face.image(glyph: glyph, pixelSize: 40)
        let red = face.image(glyph: glyph, pixelSize: 40, foreground: Rasterizer.Color(r: 1, g: 0, b: 0, a: 1))
        #expect(!black.usesForeground)
        #expect(black.color?.pixels == red.color?.pixels)
    }
}
