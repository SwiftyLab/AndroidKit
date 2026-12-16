import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform

// Formatting a text view's or text field's selection: the standard formatting actions (toggleBoldface and the
// rest), updateTextAttributes and the formatting panel's changes, each registered with the undo manager as one
// step. A step holds the attributed text it changed (so mixed runs and attachments come back exactly), the
// selection and the typing attributes, before and after. With nothing selected, character formatting changes
// only the typing attributes: there's no text to undo, so nothing registers, but the next typing undoes on its own.

/// A text input whose text the formatting actions and panel can change.
@MainActor protocol _FormattableText: _TextEditorHost {
    var _editor: _TextEditor { get }
    /// The typing attributes that were set, rather than taken from the text at the caret.
    var _typingOverride: [NSAttributedString.Key: Any]? { get set }
    /// The font of text without one.
    var _formattingFont: UIFont { get }
    /// Whether the user may format the text now.
    var _canFormatText: Bool { get }
    /// The typing attributes changed, and the text didn't.
    func _typingAttributesDidChange()
}

extension UIFont {
    func _with(_ trait: UIFontDescriptor.SymbolicTraits, _ on: Bool) -> UIFont {
        var traits = fontDescriptor.symbolicTraits
        if on { traits.insert(trait) } else { traits.remove(trait) }
        return UIFont(descriptor: fontDescriptor.withSymbolicTraits(traits) ?? fontDescriptor, size: pointSize)
    }
}

// MARK: - Undo

/// What a formatting step changed, on one side of it.
private struct _FormattedState {
    var contents: NSAttributedString
    var selection: NSRange
    var typing: [NSAttributedString.Key: Any]?
}

/// One undoable formatting step over the text at `location`.
private final class _FormattingStep: @unchecked Sendable {
    let location: Int
    /// How the text was, which undoing brings back, and how it is now.
    let before: _FormattedState, after: _FormattedState
    init(location: Int, before: _FormattedState, after: _FormattedState) {
        (self.location, self.before, self.after) = (location, before, after)
    }
}

extension _TextEditor {
    /// The attributes text typed next to a character gets: its own, but not its attachment.
    func typingAttributes(at index: Int) -> [NSAttributedString.Key: Any] {
        var attributes = storage.attributes(at: index, effectiveRange: nil)
        attributes[.attachment] = nil
        return attributes
    }

    /// Makes a formatting change (to the storage, selection and typing attributes) inside `range`, which becomes
    /// one step of the undo manager called `name`, and tells the host.
    func format(_ range: NSRange, name: String, _ change: () -> Void) {
        // Typing before and after the change undoes separately from it, in order.
        endEditRun()
        guard let host = host as? any _FormattableText else { return }
        let manager = recordingUndoManager
        let before = manager == nil ? nil : _FormattedState(contents: storage.attributedSubstring(from: range), selection: selection, typing: host._typingOverride)
        let tail = length - NSMaxRange(range)
        mutate(change)
        if let manager, let before {
            let changed = NSRange(location: range.location, length: length - tail - range.location)
            let after = _FormattedState(contents: storage.attributedSubstring(from: changed), selection: selection, typing: host._typingOverride)
            if !after.contents.isEqual(to: before.contents) {
                register(_FormattingStep(location: range.location, before: before, after: after), with: manager)
                manager.setActionName(name)
            }
        }
        host._editorTextDidChange()
        updateCaret()
    }

    private func register(_ step: _FormattingStep, with manager: UndoManager) {
        manager.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated { editor.revert(step) }
        }
    }

    /// Puts back the text, selection and typing attributes from before a step, and registers the opposite.
    private func revert(_ step: _FormattingStep) {
        endEditRun()
        let range = NSRange(location: step.location, length: step.after.contents.length)
        guard NSMaxRange(range) <= length, let host = host as? any _FormattableText else { return }
        let contents = storage.attributedSubstring(from: range)
        if let manager = recordingUndoManager {
            var now = step.after
            now.contents = contents
            register(_FormattingStep(location: step.location, before: now, after: step.before), with: manager)
        }
        let old = step.before.contents
        if contents.string == old.string {
            // Only attributes changed: the input method's copy of the text still holds.
            mutate {
                storage.beginEditing()
                old.enumerateAttributes(in: NSRange(location: 0, length: old.length), options: []) { attributes, run, _ in
                    storage.setAttributes(attributes, range: NSRange(location: range.location + run.location, length: run.length))
                }
                storage.endEditing()
            }
        } else {
            inputDelegate?.textWillChange(nil)
            noteWholeTextReplaced()
            markedRange = nil
            mutate { storage.replaceCharacters(in: range, with: old) }
            inputDelegate?.textDidChange(nil)
        }
        anchor = nil
        let moved = selection != step.before.selection
        setSelection(step.before.selection, notify: false)
        host._editorTextDidChange()
        if moved { host._editorSelectionDidChange() }
        host._typingOverride = step.before.typing
        adjustRestoredFonts()
        updateCaret()
    }
}

