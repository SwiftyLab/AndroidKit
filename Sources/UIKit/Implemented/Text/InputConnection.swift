import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform

// The input method's connection to the first responder (Android's InputConnection, which the platform's
// `InputConnectionService` hands to the input method). The input method edits through UITextInput, as
// iOS's keyboard does: composing text is marked text, commits replace it through `insertText`, corrections
// go through `replace(_:withText:)` (so delegates' `shouldChange…` see them), the action key is Return, and
// the keyboard follows the responder's UITextInputTraits. A responder that only adopts UIKeyInput gets text
// through `insertText` and `deleteBackward()`.
//
// Offsets are UTF-16 code units: Java strings count them, and UITextField and UITextView's positions do too.
// A custom UITextInput's positions are taken to count them as well.

/// Text controls whose editor the connection reaches directly, to mark existing text as composing without
/// replacing it (which UITextInput can't say) and to notice when their whole text is set.
@MainActor protocol _TextEditorOwning: AnyObject {
    var _editor: _TextEditor { get }
}

extension UITextField: _TextEditorOwning {}
extension UITextView: _TextEditorOwning {}

/// The connection's side in UIKit: answers the input method from the first responder, and tells it about
/// changes it didn't make.
@MainActor final class _InputConnection: InputConnectionClient {
    static let shared = _InputConnection()

    /// The platform's connection service, when the input method can connect to UIKit.
    static var service: (any InputConnectionService)? {
        guard let service = Platforms.current?.textInput as? any InputConnectionService, service.hasInputConnection else { return nil }
        return service
    }

    /// The responder the input method's connection serves.
    private weak var connected: UIResponder?
    private(set) var batchDepth = 0
    /// Set while the input method's calls run: what they change is reported when they end.
    private var callDepth = 0
    /// What the input method was last told.
    private(set) var lastReported: TextInputSelection?
    /// `_TextEditor.textReplacements` when the connection started: a change means the text was set.
    private var lastTextReplacements = 0
    private(set) var restartPending = false
    private(set) var syncPending = false
    /// For a responder that only adopts UIKeyInput: the composing text, already typed.
    private var keyComposing = ""
    private lazy var watcher = _InputConnectionWatcher(self)

    // MARK: Starting

