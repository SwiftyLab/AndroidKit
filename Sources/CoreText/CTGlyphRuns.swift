import CoreGraphics
import Foundation
import TextEngine

// The glyph-level side of lines and runs: a run's text shaped with HarfBuzz in its font, typesetters, and the
// lines made from other lines (truncated, justified).

/// The font CoreText sets text without a font in: Helvetica 12 on iOS, the system's sans serif here.
var _CTDefaultFont: CTFont { CTFont(_spec: _CTFontSpec(family: _CTFontSystem.systemFamily, size: 12)) }

/// A run's glyphs, positions (from the line's origin, y up), advances and the characters they come from.
final class _CTRunGlyphs: @unchecked Sendable {
    let font: CTFont
    let hasFace: Bool
    let glyphs: [CGGlyph]
    let positions: [CGPoint]
    let advances: [CGSize]
    /// Each glyph's offset from where its advance puts it (HarfBuzz's mark and kerning offsets).
    let origins: [CGPoint]
    let indices: [CFIndex]
    let isRightToLeft: Bool
    private let lock = NSLock()
    private var buffers: [UnsafeMutableRawPointer] = []

    init(_ layout: _CTRunLayout, string: NSAttributedString) {
        let font = (layout.attributes[NSAttributedString.Key(kCTFontAttributeName as String)] as? CTFont) ?? _CTDefaultFont
        self.font = font
        var glyphs: [CGGlyph] = [], positions: [CGPoint] = [], advances: [CGSize] = [], origins: [CGPoint] = [], indices: [CFIndex] = []
        var rtl = false
        let face = font._ctFace
        hasFace = face != nil
        if let face {
            let ns = string.string as NSString
            let text = NSMaxRange(layout.range) <= ns.length ? ns.substring(with: layout.range) : ""
            var scalars: [Unicode.Scalar] = []
            var offsets: [Int] = []
            var offset = 0
            for s in text.unicodeScalars {
                if !(s == "\n" || s == "\r" || s == "\u{2028}" || s == "\u{2029}") {
                    scalars.append(s)
                    offsets.append(offset)
                }
                offset += s.utf16.count
            }
            let kern = (layout.attributes[NSAttributedString.Key(kCTKernAttributeName as String)] as? NSNumber)?.floatValue ?? 0
            let span = TextSpan(text: String(String.UnicodeScalarView(scalars)), face: face, size: Float(font._ctSpec.size), kern: kern)
            let shaped = ShapedParagraph(spans: [span], fonts: _CTFontSystem.collection)
            var x = layout.x
            for run in shaped.runs {
                for g in run.glyphs {
                    glyphs.append(CGGlyph(truncatingIfNeeded: g.glyph))
                    let origin = CGPoint(x: CGFloat(g.offset.x), y: -CGFloat(g.offset.y))
                    origins.append(origin)
                    positions.append(CGPoint(x: x + origin.x, y: origin.y))
                    advances.append(CGSize(width: CGFloat(g.advance), height: 0))
                    indices.append(layout.range.location + (g.cluster < offsets.count ? offsets[g.cluster] : 0))
                    x += CGFloat(g.advance)
                }
            }
            rtl = indices.count > 1 && indices.first! > indices.last!
        }
        self.glyphs = glyphs
        self.positions = positions
        self.advances = advances
        self.origins = origins
        self.indices = indices
        isRightToLeft = rtl
    }

    deinit { for b in buffers { b.deallocate() } }

    /// A copy of `values` that lives as long as the run, for the `…Ptr` functions.
    func pointer<T>(to values: [T]) -> UnsafePointer<T>? {
        guard !values.isEmpty else { return nil }
        let buffer = UnsafeMutablePointer<T>.allocate(capacity: values.count)
        buffer.initialize(from: values, count: values.count)
        lock.withLock { buffers.append(UnsafeMutableRawPointer(buffer)) }
        return UnsafePointer(buffer)
    }

    lazy var glyphsPointer = pointer(to: glyphs)
    lazy var positionsPointer = pointer(to: positions)
    lazy var advancesPointer = pointer(to: advances)
    lazy var indicesPointer = pointer(to: indices)

