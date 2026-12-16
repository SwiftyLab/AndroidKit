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

/// Lays out a content manager's elements in a text container, one `NSTextLayoutFragment` per element, on
/// TextEngine. Layout is lazy: fragments carry estimated sizes until something asks for their layout (the
/// viewport controller lays out only what's visible), and editing the content lays out again only the
/// paragraphs whose text changed.
open class NSTextLayoutManager: NSObject, NSTextSelectionDataSource {
    weak var _contentManager: NSTextContentManager?
    var _container: NSTextContainer?
    weak var _delegate: (any NSTextLayoutManagerDelegate)?
    /// One fragment per element, in document order.
    var _fragments: [NSTextLayoutFragment] = []
    var _fragmentsValid = false
    /// Fragments up to this index have their origins worked out.
    var _originsValidThrough = -1
    var _verticalAdjustment: CGFloat = 0
    /// The empty last line after a final paragraph separator (or of an empty document).
    var _extra: NSTextLayoutFragment?
    var _laidOutGeometry: (width: CGFloat, padding: CGFloat)?
    var _renderingRuns: [(range: NSRange, attributes: [NSAttributedString.Key: Any])] = []
    var _renderingVersion = 0
    var _validator: ((NSTextLayoutManager, NSTextLayoutFragment) -> Void)?
    var _selections: [NSTextSelection] = []
    var _navigation: NSTextSelectionNavigation?
    var _viewport: NSTextViewportLayoutController?
    var _queue: OperationQueue?
    var _limitsLayoutForSuspiciousContents = false
    var _usesFontLeading = true
    var _usesHyphenation = false
    var _resolvesNaturalAlignment = false

    public override init() { super.init() }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    // MARK: Configuration

    open var delegate: (any NSTextLayoutManagerDelegate)? {
        get { _delegate }
        set { _delegate = newValue; _invalidateAll() }
    }

    /// The container the text is laid out in: its width (0 for no limit) less the line fragment padding on
    /// each side is the width lines wrap at.
    open var textContainer: NSTextContainer? {
        get { _container }
        set {
            guard newValue !== _container else { return }
            if let old = _container, old._textLayoutManager === self { old._textLayoutManager = nil }
            _container = newValue
            if let newValue {
                if let other = newValue._textLayoutManager, other !== self { other._container = nil }
                newValue._textLayoutManager = self
            }
            _invalidateAll()
        }
    }

    open var textContentManager: NSTextContentManager? { _contentManager }

    /// Moves the layout manager to another content manager.
    open func replace(_ textContentManager: NSTextContentManager) {
        _contentManager?.removeTextLayoutManager(self)
        textContentManager.addTextLayoutManager(self)
    }

    /// Layout runs synchronously on the calling thread here, so there's no queue (nil unless set).
    open var layoutQueue: OperationQueue? {
        get { _queue }
        set { _queue = newValue }
    }

    /// Stored. TextEngine has no layout limit for pathological text.
    open var limitsLayoutForSuspiciousContents: Bool {
        get { _limitsLayoutForSuspiciousContents }
        set { _limitsLayoutForSuspiciousContents = newValue }
    }

    /// Stored. Lines are as tall as their fonts' ascent and descent; TextEngine adds no font leading either way.
    open var usesFontLeading: Bool {
        get { _usesFontLeading }
        set { _usesFontLeading = newValue }
    }

    /// Stored. TextEngine doesn't hyphenate, so lines break between words whatever this says.
    open var usesHyphenation: Bool {
        get { _usesHyphenation }
        set { _usesHyphenation = newValue }
    }

    /// Stored. Text is laid out left to right, where natural alignment is left either way.
    open var resolvesNaturalAlignmentWithBaseWritingDirection: Bool {
        get { _resolvesNaturalAlignment }
        set { _resolvesNaturalAlignment = newValue }
    }

    open var textSelections: [NSTextSelection] {
        get { _selections }
        set { _selections = newValue }
    }

    open var textSelectionNavigation: NSTextSelectionNavigation {
        get {
            if let _navigation { return _navigation }
            let n = NSTextSelectionNavigation(dataSource: self)
            _navigation = n
            return n
        }
        set { _navigation = newValue }
    }

    open var textViewportLayoutController: NSTextViewportLayoutController {
        if let _viewport { return _viewport }
        let v = NSTextViewportLayoutController(textLayoutManager: self)
        _viewport = v
        return v
    }

    // MARK: Fragments

    var _containerWidth: CGFloat {
        guard let c = _container else { return .infinity }
        let w = c.size.width
        return w > 0 && w < 1e7 ? w : .infinity
    }

