import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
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

/// Spell checking through the system's spell checker (Android's `SpellCheckerSession`, Gboard's on most
/// devices; see `TextServicesService`). Answers are cached per language, so checking text again only asks
/// about new words. Learned words are kept in the app's files directory; ignored words belong to the checker.
/// Without a spell checker (no service, or it doesn't answer), nothing is misspelled and there are no guesses,
/// as on iOS for a language it has no dictionary for.
@preconcurrency @MainActor open class UITextChecker: NSObject {
    private var _ignoredWords: [String] = []
    private var _ignoredGrammar: [(String, NSRange)] = []

    public override init() { super.init() }

    // MARK: Languages

    /// The spell checker's languages, in iOS's form (`en_US`).
    open class var availableLanguages: [String] {
        (TextServices.current?.spellCheckerLanguages ?? []).map(_SpellChecking.iosLanguage)
    }

    // MARK: Spelling

    @discardableResult
    open func rangeOfMisspelledWord(in stringToCheck: String, range: NSRange, startingAt startingOffset: Int, wrap wrapFlag: Bool,
                                    language: String) -> NSRange {
        let notFound = NSRange(location: NSNotFound, length: 0)
        let ns = stringToCheck as NSString
        let lo = max(0, min(range.location, ns.length)), hi = max(lo, min(range.location + range.length, ns.length))
        guard hi > lo, let tag = _SpellChecking.tag(for: language) else { return notFound }
        let start = max(lo, min(startingOffset, hi))
        var segments = [NSRange(location: start, length: hi - start)]
        if wrapFlag, start > lo { segments.append(NSRange(location: lo, length: start - lo)) }
        for segment in segments {
            let words = _Words.ranges(in: ns, within: segment).filter { shouldCheck(ns.substring(with: $0)) }
            guard !words.isEmpty else { continue }
            let results = _SpellChecking.check(words.map { ns.substring(with: $0) }, language: tag)
            if let hit = zip(words, results).first(where: { $0.1?.isMisspelled == true }) { return hit.0 }
        }
        return notFound
    }

    /// Whether a word goes to the spell checker: not learned or ignored, and not a number or a word with digits.
    private func shouldCheck(_ word: String) -> Bool {
        guard !word.isEmpty, !word.contains(where: \.isNumber) else { return false }
        if _ignoredWords.contains(word) { return false }
        return !Self.hasLearnedWord(word)
    }

    @discardableResult
    open func guesses(forWordRange range: NSRange, in string: String, language: String) -> [String]? {
        let ns = string as NSString
        guard range.location != NSNotFound, range.length > 0, range.location + range.length <= ns.length,
              let tag = _SpellChecking.tag(for: language) else { return [] }
        let word = ns.substring(with: range)
        return _SpellChecking.check([word], language: tag, suggestionLimit: 12).first??.suggestions ?? []
    }

    /// Words that complete a partial word: learned words first, then the spell checker's suggestions for it
    /// that start with it. Android's spell checker has no completion dictionary, so the list is shorter than
    /// iOS's.
    @discardableResult
    open func completions(forPartialWordRange range: NSRange, in string: String, language: String) -> [String]? {
        let ns = string as NSString
        guard range.location != NSNotFound, range.length > 0, range.location + range.length <= ns.length else { return [] }
        let partial = ns.substring(with: range)
        let lower = partial.lowercased()
        var out: [String] = []
        func add(_ word: String) {
            guard word.lowercased().hasPrefix(lower), word.count > partial.count, !out.contains(word) else { return }
            out.append(word)
        }
        for word in _SpellChecking.learnedWords.sorted() { add(word) }
        if let tag = _SpellChecking.tag(for: language) {
            for word in _SpellChecking.check([partial], language: tag, suggestionLimit: 20).first??.suggestions ?? [] {
                // Keep the partial word's own letters (its capitals) in front.
                add(partial + word.dropFirst(partial.count))
            }
        }
        return out
    }

    // MARK: Learning and ignoring

    open func ignoreWord(_ wordToIgnore: String) {
        guard !_ignoredWords.contains(wordToIgnore) else { return }
        _ignoredWords.append(wordToIgnore)
    }

    /// Nil until a word is ignored, as on iOS.
    open var ignoredWords: [String]? {
        get { _ignoredWords.isEmpty ? nil : _ignoredWords }
        set { _ignoredWords = newValue ?? [] }
    }

    open class func learnWord(_ word: String) {
        guard !word.isEmpty else { return }
        _SpellChecking.learnedWords.insert(word)
        _SpellChecking.saveLearnedWords()
    }

