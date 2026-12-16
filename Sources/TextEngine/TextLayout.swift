import CHarfBuzz

/// A stretch of text with one style. `tag` is the caller's, carried through to the laid-out runs
/// (UIKit uses it for color, underline and the like).
public struct TextSpan: Sendable {
    public var text: String
    public var face: FontFace
    public var size: Float
    /// Extra space after each character, in the size's unit (`NSAttributedString.Key.kern`).
    public var kern: Float
    /// Shift up from the baseline (`.baselineOffset`).
    public var baselineOffset: Float
    public var tag: Int

    public init(text: String, face: FontFace, size: Float, kern: Float = 0, baselineOffset: Float = 0, tag: Int = 0) {
        self.text = text
        self.face = face
        self.size = size
        self.kern = kern
        self.baselineOffset = baselineOffset
        self.tag = tag
    }
}

public enum TextAlignment: Sendable { case left, center, right, justified, natural }

public enum LineBreakMode: Sendable {
    case wordWrap, charWrap, clip, truncateHead, truncateTail, truncateMiddle
    var truncates: Bool { self == .truncateHead || self == .truncateTail || self == .truncateMiddle }
}

public struct ParagraphStyle: Sendable {
    public var alignment: TextAlignment = .natural
    public var lineBreakMode: LineBreakMode = .wordWrap
    public var lineSpacing: Float = 0
    public var paragraphSpacing: Float = 0
    public var lineHeightMultiple: Float = 0
    public var minimumLineHeight: Float = 0
    public var maximumLineHeight: Float = 0
    public var firstLineHeadIndent: Float = 0
    public var headIndent: Float = 0
    public init() {}
}

/// Glyphs of one face and style on a line, positioned in the layout's coordinates (points, y down).
public struct PositionedRun: Sendable {
    public var face: FontFace
    public var size: Float
    public var tag: Int
    public var glyphs: [UInt32]
    /// Each glyph's pen position: x from the layout's left, y the baseline (offsets applied).
    public var positions: [SIMD2<Float>]
}

public struct TextLine: Sendable {
    public var runs: [PositionedRun]
    /// Where the line's text sits in the whole string, in Unicode scalars and in UTF-16 units.
    public var scalarRange: Range<Int>
    public var utf16Range: Range<Int>
    public var origin: SIMD2<Float>
    public var width: Float
    public var ascent: Float
    public var descent: Float
    public var height: Float
    /// Where a caret can stand on the line, in order: each character's UTF-16 offset in the whole string and
    /// the x of its leading edge, then the line's end (`utf16Range.upperBound`).
    public var carets: [CaretStop] = []
    public var baseline: Float { origin.y + ascent }

    public init(runs: [PositionedRun], scalarRange: Range<Int>, utf16Range: Range<Int>, origin: SIMD2<Float>, width: Float,
                ascent: Float, descent: Float, height: Float, carets: [CaretStop] = []) {
        self.runs = runs
        self.scalarRange = scalarRange
        self.utf16Range = utf16Range
        self.origin = origin
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.height = height
        self.carets = carets
    }
}

/// A caret position on a line: a UTF-16 offset into the laid-out string and its x in the layout.
public struct CaretStop: Equatable, Sendable {
    public var utf16Offset: Int
    public var x: Float
    public init(utf16Offset: Int, x: Float) { self.utf16Offset = utf16Offset; self.x = x }
}

/// Text laid out in a width: lines of positioned glyphs.
public struct TextLayout: Sendable {
    public var lines: [TextLine]
    /// The size the text uses: the widest line and the total height.
    public var size: SIMD2<Float>
    /// Whether text was cut off by `maximumLines` or truncation.
    public var isTruncated: Bool

    public init(lines: [TextLine] = [], size: SIMD2<Float> = .zero, isTruncated: Bool = false) {
        self.lines = lines
        self.size = size
        self.isTruncated = isTruncated
    }

    /// Lays out spans in `width` (`.infinity` for one line per paragraph) with at most `maximumLines` (0 = any).
    public static func make(_ spans: [TextSpan], width: Float = .infinity, maximumLines: Int = 0,
                            style: ParagraphStyle = ParagraphStyle(), fonts: FontCollection? = nil) -> TextLayout {
        var engine = LayoutEngine(spans: spans, width: width, maxLines: maximumLines, style: style, fonts: fonts)
        return engine.run()
    }

