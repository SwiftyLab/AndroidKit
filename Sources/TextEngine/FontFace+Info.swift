import CFreeType
import CHarfBuzz
import Foundation

// What a face says about itself beyond its metrics: names, tables, glyph names and advances, the characters it
// covers. CoreText's font API reads these. Everything goes through HarfBuzz's immutable font or reads what opening
// the FreeType face set, so none of it takes a lock.
extension FontFace {
    /// The OpenType name `id` (1 family, 2 subfamily, 4 full name, 6 PostScript name, …), in English when the
    /// font has it, else the first language it has.
    public func name(id: UInt32, language: String? = nil) -> String? {
        let face = hb_font_get_face(hbFont)
        func read(_ lang: hb_language_t?) -> String? {
            var length: UInt32 = 0
            length = hb_ot_name_get_utf8(face, hb_ot_name_id_t(id), lang, &length, nil)
            guard length > 0 else { return nil }
            var size = length + 1
            var buffer = [CChar](repeating: 0, count: Int(size))
            _ = hb_ot_name_get_utf8(face, hb_ot_name_id_t(id), lang, &size, &buffer)
            return String(cString: buffer)
        }
        if let language, let found = read(hb_language_from_string(language, -1)) { return found }
        if let found = read(hb_language_from_string("en", -1)) { return found }
        // Any language the font has the name in.
        var count: UInt32 = 0
        guard let entries = hb_ot_name_list_names(face, &count) else { return nil }
        for i in 0..<Int(count) where entries[i].name_id == hb_ot_name_id_t(id) {
            if let found = read(entries[i].language) { return found }
        }
        return nil
    }

    /// The languages the name `id` is given in, as BCP 47 tags.
    public func nameLanguages(id: UInt32) -> [String] {
        let face = hb_font_get_face(hbFont)
        var count: UInt32 = 0
        guard let entries = hb_ot_name_list_names(face, &count) else { return [] }
        var result: [String] = []
        for i in 0..<Int(count) where entries[i].name_id == hb_ot_name_id_t(id) {
            if let tag = hb_language_to_string(entries[i].language) {
                let s = String(cString: tag)
                if !result.contains(s) { result.append(s) }
            }
        }
        return result
    }

    /// The PostScript name, or the family and style joined when the font has none.
    public var postScriptName: String {
        if let name = name(id: 6), !name.isEmpty { return name }
        let family = familyName.replacingOccurrences(of: " ", with: "")
        return styleName.isEmpty ? family : family + "-" + styleName.replacingOccurrences(of: " ", with: "")
    }

    /// The design weight, 1...1000 (400 regular, 700 bold), from the OS/2 table or the `wght` axis.
    public var weightClass: Int { Int(hb_style_get_value(hbFont, HB_STYLE_TAG_WEIGHT).rounded()) }

    /// The design width in percent of normal (100), from the OS/2 table or the `wdth` axis.
    public var widthPercent: Float { hb_style_get_value(hbFont, HB_STYLE_TAG_WIDTH) }

    /// The slant in degrees, counter-clockwise from vertical (negative leans right), as the post table gives it.
    public var italicAngle: Float { hb_style_get_value(hbFont, HB_STYLE_TAG_SLANT_ANGLE) }

    /// Whether every glyph has the same advance.
    public var isFixedPitch: Bool { ftFace.pointee.face_flags & FT_Long(FT_FACE_FLAG_FIXED_WIDTH) != 0 }

    /// Whether the outlines are TrueType quadratics (`glyf`) rather than CFF.
    public var hasTrueTypeOutlines: Bool { hasTable("glyf") }

    public var glyphCount: Int { Int(hb_face_get_glyph_count(hb_font_get_face(hbFont))) }

    /// The box every glyph fits in, in font units (y up): x, y, width, height.
    public var boundingBox: (x: Float, y: Float, width: Float, height: Float) {
        let b = ftFace.pointee.bbox
        return (Float(b.xMin), Float(b.yMin), Float(b.xMax - b.xMin), Float(b.yMax - b.yMin))
    }

    /// The underline's position (its center, negative below the baseline) and thickness, in font units.
    public var underline: (position: Float, thickness: Float) {
        var offset: hb_position_t = 0, size: hb_position_t = 0
        if hb_ot_metrics_get_position(hbFont, HB_OT_METRICS_TAG_UNDERLINE_OFFSET, &offset) == 0 {
            offset = hb_position_t(ftFace.pointee.underline_position)
        }
        if hb_ot_metrics_get_position(hbFont, HB_OT_METRICS_TAG_UNDERLINE_SIZE, &size) == 0 {
            size = hb_position_t(ftFace.pointee.underline_thickness)
        }
        return (Float(offset), Float(size))
    }