    open class func unlearnWord(_ word: String) {
        guard _SpellChecking.learnedWords.remove(word) != nil else { return }
        _SpellChecking.saveLearnedWords()
    }

    @discardableResult
    open class func hasLearnedWord(_ word: String) -> Bool {
        _SpellChecking.learnedWords.contains(word) || _SpellChecking.learnedWords.contains(word.lowercased())
    }

    // MARK: Grammar

    /// Android's spell checker doesn't check grammar: the ranges are kept and nothing comes of them.
    open func ignoreGrammarRange(_ grammarRange: NSRange, inSentence sentence: String) {
        _ignoredGrammar.append((sentence, grammarRange))
    }

    /// There's no grammar checker: the handler gets no results, on the next turn of the main queue.
    open func requestGrammarChecking(of stringToCheck: String, range: NSRange, waitForAllResults: Bool,
                                     completionHandler: (([NSTextCheckingResult]) -> Void)? = nil) {
        guard let completionHandler else { return }
        DispatchQueue.main.async { completionHandler([]) }
    }

    // MARK: @generated stubs begin UITextChecker
    // MARK: @generated stubs end
}

/// The spell checker's cache and the learned words UITextChecker and the text controls' squiggles share.
@MainActor enum _SpellChecking {
    /// Answers per language tag and word. Cleared when it grows past `cacheLimit` words for a language.
    static var cache: [String: [String: SpellCheckResult]] = [:] { didSet { cacheVersion &+= 1 } }
    static let cacheLimit = 4000
    /// Words whose answer came without suggestions; asked again when guesses are wanted.
    static var cachedWithLimit: [String: [String: Int]] = [:]

    /// iOS's `en_US` from Android's `en-US`.
    static func iosLanguage(_ tag: String) -> String { tag.replacingOccurrences(of: "-", with: "_") }

    /// The BCP 47 tag for an iOS language (`en_US`, `en`), or nil when the spell checker lists its languages
    /// and none shares its language code.
    static func tag(for language: String) -> String? {
        tag(for: language, in: checkerLanguages)
    }

