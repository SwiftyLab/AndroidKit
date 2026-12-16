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

/// The document model TextKit 2 lays out: elements in ranges of opaque locations. This base class keeps the
/// layout managers and editing transactions; `NSTextContentStorage` (or an app subclass) provides the content.
open class NSTextContentManager: NSObject, NSTextElementProvider {
    var _layoutManagers: [NSTextLayoutManager] = []
    weak var _primary: NSTextLayoutManager?
    weak var _delegate: (any NSTextContentManagerDelegate)?
    var _transactionDepth = 0
    /// Edits made in the current transaction: the old range and the new length, in UTF-16 offsets.
    var _pendingEdits: [(range: NSRange, newLength: Int)] = []
    var _hasUnknownEdit = false
    var _synchronizesLayoutManagers = true
    var _synchronizesToBackingStore = true

    public override init() { super.init() }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    open var delegate: (any NSTextContentManagerDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    // MARK: Layout managers

    open var textLayoutManagers: [NSTextLayoutManager] { _layoutManagers }

    open func addTextLayoutManager(_ textLayoutManager: NSTextLayoutManager) {
        guard !_layoutManagers.contains(where: { $0 === textLayoutManager }) else { return }
        if let other = textLayoutManager._contentManager, other !== self { other.removeTextLayoutManager(textLayoutManager) }
        _layoutManagers.append(textLayoutManager)
        textLayoutManager._contentManager = self
        textLayoutManager._contentDidChange(nil)
        if _primary == nil { _primary = textLayoutManager }
    }

    open func removeTextLayoutManager(_ textLayoutManager: NSTextLayoutManager) {
        guard let i = _layoutManagers.firstIndex(where: { $0 === textLayoutManager }) else { return }
        _layoutManagers.remove(at: i)
        if textLayoutManager._contentManager === self { textLayoutManager._contentManager = nil }
        textLayoutManager._contentDidChange(nil)
        if _primary === textLayoutManager { _primary = nil }
    }

    /// The layout manager whose selections edits act on; one of `textLayoutManagers` (others are ignored).
    open var primaryTextLayoutManager: NSTextLayoutManager? {
        get { _primary }
        set {
            guard let newValue else { _primary = nil; return }
            if _layoutManagers.contains(where: { $0 === newValue }) { _primary = newValue }
        }
    }

    // MARK: Synchronizing

    /// Whether layout managers update as soon as the content changes (at the end of an editing transaction).
    open var automaticallySynchronizesTextLayoutManagers: Bool {
        get { _synchronizesLayoutManagers }
        set { _synchronizesLayoutManagers = newValue }
    }

    /// Stored. Edits here go straight to the backing store, so there's nothing to synchronize later.
    open var automaticallySynchronizesToBackingStore: Bool {
        get { _synchronizesToBackingStore }
        set { _synchronizesToBackingStore = newValue }
    }

    /// Tells the layout managers about the edits so far, then calls `completionHandler` with no error.
    open func synchronizeTextLayoutManagers(_ completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        _flushEdits(force: true)
        completionHandler?(nil)
    }

    /// The backing store is always current: calls `completionHandler` with no error.
    open func synchronizeToBackingStore(_ completionHandler: (@Sendable ((any Error)?) -> Void)?) {
        completionHandler?(nil)
    }

    // MARK: Editing

    open var hasEditingTransaction: Bool { _transactionDepth > 0 }

    /// Runs `transaction`, telling the layout managers about its edits when the outermost transaction ends.
    open func performEditingTransaction(_ transaction: () -> Void) {
        _transactionDepth += 1
        transaction()
        _transactionDepth -= 1
        if _transactionDepth == 0 {
            // Edits straight to the backing store don't report themselves: lay everything out again.
            if _pendingEdits.isEmpty { _hasUnknownEdit = true }
            _flushEdits(force: false)
        }
    }

    /// Records that `originalTextRange` became `newTextRange`; layout managers hear about it at the end of
    /// the transaction, or now outside one.
    open func recordEditAction(in originalTextRange: NSTextRange, newTextRange: NSTextRange) {
        let start = documentRange.location
        let s = _TK2.offset(self, from: start, to: originalTextRange.location)
        let oldLength = _TK2.offset(self, from: originalTextRange.location, to: originalTextRange.endLocation)
        let newLength = _TK2.offset(self, from: newTextRange.location, to: newTextRange.endLocation)
        _recordEdit(NSRange(location: s, length: oldLength), newLength: newLength)
    }

    func _recordEdit(_ range: NSRange, newLength: Int) {
        _contentEdited(range, newLength: newLength)
        _pendingEdits.append((range, newLength))
        if _transactionDepth == 0 { _flushEdits(force: false) }
    }

    /// The content changed: subclasses drop what they derived from it.
    func _contentChanged() {}

    /// The text in `range` was replaced by `newLength` units: subclasses keep what the edit didn't touch.
    func _contentEdited(_ range: NSRange, newLength: Int) { _contentChanged() }

    func _flushEdits(force: Bool) {
        guard force || _synchronizesLayoutManagers else { return }
        let edits = _pendingEdits, unknown = _hasUnknownEdit
        _pendingEdits = []
        _hasUnknownEdit = false
        if unknown { _contentChanged() }
        for manager in _layoutManagers {
            if edits.isEmpty { manager._contentDidChange(nil) }
            for edit in edits { manager._contentDidChange(edit) }
        }
    }

    // MARK: Elements

    /// The elements `range` touches.
    open func textElements(for range: NSTextRange) -> [NSTextElement] {
        var result: [NSTextElement] = []
        _ = enumerateTextElements(from: range.location, options: []) { element in
            guard let r = element.elementRange else { return true }
            if !result.isEmpty || !range.isEmpty, r.location.compare(range.endLocation) != .orderedAscending { return false }
            result.append(element)
            return true
        }
        return result
    }

    /// The whole document. The base class has no content: an empty range; subclasses override it.
    open var documentRange: NSTextRange { NSTextRange(location: _TextKit2Location(0)) }

    /// Calls `block` with each element from `textLocation` on (or back from it with `.reverse`) until it
    /// returns false. The base class has no elements; subclasses override it.
    open func enumerateTextElements(from textLocation: (any NSTextLocation)?, options: NSTextContentManager.EnumerationOptions,
                                    using block: (NSTextElement) -> Bool) -> (any NSTextLocation)? {
        nil
    }

    /// Replaces `range` with `textElements`. The base class has no content to change; subclasses override it.
    open func replaceContents(in range: NSTextRange, with textElements: [NSTextElement]?) {}

    /// Whether the delegate lets `element` be enumerated (yes without a delegate or an answer).
    func _shouldEnumerate(_ element: NSTextElement, _ options: NSTextContentManager.EnumerationOptions) -> Bool {
        guard let delegate = _delegate else { return true }
        return _OptionalRequirement.probe { delegate.textContentManager(self, shouldEnumerate: element, options: options) } ?? true
    }

    // MARK: @generated stubs begin NSTextContentManager
    // MARK: @generated stubs end
}

/// Content backed by an attributed string (an `NSTextStorage` by default), one `NSTextParagraph` per paragraph.
open class NSTextContentStorage: NSTextContentManager, NSTextStorageObserving {
    var _backing: NSAttributedString?
    var _includesTextListMarkers = false
    /// The paragraphs' ranges and the elements made for them so far, rebuilt after each change.
    var _paragraphs: [NSRange]?
    var _elements: [Int: NSTextParagraph] = [:]
    var _string: NSString = ""
    var _knownLength = -1
    /// Paragraph elements an edit didn't touch, by their start after it (and their length), so typing in a
    /// long document doesn't make every paragraph again.
    var _kept: [Int: (element: NSTextParagraph, length: Int)] = [:]

