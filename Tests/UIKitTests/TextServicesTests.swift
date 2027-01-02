import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// A delegate that records the font picker's calls.
@MainActor private final class FontPickerRecorder: NSObject, UIFontPickerViewControllerDelegate {
    var picked: [String?] = []
    var cancelled = 0
    func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
        picked.append(viewController.selectedFontDescriptor?.object(forKey: .family) as? String)
    }
    func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) { cancelled += 1 }
}

@MainActor private final class FormattingRecorder: UITextFormattingViewController.Delegate {
    var changes: [String] = []
    func textFormattingViewController(_ viewController: UITextFormattingViewController, didChangeValue changeValue: UITextFormattingViewController.ChangeValue) {
        changes.append(String(describing: changeValue))
    }
}

/// A responder that performs custom menu actions.
@MainActor private final class MenuTarget: UIView, SelectorPerforming {
    var performed: [String] = []
    override var canBecomeFirstResponder: Bool { true }
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
}

/// A view that brings its own keyboard.
@MainActor private final class CustomKeyboardField: UIView, UIKeyInput {
    var text = ""
    let keyboard = UIInputView(frame: CGRect(x: 0, y: 0, width: 320, height: 200), inputViewStyle: .keyboard)
    var hasText: Bool { !text.isEmpty }
    func insertText(_ string: String) { text += string }
    func deleteBackward() { if !text.isEmpty { text.removeLast() } }
    override var canBecomeFirstResponder: Bool { true }
    override var inputView: UIView? { keyboard }
}

/// Text services that count how often the system is asked for its languages.
private final class CountingTextServices: TextServicesService {
    var checkerLanguageCalls = 0
    var inputLanguageCalls = 0
    let dictionary: Set<String>
    init(dictionary: Set<String>) { self.dictionary = dictionary }
    var spellCheckerLanguages: [String] { checkerLanguageCalls += 1; return ["en-US"] }
    func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]? {
        words.map { SpellCheckResult(isMisspelled: !dictionary.contains($0.lowercased())) }
    }
    func inputLanguages() -> [String] { inputLanguageCalls += 1; return ["en-US"] }
}

/// Text services that answer only once the test lets them, as Android does while it's busy. A caller that waits for
/// the answer before the test goes on gives up after a few seconds, which `timedOut` records.
private final class SlowTextServices: TextServicesService, @unchecked Sendable {
    private let gate = DispatchSemaphore(value: 0), lock = NSLock()
    private var waits = false, gaveUp = false, reads = 0
    var onAnswer: (() -> Void)?
    var isSlow: Bool { get { lock.withLock { waits } } set { lock.withLock { waits = newValue } } }
    var timedOut: Bool { lock.withLock { gaveUp } }
    var readCount: Int { lock.withLock { reads } }
    func answer() { isSlow = false; gate.signal() }
    private func wait() {
        lock.withLock { reads += 1 }
        if isSlow, gate.wait(timeout: .now() + 3) == .timedOut { lock.withLock { gaveUp = true } }
    }
    var spellCheckerLanguages: [String] { wait(); onAnswer?(); return ["it-IT"] }
    func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]? {
        wait()
        return words.map { _ in SpellCheckResult(isMisspelled: true, suggestions: ["world"]) }
    }
    func inputLanguages() -> [String] { wait(); return ["it-IT"] }
}

/// Records what a text input tells its input delegate.
@MainActor private final class InputDelegateRecorder: NSObject, UITextInputDelegate {
    var textChanges = 0
    func selectionWillChange(_ textInput: (any UITextInput)?) {}
    func selectionDidChange(_ textInput: (any UITextInput)?) {}
    func textWillChange(_ textInput: (any UITextInput)?) {}
    func textDidChange(_ textInput: (any UITextInput)?) { textChanges += 1 }
    func conversationContext(_ context: UIConversationContext?, didChange textInput: (any UITextInput)?) {}
}

private final class OffsetPosition: UITextPosition {
    let offset: Int
    init(_ offset: Int) { self.offset = offset }
}

private final class OffsetRange: UITextRange {
    let range: NSRange
    init(_ range: NSRange) { self.range = range }
    override var start: UITextPosition { OffsetPosition(range.location) }
    override var end: UITextPosition { OffsetPosition(range.location + range.length) }
    override var isEmpty: Bool { range.length == 0 }
}

private final class OffsetSelectionRect: UITextSelectionRect {
    let r: CGRect
    init(_ r: CGRect) { self.r = r }
    override var rect: CGRect { r }
    override var containsStart: Bool { true }
    override var containsEnd: Bool { true }
}

/// A one-line custom text input: 10 pt per character, 20 pt tall, with no text system of UIKit's.
@MainActor private final class OneLineInput: UIView, LineEditing {
    var text = "hello world"
    var selection = NSRange(location: 0, length: 0)
    override var canBecomeFirstResponder: Bool { true }
    var markedTextStyle: [NSAttributedString.Key: Any]?
    weak var inputDelegate: (any UITextInputDelegate)?
    lazy var tokenizer: any UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
}

@MainActor private final class LineDocument: UIResponder, LineEditing {
    var text = "North"
    var selection = NSRange(location: 1, length: 2)
    var markedTextStyle: [NSAttributedString.Key: Any]?
    weak var inputDelegate: (any UITextInputDelegate)?
    lazy var tokenizer: any UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
}

