import Foundation
import Rasterizer
import Testing
@testable import TextEngine

/// COLR `foreground` paints take the text color, cached per color. Tested on a tiny COLRv0 font made here:
/// 'A' is a red square (palette color 0) with a smaller square in the foreground color (palette index 0xFFFF)
/// on top, so no font file is needed.
@Suite struct ColorGlyphForegroundTests {
    private let face = FontFace(data: TestColorFont.make())

    /// Pixel `(x, y)` of a color image as bytes.
    private func pixel(_ b: Bitmap, _ x: Int, _ y: Int) -> [UInt8] {
        let i = (y * b.width + x) * 4
        return Array(b.pixels[i..<i + 4])
    }

    @Test func theTestFontHasAColorGlyph() throws {
        let face = try #require(face)
        #expect(face.hasColorGlyphs)
        #expect(face.glyph(for: "A") == 1)
    }

    @Test func foregroundLayersAreBlackWithoutATextColor() throws {
        let face = try #require(face)
        let image = face.image(glyph: 1, pixelSize: 40)
        let color = try #require(image.color)
        #expect(image.usesForeground)
        // The 34-pixel image spans font units 75...925: its center is the foreground square, near its
        // corner only the red one.
        #expect(pixel(color, 17, 17) == [0, 0, 0, 255])
        #expect(pixel(color, 6, 6) == [255, 0, 0, 255])
    }

    @Test func foregroundLayersTakeTheTextColor() throws {
        let face = try #require(face)
        let blue = Color(r: 0, g: 0, b: 1, a: 1)
        let image = face.image(glyph: 1, pixelSize: 40, foreground: blue)
        let color = try #require(image.color)
        #expect(pixel(color, 17, 17) == [0, 0, 255, 255])
        #expect(pixel(color, 6, 6) == [255, 0, 0, 255])
        // Cached per color: black is still black, green is green.
        #expect(face.image(glyph: 1, pixelSize: 40).color.map { pixel($0, 17, 17) } == [0, 0, 0, 255])
        let green = face.image(glyph: 1, pixelSize: 40, foreground: Color(r: 0, g: 1, b: 0, a: 1))
        #expect(green.color.map { pixel($0, 17, 17) } == [0, 255, 0, 255])
        #expect(face.image(glyph: 1, pixelSize: 40, foreground: blue).color?.pixels == color.pixels)
    }

    @Test func theForegroundsAlphaFadesItsLayer() throws {
        let face = try #require(face)
        // Premultiplied half-transparent white over the red square: (255 + 255) / 2, 255 / 2...
        let image = face.image(glyph: 1, pixelSize: 40, foreground: Color(r: 0.5, g: 0.5, b: 0.5, a: 0.5))
        let p = try #require(image.color.map { pixel($0, 17, 17) })
        #expect(abs(Int(p[0]) - 255) <= 1 && abs(Int(p[1]) - 128) <= 1 && abs(Int(p[2]) - 128) <= 1 && p[3] == 255)
    }
}