// MARK: - Changing the selection's formatting

extension _TextFormatting {
    /// What the undo manager calls a change ("Undo Bold").
    static func undoName(_ change: UITextFormattingViewController.ChangeValue) -> String {
        switch change {
        case .bold: "Bold"
        case .italic: "Italic"
        case .underline: "Underline"
        case .strikethrough: "Strikethrough"
        case .font: "Font"
        case .fontSize, .increaseFontSize, .decreaseFontSize: "Font Size"
        case .textColor: "Text Color"
        case .highlight: "Highlight"
        case .formattingStyle: "Style"
        case .textAlignment(let alignment):
            switch alignment {
            case .left: "Align Left"
            case .center: "Center"
            case .right: "Align Right"
            case .justified: "Justify"
            default: "Alignment"
            }
        case .lineHeightPointSize: "Line Height"
        case .textList: "List"
        case .increaseIndentation: "Increase Indentation"
        case .decreaseIndentation: "Decrease Indentation"
        case .undefined: ""
        }
    }

    /// Changes the selected characters' attributes, or the typing attributes when nothing is selected.
    static func changeCharacters(of host: any _FormattableText, name: String, _ transform: (inout [NSAttributedString.Key: Any]) -> Void) {
        let editor = host._editor, storage = editor.storage, selection = editor.selection
        guard selection.length > 0 else {
            var attributes = host._editorTypingAttributes
            transform(&attributes)
            host._typingOverride = attributes
            // What's typed next looks different, so it undoes apart from what was typed before.
            editor.endEditRun()
            host._typingAttributesDidChange()
            return
        }
        editor.format(selection, name: name) {
            var runs: [(NSRange, [NSAttributedString.Key: Any])] = []
            storage.enumerateAttributes(in: selection, options: []) { attributes, range, _ in
                var changed = attributes
                transform(&changed)
                runs.append((range, changed))
            }
            storage.beginEditing()
            for (range, attributes) in runs { storage.setAttributes(attributes, range: range) }
            storage.endEditing()
        }
    }

    /// Changes the styles of the paragraphs the selection touches, and the typing attributes'.
    static func changeParagraphStyles(of host: any _FormattableText, name: String, _ transform: (NSMutableParagraphStyle) -> Void) {
        let editor = host._editor, storage = editor.storage
        func changed(_ old: NSParagraphStyle?) -> NSParagraphStyle {
            let style = NSMutableParagraphStyle()
            if let old { style._values = old._values }
            transform(style)
            return style
        }
        func changeTyping() {
            var attributes = host._editorTypingAttributes
            attributes[.paragraphStyle] = changed(attributes[.paragraphStyle] as? NSParagraphStyle)
            host._typingOverride = attributes
        }
        let ranges = paragraphs(in: storage.string as NSString, range: editor.selection).filter { $0.length > 0 }
        guard let first = ranges.first, let last = ranges.last else {
            // An empty last paragraph: its style is the one typing gets.
            changeTyping()
            editor.endEditRun()
            host._typingAttributesDidChange()
            return
        }
        let range = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        editor.format(range, name: name) {
            let typing = host._editorTypingAttributes
            var runs: [(NSRange, NSParagraphStyle?)] = []
            // One paragraph at a time, as each has a style of its own.
            for p in ranges {
                storage.enumerateAttribute(.paragraphStyle, in: p, options: []) { value, run, _ in runs.append((run, value as? NSParagraphStyle)) }
            }
            storage.beginEditing()
            for (run, old) in runs { storage.addAttribute(.paragraphStyle, value: changed(old), range: run) }
            storage.endEditing()
            host._typingOverride = typing
            changeTyping()
        }
    }

    /// Edits the start of each paragraph the selection touches (list markers and tabs), keeping the selection on
    /// the same text.
    static func changeParagraphStarts(of host: any _FormattableText, name: String, _ edit: (String, Int) -> (remove: Int, insert: String)) {
        let editor = host._editor, storage = editor.storage, selection = editor.selection
        let ranges = paragraphs(in: storage.string as NSString, range: selection)
        guard let first = ranges.first, let last = ranges.last else { return }
        // The input method holds a copy of the text: tell it the text changed, as typing does.
        editor.inputDelegate?.textWillChange(nil)
        defer { editor.inputDelegate?.textDidChange(nil) }
        editor.format(NSRange(location: first.location, length: NSMaxRange(last) - first.location), name: name) {
            var newSelection = selection
            var delta = 0
            editor.markedRange = nil
            for (i, p) in ranges.enumerated() {
                let location = p.location + delta
                let current = (storage.string as NSString).substring(with: NSRange(location: location, length: p.length))
                let (remove, insert) = edit(current, i + 1)
                let attributes = storage.length > 0 ? storage.attributes(at: min(location, storage.length - 1), effectiveRange: nil) : host._editorTypingAttributes
                storage.replaceCharacters(in: NSRange(location: location, length: remove), with: NSAttributedString(string: insert, attributes: attributes))
                let change = (insert as NSString).length - remove
                if location < newSelection.location || (location == newSelection.location && newSelection.length == 0) {
                    newSelection.location = max(location, newSelection.location + change)
                } else if location < newSelection.location + newSelection.length {
                    newSelection.length = max(0, newSelection.length + change)
                }
                delta += change
            }
            let start = min(newSelection.location, storage.length)
            editor.setSelection(NSRange(location: start, length: min(newSelection.length, storage.length - start)), notify: false)
        }
    }

