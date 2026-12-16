import Foundation
import CoreGraphics
import UIKitFoundationShims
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

/// An attributed string that tells its layout managers when it changes. Every mutation reports
/// `edited(_:range:changeInLength:)`; outside `beginEditing()`/`endEditing()` that calls `processEditing()`,
/// which tells the delegate and observers, fixes attributes, and has each layout manager invalidate the
/// changed text.
open class NSTextStorage: NSMutableAttributedString {
    private var _layoutManagers: [NSLayoutManager] = []
    private var _editedMask: NSTextStorage.EditActions = []
    private var _editedRange = NSRange(location: NSNotFound, length: 0)
    private var _changeInLength = 0
    private var _editingDepth = 0
    /// Mutations in progress: Foundation's convenience mutators may call the primitive ones, which must not
    /// report the same edit twice.
    private var _mutationDepth = 0
    private var _processing = false
    /// `processEditing` calls in progress (a subclass's override included).
    private var _processingCalls = 0
    /// Counts the edits this class has processed.
    private var _processedRounds = 0
    private weak var _delegate: (any NSTextStorageDelegate)?
    private weak var _observer: (any NSTextStorageObserving)?

    /// An empty text storage.
    public convenience init() { self.init(string: "") }

    public override init(string: String) { super.init(string: string) }
    public override init(string: String, attributes attrs: [NSAttributedString.Key: Any]? = nil) { super.init(string: string, attributes: attrs) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    /// Reads `attrString` under the lock every read of an app's string takes, as other threads may be reading it.
    public override init(attributedString attrString: NSAttributedString) {
        _attributedStringReadLock.lock()
        defer { _attributedStringReadLock.unlock() }
        super.init(attributedString: attrString)
    }

    open var delegate: (any NSTextStorageDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    /// The TextKit 2 content storage observing this text.
    open var textStorageObserver: (any NSTextStorageObserving)? {
        get { _observer }
        set { _observer = newValue }
    }

    open var layoutManagers: [NSLayoutManager] { _layoutManagers }

    open func addLayoutManager(_ aLayoutManager: NSLayoutManager) {
        guard !_layoutManagers.contains(where: { $0 === aLayoutManager }) else { return }
        _layoutManagers.append(aLayoutManager)
        aLayoutManager.textStorage = self
    }

    open func removeLayoutManager(_ aLayoutManager: NSLayoutManager) {
        guard let i = _layoutManagers.firstIndex(where: { $0 === aLayoutManager }) else { return }
        _layoutManagers.remove(at: i)
        if aLayoutManager.textStorage === self { aLayoutManager.textStorage = nil }
    }

    // MARK: Edits

    open var editedMask: NSTextStorage.EditActions { _editedMask }
    open var editedRange: NSRange { _editedRange }
    open var changeInLength: Int { _changeInLength }

    /// Attributes are fixed as each edit is processed, not lazily.
    open var fixesAttributesLazily: Bool { false }

    open func invalidateAttributes(in range: NSRange) {
        // Attributes are fixed right away (`fixesAttributesLazily` is false).
        fixAttributes(in: _clamp(range))
    }

    open func ensureAttributesAreFixed(in range: NSRange) {}

    /// Records an edit. As on iOS, `oldRange` is the changed range in the text before the edit and `delta` the
    /// change in length; `editedRange` becomes the range in the text after it.
    open func edited(_ editedMask: NSTextStorage.EditActions, range oldRange: NSRange, changeInLength delta: Int) {
        let editedRange = NSRange(location: oldRange.location, length: max(0, oldRange.length + delta))
        if _isSubclass, !_reportingOwnMutation { _mirrorSubclassEdit(range: editedRange, changeInLength: delta) }
        if _editedRange.location == NSNotFound {
            _editedRange = editedRange
        } else {
            // The earlier edits' range, moved past this edit (which replaced `replaced` in the text before it),
            // joined with this edit's range.
            let replacedEnd = editedRange.location + editedRange.length - delta
            func moved(_ x: Int, isEnd: Bool) -> Int {
                if x < editedRange.location || (isEnd && x == editedRange.location) { return x }
                if x >= replacedEnd { return x + delta }
                return isEnd ? NSMaxRange(editedRange) : editedRange.location
            }
            let start = min(moved(_editedRange.location, isEnd: false), editedRange.location)
            let end = max(moved(NSMaxRange(_editedRange), isEnd: true), NSMaxRange(editedRange))
            _editedRange = NSRange(location: start, length: max(0, end - start))
        }
        _editedMask.formUnion(editedMask)
        _changeInLength += delta
        if _editedRange.location + _editedRange.length > length {
            _editedRange.length = max(0, length - _editedRange.location)
        }
        if _editingDepth == 0, _processingCalls == 0 { _callProcessEditing() }
    }

    /// Calls `processEditing`, which a subclass may override to change attributes before calling `super`:
    /// edits made meanwhile join the ones being processed rather than starting another round.
    private func _callProcessEditing() {
        _processingCalls += 1
        defer { _processingCalls -= 1 }
        var runs = _processedRounds
        processEditing()
        // Edits a subclass made after calling `super.processEditing()` get their own round.
        var rounds = 0
        while _processedRounds != runs, _editedRange.location != NSNotFound, _editingDepth == 0, rounds < 4 {
            runs = _processedRounds
            processEditing()
            rounds += 1
        }
    }

    /// Tells the delegate, posts the notifications, fixes attributes, then has each layout manager (and the
    /// TextKit 2 observer) invalidate what changed.
    open func processEditing() {
        guard !_processing, _editedRange.location != NSNotFound else { return }
        _processing = true
        _processedRounds &+= 1
        defer { _processing = false }
        delegate?.textStorage(self, willProcessEditing: _editedMask, range: _editedRange, changeInLength: _changeInLength)
        NotificationCenter.default.post(name: NSTextStorage.willProcessEditingNotification, object: self)
        if _editedMask.contains(.editedCharacters) || _editedMask.contains(.editedAttributes) {
            let paragraphs = (string as NSString).paragraphRange(for: _clamp(_editedRange))
            // A subclass's own text is fixed through its primitives; this class's without reporting the fixes.
            if _isSubclass { fixAttributes(in: paragraphs) } else { _withoutReporting { fixAttributes(in: paragraphs) } }
        }
        delegate?.textStorage(self, didProcessEditing: _editedMask, range: _editedRange, changeInLength: _changeInLength)
        NotificationCenter.default.post(name: NSTextStorage.didProcessEditingNotification, object: self)
        let mask = _editedMask, range = _editedRange, delta = _changeInLength
        // The invalidated range covers whole paragraphs, as line breaking may change anywhere in them.
        let invalidated = (string as NSString).paragraphRange(for: _clamp(range))
        _editedMask = []
        _editedRange = NSRange(location: NSNotFound, length: 0)
        _changeInLength = 0
        for lm in _layoutManagers {
            lm.processEditing(for: self, edited: mask, range: range, changeInLength: delta, invalidatedRange: invalidated)
        }
        _observer?.processEditing(for: self, edited: mask, range: range, changeInLength: delta, invalidatedRange: invalidated)
    }

    private func _clamp(_ r: NSRange) -> NSRange {
        let start = max(0, min(r.location == NSNotFound ? 0 : r.location, length))
        return NSRange(location: start, length: max(0, min(r.length, length - start)))
    }

    open override func beginEditing() {
        _editingDepth += 1
    }

    open override func endEditing() {
        guard _editingDepth > 0 else { return }
        _editingDepth -= 1
        if _editingDepth == 0, _processingCalls == 0 { _callProcessEditing() }
    }

    // MARK: Mutations

    // A subclass may keep its own backing string and override the primitives (`string`,
    // `attributes(at:effectiveRange:)`, `replaceCharacters(in:with:)` with a String and
    // `setAttributes(_:range:)`), calling `edited` itself, as iOS documents. Foundation here implements the rest
    // of NSMutableAttributedString on its own storage rather than on those primitives, so for subclasses the
    // other mutators go through the primitives, and each `edited` call copies the edited range from the
    // primitives into Foundation's storage, which then mirrors the subclass's text for everything that reads it.

    /// Whether this is a subclass, whose primitives may hold the text.
    private var _isSubclass: Bool { type(of: self) != NSTextStorage.self }
    /// True while `edited` reports a mutation this class made itself (Foundation's storage already has it).
    private var _reportingOwnMutation = false

    /// After a subclass's primitive changed its own text, copies `range` (in the new text) from the primitives
    /// into Foundation's storage, unless the storage already has the change.
    private func _mirrorSubclassEdit(range: NSRange, changeInLength delta: Int) {
        let text = string as NSString
        let newLength = text.length
        let mirrorLength = super.length
        // Characters added or removed and the lengths already agree: the subclass wrote through `super`.
        if delta != 0, mirrorLength == newLength { return }
        let start = max(0, min(range.location, newLength))
        let length = max(0, min(range.length, newLength - start))
        let oldLength = max(0, min(length - (newLength - mirrorLength), mirrorLength - start))
        let replacement = NSMutableAttributedString(string: text.substring(with: NSRange(location: start, length: length)))
        var i = start
        while i < start + length {
            var run = NSRange(location: 0, length: 0)
            let attrs = attributes(at: i, effectiveRange: &run)
            let end = max(i + 1, min(NSMaxRange(run), start + length))
            if !attrs.isEmpty { replacement.setAttributes(attrs, range: NSRange(location: i - start, length: end - i)) }
            i = end
        }
        super.replaceCharacters(in: NSRange(location: start, length: oldLength), with: replacement)
    }

    private func _withoutReporting(_ body: () -> Void) {
        _mutationDepth += 1
        body()
        _mutationDepth -= 1
    }

    /// Runs a mutation and reports it once, unless it's inside another one.
    private func _mutate(_ mask: NSTextStorage.EditActions, range: () -> NSRange, delta: () -> Int, _ body: () -> Void) {
        guard _mutationDepth == 0 else { body(); return }
        _mutationDepth += 1
        body()
        _mutationDepth -= 1
        _reportingOwnMutation = true
        edited(mask, range: range(), changeInLength: delta())
        _reportingOwnMutation = false
    }

    /// For subclasses: `attrs` set (or changed by `change`) run by run through `setAttributes`.
    private func _changeAttributes(in range: NSRange, _ change: (inout [NSAttributedString.Key: Any]) -> Void) {
        let r = NSIntersectionRange(range, NSRange(location: 0, length: length))
        guard r.length > 0 else { return }
        var runs: [(NSRange, [NSAttributedString.Key: Any])] = []
        var i = r.location
        while i < NSMaxRange(r) {
            var run = NSRange(location: 0, length: 0)
            var attrs = attributes(at: i, effectiveRange: &run)
            let end = max(i + 1, min(NSMaxRange(run), NSMaxRange(r)))
            change(&attrs)
            runs.append((NSRange(location: i, length: end - i), attrs))
            i = end
        }
        beginEditing()
        for (run, attrs) in runs { setAttributes(attrs, range: run) }
        endEditing()
    }

    /// For subclasses: the characters through `replaceCharacters(in:with:)` with a String, then each run's
    /// attributes through `setAttributes`.
    private func _replace(_ range: NSRange, with attrString: NSAttributedString) {
        beginEditing()
        replaceCharacters(in: range, with: attrString.string)
        for run in attrString._runs {
            setAttributes(run.attributes, range: NSRange(location: range.location + run.range.location, length: run.range.length))
        }
        endEditing()
    }

    open override func replaceCharacters(in range: NSRange, with str: String) {
        let newLength = (str as NSString).length
        _mutate(.editedCharacters, range: { range }, delta: { newLength - range.length }) {
            super.replaceCharacters(in: range, with: str)
        }
    }

    open override func replaceCharacters(in range: NSRange, with attrString: NSAttributedString) {
        if _isSubclass { _replace(range, with: attrString); return }
        let newLength = attrString.length
        _mutate([.editedCharacters, .editedAttributes], range: { range }, delta: { newLength - range.length }) {
            attrString._whileReading { super.replaceCharacters(in: range, with: attrString) }
        }
    }

    open override func setAttributes(_ attrs: [NSAttributedString.Key: Any]?, range: NSRange) {
        _mutate(.editedAttributes, range: { range }, delta: { 0 }) { super.setAttributes(attrs, range: range) }
    }

    open override func addAttribute(_ name: NSAttributedString.Key, value: Any, range: NSRange) {
        if _isSubclass, _mutationDepth == 0 { _changeAttributes(in: range) { $0[name] = value }; return }
        _mutate(.editedAttributes, range: { range }, delta: { 0 }) { super.addAttribute(name, value: value, range: range) }
    }

    open override func addAttributes(_ attrs: [NSAttributedString.Key: Any], range: NSRange) {
        if _isSubclass, _mutationDepth == 0 { _changeAttributes(in: range) { $0.merge(attrs) { $1 } }; return }
        _mutate(.editedAttributes, range: { range }, delta: { 0 }) { super.addAttributes(attrs, range: range) }
    }

    open override func removeAttribute(_ name: NSAttributedString.Key, range: NSRange) {
        if _isSubclass, _mutationDepth == 0 { _changeAttributes(in: range) { $0[name] = nil }; return }
        _mutate(.editedAttributes, range: { range }, delta: { 0 }) { super.removeAttribute(name, range: range) }
    }

    open override func insert(_ attrString: NSAttributedString, at loc: Int) {
        if _isSubclass { _replace(NSRange(location: loc, length: 0), with: attrString); return }
        let n = attrString.length
        _mutate([.editedCharacters, .editedAttributes], range: { NSRange(location: loc, length: 0) }, delta: { n }) {
            attrString._whileReading { super.insert(attrString, at: loc) }
        }
    }

    open override func append(_ attrString: NSAttributedString) {
        if _isSubclass { _replace(NSRange(location: length, length: 0), with: attrString); return }
        let start = length, n = attrString.length
        _mutate([.editedCharacters, .editedAttributes], range: { NSRange(location: start, length: 0) }, delta: { n }) {
            attrString._whileReading { super.append(attrString) }
        }
    }

    open override func deleteCharacters(in range: NSRange) {
        if _isSubclass { replaceCharacters(in: range, with: ""); return }
        _mutate(.editedCharacters, range: { range }, delta: { -range.length }) {
            super.deleteCharacters(in: range)
        }
    }

    open override func setAttributedString(_ attrString: NSAttributedString) {
        if _isSubclass { _replace(NSRange(location: 0, length: length), with: attrString); return }
        let old = length, n = attrString.length
        _mutate([.editedCharacters, .editedAttributes], range: { NSRange(location: 0, length: old) }, delta: { n - old }) {
            attrString._whileReading { super.setAttributedString(attrString) }
        }
    }

    // MARK: @generated stubs begin NSTextStorage
    public static let didProcessEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "NSTextStorageDidProcessEditingNotification")
    public static let willProcessEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "NSTextStorageWillProcessEditingNotification")
    // MARK: @generated stubs end
}