/// Builds a minimal TrueType font with a COLRv0/CPAL color glyph for 'A'.
enum TestColorFont {
    private struct Writer {
        var bytes: [UInt8] = []
        mutating func u8(_ v: UInt8) { bytes.append(v) }
        mutating func u16(_ v: Int) { bytes += [UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }
        mutating func u32(_ v: Int) { bytes += [UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }
        mutating func zeros(_ n: Int) { bytes += [UInt8](repeating: 0, count: n) }
    }

    /// A one-contour square glyph, in font units.
    private static func square(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> [UInt8] {
        var w = Writer()
        w.u16(1); w.u16(x0); w.u16(y0); w.u16(x1); w.u16(y1)
        w.u16(3) // last point of the contour
        w.u16(0) // no instructions
        for _ in 0..<4 { w.u8(0x01) } // on-curve, 16-bit deltas
        let xs = [x0, x0, x1, x1], ys = [y0, y1, y1, y0]
        var last = 0
        for x in xs { w.u16((x - last) & 0xFFFF); last = x }
        last = 0
        for y in ys { w.u16((y - last) & 0xFFFF); last = y }
        while w.bytes.count % 4 != 0 { w.u8(0) }
        return w.bytes
    }

    static func make() -> [UInt8] {
        // Glyphs: 0 .notdef (empty), 1 'A' (the color glyph's base, its outline giving the extents),
        // 2 the red layer, 3 the foreground layer.
        let glyphs: [[UInt8]] = [[], square(100, 0, 900, 800), square(100, 0, 900, 800), square(300, 200, 700, 600)]
        let numGlyphs = glyphs.count
        var tables: [(String, [UInt8])] = []

        var colr = Writer()
        colr.u16(0); colr.u16(1); colr.u32(14); colr.u32(20); colr.u16(2)
        colr.u16(1); colr.u16(0); colr.u16(2)           // base glyph 1: layers 0..<2
        colr.u16(2); colr.u16(0); colr.u16(3); colr.u16(0xFFFF) // red, then the foreground
        tables.append(("COLR", colr.bytes))

        var cpal = Writer()
        cpal.u16(0); cpal.u16(1); cpal.u16(1); cpal.u16(1); cpal.u32(14); cpal.u16(0)
        cpal.u8(0); cpal.u8(0); cpal.u8(255); cpal.u8(255) // BGRA: red
        tables.append(("CPAL", cpal.bytes))

        var cmap = Writer()
        cmap.u16(0); cmap.u16(1); cmap.u16(3); cmap.u16(1); cmap.u32(12)
        cmap.u16(4); cmap.u16(32); cmap.u16(0); cmap.u16(4); cmap.u16(4); cmap.u16(1); cmap.u16(0)
        cmap.u16(0x41); cmap.u16(0xFFFF); cmap.u16(0)  // end codes, pad
        cmap.u16(0x41); cmap.u16(0xFFFF)               // start codes
        cmap.u16((1 - 0x41) & 0xFFFF); cmap.u16(1)     // deltas: 'A' → 1
        cmap.u16(0); cmap.u16(0)                       // range offsets
        tables.append(("cmap", cmap.bytes))

        var glyf: [UInt8] = []
        var loca = Writer()
        for g in glyphs { loca.u16(glyf.count / 2); glyf += g }
        loca.u16(glyf.count / 2)
        tables.append(("glyf", glyf))

        var head = Writer()
        head.u32(0x0001_0000); head.u32(0x0001_0000); head.u32(0); head.u32(0x5F0F_3CF5)
        head.u16(3); head.u16(1000); head.zeros(16)
        head.u16(100); head.u16(0); head.u16(900); head.u16(800)
        head.u16(0); head.u16(8); head.u16(2); head.u16(0); head.u16(0) // short loca
        tables.append(("head", head.bytes))

        var hhea = Writer()
        hhea.u32(0x0001_0000); hhea.u16(800); hhea.u16((-200) & 0xFFFF); hhea.u16(0)
        hhea.u16(1000); hhea.u16(100); hhea.u16(100); hhea.u16(900)
        hhea.u16(1); hhea.u16(0); hhea.u16(0); hhea.zeros(8); hhea.u16(0); hhea.u16(numGlyphs)
        tables.append(("hhea", hhea.bytes))

        var hmtx = Writer()
        // Left side bearings equal to the glyphs' xMin, or the outlines get shifted to match them.
        for lsb in [0, 100, 100, 300] { hmtx.u16(1000); hmtx.u16(lsb) }
        tables.append(("hmtx", hmtx.bytes))
        tables.append(("loca", loca.bytes))

        var maxp = Writer()
        maxp.u32(0x0001_0000); maxp.u16(numGlyphs); maxp.u16(4); maxp.u16(1); maxp.u16(0); maxp.u16(0)
        maxp.u16(2); maxp.u16(0); maxp.u16(0); maxp.u16(0); maxp.u16(0); maxp.u16(0); maxp.u16(0); maxp.u16(0); maxp.u16(0)
        tables.append(("maxp", maxp.bytes))

        var name = Writer()
        name.u16(0); name.u16(0); name.u16(6)
        tables.append(("name", name.bytes))

        var post = Writer()
        post.u32(0x0003_0000); post.zeros(28)
        tables.append(("post", post.bytes))

        // The table directory, then the tables, each 4-byte aligned.
        var font = Writer()
        font.u32(0x0001_0000); font.u16(tables.count); font.u16(128); font.u16(3); font.u16(tables.count * 16 - 128)
        var offset = 12 + 16 * tables.count
        var body: [UInt8] = []
        for (tag, data) in tables {
            for c in tag.utf8 { font.u8(c) }
            font.u32(0) // checksum: FreeType and HarfBuzz don't check it
            font.u32(offset); font.u32(data.count)
            var padded = data
            while padded.count % 4 != 0 { padded.append(0) }
            body += padded
            offset += padded.count
        }
        return font.bytes + body
    }
}
