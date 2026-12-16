import CHarfBuzz

/// One paragraph's text shaped once, for callers that break lines themselves (UIKit's TextKit 1 typesetter,
/// whose line fragments can each have their own width). Fonts are picked per grapheme cluster with the same
/// fallback rules as `TextLayout`, and each scalar gets its cluster's advance (on the cluster's first scalar).
public struct ShapedParagraph: Sendable {
    public struct Glyph: Sendable {
        public var glyph: UInt32
        /// The scalar (index into `scalars`) this glyph's cluster starts at.
        public var cluster: Int
        public var advance: Float
        /// Offset from the pen position, y down.
        public var offset: SIMD2<Float>
    }

    /// Glyphs of one face and span, in visual (left-to-right) order.
    public struct Run: Sendable {
        public var face: FontFace
        public var span: Int
        public var size: Float
        /// The scalars the run covers.
        public var range: Range<Int>
        public var glyphs: [Glyph]
    }

    public private(set) var scalars: [Unicode.Scalar] = []
    /// Each scalar's span (index into the spans the paragraph was made from).
    public private(set) var spanOfScalar: [Int] = []
    /// Each scalar's UTF-16 offset from the paragraph's start.
    public private(set) var utf16Offsets: [Int] = []
    /// Each scalar's advance: its cluster's, on the cluster's first scalar, 0 on the others.
    public private(set) var advances: [Float] = []
    /// Whether a scalar starts a grapheme cluster (only there can a line break or a caret stop).
    public private(set) var clusterStarts: [Bool] = []
    public private(set) var runs: [Run] = []
    /// The UTF-16 length of the paragraph.
    public private(set) var utf16Length = 0

    public init(spans: [TextSpan], fonts: FontCollection?) {
        var faces: [FontFace] = []
        for (i, span) in spans.enumerated() {
            for s in span.text.unicodeScalars {
                scalars.append(s)
                spanOfScalar.append(i)
                faces.append(span.face)
                utf16Offsets.append(utf16Length)
                utf16Length += s.utf16.count
            }
        }
        advances = Array(repeating: 0, count: scalars.count)
        clusterStarts = Array(repeating: false, count: scalars.count)
        guard !scalars.isEmpty else { return }
        // Fonts per grapheme cluster, as `TextLayout` picks them.
        var i = 0
        for cluster in String(String.UnicodeScalarView(scalars)) {
            let count = cluster.unicodeScalars.count
            let range = i..<min(i + count, scalars.count)
            i += count
            guard let first = range.first else { break }
            clusterStarts[first] = true
            let base = scalars[first]
            var face = faces[first]
            let span = spans[spanOfScalar[first]]
            if Self.wantsEmojiPresentation(cluster) {
                if !(face.hasColorGlyphs && face.hasGlyph(for: base)), let emoji = fonts?.emojiFallback(for: base) {
                    face = emoji
                } else if !face.hasGlyph(for: base), let fb = fonts?.fallback(for: base, weight: span.face.isBold ? 700 : 400, italic: span.face.isItalic) {
                    face = fb
                }
            } else if !base.properties.isWhitespace, base.value != 0xFFFC, !face.hasGlyph(for: base),
                      let fb = fonts?.fallback(for: base, weight: span.face.isBold ? 700 : 400, italic: span.face.isItalic) {
                face = fb
            }
            for k in range { faces[k] = face }
        }
        let codepoints = scalars.map(\.value)
        var start = 0
        while start < scalars.count {
            var end = start + 1
            while end < scalars.count, spanOfScalar[end] == spanOfScalar[start], faces[end] === faces[start] { end += 1 }
            let span = spans[spanOfScalar[start]]
            let glyphs = Self.shape(codepoints, range: start..<end, face: faces[start], span: span)
            runs.append(Run(face: faces[start], span: spanOfScalar[start], size: span.size, range: start..<end, glyphs: glyphs))
            start = end
        }
        for run in runs {
            for g in run.glyphs where advances.indices.contains(g.cluster) { advances[g.cluster] += g.advance }
        }
    }