@MainActor private protocol LineEditing: UITextInput {
    var text: String { get set }
    var selection: NSRange { get set }
}

private extension LineEditing {
    private func off(_ p: UITextPosition) -> Int { (p as? OffsetPosition)?.offset ?? 0 }
    private func ns(_ r: UITextRange) -> NSRange { (r as? OffsetRange)?.range ?? NSRange(location: 0, length: 0) }
    private var length: Int { (text as NSString).length }
    var hasText: Bool { !text.isEmpty }
    func insertText(_ string: String) { replace(OffsetRange(selection), withText: string) }
    func deleteBackward() {}
    func text(in range: UITextRange) -> String? { (text as NSString).substring(with: ns(range)) }
    func replace(_ range: UITextRange, withText newText: String) {
        inputDelegate?.textWillChange(self)
        text = (text as NSString).replacingCharacters(in: ns(range), with: newText)
        selection = NSRange(location: ns(range).location + (newText as NSString).length, length: 0)
        inputDelegate?.textDidChange(self)
    }
    var selectedTextRange: UITextRange? {
        get { OffsetRange(selection) }
        set {
            inputDelegate?.selectionWillChange(self)
            selection = newValue.map(ns) ?? NSRange(location: length, length: 0)
            inputDelegate?.selectionDidChange(self)
        }
    }
    var markedTextRange: UITextRange? { nil }
    func setMarkedText(_ markedText: String?, selectedRange: NSRange) {}
    func unmarkText() {}
    var beginningOfDocument: UITextPosition { OffsetPosition(0) }
    var endOfDocument: UITextPosition { OffsetPosition(length) }
    func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        let a = off(fromPosition), b = off(toPosition)
        return OffsetRange(NSRange(location: min(a, b), length: abs(b - a)))
    }
    func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        let o = off(position) + offset
        return o < 0 || o > length ? nil : OffsetPosition(o)
    }
    func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? { nil }
    func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        let a = off(position), b = off(other)
        return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }
    func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int { off(toPosition) - off(from) }
    func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? { range.end }
    func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? { nil }
    func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection { .leftToRight }
    func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}
    func firstRect(for range: UITextRange) -> CGRect {
        CGRect(x: CGFloat(ns(range).location) * 10, y: 0, width: CGFloat(ns(range).length) * 10, height: 20)
    }
    func caretRect(for position: UITextPosition) -> CGRect { CGRect(x: CGFloat(off(position)) * 10 - 1, y: 0, width: 2, height: 20) }
    func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [OffsetSelectionRect(firstRect(for: range))] }
    func closestPosition(to point: CGPoint) -> UITextPosition? { OffsetPosition(max(0, min(length, Int((point.x / 10).rounded())))) }
    func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? { closestPosition(to: point) }
    func characterRange(at point: CGPoint) -> UITextRange? { nil }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TextServicesTests {
    let platform = HeadlessPlatform()

    private func install(_ services: HeadlessTextServices? = nil) {
        Platforms.current = platform
        _Fonts._collection = nil
        TextServices.override = services
        _SpellChecking.cache = [:]
        _ = UIResponder._firstResponder?.resignFirstResponder()
        platform.softKeyboardRequests = []
        // Menus that other suites dismissed stay listed until a frame finishes their animation.
        for p in _MenuPresentation.active { p.removeFromSuperview() }
        _MenuPresentation.active = []
        for m in _EditMenuView.active { m.removeFromSuperview() }
        _EditMenuView.active = []
    }

    private func uninstall() {
        TextServices.override = nil
        _SpellChecking.cache = [:]
        _ = UIResponder._firstResponder?.resignFirstResponder()
        // Leave no windows on screen for other suites.
        for w in Self.windows { w.isHidden = true; w.rootViewController = nil }
        Self.windows = []
    }

    private static var windows: [UIWindow] = []

    private func makeWindow(_ frame: CGRect) -> UIWindow {
        let w = UIWindow(frame: frame)
        w.isHidden = false
        Self.windows.append(w)
        return w
    }

    // MARK: Spell checking

    @Test func textCheckerFindsMisspelledWordsAndGuesses() {
        let services = HeadlessTextServices(dictionary: ["the", "quick", "brown", "fox"])
        install(services)
        defer { uninstall() }
        let checker = UITextChecker()
        #expect(UITextChecker.availableLanguages == ["en_US"])
        let text = "the quikc brown fox"
        let malformed = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19),
                                                      startingAt: 0, wrap: false, language: "---")
        #expect(malformed.location == NSNotFound)
        let range = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19), startingAt: 0, wrap: false, language: "en_US")
        #expect(range == NSRange(location: 4, length: 5))
        #expect(checker.guesses(forWordRange: range, in: text, language: "en_US") == ["quick"])
        // Past the typo, without wrapping, there's nothing.
        let after = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19), startingAt: 10, wrap: false, language: "en_US")
        #expect(after.location == NSNotFound)
        // Wrapping finds it again.
        let wrapped = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19), startingAt: 10, wrap: true, language: "en_US")
        #expect(wrapped == NSRange(location: 4, length: 5))
        // An ignored word isn't reported.
        #expect(checker.ignoredWords == nil)
        checker.ignoreWord("quikc")
        #expect(checker.ignoredWords == ["quikc"])
        #expect(checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19), startingAt: 0, wrap: true, language: "en_US").location == NSNotFound)
        // A language the checker doesn't have finds nothing.
        #expect(UITextChecker().rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 19), startingAt: 0, wrap: true, language: "xx_XX").location == NSNotFound)
    }

    @Test func learnedWordsAreSpelledRight() {
        install(HeadlessTextServices(dictionary: ["hello"]))
        defer { UITextChecker.unlearnWord("zorblax"); uninstall() }
        let text = "hello zorblax"
        let checker = UITextChecker()
        #expect(checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 13), startingAt: 0, wrap: false, language: "en_US").location == 6)
        UITextChecker.learnWord("zorblax")
        #expect(UITextChecker.hasLearnedWord("zorblax"))
        #expect(checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: 13), startingAt: 0, wrap: false, language: "en_US").location == NSNotFound)
        UITextChecker.unlearnWord("zorblax")
        #expect(!UITextChecker.hasLearnedWord("zorblax"))
    }

    @Test func withoutASpellCheckerNothingIsMisspelled() async throws {
        let services = HeadlessTextServices(dictionary: [])
        services.isAvailable = false
        install(services)
        defer { uninstall() }
        let checker = UITextChecker()
        #expect(checker.rangeOfMisspelledWord(in: "asdf qwer", range: NSRange(location: 0, length: 9), startingAt: 0, wrap: true, language: "en_US").location == NSNotFound)
        nonisolated(unsafe) var grammarDone = false
        checker.requestGrammarChecking(of: "a b", range: NSRange(location: 0, length: 3), waitForAllResults: true) { results in
            #expect(results.isEmpty)
            grammarDone = true
        }
        // Grammar checking isn't available: it always finishes with no details.
        uninstall()
        try await Task.sleep(for: .milliseconds(100))
        #expect(grammarDone)
    }

    @Test func textViewsUnderlineMisspelledWordsWhileEditing() {
        let services = HeadlessTextServices(dictionary: ["hello", "world"])
        install(services)
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(tv)
        tv.text = "hello wrold world"
        #expect(tv.becomeFirstResponder())
        tv.selectedRange = NSRange(location: 0, length: 0)
        _TextSpelling.checkNow(tv._editor)
        #expect(_TextSpelling.misspelledRanges(tv._editor) == [NSRange(location: 6, length: 5)])
        #expect(services.spellCheckRequests.flatMap { $0 }.contains("wrold"))
        // The edit menu offers the correction, which replaces the word.
        tv.selectedRange = NSRange(location: 8, length: 0)
        let menu = _TextSpelling.menu(adding: UIMenu(children: []), editor: tv._editor)
        let first = (menu.children.first as? UIMenu)?.children.first as? UIAction
        #expect(first?.title == "world")
        first?._handler(first!)
        #expect(tv.text == "hello world world")
        // The word being typed isn't checked until the caret leaves it.
        tv.selectedRange = NSRange(location: (tv.text as NSString).length, length: 0)
        tv.insertText(" wrod")
        _TextSpelling.checkNow(tv._editor)
        #expect(_TextSpelling.misspelledRanges(tv._editor).isEmpty)
        tv.selectedRange = NSRange(location: 0, length: 0)
        _TextSpelling.checkNow(tv._editor)
        #expect(_TextSpelling.misspelledRanges(tv._editor) == [NSRange(location: 18, length: 4)])
        // Not editing, nothing's underlined.
        _ = tv.resignFirstResponder()
        #expect(_TextSpelling.misspelledRanges(tv._editor).isEmpty)
        // Turned off by the traits.
        tv.spellCheckingType = .no
        _ = tv.becomeFirstResponder()
        #expect(!_TextSpelling.isEnabled(tv._editor))
        _ = tv.resignFirstResponder()
    }

    // MARK: Tokenizer

    @Test func stringTokenizerFindsWordsAndParagraphs() {
        install()
        defer { uninstall() }
        useTestFonts()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        tv.text = "Hello there world.\nSecond paragraph"
        let tokenizer = UITextInputStringTokenizer(textInput: tv)
        let p = tv.position(from: tv.beginningOfDocument, offset: 8)!
        let word = tokenizer.rangeEnclosingPosition(p, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue))
        #expect(word.map { tv.text(in: $0) } == "there")
        #expect(tokenizer.isPosition(tv.position(from: tv.beginningOfDocument, offset: 5)!, atBoundary: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue)))
        let next = tokenizer.position(from: p, toBoundary: .paragraph, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue))
        #expect(next.map { tv.offset(from: tv.beginningOfDocument, to: $0) } == 18)
        let paragraph = tokenizer.rangeEnclosingPosition(tv.position(from: tv.beginningOfDocument, offset: 22)!, with: .paragraph, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue))
        #expect(paragraph.map { tv.text(in: $0) } == "Second paragraph")
    }

    // MARK: Find and replace

    @Test func textViewFindAndReplace() {
        install()
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(tv)
        tv.text = "cat dog Cat bird cat"
        #expect(tv.findInteraction == nil)
        tv.isFindInteractionEnabled = true
        let interaction = try! #require(tv.findInteraction)
        #expect(tv.interactions.contains { $0 === interaction })
        let session = try! #require(tv.findInteraction(interaction, sessionFor: tv) as? UITextSearchingFindSession)
        session.performSearch(query: "cat", options: nil)
        #expect(session.resultCount == 3)
        session.highlightNextResult(in: .forward)
        let first = session.highlightedResultIndex
        session.highlightNextResult(in: .forward)
        #expect(session.highlightedResultIndex == (first + 1) % 3)
        #expect(session.supportsReplacement)
        session.replaceAll(searchQuery: "cat", replacementString: "cow", options: nil)
        #expect(tv.text == "cow dog cow bird cow")
        // Whole words only.
        let options = UITextSearchOptions(wordMatchMethod: .fullWord, stringCompareOptions: [.caseInsensitive])
        #expect(options.ranges(of: "co", in: "co cow" as NSString) == [NSRange(location: 0, length: 2)])
        // Not editable: no replacing.
        tv.isEditable = false
        #expect(!tv.supportsTextReplacement)
        tv.isFindInteractionEnabled = false
        #expect(tv.findInteraction == nil)
    }

    @Test func findNavigatorShowsAndSearches() {
        install()
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 320, height: 480))
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.addSubview(tv)
        tv.text = "one two one"
        tv.isFindInteractionEnabled = true
        let interaction = tv.findInteraction!
        interaction.searchText = "one"
        interaction.presentFindNavigator(showingReplace: false)
        #expect(interaction.isFindNavigatorVisible)
        #expect(interaction.activeFindSession?.resultCount == 2)
        interaction.findNext()
        #expect(interaction.activeFindSession?.highlightedResultIndex != NSNotFound)
        // The back button closes the navigator first.
        #expect(_TextServicesBack.handle())
        #expect(!interaction.isFindNavigatorVisible)
    }

    // MARK: Text interaction

    @Test func textInteractionAddsGesturesToItsView() {
        install()
        defer { uninstall() }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let before = tv.gestureRecognizers?.count ?? 0
        let interaction = UITextInteraction(for: .editable)
        tv.addInteraction(interaction)
        #expect(interaction.view === tv)
        #expect(interaction.textInput === tv)
        #expect(interaction.textInteractionMode == .editable)
        #expect((tv.gestureRecognizers?.count ?? 0) > before)
        tv.removeInteraction(interaction)
        #expect((tv.gestureRecognizers?.count ?? 0) == before)
    }

    // MARK: Input views and modes

    @Test func customInputViewReplacesTheSoftKeyboard() {
        install()
        defer { uninstall() }
        let window = makeWindow(UIScreen.main.bounds)
        let field = CustomKeyboardField(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        window.addSubview(field)
        nonisolated(unsafe) var shown = 0
        let observer = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: nil) { _ in shown += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        #expect(field.becomeFirstResponder())
        #expect(!platform.softKeyboardRequests.contains(true))
        #expect(field.keyboard.window != nil)
        #expect(shown >= 1)
        _ = field.resignFirstResponder()
        #expect(field.keyboard.window == nil)
        #expect(_MenuPresentation.active.isEmpty)
        #expect(_EditMenuView.active.isEmpty)
        #expect(_KeyboardFrames.height == 0)
    }

    @Test func inputModesComeFromTheInputMethod() async {
        let services = HeadlessTextServices(languages: ["fr-FR", "en-US"])
        install(services)
        defer { uninstall(); _InputModes.refresh() }
        await withCheckedContinuation { done in _InputModes.refresh { done.resume() } }
        #expect(UITextInputMode.activeInputModes.map(\.primaryLanguage) == ["fr-FR", "en-US"])
        #expect(UITextField().textInputMode?.primaryLanguage == "fr-FR")
        #expect(UIView().textInputMode == nil)
        nonisolated(unsafe) var changes = 0
        let observer = NotificationCenter.default.addObserver(forName: UITextInputMode.currentInputModeDidChangeNotification, object: nil, queue: nil) { _ in changes += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        services.languages = ["de-DE"]
        await withCheckedContinuation { done in _InputModes.refresh { done.resume() } }
        #expect(changes == 1)
        #expect(UITextInputMode.activeInputModes.first?.primaryLanguage == "de-DE")
    }

    /// Asking the input method service takes calls to another process that can take seconds while the system is busy
    /// (an "isn't responding" seen while TalkBack was starting), so showing the keyboard mustn't wait for them.
    @Test func theKeyboardDoesntWaitForTheInputLanguages() async {
        let services = SlowTextServices()
        install()
        TextServices.override = services
        defer { uninstall(); _InputModes.refresh() }
        let screen = CGRect(x: 0, y: 0, width: 400, height: 800)
        _KeyboardFrames.update(height: 0, screen: screen)
        services.isSlow = true
        _KeyboardFrames.update(height: 300, screen: screen)
        _ = _SpellChecking.currentLanguage
        services.answer()
        #expect(!services.timedOut, "showing the keyboard waited for the input languages")
        await withCheckedContinuation { done in _InputModes.refresh { done.resume() } }
        _KeyboardFrames.update(height: 0, screen: screen)
        #expect(UITextInputMode.activeInputModes.first?.primaryLanguage == "it-IT")
        #expect(services.readCount >= 1)
    }

    @Test func editingDoesntWaitForTheSpellCheckersLanguagesAgain() {
        let services = SlowTextServices()
        install()
        TextServices.override = services
        let lifetime = _SpellChecking.languagesLifetime
        defer { uninstall(); _SpellChecking.languagesLifetime = lifetime }
        #expect(_SpellChecking.checkerLanguages == ["it-IT"])
        _SpellChecking.languagesLifetime = 0
        services.isSlow = true
        let done = DispatchSemaphore(value: 0)
        services.onAnswer = { done.signal() }
        #expect(_SpellChecking.checkerLanguages == ["it-IT"])
        _SpellChecking.languagesLifetime = lifetime
        services.answer()
        #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(!services.timedOut)
        #expect(services.readCount == 2)
    }

    /// On Android the services hold their activity, which has to be freed when it's destroyed.
    @Test func theSpellCheckersLanguagesDontKeepItsServicesAlive() {
        install()
        defer { uninstall() }
        var services: CountingTextServices? = CountingTextServices(dictionary: [])
        weak let kept = services
        TextServices.override = services
        #expect(_SpellChecking.checkerLanguages == ["en-US"])
        #expect(_SpellChecking.checkerLanguages == ["en-US"])
        #expect(services?.checkerLanguageCalls == 1)
        TextServices.override = nil
        services = nil
        #expect(kept == nil)
    }

    /// An app may ask for the input modes before the keyboard's own read ends: the words typed so far are then
    /// checked in the language it got, though that read finds nothing new.
    @Test func askingForTheInputModesSwitchesTheSpellCheckersLanguage() async {
        install(HeadlessTextServices(spellCheckerLanguages: ["en-US", "it-IT"], languages: ["it-IT"]))
        defer { uninstall(); _InputModes.refresh() }
        await withCheckedContinuation { done in _InputModes.refresh { done.resume() } }
        _InputModes.languages = nil
        _SpellChecking.store("ciao", SpellCheckResult(isMisspelled: true), language: _SpellChecking.currentLanguage)
        _SpellChecking.store("ciao", SpellCheckResult(isMisspelled: false), language: "it-IT")
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(view)
        view.text = "ciao"
        #expect(view.becomeFirstResponder())
        #expect(_TextSpelling.misspelledRanges(view._editor).count == 1)
        #expect(UITextInputMode.activeInputModes.first?.primaryLanguage == "it-IT")
        #expect(_TextSpelling.misspelledRanges(view._editor).isEmpty)
    }

    /// The first answer too: a text control that begins editing while the system is busy goes on without it.
    @Test func editingDoesntWaitForTheSpellCheckersLanguagesTheFirstTime() {
        let services = SlowTextServices()
        install()
        TextServices.override = services
        defer { services.answer(); uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(view)
        view.text = "hello wrold"
        services.isSlow = true
        #expect(view.becomeFirstResponder())
        _TextSpelling.editorDidUpdate(view._editor)
        #expect(!services.timedOut, "editing waited for the spell checker's languages")
    }

    @Test func theEditMenuGivesUpOnASlowSpellChecker() {
        let services = SlowTextServices()
        install()
        TextServices.override = services
        let limit = _TextSpelling.menuWait
        defer { uninstall(); _TextSpelling.menuWait = limit }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(view)
        view.text = "hello wrold"
        #expect(view.becomeFirstResponder())
        view.selectedRange = NSRange(location: 6, length: 5)
        // Read now: the first answer would otherwise hold the test's gate too.
        _ = _SpellChecking.checkerLanguages
        services.isSlow = true
        _TextSpelling.menuWait = 0.05
        #expect(_TextSpelling.menu(adding: UIMenu(children: []), editor: view._editor).children.isEmpty)
        #expect(!services.timedOut, "the menu waited for the spell checker")
        // Once the checker answers, the menu has its correction.
        services.answer()
        _TextSpelling.menuWait = 10
        let menu = _TextSpelling.menu(adding: UIMenu(children: []), editor: view._editor)
        #expect(((menu.children.first as? UIMenu)?.children.first as? UIAction)?.title == "world")
    }

    @Test func inputMetadataTypes() async throws {
        let rules = UITextInputPasswordRules(descriptor: "minlength: 8; required: digit;")
        #expect(rules.passwordRulesDescriptor == "minlength: 8; required: digit;")
        #expect(UITextInputContext.current() === UITextInputContext.current())
        #expect(UIKeyboardType.alphabet == .asciiCapable)
        #expect(UIKeyboardAppearance.alert == .dark)
        #expect(UICommandTagShare == "com.apple.command-tag.share")
        #expect(UIPasteboardNameFind == "com.apple.UIKit.pboard.find")
        let item = UITextField().inputAssistantItem
        #expect(item.allowsHidingShortcuts)
        #expect(UISearchBar().inputAssistantItem.leadingBarButtonGroups.isEmpty)
        let controller = UIInputViewController()
        #expect(!controller.hasFullAccess)
        #expect(controller.view is UIInputView)
        nonisolated(unsafe) var lexicon: UILexicon?
        controller.requestSupplementaryLexicon { lexicon = $0 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(lexicon?.entries.isEmpty == true)
    }

    // MARK: Unsupported services

    @Test func writingToolsAndScribbleAreUnavailable() {
        install()
        defer { uninstall() }
        #expect(!UIWritingToolsCoordinator.isWritingToolsAvailable)
        let tv = UITextView()
        #expect(!tv.isWritingToolsActive)
        let coordinator = tv.writingToolsCoordinator
        #expect(coordinator.state == .inactive)
        #expect(tv.writingToolsCoordinator === coordinator)
        #expect(UIWritingToolsCoordinatorTextAnimationDebugDescription(.remove) == "Text removal animation")
        #expect(!UIScribbleInteraction.isPencilInputExpected)
        #expect(!UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: "word"))
    }

    @Test func textFieldInteractionStateRestoresTheSelection() {
        install()
        defer { uninstall() }
        let field = UITextField()
        field.text = "abcdef"
        field.selectedTextRange = field.textRange(from: field.position(from: field.beginningOfDocument, offset: 1)!, to: field.position(from: field.beginningOfDocument, offset: 3)!)
        let state = field.interactionState
        field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
        field.interactionState = state
        #expect(field._editor.selection == NSRange(location: 1, length: 2))
    }

    // MARK: Menu controller

    @Test func menuControllerShowsCustomItems() {
        install()
        defer { uninstall(); UIMenuController.shared.menuItems = nil; UIMenuController.shared.setMenuVisible(false, animated: false) }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 320, height: 480))
        let target = MenuTarget(frame: CGRect(x: 20, y: 100, width: 200, height: 40))
        window.addSubview(target)
        #expect(target.becomeFirstResponder())
        let controller = UIMenuController.shared
        #expect(controller === UIMenuController.shared)
        controller.menuItems = [UIMenuItem(title: "Shout", action: Selector("shout:"))]
        nonisolated(unsafe) var events: [String] = []
        let names: [(NSNotification.Name, String)] = [(UIMenuController.willShowMenuNotification, "willShow"), (UIMenuController.didShowMenuNotification, "didShow"),
                                                    (UIMenuController.willHideMenuNotification, "willHide"), (UIMenuController.didHideMenuNotification, "didHide")]
        let observers = names.map { name, label in
            NotificationCenter.default.addObserver(forName: name, object: controller, queue: nil) { _ in events.append(label) }
        }
        defer { observers.forEach(NotificationCenter.default.removeObserver) }
        controller.showMenu(from: target, rect: target.bounds)
        #expect(controller.isMenuVisible)
        #expect(controller.menuFrame != .zero)
        let leaves = _EditMenuView.leaves(of: UIMenuController._menu(for: target, sender: controller))
        let titles = leaves.compactMap { ($0 as? UICommand)?.title }
        #expect(titles.contains("Shout"))
        controller.menuItems = nil
        controller.setMenuVisible(false, animated: false)
        #expect(!controller.isMenuVisible)
        #expect(events.prefix(2) == ["willShow", "didShow"])
        #expect(events.contains("didHide"))
        _ = target.resignFirstResponder()
    }

    // MARK: Collation

    @Test func collationSectionsByFirstLetter() {
        let collation = UILocalizedIndexedCollation.current()
        collation._use(Locale(identifier: "en_US"))
        #expect(collation.sectionTitles.count == 27)
        #expect(collation.sectionTitles.first == "A")
        #expect(collation.sectionTitles.last == "#")
        #expect(collation.sectionIndexTitles == collation.sectionTitles)
        #expect(collation.section(forSectionIndexTitle: 3) == 3)
        #expect(collation.section(for: "banana", collationStringSelector: Selector("self")) == 1)
        #expect(collation.section(for: "Éclair", collationStringSelector: Selector("self")) == 4)
        #expect(collation.section(for: "42", collationStringSelector: Selector("self")) == 26)
        let sorted = collation.sortedArray(from: ["pear", "Apple", "banana"], collationStringSelector: Selector("self")) as? [String]
        #expect(sorted == ["Apple", "banana", "pear"])
        struct Person { let name: String }
        #expect(collation.section(for: Person(name: "Zoe"), by: \.name) == 25)
        #expect(collation.sortedArray(from: [Person(name: "b"), Person(name: "a")], by: \.name).map(\.name) == ["a", "b"])
    }

    // MARK: Font picker and formatting

    @Test func fontPickerListsFamiliesAndPicks() {
        install()
        defer { uninstall() }
        useTestFonts()
        let picker = UIFontPickerViewController()
        let recorder = FontPickerRecorder()
        picker.delegate = recorder
        picker.loadViewIfNeeded()
        let titles = picker._rowTitles
        #expect(titles == UIFont.familyNames.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
        picker._pick(row: 0)
        #expect(recorder.picked == [titles.first])
        #expect(picker.selectedFontDescriptor != nil)
        picker._search("zzzz-no-such-font")
        #expect(picker._rowTitles.isEmpty)
        let config = UIFontPickerViewController.Configuration()
        config.includeFaces = true
        let faces = UIFontPickerViewController(configuration: config)
        faces.loadViewIfNeeded()
        #expect(faces._rowTitles.count >= titles.count)
        #expect(UIFontPickerViewController.Configuration.filterPredicate(forFilteredLanguages: ["en"])?.evaluate(with: ["en", "fr"]) == true)
    }

    @Test func formattingPanelAppliesToTheTextView() {
        install()
        defer { uninstall() }
        useTestFonts()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        tv.allowsEditingTextAttributes = true
        tv.text = "one\ntwo"
        #expect(tv.becomeFirstResponder())
        tv.selectedRange = NSRange(location: 0, length: 3)
        let panel = UITextFormattingViewController()
        #expect(panel.configuration.groups.count > 3)
        panel._send(.bold(true))
        panel._send(.underline(true))
        panel._send(.textColor(.systemRed))
        panel._send(.highlight(.mint))
        let d = panel._currentDescriptor
        #expect(d._isBold)
        #expect(d.underlinePresent)
        #expect(d.highlights == [.mint])
        #expect(d.textColors.count == 1)
        tv.selectedRange = NSRange(location: 0, length: 7)
        panel._send(.textList(.disc))
        #expect(tv.text == "• one\n• two")
        panel._send(.textList(nil))
        #expect(tv.text == "one\ntwo")
        panel._send(.textAlignment(.center))
        #expect((tv.textStorage.attribute(.paragraphStyle, at: tv.selectedRange.location, effectiveRange: nil) as? NSParagraphStyle)?.alignment == .center)
        #expect(UITextFormattingViewController.TextAlignment(nsTextAlignment: .right) == .right)
        #expect(UITextFormattingViewController.TextAlignment.justified.nsTextAlignment == .justified)
        // With a delegate, changes go to it instead.
        let recorder = FormattingRecorder()
        panel.delegate = recorder
        panel._send(.increaseFontSize)
        #expect(recorder.changes.count == 1)
        _ = tv.resignFirstResponder()
    }

    @Test func formattingDescriptorReadsAttributes() {
        let font = UIFont.boldSystemFont(ofSize: 20)
        let string = NSAttributedString(string: "abc", attributes: [.font: font, .strikethroughStyle: 1])
        let d = UITextFormattingViewController.FormattingDescriptor(string: string, range: NSRange(location: 0, length: 3))
        #expect(d.fonts.count == 1)
        #expect(d.strikethroughPresent)
        #expect(!d.underlinePresent)
        #expect(d.textAlignments == [.natural])
        let style = UITextFormattingViewController.FormattingStyle(styleKey: "title", title: "Title", attributes: [.font: font])
        #expect(style.styleKey == "title")
        #expect(style == style)
        let group = UITextFormattingViewController.ComponentGroup.group([.component(.fontAttributes, .regular)])
        #expect(group.components.first?.componentKey == .fontAttributes)
        #expect(UITextFormattingViewController.Configuration(groups: [group]).groups.count == 1)
    }

    // MARK: Regressions

    @Test func spellingDoesNotAskTheSystemOnEveryLayout() {
        let services = CountingTextServices(dictionary: ["hello", "world"])
        install()
        TextServices.override = services
        defer { uninstall() }
        // Read now: the text controls would ask in the background.
        _ = _SpellChecking.checkerLanguages
        let window = makeWindow(CGRect(x: 0, y: 0, width: 300, height: 400))
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(tv)
        tv.text = "hello wrold world"
        #expect(tv.becomeFirstResponder())
        tv.selectedRange = NSRange(location: 0, length: 0)
        _TextSpelling.checkNow(tv._editor)
        #expect(_TextSpelling.misspelledRanges(tv._editor) == [NSRange(location: 6, length: 5)])
        let underlines = { tv._editor.caretView.superview?.subviews.filter { $0 is _SpellingUnderlineView } ?? [] }
        let before = underlines()
        #expect(before.count == 1)
        services.checkerLanguageCalls = 0
        services.inputLanguageCalls = 0
        // Layout passes that change nothing neither ask Android again nor rebuild the underlines.
        for _ in 0..<20 { tv._editor.updateCaret() }
        #expect(services.checkerLanguageCalls == 0)
        #expect(services.inputLanguageCalls == 0)
        #expect(underlines().map(ObjectIdentifier.init) == before.map(ObjectIdentifier.init))
        // A change still updates them.
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.insertText("x")
        tv.selectedRange = NSRange(location: 0, length: 0)
        _TextSpelling.checkNow(tv._editor)
        #expect(_TextSpelling.misspelledRanges(tv._editor).contains(NSRange(location: 7, length: 5)))
        _ = tv.resignFirstResponder()
    }

    @Test func findDecoratesEveryMatchOnce() throws {
        install()
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 320, height: 480))
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.addSubview(tv)
        tv.text = Array(repeating: "ab", count: 40).joined(separator: " ")
        tv.isFindInteractionEnabled = true
        let session = try #require(tv.findInteraction(tv.findInteraction!, sessionFor: tv) as? UITextSearchingFindSession)
        session.performSearch(query: "ab", options: nil)
        #expect(session.resultCount == 40)
        // 40 found ranges, one of them highlighted.
        #expect(tv._foundTextStyles.count == 40)
        #expect(tv._foundTextStyles.values.filter { $0 == .highlighted }.count == 1)
        session.replaceAll(searchQuery: "ab", replacementString: "c", options: nil)
        #expect(tv.text == Array(repeating: "c", count: 40).joined(separator: " "))
        #expect(session.resultCount == 0)
        tv.isFindInteractionEnabled = false
        #expect(tv._foundTextStyles.isEmpty)
    }

    @Test func textInteractionDrawsACustomInputsCaretAndSelection() {
        install()
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 320, height: 480))
        let input = OneLineInput(frame: CGRect(x: 10, y: 100, width: 300, height: 20))
        window.addSubview(input)
        let interaction = UITextInteraction(for: .editable)
        input.addInteraction(interaction)
        let display = interaction._display
        #expect(display.view === input)
        #expect(!display.isActivated)
        // Editing shows the caret where the input says it is.
        #expect(input.becomeFirstResponder())
        #expect(display.isActivated)
        input.selectedTextRange = input.textRange(from: OffsetPosition(3), to: OffsetPosition(3))
        display.layoutManagedSubviews()
        #expect(display.cursorView.superview === input)
        #expect(display.cursorView.frame == CGRect(x: 29, y: 0, width: 2, height: 20))
        // A selection shows the highlight and both handles instead.
        input.selectedTextRange = input.textRange(from: OffsetPosition(0), to: OffsetPosition(5))
        display.layoutManagedSubviews()
        #expect(display.cursorView.superview == nil)
        #expect(display.highlightView.superview === input)
        #expect(display.handleViews.allSatisfy { $0.superview === input })
        let end = display.handleViews[1].frame
        #expect(abs(end.midX - 50) < 1)
        #expect(interaction.handle(at: CGPoint(x: end.midX, y: end.midY)) == 1)
        // Resigning hides it all.
        _ = input.resignFirstResponder()
        #expect(!display.isActivated)
        display.layoutManagedSubviews()
        #expect(display.highlightView.superview == nil && display.handleViews.allSatisfy { $0.superview == nil })
        input.removeInteraction(interaction)
        #expect(display.view == nil || !input.interactions.contains { $0 === display })
    }

    @Test func nonEditableTextInteractionShowsOnlyASelection() {
        install()
        defer { uninstall() }
        let window = makeWindow(CGRect(x: 0, y: 0, width: 320, height: 480))
        let input = OneLineInput(frame: CGRect(x: 10, y: 100, width: 300, height: 20))
        window.addSubview(input)
        let interaction = UITextInteraction(for: .nonEditable)
        input.addInteraction(interaction)
        #expect(!interaction._display.isActivated)
        input.selectedTextRange = input.textRange(from: OffsetPosition(6), to: OffsetPosition(11))
        #expect(interaction._display.isActivated)
        #expect(!input.isFirstResponder)
    }

    @Test func formattingListsTellTheInputMethod() {
        install()
        defer { uninstall() }
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        tv.allowsEditingTextAttributes = true
        tv.text = "one\ntwo"
        #expect(tv.becomeFirstResponder())
        let recorder = InputDelegateRecorder()
        tv.inputDelegate = recorder
        tv.selectedRange = NSRange(location: 0, length: 7)
        let panel = UITextFormattingViewController()
        panel._send(.textList(.decimal))
        #expect(tv.text == "1. one\n2. two")
        #expect(recorder.textChanges >= 1)
        _ = tv.resignFirstResponder()
    }

    @Test func collationPutsOtherScriptsUnderTheHash() {
        let collation = UILocalizedIndexedCollation.current()
        collation._use(Locale(identifier: "en_US"))
        #expect(collation.section(for: "日本", collationStringSelector: Selector("self")) == 26)
        #expect(collation.section(for: "Дмитрий", collationStringSelector: Selector("self")) == 26)
        #expect(collation.section(for: "Łódź", collationStringSelector: Selector("self")) == 11)
        collation._use(Locale(identifier: "ru_RU"))
        #expect(collation.section(for: "Дмитрий", collationStringSelector: Selector("self")) == 4)
        #expect(collation.section(for: "Zoe", collationStringSelector: Selector("self")) == collation.sectionTitles.count - 1)
    }
}
}

