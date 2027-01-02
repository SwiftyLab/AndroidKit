import Foundation
import CoreGraphics
import QuartzCore
import TextEngine
import UIKitFoundationShims
import UIKitPlatform

// The editing machinery UITextField and UITextView share: the text and its selection (UTF-16 offsets, as
// NSRange counts them), edits that ask the host's delegate first, caret and selection geometry from
// TextEngine's layout, the blinking caret, and key commands (arrows, Home/End, Ctrl+A/C/X/V).

// MARK: - Positions and ranges

/// A UTF-16 offset into the text.
final class _TextPosition: UITextPosition {
    let offset: Int
    init(_ offset: Int) {
        self.offset = offset
        super.init()
    }
    override var description: String { "<_TextPosition \(offset)>" }
}

/// A range of UTF-16 offsets.
final class _TextRange: UITextRange {
    let range: NSRange
    init(_ range: NSRange) {
        self.range = range
        super.init()
    }
    convenience init(from a: Int, to b: Int) { self.init(NSRange(location: min(a, b), length: abs(b - a))) }
    override var start: UITextPosition { _TextPosition(range.location) }
    override var end: UITextPosition { _TextPosition(range.location + range.length) }
    override var isEmpty: Bool { range.length == 0 }
}

final class _TextSelectionRect: UITextSelectionRect {
    let _rect: CGRect
    let _containsStart: Bool
    let _containsEnd: Bool
    init(rect: CGRect, containsStart: Bool, containsEnd: Bool) {
        _rect = rect
        _containsStart = containsStart
        _containsEnd = containsEnd
        super.init()
    }
    override var rect: CGRect { _rect }
    override var writingDirection: NSWritingDirection { .leftToRight }
    override var containsStart: Bool { _containsStart }
    override var containsEnd: Bool { _containsEnd }
    override var isVertical: Bool { false }
    override var transform: CGAffineTransform { .identity }
}

extension UITextDirection {
    public static func layout(_ direction: UITextLayoutDirection) -> UITextDirection { UITextDirection(rawValue: direction.rawValue) }
    public static func storage(_ direction: UITextStorageDirection) -> UITextDirection { UITextDirection(rawValue: direction.rawValue) }
}

extension UITextPosition {
    /// The offset of a position UIKit made; 0 for others.
    var _offset: Int { (self as? _TextPosition)?.offset ?? 0 }
}

extension UITextRange {
    var _nsRange: NSRange {
        if let r = self as? _TextRange { return r.range }
        return NSRange(location: start._offset, length: max(0, end._offset - start._offset))
    }
}

/// Character, word, sentence-less line and paragraph boundaries over a text input's plain text.
final class _TextTokenizer: NSObject, UITextInputTokenizer {
    weak var editor: _TextEditor?
    init(_ editor: _TextEditor) {
        self.editor = editor
        super.init()
    }

    private func boundary(from offset: Int, _ granularity: UITextGranularity, forward: Bool) -> Int {
        guard let editor else { return offset }
        switch granularity {
        case .character: return forward ? editor.nextCharacter(after: offset) : editor.previousCharacter(before: offset)
        case .word: return forward ? editor.wordEnd(from: offset) : editor.wordStart(from: offset)
        case .line, .sentence, .paragraph:
            let r = editor.paragraphRange(at: offset)
            return forward ? r.location + r.length : r.location
        default: return forward ? editor.length : 0
        }
    }

    private func isForward(_ direction: UITextDirection) -> Bool {
        direction.rawValue == UITextStorageDirection.forward.rawValue || direction.rawValue == UITextLayoutDirection.right.rawValue
            || direction.rawValue == UITextLayoutDirection.down.rawValue
    }

    func isPosition(_ position: UITextPosition, atBoundary granularity: UITextGranularity, inDirection direction: UITextDirection) -> Bool {
        boundary(from: position._offset, granularity, forward: !isForward(direction)) == position._offset
            || boundary(from: position._offset, granularity, forward: isForward(direction)) == position._offset
    }

