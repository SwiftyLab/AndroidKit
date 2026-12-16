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

/// The layout of one text element (a paragraph): its lines, its frame in the text container, and drawing.
///
/// `NSTextLayoutManager` keeps one per element, in document order. Until it's laid out a fragment has an
/// estimated size (`state` `.estimatedUsageBounds`), from its length and font; laying it out (enumerating
/// with `.ensuresLayout`, `ensureLayout(for:)`, the viewport controller, or reading `textLineFragments`)
/// sets its lines on TextEngine and moves the fragments after it.
open class NSTextLayoutFragment: NSObject, NSTextViewportRenderingSurfaceKey {
    var _element: NSTextElement?
    var _range: NSTextRange
    weak var _manager: NSTextLayoutManager?
    var _queue: OperationQueue?
    /// The laid-out paragraph and the width it was laid out in.
    var _block: _TextBlock?
    var _layoutWidth: CGFloat = -1
    var _lines: [NSTextLineFragment] = []
    /// Where the manager put the fragment, and its size (laid out or estimated).
    var _origin: CGPoint = .zero
    var _size: CGSize = .zero
    var _hasSize = false
    /// The fragment's place in the manager's list.
    var _index = 0
    var _needsRenderingValidation = true
    /// The paragraph's list marker, drawn in its indent (its number depends on the paragraphs before it).
    var _listMarker: String? {
        didSet {
            guard _listMarker != oldValue, _block != nil else { return }
            _block = nil
            _lines = []
            _styled = nil
        }
    }
    /// The paragraph laid out again with rendering attributes, for drawing.
    var _styled: (version: Int, block: _TextBlock)?

    public init(textElement: NSTextElement, range rangeInElement: NSTextRange?) {
        _element = textElement
        _range = rangeInElement ?? textElement.elementRange ?? NSTextRange(location: _TextKit2Location(0))
        super.init()
    }

    public override init() {
        _range = NSTextRange(location: _TextKit2Location(0))
        super.init()
    }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    open var textElement: NSTextElement? { _element }
    open var rangeInElement: NSTextRange { _range }
    open var textLayoutManager: NSTextLayoutManager? { _manager }

    /// TextKit 2 here lays out synchronously, on the calling thread: no queue.
    open var layoutQueue: OperationQueue? {
        get { _queue }
        set { _queue = newValue }
    }

    open var state: NSTextLayoutFragment.State {
        if _block != nil { return .layoutAvailable }
        return _hasSize || _manager != nil ? .estimatedUsageBounds : .none
    }

    // MARK: Text

    /// The text laid out: the element's attributed string, cut to `rangeInElement` when that's only part of it.
    var _text: NSAttributedString {
        guard let paragraph = _element as? NSTextParagraph else { return NSAttributedString(string: "") }
        let text = paragraph.attributedString
        guard let elementRange = paragraph.elementRange, !elementRange.isEqual(to: _range) else { return text }
        let manager = paragraph.textContentManager ?? _manager?.textContentManager
        let start = _TK2.offset(manager, from: elementRange.location, to: _range.location)
        let length = _TK2.offset(manager, from: _range.location, to: _range.endLocation)
        let s = min(max(start, 0), text.length), e = min(max(s + length, s), text.length)
        return s == 0 && e == text.length ? text : text.attributedSubstring(from: NSRange(location: s, length: e - s))
    }

    /// The location `offset` UTF-16 units into the fragment's text.
    func _location(at offset: Int) -> any NSTextLocation {
        _TK2.location(_manager?.textContentManager, _range.location, offsetBy: offset) ?? _range.location
    }

    /// How far into the fragment's text `location` is, clamped to it.
    func _offset(of location: any NSTextLocation) -> Int {
        let n = _TK2.offset(_manager?.textContentManager, from: _range.location, to: location)
        return min(max(n, 0), _textLength)
    }

    var _textLength: Int { _TK2.offset(_manager?.textContentManager, from: _range.location, to: _range.endLocation) }

    // MARK: Layout

    var _padding: CGFloat { _manager?._lineFragmentPadding ?? 0 }

    /// Lays the fragment out in its manager's container width (once per width).
    func _layoutIfNeeded() {
        let width = _manager?._containerWidth ?? .infinity
        let padding = _padding
        let available = width.isFinite ? max(width - 2 * padding, 0) : .infinity
        if _block != nil && _layoutWidth == available { return }
        let text = _text
        let block = _TK2.layoutParagraph(text, width: available, alignment: _viewAlignment(of: text), marker: _listMarker)
        _adopt(block, width: available, text: text)
    }

