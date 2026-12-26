import CoreGraphics
import Foundation

// Lines, runs and frames, set by UIKit's text engine (see TextEngine.swift). Coordinates are CoreText's: a line's
// origin is its baseline's left end, frames have y up from the bottom of their path's bounding box, and drawing
// puts glyphs upright in a y-up user space at the context's text position.

// MARK: Attribute names

// The attribute names as `NSString`, so both `as NSAttributedString.Key` and `as String` work, as with iOS's
// CFStrings. The text engine reads CoreText's foreground color (a `CGColor`) as well as UIKit's.

public var kCTFontAttributeName: NSString { "NSFont" }
public var kCTForegroundColorAttributeName: NSString { "CTForegroundColor" }
public var kCTKernAttributeName: NSString { "NSKern" }
public var kCTLigatureAttributeName: NSString { "NSLigature" }
public var kCTParagraphStyleAttributeName: NSString { "NSParagraphStyle" }
public var kCTUnderlineStyleAttributeName: NSString { "NSUnderline" }
public var kCTUnderlineColorAttributeName: NSString { "NSUnderlineColor" }
public var kCTStrokeWidthAttributeName: NSString { "NSStrokeWidth" }
public var kCTStrokeColorAttributeName: NSString { "NSStrokeColor" }
public var kCTBaselineOffsetAttributeName: NSString { "CTBaselineOffset" }

// MARK: Lines and runs

/// A line of text: its runs, metrics and characters.
public final class CTLine: @unchecked Sendable {
    let string: NSAttributedString
    let layout: _CTLineLayout
    private(set) lazy var runs: [CTRun] = layout.runs.map { CTRun(layout: $0, line: self) }

    init(string: NSAttributedString, layout: _CTLineLayout) {
        self.string = string
        self.layout = layout
    }

    /// The x of the boundary before character `index`: the nearest one the engine reported.
    func offset(of index: Int) -> CGFloat { layout.offset(of: index) }
}

extension _CTLineLayout {
    /// The x of the boundary before character `index`: the nearest one the engine reported.
    func offset(of index: Int) -> CGFloat {
        guard !carets.isEmpty else { return index <= range.location ? 0 : width }
        if let exact = carets.first(where: { $0.index == index }) { return exact.x }
        if index <= carets[0].index { return carets[0].x }
        return carets.last(where: { $0.index <= index })?.x ?? width
    }
}

/// A span of a line whose characters share their attributes.
public final class CTRun: @unchecked Sendable {
    let layout: _CTRunLayout
    /// The line's layout (a value, not the line, which holds its runs), so a run outlives its line as on iOS.
    let lineLayout: _CTLineLayout
    let string: NSAttributedString
    private let glyphLock = NSLock()
    private var shaped: _CTRunGlyphs?

    init(layout: _CTRunLayout, line: CTLine) {
        self.layout = layout
        self.lineLayout = line.layout
        self.string = line.string
    }

    /// The run's glyphs, shaped once when first asked for.
    var glyphs: _CTRunGlyphs {
        glyphLock.withLock {
            if let shaped { return shaped }
            let made = _CTRunGlyphs(layout, string: string)
            shaped = made
            return made
        }
    }
}

/// Lays `attrString` out as one line, however long and whatever newlines it has.
@discardableResult
public func CTLineCreateWithAttributedString(_ attrString: CFAttributedString) -> CTLine {
    let lines = _CTTextEngines.engine(for: attrString)?.lines(of: attrString, width: .infinity) ?? []
    return CTLine(string: attrString, layout: _joined(lines, length: attrString.length))
}

/// The lines of one paragraph-less layout put end to end.
func _joined(_ lines: [_CTLineLayout], length: Int) -> _CTLineLayout {
    guard var joined = lines.first else {
        return _CTLineLayout(range: NSRange(location: 0, length: length), origin: .zero, width: 0, ascent: 0, descent: 0, leading: 0,
                             advance: 0, carets: [], runs: [])
    }
    joined.origin.y = 0
    for line in lines.dropFirst() {
        // Carets and runs are from their own line's origin: move them past what's joined so far.
        let shift = joined.width
        joined.carets += line.carets.map { ($0.index, $0.x + shift) }
        joined.runs += line.runs.map { var r = $0; r.x += shift; return r }
        joined.width += line.width
        joined.ascent = max(joined.ascent, line.ascent)
        joined.descent = max(joined.descent, line.descent)
        joined.leading = max(joined.leading, line.leading)
    }
    joined.range = NSRange(location: 0, length: length)
    return joined
}

@discardableResult
public func CTLineGetGlyphRuns(_ line: CTLine) -> CFArray { line.runs }

@discardableResult
public func CTLineGetStringRange(_ line: CTLine) -> CFRange {
    CFRange(location: line.layout.range.location, length: line.layout.range.length)
}

@discardableResult
public func CTLineGetGlyphCount(_ line: CTLine) -> CFIndex { line.runs.reduce(0) { $0 + CTRunGetGlyphCount($1) } }