    /// The first responder changed, or asked to reload its input views: restart input on the next turn of
    /// the main queue, once the responder has set itself up (e.g. placed its caret).
    func responderDidChange() {
        guard let service = Self.service else { return }
        service.inputConnectionClient = self
        guard !restartPending else { return }
        restartPending = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated { if _InputConnection.shared.restartPending { _InputConnection.shared.restart() } }
        }
    }

    /// The keyboard was asked for again: a service the connection hasn't met (the activity was recreated)
    /// needs input started.
    func keyboardRequested() {
        guard let service = Self.service, service.inputConnectionClient !== self else { return }
        responderDidChange()
    }

    /// Restarts input now: the service asks `inputConfiguration()` for the new connection.
    func restart() {
        restartPending = false
        guard let service = Self.service else { return }
        if service.inputConnectionClient !== self { service.inputConnectionClient = self }
        let responder = UIResponder._firstResponder
        // A responder with its own input view keeps the input method away (hardware keys still type).
        let editing = responder is UIKeyInput && !_InputViews.replacesKeyboard(responder)
        connected = editing ? responder : nil
        lastTextReplacements = (responder as? _TextEditorOwning)?._editor.textReplacements ?? 0
        service.restartInput(editing: editing)
    }

    nonisolated func inputConfiguration() -> TextInputConfiguration? {
        MainActor.assumeIsolated { configuration() }
    }

    func configuration() -> TextInputConfiguration? {
        batchDepth = 0
        keyComposing = ""
        lastReported = nil
        guard let responder = UIResponder._firstResponder, let keyInput = responder as? UIKeyInput else {
            connected = nil
            return nil
        }
        connected = responder
        let traits = _InputTraits(keyInput)
        guard let input = responder as? UITextInput else {
            // Plain UIKeyInput: key events (TYPE_NULL) unless its traits ask for a keyboard, without composing.
            let info = traits.editorInfo(composes: false)
            return TextInputConfiguration(inputType: info.inputType, imeOptions: info.imeOptions)
        }
        // A new connection starts without composing text.
        finishComposing(input)
        input.inputDelegate = watcher
        lastTextReplacements = (responder as? _TextEditorOwning)?._editor.textReplacements ?? 0
        let info = traits.editorInfo(composes: true)
        let units = input._icUnits
        let selection = input._icSelection
        lastReported = Self.selectionState(input)
        // No initial text for secure fields (Android's EditorInfo drops it for passwords too).
        let window = traits.isSecure ? TextInputSnapshot(text: "", selectionStart: 0, selectionEnd: 0, offset: selection.location)
            : Self.snapshot(units, selection: selection, before: 1024, after: 1024)
        let caps = Self.capsMode(units, at: selection.location,
                                 requested: info.inputType & (AndroidInputType.capModeCharacters | AndroidInputType.capModeWords | AndroidInputType.capModeSentences))
        return TextInputConfiguration(inputType: info.inputType, imeOptions: info.imeOptions,
                                      selectionStart: selection.location, selectionEnd: selection.location + selection.length,
                                      capsMode: caps, surroundingText: window.text, surroundingTextOffset: window.offset)
    }

    // MARK: Target

    private enum Target {
        case text(any UITextInput)
        case keys(any UIKeyInput)
    }

    /// The first responder, if the connection serves it.
    private var target: Target? {
        guard let responder = UIResponder._firstResponder, responder === connected else { return nil }
        if let input = responder as? UITextInput { return .text(input) }
        if let input = responder as? UIKeyInput { return .keys(input) }
        return nil
    }

    // MARK: Reporting

    /// The responder's text or selection changed: tell the input method, unless it made the change (its call
    /// reports when it ends).
    func noteChange() {
        guard callDepth == 0, !syncPending, connected != nil else { return }
        syncPending = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated { if _InputConnection.shared.syncPending { _InputConnection.shared.sync() } }
        }
    }

    /// Tells the input method the selection and composing region, if they changed; restarts input when the
    /// whole text was set, as Android's text views do.
    func sync() {
        syncPending = false
        guard batchDepth == 0, callDepth == 0, let service = Self.service, case .text(let input)? = target else { return }
        if let owner = input as? _TextEditorOwning, owner._editor.textReplacements != lastTextReplacements {
            restart()
            return
        }
        let state = Self.selectionState(input)
        guard state != lastReported else { return }
        lastReported = state
        service.updateSelection(state)
    }

    static func selectionState(_ input: any UITextInput) -> TextInputSelection {
        let s = input._icSelection
        let m = input._icMarked
        return TextInputSelection(selectionStart: s.location, selectionEnd: s.location + s.length,
                                  composingStart: m?.location ?? -1, composingEnd: m.map { $0.location + $0.length } ?? -1)
    }

    /// Runs an edit from the input method, then reports the result unless a batch is open.
    private func edit(_ body: (Target) -> Bool) -> Bool {
        guard let target else { return false }
        callDepth += 1
        let result = body(target)
        callDepth -= 1
        if callDepth == 0, batchDepth == 0 { sync() }
        return result
    }

    // MARK: Composing

    nonisolated func commitText(_ text: String, newCursorPosition: Int) -> Bool {
        MainActor.assumeIsolated { commit(text, cursor: newCursorPosition) }
    }

    func commit(_ text: String, cursor: Int) -> Bool {
        edit { target in
            switch target {
            case .keys(let input):
                removeKeyComposing(input)
                if !text.isEmpty { input.insertText(text) }
            case .text(let input):
                if text == "\n" || text == "\r" {
                    // Return: commit what's composing, then send Return (a text field's should-return).
                    finishComposing(input)
                    input.insertText("\n")
                    return true
                }
                let start = (input._icMarked ?? input._icSelection).location
                if text.isEmpty {
                    let range = input._icMarked ?? input._icSelection
                    if range.length > 0, let r = input._icRange(range) { input.replace(r, withText: "") }
                    if input.markedTextRange != nil { input.unmarkText() }
                } else {
                    input.insertText(text)
                }
                // A delegate that refused the change leaves the text marked: it's no longer composing.
                finishComposing(input)
                place(input, start: start, length: text.utf16.count, cursor: cursor)
            }
            return true
        }
    }

    nonisolated func setComposingText(_ text: String, newCursorPosition: Int) -> Bool {
        MainActor.assumeIsolated { compose(text, cursor: newCursorPosition) }
    }

    func compose(_ text: String, cursor: Int) -> Bool {
        edit { target in
            switch target {
            case .keys(let input):
                removeKeyComposing(input)
                if !text.isEmpty { input.insertText(text) }
                keyComposing = text
            case .text(let input):
                let start = (input._icMarked ?? input._icSelection).location
                let length = text.utf16.count
                input.setMarkedText(text, selectedRange: NSRange(location: length, length: 0))
                if text.isEmpty, input.markedTextRange != nil { input.unmarkText() }
                place(input, start: start, length: length, cursor: cursor)
            }
            return true
        }
    }

    nonisolated func setComposingRegion(start: Int, end: Int) -> Bool {
        MainActor.assumeIsolated { composeRegion(start: start, end: end) }
    }

    func composeRegion(start: Int, end: Int) -> Bool {
        edit { target in
            guard case .text(let input) = target else { return false }
            let (a, b) = Self.codePointRange(input._icUnits, start, end)
            guard b > a else {
                finishComposing(input)
                return true
            }
            let region = NSRange(location: a, length: b - a)
            if let owner = input as? _TextEditorOwning {
                setMarked(region, of: owner._editor)
            } else {
                // Re-enter the text as marked text, keeping the selection where it was.
                let selection = input._icSelection
                guard let r = input._icRange(region), let existing = input.text(in: r) else { return false }
                if input.markedTextRange != nil { input.unmarkText() }
                input._icSelect(region)
                let caret = max(0, min(selection.location - a, region.length))
                input.setMarkedText(existing, selectedRange: NSRange(location: caret, length: 0))
                input._icSelect(selection)
            }
            return true
        }
    }

    nonisolated func finishComposingText() -> Bool {
        MainActor.assumeIsolated { finishComposing() }
    }

    func finishComposing() -> Bool {
        edit { target in
            switch target {
            case .keys: keyComposing = ""
            case .text(let input): finishComposing(input)
            }
            return true
        }
    }

    /// Marks existing text as composing, or no longer. The caret stays, so the typing attributes do too.
    private func setMarked(_ range: NSRange?, of editor: _TextEditor) {
        editor.markedRange = range
        let host = editor.host as? any _FormattableText, typing = host?._typingOverride
        editor.host?._editorSelectionDidChange()
        host?._typingOverride = typing
    }

    /// Ends composing, keeping the text and the selection (`unmarkText()` may move the caret to the end).
    private func finishComposing(_ input: any UITextInput) {
        guard input.markedTextRange != nil else { return }
        if let owner = input as? _TextEditorOwning {
            setMarked(nil, of: owner._editor)
            return
        }
        let selection = input._icSelection
        input.unmarkText()
        if input._icSelection != selection { input._icSelect(selection) }
    }

    private func removeKeyComposing(_ input: any UIKeyInput) {
        for _ in keyComposing { input.deleteBackward() }
        keyComposing = ""
    }

    /// Puts the caret where `newCursorPosition` says, relative to text just put at `start`: > 0 counts from
    /// its end (1 is just after it, the default), <= 0 from its start.
    private func place(_ input: any UITextInput, start: Int, length: Int, cursor: Int) {
        guard cursor != 1 else { return }
        let target = cursor > 0 ? start + length + cursor - 1 : start + cursor
        input._icSelect(NSRange(location: max(0, min(target, input._icLength)), length: 0))
    }

    // MARK: Deleting and replacing

    nonisolated func deleteSurroundingText(before: Int, after: Int, inCodePoints: Bool) -> Bool {
        MainActor.assumeIsolated { deleteSurrounding(before: before, after: after, inCodePoints: inCodePoints) }
    }

    func deleteSurrounding(before: Int, after: Int, inCodePoints: Bool) -> Bool {
        guard before >= 0, after >= 0 else { return false }
        return edit { target in
            switch target {
            case .keys(let input):
                keyComposing = ""
                // Input methods send huge counts to mean "everything": stop when the text runs out.
                var n = before
                while n > 0, input.hasText {
                    input.deleteBackward()
                    n -= 1
                }
            case .text(let input):
                let units = input._icUnits
                let selection = input._icSelection
                let (lower, upper) = Self.surroundingRanges(units, selection: selection, before: before, after: after, inCodePoints: inCodePoints)
                let marked = input._icMarked
                var deleted: [NSRange] = []
                // After the selection first, so the offsets before it stay put.
                for range in [upper, lower] where range.length > 0 {
                    let length = input._icLength
                    guard let r = input._icRange(range) else { continue }
                    input.replace(r, withText: "")
                    if input._icLength == length - range.length { deleted.append(range) }
                }
                guard !deleted.isEmpty else { return true }
                // Deleting doesn't move the selection, and keeps what's left of the composing text.
                func moved(_ offset: Int) -> Int {
                    deleted.reduce(offset) { x, d in x <= d.location ? x : x - min(d.length, x - d.location) }
                }
                if let owner = input as? _TextEditorOwning, let marked {
                    let start = moved(marked.location), end = moved(marked.location + marked.length)
                    owner._editor.markedRange = end > start ? NSRange(location: start, length: end - start) : nil
                }
                let start = moved(selection.location)
                input._icSelect(NSRange(location: start, length: moved(selection.location + selection.length) - start))
            }
            return true
        }
    }

    /// The ranges before and after the selection that `deleteSurroundingText` removes, widened so they don't
    /// split a surrogate pair.
    static func surroundingRanges(_ units: [UInt16], selection: NSRange, before: Int, after: Int,
                                  inCodePoints: Bool) -> (before: NSRange, after: NSRange) {
        let a = max(0, min(selection.location, units.count)), b = max(a, min(selection.location + selection.length, units.count))
        var start = a, end = b
        if inCodePoints {
            var n = before
            while n > 0, start > 0 {
                start -= start >= 2 && isLow(units[start - 1]) && isHigh(units[start - 2]) ? 2 : 1
                n -= 1
            }
            n = after
            while n > 0, end < units.count {
                end += end + 1 < units.count && isHigh(units[end]) && isLow(units[end + 1]) ? 2 : 1
                n -= 1
            }
        } else {
            start = max(0, a - before)
            end = min(units.count, b + after)
            if start > 0, start < a, isLow(units[start]), isHigh(units[start - 1]) { start -= 1 }
            if end < units.count, end > b, isLow(units[end]), isHigh(units[end - 1]) { end += 1 }
        }
        return (NSRange(location: start, length: a - start), NSRange(location: b, length: end - b))
    }

    nonisolated func replaceText(start: Int, end: Int, with text: String, newCursorPosition: Int) -> Bool {
        MainActor.assumeIsolated { replace(start: start, end: end, with: text, cursor: newCursorPosition) }
    }

    func replace(start: Int, end: Int, with text: String, cursor: Int) -> Bool {
        edit { target in
            guard case .text(let input) = target else { return false }
            finishComposing(input)
            let (a, b) = Self.codePointRange(input._icUnits, start, end)
            guard let r = input._icRange(NSRange(location: a, length: b - a)) else { return false }
            input.replace(r, withText: text)
            place(input, start: a, length: text.utf16.count, cursor: cursor)
            return true
        }
    }

    // MARK: Reading

    nonisolated func textBeforeCursor(_ length: Int) -> String? {
        MainActor.assumeIsolated { text(before: length) }
    }

    func text(before length: Int) -> String? {
        switch target {
        case .text(let input)?:
            let units = input._icUnits
            let s = input._icSelection.location
            return Self.string(units, from: max(0, s - max(0, length)), to: s)
        case .keys?: return ""
        case nil: return nil
        }
    }

    nonisolated func textAfterCursor(_ length: Int) -> String? {
        MainActor.assumeIsolated { text(after: length) }
    }

    func text(after length: Int) -> String? {
        switch target {
        case .text(let input)?:
            let units = input._icUnits
            let selection = input._icSelection
            let e = min(units.count, selection.location + selection.length)
            return Self.string(units, from: e, to: min(units.count, e + max(0, length)))
        case .keys?: return ""
        case nil: return nil
        }
    }

    nonisolated func selectedText() -> String? {
        MainActor.assumeIsolated {
            guard case .text(let input)? = target, !Self.isSecure(input) else { return nil }
            let selection = input._icSelection
            guard selection.length > 0, let r = input._icRange(selection) else { return nil }
            return input.text(in: r)
        }
    }

    nonisolated func surroundingText(before: Int, after: Int) -> TextInputSnapshot? {
        MainActor.assumeIsolated {
            guard case .text(let input)? = target else { return nil }
            return Self.snapshot(input._icUnits, selection: input._icSelection, before: before, after: after)
        }
    }

    nonisolated func extractedText() -> TextInputSnapshot? {
        MainActor.assumeIsolated {
            guard case .text(let input)? = target, !Self.isSecure(input) else { return nil }
            let selection = input._icSelection
            let multiline = (input as? _TextEditorOwning)?._editor.host?._editorIsMultiline ?? false
            return TextInputSnapshot(text: String(decoding: input._icUnits, as: UTF16.self), selectionStart: selection.location,
                                     selectionEnd: selection.location + selection.length, isSingleLine: !multiline)
        }
    }

    nonisolated func cursorCapsMode(_ requested: Int32) -> Int32 {
        MainActor.assumeIsolated {
            guard case .text(let input)? = target else { return 0 }
            return Self.capsMode(input._icUnits, at: input._icSelection.location, requested: requested)
        }
    }

    /// Secure text isn't handed out whole: no extracted or selected text (the input method still reads the
    /// few characters around the caret that deleting and capitalising need, as with Android's password fields).
    static func isSecure(_ input: any UITextInput) -> Bool {
        _OptionalRequirement.probe { input.isSecureTextEntry } ?? false
    }

    /// The text around a selection, cut so it doesn't split a surrogate pair.
    static func snapshot(_ units: [UInt16], selection: NSRange, before: Int, after: Int) -> TextInputSnapshot {
        let a = max(0, min(selection.location, units.count)), b = max(a, min(selection.location + selection.length, units.count))
        var start = max(0, a - max(0, before)), end = min(units.count, b + max(0, after))
        if start > 0, start < a, isLow(units[start]), isHigh(units[start - 1]) { start += 1 }
        if end < units.count, end > b, isLow(units[end]), isHigh(units[end - 1]) { end -= 1 }
        return TextInputSnapshot(text: String(decoding: units[start..<end], as: UTF16.self), selectionStart: a - start,
                                 selectionEnd: b - start, offset: start)
    }

    /// `units[from..<to]`, less a surrogate pair's half at either end.
    static func string(_ units: [UInt16], from: Int, to: Int) -> String {
        var from = max(0, min(from, units.count)), to = max(from, min(to, units.count))
        if from < to, from > 0, isLow(units[from]), isHigh(units[from - 1]) { from += 1 }
        if to > from, to < units.count, isLow(units[to]), isHigh(units[to - 1]) { to -= 1 }
        return String(decoding: units[from..<max(from, to)], as: UTF16.self)
    }

    static func isHigh(_ unit: UInt16) -> Bool { unit & 0xFC00 == 0xD800 }
    static func isLow(_ unit: UInt16) -> Bool { unit & 0xFC00 == 0xDC00 }

    /// The range between two offsets the input method sent, in either order, clamped to the text and widened
    /// so it doesn't split a surrogate pair (an edit that splits one loses the whole character). An empty
    /// range inside a pair moves to the pair's start.
    static func codePointRange(_ units: [UInt16], _ start: Int, _ end: Int) -> (Int, Int) {
        func splits(_ i: Int) -> Bool { i > 0 && i < units.count && isLow(units[i]) && isHigh(units[i - 1]) }
        var a = max(0, min(min(start, end), units.count)), b = max(0, min(max(start, end), units.count))
        let isEmpty = a == b
        if splits(a) { a -= 1 }
        if isEmpty { b = a } else if splits(b) { b += 1 }
        return (a, b)
    }

    /// Android's `TextUtils.getCapsMode`: which of the requested `CAP_MODE_*` apply at `offset`.
    static func capsMode(_ units: [UInt16], at offset: Int, requested: Int32) -> Int32 {
        let characters = AndroidInputType.capModeCharacters, words = AndroidInputType.capModeWords
        let sentences = AndroidInputType.capModeSentences
        var mode = requested & characters
        guard requested & (words | sentences) != 0 else { return mode }
        func category(_ u: UInt16) -> Unicode.GeneralCategory? { Unicode.Scalar(u)?.properties.generalCategory }
        func isQuote(_ u: UInt16) -> Bool { u == 0x22 || u == 0x27 }
        // Back over opening punctuation, then spaces.
        var i = max(0, min(offset, units.count))
        while i > 0, isQuote(units[i - 1]) || category(units[i - 1]) == .openPunctuation { i -= 1 }
        var j = i
        while j > 0, units[j - 1] == 0x20 || units[j - 1] == 0x09 { j -= 1 }
        // The start of a paragraph.
        if j == 0 || units[j - 1] == 0x0A { return (mode | words | sentences) & requested }
        if requested & sentences == 0 {
            if i != j { mode |= words }
            return mode
        }
        // A sentence needs a space before it.
        guard i != j else { return mode }
        mode |= requested & words
        while j > 0, isQuote(units[j - 1]) || category(units[j - 1]) == .closePunctuation { j -= 1 }
        guard j > 0 else { return mode }
        let c = units[j - 1]
        guard c == 0x2E || c == 0x3F || c == 0x21 else { return mode } // . ? !
        if c == 0x2E {
            // "e.g." is an abbreviation, not the end of a sentence.
            var k = j - 2
            while k >= 0 {
                if units[k] == 0x2E { return mode }
                guard let scalar = Unicode.Scalar(units[k]), scalar.properties.isAlphabetic else { break }
                k -= 1
            }
        }
        return mode | sentences
    }

    // MARK: Selection, batches and actions

    nonisolated func setSelection(start: Int, end: Int) -> Bool {
        MainActor.assumeIsolated { select(start: start, end: end) }
    }

    func select(start: Int, end: Int) -> Bool {
        edit { target in
            guard case .text(let input) = target else { return false }
            let units = input._icUnits
            // Out of range: ignored, as Android's editors do.
            guard start >= 0, end >= 0, start <= units.count, end <= units.count else { return true }
            let (a, b) = Self.codePointRange(units, start, end)
            input._icSelect(NSRange(location: a, length: b - a))
            return true
        }
    }

    nonisolated func beginBatchEdit() -> Bool {
        MainActor.assumeIsolated {
            guard target != nil else { return false }
            batchDepth += 1
            return true
        }
    }

    nonisolated func endBatchEdit() -> Bool {
        MainActor.assumeIsolated {
            guard batchDepth > 0 else { return false }
            batchDepth -= 1
            if batchDepth == 0 { sync() }
            return batchDepth > 0
        }
    }

    /// The action key is Return, as on iOS: a text field asks `textFieldShouldReturn(_:)` and sends
    /// `.editingDidEndOnExit` and `.primaryActionTriggered`; a text view inserts a newline.
    nonisolated func performEditorAction(_ action: Int32) -> Bool {
        MainActor.assumeIsolated { commit("\n", cursor: 1) }
    }

    nonisolated func performContextMenuAction(_ id: Int32) -> Bool {
        MainActor.assumeIsolated { contextMenuAction(id) }
    }

    func contextMenuAction(_ id: Int32) -> Bool {
        edit { target in
            guard case .text(let input) = target else { return false }
            finishComposing(input)
            switch input {
            case let field as UITextField:
                switch id {
                case AndroidInputType.menuSelectAll: field.selectAll(nil)
                case AndroidInputType.menuCut: field.cut(nil)
                case AndroidInputType.menuCopy: field.copy(nil)
                case AndroidInputType.menuPaste, AndroidInputType.menuPasteAsPlainText: field.paste(nil)
                default: return false
                }
            case let view as UITextView:
                switch id {
                case AndroidInputType.menuSelectAll: view.selectAll(nil)
                case AndroidInputType.menuCut: view.cut(nil)
                case AndroidInputType.menuCopy: view.copy(nil)
                case AndroidInputType.menuPaste, AndroidInputType.menuPasteAsPlainText: view.paste(nil)
                default: return false
                }
            default:
                let selection = input._icSelection
                let secure = Self.isSecure(input)
                switch id {
                case AndroidInputType.menuSelectAll:
                    input._icSelect(NSRange(location: 0, length: input._icLength))
                case AndroidInputType.menuCut, AndroidInputType.menuCopy:
                    guard selection.length > 0, !secure, let r = input._icRange(selection), let text = input.text(in: r) else { return true }
                    UIPasteboard.general.string = text
                    if id == AndroidInputType.menuCut { input.replace(r, withText: "") }
                case AndroidInputType.menuPaste, AndroidInputType.menuPasteAsPlainText:
                    guard let text = UIPasteboard.general.string, !text.isEmpty else { return true }
                    input.insertText(text)
                default:
                    return false
                }
            }
            return true
        }
    }

    /// A key the input method sent: typed like a soft keyboard key (Delete, Return, arrows, characters).
    nonisolated func sendKey(_ key: PlatformKey) -> Bool {
        MainActor.assumeIsolated {
            let session = _TextInputSession.shared
            guard key.isDown else { return session.keyInput != nil }
            return edit { target in
                // A key ends composing first (the caret is after the composing text), so Enter or a digit
                // doesn't replace it, and Delete removes one character rather than the whole composition.
                switch target {
                case .text(let input): finishComposing(input)
                case .keys: keyComposing = ""
                }
                return session.insert(key)
            }
        }
    }
}

