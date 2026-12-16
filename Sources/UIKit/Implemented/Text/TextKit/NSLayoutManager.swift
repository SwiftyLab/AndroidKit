import Foundation
import CoreGraphics
import UIKitFoundationShims
import TextEngine
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// TextKit 1's layout manager: turns its text storage's characters into glyphs (one per UTF-16 character;
/// the later characters of a cluster get null glyphs), lays them out in its text containers with
/// `_Typesetter`, answers geometry questions and draws. Layout is done for all the text the first time it's
/// needed after a change, so layout is always contiguous.
open class NSLayoutManager: NSObject {
    private weak var _textStorage: NSTextStorage?
    private var _containers: [NSTextContainer] = []
    private weak var _delegate: (any NSLayoutManagerDelegate)?
    private var _layout: _TKResult?
    /// Glyphs and properties per character, made when first asked for.
    private var _glyphs: [(glyph: CGGlyph, property: NSLayoutManager.GlyphProperty)]?
    /// Glyphs a delegate (or a caller) set with `setGlyphs`.
    private var _glyphOverrides: [Int: (glyph: CGGlyph, property: NSLayoutManager.GlyphProperty)] = [:]
    private var _notShown: Set<Int> = []
    private var _drawsOutside: Set<Int> = []
    private var _attachmentSizes: [Int: CGSize] = [:]
    private var _generatingGlyphs = false
    /// Fonts and colors for text without them, and the extra line's font (the text view's).
    var _settings = _TKSettings()
    /// What the text view shows in place of the storage (links in its link attributes), if anything.
    var _displayText: ((NSAttributedString) -> NSAttributedString)?

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    // MARK: Text storage and containers

    open var textStorage: NSTextStorage? {
        get { _textStorage }
        set {
            _textStorage = newValue
            _invalidateAll()
        }
    }

    open var delegate: (any NSLayoutManagerDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    open var textContainers: [NSTextContainer] { _containers }

    open func addTextContainer(_ container: NSTextContainer) {
        insertTextContainer(container, at: _containers.count)
    }

    open func insertTextContainer(_ container: NSTextContainer, at index: Int) {
        _containers.insert(container, at: max(0, min(index, _containers.count)))
        container.layoutManager = self
        _invalidateAll()
    }

    open func removeTextContainer(at index: Int) {
        guard _containers.indices.contains(index) else { return }
        let c = _containers.remove(at: index)
        if c.layoutManager === self { c.layoutManager = nil }
        _invalidateAll()
    }

    open func textContainerChangedGeometry(_ container: NSTextContainer) {
        _invalidateAll()
    }

    // MARK: Options

    open var allowsNonContiguousLayout = false
    /// Layout is always contiguous.
    open var hasNonContiguousLayout: Bool { false }
    open var showsInvisibleCharacters = false { didSet { _invalidateDisplayAll() } }
    open var showsControlCharacters = false { didSet { _invalidateAll() } }
    open var usesFontLeading = true { didSet { _invalidateAll() } }
    /// Kept; there's no hyphenation.
    open var hyphenationFactor: CGFloat = 0
    /// Kept; there's no hyphenation.
    open var usesDefaultHyphenation = false
    open var limitsLayoutForSuspiciousContents = false

    // MARK: Invalidation

    private func _invalidateAll() {
        _glyphs = nil
        _layout = nil
        _notifyViews(layout: true)
        if let delegate { delegate.layoutManagerDidInvalidateLayout(self) }
    }

    private func _invalidateDisplayAll() { _notifyViews(layout: false) }

    private func _notifyViews(layout: Bool) {
        for c in _containers {
            guard let view = c._textView else { continue }
            MainActor.assumeIsolated { layout ? view._layoutManagerDidInvalidateLayout() : view._layoutManagerDidInvalidateDisplay() }
        }
    }

    open func invalidateGlyphs(forCharacterRange charRange: NSRange, changeInLength delta: Int, actualCharacterRange actualCharRange: NSRangePointer?) {
        actualCharRange?.pointee = charRange
        _glyphs = nil
        // Glyphs set for characters after the change move with them.
        if delta != 0 || !_glyphOverrides.isEmpty {
            var moved: [Int: (glyph: CGGlyph, property: NSLayoutManager.GlyphProperty)] = [:]
            for (i, g) in _glyphOverrides {
                if i < charRange.location { moved[i] = g } else if i >= NSMaxRange(charRange) - delta { moved[i + delta] = g }
            }
            _glyphOverrides = moved
        }
        _layout = nil
    }

    open func invalidateLayout(forCharacterRange charRange: NSRange, actualCharacterRange actualCharRange: NSRangePointer?) {
        if let ns = textStorage?.string as NSString? {
            let r = NSIntersectionRange(charRange, NSRange(location: 0, length: ns.length))
            actualCharRange?.pointee = ns.length > 0 ? ns.paragraphRange(for: r) : r
        } else {
            actualCharRange?.pointee = charRange
        }
        _layout = nil
        _notifyViews(layout: true)
        if let delegate { delegate.layoutManagerDidInvalidateLayout(self) }
    }

    open func invalidateDisplay(forCharacterRange charRange: NSRange) { _notifyViews(layout: false) }
    open func invalidateDisplay(forGlyphRange glyphRange: NSRange) { _notifyViews(layout: false) }

    open func processEditing(for textStorage: NSTextStorage, edited editMask: NSTextStorage.EditActions, range newCharRange: NSRange,
                             changeInLength delta: Int, invalidatedRange invalidatedCharRange: NSRange) {
        // Attribute changes (a font, or what a delegate's `shouldGenerateGlyphs` decides from them) regenerate
        // the glyphs too, dropping glyphs set for the edited paragraphs.
        invalidateGlyphs(forCharacterRange: invalidatedCharRange, changeInLength: editMask.contains(.editedCharacters) ? delta : 0,
                         actualCharacterRange: nil)
        invalidateLayout(forCharacterRange: invalidatedCharRange, actualCharacterRange: nil)
        for c in _containers {
            guard let view = c._textView else { continue }
            MainActor.assumeIsolated { view._textStorageDidProcessEditing(editMask, range: newCharRange, changeInLength: delta) }
        }
    }

    // MARK: Layout

    /// The text laid out, laying it out first if it changed.
    @discardableResult
    func _ensureLayout() -> _TKResult {
        if let l = _layout { return l }
        guard let storage = textStorage, !_containers.isEmpty else {
            let empty = _TKResult(firstUnlaid: 0)
            _layout = empty
            return empty
        }
        _generateGlyphsIfNeeded()
        var settings = _settings
        settings.showsControlCharacters = showsControlCharacters
        settings.usesFontLeading = usesFontLeading
        settings.hidden = Set(_glyphOverrides.filter { $0.value.property.contains(.null) }.keys)
        settings.attachmentSizes = _attachmentSizes
        let text = _displayText?(storage) ?? storage
        let r = _Typesetter(text: text, containers: _containers, settings: settings, layoutManager: self).run()
        _layout = r
        if let delegate {
            let used = Set(r.lines.map(\.container))
            for (i, c) in _containers.enumerated() where used.contains(i) || i == 0 {
                delegate.layoutManager(self, didCompleteLayoutFor: c, atEnd: r.firstUnlaid >= storage.length && i == (used.max() ?? 0))
            }
        }
        return r
    }

    private func _lines(in container: NSTextContainer) -> [_TKLine] {
        guard let ci = _containers.firstIndex(where: { $0 === container }) else { return [] }
        return _ensureLayout().lines.filter { $0.container == ci }
    }

    private func _containerIndex(_ container: NSTextContainer) -> Int? { _containers.firstIndex { $0 === container } }

    /// The line holding glyph `g` (its terminator included).
    private func _lineIndex(_ g: Int) -> Int? {
        let lines = _ensureLayout().lines
        var lo = 0, hi = lines.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let r = lines[mid].range
            if g < r.location { hi = mid - 1 } else if g >= NSMaxRange(r) { lo = mid + 1 } else { return mid }
        }
        return lines.firstIndex { NSLocationInRange(g, $0.range) }
    }