    /// The text view's alignment, for a paragraph whose style doesn't set one.
    private func _viewAlignment(of text: NSAttributedString) -> NSTextAlignment? {
        guard let alignment = _manager?._viewAlignment, text.length > 0 else { return nil }
        let own = (text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.alignment ?? .natural
        return own == .natural ? alignment : nil
    }

    func _adopt(_ block: _TextBlock, width available: CGFloat, text: NSAttributedString) {
        let padding = _padding
        _block = block
        _layoutWidth = available
        _styled = nil
        let lines = block.layout.lines
        _lines = lines.enumerated().map { i, line in
            let end = i == lines.count - 1 ? text.length : line.utf16Range.upperBound
            let range = NSRange(location: line.utf16Range.lowerBound, length: max(0, min(end, text.length) - line.utf16Range.lowerBound))
            return NSTextLineFragment(_paragraph: text, range: range, line: line, block: block, padding: padding)
        }
        let height = lines.last.map { CGFloat($0.origin.y + $0.height) } ?? 0
        let width = available.isFinite ? available + 2 * padding
            : CGFloat(lines.map { $0.origin.x + $0.width }.max() ?? 0) + 2 * padding
        _setSize(CGSize(width: width, height: height))
    }

    /// Sets the size, telling the manager when it changed so the fragments after it move.
    func _setSize(_ size: CGSize) {
        let changed = !_hasSize || size != _size
        _size = size
        _hasSize = true
        if changed { _manager?._fragmentSizeChanged(self) }
    }

    /// The size before layout: the length at half an em a character, wrapped in the container's width.
    func _estimateSizeIfNeeded() {
        guard !_hasSize, _block == nil else { return }
        let text = _text
        let font = (text.length > 0 ? text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont : nil) ?? UIFont.systemFont(ofSize: 12)
        let width = _manager?._containerWidth ?? .infinity
        let padding = _padding
        let available = width.isFinite ? max(width - 2 * padding, 1) : .infinity
        let natural = CGFloat(text.length - _TK2.separatorLength(text.string)) * font.pointSize / 2
        let lines = available.isFinite ? max(1, (natural / available).rounded(.up)) : 1
        _size = CGSize(width: available.isFinite ? available + 2 * padding : natural + 2 * padding,
                       height: lines * (font.ascender - font.descender))
        _hasSize = true
    }

    open func invalidateLayout() {
        _block = nil
        _lines = []
        _styled = nil
        _layoutWidth = -1
        _manager?._fragmentSizeChanged(self)
    }

    // MARK: Geometry

    /// The fragment's frame in the text container: below the fragments before it and their margins, as wide
    /// as the container.
    open var layoutFragmentFrame: CGRect {
        _manager?._ensureOrigin(self)
        _estimateSizeIfNeeded()
        return CGRect(origin: _origin, size: _size)
    }

    /// Where drawing goes, from the frame's origin: the frame, widened to take in glyphs that stick out of it.
    open var renderingSurfaceBounds: CGRect {
        var bounds = CGRect(origin: .zero, size: layoutFragmentFrame.size)
        for line in _lines { bounds = bounds.union(line.typographicBounds) }
        return bounds
    }

    var _paragraphStyle: NSParagraphStyle? {
        let text = _text
        return text.length > 0 ? text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle : nil
    }

    /// The paragraph's space before it (`paragraphSpacingBefore`), except for the document's first paragraph.
    open var topMargin: CGFloat { _index == 0 ? 0 : (_paragraphStyle?.paragraphSpacingBefore ?? 0) }
    /// The paragraph's space after it (`paragraphSpacing`).
    open var bottomMargin: CGFloat { _paragraphStyle?.paragraphSpacing ?? 0 }
    open var leadingPadding: CGFloat { _padding }
    open var trailingPadding: CGFloat { _padding }

    /// The lines, laid out on first use.
    open var textLineFragments: [NSTextLineFragment] {
        _layoutIfNeeded()
        return _lines
    }

    /// The line holding `textLocation`; at a line break, `isUpstreamAffinity` picks the line that ends there.
    open func textLineFragment(for textLocation: any NSTextLocation, isUpstreamAffinity: Bool) -> NSTextLineFragment? {
        let lines = textLineFragments
        let offset = _offset(of: textLocation)
        for (i, line) in lines.enumerated() {
            let r = line.characterRange
            if offset >= r.location && offset < NSMaxRange(r) {
                if isUpstreamAffinity && offset == r.location && i > 0 { return lines[i - 1] }
                return line
            }
        }
        return lines.last
    }

    /// The line at `verticalOffset` from the fragment's top; without an exact match, the nearest line.
    open func textLineFragment(forVerticalOffset verticalOffset: CGFloat, requiresExactMatch: Bool) -> NSTextLineFragment? {
        let lines = textLineFragments
        for line in lines where verticalOffset >= line.typographicBounds.minY && verticalOffset < line.typographicBounds.maxY {
            return line
        }
        guard !requiresExactMatch, let first = lines.first, let last = lines.last else { return nil }
        return verticalOffset < first.typographicBounds.minY ? first : last
    }

    /// Where the attachment at `location` is, in the fragment's coordinates; `.zero` where there's none.
    open func frameForTextAttachment(at location: any NSTextLocation) -> CGRect {
        _layoutIfNeeded()
        let offset = _offset(of: location)
        guard let a = _block?.attachments.first(where: { $0.index == offset }) else { return .zero }
        return a.frame.offsetBy(dx: _padding, dy: 0)
    }

    /// The providers of the attachments whose views a text view shows (see `UITextView`).
    open var textAttachmentViewProviders: [NSTextAttachmentViewProvider] {
        _layoutIfNeeded()
        return (_block?.attachments ?? []).compactMap { ($0.object as? NSTextAttachment)?._hostedProvider }
    }

    // MARK: Drawing

    /// Draws the lines with the frame's origin at `point`, with the manager's rendering attributes and link
    /// attributes on top of the text's own.
    open func draw(at point: CGPoint, in context: CGContext) {
        _layoutIfNeeded()
        guard var block = _block else { return }
        if let manager = _manager, let styled = manager._styledText(for: self) {
            if let cached = _styled, cached.version == styled.version {
                block = cached.block
            } else {
                block = _TK2.layoutParagraph(styled.text, width: _layoutWidth, alignment: _viewAlignment(of: styled.text), marker: _listMarker)
                _styled = (styled.version, block)
            }
        }
        _Text.draw(block, at: CGPoint(x: point.x + _padding, y: point.y), in: context)
    }

    open override var description: String {
        "<NSTextLayoutFragment \(_range) frame=\(layoutFragmentFrame) state=\(state)>"
    }

    // MARK: @generated stubs begin NSTextLayoutFragment
    // MARK: @generated stubs end
}

// MARK: - Paragraph layout

extension _TK2 {
    /// Lays out one paragraph on TextEngine: the lines of its content (the separator's empty line after it is
    /// dropped), with caret stops only between grapheme clusters.
    static func layoutParagraph(_ text: NSAttributedString, width: CGFloat, alignment: NSTextAlignment? = nil, marker: String? = nil) -> _TextBlock {
        let string = text.string
        let separator = separatorLength(string)
        let content = text.length - separator
        let block = _Text.layout(text, width: width, alignment: alignment, paragraphMarker: .some(marker))
        var lines = block.layout.lines
        if separator > 0 {
            let kept = lines.filter { $0.utf16Range.lowerBound < content }
            lines = kept.isEmpty ? Array(lines.prefix(1)) : kept
        }
        if lines.isEmpty {
            // No text, or no font to set it in: an empty line in the text's font, or estimated lines.
            lines = content > 0 ? estimatedLines(text, content: content, width: width) : [emptyLine(for: text, at: 0)]
        }
        let boundaries = clusterBoundaries(string)
        for i in lines.indices {
            lines[i].carets = lines[i].carets.filter { boundaries.contains($0.utf16Offset) }
        }
        let used = lines.map { $0.origin.x + $0.width }.max() ?? 0
        let height = lines.last.map { $0.origin.y + $0.height } ?? 0
        return _TextBlock(layout: TextLayout(lines: lines, size: SIMD2(used, height)), styles: block.styles,
                          attachments: block.attachments, decorations: block.decorations)
    }