    var _lineFragmentPadding: CGFloat { _container?.lineFragmentPadding ?? 0 }

    func _invalidateAll() {
        _fragmentsValid = false
        _fragments.forEach { $0._manager = nil }
        _fragments = []
        _originsValidThrough = -1
        _extra = nil
        _viewport?._setNeedsLayout()
    }

    /// The container's size or padding changed: fragments lay out again in it when next used.
    func _containerGeometryChanged() {
        _viewport?._setNeedsLayout()
        _notifyTextView(layout: true)
    }

    /// Tells the text view showing this layout manager's container (`UITextView(usingTextLayoutManager: true)`)
    /// that its layout or only its look went stale.
    func _notifyTextView(layout: Bool) {
        guard let view = _container?._textView else { return }
        MainActor.assumeIsolated { layout ? view._layoutManagerDidInvalidateLayout() : view._layoutManagerDidInvalidateDisplay() }
    }

    /// The alignment of natural paragraphs, and the look of links, from the text view showing the text.
    var _viewAlignment: NSTextAlignment? { didSet { if _viewAlignment != oldValue { _invalidateAll() } } }
    var _viewLinkAttributes: [NSAttributedString.Key: Any]? { didSet { _renderingVersion += 1 } }

    /// The content changed: build the fragment list again before the next use. `edit` (old range, new
    /// length) moves rendering attributes with the text.
    func _contentDidChange(_ edit: (range: NSRange, newLength: Int)?) {
        _fragmentsValid = false
        if let edit { _shiftRenderingRuns(edit.range, newLength: edit.newLength) }
        _viewport?._setNeedsLayout()
    }

    /// Brings the fragment list up to date with the content and the container's width.
    func _prepare() {
        let width = _containerWidth, padding = _lineFragmentPadding
        if let last = _laidOutGeometry, last.width != width || last.padding != padding {
            for f in _fragments { f._block = nil; f._lines = []; f._styled = nil; f._hasSize = false }
            _extra = nil
            _originsValidThrough = -1
        }
        _laidOutGeometry = (width, padding)
        guard !_fragmentsValid else { return }
        _fragmentsValid = true
        let old = _fragments
        var elements: [NSTextElement] = []
        _ = _contentManager?.enumerateTextElements(from: nil, options: []) { elements.append($0); return true }
        var byElement: [ObjectIdentifier: NSTextLayoutFragment] = [:]
        for f in old { if let e = f._element { byElement[ObjectIdentifier(e)] = f } }
        let fragments = elements.map { e -> NSTextLayoutFragment in
            if let f = byElement[ObjectIdentifier(e)], let r = e.elementRange {
                if f._range.isEqual(to: r) { return f }
                // The same element moved by an edit before it: same text, same layout, new range.
                if _TK2.offset(_contentManager, from: r.location, to: r.endLocation) == f._textLength {
                    f._range = r
                    f._styled = nil
                    f._needsRenderingValidation = true
                    return f
                }
            }
            return _makeFragment(for: e)
        }
        var list = fragments
        // Paragraphs whose text didn't change keep their fragment and its layout: match the old list from
        // both ends.
        var i = 0
        while i < old.count, i < list.count, _carry(old[i], into: &list, at: i) { i += 1 }
        var j = 0
        while j < old.count - i, j < list.count - i, _carry(old[old.count - 1 - j], into: &list, at: list.count - 1 - j) { j += 1 }
        for (i, f) in list.enumerated() { f._index = i; f._manager = self }
        // List elements have their markers in their text; other paragraphs in lists get theirs drawn.
        let lists = list.map { f in f._element is NSTextListElement ? [] : (f._paragraphStyle?.textLists ?? []) }
        let markers = lists.contains { !$0.isEmpty } ? _Typesetter.listMarkers(lists) : [:]
        for (i, f) in list.enumerated() { f._listMarker = markers[i] }
        _fragments = list
        _extra = nil
        _originsValidThrough = -1
    }

    /// Puts `old` in place of the new fragment at `index` when it lays out the same text, moved to the new
    /// element and range.
    private func _carry(_ old: NSTextLayoutFragment, into list: inout [NSTextLayoutFragment], at index: Int) -> Bool {
        let new = list[index]
        if old === new { return true }
        guard type(of: old) == type(of: new), let element = new._element, old._text.isEqual(to: new._text) else { return false }
        old._element = element
        old._range = new._range
        old._styled = nil
        old._needsRenderingValidation = true
        list[index] = old
        return true
    }

