import CHarfBuzz
import Rasterizer
import Testing
@testable import TextEngine

@Suite struct ColorGlyphCompositingTests {
    @Test func compositingHalfOpaqueRedAndBlueLayers() {
        let cases: [(hb_paint_composite_mode_t, [UInt8])] = [
            (HB_PAINT_COMPOSITE_MODE_CLEAR, [0, 0, 0, 0]),
            (HB_PAINT_COMPOSITE_MODE_SRC, [128, 0, 0, 128]),
            (HB_PAINT_COMPOSITE_MODE_DEST, [0, 0, 128, 128]),
            (HB_PAINT_COMPOSITE_MODE_SRC_OVER, [128, 0, 64, 191]),
            (HB_PAINT_COMPOSITE_MODE_DEST_OVER, [64, 0, 128, 191]),
            (HB_PAINT_COMPOSITE_MODE_SRC_IN, [64, 0, 0, 64]),
            (HB_PAINT_COMPOSITE_MODE_DEST_IN, [0, 0, 64, 64]),
            (HB_PAINT_COMPOSITE_MODE_SRC_OUT, [64, 0, 0, 64]),
            (HB_PAINT_COMPOSITE_MODE_DEST_OUT, [0, 0, 64, 64]),
            (HB_PAINT_COMPOSITE_MODE_SRC_ATOP, [64, 0, 64, 128]),
            (HB_PAINT_COMPOSITE_MODE_DEST_ATOP, [64, 0, 64, 128]),
            (HB_PAINT_COMPOSITE_MODE_XOR, [64, 0, 64, 128]),
            (HB_PAINT_COMPOSITE_MODE_PLUS, [128, 0, 128, 255]),
        ]
        for (mode, expected) in cases {
            let glyph = ColorGlyphPainter(width: 1, height: 1, base: .identity)
            glyph.fill { _ in (0, 0, 0.5, 0.5) }
            glyph.pushGroup()
            glyph.fill { _ in (0.5, 0, 0, 0.5) }
            glyph.popGroup(mode)
            #expect(glyph.result().pixels == expected)
        }
    }

    @Test func separableModesBlendGrayAgainstAnOpaqueBackdrop() {
        let cases: [(hb_paint_composite_mode_t, Float)] = [
            (HB_PAINT_COMPOSITE_MODE_SCREEN, 0.625), (HB_PAINT_COMPOSITE_MODE_OVERLAY, 0.25),
            (HB_PAINT_COMPOSITE_MODE_DARKEN, 0.25), (HB_PAINT_COMPOSITE_MODE_LIGHTEN, 0.5),
            (HB_PAINT_COMPOSITE_MODE_COLOR_DODGE, 2.0 / 3), (HB_PAINT_COMPOSITE_MODE_COLOR_BURN, 0),
            (HB_PAINT_COMPOSITE_MODE_HARD_LIGHT, 0.25), (HB_PAINT_COMPOSITE_MODE_SOFT_LIGHT, 0.375),
            (HB_PAINT_COMPOSITE_MODE_DIFFERENCE, 0.25), (HB_PAINT_COMPOSITE_MODE_EXCLUSION, 0.5),
            (HB_PAINT_COMPOSITE_MODE_MULTIPLY, 0.125),
        ]
        for (mode, expected) in cases {
            let blend = ColorGlyphPainter.blend(mode)
            let result = blend((0.25, 0.25, 0.25, 1), (0.5, 0.5, 0.5, 1))
            #expect(abs(result.0 - expected) < 0.0001)
            #expect(result.0 == result.1 && result.1 == result.2 && result.3 == 1)
            let transparent = blend((0, 0, 0, 0), (0.25, 0, 0, 0.5))
            #expect(transparent.0 == 0.25 && transparent.3 == 0.5)
        }
    }

    @Test func angularStopsAndBitmapExtentsReachTheRasterizer() {
        let line = ColorGlyphPainter.ColorLine(offsets: [0, 1], colors: [(1, 0, 0, 1), (0, 0, 1, 1)],
                                               extend: HB_PAINT_EXTEND_PAD)
        let glyph = ColorGlyphPainter(width: 2, height: 2, base: .identity)
        glyph.sweepGradient(line, Point(1, 1), 0, 2 * .pi)
        let pixels = glyph.result().pixels
        #expect(pixels[0] < pixels[2] && pixels[4] < pixels[0])
        #expect(pixels[8] > pixels[10] && pixels[12] > pixels[8])
        let stamp = ColorGlyphPainter(width: 3, height: 2, base: .identity)
        stamp.image(glyph.result(), extents: hb_glyph_extents_t(x_bearing: 1, y_bearing: 2, width: 2, height: -2))
        let result = stamp.result().pixels
        #expect(Array(result[0..<4]) == [0, 0, 0, 0])
        #expect(Array(result[4..<12]) == Array(pixels[8..<16]))
        #expect(Array(result[16..<24]) == Array(pixels[0..<8]))
    }
}