    /// The UTF-16 offsets where grapheme clusters start, and the end.
    static func clusterBoundaries(_ string: String) -> Set<Int> {
        var set: Set<Int> = [0]
        var offset = 0
        for c in string {
            offset += c.utf16.count
            set.insert(offset)
        }
        return set
    }

    static func font(of text: NSAttributedString, at index: Int = 0) -> UIFont {
        guard text.length > 0 else { return .systemFont(ofSize: 12) }
        return (text.attribute(.font, at: min(index, text.length - 1), effectiveRange: nil) as? UIFont) ?? .systemFont(ofSize: 12)
    }

    /// A line with no characters at `offset`, as tall as the text's font.
    static func emptyLine(for text: NSAttributedString, at offset: Int, font: UIFont? = nil) -> TextLine {
        let font = font ?? Self.font(of: text)
        let ascent = Float(font.ascender), descent = Float(-font.descender)
        return TextLine(runs: [], scalarRange: 0..<0, utf16Range: offset..<offset, origin: .zero, width: 0,
                        ascent: ascent, descent: descent, height: ascent + descent, carets: [CaretStop(utf16Offset: offset, x: 0)])
    }

    /// Lines for text no font can set (a host without fonts): half an em a character, wrapped at `width`.
    static func estimatedLines(_ text: NSAttributedString, content: Int, width: CGFloat) -> [TextLine] {
        let font = font(of: text)
        let advance = Float(font.pointSize) / 2
        let ascent = Float(font.ascender), descent = Float(-font.descender)
        let perLine = width.isFinite ? max(1, Int(Float(width) / advance)) : content
        var lines: [TextLine] = []
        var start = 0, y: Float = 0
        while start < content || lines.isEmpty {
            let end = min(content, start + max(perLine, 1))
            let carets = (start...end).map { CaretStop(utf16Offset: $0, x: Float($0 - start) * advance) }
            lines.append(TextLine(runs: [], scalarRange: start..<end, utf16Range: start..<end, origin: SIMD2(0, y),
                                  width: Float(end - start) * advance, ascent: ascent, descent: descent,
                                  height: ascent + descent, carets: carets))
            y += ascent + descent
            start = end
            if end == content { break }
        }
        return lines
    }

    static func shift(_ line: inout TextLine, by offset: Int) {
        guard offset != 0 else { return }
        line.utf16Range = (line.utf16Range.lowerBound + offset)..<(line.utf16Range.upperBound + offset)
        for i in line.carets.indices { line.carets[i].utf16Offset += offset }
    }
}