    private func _makeFragment(for element: NSTextElement) -> NSTextLayoutFragment {
        let location = element.elementRange?.location ?? documentRange.location
        if let delegate = _delegate,
           let f = _OptionalRequirement.probe({ delegate.textLayoutManager(self, textLayoutFragmentFor: location, in: element) }) {
            return f
        }
        return NSTextLayoutFragment(textElement: element, range: element.elementRange)
    }

    /// The fragment after a final paragraph separator, or of an empty document, holding the empty last line.
    func _extraFragment() -> NSTextLayoutFragment? {
        if let last = _fragments.last, _TK2.separatorLength(last._text.string) == 0 { return nil }
        if let _extra { return _extra }
        let end = documentRange.endLocation
        var attributes: [NSAttributedString.Key: Any] = [:]
        if let last = _fragments.last {
            let text = last._text
            if text.length > 0 { attributes = text.attributes(at: text.length - 1, effectiveRange: nil) }
        } else if let typing = _selections.first?.typingAttributes, !typing.isEmpty {
            attributes = typing
        }
        let paragraph = NSTextParagraph(attributedString: NSAttributedString(string: "", attributes: attributes))
        paragraph.elementRange = NSTextRange(location: end)
        paragraph.textContentManager = _contentManager
        let f = NSTextLayoutFragment(textElement: paragraph, range: paragraph.elementRange)
        f._manager = self
        f._index = _fragments.count
        let font = attributes[.font] as? UIFont
        let padding = _lineFragmentPadding, width = _containerWidth
        let available = width.isFinite ? max(width - 2 * padding, 0) : .infinity
        let line = _TK2.emptyLine(for: NSAttributedString(string: ""), at: 0, font: font ?? .systemFont(ofSize: 12))
        f._adopt(_TextBlock(layout: TextLayout(lines: [line], size: SIMD2(0, line.height)), styles: []),
                 width: available, text: NSAttributedString(string: ""))
        _extra = f
        return f
    }

    func _fragmentSizeChanged(_ f: NSTextLayoutFragment) {
        guard f !== _extra, f._index < _fragments.count, _fragments[f._index] === f else { return }
        _originsValidThrough = min(_originsValidThrough, f._index)
    }

    func _ensureOrigin(_ f: NSTextLayoutFragment) {
        if f === _extra {
            var y = _verticalAdjustment
            if let last = _fragments.last {
                _computeOrigins(through: _fragments.count - 1)
                y = last._origin.y + last._size.height + last.bottomMargin
            }
            f._origin = CGPoint(x: 0, y: y)
            return
        }
        guard f._manager === self, f._index < _fragments.count, _fragments[f._index] === f else { return }
        _computeOrigins(through: f._index)
    }

    private func _computeOrigins(through index: Int) {
        guard index > _originsValidThrough, index < _fragments.count else { return }
        var y = _verticalAdjustment
        if _originsValidThrough >= 0 {
            let p = _fragments[_originsValidThrough]
            y = p._origin.y + p._size.height + p.bottomMargin
        }
        for i in (_originsValidThrough + 1)...index {
            let f = _fragments[i]
            f._estimateSizeIfNeeded()
            y += f.topMargin
            f._origin = CGPoint(x: 0, y: y)
            y += f._size.height + f.bottomMargin
        }
        _originsValidThrough = index
    }

    /// The index of the fragment holding `location`: the last one starting at or before it.
    func _fragmentIndex(containing location: any NSTextLocation, in list: [NSTextLayoutFragment]) -> Int {
        var lo = 0, hi = list.count - 1, found = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if list[mid]._range.location.compare(location) != .orderedDescending { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }

    /// The index of the first fragment in `list` whose bottom (with its bottom margin) passes `isPast`, or
    /// the last index when none does. Fragments stack downwards, so this is a binary search: finding the
    /// fragments at a point or in a viewport doesn't walk the whole document.
    func _firstFragmentIndex(in list: [NSTextLayoutFragment], whereBottom isPast: (CGFloat) -> Bool) -> Int {
        var lo = 0, hi = list.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            let f = list[mid]
            if isPast(f.layoutFragmentFrame.maxY + f.bottomMargin) { hi = mid } else { lo = mid + 1 }
        }
        return max(lo, 0)
    }

