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

/// Moves and extends selections, and turns taps and drags into selections, by asking its data source (an
/// `NSTextLayoutManager`) about characters, words, lines and caret positions.
open class NSTextSelectionNavigation: NSObject {
    weak var _dataSource: (any NSTextSelectionDataSource)?
    var _allowsNonContiguousRanges = false
    var _rotates = true

    public init(dataSource: any NSTextSelectionDataSource) {
        _dataSource = dataSource
        super.init()
    }

    public override init() { super.init() }

    open var textSelectionDataSource: (any NSTextSelectionDataSource)? { _dataSource }

    /// Whether a tap with `.multiple` adds a selection rather than replacing them. Off by default.
    open var allowsNonContiguousRanges: Bool {
        get { _allowsNonContiguousRanges }
        set { _allowsNonContiguousRanges = newValue }
    }

    /// Whether up and down follow vertical text's lines. Stored: text is laid out horizontally here.
    open var rotatesCoordinateSystemForLayoutOrientation: Bool {
        get { _rotates }
        set { _rotates = newValue }
    }

    /// Nothing is cached between calls here: every answer comes from the data source's current layout.
    open func flushLayoutCache() {}

    // MARK: Moving

    /// The selection after a move (or with `extending`, an extension) by a character, word, line, sentence,
    /// paragraph or to the document's start or end. Up and down move between lines, keeping
    /// `anchorPositionOffset` as the column. `confined` makes no difference with a single text container.
    open func destinationSelection(for textSelection: NSTextSelection, direction: NSTextSelectionNavigation.Direction,
                                   destination: NSTextSelectionNavigation.Destination, extending: Bool, confined: Bool) -> NSTextSelection? {
        guard let ds = _dataSource, let first = textSelection.textRanges.first, let last = textSelection.textRanges.last else { return nil }
        let start = first.location, end = last.endLocation
        let collapsed = textSelection.textRanges.count == 1 && first.isEmpty
        let rtl = ds.baseWritingDirection(at: start) == .rightToLeft
        let forward: Bool
        switch direction {
        case .forward, .down: forward = true
        case .backward, .up: forward = false
        case .right: forward = !rtl
        case .left: forward = rtl
        }
        let vertical = direction == .up || direction == .down
        // The end that moves, and the one that stays when extending.
        let head = extending ? (textSelection._anchorAtStart ? end : start) : (forward ? end : start)
        let anchor = textSelection._anchorAtStart ? start : end

        var x: CGFloat?
        let target: any NSTextLocation
        var affinity: NSTextSelection.Affinity = .downstream
        if vertical && (destination == .character || destination == .line || destination == .word) {
            let column = textSelection.anchorPositionOffset != 0 ? textSelection.anchorPositionOffset : caretX(ds, at: head)
            x = column
            target = verticalMove(ds, from: head, down: forward, column: column)
        } else if !extending && !collapsed && destination == .character {
            target = forward ? end : start
        } else {
            switch destination {
            case .character: target = forward ? characterEnd(ds, head) : characterStart(ds, head)
            case .word: target = forward ? wordEnd(ds, head) : wordStart(ds, head)
            case .sentence: target = forward ? sentenceEnd(ds, head) : sentenceStart(ds, head)
            case .line:
                target = forward ? lineEnd(ds, head) : (ds.textRange(for: .line, enclosing: head)?.location ?? head)
                if forward { affinity = .upstream }
            case .paragraph: target = forward ? paragraphEnd(ds, head) : paragraphStart(ds, head)
            case .container, .document: target = forward ? ds.documentRange.endLocation : ds.documentRange.location
            }
        }

        let result: NSTextSelection
        if extending {
            let range = _TK2.range(anchor, target)
            result = textSelection.textSelection([range])
            result._anchorAtStart = anchor.compare(target) != .orderedDescending
        } else {
            result = NSTextSelection(target, affinity: affinity)
            result._typingAttributes = textSelection._typingAttributes
            result._isLogical = textSelection._isLogical
        }
        result._anchorPositionOffset = x ?? 0
        return result
    }