    private static func tag(for language: String, in available: [String]) -> String? {
        let tag = language.replacingOccurrences(of: "_", with: "-")
        guard !tag.isEmpty else { return nil }
        guard !available.isEmpty else { return tag }
        let code = tag.split(separator: "-").first.map { $0.lowercased() } ?? ""
        if available.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) { return tag }
        return available.contains { $0.split(separator: "-").first?.lowercased() == code } ? tag : nil
    }

    /// The language the text controls check in: the input method's (read when the keyboard comes up, see
    /// `_InputModes`), else the app's preferred one.
    static var currentLanguage: String {
        _InputModes.currentLanguage ?? Locale.preferredLanguages.first ?? "en-US"
    }

    /// The tag the text controls check in, without waiting for the spell checker: until its languages are known,
    /// the keyboard's language as it is (`_TextSpelling.languageDidChange` follows when that turns out wrong).
    static var textControlLanguage: String {
        let language = currentLanguage
        return tag(for: language, in: knownCheckerLanguages ?? []) ?? language
    }

    /// The spell checker's languages, for UITextChecker, which has to answer at once: the first time, this waits.
    static var checkerLanguages: [String] {
        guard let service = TextServices.current else { return [] }
        if let c = languagesCache, c.service === service, c.languages != nil, let known = knownCheckerLanguages { return known }
        let languages = service.spellCheckerLanguages
        languagesCache = LanguagesCache(service: service, languages: languages, time: ProcessInfo.processInfo.systemUptime)
        return languages
    }

    /// The spell checker's languages if they were read before. The text controls look them up on every layout and
    /// asking Android is a call to another process, so they're asked for at most every few seconds, off the main
    /// thread: editing never waits for a busy system.
    private static var knownCheckerLanguages: [String]? {
        guard let service = TextServices.current else { return [] }
        let now = ProcessInfo.processInfo.systemUptime
        if languagesCache?.service !== service { languagesCache = LanguagesCache(service: service) }
        if languagesCache?.time.map({ now - $0 >= languagesLifetime }) ?? true {
            languagesCache?.time = now
            nonisolated(unsafe) let reader = service
            languagesQueue.async {
                let languages = reader.spellCheckerLanguages
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let c = languagesCache, c.service === reader, c.languages != languages else { return }
                        languagesCache?.languages = languages
                        _TextSpelling.languageDidChange()
                    }
                }
            }
        }
        return languagesCache?.languages
    }
    private struct LanguagesCache {
        /// Weak: the service holds its activity, so keeping it would keep an activity that's gone.
        weak var service: AnyObject?
        /// Nil until the first answer.
        var languages: [String]?
        /// When they were last asked for.
        var time: TimeInterval?
    }
    private static var languagesCache: LanguagesCache?
    private static let languagesQueue = DispatchQueue(label: "UIKit.spell-checker-languages")
    /// How long the languages are used without asking again (tests shorten it).
    static var languagesLifetime: TimeInterval = 5

    /// Counts changes to the cache, so the text controls can tell when their underlines may have changed.
    private(set) static var cacheVersion = 0

    /// The answers for `words` (nil for a word the checker didn't answer), asking the checker only about
    /// words it hasn't answered with at least `suggestionLimit` suggestions asked for.
    static func check(_ words: [String], language: String, suggestionLimit: Int = 5) -> [SpellCheckResult?] {
        var known = cache[language] ?? [:]
        var limits = cachedWithLimit[language] ?? [:]
        var missing: [String] = []
        for w in words where (known[w] == nil || (limits[w] ?? 0) < suggestionLimit && known[w]!.isMisspelled) && !missing.contains(w) {
            missing.append(w)
        }
        if !missing.isEmpty, let service = TextServices.current,
           let answers = service.checkSpelling(missing, language: language, suggestionLimit: suggestionLimit),
           answers.count == missing.count {
            if known.count + missing.count > cacheLimit { known = [:]; limits = [:] }
            for (w, a) in zip(missing, answers) {
                known[w] = a
                limits[w] = suggestionLimit
            }
            cache[language] = known
            cachedWithLimit[language] = limits
        }
        return words.map { known[$0] }
    }

    /// The cached answer for a word, if it's right or was asked for with the edit menu's suggestions.
    static func cachedWithSuggestions(_ word: String, language: String) -> SpellCheckResult? {
        guard let known = cache[language]?[word],
              !known.isMisspelled || (cachedWithLimit[language]?[word] ?? 0) >= menuSuggestions else { return nil }
        return known
    }

    static func storeWithSuggestions(_ word: String, _ answer: SpellCheckResult, language: String) {
        guard cachedWithSuggestions(word, language: language) == nil else { return }
        if (cache[language]?.count ?? 0) >= cacheLimit { cache[language] = [:]; cachedWithLimit[language] = [:] }
        cache[language, default: [:]][word] = answer
        cachedWithLimit[language, default: [:]][word] = menuSuggestions
    }

    /// The cached answer for a word, without asking the checker.
    static func cached(_ word: String, language: String) -> SpellCheckResult? { cache[language]?[word] }

    // MARK: Learned words

    private static var file: URL { _SystemEnvironment.directory.appendingPathComponent("learned-words.json") }

    static var learnedWords: Set<String> = {
        guard let data = try? Data(contentsOf: file), let words = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(words)
    }()

    static func saveLearnedWords() {
        guard let data = try? JSONEncoder().encode(learnedWords.sorted()) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

/// Word boundaries for spell checking: runs of letters, digits and marks, with apostrophes and hyphens inside
/// a word (`don't`, `e-mail`) kept in it.
enum _Words {
    static func ranges(in string: NSString, within range: NSRange) -> [NSRange] {
        let lo = max(0, range.location), hi = min(string.length, range.location + range.length)
        guard hi > lo else { return [] }
        let s = string.substring(with: NSRange(location: lo, length: hi - lo))
        var out: [NSRange] = []
        var offset = lo
        var start: Int?
        var pendingJoiner: Int?
        for c in s {
            let n = c.utf16.count
            if isWordCharacter(c) {
                if start == nil { start = offset }
                pendingJoiner = nil
            } else if start != nil, pendingJoiner == nil, isJoiner(c) {
                pendingJoiner = offset
            } else if let s0 = start {
                let end = pendingJoiner ?? offset
                out.append(NSRange(location: s0, length: end - s0))
                start = nil
                pendingJoiner = nil
            }
            offset += n
        }
        if let s0 = start {
            let end = pendingJoiner ?? offset
            out.append(NSRange(location: s0, length: end - s0))
        }
        return out
    }

    static func isWordCharacter(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c.unicodeScalars.first?.properties.generalCategory == .nonspacingMark
    }

    static func isJoiner(_ c: Character) -> Bool { c == "'" || c == "\u{2019}" || c == "-" }
}