    func isPosition(_ position: UITextPosition, withinTextUnit granularity: UITextGranularity, inDirection direction: UITextDirection) -> Bool {
        guard let editor else { return false }
        let r = granularity == .word ? editor.wordRange(at: position._offset) : editor.paragraphRange(at: position._offset)
        return r.length > 0 && position._offset >= r.location && position._offset <= r.location + r.length
    }

    func position(from position: UITextPosition, toBoundary granularity: UITextGranularity, inDirection direction: UITextDirection) -> UITextPosition? {
        _TextPosition(boundary(from: position._offset, granularity, forward: isForward(direction)))
    }

    func rangeEnclosingPosition(_ position: UITextPosition, with granularity: UITextGranularity, inDirection direction: UITextDirection) -> UITextRange? {
        guard let editor else { return nil }
        switch granularity {
        case .character:
            let end = editor.nextCharacter(after: position._offset)
            return end > position._offset ? _TextRange(from: position._offset, to: end) : nil
        case .word:
            let r = editor.wordRange(at: position._offset)
            return r.length > 0 ? _TextRange(r) : nil
        case .document: return _TextRange(NSRange(location: 0, length: editor.length))
        default: return _TextRange(editor.paragraphRange(at: position._offset))
        }
    }
}

// MARK: - The editor

/// What a text control decides about its edits: its delegate's answers and what changes send.
@MainActor protocol _TextEditorHost: AnyObject {
    /// The delegate's `shouldChange…`; true without one.
    func _editorShouldChange(_ range: NSRange, replacement: String) -> Bool
    func _editorTextDidChange()
    func _editorSelectionDidChange()
    /// Attributes for typed text.
    var _editorTypingAttributes: [NSAttributedString.Key: Any] { get }
    /// Whether "\n" is text (UITextView) or Return (UITextField).
    var _editorIsMultiline: Bool { get }
}

/// The text, its selection and marked range, the layout that places them, and the caret.
@MainActor final class _TextEditor {
    weak var host: (any _TextEditorHost)?
    /// A text view swaps in its text storage, so its layout manager sees the edits.
    var storage = NSMutableAttributedString(string: "")
    /// True while the editor itself changes the storage (it sets the selection afterwards).
    private(set) var isMutating = false
    private(set) var selection = NSRange(location: 0, length: 0)
    /// The end of the selection that stays put while the other end moves (Shift+arrows, dragging).
    var anchor: Int?
    var markedRange: NSRange?
    var markedTextStyle: [NSAttributedString.Key: Any]?
    /// Counts `setText` calls: the input method's connection restarts when the whole text is set.
    private(set) var textReplacements = 0
    var isEditable = true
    weak var inputDelegate: (any UITextInputDelegate)?
    lazy var tokenizer = _TextTokenizer(self)

    var string: String { storage.string }
    var length: Int { storage.length }

    // MARK: Layout, in the canvas's coordinates

    /// The laid-out display text (bullets when secure).
    var block = _TextBlock.empty { didSet { layoutVersion &+= 1 } }
    /// Counts layouts: what's placed by the text's geometry follows it.
    private(set) var layoutVersion = 0
    /// Where the block's top-left sits in the canvas.
    var origin = CGPoint.zero
    /// The caret's spot when there's no text: x in the canvas, and the font's line height.
    var emptyCaretX: CGFloat = 0
    var lineHeight: CGFloat = 20
    /// Text offsets at each character boundary while secure text shows one bullet per character.
    var secureBoundaries: [Int]?

    // MARK: Caret

    let caretView = UIView()
    private var blinkGeneration = 0
    var showsCaret = false { didSet { updateCaret() } }

    init() {
        caretView.isUserInteractionEnabled = false
        caretView.isHidden = true
        caretView.layer.cornerRadius = 1
    }

    // MARK: Text

