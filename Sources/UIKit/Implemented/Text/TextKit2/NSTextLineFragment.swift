import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport
import TextEngine

/// One laid-out line of a paragraph. Its `attributedString` is the whole paragraph's and `characterRange`
/// the line's part of it (the last line includes the paragraph separator). Coordinates are the layout
/// fragment's: `typographicBounds` places the line in it, and `glyphOrigin` is where its text starts
/// (after the container's line fragment padding) and its baseline, relative to `typographicBounds`.
open class NSTextLineFragment: NSObject {
    let _attributedString: NSAttributedString
    let _characterRange: NSRange
    /// The laid-out line and the paragraph layout it belongs to (its styles); nil until a standalone line
    /// lays itself out.
    var _line: TextLine?
    var _block: _TextBlock?
    var _padding: CGFloat = 0

    public init(attributedString: NSAttributedString, range: NSRange) {
        _attributedString = attributedString._ownImmutableCopy()
        _characterRange = range
        super.init()
    }

    public convenience init(string: String, attributes: [NSAttributedString.Key: Any] = [:], range: NSRange) {
        self.init(attributedString: NSAttributedString(string: string, attributes: attributes), range: range)
    }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder aDecoder: NSCoder) { return nil }

    public override init() {
        _attributedString = NSAttributedString(string: "")
        _characterRange = NSRange(location: 0, length: 0)
        super.init()
    }

    /// A line of a laid-out paragraph.
    init(_paragraph text: NSAttributedString, range: NSRange, line: TextLine, block: _TextBlock, padding: CGFloat) {
        _attributedString = text
        _characterRange = range
        _line = line
        _block = block
        _padding = padding
        super.init()
    }

    open var attributedString: NSAttributedString { _attributedString }
    open var characterRange: NSRange { _characterRange }

    /// The line on its own (for lines made with the public initializers): the range set on one line.
    private var resolved: (line: TextLine, block: _TextBlock) {
        if let _line, let _block { return (_line, _block) }
        let length = _attributedString.length
        let start = min(max(_characterRange.location, 0), length)
        let end = min(max(NSMaxRange(_characterRange), start), length)
        // Laid out in the whole paragraph's string so offsets stay the paragraph's: text outside the
        // range is laid out too but only this range's line is kept.
        let sub = _attributedString.attributedSubstring(from: NSRange(location: start, length: end - start))
        let block = _TK2.layoutParagraph(sub, width: .infinity)
        var line = block.layout.lines.first ?? _TK2.emptyLine(for: sub, at: 0)
        _TK2.shift(&line, by: start)
        _line = line
        _block = _TextBlock(layout: TextLayout(lines: [line], size: block.layout.size), styles: block.styles)
        return (line, _block!)
    }

    open var typographicBounds: CGRect {
        let line = resolved.line
        return CGRect(x: CGFloat(line.origin.x), y: CGFloat(line.origin.y),
                      width: CGFloat(line.width) + 2 * _padding, height: CGFloat(line.height))
    }

    /// Where the glyphs start and the baseline, from `typographicBounds`' origin.
    open var glyphOrigin: CGPoint {
        CGPoint(x: _padding, y: CGFloat(resolved.line.ascent))
    }

    /// The caret x of the character at `index` (an index into `attributedString`), from `typographicBounds`' origin.
    func _caretX(_ index: Int) -> CGFloat {
        let line = resolved.line
        let stops = line.carets
        guard let first = stops.first else { return _padding }
        var x = first.x
        for stop in stops {
            if stop.utf16Offset > index { break }
            x = stop.x
        }
        return _padding + CGFloat(x - line.origin.x)
    }

    /// Where the character at `index` starts: its leading edge on the line, at the top of the line.
    open func locationForCharacter(at index: Int) -> CGPoint {
        CGPoint(x: _caretX(index), y: 0)
    }

    /// The character under `point` (in the line's coordinates), clamped to the line's characters.
    open func characterIndex(for point: CGPoint) -> Int {
        hit(point).index
    }

    /// How far through the character under `point` it is, from 0 at its leading edge to 1 at its trailing one.
    open func fractionOfDistanceThroughGlyph(for point: CGPoint) -> CGFloat {
        hit(point).fraction
    }

    private func hit(_ point: CGPoint) -> (index: Int, fraction: CGFloat) {
        let line = resolved.line
        let stops = line.carets
        guard stops.count >= 2 else { return (_characterRange.location, 0) }
        let x = Float(point.x - _padding) + line.origin.x
        if x < stops[0].x { return (stops[0].utf16Offset, 0) }
        for i in 0..<(stops.count - 1) {
            let a = stops[i], b = stops[i + 1]
            if x < b.x || i == stops.count - 2 {
                let width = b.x - a.x
                let fraction = width > 0 ? CGFloat(min(max((x - a.x) / width, 0), 1)) : 0
                return (a.utf16Offset, fraction)
            }
        }
        return (stops[stops.count - 2].utf16Offset, 1)
    }

    /// Draws the line with `typographicBounds`' origin at `point`.
    open func draw(at point: CGPoint, in context: CGContext) {
        let (line, block) = resolved
        let single = _TextBlock(layout: TextLayout(lines: [line], size: block.layout.size), styles: block.styles)
        _Text.draw(single, at: CGPoint(x: point.x + _padding - CGFloat(line.origin.x), y: point.y - CGFloat(line.origin.y)), in: context)
    }

    open override var description: String {
        "<NSTextLineFragment \(_characterRange) \(typographicBounds)>"
    }

    // MARK: @generated stubs begin NSTextLineFragment
    // MARK: @generated stubs end
}