    public override init() {
        super.init()
        let storage = NSTextStorage(string: "")
        _backing = storage
        storage.textStorageObserver = self
    }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    /// The content. An `NSTextStorage` becomes the backing store (and `textStorage`); other attributed
    /// strings are copied into the current text storage, or become the backing store without one.
    open var attributedString: NSAttributedString? {
        get { _backing }
        set {
            if let storage = _backing as? NSTextStorage, let newValue, !(newValue is NSTextStorage) {
                storage.setAttributedString(newValue)
            } else {
                if let old = _backing as? NSTextStorage, old.textStorageObserver === self { old.textStorageObserver = nil }
                _backing = newValue
                if let storage = newValue as? NSTextStorage { storage.textStorageObserver = self }
            }
            _hasUnknownEdit = true
            _contentChanged()
            if _transactionDepth == 0 { _flushEdits(force: false) }
        }
    }

    open var textStorage: NSTextStorage? {
        get { _backing as? NSTextStorage }
        set { attributedString = newValue }
    }

    /// Stored: list markers are part of `NSTextListElement`s' text either way.
    open var includesTextListMarkers: Bool {
        get { _includesTextListMarkers }
        set { _includesTextListMarkers = newValue }
    }

    // MARK: Paragraphs

    override func _contentChanged() {
        _paragraphs = nil
        _elements = [:]
        _kept = [:]
    }