    /// The x of glyph `g`'s leading edge on `line` (a cluster's later characters share its first's).
    private func _x(_ g: Int, on line: _TKLine) -> CGFloat {
        var best = line.line.carets.first?.x ?? Float(line.usedRect.minX)
        for c in line.line.carets where c.utf16Offset <= g { best = c.x }
        return CGFloat(best)
    }

    open func ensureGlyphs(forCharacterRange charRange: NSRange) { _generateGlyphsIfNeeded() }
    open func ensureGlyphs(forGlyphRange glyphRange: NSRange) { _generateGlyphsIfNeeded() }
    open func ensureLayout(forCharacterRange charRange: NSRange) { _ensureLayout() }
    open func ensureLayout(forGlyphRange glyphRange: NSRange) { _ensureLayout() }
    open func ensureLayout(for container: NSTextContainer) { _ensureLayout() }
    open func ensureLayout(forBoundingRect bounds: CGRect, in container: NSTextContainer) { _ensureLayout() }

    open func firstUnlaidCharacterIndex() -> Int { _layout?.firstUnlaid ?? 0 }
    open func firstUnlaidGlyphIndex() -> Int { firstUnlaidCharacterIndex() }

    open func getFirstUnlaidCharacterIndex(_ charIndex: UnsafeMutablePointer<Int>?, glyphIndex: UnsafeMutablePointer<Int>?) {
        charIndex?.pointee = firstUnlaidCharacterIndex()
        glyphIndex?.pointee = firstUnlaidGlyphIndex()
    }

    // MARK: Glyphs

    open var numberOfGlyphs: Int { textStorage?.length ?? 0 }

    open func isValidGlyphIndex(_ glyphIndex: Int) -> Bool { glyphIndex >= 0 && glyphIndex < numberOfGlyphs }

    /// One glyph per UTF-16 character, from each character's font; then the delegate may change them.
    private func _generateGlyphsIfNeeded() {
        guard _glyphs == nil, let storage = textStorage else { return }
        let ns = storage.string as NSString
        let n = ns.length
        var glyphs: [(glyph: CGGlyph, property: NSLayoutManager.GlyphProperty)] = []
        glyphs.reserveCapacity(n)
        let string = storage.string
        var offset = 0
        var fontRuns: [(range: NSRange, font: UIFont)] = []
        storage.enumerateAttribute(.font, in: NSRange(location: 0, length: n), options: []) { value, r, _ in
            fontRuns.append((r, (value as? UIFont) ?? _settings.defaultFont))
        }
        var run = 0
        for ch in string {
            var first = true
            for scalar in ch.unicodeScalars {
                while run < fontRuns.count - 1, offset >= NSMaxRange(fontRuns[run].range) { run += 1 }
                let font = fontRuns.isEmpty ? _settings.defaultFont : fontRuns[run].font
                var property: NSLayoutManager.GlyphProperty = []
                switch scalar.value {
                case 0x00...0x1F, 0x7F, 0x2028, 0x2029, 0xFFFC: property = .controlCharacter
                default:
                    if !first { property = .nonBaseCharacter } else if scalar.properties.isWhitespace { property = .elastic }
                }
                let glyph = CGGlyph(truncatingIfNeeded: font._face?.glyph(for: scalar) ?? 0)
                glyphs.append((property.contains(.controlCharacter) ? 0xFFFF : glyph, property))
                if scalar.utf16.count == 2 { glyphs.append((0xFFFF, .null)) }
                offset += scalar.utf16.count
                first = false
            }
        }
        _glyphs = glyphs
        // The delegate sees each font run's glyphs and may replace them with `setGlyphs`.
        guard let delegate, !_generatingGlyphs else { return }
        _generatingGlyphs = true
        defer { _generatingGlyphs = false }
        for (range, font) in fontRuns where range.length > 0 {
            var ids = glyphs[range.location..<NSMaxRange(range)].map(\.glyph)
            var props = glyphs[range.location..<NSMaxRange(range)].map(\.property)
            var chars = Array(range.location..<NSMaxRange(range))
            let handled = ids.withUnsafeMutableBufferPointer { g in
                props.withUnsafeMutableBufferPointer { p in
                    chars.withUnsafeMutableBufferPointer { c in
                        _OptionalRequirement.probe {
                            delegate.layoutManager(self, shouldGenerateGlyphs: g.baseAddress!, properties: p.baseAddress!,
                                                   characterIndexes: c.baseAddress!, font: font, forGlyphRange: range)
                        }
                    }
                }
            }
            _ = handled
        }
    }