    /// The fragments `range` touches, the extra line fragment included when the range reaches the end.
    func _fragments(intersecting range: NSTextRange) -> [NSTextLayoutFragment] {
        _prepare()
        var list = _fragments
        if let extra = _extraFragment() { list.append(extra) }
        guard !list.isEmpty else { return [] }
        let first = _fragmentIndex(containing: range.location, in: list)
        let last = _fragmentIndex(containing: range.endLocation, in: list)
        var result: [NSTextLayoutFragment] = []
        for i in first...max(first, last) {
            let f = list[i]
            if i > first, f._range.location.compare(range.endLocation) != .orderedAscending, !range.isEmpty { break }
            result.append(f)
        }
        return result
    }

    // MARK: Layout

    @discardableResult
    open func enumerateTextLayoutFragments(from location: (any NSTextLocation)?, options: NSTextLayoutFragment.EnumerationOptions = [],
                                           using block: (NSTextLayoutFragment) -> Bool) -> (any NSTextLocation)? {
        _prepare()
        var list = _fragments
        if options.contains(.ensuresExtraLineFragment), let extra = _extraFragment() { list.append(extra) }
        guard !list.isEmpty else { return nil }
        let reverse = options.contains(.reverse)
        var i = location.map { _fragmentIndex(containing: $0, in: list) } ?? (reverse ? list.count - 1 : 0)
        var last: NSTextLayoutFragment?
        while i >= 0 && i < list.count {
            let f = list[i]
            if options.contains(.ensuresLayout) { f._layoutIfNeeded() }
            last = f
            if !block(f) { break }
            i += reverse ? -1 : 1
        }
        guard let last else { return nil }
        return reverse ? last.rangeInElement.location : last.rangeInElement.endLocation
    }

    /// The (laid-out) fragment holding `location`.
    open func textLayoutFragment(for location: any NSTextLocation) -> NSTextLayoutFragment? {
        _prepare()
        guard !_fragments.isEmpty else { return nil }
        let f = _fragments[_fragmentIndex(containing: location, in: _fragments)]
        f._layoutIfNeeded()
        return f
    }

    /// The (laid-out) fragment whose frame, with its margins, takes in `position`'s y; nil past the text.
    open func textLayoutFragment(for position: CGPoint) -> NSTextLayoutFragment? {
        _prepare()
        guard let first = _fragments.first, position.y >= first.layoutFragmentFrame.minY - first.topMargin else { return nil }
        let start = _firstFragmentIndex(in: _fragments) { $0 > position.y }
        for f in _fragments[start...] {
            let frame = f.layoutFragmentFrame
            guard position.y < frame.maxY + f.bottomMargin else { continue }
            f._layoutIfNeeded()
            if position.y < f.layoutFragmentFrame.maxY + f.bottomMargin { return f }
        }
        return nil
    }

    open func ensureLayout(for range: NSTextRange) {
        for f in _fragments(intersecting: range) { f._layoutIfNeeded() }
    }

    open func ensureLayout(for bounds: CGRect) {
        _prepare()
        guard !_fragments.isEmpty else { return }
        let start = _firstFragmentIndex(in: _fragments) { $0 >= bounds.minY }
        for f in _fragments[start...] {
            let frame = f.layoutFragmentFrame
            if frame.minY > bounds.maxY { break }
            if frame.maxY >= bounds.minY { f._layoutIfNeeded() }
        }
    }

    /// Calls `body` with the fragments (the extra line fragment aside) that `bounds` shows.
    func _enumerateFragments(in bounds: CGRect, _ body: (NSTextLayoutFragment) -> Void) {
        _prepare()
        guard !_fragments.isEmpty else { return }
        for f in _fragments[_firstFragmentIndex(in: _fragments, whereBottom: { $0 >= bounds.minY })...] {
            let frame = f.layoutFragmentFrame
            if frame.minY > bounds.maxY { break }
            _validateRenderingAttributes(f)
            body(f)
        }
    }

    open func invalidateLayout(for range: NSTextRange) {
        for f in _fragments(intersecting: range) where f !== _extra { f.invalidateLayout() }
        _viewport?._setNeedsLayout()
        _notifyTextView(layout: true)
    }

    /// The area the text takes up: as wide as the container (the widest line when it has no width limit) and
    /// down to the last fragment, estimated where it isn't laid out yet.
    open var usageBoundsForTextContainer: CGRect {
        _prepare()
        let width = _containerWidth
        var bottom = _verticalAdjustment
        if let extra = _extraFragment() {
            bottom = extra.layoutFragmentFrame.maxY
        } else if let last = _fragments.last {
            bottom = last.layoutFragmentFrame.maxY + last.bottomMargin
        }
        let used = width.isFinite ? width : (_fragments.map { $0._block != nil ? $0._size.width : 0 }.max() ?? 0)
        let top = min(_verticalAdjustment, 0)
        return CGRect(x: 0, y: top, width: used, height: max(0, bottom - top))
    }