    /// The glyphs `range` stands for: all from its start when its length is 0.
    func resolve(_ range: CFRange) -> Range<Int> {
        let start = min(max(range.location, 0), glyphs.count)
        let end = range.length > 0 ? min(start + range.length, glyphs.count) : glyphs.count
        return start..<end
    }
}

// MARK: Run glyphs

private func _copy<T>(_ values: [T], _ range: Range<Int>, into buffer: UnsafeMutablePointer<T>) {
    for (i, v) in values[range].enumerated() { buffer[i] = v }
}

public func CTRunGetGlyphs(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGGlyph>) {
    let g = run.glyphs
    _copy(g.glyphs, g.resolve(range), into: buffer)
}

@discardableResult
public func CTRunGetGlyphsPtr(_ run: CTRun) -> UnsafePointer<CGGlyph>? { run.glyphs.glyphsPointer }

/// The glyphs' positions from the line's origin.
public func CTRunGetPositions(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGPoint>) {
    let g = run.glyphs
    _copy(g.positions, g.resolve(range), into: buffer)
}

@discardableResult
public func CTRunGetPositionsPtr(_ run: CTRun) -> UnsafePointer<CGPoint>? { run.glyphs.positionsPointer }

public func CTRunGetAdvances(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGSize>) {
    let g = run.glyphs
    _copy(g.advances, g.resolve(range), into: buffer)
}

@discardableResult
public func CTRunGetAdvancesPtr(_ run: CTRun) -> UnsafePointer<CGSize>? { run.glyphs.advancesPointer }

/// The index in the string of the character each glyph comes from.
public func CTRunGetStringIndices(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CFIndex>) {
    let g = run.glyphs
    _copy(g.indices, g.resolve(range), into: buffer)
}

@discardableResult
public func CTRunGetStringIndicesPtr(_ run: CTRun) -> UnsafePointer<CFIndex>? { run.glyphs.indicesPointer }

/// The advances and the glyphs' offsets from where the advances put them.
public func CTRunGetBaseAdvancesAndOrigins(_ runRef: CTRun, _ range: CFRange, _ advancesBuffer: UnsafeMutablePointer<CGSize>?,
                                           _ originsBuffer: UnsafeMutablePointer<CGPoint>?) {
    let g = runRef.glyphs
    let r = g.resolve(range)
    if let advancesBuffer { _copy(g.advances, r, into: advancesBuffer) }
    if let originsBuffer { _copy(g.origins, r, into: originsBuffer) }
}

@discardableResult
public func CTRunGetStatus(_ run: CTRun) -> CTRunStatus {
    let g = run.glyphs
    var status: CTRunStatus = []
    if g.isRightToLeft { status.insert(.rightToLeft) }
    if zip(g.indices, g.indices.dropFirst()).contains(where: { g.isRightToLeft ? $0 < $1 : $0 > $1 }) { status.insert(.nonMonotonic) }
    if CTFontGetMatrix(g.font) != .identity { status.insert(.hasNonIdentityMatrix) }
    return status
}

/// The run's font's matrix: the text matrix its glyphs are drawn with.
@discardableResult
public func CTRunGetTextMatrix(_ run: CTRun) -> CGAffineTransform { CTFontGetMatrix(run.glyphs.font) }

/// The ink box of glyphs `range`, from the line's origin (y up).
@discardableResult
public func CTRunGetImageBounds(_ run: CTRun, _ context: CGContext?, _ range: CFRange) -> CGRect {
    let g = run.glyphs
    let r = g.resolve(range)
    guard !r.isEmpty else { return .zero }
    var rects = [CGRect](repeating: .zero, count: r.count)
    let glyphs = Array(g.glyphs[r])
    _ = CTFontGetBoundingRectsForGlyphs(g.font, .horizontal, glyphs, &rects, glyphs.count)
    var union = CGRect.null
    for (rect, p) in zip(rects, g.positions[r]) where !rect.isEmpty { union = union.union(rect.offsetBy(dx: p.x, dy: p.y)) }
    return union.standardizedOrZero
}