    // MARK: The standard formatting actions

    static func applyIfAllowed(_ change: UITextFormattingViewController.ChangeValue, to host: any _FormattableText) {
        if host._canFormatText { apply(change, to: host, styles: []) }
    }

    /// The attributes of each selected run, or the typing attributes when nothing is selected.
    private static func selectedAttributes(of host: any _FormattableText) -> [[NSAttributedString.Key: Any]] {
        let selection = host._editor.selection
        guard selection.length > 0 else { return [host._editorTypingAttributes] }
        var runs: [[NSAttributedString.Key: Any]] = []
        host._editor.storage.enumerateAttributes(in: selection, options: []) { attributes, _, _ in runs.append(attributes) }
        return runs
    }

    /// Takes a trait off when all the selected text has it, else gives it to all of it.
    static func toggleTrait(_ trait: UIFontDescriptor.SymbolicTraits, of host: any _FormattableText) {
        let on = !selectedAttributes(of: host).allSatisfy {
            ($0[.font] as? UIFont ?? host._formattingFont).fontDescriptor.symbolicTraits.contains(trait)
        }
        applyIfAllowed(trait == .traitBold ? .bold(on) : .italic(on), to: host)
    }

    static func toggleUnderline(of host: any _FormattableText) {
        applyIfAllowed(.underline(!selectedAttributes(of: host).allSatisfy {
            ($0[.underlineStyle] as? Int ?? ($0[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0
        }), to: host)
    }

    static func updateAttributes(of host: any _FormattableText, _ convert: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
        guard host._canFormatText else { return }
        changeCharacters(of: host, name: "Change Attributes") { $0 = convert($0) }
    }

    private static let characterActions: Set<Selector> = ["toggleBoldface:", "toggleItalics:", "toggleUnderline:", "increaseSize:", "decreaseSize:"]
    private static let alignmentActions: Set<Selector> = ["alignLeft:", "alignCenter:", "alignRight:", "alignJustified:"]

    /// Whether a text input can perform a formatting action now; nil for other actions.
    static func canPerform(_ action: Selector, on host: any _FormattableText) -> Bool? {
        if characterActions.contains(action) { return host._canFormatText }
        // A text field has one alignment, its `textAlignment`.
        if alignmentActions.contains(action) { return host._canFormatText && host._editorIsMultiline }
        return nil
    }

    /// Calls the responder's method for a formatting action; false for any other selector.
    static func perform(_ action: Selector, on responder: UIResponder, sender: Any?) -> Bool {
        switch action {
        case "toggleBoldface:": responder.toggleBoldface(sender)
        case "toggleItalics:": responder.toggleItalics(sender)
        case "toggleUnderline:": responder.toggleUnderline(sender)
        case "increaseSize:": responder.increaseSize(sender)
        case "decreaseSize:": responder.decreaseSize(sender)
        case "alignLeft:": responder.alignLeft(sender)
        case "alignCenter:": responder.alignCenter(sender)
        case "alignRight:": responder.alignRight(sender)
        case "alignJustified:": responder.alignJustified(sender)
        default: return false
        }
        return true
    }

    /// Ctrl (or Meta) B, I and U, and + and - for the size, in text whose attributes can be edited.
    static func handleKey(code: Int32, modifiers: UInt32, on responder: UIResponder & _FormattableText) -> Bool {
        guard isKey(code, modifiers: modifiers, on: responder) else { return false }
        switch code {
        case 30: responder.toggleBoldface(nil)
        case 37: responder.toggleItalics(nil)
        case 49: responder.toggleUnderline(nil)
        case 70, 81, 157: responder.increaseSize(nil) // =, + and the number pad's +
        case 69, 156: responder.decreaseSize(nil)
        default: return false
        }
        return true
    }

    /// Whether `handleKey` takes a key press.
    static func isKey(_ code: Int32, modifiers: UInt32, on host: any _FormattableText) -> Bool {
        guard modifiers & (KeyCodes.ctrlOn | KeyCodes.metaOn) != 0, modifiers & KeyCodes.altOn == 0, host._canFormatText else { return false }
        return [70, 81, 157, 69, 156].contains(code) || modifiers & KeyCodes.shiftOn == 0 && [30, 37, 49].contains(code)
    }
}