    private func _glyphInfo(_ i: Int) -> (glyph: CGGlyph, property: NSLayoutManager.GlyphProperty)? {
        _generateGlyphsIfNeeded()
        // Generating may have had the delegate set glyphs.
        if let o = _glyphOverrides[i] { return o }
        guard let g = _glyphs, g.indices.contains(i) else { return nil }
        return g[i]
    }

    open func glyph(at glyphIndex: Int, isValidIndex: UnsafeMutablePointer<ObjCBool>?) -> CGGlyph {
        let info = _glyphInfo(glyphIndex)
        isValidIndex?.pointee = ObjCBool(info != nil)
        return info?.glyph ?? 0
    }

    open func glyph(at glyphIndex: Int) -> CGGlyph { glyph(at: glyphIndex, isValidIndex: nil) }
    open func cgGlyph(at glyphIndex: Int, isValidIndex: UnsafeMutablePointer<ObjCBool>?) -> CGGlyph { glyph(at: glyphIndex, isValidIndex: isValidIndex) }
    open func cgGlyph(at glyphIndex: Int) -> CGGlyph { glyph(at: glyphIndex) }

    open func propertyForGlyph(at glyphIndex: Int) -> NSLayoutManager.GlyphProperty { _glyphInfo(glyphIndex)?.property ?? [] }

    open func getGlyphs(in glyphRange: NSRange, glyphs glyphBuffer: UnsafeMutablePointer<CGGlyph>?, properties props: UnsafeMutablePointer<NSLayoutManager.GlyphProperty>?,
                        characterIndexes charIndexBuffer: UnsafeMutablePointer<Int>?, bidiLevels bidiLevelBuffer: UnsafeMutablePointer<UInt8>?) -> Int {
        let start = max(0, glyphRange.location), end = min(numberOfGlyphs, NSMaxRange(glyphRange))
        guard end > start else { return 0 }
        for (k, i) in (start..<end).enumerated() {
            let info = _glyphInfo(i)
            glyphBuffer?[k] = info?.glyph ?? 0
            props?[k] = info?.property ?? []
            charIndexBuffer?[k] = i
            bidiLevelBuffer?[k] = 0
        }
        return end - start
    }

    /// Replaces glyphs (a delegate does this from `shouldGenerateGlyphs`). A `.null` property hides the glyph.
    open func setGlyphs(_ glyphs: UnsafePointer<CGGlyph>, properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                        characterIndexes charIndexes: UnsafePointer<Int>, font aFont: UIFont, forGlyphRange glyphRange: NSRange) {
        for k in 0..<max(0, glyphRange.length) {
            _glyphOverrides[charIndexes[k]] = (glyphs[k], props[k])
        }
        if !_generatingGlyphs { _layout = nil; _notifyViews(layout: true) }
    }

    open func characterIndexForGlyph(at glyphIndex: Int) -> Int { glyphIndex }
    open func glyphIndexForCharacter(at charIndex: Int) -> Int { charIndex }

    open func glyphRange(forCharacterRange charRange: NSRange, actualCharacterRange actualCharRange: NSRangePointer?) -> NSRange {
        let r = NSIntersectionRange(charRange, NSRange(location: 0, length: numberOfGlyphs))
        let result = charRange.length == 0 ? NSRange(location: min(max(0, charRange.location), numberOfGlyphs), length: 0) : r
        actualCharRange?.pointee = result
        return result
    }

    open func characterRange(forGlyphRange glyphRange: NSRange, actualGlyphRange: NSRangePointer?) -> NSRange {
        let r = glyphRange.length == 0 ? NSRange(location: min(max(0, glyphRange.location), numberOfGlyphs), length: 0)
            : NSIntersectionRange(glyphRange, NSRange(location: 0, length: numberOfGlyphs))
        actualGlyphRange?.pointee = r
        return r
    }

    open func setNotShownAttribute(_ flag: Bool, forGlyphAt glyphIndex: Int) {
        if flag { _notShown.insert(glyphIndex) } else { _notShown.remove(glyphIndex) }
        _notifyViews(layout: false)
    }

    /// Control characters, glyphs set null and glyphs marked not shown aren't drawn.
    open func notShownAttribute(forGlyphAt glyphIndex: Int) -> Bool {
        if _notShown.contains(glyphIndex) { return true }
        guard let p = _glyphInfo(glyphIndex)?.property else { return false }
        return p.contains(.null) || p.contains(.controlCharacter)
    }

    open func setDrawsOutsideLineFragment(_ flag: Bool, forGlyphAt glyphIndex: Int) {
        if flag { _drawsOutside.insert(glyphIndex) } else { _drawsOutside.remove(glyphIndex) }
    }

    open func drawsOutsideLineFragment(forGlyphAt glyphIndex: Int) -> Bool { _drawsOutside.contains(glyphIndex) }

    open func setAttachmentSize(_ attachmentSize: CGSize, forGlyphRange glyphRange: NSRange) {
        for i in glyphRange.location..<NSMaxRange(glyphRange) { _attachmentSizes[i] = attachmentSize }
        _layout = nil
        _notifyViews(layout: true)
    }

    /// An attachment glyph's size, or (-1, -1) for other glyphs.
    open func attachmentSize(forGlyphAt glyphIndex: Int) -> CGSize {
        for l in _ensureLayout().lines where NSLocationInRange(glyphIndex, l.range) {
            if let a = l.attachments.first(where: { $0.index == glyphIndex }) { return a.frame.size }
        }
        return CGSize(width: -1, height: -1)
    }