    /// Calls `body` for every glyph: face, size, glyph id, pen position (baseline) and the span's tag.
    public func forEachGlyph(_ body: (FontFace, Float, UInt32, SIMD2<Float>, Int) -> Void) {
        for line in lines {
            for run in line.runs {
                for (g, p) in zip(run.glyphs, run.positions) { body(run.face, run.size, g, p, run.tag) }
            }
        }
    }
}

// MARK: - Engine

private struct Scalar {
    var value: Unicode.Scalar
    var span: Int
    var face: FontFace
    /// The advance assigned to this scalar (the whole cluster's, on its first scalar).
    var advance: Float = 0
    var utf16Offset: Int
}

private struct ShapedGlyph {
    var glyph: UInt32
    /// Index into the paragraph's scalars.
    var cluster: Int
    var advance: Float
    var offset: SIMD2<Float>
}

private struct ShapedRun {
    var face: FontFace
    var span: Int
    var range: Range<Int>
    var glyphs: [ShapedGlyph]
}

private struct LayoutEngine {
    let spans: [TextSpan]
    let width: Float
    let maxLines: Int
    let style: ParagraphStyle
    let fonts: FontCollection?

    var lines: [TextLine] = []
    var y: Float = 0
    var truncated = false
    /// The UTF-16 offset where the paragraph being laid out starts, for lines with no characters.
    var paragraphUTF16Start = 0

    init(spans: [TextSpan], width: Float, maxLines: Int, style: ParagraphStyle, fonts: FontCollection?) {
        self.spans = spans
        self.width = width
        self.maxLines = maxLines
        self.style = style
        self.fonts = fonts
    }

    mutating func run() -> TextLayout {
        // No spans (no text, or no font to set it in): nothing to lay out, not even an empty line's metrics.
        guard !spans.isEmpty else { return TextLayout() }
        // Split into paragraphs of scalars, keeping each scalar's span.
        var paragraphs: [[Scalar]] = [[]]
        var paragraphStarts = [0]
        var paragraphUTF16Starts = [0]
        var scalarIndex = 0, utf16 = 0
        for (i, span) in spans.enumerated() {
            for s in span.text.unicodeScalars {
                if s == "\n" || s == "\u{2029}" || s == "\r" {
                    paragraphs.append([])
                    scalarIndex += 1
                    utf16 += 1
                    paragraphStarts.append(scalarIndex)
                    paragraphUTF16Starts.append(utf16)
                    continue
                }
                paragraphs[paragraphs.count - 1].append(Scalar(value: s, span: i, face: span.face, utf16Offset: utf16))
                scalarIndex += 1
                utf16 += s.utf16.count
            }
        }
        for (p, paragraph) in paragraphs.enumerated() {
            if maxLines > 0 && lines.count >= maxLines { truncated = true; break }
            paragraphUTF16Start = paragraphUTF16Starts[p]
            layoutParagraph(paragraph, start: paragraphStarts[p], isLast: p == paragraphs.count - 1)
            if p < paragraphs.count - 1 { y += style.paragraphSpacing }
        }
        let used = lines.map(\.width).max() ?? 0
        if width.isFinite { align(in: width) } else { align(in: used) }
        let height = lines.last.map { $0.origin.y + $0.height } ?? 0
        return TextLayout(lines: lines, size: SIMD2(used, height), isTruncated: truncated)
    }

    // MARK: Itemize and shape

    func itemize(_ scalars: inout [Scalar]) -> [ShapedRun] {
        // Fonts are picked per grapheme cluster, so a cluster is never split between faces: marks, joiners
        // and variation selectors stay with their base. A cluster in emoji presentation (an emoji ZWJ
        // sequence, a skin-tone modifier, a keycap, a variation selector 16 or a character that defaults to
        // emoji style) goes to a color font, even when the text face has a plain glyph for its base, as
        // with "\u{2640}\u{FE0F}". Otherwise a face that lacks the base hands it to one that has it.
        var i = 0
        for cluster in String(String.UnicodeScalarView(scalars.map(\.value))) {
            let count = cluster.unicodeScalars.count
            let range = i..<min(i + count, scalars.count)
            i += count
            guard let first = range.first else { break }
            let base = scalars[first].value
            var face = scalars[first].face
            let span = spans[scalars[first].span]
            if Self.wantsEmojiPresentation(cluster) {
                if !(face.hasColorGlyphs && face.hasGlyph(for: base)), let emoji = fonts?.emojiFallback(for: base) {
                    face = emoji
                } else if !face.hasGlyph(for: base), let fb = fonts?.fallback(for: base, weight: span.face.isBold ? 700 : 400, italic: span.face.isItalic) {
                    face = fb
                }
            } else if !base.properties.isWhitespace, !face.hasGlyph(for: base),
                      let fb = fonts?.fallback(for: base, weight: span.face.isBold ? 700 : 400, italic: span.face.isItalic) {
                face = fb
            }
            for k in range { scalars[k].face = face }
        }
        var runs: [ShapedRun] = []
        var start = 0
        while start < scalars.count {
            var end = start + 1
            while end < scalars.count, scalars[end].span == scalars[start].span, scalars[end].face === scalars[start].face { end += 1 }
            runs.append(ShapedRun(face: scalars[start].face, span: scalars[start].span, range: start..<end, glyphs: []))
            start = end
        }
        let codepoints = scalars.map(\.value.value)
        for i in runs.indices { runs[i].glyphs = shape(codepoints, runs[i]) }
        return runs
    }

