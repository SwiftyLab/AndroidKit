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

    @Test func sweepCompositesOverTheSquareOnlyInsideTheCurvedClip() throws {
        let face = try #require(FontFace(data: TestColorFont.make(withSweep: true)))
        try #require(face.hasColorGlyphs && face.glyph(for: "A") == 1)
        let image = face.image(glyph: 1, pixelSize: 40, foreground: Color(r: 0, g: 0, b: 1, a: 1))
        let color = try #require(image.color)
        try #require(color.width == 34 && color.height == 34)
        #expect(image.usesForeground)
        // The disk has an eight pixel radius. Its bounding square includes this unpainted corner.
        #expect(pixel(color, 10, 10) == [255, 0, 0, 255])
        #expect(pixel(color, 0, 0) == [0, 0, 0, 0])
        let above = pixel(color, 17, 11)
        let below = pixel(color, 17, 22)
        // A quarter and three quarters of the way from red to blue, at half opacity over red.
        #expect(abs(Int(above[2]) - 32) <= 4)
        #expect(abs(Int(below[2]) - 96) <= 4)
        for sample in [above, below] {
            #expect(sample[1] == 0 && sample[3] == 255)
            #expect(abs(Int(sample[0]) + Int(sample[2]) - 255) <= 1)
        }
        let green = face.image(glyph: 1, pixelSize: 40, foreground: Color(r: 0, g: 1, b: 0, a: 1))
        let recolored = try #require(green.color)
        #expect(pixel(recolored, 17, 22) == [below[0], below[2], 0, 255])
    }

    @Test func theTestFontHasAColorGlyph() throws {
        let face = try #require(face)
        #expect(face.hasColorGlyphs)
        #expect(face.glyph(for: "A") == 1)
    }

    @Test func ligatureCaretsBelongToTheBaseGlyphAndUseFontUnits() throws {
        let face = try #require(face)
        #expect(face.hasTable("GDEF"))
        let base = face.glyph(for: "A")
        #expect(face.ligatureCarets(glyph: base) == [275, 725])
        #expect(face.ligatureCarets(glyph: 2).isEmpty)
        #expect(face.ligatureCarets(glyph: 3).isEmpty)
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

/// Builds a minimal font for 'A' with a COLRv0 or COLRv1 paint table.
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

    // A CFF outline gives HarfBuzz cubic segments for the small round foreground clip.
    private static func outlines() -> [UInt8] {
        func index(_ objects: [[UInt8]]) -> [UInt8] {
            var result = Writer()
            result.u16(objects.count)
            result.u8(1)
            var start = 1
            result.u8(1)
            for object in objects {
                start += object.count
                result.u8(UInt8(start))
            }
            for object in objects { result.bytes += object }
            return result.bytes
        }
        func command(_ operands: [Int], _ op: UInt8) -> [UInt8] {
            var bytes = Writer()
            for value in operands {
                bytes.u8(28) // Type 2 short integer
                bytes.u16(value)
            }
            bytes.u8(op)
            return bytes.bytes
        }
        let box = command([100, 0], 21) + command([0, 800, 800, 0, 0, -800], 5) + [14]
        var disk = command([500, 600], 21)
        for curve in [[110, 0, 90, -90, 0, -110], [0, -110, -90, -90, -110, 0],
                      [-110, 0, -90, 90, 0, 110], [0, 110, 90, 90, 110, 0]] {
            disk += command(curve, 8)
        }
        disk.append(14)
        let glyphs = index([[14], box, box, disk])
        var cff = Writer()
        cff.bytes = [1, 0, 4, 1]
        cff.bytes += index([Array("Orb".utf8)])
        // The 13-byte Top DICT has a five-byte INDEX wrapper. Empty String and Global Subr INDEXes follow.
        let start = cff.bytes.count + 18 + 4
        var top = Writer()
        top.u8(29)
        top.u32(start)
        top.u8(17) // CharStrings
        top.u8(139)
        top.u8(29)
        top.u32(start + glyphs.count)
        top.u8(18) // Empty Private DICT
        cff.bytes += index([top.bytes])
        cff.zeros(4)
        cff.bytes += glyphs
        return cff.bytes
    }

    private static func composite() -> [UInt8] {
        var paint = Writer()
        paint.u16(1)
        paint.zeros(12)
        paint.u32(34) // BaseGlyphList
        paint.zeros(16)
        paint.u32(1)
        paint.u16(1)
        paint.u32(10) // Base glyph 1 starts just past its record.
        paint.u8(32) // PaintComposite
        paint.bytes += [0, 0, 8]
        paint.u8(3) // source over backdrop
        paint.bytes += [0, 0, 41]
        paint.bytes += [10, 0, 0, 6, 0, 3] // PaintGlyph clips the sweep to glyph 3.
        paint.bytes += [8, 0, 0, 12] // PaintSweepGradient
        paint.u16(500)
        paint.u16(400)
        paint.u16(-16384) // Biased angles span a full turn.
        paint.u16(16384)
        paint.u8(0) // Pad
        paint.u16(2)
        for (offset, palette) in [(0, 0), (16384, 0xFFFF)] {
            paint.u16(offset)
            paint.u16(palette)
            paint.u16(8192) // Both stops are half opaque.
        }
        paint.bytes += [10, 0, 0, 6, 0, 2] // Backdrop clipped to glyph 2.
        paint.bytes += [2, 0, 0, 0x40, 0] // Solid red
        return paint.bytes
    }

    static func make(withSweep: Bool = false) -> [UInt8] {
        // Glyphs: 0 .notdef (empty), 1 'A' (the color glyph's base, its outline giving the extents),
        // 2 the red layer, 3 the foreground layer.
        let glyphs: [[UInt8]] = [[], square(100, 0, 900, 800), square(100, 0, 900, 800), square(300, 200, 700, 600)]
        let numGlyphs = glyphs.count
        var tables: [(String, [UInt8])] = []

        var colr = Writer()
        colr.u16(0); colr.u16(1); colr.u32(14); colr.u32(20); colr.u16(2)
        colr.u16(1); colr.u16(0); colr.u16(2)           // base glyph 1: layers 0..<2
        colr.u16(2); colr.u16(0); colr.u16(3); colr.u16(0xFFFF) // red, then the foreground
        tables.append(("COLR", withSweep ? composite() : colr.bytes))

        var cpal = Writer()
        cpal.u16(0); cpal.u16(1); cpal.u16(1); cpal.u16(1); cpal.u32(14); cpal.u16(0)
        cpal.u8(0); cpal.u8(0); cpal.u8(255); cpal.u8(255) // BGRA: red
        tables.append(("CPAL", cpal.bytes))

        var gdef = Writer()
        gdef.u32(0x0001_0000)
        gdef.u16(0); gdef.u16(0); gdef.u16(12); gdef.u16(0) // Only the LigCaretList is present.
        gdef.u16(6); gdef.u16(1); gdef.u16(12) // Coverage and LigGlyph offsets from the list.
        gdef.u16(1); gdef.u16(1); gdef.u16(1)  // Coverage format 1 includes only glyph 1.
        gdef.u16(2); gdef.u16(6); gdef.u16(10) // Two CaretValue offsets from the LigGlyph.
        for x in [275, 725] {
            gdef.u16(1)
            gdef.u16(x)
        }
        tables.append(("GDEF", gdef.bytes))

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

        if withSweep {
            tables.removeAll { ["glyf", "loca", "maxp"].contains($0.0) }
            tables.append(("CFF ", outlines()))
            tables.append(("maxp", [0, 0, 0x50, 0, 0, 4]))
            tables.sort { $0.0 < $1.0 }
        }

        // The table directory, then the tables, each 4-byte aligned.
        var font = Writer()
        font.u32(withSweep ? 0x4F54_544F : 0x0001_0000); font.u16(tables.count); font.u16(128); font.u16(3); font.u16(tables.count * 16 - 128)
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