/// The line's width, and its ascent, descent and leading through the pointers that aren't nil.
@discardableResult
public func CTLineGetTypographicBounds(_ line: CTLine, _ ascent: UnsafeMutablePointer<CGFloat>?,
                                       _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    ascent?.pointee = line.layout.ascent
    descent?.pointee = line.layout.descent
    leading?.pointee = line.layout.leading
    return Double(line.layout.width)
}

/// The width of the whitespace at the line's end.
@discardableResult
public func CTLineGetTrailingWhitespaceWidth(_ line: CTLine) -> Double {
    let ns = line.string.string as NSString
    var end = NSMaxRange(line.layout.range)
    while end > line.layout.range.location,
          let scalar = Unicode.Scalar(ns.character(at: end - 1)), scalar.properties.isWhitespace { end -= 1 }
    return Double(max(0, line.offset(of: NSMaxRange(line.layout.range)) - line.offset(of: end)))
}

/// The x, from the line's origin, of the caret before character `charIndex`.
@discardableResult
public func CTLineGetOffsetForStringIndex(_ line: CTLine, _ charIndex: CFIndex, _ secondaryOffset: UnsafeMutablePointer<CGFloat>?) -> CGFloat {
    let x = line.offset(of: charIndex)
    secondaryOffset?.pointee = x
    return x
}

/// The character whose caret is nearest `position.x` (from the line's origin).
@discardableResult
public func CTLineGetStringIndexForPosition(_ line: CTLine, _ position: CGPoint) -> CFIndex {
    guard let nearest = line.layout.carets.min(by: { abs($0.x - position.x) < abs($1.x - position.x) }) else {
        return line.layout.range.location
    }
    return nearest.index
}

/// How far to move a line's pen to set it flush in `flushWidth`: 0 left, 0.5 centered, 1 right.
@discardableResult
public func CTLineGetPenOffsetForFlush(_ line: CTLine, _ flushFactor: CGFloat, _ flushWidth: Double) -> Double {
    let free = flushWidth - CTLineGetTypographicBounds(line, nil, nil, nil) + CTLineGetTrailingWhitespaceWidth(line)
    return max(0, free) * Double(min(max(flushFactor, 0), 1))
}

/// The box of the line's ink from its origin (y up): its glyphs' outlines at their positions.
@discardableResult
public func CTLineGetImageBounds(_ line: CTLine, _ context: CGContext?) -> CGRect {
    line.runs.reduce(CGRect.null) { $0.union(CTRunGetImageBounds($1, context, CFRange())) }.standardizedOrZero
}

/// Draws the line with its origin at the context's text position.
public func CTLineDraw(_ line: CTLine, _ context: CGContext) {
    guard line.layout.range.length > 0, let engine = _CTTextEngines.engine(for: line.string) else { return }
    context.saveGState()
    context.concatenate(context.textMatrix)
    context.scaleBy(x: 1, y: -1)
    engine.drawLine(line.string, range: line.layout.range, at: CGPoint(x: 0, y: -line.layout.ascent), in: context)
    context.restoreGState()
}

@discardableResult
public func CTRunGetAttributes(_ run: CTRun) -> CFDictionary {
    Dictionary(uniqueKeysWithValues: run.layout.attributes.map { (AnyHashable($0.key.rawValue), $0.value) })
}

@discardableResult
public func CTRunGetStringRange(_ run: CTRun) -> CFRange { CFRange(location: run.layout.range.location, length: run.layout.range.length) }

@discardableResult
public func CTRunGetGlyphCount(_ run: CTRun) -> CFIndex { run.glyphs.hasFace ? run.glyphs.glyphs.count : run.layout.glyphCount }

/// The width of the run's characters `range` (all of them when its length is 0), and the run's metrics.
@discardableResult
public func CTRunGetTypographicBounds(_ run: CTRun, _ range: CFRange, _ ascent: UnsafeMutablePointer<CGFloat>?,
                                      _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    ascent?.pointee = run.layout.ascent
    descent?.pointee = run.layout.descent
    leading?.pointee = run.layout.leading
    guard range.length > 0 else { return Double(run.layout.width) }
    let start = run.layout.range.location + range.location
    return Double(max(0, run.lineLayout.offset(of: start + range.length) - run.lineLayout.offset(of: start)))
}

// MARK: Framesetters and frames

/// Sets an attributed string in frames.
public final class CTFramesetter: @unchecked Sendable {
    let string: NSAttributedString
    let typesetter: CTTypesetter
    init(string: NSAttributedString) {
        self.string = string
        typesetter = CTTypesetter(string: string, options: nil)
    }
    init(typesetter: CTTypesetter) {
        string = typesetter.string
        self.typesetter = typesetter
    }
}

/// The lines of a string that fit in a path's bounding box.
public final class CTFrame: @unchecked Sendable {
    let path: CGPath
    let stringRange: CFRange
    let lines: [CTLine]
    /// Baseline origins, relative to the path's bounding box (y up).
    let origins: [CGPoint]
    let attributes: CFDictionary?

    init(path: CGPath, stringRange: CFRange, lines: [CTLine], origins: [CGPoint], attributes: CFDictionary? = nil) {
        self.path = path
        self.stringRange = stringRange
        self.lines = lines
        self.origins = origins
        self.attributes = attributes
    }
}