    // MARK: Taps and drags

    /// The selections a tap or drag at `point` makes: an insertion point there; with `.extend` or while
    /// `selecting`, the first anchor extended to it (by the anchor's granularity); with `.multiple` and
    /// `allowsNonContiguousRanges`, the anchors plus the new one.
    open func textSelections(interactingAt point: CGPoint, inContainerAt containerLocation: any NSTextLocation,
                             anchors: [NSTextSelection], modifiers: NSTextSelectionNavigation.Modifier, selecting: Bool,
                             bounds: CGRect) -> [NSTextSelection] {
        guard let ds = _dataSource, let location = self.location(ds, at: point, inContainerAt: containerLocation) else { return anchors }
        if (modifiers.contains(.extend) || selecting), let anchor = (modifiers.contains(.multiple) ? anchors.last : anchors.first),
           let aFirst = anchor.textRanges.first, let aLast = anchor.textRanges.last {
            var fixedStart = aFirst.location, fixedEnd = aLast.endLocation
            if !selecting { fixedStart = anchor._anchorAtStart ? fixedStart : fixedEnd; fixedEnd = fixedStart }
            let unit = anchor.granularity == .character ? nil : ds.textRange(for: anchor.granularity, enclosing: location)
            let range: NSTextRange
            let before = location.compare(fixedStart) == .orderedAscending
            if before {
                range = _TK2.range(unit?.location ?? location, fixedEnd)
            } else {
                range = _TK2.range(fixedStart, _TK2.later(unit?.endLocation ?? location, fixedEnd))
            }
            let s = NSTextSelection([range], affinity: .downstream, granularity: anchor.granularity)
            s._anchorAtStart = !before
            s._typingAttributes = anchor._typingAttributes
            if modifiers.contains(.multiple) && _allowsNonContiguousRanges { return Array(anchors.dropLast()) + [s] }
            return [s]
        }
        let s = NSTextSelection(location, affinity: .downstream)
        if let typing = anchors.first?._typingAttributes { s._typingAttributes = typing }
        if modifiers.contains(.multiple) && _allowsNonContiguousRanges { return anchors + [s] }
        return [s]
    }

    /// The selection grown to whole units of `selectionGranularity` (words, sentences, lines, paragraphs).
    open func textSelection(for selectionGranularity: NSTextSelection.Granularity, enclosing textSelection: NSTextSelection) -> NSTextSelection {
        guard let ds = _dataSource else { return textSelection }
        let ranges = textSelection.textRanges.map { r -> NSTextRange in
            let head = ds.textRange(for: selectionGranularity, enclosing: r.location) ?? r
            guard !r.isEmpty else { return head }
            let lastCharacter = ds.location(r.endLocation, offsetBy: -1) ?? r.endLocation
            let tail = ds.textRange(for: selectionGranularity, enclosing: lastCharacter) ?? r
            return head.union(tail).union(r)
        }
        let s = NSTextSelection(ranges, affinity: textSelection.affinity, granularity: selectionGranularity)
        s._typingAttributes = textSelection._typingAttributes
        return s
    }

    /// The unit of `selectionGranularity` at `point`, as a double or triple tap selects.
    open func textSelection(for selectionGranularity: NSTextSelection.Granularity, enclosing point: CGPoint,
                            inContainerAt location: any NSTextLocation) -> NSTextSelection? {
        guard let ds = _dataSource, let at = self.location(ds, at: point, inContainerAt: location),
              let range = ds.textRange(for: selectionGranularity, enclosing: at) else { return nil }
        return NSTextSelection(range: range, affinity: .downstream, granularity: selectionGranularity)
    }

    // MARK: Deleting