    /// A glyph's horizontal advance in font units.
    public func advance(glyph: UInt32) -> Float { Float(hb_font_get_glyph_h_advance(hbFont, glyph)) }

    /// A glyph's vertical advance in font units (positive: down the line).
    public func verticalAdvance(glyph: UInt32) -> Float { Float(-hb_font_get_glyph_v_advance(hbFont, glyph)) }

    /// How far a glyph's vertical origin is from its horizontal one, in font units (y up).
    public func verticalOrigin(glyph: UInt32) -> (x: Float, y: Float) {
        var x: hb_position_t = 0, y: hb_position_t = 0
        _ = hb_font_get_glyph_v_origin(hbFont, glyph, &x, &y)
        return (Float(x), Float(y))
    }

    public func glyphName(_ glyph: UInt32) -> String? {
        var buffer = [CChar](repeating: 0, count: 128)
        guard hb_font_get_glyph_name(hbFont, glyph, &buffer, UInt32(buffer.count)) != 0 else { return nil }
        let name = String(cString: buffer)
        return name.isEmpty ? nil : name
    }

    /// The glyph named `name`, or 0.
    public func glyph(named name: String) -> UInt32 {
        var glyph: UInt32 = 0
        return hb_font_get_glyph_from_name(hbFont, name, -1, &glyph) != 0 ? glyph : 0
    }

    /// The font file's bytes: the data it was opened from, or the file's.
    public var fileData: [UInt8]? {
        if let bytes { return Array(bytes) }
        return FileManager.default.contents(atPath: path).map { [UInt8]($0) }
    }

    /// The tags of the font's tables, in the order the file lists them.
    public var tableTags: [UInt32] {
        let face = hb_font_get_face(hbFont)
        var count: UInt32 = 64
        var tags = [hb_tag_t](repeating: 0, count: 64)
        let total = hb_face_get_table_tags(face, 0, &count, &tags)
        if total > 64 {
            count = total
            tags = [hb_tag_t](repeating: 0, count: Int(total))
            _ = hb_face_get_table_tags(face, 0, &count, &tags)
        }
        return Array(tags.prefix(Int(count)))
    }

    public func hasTable(_ tag: String) -> Bool { tableTags.contains(FontVariation(tag, 0).tag) }

    /// A table's bytes, or nil when the font has no such table.
    public func tableData(_ tag: UInt32) -> [UInt8]? {
        let face = hb_font_get_face(hbFont)
        guard let blob = hb_face_reference_table(face, tag) else { return nil }
        defer { hb_blob_destroy(blob) }
        var length: UInt32 = 0
        guard let data = hb_blob_get_data(blob, &length), length > 0 else { return tableTags.contains(tag) ? [] : nil }
        return data.withMemoryRebound(to: UInt8.self, capacity: Int(length)) { Array(UnsafeBufferPointer(start: $0, count: Int(length))) }
    }

    /// The characters the font has glyphs for.
    public var coveredScalars: [Unicode.Scalar] {
        let set = hb_set_create()
        defer { hb_set_destroy(set) }
        hb_face_collect_unicodes(hb_font_get_face(hbFont), set)
        var result: [Unicode.Scalar] = []
        var codepoint: hb_codepoint_t = UInt32.max  // HB_SET_VALUE_INVALID: start before the first.
        while hb_set_next(set, &codepoint) != 0 {
            if let s = Unicode.Scalar(codepoint) { result.append(s) }
        }
        return result
    }

    /// The caret positions inside a ligature glyph, in font units from its origin.
    public func ligatureCarets(glyph: UInt32) -> [Float] {
        var count: UInt32 = 16
        var carets = [hb_position_t](repeating: 0, count: 16)
        let total = hb_ot_layout_get_ligature_carets(hbFont, HB_DIRECTION_LTR, glyph, 0, &count, &carets)
        guard total > 0 else { return [] }
        return carets.prefix(Int(min(count, total))).map(Float.init)
    }

    /// The OpenType layout features the font has (GSUB and GPOS), as tags.
    public var featureTags: [UInt32] {
        let face = hb_font_get_face(hbFont)
        var result: [UInt32] = []
        for table in [FontVariation("GSUB", 0).tag, FontVariation("GPOS", 0).tag] {
            var count: UInt32 = 128
            var tags = [hb_tag_t](repeating: 0, count: 128)
            _ = hb_ot_layout_table_get_feature_tags(face, table, 0, &count, &tags)
            for tag in tags.prefix(Int(count)) where !result.contains(tag) { result.append(tag) }
        }
        return result
    }
}