    static func shape(_ text: [UInt32], range: Range<Int>, face: FontFace, span: TextSpan) -> [Glyph] {
        let buffer = hb_buffer_create()
        defer { hb_buffer_destroy(buffer) }
        text.withUnsafeBufferPointer {
            hb_buffer_add_utf32(buffer, $0.baseAddress, Int32($0.count), UInt32(range.lowerBound), Int32(range.count))
        }
        hb_buffer_guess_segment_properties(buffer)
        hb_shape(face.hbFont, buffer, nil, 0)
        var count: UInt32 = 0
        guard let infos = hb_buffer_get_glyph_infos(buffer, &count), let positions = hb_buffer_get_glyph_positions(buffer, &count) else { return [] }
        let scale = span.size / face.unitsPerEm
        var glyphs: [Glyph] = []
        glyphs.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            let p = positions[i]
            glyphs.append(Glyph(glyph: infos[i].codepoint, cluster: Int(infos[i].cluster),
                                advance: Float(p.x_advance) * scale + span.kern,
                                offset: SIMD2(Float(p.x_offset) * scale, -Float(p.y_offset) * scale)))
        }
        return glyphs
    }

    /// Whether a grapheme cluster shows as an emoji (the same rule `TextLayout` uses).
    static func wantsEmojiPresentation(_ cluster: Character) -> Bool {
        let scalars = cluster.unicodeScalars
        guard let base = scalars.first, base.properties.isEmoji else { return false }
        var sequence = false
        for s in scalars.dropFirst() {
            switch s.value {
            case 0xFE0E: return false
            case 0xFE0F, 0x20E3: return true
            case 0x200D, 0x1F3FB...0x1F3FF, 0xE0020...0xE007F, 0x1F1E6...0x1F1FF: sequence = true
            default: break
            }
        }
        return sequence || base.properties.isEmojiPresentation
    }

    /// Whether a line may break after `s` (before `next`): the rule `TextLayout` uses.
    public static func canBreak(after s: Unicode.Scalar, before next: Unicode.Scalar?) -> Bool {
        if s.properties.isWhitespace && s != "\u{00A0}" { return true }
        if s == "-" || s == "\u{2010}" || s == "/" { return true }
        func ideographic(_ s: Unicode.Scalar) -> Bool {
            s.properties.isIdeographic || (0x3040...0x30FF).contains(s.value) || (0xAC00...0xD7AF).contains(s.value)
        }
        if ideographic(s) || next.map(ideographic) == true { return true }
        return false
    }

    /// Characters a line mustn't start with (UAX #14's IN, CL, CP, EX and IS classes, simplified).
    public static func noBreakBefore(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x2024, 0x2025, 0x2026, 0x21, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x5D, 0x7D,
             0x3001, 0x3002, 0xFF0C, 0xFF0E, 0x300D, 0x300F, 0xFF09: return true
        default: return false
        }
    }
}

extension PositionedRun {
    /// The memberwise initializer, for other modules.
    public static func make(face: FontFace, size: Float, tag: Int, glyphs: [UInt32], positions: [SIMD2<Float>]) -> PositionedRun {
        PositionedRun(face: face, size: size, tag: tag, glyphs: glyphs, positions: positions)
    }
}

extension TextLine {
    /// The memberwise initializer, for other modules.
    public static func make(runs: [PositionedRun], scalarRange: Range<Int>, utf16Range: Range<Int>, origin: SIMD2<Float>, width: Float,
                            ascent: Float, descent: Float, height: Float, carets: [CaretStop]) -> TextLine {
        TextLine(runs: runs, scalarRange: scalarRange, utf16Range: utf16Range, origin: origin, width: width, ascent: ascent,
                 descent: descent, height: height, carets: carets)
    }
}