/// Draws glyphs `range` with the line's origin at the context's text position, in the run's foreground color.
public func CTRunDraw(_ run: CTRun, _ context: CGContext, _ range: CFRange) {
    let g = run.glyphs
    let r = g.resolve(range)
    guard !r.isEmpty else { return }
    context.saveGState()
    defer { context.restoreGState() }
    let ctColor = run.layout.attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)]
    if let color = ctColor as? CGColor {
        context.setFillColor(color)
    } else if let carrier = (ctColor ?? run.layout.attributes[NSAttributedString.Key("NSColor")]) as? _CTColorCarrying {
        context.setFillColor(carrier._ctCGColor)
    }
    let glyphs = Array(g.glyphs[r]), positions = Array(g.positions[r])
    CTFontDrawGlyphs(g.font, glyphs, positions, glyphs.count, context)
}

/// A color object that has a `CGColor`: UIKit's `UIColor`.
public protocol _CTColorCarrying {
    var _ctCGColor: CGColor { get }
}

extension CGRect {
    var standardizedOrZero: CGRect { isNull ? .zero : standardized }
}

// MARK: Lines from lines

/// The line, with characters cut where it overflows `width` and `truncationToken` put in their place (no token
/// when nil); the line itself when it fits, nil when not even the token fits.
@discardableResult
public func CTLineCreateTruncatedLine(_ line: CTLine, _ width: Double, _ truncationType: CTLineTruncationType,
                                      _ truncationToken: CTLine?) -> CTLine? {
    let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
    if lineWidth <= width { return line }
    let tokenWidth = truncationToken.map { CTLineGetTypographicBounds($0, nil, nil, nil) } ?? 0
    guard tokenWidth <= width else { return nil }
    let available = CGFloat(width - tokenWidth)
    let range = line.layout.range
    let source = line.string.attributedSubstring(from: range)
    let token = truncationToken.map { $0.string.attributedSubstring(from: $0.layout.range) } ?? NSAttributedString(string: "")
    let ns = source.string as NSString
    // Cluster boundaries, so a cut never splits a character.
    var bounds: [Int] = [0]
    var i = 0
    while i < ns.length { i = NSMaxRange(ns.rangeOfComposedCharacterSequence(at: i)); bounds.append(i) }
    func x(_ index: Int) -> CGFloat { line.offset(of: range.location + index) }
    let total = x(ns.length)
    let result = NSMutableAttributedString(string: "")
    switch truncationType {
    case .end:
        let keep = bounds.last { x($0) <= available } ?? 0
        result.append(source.attributedSubstring(from: NSRange(location: 0, length: keep)))
        result.append(token)
    case .start:
        let from = bounds.first { total - x($0) <= available } ?? ns.length
        result.append(token)
        result.append(source.attributedSubstring(from: NSRange(location: from, length: ns.length - from)))
    case .middle:
        let half = available / 2
        let head = bounds.last { x($0) <= half } ?? 0
        let tail = bounds.first { $0 >= head && total - x($0) <= available - x(head) } ?? ns.length
        result.append(source.attributedSubstring(from: NSRange(location: 0, length: head)))
        result.append(token)
        result.append(source.attributedSubstring(from: NSRange(location: tail, length: ns.length - tail)))
    }
    return CTLineCreateWithAttributedString(result)
}

