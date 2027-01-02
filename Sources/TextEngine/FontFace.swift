import CFreeType
import CHarfBuzz
import Foundation
import Rasterizer

/// A variable font's axis setting, e.g. `wght` 700.
public struct FontVariation: Hashable, Sendable {
    public var tag: UInt32
    public var value: Float
    public init(tag: UInt32, value: Float) { self.tag = tag; self.value = value }
    public init(_ tag: String, _ value: Float) {
        self.init(tag: tag.unicodeScalars.prefix(4).reduce(0) { $0 << 8 | $1.value }, value: value)
    }
}

/// One face of a font file, opened in both FreeType (outlines, rasterizing) and HarfBuzz (shaping).
///
/// A face can be used from any number of threads at once. HarfBuzz's side needs no lock: its font is immutable once
/// the face is open, and its own caches are atomic. FreeType allows one thread at a time in a face, so everything
/// that changes one (the size, the transform, the glyph slot) happens inside `freeTypeLock`, and results are copied
/// out before it's released. `cacheLock` guards the glyph images and is held only to look one up or store it, so a
/// thread that finds its glyph never waits for another one's rendering. No lock is taken while holding another.
public final class FontFace: @unchecked Sendable {
    nonisolated(unsafe) private static var library: FT_Library? = {
        var lib: FT_Library?
        return FT_Init_FreeType(&lib) == 0 ? lib : nil
    }()

    /// Held while a face opens or closes: both change the library's own list of faces, which FreeType leaves
    /// to its callers to guard.
    private static let libraryLock = NSLock()

    /// Held while using `ftFace` beyond reading what opening it set.
    private let freeTypeLock = NSLock()
    /// Guards `glyphCache`, `foregroundCache` and `checkedColorGlyphs`.
    private let cacheLock = NSLock()

    public let path: String
    public let index: Int
    let ftFace: FT_Face
    let hbFont: OpaquePointer
    /// Bytes of an in-memory font, kept alive for FreeType and HarfBuzz, which read from them in place.
    let bytes: UnsafeMutableBufferPointer<UInt8>?

    public let unitsPerEm: Float
    /// Above the baseline, in font units (positive).
    public let ascender: Float
    /// Below the baseline, in font units (positive).
    public let descender: Float
    public let lineGap: Float
    public let familyName: String
    public let styleName: String
    public var isBold: Bool { ftFace.pointee.style_flags & FT_Long(FT_STYLE_FLAG_BOLD) != 0 }
    public var isItalic: Bool { ftFace.pointee.style_flags & FT_Long(FT_STYLE_FLAG_ITALIC) != 0 }

    /// A variable font's axis: its tag and range, in design units (e.g. `wght` 100...900).
    public struct Axis: Hashable, Sendable {
        public var tag: UInt32
        public var minimum: Float
        public var defaultValue: Float
        public var maximum: Float
    }

    /// The font's variation axes; empty for a static font.
    public var axes: [Axis] {
        freeTypeLock.lock()
        defer { freeTypeLock.unlock() }
        if let loadedAxes { return loadedAxes }
        let axes = loadAxes()
        loadedAxes = axes
        return axes
    }
    private var loadedAxes: [Axis]?

    private func loadAxes() -> [Axis] {
        var mm: UnsafeMutablePointer<FT_MM_Var>?
        guard FT_Get_MM_Var(ftFace, &mm) == 0, let mm else { return [] }
        defer { FT_Done_MM_Var(FontFace.library, mm) }
        return (0..<Int(mm.pointee.num_axis)).map {
            let a = mm.pointee.axis[$0]
            return Axis(tag: UInt32(a.tag), minimum: Float(a.minimum) / 65536, defaultValue: Float(a.def) / 65536,
                        maximum: Float(a.maximum) / 65536)
        }
    }

    public func axis(_ tag: String) -> Axis? {
        let t = FontVariation(tag, 0).tag
        return axes.first { $0.tag == t }
    }

    private var glyphCache: [GlyphKey: GlyphImage] = [:]
    /// Color glyphs with `foreground` paints, rendered in a text color other than black.
    private var foregroundCache: [ForegroundKey: GlyphImage] = [:]
    /// The size FreeType's face is set to (under `freeTypeLock`).
    private var currentPixelSize: Float = 0
    /// Cap height and x-height in font units, from the OS/2 table or guessed from the ascender.
    private let capHeight: Float
    private let xHeight: Float