/// Hears about changes to the text responder that the input method didn't make (typing on a hardware
/// keyboard, taps that move the caret, code that sets the text), as iOS's keyboard does.
@MainActor final class _InputConnectionWatcher: NSObject, UITextInputDelegate {
    private unowned let connection: _InputConnection

    init(_ connection: _InputConnection) {
        self.connection = connection
        super.init()
    }

    func selectionWillChange(_ textInput: (any UITextInput)?) {}
    func selectionDidChange(_ textInput: (any UITextInput)?) {
        connection.noteChange()
        _TextInteractions.inputDidChange(textInput)
    }
    func textWillChange(_ textInput: (any UITextInput)?) {}
    func textDidChange(_ textInput: (any UITextInput)?) {
        connection.noteChange()
        _TextInteractions.inputDidChange(textInput)
    }
    func conversationContext(_ context: UIConversationContext?, didChange textInput: (any UITextInput)?) {}
}

// MARK: - Traits

/// The traits that pick the input method's keyboard, read from a responder (the optional ones it doesn't
/// implement take iOS's defaults).
struct _InputTraits: Equatable {
    var keyboardType: UIKeyboardType = .default
    var returnKeyType: UIReturnKeyType = .default
    var autocapitalization: UITextAutocapitalizationType = .sentences
    var autocorrection: UITextAutocorrectionType = .default
    var isSecure = false
    var contentType: UITextContentType?
    var isMultiline = false