/// The line stretched to `justificationWidth` by widening its spaces (or, without spaces, the gaps between its
/// characters): fully at factor 1, not at all at 0. Nil when there's nothing to widen.
@discardableResult
public func CTLineCreateJustifiedLine(_ line: CTLine, _ justificationFactor: CGFloat, _ justificationWidth: Double) -> CTLine? {
    let range = line.layout.range
    let source = NSMutableAttributedString(attributedString: line.string.attributedSubstring(from: range))
    let ns = source.string as NSString
    let factor = min(max(justificationFactor, 0), 1)
    let used = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
    let extra = CGFloat(justificationWidth - used) * factor
    guard factor > 0, extra > 0 else { return CTLineCreateWithAttributedString(source) }
    var end = ns.length
    while end > 0, let s = Unicode.Scalar(ns.character(at: end - 1)), s.properties.isWhitespace { end -= 1 }
    var gaps = (0..<end).filter { ns.character(at: $0) == 0x20 }
    if gaps.isEmpty {
        var j = 0
        while j < end {
            let next = NSMaxRange(ns.rangeOfComposedCharacterSequence(at: j))
            if next < end { gaps.append(next - 1) }
            j = next
        }
    }
    guard !gaps.isEmpty else { return nil }
    let each = extra / CGFloat(gaps.count)
    let kernKey = NSAttributedString.Key(kCTKernAttributeName as String)
    for gap in gaps {
        let current = (source.attribute(kernKey, at: gap, effectiveRange: nil) as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
        source.addAttribute(kernKey, value: NSNumber(value: Double(current + each)), range: NSRange(location: gap, length: 1))
    }
    return CTLineCreateWithAttributedString(source)
}

/// Calls `block` for each character's leading and trailing caret: its offset from the line's origin, the
/// character's index, and whether it's the leading edge. Setting the last argument to true stops.
public func CTLineEnumerateCaretOffsets(_ line: CTLine, _ block: @escaping (Double, CFIndex, Bool, UnsafeMutablePointer<Bool>) -> Void) {
    let range = line.layout.range
    let ns = line.string.string as NSString
    var stop = false
    var i = range.location
    while i < NSMaxRange(range), i < ns.length {
        let next = NSMaxRange(ns.rangeOfComposedCharacterSequence(at: i))
        if let s = Unicode.Scalar(ns.character(at: i)), s == "\n" || s == "\r" { break }
        let leading = line.offset(of: i), trailing = line.offset(of: next)
        for index in i..<next {
            block(Double(leading), index, true, &stop)
            if stop { return }
            block(Double(trailing), index, false, &stop)
            if stop { return }
        }
        i = next
    }
}

/// The line's bounds from its origin (y up): typographic (with its leading, unless excluded), or the glyphs'
/// ink with `.useGlyphPathBounds` (and `.useOpticalBounds`, the same here).
@discardableResult
public func CTLineGetBoundsWithOptions(_ line: CTLine, _ options: CTLineBoundsOptions) -> CGRect {
    if options.contains(.useGlyphPathBounds) || options.contains(.useOpticalBounds) { return CTLineGetImageBounds(line, nil) }
    var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
    var width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    if options.contains(.excludeTypographicLeading) { leading = 0 }
    if options.contains(.useHangingPunctuation) { width -= CGFloat(CTLineGetTrailingWhitespaceWidth(line)) }
    return CGRect(x: 0, y: -descent - leading, width: max(0, width), height: ascent + descent + leading)
}

// MARK: Typesetters

/// Breaks an attributed string into lines: where they may break, and lines of any range of it.
public final class CTTypesetter: @unchecked Sendable {
    let string: NSAttributedString
    let options: [AnyHashable: Any]?

    init(string: NSAttributedString, options: [AnyHashable: Any]?) {
        self.string = NSAttributedString(attributedString: string)
        self.options = options
    }

    /// The characters `range` laid out as one line, with ranges in the whole string.
    func line(_ range: CFRange) -> CTLine {
        let r = _resolved(range, in: string)
        let part = string.attributedSubstring(from: r)
        let lines = _CTTextEngines.engine(for: part)?.lines(of: part, width: .infinity) ?? []
        var layout = _joined(lines, length: r.length)
        layout.range = r
        layout.carets = layout.carets.map { ($0.index + r.location, $0.x) }
        layout.runs = layout.runs.map { var run = $0; run.range.location += r.location; return run }
        return CTLine(string: string, layout: layout)
    }

    /// How many characters from `start` fit on a line `width` wide, breaking where the engine would.
    func lineBreak(from start: CFIndex, width: Double) -> CFIndex {
        guard start < string.length else { return 0 }
        let part = string.attributedSubstring(from: NSRange(location: start, length: string.length - start))
        guard let first = _CTTextEngines.engine(for: part)?.lines(of: part, width: CGFloat(max(width, 0.01))).first else {
            return string.length - start
        }
        return max(1, first.range.length)
    }

    /// How many characters from `start` fit in `width`, cut at a character cluster.
    func clusterBreak(from start: CFIndex, width: Double) -> CFIndex {
        guard start < string.length else { return 0 }
        let l = line(CFRange(location: start, length: string.length - start))
        let ns = string.string as NSString
        var end = start
        var fit = 0
        while end < ns.length {
            let next = NSMaxRange(ns.rangeOfComposedCharacterSequence(at: end))
            if ns.character(at: end) == 0x0A { fit = next - start; break }
            guard Double(l.offset(of: next) - l.offset(of: start)) <= width else { break }
            end = next
            fit = end - start
        }
        return max(fit, min(1, ns.length - start))
    }
}

@discardableResult
public func CTTypesetterCreateWithAttributedString(_ string: CFAttributedString) -> CTTypesetter {
    CTTypesetter(string: string, options: nil)
}

/// The options (`kCTTypesetterOptionForcedEmbeddingLevel`, …) are kept but don't change the layout.
@discardableResult
public func CTTypesetterCreateWithAttributedStringAndOptions(_ string: CFAttributedString, _ options: CFDictionary?) -> CTTypesetter? {
    CTTypesetter(string: string, options: options)
}

@discardableResult
public func CTTypesetterCreateLine(_ typesetter: CTTypesetter, _ stringRange: CFRange) -> CTLine { typesetter.line(stringRange) }

/// The same; the offset (where tab stops are measured from) isn't used.
@discardableResult
public func CTTypesetterCreateLineWithOffset(_ typesetter: CTTypesetter, _ stringRange: CFRange, _ offset: Double) -> CTLine {
    typesetter.line(stringRange)
}

@discardableResult
public func CTTypesetterSuggestLineBreak(_ typesetter: CTTypesetter, _ startIndex: CFIndex, _ width: Double) -> CFIndex {
    typesetter.lineBreak(from: startIndex, width: width)
}

/// The same, for a line starting `offset` in: it has that much less room.
@discardableResult
public func CTTypesetterSuggestLineBreakWithOffset(_ typesetter: CTTypesetter, _ startIndex: CFIndex, _ width: Double, _ offset: Double) -> CFIndex {
    typesetter.lineBreak(from: startIndex, width: width - offset)
}

@discardableResult
public func CTTypesetterSuggestClusterBreak(_ typesetter: CTTypesetter, _ startIndex: CFIndex, _ width: Double) -> CFIndex {
    typesetter.clusterBreak(from: startIndex, width: width)
}

/// The same, for a line starting `offset` in.
@discardableResult
public func CTTypesetterSuggestClusterBreakWithOffset(_ typesetter: CTTypesetter, _ startIndex: CFIndex, _ width: Double, _ offset: Double) -> CFIndex {
    typesetter.clusterBreak(from: startIndex, width: width - offset)
}

@discardableResult
public func CTFramesetterCreateWithTypesetter(_ typesetter: CTTypesetter) -> CTFramesetter { CTFramesetter(typesetter: typesetter) }

@discardableResult
public func CTFramesetterGetTypesetter(_ framesetter: CTFramesetter) -> CTTypesetter { framesetter.typesetter }

/// The attributes the frame was made with.
@discardableResult
public func CTFrameGetFrameAttributes(_ frame: CTFrame) -> CFDictionary? { frame.attributes }

// MARK: Type IDs

@discardableResult
public func CTLineGetTypeID() -> CFTypeID { 73 }
@discardableResult
public func CTRunGetTypeID() -> CFTypeID { 74 }
@discardableResult
public func CTFramesetterGetTypeID() -> CFTypeID { 77 }
@discardableResult
public func CTFrameGetTypeID() -> CFTypeID { 78 }
@discardableResult
public func CTTypesetterGetTypeID() -> CFTypeID { 79 }