    func setText(_ text: NSAttributedString) {
        textReplacements &+= 1
        inputDelegate?.textWillChange(nil)
        isMutating = true
        // Copied first: other threads may be reading the app's string.
        storage.setAttributedString(text === storage ? text : text._ownImmutableCopy())
        isMutating = false
        forgetEdits()
        markedRange = nil
        selection = NSRange(location: storage.length, length: 0)
        anchor = nil
        inputDelegate?.textDidChange(nil)
    }

    /// The whole text was replaced through `replace` (an accessibility service set it, asking the delegate):
    /// the input method's connection restarts, as it does for `setText`, so it drops its stale text.
    func noteWholeTextReplaced() {
        textReplacements &+= 1
    }

    func setSelection(_ range: NSRange, notify: Bool = true) {
        let start = max(0, min(range.location, length))
        let end = max(start, min(range.location + range.length, length))
        let clamped = NSRange(location: start, length: end - start)
        guard clamped != selection else { updateCaret(); return }
        inputDelegate?.selectionWillChange(nil)
        selection = clamped
        inputDelegate?.selectionDidChange(nil)
        updateCaret()
        if notify { host?._editorSelectionDidChange() }
    }

    /// Replaces `range` with `text` if the host agrees; the caret goes after the new text.
    @discardableResult
    func replace(_ range: NSRange, with text: String, askingHost: Bool = true) -> Bool {
        func clamped(_ range: NSRange) -> NSRange {
            let start = max(0, min(range.location, length))
            return NSRange(location: start, length: max(0, min(range.length, length - start)))
        }
        var range = clamped(range)
        if askingHost, let host, !host._editorShouldChange(range, replacement: text) { return false }
        // The host may have changed the text while it was asked (a delegate that sets it itself and allows the
        // edit): the edit applies to what's there now.
        range = clamped(range)
        inputDelegate?.textWillChange(nil)
        let attributes = host?._editorTypingAttributes ?? [:]
        // The input method sends the whole word it composes for each letter: only what differs is typed.
        let (changed, typed) = range == markedRange ? difference(from: range, to: text) : (range, text)
        recordEdit(changed, replacement: typed)
        isMutating = true
        storage.replaceCharacters(in: changed, with: NSAttributedString(string: typed, attributes: attributes))
        isMutating = false
        finishReplacing(selection: NSRange(location: range.location + (text as NSString).length, length: 0))
        return true
    }

    /// The part of `range` that `text` changes, and what goes there: without the characters both start and end
    /// with, which keep their attributes.
    private func difference(from range: NSRange, to text: String) -> (NSRange, String) {
        func same(_ a: Character, _ b: Character) -> Bool { a == b && a.utf16.elementsEqual(b.utf16) }
        var old = Substring((storage.string as NSString).substring(with: range)), new = Substring(text)
        var start = range.location
        while let a = old.first, let b = new.first, same(a, b) {
            start += a.utf16.count
            old.removeFirst()
            new.removeFirst()
        }
        while let a = old.last, let b = new.last, same(a, b) {
            old.removeLast()
            new.removeLast()
        }
        return (NSRange(location: start, length: old.utf16.count), String(new))
    }

    private func finishReplacing(selection: NSRange) {
        markedRange = nil
        anchor = nil
        self.selection = selection
        inputDelegate?.textDidChange(nil)
        host?._editorTextDidChange()
        host?._editorSelectionDidChange()
        restartBlink()
    }

    // MARK: Undo

    /// One undoable edit: what's at `location` now (`inserted` long), and what was there before.
    private final class Edit: @unchecked Sendable {
        var location: Int, inserted: Int, removed: NSAttributedString
        init(location: Int, inserted: Int, removed: NSAttributedString) {
            self.location = location
            self.inserted = inserted
            self.removed = removed
        }
    }

    /// The edit typing adds to: a run of typing, composing or deleting undoes in one step.
    private var lastEdit: Edit?
    private var undoManager: UndoManager? { (host as? UIResponder)?.undoManager }