    // MARK: Line fragments

    open func textContainer(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?) -> NSTextContainer? {
        textContainer(forGlyphAt: glyphIndex, effectiveRange: effectiveGlyphRange, withoutAdditionalLayout: false)
    }

    open func textContainer(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?, withoutAdditionalLayout flag: Bool) -> NSTextContainer? {
        let layout = flag ? (_layout ?? _TKResult()) : _ensureLayout()
        var ci: Int?
        if let i = layout.lines.firstIndex(where: { NSLocationInRange(glyphIndex, $0.range) }) { ci = layout.lines[i].container }
        if ci == nil, glyphIndex == numberOfGlyphs, let e = layout.extraContainer { ci = e }
        guard let ci, _containers.indices.contains(ci) else {
            effectiveGlyphRange?.pointee = NSRange(location: NSNotFound, length: 0)
            return nil
        }
        if let effectiveGlyphRange {
            let ranges = layout.lines.filter { $0.container == ci }.map(\.range)
            let start = ranges.map(\.location).min() ?? glyphIndex, end = ranges.map(NSMaxRange).max() ?? glyphIndex
            effectiveGlyphRange.pointee = NSRange(location: start, length: end - start)
        }
        return _containers[ci]
    }

    open func setTextContainer(_ container: NSTextContainer, forGlyphRange glyphRange: NSRange) {
        guard let ci = _containerIndex(container) else { return }
        _ensureLayout()
        for i in _layout!.lines.indices where NSIntersectionRange(_layout!.lines[i].range, glyphRange).length > 0 { _layout!.lines[i].container = ci }
    }