    // MARK: Editing

    open func replaceContents(in range: NSTextRange, with attributedString: NSAttributedString) {
        guard let manager = _contentManager else { return }
        manager.performEditingTransaction {
            manager.replaceContents(in: range, with: [NSTextParagraph(attributedString: attributedString)])
        }
    }

    open func replaceContents(in range: NSTextRange, with textElements: [NSTextElement]) {
        guard let manager = _contentManager else { return }
        manager.performEditingTransaction { manager.replaceContents(in: range, with: textElements) }
    }

    // MARK: Rendering attributes

    /// Attributes drawn on top of the text's own (colors, underlines, backgrounds) without changing the
    /// content or the layout.
    open func setRenderingAttributes(_ renderingAttributes: [NSAttributedString.Key: Any], for textRange: NSTextRange) {
        let r = _documentNSRange(textRange)
        _editRuns(r, fill: nil) { $0 = [:] }
        if !renderingAttributes.isEmpty {
            _renderingRuns.append((r, renderingAttributes))
            _renderingRuns.sort { $0.range.location < $1.range.location }
            _notifyTextView(layout: false)
        }
    }

    open func addRenderingAttribute(_ renderingAttribute: NSAttributedString.Key, value: Any?, for textRange: NSTextRange) {
        guard let value else { removeRenderingAttribute(renderingAttribute, for: textRange); return }
        _editRuns(_documentNSRange(textRange), fill: [renderingAttribute: value]) { $0[renderingAttribute] = value }
    }

    open func removeRenderingAttribute(_ renderingAttribute: NSAttributedString.Key, for textRange: NSTextRange) {
        _editRuns(_documentNSRange(textRange), fill: nil) { $0[renderingAttribute] = nil }
    }

    /// Calls `block` with each run of rendering attributes from `location` on (or back from it with `reverse`)
    /// until it returns false.
    open func enumerateRenderingAttributes(from location: any NSTextLocation, reverse: Bool,
                                           using block: (NSTextLayoutManager, [NSAttributedString.Key: Any], NSTextRange) -> Bool) {
        let o = _documentOffset(location)
        let runs = reverse ? _renderingRuns.filter { $0.range.location < o }.reversed()
            : _renderingRuns.filter { NSMaxRange($0.range) > o }
        for run in runs {
            let range = _TK2.range(_documentLocation(run.range.location), _documentLocation(NSMaxRange(run.range)))
            if !block(self, run.attributes, range) { return }
        }
    }

    /// Marks the fragments in `textRange` for the validator, which runs before they're next shown.
    open func invalidateRenderingAttributes(for textRange: NSTextRange) {
        for f in _fragments(intersecting: textRange) { f._needsRenderingValidation = true }
        _renderingVersion += 1
        _viewport?._setNeedsLayout()
        _notifyTextView(layout: false)
    }

    /// Called for each fragment the viewport controller shows that's new or had its rendering attributes
    /// invalidated, to set its rendering attributes.
    open var renderingAttributesValidator: ((NSTextLayoutManager, NSTextLayoutFragment) -> Void)? {
        get { _validator }
        set { _validator = newValue }
    }

    func _validateRenderingAttributes(_ f: NSTextLayoutFragment) {
        guard f._needsRenderingValidation else { return }
        f._needsRenderingValidation = false
        _validator?(self, f)
    }

    /// Links' look: the link color, underlined.
    open class var linkRenderingAttributes: [NSAttributedString.Key: Any] {
        [.foregroundColor: UIColor.link, .underlineStyle: NSUnderlineStyle.single.rawValue]
    }

    /// The attributes a link is drawn with: `linkRenderingAttributes`, or the delegate's.
    open func renderingAttributes(forLink link: Any, at location: any NSTextLocation) -> [NSAttributedString.Key: Any] {
        let defaults = _viewLinkAttributes ?? Self.linkRenderingAttributes
        return _delegate?.textLayoutManager(self, renderingAttributesForLink: link, at: location, defaultAttributes: defaults) ?? defaults
    }