    /// The undo manager changes register with: none for secure text, or while its registration is off.
    var recordingUndoManager: UndoManager? {
        guard secureBoundaries == nil, (host as? UITextField)?.isSecureTextEntry != true,
              let manager = undoManager, manager.isUndoRegistrationEnabled else { return nil }
        return manager
    }

    /// Runs changes to the storage the editor itself makes.
    func mutate(_ body: () -> Void) {
        isMutating = true
        body()
        isMutating = false
    }

    /// What the edits being made are called in "Undo …".
    private var editName = "Typing"

    /// Registers the replacement of `range` (about to happen) with the host's undo manager.
    private func recordEdit(_ range: NSRange, replacement: String) {
        guard let manager = recordingUndoManager else { return }
        let added = (replacement as NSString).length
        guard range.length > 0 || added > 0 else { return }
        if let edit = lastEdit, replacement != "\n" {
            let end = edit.location + edit.inserted
            if range.location >= edit.location, range.location + range.length <= end, range.length > 0 || range.location == end {
                edit.inserted += added - range.length
                return
            }
            if added == 0, edit.inserted == 0, range.location + range.length == edit.location {
                let removed = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
                removed.append(edit.removed)
                edit.removed = removed
                edit.location = range.location
                return
            }
        }
        let edit = Edit(location: range.location, inserted: added, removed: storage.attributedSubstring(from: range))
        register(edit, with: manager)
        manager.setActionName(editName)
        lastEdit = edit
    }