    /// Whether a grapheme cluster shows as an emoji (Unicode TR51's presentation rules, simplified).
    static func wantsEmojiPresentation(_ cluster: Character) -> Bool {
        let scalars = cluster.unicodeScalars
        guard let base = scalars.first, base.properties.isEmoji else { return false }
        var sequence = false
        for s in scalars.dropFirst() {
            switch s.value {
            case 0xFE0E: return false                          // text presentation selector
            case 0xFE0F, 0x20E3: return true                   // emoji presentation, keycap
            case 0x200D, 0x1F3FB...0x1F3FF, 0xE0020...0xE007F: sequence = true // ZWJ, skin tone, tag
            case 0x1F1E6...0x1F1FF: sequence = true            // regional indicator (flag)
            default: break
            }
        }
        return sequence || base.properties.isEmojiPresentation
    }

    func shape(_ text: [UInt32], _ run: ShapedRun) -> [ShapedGlyph] {
        let span = spans[run.span]
        let buffer = hb_buffer_create()
        defer { hb_buffer_destroy(buffer) }
        text.withUnsafeBufferPointer {
            hb_buffer_add_utf32(buffer, $0.baseAddress, Int32($0.count), UInt32(run.range.lowerBound), Int32(run.range.count))
        }
        hb_buffer_guess_segment_properties(buffer)
        hb_shape(run.face.hbFont, buffer, nil, 0)
        var count: UInt32 = 0
        guard let infos = hb_buffer_get_glyph_infos(buffer, &count), let positions = hb_buffer_get_glyph_positions(buffer, &count) else { return [] }
        let scale = span.size / run.face.unitsPerEm
        var glyphs: [ShapedGlyph] = []
        glyphs.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            let p = positions[i]
            glyphs.append(ShapedGlyph(glyph: infos[i].codepoint, cluster: Int(infos[i].cluster),
                                      advance: Float(p.x_advance) * scale + span.kern,
                                      offset: SIMD2(Float(p.x_offset) * scale, -Float(p.y_offset) * scale)))
        }
        return glyphs
    }

    // MARK: Break

    mutating func layoutParagraph(_ paragraph: [Scalar], start: Int, isLast: Bool) {
        var scalars = paragraph
        let runs = itemize(&scalars)
        for run in runs {
            for g in run.glyphs where scalars.indices.contains(g.cluster) { scalars[g.cluster].advance += g.advance }
        }
        if scalars.isEmpty {
            // An empty paragraph still takes a line, with the metrics of the span it's in.
            let span = spans[min(paragraph.first?.span ?? lastSpanIndex(before: start), spans.count - 1)]
            appendLine(runs: [], scalars: scalars, range: 0..<0, paragraphStart: start, firstInParagraph: true, fallbackSpan: span)
            return
        }

        var lineStart = 0
        var first = true
        while lineStart < scalars.count {
            let indent = first ? style.firstLineHeadIndent : style.headIndent
            let available = width - indent
            let isFinalAllowed = maxLines > 0 && lines.count == maxLines - 1
            var end = lineStart
            var x: Float = 0
            var lastBreak: Int?
            while end < scalars.count {
                let s = scalars[end]
                let w = s.advance
                if x + w > available && end > lineStart && !s.value.properties.isWhitespace
                    && style.lineBreakMode != .clip && !(style.lineBreakMode.truncates && maxLines == 1) {
                    break
                }
                x += w
                end += 1
                if Self.canBreak(after: s.value, before: end < scalars.count ? scalars[end].value : nil) { lastBreak = end }
            }
            var lineEnd = end
            if end < scalars.count, style.lineBreakMode == .wordWrap || style.lineBreakMode.truncates, let b = lastBreak, b > lineStart {
                lineEnd = b
            } else if end < scalars.count, style.lineBreakMode == .wordWrap {
                // A word wider than the line breaks inside it, but not right before an ellipsis or closing
                // punctuation (UAX #14's LB13 and LB22), which would start the next line alone.
                while lineEnd - 1 > lineStart, Self.noBreakBefore(scalars[lineEnd].value) { lineEnd -= 1 }
            }
            // Truncating modes cut the last allowed line, or a single line that runs past the width.
            let moreAfter = lineEnd < scalars.count || !isLast
            if style.lineBreakMode.truncates,
               isFinalAllowed && moreAfter || measure(scalars, lineStart..<lineEnd) > available + 0.01 {
                truncated = true
                appendTruncated(runs: runs, scalars: scalars, range: lineStart..<scalars.count, available: available,
                                paragraphStart: start, indent: indent)
                return
            }
            appendLine(runs: runs, scalars: scalars, range: lineStart..<lineEnd, paragraphStart: start, firstInParagraph: first, indent: indent)
            if maxLines > 0 && lines.count >= maxLines {
                if lineEnd < scalars.count || !isLast { truncated = true }
                return
            }
            lineStart = lineEnd
            first = false
        }
    }

    func lastSpanIndex(before scalar: Int) -> Int {
        var count = 0
        for (i, s) in spans.enumerated() {
            count += s.text.unicodeScalars.count
            if count >= scalar { return i }
        }
        return max(0, spans.count - 1)
    }

    static func canBreak(after s: Unicode.Scalar, before next: Unicode.Scalar?) -> Bool {
        if s.properties.isWhitespace && s != "\u{00A0}" { return true }
        if s == "-" || s == "\u{2010}" || s == "/" { return true }
        if isIdeographic(s) || next.map(isIdeographic) == true { return true }
        return false
    }

    /// Characters a line mustn't start with: ellipses (UAX #14 class IN) and closing or ending punctuation
    /// (CL, CP, EX, IS).
    static func noBreakBefore(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x2024, 0x2025, 0x2026: return true                    // one/two-dot leader, ellipsis
        case 0x21, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x5D, 0x7D: return true // ! ) , . : ; ? ] }
        case 0x3001, 0x3002, 0xFF0C, 0xFF0E, 0x300D, 0x300F, 0xFF09: return true // CJK commas, stops, brackets
        default: return false
        }
    }

    static func isIdeographic(_ s: Unicode.Scalar) -> Bool {
        s.properties.isIdeographic || (0x3040...0x30FF).contains(s.value) || (0xAC00...0xD7AF).contains(s.value)
    }

    func measure(_ scalars: [Scalar], _ range: Range<Int>) -> Float {
        var end = range.upperBound
        while end > range.lowerBound, scalars[end - 1].value.properties.isWhitespace { end -= 1 }
        return scalars[range.lowerBound..<end].reduce(0) { $0 + $1.advance }
    }

    // MARK: Lines

    mutating func appendLine(runs: [ShapedRun], scalars: [Scalar], range: Range<Int>, paragraphStart: Int,
                             firstInParagraph: Bool, indent: Float = 0, fallbackSpan: TextSpan? = nil, extra: [PositionedRun] = [],
                             extraWidth: Float = 0) {
        var positioned: [PositionedRun] = []
        var x = indent
        var ascent: Float = 0, descent: Float = 0, gap: Float = 0
        for run in runs {
            let glyphs = run.glyphs.filter { range.contains($0.cluster) }
            guard !glyphs.isEmpty else { continue }
            let span = spans[run.span]
            let m = run.face.metrics(size: span.size)
            ascent = max(ascent, m.ascender + span.baselineOffset)
            descent = max(descent, m.descender - span.baselineOffset)
            gap = max(gap, m.lineGap)
            var out = PositionedRun(face: run.face, size: span.size, tag: span.tag, glyphs: [], positions: [])
            for g in glyphs {
                out.glyphs.append(g.glyph)
                out.positions.append(SIMD2(x + g.offset.x, g.offset.y - span.baselineOffset))
                x += g.advance
            }
            positioned.append(out)
        }
        for var run in extra {
            let m = run.face.metrics(size: run.size)
            ascent = max(ascent, m.ascender)
            descent = max(descent, m.descender)
            for i in run.positions.indices { run.positions[i].x += x }
            positioned.append(run)
        }
        x += extraWidth
        if ascent == 0 && descent == 0, let span = fallbackSpan ?? spans.first {
            let m = span.face.metrics(size: span.size)
            ascent = m.ascender
            descent = m.descender
            gap = m.lineGap
        }
        // Trailing spaces hang past the edge: they don't count toward the width.
        var width = x
        var end = range.upperBound
        while end > range.lowerBound, scalars[end - 1].value.properties.isWhitespace {
            end -= 1
            width -= scalars[end].advance
        }
        var height = ascent + descent
        if style.lineHeightMultiple > 0 { height *= style.lineHeightMultiple }
        if style.minimumLineHeight > 0 { height = max(height, style.minimumLineHeight) }
        if style.maximumLineHeight > 0 { height = min(height, style.maximumLineHeight) }
        // Extra height goes above the text, as on iOS.
        let lead = height - (ascent + descent)
        if !lines.isEmpty { y += style.lineSpacing }
        let baselineY = y + lead + ascent
        for i in positioned.indices {
            for j in positioned[i].positions.indices { positioned[i].positions[j].y += baselineY }
        }
        let utf16Start = range.isEmpty ? (range.lowerBound < scalars.count ? scalars[range.lowerBound].utf16Offset : paragraphUTF16Start)
            : scalars[range.lowerBound].utf16Offset
        let utf16End = range.isEmpty ? utf16Start
            : scalars[range.upperBound - 1].utf16Offset + scalars[range.upperBound - 1].value.utf16.count
        // Caret stops: each scalar's leading edge (a cluster's later scalars share its first one's), then the end.
        var carets: [CaretStop] = []
        carets.reserveCapacity(range.count + 1)
        var cx = indent
        for i in range {
            carets.append(CaretStop(utf16Offset: scalars[i].utf16Offset, x: cx))
            cx += scalars[i].advance
        }
        carets.append(CaretStop(utf16Offset: utf16End, x: extra.isEmpty ? cx : x))
        lines.append(TextLine(runs: positioned, scalarRange: (paragraphStart + range.lowerBound)..<(paragraphStart + range.upperBound),
                              utf16Range: utf16Start..<utf16End, origin: SIMD2(0, y), width: max(0, width),
                              ascent: lead + ascent, descent: descent, height: height, carets: carets))
        y += height
        _ = gap
    }

    /// The last line, cut to fit with an ellipsis: at the end, the start or the middle, per the mode.
    mutating func appendTruncated(runs: [ShapedRun], scalars: [Scalar], range: Range<Int>, available: Float,
                                  paragraphStart: Int, indent: Float) {
        let lastScalar = scalars[max(range.lowerBound, min(range.upperBound, scalars.count) - 1)]
        let span = spans[lastScalar.span]
        let face = lastScalar.face.hasGlyph(for: "\u{2026}") ? lastScalar.face : span.face
        let ellipsis = shape(["\u{2026}".unicodeScalars.first!.value], ShapedRun(face: face, span: lastScalar.span, range: 0..<1, glyphs: []))
        let ellipsisWidth = ellipsis.reduce(0) { $0 + $1.advance }
        var pen: Float = 0
        var positions: [SIMD2<Float>] = []
        for g in ellipsis { positions.append(SIMD2(pen + g.offset.x, g.offset.y)); pen += g.advance }
        let ellipsisRun = PositionedRun(face: face, size: span.size, tag: span.tag, glyphs: ellipsis.map(\.glyph), positions: positions)
        let room = max(0, available - ellipsisWidth)
        var end = range.lowerBound
        var x: Float = 0
        while end < range.upperBound, x + scalars[end].advance <= room { x += scalars[end].advance; end += 1 }
        // Prefer cutting at a word boundary, and drop trailing spaces before the ellipsis.
        while end > range.lowerBound, scalars[end - 1].value.properties.isWhitespace { end -= 1 }
        appendLine(runs: runs, scalars: scalars, range: range.lowerBound..<end, paragraphStart: paragraphStart,
                   firstInParagraph: false, indent: indent, extra: [ellipsisRun], extraWidth: ellipsisWidth)
    }

    // MARK: Align

    mutating func align(in width: Float) {
        for i in lines.indices {
            let free = width - lines[i].width
            let dx: Float
            switch style.alignment {
            case .left, .natural, .justified: dx = 0
            case .center: dx = free / 2
            case .right: dx = free
            }
            guard dx != 0 else { continue }
            lines[i].origin.x += dx
            for c in lines[i].carets.indices { lines[i].carets[c].x += dx }
            for r in lines[i].runs.indices {
                for p in lines[i].runs[r].positions.indices { lines[i].runs[r].positions[p].x += dx }
            }
        }
    }
}