    public let variations: [FontVariation]

    /// Opens a font file without reading it into memory: FreeType streams it and HarfBuzz maps it.
    public convenience init?(path: String, index: Int = 0, variations: [FontVariation] = []) {
        var face: FT_Face?
        guard let lib = FontFace.library,
              FontFace.libraryLock.withLock({ FT_New_Face(lib, path, FT_Long(index), &face) }) == 0, let face else { return nil }
        guard let blob = hb_blob_create_from_file_or_fail(path) else {
            _ = FontFace.libraryLock.withLock { FT_Done_Face(face) }
            return nil
        }
        self.init(ftFace: face, blob: blob, bytes: nil, path: path, index: index, variations: variations)
    }

    public convenience init?(data: [UInt8], index: Int = 0, variations: [FontVariation] = [], name: String = "memory") {
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: data.count)
        _ = buffer.initialize(from: data)
        var face: FT_Face?
        guard let lib = FontFace.library,
              FontFace.libraryLock.withLock({ FT_New_Memory_Face(lib, buffer.baseAddress, FT_Long(buffer.count), FT_Long(index), &face) }) == 0,
              let face else {
            buffer.deallocate()
            return nil
        }
        let blob = hb_blob_create(UnsafeRawPointer(buffer.baseAddress!).assumingMemoryBound(to: CChar.self),
                                  UInt32(buffer.count), HB_MEMORY_MODE_READONLY, nil, nil)!
        self.init(ftFace: face, blob: blob, bytes: buffer, path: name, index: index, variations: variations)
    }

    private init(ftFace face: FT_Face, blob: OpaquePointer, bytes: UnsafeMutableBufferPointer<UInt8>?, path: String,
                 index: Int, variations: [FontVariation]) {
        let hbFace = hb_face_create(blob, UInt32(index))
        hb_blob_destroy(blob)
        hbFont = hb_font_create(hbFace)
        hb_face_destroy(hbFace)
        self.bytes = bytes
        self.ftFace = face
        self.path = path
        self.index = index
        self.variations = variations
        if !variations.isEmpty { Self.applyVariations(variations, ftFace: face, hbFont: hbFont) }
        // FreeType leaves the em size and the hhea metrics at 0 for bitmap-only faces (CBDT emoji, as on
        // Android 12 and earlier): read them from HarfBuzz and the hhea table instead.
        let scalable = face.pointee.face_flags & FT_Long(FT_FACE_FLAG_SCALABLE) != 0
        let upem = Float(scalable && face.pointee.units_per_EM > 0 ? UInt32(face.pointee.units_per_EM)
                                                                    : max(hb_face_get_upem(hb_font_get_face(hbFont)), 1))
        unitsPerEm = upem
        var hheaAscender = Float(face.pointee.ascender), hheaDescender = Float(-face.pointee.descender)
        var hheaLineGap = max(0, Float(face.pointee.height) - Float(face.pointee.ascender) + Float(face.pointee.descender))
        if !scalable, let hhea = FT_Get_Sfnt_Table(face, FT_SFNT_HHEA)?.assumingMemoryBound(to: TT_HoriHeader.self) {
            hheaAscender = Float(hhea.pointee.Ascender)
            hheaDescender = Float(-hhea.pointee.Descender)
            hheaLineGap = max(0, Float(hhea.pointee.Line_Gap))
        }
        // Prefer the OS/2 typographic metrics, as Android and iOS do.
        if let os2 = FT_Get_Sfnt_Table(face, FT_SFNT_OS2)?.assumingMemoryBound(to: TT_OS2.self), os2.pointee.version != 0xFFFF,
           os2.pointee.sTypoAscender != 0 || os2.pointee.usWinAscent != 0, os2.pointee.fsSelection & (1 << 7) != 0 {
            ascender = Float(os2.pointee.sTypoAscender)
            descender = Float(-os2.pointee.sTypoDescender)
            lineGap = Float(os2.pointee.sTypoLineGap)
        } else {
            ascender = hheaAscender
            descender = hheaDescender
            lineGap = hheaLineGap
        }
        familyName = face.pointee.family_name.map { String(cString: $0) } ?? ""
        styleName = face.pointee.style_name.map { String(cString: $0) } ?? ""
        // Older OS/2 tables have no cap or x height: measure the tops of "H" and "x", then guess from the ascender.
        func top(of scalar: FT_ULong) -> Float? {
            let index = FT_Get_Char_Index(face, scalar)  // 1 << 0 below is FT_LOAD_NO_SCALE: font units.
            guard index != 0, FT_Load_Glyph(face, index, FT_Int32(1 << 0)) == 0 else { return nil }
            let top = Float(face.pointee.glyph.pointee.metrics.horiBearingY)
            return top > 0 ? top : nil
        }
        var cap: Float = 0, x: Float = 0
        if let os2 = FT_Get_Sfnt_Table(face, FT_SFNT_OS2)?.assumingMemoryBound(to: TT_OS2.self), os2.pointee.version >= 2 {
            if os2.pointee.sCapHeight > 0 { cap = Float(os2.pointee.sCapHeight) }
            if os2.pointee.sxHeight > 0 { x = Float(os2.pointee.sxHeight) }
        }
        if cap <= 0 { cap = top(of: 0x48) ?? ascender * 0.7 }
        if x <= 0 { x = top(of: 0x78) ?? ascender * 0.5 }
        capHeight = cap
        xHeight = x
        hb_font_set_scale(hbFont, Int32(upem), Int32(upem))
        // From here on only its atomic caches change, so threads can share it.
        hb_font_make_immutable(hbFont)
    }

    private static func applyVariations(_ variations: [FontVariation], ftFace: FT_Face, hbFont: OpaquePointer) {
        var hb = variations.map { hb_variation_t(tag: $0.tag, value: $0.value) }
        hb_font_set_variations(hbFont, &hb, UInt32(hb.count))
        var mm: UnsafeMutablePointer<FT_MM_Var>?
        guard FT_Get_MM_Var(ftFace, &mm) == 0, let mm else { return }
        defer { FT_Done_MM_Var(FontFace.library, mm) }
        let count = Int(mm.pointee.num_axis)
        var coords = [FT_Fixed](repeating: 0, count: count)
        for i in 0..<count {
            let axis = mm.pointee.axis[i]
            let value = variations.first { UInt32($0.tag) == UInt32(axis.tag) }.map { FT_Fixed($0.value * 65536) }
            coords[i] = value ?? axis.def
        }
        FT_Set_Var_Design_Coordinates(ftFace, FT_UInt(count), &coords)
    }

    deinit {
        hb_font_destroy(hbFont)
        _ = FontFace.libraryLock.withLock { FT_Done_Face(ftFace) }
        bytes?.deallocate()
    }

    /// The glyph for a character, or 0 if the face lacks it.
    public func glyph(for scalar: Unicode.Scalar) -> UInt32 {
        // HarfBuzz's lookup rather than FreeType's: the same answer, without a lock.
        var glyph: UInt32 = 0
        return hb_font_get_nominal_glyph(hbFont, scalar.value, &glyph) != 0 ? glyph : 0
    }

    public func hasGlyph(for scalar: Unicode.Scalar) -> Bool { glyph(for: scalar) != 0 }

    /// Metrics at a size in points or pixels: whichever unit `size` is in.
    public func metrics(size: Float) -> FontMetrics {
        let s = size / unitsPerEm
        return FontMetrics(ascender: ascender * s, descender: descender * s, lineGap: lineGap * s,
                           capHeight: capHeight * s, xHeight: xHeight * s)
    }

    // MARK: Glyph images

    struct GlyphKey: Hashable {
        var glyph: UInt32
        /// Pixel size × 64.
        var size: Int32
        /// Horizontal subpixel offset, in quarter pixels.
        var subpixel: UInt8
    }

    struct ForegroundKey: Hashable {
        var glyph: GlyphKey
        /// The text color, premultiplied, 8 bits a channel.
        var color: UInt32
    }

    /// Renders a glyph at a pixel size, with its origin shifted right by `subpixel` (0..<1).
    /// Cached; the image's `left`/`top` place it relative to the pen position on the baseline.
    /// `foreground` (premultiplied; black when nil) is the text color, which color glyphs use for their
    /// COLR `foreground` paints: those glyphs are cached per color.
    public func image(glyph: UInt32, pixelSize: Float, subpixel: Float = 0, foreground: Color? = nil) -> GlyphImage {
        // Color bitmaps don't shift by subpixels: one image per size.
        let q = hasColorGlyphs ? 0 : UInt8(min(3, max(0, Int(subpixel * 4))))
        let key = GlyphKey(glyph: glyph, size: Int32((pixelSize * 64).rounded()), subpixel: q)
        let image: GlyphImage
        cacheLock.lock()
        let cached = glyphCache[key]
        cacheLock.unlock()
        if let cached {
            image = cached
        } else {
            // Two threads may both render a glyph neither found; the images are the same.
            image = render(glyph: glyph, pixelSize: pixelSize, shift: Float(q) / 4)
            cacheLock.lock()
            if glyphCache.count > 4096 { glyphCache.removeAll(keepingCapacity: true) }
            glyphCache[key] = image
            cacheLock.unlock()
        }
        guard image.usesForeground, let foreground else { return image }
        func byte(_ v: Float) -> UInt32 { UInt32(max(0, min(255, v * 255 + 0.5))) }
        let packed = byte(foreground.r) << 24 | byte(foreground.g) << 16 | byte(foreground.b) << 8 | byte(foreground.a)
        guard packed != 0xFF else { return image } // opaque black: the default
        let colorKey = ForegroundKey(glyph: key, color: packed)
        cacheLock.lock()
        let cachedTint = foregroundCache[colorKey]
        cacheLock.unlock()
        if let cachedTint { return cachedTint }
        let c = (Float(packed >> 24) / 255, Float(packed >> 16 & 0xFF) / 255, Float(packed >> 8 & 0xFF) / 255, Float(packed & 0xFF) / 255)
        let tinted = colorGlyph(glyph: glyph, pixelSize: pixelSize, foreground: c) ?? image
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if foregroundCache.count > 1024 { foregroundCache.removeAll(keepingCapacity: true) }
        foregroundCache[colorKey] = tinted
        return tinted
    }

    private func render(glyph: UInt32, pixelSize: Float, shift: Float) -> GlyphImage {
        if hasColorGlyphs, let image = colorGlyph(glyph: glyph, pixelSize: pixelSize) { return image }
        freeTypeLock.lock()
        defer { freeTypeLock.unlock() }
        if currentPixelSize != pixelSize {
            FT_Set_Char_Size(ftFace, 0, FT_F26Dot6((pixelSize * 64).rounded()), 72, 72)
            currentPixelSize = pixelSize
        }
        var delta = FT_Vector(x: FT_Pos((shift * 64).rounded()), y: 0)
        FT_Set_Transform(ftFace, nil, &delta)
        defer { FT_Set_Transform(ftFace, nil, nil) }
        // Light hinting: vertical only, so subpixel positions and shaped advances stay true.
        let flags = FT_Int32(FT_LOAD_DEFAULT) | (1 << 16) | FT_Int32(FT_LOAD_COLOR)
        guard FT_Load_Glyph(ftFace, glyph, flags) == 0 else { return .empty }
        let slot = ftFace.pointee.glyph!
        if slot.pointee.format != FT_GLYPH_FORMAT_BITMAP {
            guard FT_Render_Glyph(slot, FT_RENDER_MODE_NORMAL) == 0 else { return .empty }
        }
        let bm = slot.pointee.bitmap
        let w = Int(bm.width), h = Int(bm.rows)
        guard w > 0, h > 0, let buffer = bm.buffer else {
            return GlyphImage(width: 0, height: 0, left: 0, top: 0, coverage: [])
        }
        var coverage = [UInt8](repeating: 0, count: w * h)
        let pitch = Int(bm.pitch)
        switch bm.pixel_mode {
        case UInt8(FT_PIXEL_MODE_GRAY.rawValue):
            for y in 0..<h { for x in 0..<w { coverage[y * w + x] = buffer[y * pitch + x] } }
        case UInt8(FT_PIXEL_MODE_MONO.rawValue):
            for y in 0..<h { for x in 0..<w { coverage[y * w + x] = buffer[y * pitch + x / 8] & (0x80 >> (x % 8)) != 0 ? 255 : 0 } }
        case UInt8(FT_PIXEL_MODE_BGRA.rawValue):
            // Color emoji: keep alpha as coverage (color emoji draw as their silhouette in the text color).
            for y in 0..<h { for x in 0..<w { coverage[y * w + x] = buffer[y * pitch + x * 4 + 3] } }
        default:
            return .empty
        }
        return GlyphImage(width: w, height: h, left: Int(slot.pointee.bitmap_left), top: Int(slot.pointee.bitmap_top), coverage: coverage)
    }

    // MARK: Color glyphs (COLR, CBDT/CBLC, sbix)

    /// Decodes a PNG to premultiplied RGBA, for bitmap emoji fonts (CBDT, sbix). TextEngine has no PNG
    /// decoder of its own: UIKit installs the platform's (on Android, `AImageDecoder`). Without one, PNG
    /// glyphs draw nothing. COLR fonts (Android 13+'s Noto Color Emoji) don't need it.
    /// It's called on whichever thread draws the glyph, with no lock held.
    public static var pngDecoder: (([UInt8]) -> Bitmap?)? {
        get { pngDecoderLock.withLock { installedPNGDecoder } }
        set { pngDecoderLock.withLock { installedPNGDecoder = newValue } }
    }
    nonisolated(unsafe) private static var installedPNGDecoder: (([UInt8]) -> Bitmap?)?
    private static let pngDecoderLock = NSLock()

    /// Whether the font has color glyphs: COLR layers or paint graphs, or embedded PNGs. HarfBuzz paints
    /// them (see `ColorGlyphPainter`); FreeType here renders outlines only.
    /// Found out when first asked, not on opening: checking Noto Color Emoji's tables takes several milliseconds.
    public var hasColorGlyphs: Bool {
        cacheLock.lock()
        let known = checkedColorGlyphs
        cacheLock.unlock()
        if let known { return known }
        let face = hb_font_get_face(hbFont)
        let found = hb_ot_color_has_paint(face) != 0 || hb_ot_color_has_layers(face) != 0 || hb_ot_color_has_png(face) != 0
        cacheLock.withLock { checkedColorGlyphs = found }
        return found
    }
    private var checkedColorGlyphs: Bool?

    /// The glyph's ink box in font units: left and top from the pen on the baseline (y up), and its size.
    public func glyphExtents(glyph: UInt32) -> (left: Float, top: Float, width: Float, height: Float)? {
        var e = hb_glyph_extents_t()
        guard hb_font_get_glyph_extents(hbFont, glyph, &e) != 0 else { return nil }
        return (Float(e.x_bearing), Float(e.y_bearing), Float(e.width), Float(-e.height))
    }

    /// A color glyph at `pixelSize`, or nil if the glyph has no color data (or no ink). `foreground` is the
    /// premultiplied color for its `foreground` paints.
    private func colorGlyph(glyph: UInt32, pixelSize: Float,
                            foreground: ColorGlyphPainter.RGBA = (0, 0, 0, 1)) -> GlyphImage? {
        guard let e = glyphExtents(glyph: glyph), e.width > 0, e.height > 0 else { return nil }
        let s = pixelSize / unitsPerEm
        // Whole pixels around the ink, plus one for antialiasing at the edges.
        let left = Int((e.left * s).rounded(.down)) - 1, top = Int((e.top * s).rounded(.up)) + 1
        let right = Int(((e.left + e.width) * s).rounded(.up)) + 1, bottom = Int(((e.top - e.height) * s).rounded(.down)) - 1
        let w = right - left, h = top - bottom
        guard w > 0, h > 0, w * h <= 4096 * 4096,
              let (color, usesForeground) = ColorGlyphPainter.render(font: hbFont, glyph: glyph, left: left, top: top, width: w,
                                                                     height: h, scale: s, foreground: foreground)
        else { return nil }
        var coverage = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) { coverage[i] = color.pixels[i * 4 + 3] }
        var image = GlyphImage(width: w, height: h, left: left, top: top, coverage: coverage, color: color)
        image.usesForeground = usesForeground
        return image
    }

    /// Scales a premultiplied bitmap: area-averaged when shrinking, bilinear when growing.
    static func resample(_ src: Bitmap, width w: Int, height h: Int) -> Bitmap {
        if src.width == w && src.height == h { return src }
        var out = Bitmap(width: w, height: h)
        let sx = Float(src.width) / Float(w), sy = Float(src.height) / Float(h)
        src.pixels.withUnsafeBufferPointer { sp in
            out.pixels.withUnsafeMutableBufferPointer { dp in
                for y in 0..<h {
                    for x in 0..<w {
                        var acc: (Float, Float, Float, Float) = (0, 0, 0, 0)
                        if sx > 1 || sy > 1 {
                            // The source rectangle this pixel covers, with partial edge pixels weighted.
                            let x0 = Float(x) * sx, x1 = x0 + sx, y0 = Float(y) * sy, y1 = y0 + sy
                            var total: Float = 0
                            var yy = Int(y0)
                            while Float(yy) < y1, yy < src.height {
                                let wy = min(y1, Float(yy + 1)) - max(y0, Float(yy))
                                var xx = Int(x0)
                                while Float(xx) < x1, xx < src.width {
                                    let wgt = (min(x1, Float(xx + 1)) - max(x0, Float(xx))) * wy
                                    let i = (yy * src.width + xx) * 4
                                    acc.0 += Float(sp[i]) * wgt; acc.1 += Float(sp[i + 1]) * wgt
                                    acc.2 += Float(sp[i + 2]) * wgt; acc.3 += Float(sp[i + 3]) * wgt
                                    total += wgt
                                    xx += 1
                                }
                                yy += 1
                            }
                            if total > 0 { acc = (acc.0 / total, acc.1 / total, acc.2 / total, acc.3 / total) }
                        } else {
                            let c = src.sampleBilinear((Float(x) + 0.5) * sx - 0.5, (Float(y) + 0.5) * sy - 0.5)
                            acc = (c.r * 255, c.g * 255, c.b * 255, c.a * 255)
                        }
                        let o = (y * w + x) * 4
                        dp[o] = UInt8(min(255, acc.0 + 0.5)); dp[o + 1] = UInt8(min(255, acc.1 + 0.5))
                        dp[o + 2] = UInt8(min(255, acc.2 + 0.5)); dp[o + 3] = UInt8(min(255, acc.3 + 0.5))
                    }
                }
            }
        }
        return out
    }
}