    override func _contentEdited(_ r: NSRange, newLength: Int) {
        let delta = newLength - r.length
        var kept: [Int: (element: NSTextParagraph, length: Int)] = [:]
        // Paragraphs wholly before the edit stay; those wholly after it move by the change in length. The
        // ones touching it (or right next to it, where a separator could join another) are made again.
        func keep(_ location: Int, _ length: Int, _ element: NSTextParagraph) {
            if location + length < r.location { kept[location] = (element, length) }
            else if location > NSMaxRange(r) { kept[location + delta] = (element, length) }
        }
        if let paragraphs = _paragraphs {
            for (i, e) in _elements where i < paragraphs.count { keep(paragraphs[i].location, paragraphs[i].length, e) }
        }
        for (location, k) in _kept { keep(location, k.length, k.element) }
        _contentChanged()
        // A delegate may make paragraphs from more than their own text: ask it again for every paragraph.
        if delegate == nil { _kept = kept }
    }

    /// The paragraphs' ranges, each with its separator.
    var _paragraphRanges: [NSRange] {
        let length = _backing?.length ?? 0
        if let _paragraphs, length == _knownLength { return _paragraphs }
        // Edited behind our back (the length changed without an edit being recorded): nothing carries over.
        if _paragraphs != nil { _kept = [:] }
        _elements = [:]
        let string = _backing?.string ?? ""
        _string = string as NSString
        _knownLength = length
        var ranges: [NSRange] = []
        let units = Array(string.utf16)
        var start = 0, i = 0
        while i < units.count {
            let u = units[i]
            if u == 0x0A || u == 0x0D || u == 0x2029 || u == 0x85 {
                if u == 0x0D, i + 1 < units.count, units[i + 1] == 0x0A { i += 1 }
                ranges.append(NSRange(location: start, length: i + 1 - start))
                start = i + 1
            }
            i += 1
        }
        if start < units.count { ranges.append(NSRange(location: start, length: units.count - start)) }
        _paragraphs = ranges
        return ranges
    }

