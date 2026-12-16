import Rasterizer

extension FontFace {
    /// A glyph's outline in font units (y up, the origin on the baseline at the pen position), for vector output
    /// such as PDF. Empty for glyphs without an outline (spaces, bitmap-only color glyphs).
    public func outline(glyph: UInt32) -> Path {
        glyphOutline(font: hbFont, glyph: glyph)
    }
}