    private func _editRuns(_ r: NSRange, fill: [NSAttributedString.Key: Any]?, _ body: (inout [NSAttributedString.Key: Any]) -> Void) {
        guard r.length > 0 else { return }
        _splitRuns(at: r.location)
        _splitRuns(at: NSMaxRange(r))
        var result: [(range: NSRange, attributes: [NSAttributedString.Key: Any])] = []
        var cursor = r.location
        for run in _renderingRuns {
            guard run.range.location < NSMaxRange(r), NSMaxRange(run.range) > r.location else { result.append(run); continue }
            if let fill, run.range.location > cursor {
                result.append((NSRange(location: cursor, length: run.range.location - cursor), fill))
            }
            var attributes = run.attributes
            body(&attributes)
            if !attributes.isEmpty { result.append((run.range, attributes)) }
            cursor = NSMaxRange(run.range)
        }
        if let fill, cursor < NSMaxRange(r) { result.append((NSRange(location: cursor, length: NSMaxRange(r) - cursor), fill)) }
        _renderingRuns = result.sorted { $0.range.location < $1.range.location }
        _renderingVersion += 1
        _viewport?._setNeedsLayout()
        _notifyTextView(layout: false)
    }

    private func _splitRuns(at o: Int) {
        guard let i = _renderingRuns.firstIndex(where: { $0.range.location < o && NSMaxRange($0.range) > o }) else { return }
        let run = _renderingRuns[i]
        _renderingRuns[i] = (NSRange(location: run.range.location, length: o - run.range.location), run.attributes)
        _renderingRuns.insert((NSRange(location: o, length: NSMaxRange(run.range) - o), run.attributes), at: i + 1)
    }

    private func _shiftRenderingRuns(_ edited: NSRange, newLength: Int) {
        guard !_renderingRuns.isEmpty else { return }
        let delta = newLength - edited.length
        func map(_ o: Int) -> Int { o <= edited.location ? o : o >= NSMaxRange(edited) ? o + delta : edited.location }
        _renderingRuns = _renderingRuns.compactMap { run in
            let s = map(run.range.location), e = map(NSMaxRange(run.range))
            return e > s ? (NSRange(location: s, length: e - s), run.attributes) : nil
        }
        _renderingVersion += 1
    }

    /// The fragment's text with rendering attributes and link attributes applied, or nil when it has none.
    func _styledText(for f: NSTextLayoutFragment) -> (version: Int, text: NSAttributedString)? {
        let text = f._text
        guard text.length > 0 else { return nil }
        let start = _documentOffset(f._range.location)
        let end = start + text.length
        let runs = _renderingRuns.filter { $0.range.location < end && NSMaxRange($0.range) > start }
        var links: [(NSRange, Any)] = []
        text.enumerateAttribute(.link, in: NSRange(location: 0, length: text.length), options: []) { value, range, _ in
            if let value { links.append((range, value)) }
        }
        guard !runs.isEmpty || !links.isEmpty else { return nil }
        let styled = NSMutableAttributedString(attributedString: text)
        for (range, link) in links {
            styled.addAttributes(renderingAttributes(forLink: link, at: f._location(at: range.location)), range: range)
        }
        for run in runs {
            let s = max(run.range.location, start) - start, e = min(NSMaxRange(run.range), end) - start
            styled.addAttributes(run.attributes, range: NSRange(location: s, length: e - s))
        }
        return (_renderingVersion &* 31 &+ links.count, styled)
    }

    // MARK: Locations

    open var documentRange: NSTextRange {
        _contentManager?.documentRange ?? NSTextRange(location: _TextKit2Location(0))
    }

    open func location(_ location: any NSTextLocation, offsetBy offset: Int) -> (any NSTextLocation)? {
        _TK2.location(_contentManager, location, offsetBy: offset)
    }

    open func offset(from: any NSTextLocation, to: any NSTextLocation) -> Int {
        _TK2.offset(_contentManager, from: from, to: to)
    }

    func _documentOffset(_ location: any NSTextLocation) -> Int {
        _TK2.offset(_contentManager, from: documentRange.location, to: location)
    }

    func _documentLocation(_ offset: Int) -> any NSTextLocation {
        let start = documentRange.location
        return _TK2.location(_contentManager, start, offsetBy: offset) ?? start
    }

    func _documentNSRange(_ range: NSTextRange) -> NSRange {
        let s = _documentOffset(range.location)
        return NSRange(location: s, length: max(0, _documentOffset(range.endLocation) - s))
    }

    // MARK: Selection data source