    /// What a delete removes: the selected ranges, or from an insertion point to the destination in
    /// `direction` (a whole character, or with `allowsDecomposition` going backward, its last code point).
    open func deletionRanges(for textSelection: NSTextSelection, direction: NSTextSelectionNavigation.Direction,
                             destination: NSTextSelectionNavigation.Destination, allowsDecomposition: Bool) -> [NSTextRange] {
        let selected = textSelection.textRanges.filter { !$0.isEmpty }
        if !selected.isEmpty { return selected }
        guard let ds = _dataSource, let caret = textSelection.textRanges.first?.location else { return [] }
        let forward = direction == .forward || direction == .right || direction == .down
        if destination == .character && allowsDecomposition && !forward,
           let previous = ds.location(caret, offsetBy: -1), let character = ds.textRange(for: .character, enclosing: previous) {
            var scalarLength = 1
            ds.enumerateSubstrings(from: character.location, options: .byComposedCharacterSequences) { s, _, _, stop in
                scalarLength = s?.unicodeScalars.last.map { $0.utf16.count } ?? 1
                stop.pointee = true
            }
            let start = ds.location(caret, offsetBy: -scalarLength) ?? character.location
            return [_TK2.range(start, caret)]
        }
        guard let moved = destinationSelection(for: NSTextSelection(caret, affinity: textSelection.affinity), direction: direction,
                                               destination: destination, extending: true, confined: false),
              let range = moved.textRanges.first, !range.isEmpty else { return [] }
        return [range]
    }

    /// Where typing goes: the start of the selection.
    open func resolvedInsertionLocation(for textSelection: NSTextSelection,
                                        writingDirection: NSTextSelectionNavigation.WritingDirection) -> (any NSTextLocation)? {
        textSelection.textRanges.first?.location
    }

    // MARK: Units

    private func characterEnd(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        guard l.compare(ds.documentRange.endLocation) == .orderedAscending,
              let r = ds.textRange(for: .character, enclosing: l) else { return l }
        return r.endLocation.compare(l) == .orderedDescending ? r.endLocation : l
    }

    private func characterStart(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        guard l.compare(ds.documentRange.location) == .orderedDescending, let previous = ds.location(l, offsetBy: -1),
              let r = ds.textRange(for: .character, enclosing: previous) else { return l }
        return r.location
    }

    private func firstSubstring(_ ds: any NSTextSelectionDataSource, from l: any NSTextLocation, _ options: NSString.EnumerationOptions,
                                where match: (NSTextRange) -> Bool) -> NSTextRange? {
        var found: NSTextRange?
        ds.enumerateSubstrings(from: l, options: options.union(.substringNotRequired)) { _, range, _, stop in
            if match(range) { found = range; stop.pointee = true }
        }
        return found
    }

    private func wordEnd(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        firstSubstring(ds, from: l, _TK2.byWords) { $0.endLocation.compare(l) == .orderedDescending }?.endLocation ?? ds.documentRange.endLocation
    }

    private func wordStart(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        firstSubstring(ds, from: l, _TK2.byWords.union(.reverse)) { $0.location.compare(l) == .orderedAscending }?.location ?? ds.documentRange.location
    }

    private func sentenceEnd(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        firstSubstring(ds, from: l, _TK2.bySentences) { $0.endLocation.compare(l) == .orderedDescending }?.endLocation ?? ds.documentRange.endLocation
    }

    private func sentenceStart(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        firstSubstring(ds, from: l, _TK2.bySentences.union(.reverse)) { $0.location.compare(l) == .orderedAscending }?.location ?? ds.documentRange.location
    }

    /// The end of `range`'s text, before a paragraph separator it ends with.
    private func contentEnd(_ ds: any NSTextSelectionDataSource, _ range: NSTextRange) -> any NSTextLocation {
        guard !range.isEmpty, let previous = ds.location(range.endLocation, offsetBy: -1),
              let last = ds.textRange(for: .character, enclosing: previous) else { return range.endLocation }
        var isSeparator = false
        ds.enumerateSubstrings(from: last.location, options: .byComposedCharacterSequences) { s, _, _, stop in
            isSeparator = s.map { $0 == "\n" || $0 == "\r" || $0 == "\r\n" || $0 == "\u{2029}" || $0 == "\u{85}" } ?? false
            stop.pointee = true
        }
        return isSeparator && range.contains(last.location) ? last.location : range.endLocation
    }