    func _paragraphIndex(at offset: Int) -> Int? {
        let ranges = _paragraphRanges
        guard !ranges.isEmpty else { return nil }
        var lo = 0, hi = ranges.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if ranges[mid].location <= offset { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// The element for paragraph `index`: the delegate's, or an `NSTextParagraph` of its text.
    func _element(at index: Int) -> NSTextParagraph {
        if let e = _elements[index] { return e }
        let range = _paragraphRanges[index]
        if let k = _kept.removeValue(forKey: range.location), k.length == range.length {
            k.element.elementRange = NSTextRange(location: _TextKit2Location(range.location), end: _TextKit2Location(NSMaxRange(range)))
            _elements[index] = k.element
            return k.element
        }
        var element = (delegate as? NSTextContentStorageDelegate)?.textContentStorage(self, textParagraphWith: range)
        if element == nil {
            element = NSTextParagraph(_own: _backing?.attributedSubstring(from: range) ?? NSAttributedString(string: ""))
        }
        let e = element!
        e.elementRange = NSTextRange(location: _TextKit2Location(range.location), end: _TextKit2Location(NSMaxRange(range)))
        e.textContentManager = self
        _elements[index] = e
        return e
    }

    // MARK: Content manager

    open override var documentRange: NSTextRange {
        NSTextRange(location: _TextKit2Location(0), end: _TextKit2Location(_backing?.length ?? 0))!
    }

    open override func enumerateTextElements(from textLocation: (any NSTextLocation)?, options: NSTextContentManager.EnumerationOptions,
                                             using block: (NSTextElement) -> Bool) -> (any NSTextLocation)? {
        let ranges = _paragraphRanges
        guard !ranges.isEmpty else { return nil }
        let reverse = options.contains(.reverse)
        var i: Int
        if let textLocation {
            let o = _offset(textLocation)
            if !reverse && o >= _knownLength { return textLocation }
            i = _paragraphIndex(at: min(o, max(_knownLength - 1, 0))) ?? 0
        } else {
            i = reverse ? ranges.count - 1 : 0
        }
        var last: NSTextParagraph?
        while i >= 0 && i < ranges.count {
            let element = _element(at: i)
            i += reverse ? -1 : 1
            guard _shouldEnumerate(element, options) else { continue }
            last = element
            if !block(element) { break }
        }
        guard let range = last?.elementRange else { return nil }
        return reverse ? range.location : range.endLocation
    }

    /// Replaces the text in `range` with the elements' text (paragraphs' attributed strings), or deletes it.
    open override func replaceContents(in range: NSTextRange, with textElements: [NSTextElement]?) {
        let replacement = NSMutableAttributedString(string: "")
        for element in textElements ?? [] {
            if let paragraph = element as? NSTextParagraph { replacement.append(paragraph.attributedString) }
        }
        _replace(_nsRange(range), with: replacement)
    }

    func _replace(_ r: NSRange, with replacement: NSAttributedString) {
        let length = _backing?.length ?? 0
        let r = NSRange(location: min(max(r.location, 0), length), length: max(0, min(NSMaxRange(r), length) - min(max(r.location, 0), length)))
        if let mutable = _backing as? NSMutableAttributedString {
            mutable.replaceCharacters(in: r, with: replacement)
        } else {
            let copy = NSMutableAttributedString(attributedString: _backing ?? NSAttributedString(string: ""))
            copy.replaceCharacters(in: r, with: replacement)
            _backing = copy
        }
        // A text storage reports the edit itself (`processEditing(for:edited:range:changeInLength:invalidatedRange:)`).
        if (_backing as? NSTextStorage)?.textStorageObserver !== self { _recordEdit(r, newLength: replacement.length) }
    }

    func _offset(_ location: any NSTextLocation) -> Int { (location as? _TextKit2Location)?.offset ?? 0 }

    func _nsRange(_ range: NSTextRange) -> NSRange {
        let s = _offset(range.location)
        return NSRange(location: s, length: max(0, _offset(range.endLocation) - s))
    }

    /// The location `offset` UTF-16 units from `location`, or nil outside the document.
    open func location(_ location: any NSTextLocation, offsetBy offset: Int) -> (any NSTextLocation)? {
        let o = _offset(location) + offset
        guard o >= 0, o <= (_backing?.length ?? 0) else { return nil }
        return _TextKit2Location(o)
    }

    open func offset(from: any NSTextLocation, to: any NSTextLocation) -> Int {
        _offset(to) - _offset(from)
    }

    /// `textRange` widened to whole grapheme clusters, so an edit never splits a character.
    open func adjustedRange(from textRange: NSTextRange, forEditingTextSelection: Bool) -> NSTextRange? {
        let length = _backing?.length ?? 0
        guard length > 0 else { return textRange }
        let r = _nsRange(textRange)
        let string = (_backing?.string ?? "") as NSString
        var start = min(r.location, length), end = min(NSMaxRange(r), length)
        if start < length { start = string.rangeOfComposedCharacterSequence(at: start).location }
        if r.length == 0 {
            end = start
        } else if end < length {
            let c = string.rangeOfComposedCharacterSequence(at: end)
            if c.location < end { end = NSMaxRange(c) }
        }
        return NSTextRange(location: _TextKit2Location(start), end: _TextKit2Location(max(start, end)))
    }

    open func attributedString(for textElement: NSTextElement) -> NSAttributedString? {
        (textElement as? NSTextParagraph)?.attributedString
    }

    open func textElement(for attributedString: NSAttributedString) -> NSTextElement? {
        NSTextParagraph(attributedString: attributedString)
    }

    // MARK: Text storage observing

    open func performEditingTransaction(for textStorage: NSTextStorage, using transaction: () -> Void) {
        performEditingTransaction(transaction)
    }

    /// Called by the text storage after an edit: drops the paragraphs and tells the layout managers.
    open func processEditing(for textStorage: NSTextStorage, edited editMask: NSTextStorage.EditActions, range newCharRange: NSRange,
                             changeInLength delta: Int, invalidatedRange invalidatedCharRange: NSRange) {
        guard textStorage === _backing else { return }
        let old = NSRange(location: newCharRange.location, length: max(0, newCharRange.length - delta))
        _recordEdit(old, newLength: newCharRange.length)
        for manager in textLayoutManagers {
            guard let view = manager._container?._textView else { continue }
            MainActor.assumeIsolated {
                view._textStorageDidProcessEditing(editMask, range: newCharRange, changeInLength: delta)
                view._layoutManagerDidInvalidateLayout()
            }
        }
    }

    // MARK: @generated stubs begin NSTextContentStorage
    // MARK: @generated stubs end
}
