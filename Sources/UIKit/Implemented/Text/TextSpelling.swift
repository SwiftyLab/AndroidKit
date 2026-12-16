import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

// Spell checking as you type, as on iOS: misspelled words in an editing text field or text view get a red
// dotted underline, and the edit menu on one offers the spell checker's corrections. The word being typed
// isn't checked until the caret leaves it. Words are checked off the main thread, a moment after typing stops,
// with the system spell checker (see UITextChecker); its answers are cached per language.

/// Draws a misspelled word's underline: a row of red dots.
final class _SpellingUnderlineView: UIView {
    static let height: CGFloat = 3

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(UIColor.systemRed.cgColor)
        let d = Self.height
        var x: CGFloat = 0
        while x + d <= bounds.width + 0.5 {
            ctx.fillEllipse(in: CGRect(x: x, y: 0, width: d, height: d))
            x += d + 1
        }
    }
}

/// Moves the service's blocking checks off the main thread.
private final class _SpellCheckJob: @unchecked Sendable {
    let service: any TextServicesService
    let words: [String]
    let language: String
    var answers: [SpellCheckResult]?
    init(service: any TextServicesService, words: [String], language: String) {
        self.service = service
        self.words = words
        self.language = language
    }
}

@MainActor enum _TextSpelling {
    /// Longest text checked as you type, in UTF-16 units.
    static let maxLength = 20_000
    /// How long after the last change the words are sent to the spell checker.
    static var delay: TimeInterval = 0.35
    /// How many times in a row a check that got no answer is tried again, a second apart.
    static let maxRetries = 3
    private static let queue = DispatchQueue(label: "UIKit.spell-checking")

    private final class State {
        weak var editor: _TextEditor?
        var views: [UIView] = []
        var misspelled: [NSRange] = []
        var generation = 0
        var checking = false
        /// Checks in a row the checker didn't answer (it can be slow to start): retried a few times.
        var failures = 0
        /// The text at the last update: when it changed, the word at the caret is being typed.
        var lastText: String?
        var typingRange: NSRange?
        /// What the underlines were last worked out from; an update that changes none of it (a layout pass
        /// that moved nothing) has nothing to do.
        var lastInputs: Inputs?
        init(editor: _TextEditor) { self.editor = editor }
    }

    private static var states: [ObjectIdentifier: State] = [:]

    struct Inputs: Equatable {
        var text: String
        var selection: NSRange
        var marked: NSRange?
        var origin: CGPoint
        var canvasSize: CGSize?
        var language: String
        var cacheVersion: Int
        var learnedCount: Int
        var failures: Int
        /// Where the text is laid out: a new font or alignment moves the words.
        var layoutVersion: Int
    }

    private static func state(_ editor: _TextEditor) -> State {
        let id = ObjectIdentifier(editor)
        if let s = states[id], s.editor === editor { return s }
        states = states.filter { $0.value.editor != nil }
        let s = State(editor: editor)
        states[id] = s
        return s
    }

    /// Whether a text control checks spelling now: it's editing, its traits allow it, and there's a checker.
    static func isEnabled(_ editor: _TextEditor) -> Bool {
        guard editor.showsCaret, editor.isEditable, TextServices.current != nil else { return false }
        let spelling: UITextSpellCheckingType, autocorrection: UITextAutocorrectionType, keyboard: UIKeyboardType, secure: Bool
        switch editor.host {
        case let field as UITextField:
            (spelling, autocorrection, keyboard, secure) = (field.spellCheckingType, field.autocorrectionType, field.keyboardType, field.isSecureTextEntry)
        case let view as UITextView:
            (spelling, autocorrection, keyboard, secure) = (view.spellCheckingType, view.autocorrectionType, view.keyboardType, view.isSecureTextEntry)
        default:
            return false
        }
        if secure || spelling == .no { return false }
        if spelling == .yes { return true }
        // .default follows autocorrection, and isn't on for addresses and numbers.
        if autocorrection == .no { return false }
        return ![.URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad, .namePhonePad, .twitter, .webSearch].contains(keyboard)
    }

    /// The words to check: not the one being typed at the caret, learned words, or words with digits.
    static func candidateRanges(_ editor: _TextEditor, typingAtCaret: Bool = true) -> [NSRange] {
        let text = editor.storage.string as NSString
        guard text.length <= maxLength else { return [] }
        let caret = typingAtCaret && editor.selection.length == 0 ? editor.selection.location : nil
        let marked = editor.markedRange
        return _Words.ranges(in: text, within: NSRange(location: 0, length: text.length)).filter { r in
            if let caret, caret >= r.location, caret <= r.location + r.length { return false }
            if let marked, NSIntersectionRange(marked, r).length > 0 || marked.location == r.location { return false }
            let word = text.substring(with: r)
            if word.count < 2 || word.contains(where: \.isNumber) { return false }
            return !_SpellChecking.learnedWords.contains(word)
        }
    }