    private func register(_ edit: Edit, with manager: UndoManager) {
        manager.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated { editor.revert(edit) }
        }
    }

    /// Puts back what an edit replaced, and registers the opposite (the redo, or the undo again).
    private func revert(_ edit: Edit) {
        lastEdit = nil
        guard edit.location + edit.inserted <= length else { return }
        let range = NSRange(location: edit.location, length: edit.inserted)
        if let manager = undoManager {
            register(Edit(location: edit.location, inserted: edit.removed.length, removed: storage.attributedSubstring(from: range)), with: manager)
        }
        inputDelegate?.textWillChange(nil)
        // The input method's connection starts again, as its text changed under it.
        textReplacements &+= 1
        isMutating = true
        storage.replaceCharacters(in: range, with: edit.removed)
        isMutating = false
        finishReplacing(selection: NSRange(location: edit.location + edit.removed.length, length: 0))
        adjustRestoredFonts()
    }

    /// Text put back has the fonts of the content size category it was recorded at: they follow today's.
    func adjustRestoredFonts() { (host as? any _ContentSizeCategoryAdjustingView)?._adjustFontForContentSizeCategory() }

    /// The next edit undoes on its own.
    func endEditRun() { lastEdit = nil }

    /// The text changed in other ways, so the recorded places no longer hold.
    func forgetEdits() {
        guard lastEdit != nil || undoManager?.canUndo == true || undoManager?.canRedo == true else { return }
        lastEdit = nil
        undoManager?.removeAllActions(withTarget: self)
    }

    /// Typed text replaces the marked text or the selection.
    func insert(_ text: String) {
        replace(markedRange ?? selection, with: text)
    }

    func deleteBackward() {
        if let markedRange, markedRange.length > 0 {
            replace(markedRange, with: "")
            return
        }
        if selection.length > 0 {
            replace(selection, with: "")
            return
        }
        guard selection.location > 0 else { return }
        let start = previousCharacter(before: selection.location)
        replace(NSRange(location: start, length: selection.location - start), with: "")
    }

    func deleteForward() {
        if selection.length > 0 {
            replace(selection, with: "")
            return
        }
        guard selection.location < length else { return }
        let end = nextCharacter(after: selection.location)
        replace(NSRange(location: selection.location, length: end - selection.location), with: "")
    }

    func setMarkedText(_ text: String?, selectedRange: NSRange) {
        let text = text ?? ""
        let target = markedRange ?? selection
        guard replace(target, with: text) else { return }
        let marked = NSRange(location: target.location, length: (text as NSString).length)
        markedRange = marked.length > 0 ? marked : nil
        let caret = NSRange(location: marked.location + min(selectedRange.location, marked.length),
                            length: min(selectedRange.length, max(0, marked.length - selectedRange.location)))
        setSelection(caret)
    }

    func unmarkText() {
        guard let markedRange else { return }
        self.markedRange = nil
        setSelection(NSRange(location: markedRange.location + markedRange.length, length: 0))
    }

    // MARK: Boundaries

    private func index(_ offset: Int) -> String.Index {
        String.Index(utf16Offset: max(0, min(offset, length)), in: string)
    }

    /// The start of the character before `offset` (whole grapheme clusters: emoji, accents).
    func previousCharacter(before offset: Int) -> Int {
        guard offset > 0 else { return 0 }
        let s = string
        let i = index(offset)
        guard i > s.startIndex else { return 0 }
        return s.index(before: i).utf16Offset(in: s)
    }

    func nextCharacter(after offset: Int) -> Int {
        let s = string
        let i = index(offset)
        guard i < s.endIndex else { return length }
        return s.index(after: i).utf16Offset(in: s)
    }

    private func isWordCharacter(at offset: Int) -> Bool {
        guard offset >= 0, offset < length else { return false }
        let s = string
        let i = index(offset)
        guard i < s.endIndex else { return false }
        return s[i].isLetter || s[i].isNumber || s[i] == "_" || s[i] == "'"
    }

    func wordStart(from offset: Int) -> Int {
        var o = offset
        while o > 0, !isWordCharacter(at: previousCharacter(before: o)) { o = previousCharacter(before: o) }
        while o > 0, isWordCharacter(at: previousCharacter(before: o)) { o = previousCharacter(before: o) }
        return o
    }

    func wordEnd(from offset: Int) -> Int {
        var o = offset
        while o < length, !isWordCharacter(at: o) { o = nextCharacter(after: o) }
        while o < length, isWordCharacter(at: o) { o = nextCharacter(after: o) }
        return o
    }

    /// The word around `offset`, or the run of other characters there.
    func wordRange(at offset: Int) -> NSRange {
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        var probe = min(offset, length - 1)
        if !isWordCharacter(at: probe), probe > 0, isWordCharacter(at: previousCharacter(before: probe)) {
            probe = previousCharacter(before: probe)
        }
        let isWord = isWordCharacter(at: probe)
        var start = probe, end = nextCharacter(after: probe)
        while start > 0, isWordCharacter(at: previousCharacter(before: start)) == isWord { start = previousCharacter(before: start) }
        while end < length, isWordCharacter(at: end) == isWord { end = nextCharacter(after: end) }
        return NSRange(location: start, length: end - start)
    }

    /// Where a tap puts the caret: at the nearer end of the word tapped, as on iOS, unless it's on the caret
    /// (which then stays, inside a word too).
    func tapOffset(near offset: Int, caret: NSRange? = nil) -> Int {
        if let caret, caret.length == 0, caret.location == offset { return offset }
        guard offset > 0, offset < length, isWordCharacter(at: offset), isWordCharacter(at: previousCharacter(before: offset)) else { return offset }
        let word = wordRange(at: offset)
        return offset - word.location < word.location + word.length - offset ? word.location : word.location + word.length
    }

    /// The paragraph around `offset`, without its newline.
    func paragraphRange(at offset: Int) -> NSRange {
        let ns = string as NSString
        var start = max(0, min(offset, length)), end = start
        while start > 0, ns.character(at: start - 1) != 10 { start -= 1 }
        while end < length, ns.character(at: end) != 10 { end += 1 }
        return NSRange(location: start, length: end - start)
    }

    // MARK: Display offsets (secure text)

    func displayOffset(_ textOffset: Int) -> Int {
        guard let b = secureBoundaries else { return textOffset }
        var lo = 0, hi = b.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if b[mid] <= textOffset { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    func textOffset(_ displayOffset: Int) -> Int {
        guard let b = secureBoundaries else { return max(0, min(displayOffset, length)) }
        return b[max(0, min(displayOffset, b.count - 1))]
    }

    /// The bullets secure text shows, and the boundaries that map them back.
    static func secureDisplay(of text: String) -> (bullets: String, boundaries: [Int]) {
        var boundaries = [0]
        var offset = 0
        for c in text {
            offset += c.utf16.count
            boundaries.append(offset)
        }
        return (String(repeating: "\u{2022}", count: boundaries.count - 1), boundaries)
    }

    // MARK: Geometry

    private var lines: [TextLine] { block.layout.lines }

    /// The line a display offset's caret sits on: where a wrapped line ends, the next line's start.
    private func lineIndex(forDisplay offset: Int) -> Int? {
        guard !lines.isEmpty else { return nil }
        for (i, line) in lines.enumerated() where offset >= line.utf16Range.lowerBound && offset <= line.utf16Range.upperBound {
            if offset == line.utf16Range.upperBound, i + 1 < lines.count, lines[i + 1].utf16Range.lowerBound == offset { continue }
            return i
        }
        return offset <= lines[0].utf16Range.lowerBound ? 0 : lines.count - 1
    }

    private func x(ofDisplay offset: Int, on line: TextLine) -> CGFloat {
        var best = line.carets.first?.x ?? 0
        for stop in line.carets where stop.utf16Offset <= offset { best = stop.x }
        return CGFloat(best)
    }

    /// The caret's rect for a text offset, in the canvas.
    func caretRect(at offset: Int) -> CGRect {
        let d = displayOffset(offset)
        guard let i = lineIndex(forDisplay: d) else {
            return CGRect(x: emptyCaretX - 1, y: origin.y, width: 2, height: lineHeight)
        }
        let line = lines[i]
        let x = origin.x + x(ofDisplay: d, on: line)
        return CGRect(x: x - 1, y: origin.y + CGFloat(line.origin.y), width: 2, height: CGFloat(line.height))
    }

    /// The text offset closest to a point in the canvas.
    func closestOffset(to point: CGPoint) -> Int {
        guard !lines.isEmpty else { return 0 }
        let y = point.y - origin.y
        var index = lines.count - 1
        for (i, line) in lines.enumerated() where y < CGFloat(line.origin.y + line.height) {
            index = i
            break
        }
        let line = lines[index]
        let wrapped = index + 1 < lines.count && lines[index + 1].utf16Range.lowerBound == line.utf16Range.upperBound
        let display = secureBoundaries == nil ? (string as NSString) : nil
        var best = line.utf16Range.lowerBound, bestDistance = CGFloat.infinity
        for (k, stop) in line.carets.enumerated() {
            if wrapped, k == line.carets.count - 1 { continue }
            // Only between whole characters.
            if let display, stop.utf16Offset > 0, stop.utf16Offset < display.length,
               display.rangeOfComposedCharacterSequence(at: stop.utf16Offset).location != stop.utf16Offset { continue }
            let distance = abs(origin.x + CGFloat(stop.x) - point.x)
            if distance < bestDistance {
                bestDistance = distance
                best = stop.utf16Offset
            }
        }
        return textOffset(best)
    }

    /// Whether a point is below the last line, where a tap puts the caret at the end of the text.
    func isBelowText(_ point: CGPoint) -> Bool {
        guard let last = lines.last else { return true }
        return point.y - origin.y >= CGFloat(last.origin.y + last.height)
    }

    /// Highlight rects for a text range, in the canvas: one per line it covers.
    func selectionRects(for range: NSRange) -> [CGRect] {
        guard range.length > 0 else { return [] }
        let start = displayOffset(range.location), end = displayOffset(range.location + range.length)
        guard !lines.isEmpty else { return [] }
        var rects: [CGRect] = []
        for (i, line) in lines.enumerated() {
            let lo = line.utf16Range.lowerBound, hi = line.utf16Range.upperBound
            let continues = i + 1 < lines.count && end > hi
            guard end >= lo, start <= hi, !(start == hi && continues) else { continue }
            let x0 = x(ofDisplay: max(start, lo), on: line)
            var x1 = x(ofDisplay: min(end, hi), on: line)
            // A selection that runs on past a newline covers a little of the line's end, as on iOS.
            if continues, lines[i + 1].utf16Range.lowerBound > hi { x1 += 4 }
            guard x1 > x0 else { continue }
            rects.append(CGRect(x: origin.x + x0, y: origin.y + CGFloat(line.origin.y), width: x1 - x0, height: CGFloat(line.height)))
        }
        return rects
    }

    /// The offset one line up or down from `offset` at the same x, or nil past the first or last line.
    func verticalMove(from offset: Int, lines delta: Int) -> Int? {
        let d = displayOffset(offset)
        guard let i = lineIndex(forDisplay: d) else { return nil }
        let target = i + delta
        guard lines.indices.contains(target) else { return nil }
        let x = origin.x + x(ofDisplay: d, on: lines[i])
        let line = lines[target]
        return closestOffset(to: CGPoint(x: x, y: origin.y + CGFloat(line.origin.y + line.height / 2)))
    }

    /// The start and end of the visual line `offset` is on.
    func lineBounds(at offset: Int) -> (start: Int, end: Int) {
        let d = displayOffset(offset)
        guard let i = lineIndex(forDisplay: d) else { return (0, length) }
        let line = lines[i]
        var end = line.utf16Range.upperBound
        let wrapped = i + 1 < lines.count && lines[i + 1].utf16Range.lowerBound == end
        if wrapped, let last = line.carets.dropLast().last { end = last.utf16Offset }
        return (textOffset(line.utf16Range.lowerBound), textOffset(end))
    }

    // MARK: Caret

    /// Places the caret at the selection, shown while editing with nothing selected, and blinking.
    func updateCaret() {
        _TextSelectionUI.editorDidUpdate(self)
        _TextSpelling.editorDidUpdate(self)
        let visible = showsCaret && selection.length == 0
        caretView.isHidden = !visible
        guard visible else { return }
        caretView.frame = caretRect(at: selection.location)
        restartBlink()
    }

    /// Shows the caret solidly, then blinks: on 0.5 s, off 0.5 s, as on iOS.
    func restartBlink() {
        blinkGeneration &+= 1
        caretView.alpha = 1
        guard showsCaret else { return }
        scheduleBlink(blinkGeneration, visible: true)
    }

    private func scheduleBlink(_ generation: Int, visible: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.blinkGeneration == generation, self.showsCaret else { return }
                self.caretView.alpha = visible ? 0 : 1
                self.scheduleBlink(generation, visible: !visible)
            }
        }
    }

    // MARK: Keys

    /// Arrows, Home/End, forward delete and the Ctrl (or Meta) shortcuts. Returns whether the key was one.
    func handleKey(code: Int32, modifiers: UInt32) -> Bool {
        let shift = modifiers & KeyCodes.shiftOn != 0
        let command = modifiers & (KeyCodes.ctrlOn | KeyCodes.metaOn) != 0
        func move(to target: Int) {
            if shift {
                let anchor = self.anchor ?? (target < selection.location ? selection.location + selection.length : selection.location)
                setSelection(NSRange(location: min(anchor, target), length: abs(target - anchor)))
                self.anchor = anchor
            } else {
                anchor = nil
                setSelection(NSRange(location: target, length: 0))
            }
        }
        /// The moving end of the selection.
        var head: Int {
            guard let anchor, selection.length > 0 else { return selection.location }
            return anchor == selection.location ? selection.location + selection.length : selection.location
        }
        switch code {
        case 21: // DPAD_LEFT
            if !shift, selection.length > 0 { move(to: selection.location) } else {
                move(to: command ? lineBounds(at: head).start : previousCharacter(before: head))
            }
        case 22: // DPAD_RIGHT
            if !shift, selection.length > 0 { move(to: selection.location + selection.length) } else {
                move(to: command ? lineBounds(at: head).end : nextCharacter(after: head))
            }
        case 19: // DPAD_UP
            move(to: verticalMove(from: head, lines: -1) ?? 0)
        case 20: // DPAD_DOWN
            move(to: verticalMove(from: head, lines: 1) ?? length)
        case 122: // MOVE_HOME
            move(to: command ? 0 : lineBounds(at: head).start)
        case 123: // MOVE_END
            move(to: command ? length : lineBounds(at: head).end)
        case _KeyCodes.forwardDel:
            guard isEditable else { return false }
            deleteForward()
        case 29 where command: // A
            selectAll()
        case 31 where command: // C
            copy()
        case 52 where command: // X
            cut()
        case 50 where command: // V
            paste()
        case 54 where command: // Z
            guard let manager = undoManager else { return false }
            if shift { if manager.canRedo { manager.redo() } } else if manager.canUndo { manager.undo() }
        default:
            return false
        }
        return true
    }

    // MARK: Edit actions

    func selectAll() {
        anchor = nil
        setSelection(NSRange(location: 0, length: length))
    }

    func copy() {
        guard selection.length > 0, secureBoundaries == nil else { return }
        UIPasteboard.general.string = (string as NSString).substring(with: selection)
    }

    func cut() {
        guard selection.length > 0, secureBoundaries == nil, isEditable else { return }
        copy()
        endEditRun()
        editName = "Cut"
        replace(selection, with: "")
        editName = "Typing"
        endEditRun()
    }

    func paste() {
        guard isEditable, var text = UIPasteboard.general.string, !text.isEmpty else { return }
        if host?._editorIsMultiline == false {
            text = text.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
        }
        endEditRun()
        editName = "Paste"
        insert(text)
        editName = "Typing"
        endEditRun()
    }
}