    open func lineFragmentRect(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?) -> CGRect {
        lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: effectiveGlyphRange, withoutAdditionalLayout: false)
    }

    open func lineFragmentRect(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?, withoutAdditionalLayout flag: Bool) -> CGRect {
        if flag, _layout == nil { effectiveGlyphRange?.pointee = NSRange(location: NSNotFound, length: 0); return .zero }
        guard let i = _lineIndex(glyphIndex) else {
            effectiveGlyphRange?.pointee = NSRange(location: NSNotFound, length: 0)
            return .zero
        }
        let l = _ensureLayout().lines[i]
        effectiveGlyphRange?.pointee = l.range
        return l.rect
    }

    open func lineFragmentUsedRect(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?) -> CGRect {
        lineFragmentUsedRect(forGlyphAt: glyphIndex, effectiveRange: effectiveGlyphRange, withoutAdditionalLayout: false)
    }

    open func lineFragmentUsedRect(forGlyphAt glyphIndex: Int, effectiveRange effectiveGlyphRange: NSRangePointer?, withoutAdditionalLayout flag: Bool) -> CGRect {
        if flag, _layout == nil { effectiveGlyphRange?.pointee = NSRange(location: NSNotFound, length: 0); return .zero }
        guard let i = _lineIndex(glyphIndex) else {
            effectiveGlyphRange?.pointee = NSRange(location: NSNotFound, length: 0)
            return .zero
        }
        let l = _ensureLayout().lines[i]
        effectiveGlyphRange?.pointee = l.range
        return l.usedRect
    }

    open func setLineFragmentRect(_ fragmentRect: CGRect, forGlyphRange glyphRange: NSRange, usedRect: CGRect) {
        _ensureLayout()
        for i in _layout!.lines.indices where NSIntersectionRange(_layout!.lines[i].range, glyphRange).length > 0 || _layout!.lines[i].range == glyphRange {
            let old = _layout!.lines[i].rect
            _shiftLine(i, dx: fragmentRect.minX - old.minX, dy: fragmentRect.minY - old.minY)
            _layout!.lines[i].rect = fragmentRect
            _layout!.lines[i].usedRect = usedRect
            _layout!.lines[i].line.origin = SIMD2(Float(fragmentRect.minX), Float(usedRect.minY))
        }
        _notifyViews(layout: false)
    }

    /// Moves the glyphs from `glyphRange`'s start to the end of its line fragment so the first one is at
    /// `location` (relative to the fragment).
    open func setLocation(_ location: CGPoint, forStartOfGlyphRange glyphRange: NSRange) {
        guard let i = _lineIndex(glyphRange.location) else { return }
        let l = _layout!.lines[i]
        let current = CGPoint(x: _x(glyphRange.location, on: l) - l.rect.minX, y: l.baseline - l.rect.minY)
        let dx = Float(location.x - current.x), dy = Float(location.y - current.y)
        var line = l
        for r in line.line.runs.indices {
            for k in line.line.runs[r].positions.indices where line.runChars[r][k] >= glyphRange.location {
                line.line.runs[r].positions[k].x += dx
                line.line.runs[r].positions[k].y += dy
            }
        }
        for k in line.line.carets.indices where line.line.carets[k].utf16Offset >= glyphRange.location { line.line.carets[k].x += dx }
        for k in line.attachments.indices where line.attachments[k].index >= glyphRange.location {
            line.attachments[k].frame = line.attachments[k].frame.offsetBy(dx: CGFloat(dx), dy: CGFloat(dy))
        }
        _layout!.lines[i] = line
        _notifyViews(layout: false)
    }

    private func _shiftLine(_ i: Int, dx: CGFloat, dy: CGFloat) {
        guard dx != 0 || dy != 0 else { return }
        var l = _layout!.lines[i]
        let fx = Float(dx), fy = Float(dy)
        for r in l.line.runs.indices { for k in l.line.runs[r].positions.indices { l.line.runs[r].positions[k] += SIMD2(fx, fy) } }
        for r in l.extraRuns.indices { for k in l.extraRuns[r].positions.indices { l.extraRuns[r].positions[k] += SIMD2(fx, fy) } }
        for k in l.line.carets.indices { l.line.carets[k].x += fx }
        for k in l.attachments.indices { l.attachments[k].frame = l.attachments[k].frame.offsetBy(dx: dx, dy: dy) }
        l.usedRect = l.usedRect.offsetBy(dx: dx, dy: dy)
        _layout!.lines[i] = l
    }

    open func location(forGlyphAt glyphIndex: Int) -> CGPoint {
        guard let i = _lineIndex(glyphIndex) else { return .zero }
        let l = _ensureLayout().lines[i]
        return CGPoint(x: _x(glyphIndex, on: l) - l.rect.minX, y: l.baseline - l.rect.minY)
    }

    open func truncatedGlyphRange(inLineFragmentForGlyphAt glyphIndex: Int) -> NSRange {
        guard let i = _lineIndex(glyphIndex), let t = _ensureLayout().lines[i].truncated else { return NSRange(location: NSNotFound, length: 0) }
        return t
    }

    open func range(ofNominallySpacedGlyphsContaining glyphIndex: Int) -> NSRange {
        guard let i = _lineIndex(glyphIndex), let storage = textStorage, glyphIndex < storage.length else {
            return NSRange(location: glyphIndex, length: 0)
        }
        var r = NSRange()
        storage.attribute(.font, at: glyphIndex, longestEffectiveRange: &r, in: _ensureLayout().lines[i].range)
        return r
    }

    open var extraLineFragmentRect: CGRect { _ensureLayout().extraRect }
    open var extraLineFragmentUsedRect: CGRect { _ensureLayout().extraUsedRect }
    open var extraLineFragmentTextContainer: NSTextContainer? {
        guard let i = _ensureLayout().extraContainer, _containers.indices.contains(i) else { return nil }
        return _containers[i]
    }

    open func setExtraLineFragmentRect(_ fragmentRect: CGRect, usedRect: CGRect, textContainer container: NSTextContainer) {
        _ensureLayout()
        _layout!.extraRect = fragmentRect
        _layout!.extraUsedRect = usedRect
        _layout!.extraContainer = _containerIndex(container)
    }

    open func usedRect(for container: NSTextContainer) -> CGRect {
        let layout = _ensureLayout()
        guard let ci = _containerIndex(container) else { return .zero }
        var rect: CGRect?
        for l in layout.lines where l.container == ci { rect = rect.map { $0.union(l.usedRect) } ?? l.usedRect }
        for d in layout.decorations where d.container == ci { rect = rect.map { $0.union(d.frame) } ?? d.frame }
        if layout.extraContainer == ci, layout.extraRect != .zero { rect = rect.map { $0.union(layout.extraUsedRect) } ?? layout.extraUsedRect }
        return rect ?? .zero
    }

    open func glyphRange(for container: NSTextContainer) -> NSRange {
        let lines = _lines(in: container)
        guard let first = lines.first else {
            return NSRange(location: (_layout?.firstUnlaid ?? 0) < numberOfGlyphs ? (_layout?.firstUnlaid ?? 0) : numberOfGlyphs, length: 0)
        }
        let start = lines.map(\.range.location).min() ?? first.range.location
        let end = lines.map { NSMaxRange($0.range) }.max() ?? NSMaxRange(first.range)
        return NSRange(location: start, length: end - start)
    }

    open func glyphRange(forBoundingRect bounds: CGRect, in container: NSTextContainer) -> NSRange {
        var start = Int.max, end = Int.min
        for l in _lines(in: container) where l.rect.intersects(bounds) || l.usedRect.intersects(bounds) {
            start = min(start, l.range.location)
            end = max(end, NSMaxRange(l.range))
        }
        guard start <= end else { return NSRange(location: 0, length: 0) }
        return NSRange(location: start, length: end - start)
    }

    open func glyphRange(forBoundingRectWithoutAdditionalLayout bounds: CGRect, in container: NSTextContainer) -> NSRange {
        _layout == nil ? NSRange(location: 0, length: 0) : glyphRange(forBoundingRect: bounds, in: container)
    }

    /// The rect around the glyphs in `container`: from the first glyph's leading edge to the last's trailing
    /// edge, a line fragment tall.
    open func boundingRect(forGlyphRange glyphRange: NSRange, in container: NSTextContainer) -> CGRect {
        var rect: CGRect?
        for r in _rects(glyphRange, in: container, extendContinuing: false) { rect = rect.map { $0.union(r) } ?? r }
        return rect ?? .zero
    }

    /// One rect per line fragment the range covers.
    private func _rects(_ range: NSRange, in container: NSTextContainer, extendContinuing: Bool) -> [CGRect] {
        guard let ci = _containerIndex(container) else { return [] }
        let lines = _ensureLayout().lines
        var rects: [CGRect] = []
        let end = NSMaxRange(range)
        for (k, l) in lines.enumerated() where l.container == ci {
            let lo = l.range.location, hi = NSMaxRange(l.range)
            let contentEnd = l.line.utf16Range.upperBound
            let touches = range.length == 0 ? (range.location >= lo && range.location < max(hi, lo + 1)) : (range.location < hi && end > lo)
            guard touches else { continue }
            var x0 = _x(max(range.location, lo), on: l)
            var x1 = _x(min(end, contentEnd), on: l)
            if end > contentEnd, end >= hi, hi > contentEnd {
                // The range takes in the line's terminator.
                x1 = max(x1, CGFloat(l.line.carets.last?.x ?? Float(x1)))
            }
            if extendContinuing {
                let padding = container.lineFragmentPadding
                if range.location < lo { x0 = l.rect.minX + padding }
                if end > hi, k + 1 < lines.count { x1 = l.rect.maxX - padding }
            }
            rects.append(CGRect(x: x0, y: l.rect.minY, width: max(0, x1 - x0), height: l.rect.height))
        }
        return rects
    }

    open func enumerateLineFragments(forGlyphRange glyphRange: NSRange, using block: @escaping (CGRect, CGRect, NSTextContainer, NSRange, UnsafeMutablePointer<ObjCBool>) -> Void) {
        let lines = _ensureLayout().lines
        var stop = ObjCBool(false)
        for l in lines {
            let intersects = glyphRange.length == 0 ? NSLocationInRange(glyphRange.location, l.range)
                : NSIntersectionRange(l.range, glyphRange).length > 0
            guard intersects, _containers.indices.contains(l.container) else { continue }
            block(l.rect, l.usedRect, _containers[l.container], l.range, &stop)
            if stop.boolValue { break }
        }
    }

    open func enumerateEnclosingRects(forGlyphRange glyphRange: NSRange, withinSelectedGlyphRange selectedRange: NSRange, in textContainer: NSTextContainer,
                                      using block: @escaping (CGRect, UnsafeMutablePointer<ObjCBool>) -> Void) {
        let range = selectedRange.location == NSNotFound ? glyphRange : selectedRange
        var stop = ObjCBool(false)
        for r in _rects(range, in: textContainer, extendContinuing: true) {
            block(r, &stop)
            if stop.boolValue { break }
        }
    }

    // MARK: Hit testing

    /// The line nearest `point` in `container`.
    private func _line(at point: CGPoint, in container: NSTextContainer) -> _TKLine? {
        let lines = _lines(in: container)
        guard !lines.isEmpty else { return nil }
        // Fragments whose band holds the point, then the closest one across.
        let band = lines.filter { point.y >= $0.rect.minY && point.y < $0.rect.maxY }
        if !band.isEmpty {
            return band.min { a, b in
                func d(_ l: _TKLine) -> CGFloat { point.x < l.rect.minX ? l.rect.minX - point.x : point.x > l.rect.maxX ? point.x - l.rect.maxX : 0 }
                return d(a) < d(b)
            }
        }
        if point.y < lines.map(\.rect.minY).min()! { return lines.first }
        return lines.min { abs($0.rect.midY - point.y) < abs($1.rect.midY - point.y) } ?? lines.last
    }

    open func glyphIndex(for point: CGPoint, in container: NSTextContainer, fractionOfDistanceThroughGlyph partialFraction: UnsafeMutablePointer<CGFloat>?) -> Int {
        partialFraction?.pointee = 0
        guard let l = _line(at: point, in: container) else { return 0 }
        let carets = l.line.carets
        let contentEnd = l.line.utf16Range.upperBound
        guard carets.count > 1 else { return l.range.location }
        for k in 0..<(carets.count - 1) {
            let x0 = CGFloat(carets[k].x), x1 = CGFloat(carets[k + 1].x)
            if point.x < x1 || k == carets.count - 2 {
                if point.x < x0 { partialFraction?.pointee = 0 } else if x1 > x0 { partialFraction?.pointee = min(1, (point.x - x0) / (x1 - x0)) } else { partialFraction?.pointee = 1 }
                return min(carets[k].utf16Offset, max(l.range.location, contentEnd - 1))
            }
        }
        return l.range.location
    }

    open func glyphIndex(for point: CGPoint, in container: NSTextContainer) -> Int {
        glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: nil)
    }

    open func fractionOfDistanceThroughGlyph(for point: CGPoint, in container: NSTextContainer) -> CGFloat {
        var f: CGFloat = 0
        _ = glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: &f)
        return f
    }

    open func characterIndex(for point: CGPoint, in container: NSTextContainer, fractionOfDistanceBetweenInsertionPoints partialFraction: UnsafeMutablePointer<CGFloat>?) -> Int {
        glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: partialFraction)
    }

    open func getLineFragmentInsertionPoints(forCharacterAt charIndex: Int, alternatePositions aFlag: Bool, inDisplayOrder dFlag: Bool,
                                             positions: UnsafeMutablePointer<CGFloat>?, characterIndexes charIndexes: UnsafeMutablePointer<Int>?) -> Int {
        guard let i = _lineIndex(charIndex) ?? (charIndex == numberOfGlyphs ? _ensureLayout().lines.indices.last : nil) else { return 0 }
        let l = _ensureLayout().lines[i]
        for (k, c) in l.line.carets.enumerated() {
            positions?[k] = CGFloat(c.x) - l.rect.minX
            charIndexes?[k] = c.utf16Offset
        }
        return l.line.carets.count
    }

    // MARK: Drawing

    /// Block backgrounds and borders, then `.backgroundColor` runs (through `fillBackgroundRectArray`).
    open func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        guard let ctx = UIGraphicsGetCurrentContext(), let storage = textStorage else { return }
        let layout = _ensureLayout()
        let decorations = layout.decorations.filter { NSIntersectionRange($0.range, glyphsToShow).length > 0 }
        _Text.drawDecorations(decorations, at: origin, in: ctx)
        let text = _displayText?(storage) ?? storage
        for l in layout.lines {
            let r = NSIntersectionRange(l.range, glyphsToShow)
            guard r.length > 0, _containers.indices.contains(l.container) else { continue }
            let content = NSIntersectionRange(r, NSRange(location: l.range.location, length: l.line.utf16Range.upperBound - l.range.location))
            guard content.length > 0, NSMaxRange(content) <= text.length else { continue }
            text.enumerateAttribute(.backgroundColor, in: content, options: []) { value, run, _ in
                guard let color = value as? UIColor else { return }
                let x0 = _x(run.location, on: l), x1 = _x(NSMaxRange(run), on: l)
                guard x1 > x0 else { return }
                var rect = CGRect(x: origin.x + x0, y: origin.y + l.usedRect.minY, width: x1 - x0, height: l.usedRect.height)
                fillBackgroundRectArray(&rect, count: 1, forCharacterRange: run, color: color)
            }
        }
    }

    open func fillBackgroundRectArray(_ rectArray: UnsafePointer<CGRect>, count rectCount: Int, forCharacterRange charRange: NSRange, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        for i in 0..<rectCount { ctx.fill(rectArray[i]) }
        ctx.restoreGState()
    }

    /// The glyphs (list markers and ellipses with them), attachments, then underlines and strikethroughs
    /// (through `underlineGlyphRange` and `strikethroughGlyphRange`), at `origin` (the container's origin).
    open func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        guard let ctx = UIGraphicsGetCurrentContext(), let storage = textStorage else { return }
        let layout = _ensureLayout()
        var lines: [TextLine] = []
        var shown: [_TKLine] = []
        for l in layout.lines {
            let r = NSIntersectionRange(l.range, glyphsToShow)
            guard r.length > 0 || (glyphsToShow.length == 0 && NSLocationInRange(glyphsToShow.location, l.range)) else { continue }
            var line = l.line
            let whole = r == l.range && _notShown.isEmpty
            if !whole {
                for k in line.runs.indices {
                    var run = line.runs[k]
                    var glyphs: [UInt32] = [], positions: [SIMD2<Float>] = []
                    for (j, ch) in l.runChars[k].enumerated() where NSLocationInRange(ch, glyphsToShow) && !_notShown.contains(ch) {
                        glyphs.append(run.glyphs[j]); positions.append(run.positions[j])
                    }
                    run.glyphs = glyphs; run.positions = positions
                    line.runs[k] = run
                }
            }
            line.runs += l.extraRuns
            lines.append(line)
            shown.append(l)
        }
        guard !lines.isEmpty else { return }
        // Backgrounds and rules are drawn by the other methods.
        let styles = layout.styles.map { s -> _TextStyle in
            var s = s
            s.backgroundColor = nil
            s.underline = false
            s.strikethrough = false
            return s
        }
        _Text.draw(_TextBlock(layout: TextLayout(lines: lines, size: .zero), styles: styles), at: origin, in: ctx)
        for l in shown {
            let container = _containers.indices.contains(l.container) ? _containers[l.container] : nil
            for a in l.attachments where NSLocationInRange(a.index, glyphsToShow) {
                _Text.drawAttachment(a.object, index: a.index, frame: a.frame.offsetBy(dx: origin.x, dy: origin.y), container: container)
            }
        }
        let text = _displayText?(storage) ?? storage
        for l in shown {
            let contentRange = NSRange(location: l.range.location, length: l.line.utf16Range.upperBound - l.range.location)
            let r = NSIntersectionRange(contentRange, glyphsToShow)
            guard r.length > 0, NSMaxRange(r) <= text.length else { continue }
            text.enumerateAttribute(.underlineStyle, in: r, options: []) { value, run, _ in
                let style = Int(_Text.number(value) ?? 0)
                guard style != 0 else { return }
                underlineGlyphRange(run, underlineType: NSUnderlineStyle(rawValue: style), lineFragmentRect: l.rect,
                                    lineFragmentGlyphRange: l.range, containerOrigin: origin)
            }
            text.enumerateAttribute(.strikethroughStyle, in: r, options: []) { value, run, _ in
                let style = Int(_Text.number(value) ?? 0)
                guard style != 0 else { return }
                strikethroughGlyphRange(run, strikethroughType: NSUnderlineStyle(rawValue: style), lineFragmentRect: l.rect,
                                        lineFragmentGlyphRange: l.range, containerOrigin: origin)
            }
        }
        if showsInvisibleCharacters { _drawInvisibles(shown, range: glyphsToShow, text: text, origin: origin) }
    }

    /// Middle dots for spaces, arrows for tabs and pilcrows for paragraph ends, in light gray.
    private func _drawInvisibles(_ lines: [_TKLine], range: NSRange, text: NSAttributedString, origin: CGPoint) {
        let ns = text.string as NSString
        for l in lines {
            let r = NSIntersectionRange(l.range, range)
            guard r.length > 0 else { continue }
            for i in r.location..<NSMaxRange(r) where i < ns.length {
                let symbol: String
                switch ns.character(at: i) {
                case 0x20: symbol = "\u{00B7}"
                case 0x09: symbol = "\u{2192}"
                case 10, 13, 0x2029: symbol = "\u{00B6}"
                default: continue
                }
                let font = (text.attribute(.font, at: i, effectiveRange: nil) as? UIFont) ?? _settings.defaultFont
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.lightGray]
                let size = (symbol as NSString).size(withAttributes: attrs)
                let x = _x(i, on: l)
                (symbol as NSString).draw(at: CGPoint(x: origin.x + x, y: origin.y + l.baseline - font.ascender - (size.height - font.lineHeight) / 2),
                                          withAttributes: attrs)
            }
        }
    }

    /// The rule's ends: from the first glyph's leading edge to the last's trailing edge, trailing whitespace
    /// left out.
    private func _ruleExtent(_ glyphRange: NSRange, lineGlyphRange: NSRange) -> (CGFloat, CGFloat, _TKLine)? {
        guard let i = _lineIndex(glyphRange.location) else { return nil }
        let l = _ensureLayout().lines[i]
        var end = min(NSMaxRange(glyphRange), l.line.utf16Range.upperBound)
        if let ns = textStorage?.string as NSString? {
            while end > glyphRange.location, end - 1 < ns.length, [0x20, 0x09].contains(ns.character(at: end - 1)), end == l.line.utf16Range.upperBound { end -= 1 }
        }
        return (_x(glyphRange.location, on: l), _x(end, on: l), l)
    }

    private func _ruleFont(_ index: Int) -> UIFont {
        guard let s = textStorage, index < s.length else { return _settings.defaultFont }
        return (s.attribute(.font, at: index, effectiveRange: nil) as? UIFont) ?? _settings.defaultFont
    }

    /// Splits by word for `.byWord`, then draws each part with `drawUnderline`.
    open func underlineGlyphRange(_ glyphRange: NSRange, underlineType underlineVal: NSUnderlineStyle, lineFragmentRect lineRect: CGRect,
                                  lineFragmentGlyphRange lineGlyphRange: NSRange, containerOrigin: CGPoint) {
        let offset = _ruleFont(glyphRange.location).pointSize * 0.1
        for part in _wordParts(glyphRange, byWord: underlineVal.contains(.byWord)) {
            drawUnderline(forGlyphRange: part, underlineType: underlineVal, baselineOffset: offset, lineFragmentRect: lineRect,
                          lineFragmentGlyphRange: lineGlyphRange, containerOrigin: containerOrigin)
        }
    }

    open func strikethroughGlyphRange(_ glyphRange: NSRange, strikethroughType strikethroughVal: NSUnderlineStyle, lineFragmentRect lineRect: CGRect,
                                      lineFragmentGlyphRange lineGlyphRange: NSRange, containerOrigin: CGPoint) {
        let offset = -_ruleFont(glyphRange.location).pointSize * 0.3
        for part in _wordParts(glyphRange, byWord: strikethroughVal.contains(.byWord)) {
            drawStrikethrough(forGlyphRange: part, strikethroughType: strikethroughVal, baselineOffset: offset, lineFragmentRect: lineRect,
                              lineFragmentGlyphRange: lineGlyphRange, containerOrigin: containerOrigin)
        }
    }

    private func _wordParts(_ range: NSRange, byWord: Bool) -> [NSRange] {
        guard byWord, let ns = textStorage?.string as NSString? else { return [range] }
        var parts: [NSRange] = []
        var start: Int?
        for i in range.location..<NSMaxRange(range) where i < ns.length {
            let space = ns.character(at: i) == 0x20 || ns.character(at: i) == 0x09
            if space { if let s = start { parts.append(NSRange(location: s, length: i - s)); start = nil } } else if start == nil { start = i }
        }
        if let s = start { parts.append(NSRange(location: s, length: NSMaxRange(range) - s)) }
        return parts
    }

    /// Draws an underline `baselineOffset` below the line's baseline.
    open func drawUnderline(forGlyphRange glyphRange: NSRange, underlineType underlineVal: NSUnderlineStyle, baselineOffset: CGFloat,
                            lineFragmentRect lineRect: CGRect, lineFragmentGlyphRange lineGlyphRange: NSRange, containerOrigin: CGPoint) {
        _drawRule(glyphRange, style: underlineVal, offset: baselineOffset, colorKey: .underlineColor, lineGlyphRange: lineGlyphRange, origin: containerOrigin)
    }

    open func drawStrikethrough(forGlyphRange glyphRange: NSRange, strikethroughType strikethroughVal: NSUnderlineStyle, baselineOffset: CGFloat,
                                lineFragmentRect lineRect: CGRect, lineFragmentGlyphRange lineGlyphRange: NSRange, containerOrigin: CGPoint) {
        _drawRule(glyphRange, style: strikethroughVal, offset: baselineOffset, colorKey: .strikethroughColor, lineGlyphRange: lineGlyphRange, origin: containerOrigin)
    }

    private func _drawRule(_ range: NSRange, style: NSUnderlineStyle, offset: CGFloat, colorKey: NSAttributedString.Key, lineGlyphRange: NSRange, origin: CGPoint) {
        guard let ctx = UIGraphicsGetCurrentContext(), let storage = textStorage, range.location < storage.length,
              let (x0, x1, l) = _ruleExtent(range, lineGlyphRange: lineGlyphRange) else { return }
        let text = _displayText?(storage) ?? storage
        let attrs = text.attributes(at: range.location, effectiveRange: nil)
        let color = (attrs[colorKey] as? UIColor) ?? (attrs[.foregroundColor] as? UIColor) ?? _settings.defaultColor
        let font = (attrs[.font] as? UIFont) ?? _settings.defaultFont
        let t = ctx.ctm
        let scale = max(sqrt(abs(t.a * t.d - t.b * t.c)), 1)
        _Text.drawRule(style: style.rawValue, color: color, from: origin.x + x0, to: origin.x + x1, y: origin.y + l.baseline + offset,
                       thickness: max(font.pointSize / 14, 1 / scale), in: ctx)
    }

    /// Draws glyphs of `font` at `positions` (user space, on the baseline), in the attributes' color.
    open func showCGGlyphs(_ glyphs: UnsafePointer<CGGlyph>, positions: UnsafePointer<CGPoint>, count glyphCount: Int, font: UIFont,
                           textMatrix: CGAffineTransform, attributes: [NSAttributedString.Key: Any] = [:], in CGContext: CGContext) {
        guard glyphCount > 0, let face = font._face else { return }
        var run = PositionedRun.make(face: face, size: Float(font.pointSize), tag: 0, glyphs: [], positions: [])
        for i in 0..<glyphCount {
            run.glyphs.append(UInt32(glyphs[i]))
            let p = positions[i]
            run.positions.append(SIMD2(Float(p.x + textMatrix.tx), Float(p.y + textMatrix.ty)))
        }
        let style = _TextStyle(color: (attributes[.foregroundColor] as? UIColor) ?? .black, backgroundColor: nil, underline: false,
                               strikethrough: false, shadow: attributes[.shadow] as? NSShadow)
        let line = TextLine.make(runs: [run], scalarRange: 0..<0, utf16Range: 0..<0, origin: .zero, width: 0, ascent: 0, descent: 0, height: 0, carets: [])
        _Text.draw(_TextBlock(layout: TextLayout(lines: [line], size: .zero), styles: [style]), at: .zero, in: CGContext)
    }

    open func showCGGlyphs(_ glyphs: UnsafePointer<CGGlyph>, positions: UnsafePointer<CGPoint>, count glyphCount: Int, font: UIFont,
                           matrix textMatrix: CGAffineTransform, attributes: [NSAttributedString.Key: Any] = [:], in graphicsContext: CGContext) {
        showCGGlyphs(glyphs, positions: positions, count: glyphCount, font: font, textMatrix: textMatrix, attributes: attributes, in: graphicsContext)
    }

    // MARK: For UITextView

    /// The lines in `container` as the text editor sees them, with the extra line.
    func _editorBlock(for container: NSTextContainer) -> _TextBlock {
        let layout = _ensureLayout()
        guard let ci = _containerIndex(container) else { return .empty }
        var block = _Text.block(from: layout, container: ci, textLength: numberOfGlyphs)
        if layout.extraContainer == ci, let extra = layout.extraLine { block.layout.lines.append(extra) }
        return block
    }

    // MARK: @generated stubs begin NSLayoutManager
    // MARK: @generated stubs end
}