    private func lineEnd(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        guard let line = ds.textRange(for: .line, enclosing: l) else { return l }
        return contentEnd(ds, line)
    }

    private func paragraphEnd(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        guard let p = ds.textRange(for: .paragraph, enclosing: l) else { return l }
        let end = contentEnd(ds, p)
        if end.compare(l) == .orderedDescending { return end }
        guard p.endLocation.compare(ds.documentRange.endLocation) == .orderedAscending,
              let next = ds.textRange(for: .paragraph, enclosing: p.endLocation) else { return end }
        return contentEnd(ds, next)
    }

    private func paragraphStart(_ ds: any NSTextSelectionDataSource, _ l: any NSTextLocation) -> any NSTextLocation {
        guard let p = ds.textRange(for: .paragraph, enclosing: l) else { return l }
        if p.location.compare(l) == .orderedAscending { return p.location }
        guard let previous = ds.location(p.location, offsetBy: -1), let prior = ds.textRange(for: .paragraph, enclosing: previous) else {
            return p.location
        }
        return prior.location
    }

    // MARK: Lines and points

    /// The caret's x at `l` on its line.
    private func caretX(_ ds: any NSTextSelectionDataSource, at l: any NSTextLocation) -> CGFloat {
        var x: CGFloat = 0, found = false, lastTrailing: CGFloat?
        ds.enumerateCaretOffsetsInLineFragment(at: l) { offset, location, leading, stop in
            if leading && location.compare(l) == .orderedSame { x = offset; found = true; stop.pointee = true }
            if !leading { lastTrailing = offset }
        }
        if !found, let lastTrailing { x = lastTrailing }
        return x
    }

    /// The location nearest `column` on the line above or below `l`; the document's start or end past the
    /// first or last line.
    private func verticalMove(_ ds: any NSTextSelectionDataSource, from l: any NSTextLocation, down: Bool, column: CGFloat) -> any NSTextLocation {
        let document = ds.documentRange
        guard let line = ds.textRange(for: .line, enclosing: l) else { return l }
        let target: any NSTextLocation
        if down {
            guard line.endLocation.compare(document.endLocation) == .orderedAscending || endsWithSeparator(ds, line) else {
                return document.endLocation
            }
            target = line.endLocation
        } else {
            guard line.location.compare(document.location) == .orderedDescending,
                  let previous = ds.location(line.location, offsetBy: -1) else { return document.location }
            target = previous
        }
        return nearest(ds, onLineAt: target, x: column)
    }

    private func endsWithSeparator(_ ds: any NSTextSelectionDataSource, _ range: NSTextRange) -> Bool {
        contentEnd(ds, range).compare(range.endLocation) == .orderedAscending
    }

    /// The insertion point on the line holding `l` whose caret is nearest `x`.
    private func nearest(_ ds: any NSTextSelectionDataSource, onLineAt l: any NSTextLocation, x: CGFloat) -> any NSTextLocation {
        var best: (any NSTextLocation)?, distance = CGFloat.infinity
        ds.enumerateCaretOffsetsInLineFragment(at: l) { offset, location, leading, _ in
            let d = abs(offset - x)
            guard d < distance else { return }
            distance = d
            best = leading ? location : (ds.textRange(for: .character, enclosing: location)?.endLocation ?? location)
        }
        if let best { return best }
        return ds.textRange(for: .line, enclosing: l)?.location ?? l
    }

    /// The insertion point nearest `point` (in the container).
    private func location(_ ds: any NSTextSelectionDataSource, at point: CGPoint, inContainerAt container: any NSTextLocation) -> (any NSTextLocation)? {
        let p = _OptionalRequirement.probe { ds.convertInteractionPoint(point, toContainerAt: container) } ?? point
        guard let line = ds.lineFragmentRange(for: p, inContainerAt: container) else { return nil }
        let candidate = nearest(ds, onLineAt: line.location, x: p.x)
        // A line that wraps ends where the next starts; a point there stays on this line's end.
        return candidate
    }

    // MARK: @generated stubs begin NSTextSelectionNavigation
    // MARK: @generated stubs end
}