/// The text views' drawing surface: draws through a handler and holds the caret.
final class _TextCanvasView: UIView {
    var drawHandler: ((CGRect) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func draw(_ rect: CGRect) { drawHandler?(rect) }
}

/// Text responders that edit with keys beyond typing (see `_TextInputSession.insert`).
@MainActor protocol _TextKeyCommands: AnyObject {
    func _handleEditingKey(code: Int32, modifiers: UInt32) -> Bool
}

enum _TextEditing {
    /// Set while `endEditing(true)` resigns a text control, so its delegate can't refuse.
    nonisolated(unsafe) static var forcingEnd = false
    /// Unselected text around a selection is drawn with this behind the selected part.
    @MainActor static func selectionColor(_ tint: UIColor, traits: UITraitCollection) -> UIColor {
        tint.withAlphaComponent(traits.theme._control(\.textSelectionOpacity))
    }
}

extension UIView {
    /// Scrolls the scroll views around this view (not the view itself) the least that shows `rect` (in this
    /// view's coordinates), innermost first, as iOS does for a text input that starts editing or whose keyboard
    /// appears.
    func _scrollRectToVisibleInEnclosingScrollViews(_ rect: CGRect, animated: Bool) {
        var ancestor = superview
        while let a = ancestor {
            if let scroll = a as? UIScrollView, scroll.isScrollEnabled {
                scroll.scrollRectToVisible(convert(rect, to: scroll).insetBy(dx: 0, dy: -8), animated: animated)
            }
            ancestor = a.superview
        }
    }

    /// Resigns the first responder if it is this view or inside it. With `force`, its delegate can't refuse.
    func _resignEditing(force: Bool) -> Bool {
        guard let responder = UIResponder._firstResponder as? UIView, responder === self || responder.isDescendant(of: self) else { return true }
        let previous = _TextEditing.forcingEnd
        _TextEditing.forcingEnd = force
        defer { _TextEditing.forcingEnd = previous }
        return responder.resignFirstResponder()
    }
}