extension SharedStateTests.TextServicesTests {
    @Test func connectionExtractsAndReplacesTheSelectionOfACustomSingleLineEditor() throws {
        install()
        let input = OneLineInput(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        let connection = _InputConnection.shared
        defer {
            uninstall()
            _ = connection.configuration()
        }
        input.selection = NSRange(location: 6, length: 5)
        try #require(input.becomeFirstResponder())
        try #require(connection.configuration() != nil)
        #expect(connection.extractedText() == TextInputSnapshot(
            text: "hello world", selectionStart: 6, selectionEnd: 11, isSingleLine: true))
        #expect(connection.commitText("again", newCursorPosition: 1))
        #expect(input.text == "hello again")
        #expect(connection.extractedText() == TextInputSnapshot(
            text: "hello again", selectionStart: 11, selectionEnd: 11, isSingleLine: true))
    }
}

extension SharedStateTests.TextServicesTests {
    private final class DisplayDelegate: NSObject, UITextSelectionDisplayInteractionDelegate {}

    @Test func detachedTextDocumentUsesTheInteractionViewsCoordinates() throws {
        let host = UIView(frame: CGRect(x: 50, y: 120, width: 200, height: 40))
        let document = LineDocument()
        let delegate = DisplayDelegate()
        let display = UITextSelectionDisplayInteraction(textInput: document, delegate: delegate)
        host.addInteraction(display)
        defer { host.removeInteraction(display) }
        let selection = try #require(display.geometry())
        #expect(selection.rects.first?.rect == CGRect(x: 10, y: 0, width: 20, height: 20))
        document.selectedTextRange = OffsetRange(NSRange(location: 4, length: 0))
        #expect(display.geometry()?.caret == CGRect(x: 39, y: 0, width: 2, height: 20))
        withExtendedLifetime(delegate) {}
    }
}