@discardableResult
public func CTFramesetterCreateWithAttributedString(_ attrString: CFAttributedString) -> CTFramesetter {
    CTFramesetter(string: NSAttributedString(attributedString: attrString))
}

/// The characters `range` stands for: all from its start when its length is 0.
func _resolved(_ range: CFRange, in string: NSAttributedString) -> NSRange {
    let start = min(max(range.location, 0), string.length)
    let length = range.length > 0 ? min(range.length, string.length - start) : string.length - start
    return NSRange(location: start, length: length)
}

/// The lines of `range` of `string` laid out `width` wide that fit in `height`, with character ranges in `string`.
func _fittingLines(_ string: NSAttributedString, _ range: NSRange, width: CGFloat, height: CGFloat) -> [_CTLineLayout] {
    let part = string.attributedSubstring(from: range)
    guard let engine = _CTTextEngines.engine(for: part) else { return [] }
    var fitting: [_CTLineLayout] = []
    for var line in engine.lines(of: part, width: width) {
        guard line.origin.y + line.ascent + line.descent <= height + 0.5 else { break }
        line.range.location += range.location
        line.carets = line.carets.map { ($0.index + range.location, $0.x) }
        line.runs = line.runs.map { var r = $0; r.range.location += range.location; return r }
        fitting.append(line)
    }
    return fitting
}

/// Sets the characters `stringRange` (all from its start when its length is 0) in `path`'s bounding box: as many
/// lines as fit, top down.
@discardableResult
public func CTFramesetterCreateFrame(_ framesetter: CTFramesetter, _ stringRange: CFRange, _ path: CGPath,
                                     _ frameAttributes: CFDictionary?) -> CTFrame {
    let box = path.boundingBox
    let range = _resolved(stringRange, in: framesetter.string)
    let layouts = _fittingLines(framesetter.string, range, width: box.width, height: box.height)
    let lines = layouts.map { CTLine(string: framesetter.string, layout: $0) }
    let origins = layouts.map { CGPoint(x: $0.origin.x, y: box.height - $0.origin.y - $0.ascent) }
    return CTFrame(path: path, stringRange: CFRange(location: range.location, length: range.length), lines: lines, origins: origins,
                   attributes: frameAttributes)
}

/// The size the characters `stringRange` need, at most `constraints` (`.greatestFiniteMagnitude` for no limit),
/// and through `fitRange` the characters that fit.
@discardableResult
public func CTFramesetterSuggestFrameSizeWithConstraints(_ framesetter: CTFramesetter, _ stringRange: CFRange,
                                                         _ frameAttributes: CFDictionary?, _ constraints: CGSize,
                                                         _ fitRange: UnsafeMutablePointer<CFRange>?) -> CGSize {
    func limit(_ v: CGFloat) -> CGFloat { v <= 0 || v >= 1e7 ? .infinity : v }
    let range = _resolved(stringRange, in: framesetter.string)
    let lines = _fittingLines(framesetter.string, range, width: limit(constraints.width), height: limit(constraints.height))
    let width = lines.reduce(CGFloat(0)) { max($0, $1.origin.x + $1.width) }
    let height = lines.last.map { $0.origin.y + $0.ascent + $0.descent } ?? 0
    let fitted = lines.last.map { NSMaxRange($0.range) - range.location } ?? 0
    fitRange?.pointee = CFRange(location: range.location, length: fitted)
    return CGSize(width: width, height: height)
}

@discardableResult
public func CTFrameGetLines(_ frame: CTFrame) -> CFArray { frame.lines }

@discardableResult
public func CTFrameGetStringRange(_ frame: CTFrame) -> CFRange { frame.stringRange }

/// The characters of the lines that fit.
@discardableResult
public func CTFrameGetVisibleStringRange(_ frame: CTFrame) -> CFRange {
    guard let first = frame.lines.first, let last = frame.lines.last else { return CFRange(location: frame.stringRange.location, length: 0) }
    return CFRange(location: first.layout.range.location, length: NSMaxRange(last.layout.range) - first.layout.range.location)
}

@discardableResult
public func CTFrameGetPath(_ frame: CTFrame) -> CGPath { frame.path }

/// Copies the baseline origins of lines `range` (all from its start when its length is 0) into `origins`.
public func CTFrameGetLineOrigins(_ frame: CTFrame, _ range: CFRange, _ origins: UnsafeMutablePointer<CGPoint>) {
    let start = min(max(range.location, 0), frame.origins.count)
    let count = range.length > 0 ? min(range.length, frame.origins.count - start) : frame.origins.count - start
    for i in 0..<count { origins[i] = frame.origins[start + i] }
}

/// Draws the frame's lines at their origins, in the path's bounding box.
public func CTFrameDraw(_ frame: CTFrame, _ context: CGContext) {
    let box = frame.path.boundingBox
    let saved = context.textMatrix
    for (line, origin) in zip(frame.lines, frame.origins) {
        context.textPosition = CGPoint(x: box.minX + origin.x, y: box.minY + origin.y)
        CTLineDraw(line, context)
    }
    context.textMatrix = saved
}