public struct FontMetrics: Equatable, Sendable {
    public var ascender: Float
    public var descender: Float
    public var lineGap: Float
    public var capHeight: Float
    public var xHeight: Float
    public var lineHeight: Float { ascender + descender + lineGap }

    public init(ascender: Float, descender: Float, lineGap: Float, capHeight: Float, xHeight: Float) {
        self.ascender = ascender
        self.descender = descender
        self.lineGap = lineGap
        self.capHeight = capHeight
        self.xHeight = xHeight
    }
}

/// An 8-bit coverage image of one glyph. `left` is the offset from the pen to the image's left edge,
/// `top` the distance from the baseline up to its top edge (FreeType's convention).
/// A color glyph (emoji) also has `color`, premultiplied RGBA of the same size, to draw as is rather
/// than in the text color; its `coverage` is the image's alpha, which is also its shadow's shape.
public struct GlyphImage: Sendable {
    public var width: Int
    public var height: Int
    public var left: Int
    public var top: Int
    public var coverage: [UInt8]
    public var color: Bitmap?
    /// Whether `color` has COLR `foreground` paints, drawn in the text color passed to `FontFace.image`.
    public var usesForeground = false

    public init(width: Int, height: Int, left: Int, top: Int, coverage: [UInt8], color: Bitmap? = nil) {
        self.width = width
        self.height = height
        self.left = left
        self.top = top
        self.coverage = coverage
        self.color = color
    }

    static let empty = GlyphImage(width: 0, height: 0, left: 0, top: 0, coverage: [])
}
