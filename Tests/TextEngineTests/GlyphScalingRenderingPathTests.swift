import Rasterizer
import Testing
@testable import TextEngine

@Suite struct GlyphScalingRenderingPathTests {
    @Test func verticalGlyphResamplingPreservesPremultipliedColorsWithoutHorizontalBleeding() {
        var glyph = Bitmap(width: 2, height: 2)
        glyph.pixels.replaceSubrange(0..<16, with: [
            240, 0, 0, 240, 0, 0, 100, 100,
            80, 0, 0, 80, 0, 0, 0, 0
        ])
        let native = FontFace.resample(glyph, width: 2, height: 2)
        #expect(native.pixels == glyph.pixels)
        let thin = FontFace.resample(glyph, width: 2, height: 1)
        #expect(thin.pixels == [160, 0, 0, 160, 0, 0, 50, 50])
        let scaled = FontFace.resample(glyph, width: 2, height: 3)
        #expect(Array(scaled.pixels[8..<16]) == thin.pixels)
        #expect(Array(scaled.pixels.prefix(4)) == [240, 0, 0, 240])
        #expect(Array(scaled.pixels.suffix(4)) == [0, 0, 0, 0])
    }
}
