import CHarfBuzz
import Foundation
import Testing
@testable import TextEngine

/// The COLRv1 non-separable (HSL) blend modes, per the W3C Compositing and Blending spec that COLRv1 cites.
@Suite struct ColorGlyphBlendModeTests {
    typealias RGBA = ColorGlyphPainter.RGBA

    private func blend(_ mode: hb_paint_composite_mode_t, _ s: RGBA, _ d: RGBA) -> RGBA {
        ColorGlyphPainter.blend(mode)(s, d)
    }

    private func close(_ a: RGBA, _ b: RGBA, _ tolerance: Float = 1e-3) -> Bool {
        abs(a.0 - b.0) < tolerance && abs(a.1 - b.1) < tolerance && abs(a.2 - b.2) < tolerance && abs(a.3 - b.3) < tolerance
    }

    private func lum(_ c: RGBA) -> Float { (0.3 * c.0 + 0.59 * c.1 + 0.11 * c.2) / max(c.3, 1e-6) }

    @Test func luminosityKeepsTheBackdropsHueWithTheSourcesLuminosity() {
        // Red at gray's luminosity 0.5: SetLum((1, 0, 0), 0.5) clips to (1, 2/7, 2/7).
        let r = blend(HB_PAINT_COMPOSITE_MODE_HSL_LUMINOSITY, (0.5, 0.5, 0.5, 1), (1, 0, 0, 1))
        #expect(close(r, (1, 2.0 / 7, 2.0 / 7, 1)))
        #expect(abs(lum(r) - 0.5) < 1e-3)
    }

    @Test func colorKeepsTheBackdropsLuminosityWithTheSourcesHueAndSaturation() {
        let r = blend(HB_PAINT_COMPOSITE_MODE_HSL_COLOR, (1, 0, 0, 1), (0.5, 0.5, 0.5, 1))
        #expect(close(r, (1, 2.0 / 7, 2.0 / 7, 1)))
    }

    @Test func hueTakesTheSourcesHueOnly() {
        // Blue's hue on a pink backdrop (saturation 0.5, luminosity 0.65).
        let d: RGBA = (1, 0.5, 0.5, 1)
        let r = blend(HB_PAINT_COMPOSITE_MODE_HSL_HUE, (0, 0, 1, 1), d)
        #expect(r.2 > r.0 && abs(r.0 - r.1) < 1e-4)
        #expect(abs(lum(r) - lum(d)) < 1e-3)
        #expect(abs(r.3 - 1) < 1e-6)
    }

    @Test func saturationOfAGraySourceMakesTheBackdropGray() {
        let d: RGBA = (1, 0.5, 0.25, 1)
        let r = blend(HB_PAINT_COMPOSITE_MODE_HSL_SATURATION, (0.3, 0.3, 0.3, 1), d)
        #expect(abs(r.0 - r.1) < 1e-4 && abs(r.1 - r.2) < 1e-4)
        #expect(abs(lum(r) - lum(d)) < 1e-3)
    }

    @Test func transparentLayersComposeLikeSourceOver() {
        // With no backdrop the source shows as is; with no source the backdrop does; partial alphas mix.
        for mode in [HB_PAINT_COMPOSITE_MODE_HSL_HUE, HB_PAINT_COMPOSITE_MODE_HSL_SATURATION,
                     HB_PAINT_COMPOSITE_MODE_HSL_COLOR, HB_PAINT_COMPOSITE_MODE_HSL_LUMINOSITY] {
            #expect(close(blend(mode, (0.2, 0.4, 0.1, 0.5), (0, 0, 0, 0)), (0.2, 0.4, 0.1, 0.5)))
            #expect(close(blend(mode, (0, 0, 0, 0), (0.3, 0.1, 0.6, 0.8)), (0.3, 0.1, 0.6, 0.8)))
            let half = blend(mode, (0.5, 0, 0, 0.5), (0, 0, 0.5, 0.5))
            #expect(abs(half.3 - 0.75) < 1e-5)
        }
    }

    @Test func hslModesNoLongerFallBackToSourceOver() {
        let over = blend(HB_PAINT_COMPOSITE_MODE_SRC_OVER, (1, 0, 0, 1), (0.5, 0.5, 0.5, 1))
        let color = blend(HB_PAINT_COMPOSITE_MODE_HSL_COLOR, (1, 0, 0, 1), (0.5, 0.5, 0.5, 1))
        #expect(!close(over, color))
    }
}