    /// Left to right, unless the paragraph's style says right to left.
    open func baseWritingDirection(at location: any NSTextLocation) -> NSTextSelectionNavigation.WritingDirection {
        guard let f = textLayoutFragment(for: location) else { return .leftToRight }
        return f._paragraphStyle?.baseWritingDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    /// The fragment for selection work at `location`: the extra line fragment at the end after a separator.
    func _selectionFragment(for location: any NSTextLocation) -> NSTextLayoutFragment? {
        _prepare()
        var list = _fragments
        if let extra = _extraFragment() { list.append(extra) }
        guard !list.isEmpty else { return nil }
        let f = list[_fragmentIndex(containing: location, in: list)]
        f._layoutIfNeeded()
        return f
    }

    /// Calls `block` with each character's leading and trailing caret x (in the container) on the line
    /// holding `location`.
    open func enumerateCaretOffsetsInLineFragment(at location: any NSTextLocation,
                                                  using block: (CGFloat, any NSTextLocation, Bool, UnsafeMutablePointer<ObjCBool>) -> Void) {
        guard let f = _selectionFragment(for: location),
              let line = f.textLineFragment(for: location, isUpstreamAffinity: false), let stops = line._line?.carets else { return }
        let x0 = f.layoutFragmentFrame.minX + f._padding
        var stop = ObjCBool(false)
        guard stops.count >= 2 else { return }
        for i in 0..<(stops.count - 1) {
            let a = stops[i], b = stops[i + 1]
            let loc = f._location(at: a.utf16Offset)
            block(x0 + CGFloat(a.x), loc, true, &stop)
            if stop.boolValue { return }
            block(x0 + CGFloat(b.x), loc, false, &stop)
            if stop.boolValue { return }
        }
    }

    /// Enumerates the document's characters, words, sentences, lines or paragraphs from `location`
    /// (backwards with `.reverse`), paragraph by paragraph.
    open func enumerateSubstrings(from location: any NSTextLocation, options: NSString.EnumerationOptions,
                                  using block: (String?, NSTextRange, NSTextRange?, UnsafeMutablePointer<ObjCBool>) -> Void) {
        _prepare()
        guard !_fragments.isEmpty else { return }
        let reverse = options.contains(.reverse)
        let kind = _TK2.SegmentKind(options)
        var i = _fragmentIndex(containing: location, in: _fragments)
        var first = true
        var stop = ObjCBool(false)
        while i >= 0 && i < _fragments.count {
            let f = _fragments[i]
            let text = f._text.string
            let o = first ? f._offset(of: location) : (reverse ? Int.max : Int.min)
            first = false
            var segments = _TK2.segments(text, kind)
            if reverse { segments.reverse() }
            let utf16 = Array(text.utf16)
            for s in segments {
                if reverse ? s.substring.location >= o : (NSMaxRange(s.substring) <= o && !(s.substring.length == 0 && s.substring.location >= o)) { continue }
                let substring = options.contains(.substringNotRequired) ? nil
                    : String(decoding: utf16[s.substring.location..<NSMaxRange(s.substring)], as: UTF16.self)
                let range = _TK2.range(f._location(at: s.substring.location), f._location(at: NSMaxRange(s.substring)))
                let enclosing = _TK2.range(f._location(at: s.enclosing.location), f._location(at: NSMaxRange(s.enclosing)))
                block(substring, range, enclosing, &stop)
                if stop.boolValue { return }
            }
            i += reverse ? -1 : 1
        }
    }

    /// The range of the line under `point` (in the container).
    open func lineFragmentRange(for point: CGPoint, inContainerAt location: any NSTextLocation) -> NSTextRange? {
        _prepare()
        var f = textLayoutFragment(for: point)
        if f == nil {
            guard let first = _fragments.first else { return _extraFragment()?.rangeInElement }
            if point.y < first.layoutFragmentFrame.minY { f = first } else { f = _extraFragment() ?? _fragments.last }
        }
        guard let f else { return nil }
        f._layoutIfNeeded()
        guard let line = f.textLineFragment(forVerticalOffset: point.y - f.layoutFragmentFrame.minY, requiresExactMatch: false) else {
            return f.rangeInElement
        }
        return _TK2.range(f._location(at: line.characterRange.location), f._location(at: NSMaxRange(line.characterRange)))
    }

    /// The character, word, sentence, line or paragraph around `location`.
    open func textRange(for selectionGranularity: NSTextSelection.Granularity, enclosing location: any NSTextLocation) -> NSTextRange? {
        guard let f = _selectionFragment(for: location) else { return nil }
        let text = f._text.string
        let k = f._offset(of: location)
        let length = text.utf16.count
        func make(_ r: NSRange) -> NSTextRange { _TK2.range(f._location(at: r.location), f._location(at: NSMaxRange(r))) }
        switch selectionGranularity {
        case .character:
            let chars = _TK2.segments(text, .composed)
            if let c = chars.first(where: { k >= $0.substring.location && k < NSMaxRange($0.substring) }) { return make(c.substring) }
            if let last = chars.last, k >= length { return make(last.substring) }
            return make(NSRange(location: k, length: 0))
        case .word:
            return make(_TK2.wordRange(in: text, at: k))
        case .sentence:
            let sentences = _TK2.segments(text, .sentences)
            if let s = sentences.first(where: { k >= $0.enclosing.location && k < NSMaxRange($0.enclosing) }) ?? sentences.last {
                return make(s.substring)
            }
            return make(NSRange(location: k, length: 0))
        case .paragraph:
            return f.rangeInElement
        case .line:
            guard let line = f.textLineFragment(for: location, isUpstreamAffinity: false) else { return f.rangeInElement }
            return make(line.characterRange)
        }
    }

    // MARK: Segments

    /// Calls `block` with the rectangles (in the container) `textRange` covers, a line at a time: its part
    /// of the range, the rectangle, the baseline's offset from the rectangle's top, and the container. An
    /// empty range gives a caret-wide rectangle.
    open func enumerateTextSegments(in textRange: NSTextRange, type: NSTextLayoutManager.SegmentType,
                                    options: NSTextLayoutManager.SegmentOptions = [],
                                    using block: (NSTextRange?, CGRect, CGFloat, NSTextContainer) -> Bool) {
        let container = _container ?? NSTextContainer()
        let fragments = _fragments(intersecting: textRange)
        guard !fragments.isEmpty else { return }
        let start = _documentOffset(textRange.location), end = _documentOffset(textRange.endLocation)
        struct Segment { var range: NSRange; var rect: CGRect; var baseline: CGFloat; var lineIndex: Int }
        var segments: [Segment] = []
        var lineIndex = 0
        for f in fragments {
            f._layoutIfNeeded()
            let frame = f.layoutFragmentFrame
            let fStart = _documentOffset(f._range.location)
            let text = f._text
            let lines = f._lines
            let rightEdge = frame.maxX - f._padding
            for (li, line) in lines.enumerated() {
                defer { lineIndex += 1 }
                guard let tl = line._line else { continue }
                let ls = fStart + tl.utf16Range.lowerBound
                let isLast = li == lines.count - 1
                let le = fStart + (isLast ? text.length : tl.utf16Range.upperBound)
                let contentEnd = fStart + tl.utf16Range.upperBound
                if start == end {
                    // A caret: on the line it's in, the earlier line at a wrap with upstream affinity.
                    let atWrapEnd = start == le && !isLast
                    let fits = start >= ls && (start < le || (isLast && start == le && le == contentEnd) || (atWrapEnd && options.contains(.upstreamAffinity)))
                    let takenByPrevious = start == ls && li > 0 && options.contains(.upstreamAffinity)
                    guard fits && !takenByPrevious else { continue }
                } else {
                    guard start < le && end > ls else { continue }
                }
                let a = max(start, ls), b = min(end, le)
                var x0 = frame.minX + line._caretX(a - fStart) + CGFloat(tl.origin.x)
                var x1 = frame.minX + line._caretX(min(b, contentEnd) - fStart) + CGFloat(tl.origin.x)
                if start != end, type == .selection, end > contentEnd, b == le { x1 = max(x0, rightEdge) }
                if start == end { x1 = x0 }
                if segments.isEmpty, options.contains(.headSegmentExtended) { x0 = frame.minX + f._padding }
                let rect = CGRect(x: x0, y: frame.minY + CGFloat(tl.origin.y), width: max(0, x1 - x0), height: CGFloat(tl.height))
                segments.append(Segment(range: NSRange(location: a, length: b - a), rect: rect, baseline: CGFloat(tl.ascent), lineIndex: lineIndex))
            }
        }
        if options.contains(.tailSegmentExtended), var last = segments.popLast(), let f = fragments.last {
            let edge = f.layoutFragmentFrame.maxX - f._padding
            last.rect.size.width = max(last.rect.width, edge - last.rect.minX)
            segments.append(last)
        }
        if options.contains(.middleFragmentsExcluded), segments.count > 2 {
            segments = [segments[0], segments[segments.count - 1]]
        }
        for s in segments {
            let range = options.contains(.rangeNotRequired) ? nil
                : _TK2.range(_documentLocation(s.range.location), _documentLocation(NSMaxRange(s.range)))
            if !block(range, s.rect, s.baseline, container) { return }
        }
    }

    // MARK: @generated stubs begin NSTextLayoutManager
    // MARK: @generated stubs end
}
