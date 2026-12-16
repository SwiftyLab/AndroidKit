// The system's text services: the spell checker behind UITextChecker and the squiggles under misspelled
// words, and the input method's languages behind UITextInputMode. Additive: a platform that has them conforms
// to `TextServicesProviding` (NDKPlatform does, through AndroidJNIServices' `JNITextServices`, which talks to
// Android's spell checker service through a small Java bridge).

/// What the spell checker says about one word.
public struct SpellCheckResult: Equatable, Sendable {
    /// The checker thinks it's a typo.
    public var isMisspelled: Bool
    /// Its corrections, most likely first (empty when it has none, or the word is spelled right).
    public var suggestions: [String]

    public init(isMisspelled: Bool, suggestions: [String] = []) {
        self.isMisspelled = isMisspelled
        self.suggestions = suggestions
    }
}

public protocol TextServicesService: AnyObject {
    /// The languages the system spell checker has dictionaries for, as BCP 47 tags (`en-US`).
    var spellCheckerLanguages: [String] { get }

    /// Checks each word in `language` (a BCP 47 tag), asking for up to `suggestionLimit` corrections per
    /// word. Blocks until the checker answers; nil when there's no spell checker or it didn't answer in time.
    func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]?

    /// The current input method's language (BCP 47) and the languages of all its enabled subtypes, current
    /// first. Empty when the system doesn't say.
    func inputLanguages() -> [String]
}

/// A platform with text services.
public protocol TextServicesProviding: AnyObject {
    var textServices: (any TextServicesService)? { get }
}

/// Text services that take precedence over the platform's, e.g. a fake in tests.
public enum TextServices {
    nonisolated(unsafe) public static var override: (any TextServicesService)?

    /// The override, else the current platform's.
    public static var current: (any TextServicesService)? {
        override ?? (Platforms.current as? any TextServicesProviding)?.textServices
    }
}

/// Text services for tests: a word list stands in for the dictionary, and the input languages are settable.
public final class HeadlessTextServices: TextServicesService {
    /// Words spelled right (compared without case).
    public var dictionary: Set<String>
    public var spellCheckerLanguages: [String]
    public var languages: [String]
    /// What `checkSpelling` was asked, in order.
    public private(set) var spellCheckRequests: [[String]] = []
    /// Makes the checker unavailable (it answers nil), as without a spell checker service.
    public var isAvailable = true

    public init(dictionary: Set<String> = [], spellCheckerLanguages: [String] = ["en-US"], languages: [String] = ["en-US"]) {
        self.dictionary = Set(dictionary.map { $0.lowercased() })
        self.spellCheckerLanguages = spellCheckerLanguages
        self.languages = languages
    }

    public func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]? {
        spellCheckRequests.append(words)
        guard isAvailable else { return nil }
        return words.map { word in
            if dictionary.contains(word.lowercased()) { return SpellCheckResult(isMisspelled: false) }
            // Suggestions: dictionary words one edit away, alphabetically.
            let close = dictionary.filter { Self.isOneEditApart(word.lowercased(), $0) }.sorted()
            return SpellCheckResult(isMisspelled: true, suggestions: Array(close.prefix(suggestionLimit)))
        }
    }

    public func inputLanguages() -> [String] { languages }

    static func isOneEditApart(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        if x == y { return false }
        if x.count == y.count {
            let diffs = zip(x, y).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)
            if diffs.count == 1 { return true }
            // A swap of two neighbours.
            return diffs.count == 2 && diffs[1] == diffs[0] + 1 && x[diffs[0]] == y[diffs[1]] && x[diffs[1]] == y[diffs[0]]
        }
        guard abs(x.count - y.count) == 1 else { return false }
        let (long, short) = x.count > y.count ? (x, y) : (y, x)
        var i = 0, j = 0, skipped = false
        while i < long.count, j < short.count {
            if long[i] == short[j] { i += 1; j += 1 } else if skipped { return false } else { skipped = true; i += 1 }
        }
        return true
    }
}