    init(keyboardType: UIKeyboardType = .default, returnKeyType: UIReturnKeyType = .default,
         autocapitalization: UITextAutocapitalizationType = .sentences, autocorrection: UITextAutocorrectionType = .default,
         isSecure: Bool = false, contentType: UITextContentType? = nil, isMultiline: Bool = false) {
        self.keyboardType = keyboardType
        self.returnKeyType = returnKeyType
        self.autocapitalization = autocapitalization
        self.autocorrection = autocorrection
        self.isSecure = isSecure
        self.contentType = contentType
        self.isMultiline = isMultiline
    }

    @MainActor init(_ input: any UIKeyInput) {
        keyboardType = _OptionalRequirement.probe { input.keyboardType } ?? .default
        returnKeyType = _OptionalRequirement.probe { input.returnKeyType } ?? .default
        autocapitalization = _OptionalRequirement.probe { input.autocapitalizationType } ?? .sentences
        autocorrection = _OptionalRequirement.probe { input.autocorrectionType } ?? .default
        isSecure = _OptionalRequirement.probe { input.isSecureTextEntry } ?? false
        contentType = input.textContentType
        isMultiline = (input as? _TextEditorOwning)?._editor.host?._editorIsMultiline ?? false
    }

    /// Android's `EditorInfo.inputType` and `imeOptions` for these traits. `composes` is false for a responder
    /// that only adopts UIKeyInput: it gets key events (TYPE_NULL) with the default keyboard, and no
    /// suggestions otherwise.
    func editorInfo(composes: Bool) -> (inputType: Int32, imeOptions: Int32) {
        typealias A = AndroidInputType
        var options = A.flagNoExtractUI | A.flagNoFullscreen
        var keyboard = keyboardType
        if !composes, keyboard == .default, !isSecure { return (A.null, options | A.actionNone) }
        var cls = A.classText, variation: Int32 = 0, flags: Int32 = 0
        switch keyboard {
        case .asciiCapable: options |= A.flagForceASCII
        case .URL, .webSearch: variation = A.textVariationURI
        case .numberPad: cls = A.classNumber
        case .asciiCapableNumberPad: cls = A.classNumber; options |= A.flagForceASCII
        case .decimalPad: cls = A.classNumber; flags = A.numberFlagDecimal
        case .phonePad: cls = A.classPhone
        case .namePhonePad: variation = A.textVariationPersonName
        case .emailAddress: variation = A.textVariationEmailAddress
        case .twitter: variation = A.textVariationShortMessage
        default: keyboard = .default
        }
        // With the default keyboard, the content type can pick a better one.
        if keyboard == .default, let type = contentType {
            switch type {
            case .emailAddress: variation = A.textVariationEmailAddress
            case .URL: variation = A.textVariationURI
            case .telephoneNumber: cls = A.classPhone
            case .oneTimeCode, .creditCardNumber, .creditCardSecurityCode: cls = A.classNumber
            case .password, .newPassword: if !isSecure { variation = A.textVariationVisiblePassword }
            case .name, .givenName, .middleName, .familyName, .nickname, .namePrefix, .nameSuffix, .creditCardName:
                variation = A.textVariationPersonName
            case .fullStreetAddress, .streetAddressLine1, .streetAddressLine2, .addressCity, .addressState,
                 .addressCityAndState, .sublocality, .postalCode, .countryName:
                variation = A.textVariationPostalAddress
            default: break
            }
        }
        if isSecure {
            switch cls {
            case A.classText: variation = A.textVariationPassword
            default: cls = A.classNumber; variation = A.numberVariationPassword; flags = 0
            }
        }
        if cls == A.classText {
            let plain = variation != A.textVariationPassword && variation != A.textVariationVisiblePassword
            if plain, variation != A.textVariationEmailAddress, variation != A.textVariationURI {
                switch autocapitalization {
                case .words: flags |= A.textFlagCapWords
                case .sentences: flags |= A.textFlagCapSentences
                case .allCharacters: flags |= A.textFlagCapCharacters
                default: break
                }
            }
            if !plain || !composes || autocorrection == .no {
                flags |= A.textFlagNoSuggestions
            } else {
                flags |= A.textFlagAutoCorrect
            }
            if isMultiline { flags |= A.textFlagMultiLine }
        }
        // The action key. A text view's Return types a newline: with the default return key the input
        // method shows Enter; with another it shows that action, which UIKit turns into a newline too.
        let action: Int32
        switch returnKeyType {
        case .go, .join, .route, .emergencyCall: action = A.actionGo
        case .google, .yahoo, .search: action = A.actionSearch
        case .send: action = A.actionSend
        case .next, .continue: action = A.actionNext
        case .done: action = A.actionDone
        default: action = isMultiline ? A.actionUnspecified : A.actionNone
        }
        options |= action
        if isMultiline, returnKeyType == .default { options |= A.flagNoEnterAction }
        return (cls | variation | flags, options)
    }
}

// MARK: - UITextInput in UTF-16 offsets

extension UITextInput {
    var _icLength: Int { offset(from: beginningOfDocument, to: endOfDocument) }

    func _icRange(_ range: NSRange) -> UITextRange? {
        guard let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length) else { return nil }
        return textRange(from: start, to: end)
    }

    func _icNSRange(_ range: UITextRange) -> NSRange {
        NSRange(location: offset(from: beginningOfDocument, to: range.start), length: max(0, offset(from: range.start, to: range.end)))
    }

    var _icSelection: NSRange { selectedTextRange.map { _icNSRange($0) } ?? NSRange(location: _icLength, length: 0) }

    /// The marked text's range; nil without marked text.
    var _icMarked: NSRange? {
        guard let range = markedTextRange.map({ _icNSRange($0) }), range.length > 0 else { return nil }
        return range
    }

    /// The whole text, in UTF-16 code units.
    var _icUnits: [UInt16] {
        guard let all = _icRange(NSRange(location: 0, length: _icLength)), let text = text(in: all) else { return [] }
        return Array(text.utf16)
    }

    func _icSelect(_ range: NSRange) {
        guard range != _icSelection, let r = _icRange(range) else { return }
        selectedTextRange = r
    }
}