    /// Called whenever the editor's text, selection or editing state changes.
    static func editorDidUpdate(_ editor: _TextEditor) {
        guard isEnabled(editor) else {
            if let s = states[ObjectIdentifier(editor)], s.editor === editor { clear(s) }
            return
        }
        let s = state(editor)
        // Typing at the caret leaves that word alone until the caret moves to another word.
        let string = editor.storage.string
        if s.lastText == nil {
            s.lastText = string
        } else if string != s.lastText {
            s.lastText = string
            s.typingRange = editor.selection.length == 0 ? _Words.ranges(in: string as NSString, within: NSRange(location: 0, length: (string as NSString).length))
                .first { editor.selection.location >= $0.location && editor.selection.location <= $0.location + $0.length } : nil
        } else if let typing = s.typingRange, editor.selection.length > 0 || editor.selection.location < typing.location || editor.selection.location > typing.location + typing.length {
            s.typingRange = nil
        }
        let language = _SpellChecking.textControlLanguage
        let inputs = Inputs(text: string, selection: editor.selection, marked: editor.markedRange, origin: editor.origin,
                            canvasSize: editor.caretView.superview?.bounds.size, language: language,
                            cacheVersion: _SpellChecking.cacheVersion, learnedCount: _SpellChecking.learnedWords.count,
                            failures: s.failures, layoutVersion: editor.layoutVersion)
        if inputs == s.lastInputs { return }
        s.lastInputs = inputs
        let text = editor.storage.string as NSString
        var misspelled: [NSRange] = []
        var missing: [String] = []
        for r in candidateRanges(editor, typingAtCaret: s.typingRange != nil) {
            let word = text.substring(with: r)
            if let answer = _SpellChecking.cached(word, language: language) {
                if answer.isMisspelled { misspelled.append(r) }
            } else if !missing.contains(word) {
                missing.append(word)
            }
        }
        show(misspelled, in: s)
        s.generation &+= 1
        guard !missing.isEmpty, s.failures <= maxRetries, let service = TextServices.current else { return }
        let generation = s.generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                guard s.generation == generation, !s.checking, let editor = s.editor else { return }
                check(missing, language: language, service: service, state: s, editor: editor)
            }
        }
    }

    /// The keyboard's language became known or changed: the words are checked in it.
    static func languageDidChange() {
        for s in Array(states.values) { if let editor = s.editor { editorDidUpdate(editor) } }
    }

    /// Checks the editor's unchecked words now, on this thread, and updates the underlines (tests).
    static func checkNow(_ editor: _TextEditor) {
        guard isEnabled(editor), let service = TextServices.current else { return }
        let language = _SpellChecking.textControlLanguage
        let text = editor.storage.string as NSString
        let typing = states[ObjectIdentifier(editor)]?.typingRange != nil
        let words = Array(Set(candidateRanges(editor, typingAtCaret: typing).map { text.substring(with: $0) }
            .filter { _SpellChecking.cached($0, language: language) == nil }))
        if let answers = service.checkSpelling(words, language: language, suggestionLimit: 0), answers.count == words.count {
            for (w, a) in zip(words, answers) { _SpellChecking.store(w, a, language: language) }
        }
        editorDidUpdate(editor)
    }

    private static func check(_ words: [String], language: String, service: any TextServicesService, state s: State, editor: _TextEditor) {
        s.checking = true
        let job = _SpellCheckJob(service: service, words: Array(words.prefix(200)), language: language)
        queue.async {
            job.answers = job.service.checkSpelling(job.words, language: job.language, suggestionLimit: 0)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    s.checking = false
                    s.lastInputs = nil
                    if let answers = job.answers, answers.count == job.words.count {
                        s.failures = 0
                        for (w, a) in zip(job.words, answers) { _SpellChecking.store(w, a, language: job.language) }
                        if let editor = s.editor { editorDidUpdate(editor) }
                    } else {
                        s.failures += 1
                        guard s.failures <= maxRetries else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            MainActor.assumeIsolated { if let editor = s.editor { editorDidUpdate(editor) } }
                        }
                    }
                }
            }
        }
    }

    private static func show(_ ranges: [NSRange], in s: State) {
        guard let editor = s.editor, let canvas = editor.caretView.superview else { clear(s); return }
        s.misspelled = ranges
        for v in s.views { v.removeFromSuperview() }
        s.views = []
        for r in ranges.prefix(300) {
            for rect in editor.selectionRects(for: r) where rect.width > 0 {
                let v = _SpellingUnderlineView(frame: CGRect(x: rect.minX, y: rect.maxY - _SpellingUnderlineView.height,
                                                            width: rect.width, height: _SpellingUnderlineView.height))
                canvas.insertSubview(v, belowSubview: editor.caretView)
                s.views.append(v)
            }
        }
    }

    private static func clear(_ s: State) {
        for v in s.views { v.removeFromSuperview() }
        s.views = []
        s.misspelled = []
        s.lastText = nil
        s.typingRange = nil
        s.lastInputs = nil
        s.failures = 0
        s.generation &+= 1
    }

    /// The misspelled ranges underlined now.
    static func misspelledRanges(_ editor: _TextEditor) -> [NSRange] {
        guard let s = states[ObjectIdentifier(editor)], s.editor === editor else { return [] }
        return s.misspelled
    }

    // MARK: Corrections in the edit menu

    /// Longest the edit menu waits for the spell checker before it shows without corrections. A check can take
    /// seconds while the system is busy; the answer is kept for the next time the menu opens.
    static var menuWait: TimeInterval = 1

    /// The spell checker's answer for a word, with suggestions, waited for at most `menuWait`.
    private static func answer(for word: String, language: String) -> SpellCheckResult? {
        if let known = _SpellChecking.cachedWithSuggestions(word, language: language) { return known }
        guard let service = TextServices.current else { return nil }
        let job = _SpellCheckJob(service: service, words: [word], language: language)
        let done = DispatchSemaphore(value: 0)
        queue.async {
            job.answers = job.service.checkSpelling(job.words, language: job.language, suggestionLimit: _SpellChecking.menuSuggestions)
            done.signal()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let answer = job.answers?.first else { return }
                    _SpellChecking.storeWithSuggestions(word, answer, language: language)
                }
            }
        }
        guard done.wait(timeout: .now() + menuWait) == .success, let answer = job.answers?.first else { return nil }
        _SpellChecking.storeWithSuggestions(word, answer, language: language)
        return answer
    }

    /// The word at the selection if it's misspelled but the checker hasn't got to it (pressed right after editing
    /// began, or the word at the caret, which isn't underlined while typing): checked now.
    private static func uncheckedMisspelling(_ editor: _TextEditor) -> NSRange? {
        let sel = editor.selection
        guard sel.length > 0, isEnabled(editor), TextServices.current != nil, NSEqualRanges(editor.wordRange(at: sel.location), sel) else { return nil }
        let word = (editor.storage.string as NSString).substring(with: sel)
        guard word.contains(where: \.isLetter) else { return nil }
        let language = _SpellChecking.textControlLanguage
        let answer = _SpellChecking.cached(word, language: language)
            ?? answer(for: word, language: language)
        return answer?.isMisspelled == true ? sel : nil
    }

    /// The edit menu with the spell checker's corrections first, when the selection or caret is in an
    /// underlined word.
    static func menu(adding suggested: UIMenu, editor: _TextEditor) -> UIMenu {
        let sel = editor.selection
        guard let word = misspelledRanges(editor).first(where: { r in
            sel.length == 0 ? sel.location >= r.location && sel.location <= r.location + r.length : NSEqualRanges(r, sel)
        }) ?? uncheckedMisspelling(editor) else { return suggested }
        let text = (editor.storage.string as NSString).substring(with: word)
        let language = _SpellChecking.textControlLanguage
        let guesses = answer(for: text, language: language)?.suggestions ?? []
        guard !guesses.isEmpty else { return suggested }
        let actions: [UIMenuElement] = guesses.prefix(3).map { guess in
            UIAction(title: guess) { [weak editor] _ in
                guard let editor, (editor.storage.string as NSString).length >= word.location + word.length,
                      (editor.storage.string as NSString).substring(with: word) == text else { return }
                editor.replace(word, with: guess)
            }
        }
        let corrections = UIMenu(title: "", options: .displayInline, children: actions)
        return suggested.replacingChildren([corrections] + suggested.children)
    }
}

extension _SpellChecking {
    /// How many corrections the edit menu offers.
    nonisolated static let menuSuggestions = 3

    /// Caches one answer (from a check made off the main thread).
    static func store(_ word: String, _ answer: SpellCheckResult, language: String) {
        if cache[language]?[word] != nil { return }
        if (cache[language]?.count ?? 0) >= cacheLimit { cache[language] = [:]; cachedWithLimit[language] = [:] }
        cache[language, default: [:]][word] = answer
    }
}
