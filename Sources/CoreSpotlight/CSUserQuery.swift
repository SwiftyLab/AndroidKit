// CSUserQuery: what the user typed, matched word by word against the items' text, with suggestions to complete the
// last word. Ranking counts where the words matched (titles weigh most) and how often the user picked the item.

import Foundation

/// A completion of what the user typed, from the indexed items' titles and keywords.
open class CSSuggestion: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    /// Where a suggestion came from.
    public enum SuggestionKind: Int, Sendable, Equatable, Hashable {
        case none = 0
        case custom = 1
        case `default` = 2
    }

    let text: String
    let score: Int
    open private(set) var suggestionKind: CSSuggestion.SuggestionKind

    init(text: String, score: Int, kind: CSSuggestion.SuggestionKind = .default) {
        self.text = text
        self.score = score
        suggestionKind = kind
        super.init()
    }

    /// The suggestion's text, its part that matches what the user typed carrying no highlight attribute here.
    public var localizedAttributedSuggestion: AttributedString { AttributedString(text) }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(text, forKey: "text")
        coder.encode(score, forKey: "score")
        coder.encode(suggestionKind.rawValue, forKey: "kind")
    }

    public required init?(coder: NSCoder) {
        guard let text = coder.decodeObject(forKey: "text") as? String else { return nil }
        self.text = text
        score = coder.decodeInteger(forKey: "score")
        suggestionKind = SuggestionKind(rawValue: coder.decodeInteger(forKey: "kind")) ?? .default
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    /// Orders suggestions by their text.
    open func compare(_ other: CSSuggestion) -> ComparisonResult {
        text.localizedStandardCompare(other.text)
    }

    /// Orders suggestions by rank: `.orderedDescending` when this one is the better.
    open func compare(byRank other: CSSuggestion) -> ComparisonResult {
        score == other.score ? .orderedSame : score < other.score ? .orderedAscending : .orderedDescending
    }

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? CSSuggestion).map { $0.text == text && $0.suggestionKind == suggestionKind } ?? false
    }

    open override var hash: Int { text.hashValue }
    open override var description: String { text }
}

/// How many results and suggestions a user query returns, and how it ranks them.
open class CSUserQueryContext: CSSearchQueryContext, @unchecked Sendable {
    /// Whether results come best first; otherwise in indexing order.
    open var enableRankedResults = false
    /// Semantic matching isn't done on Android; this is recorded only.
    open var disableSemanticSearch = false
    /// At most this many results; 0 or less for all.
    open var maxResultCount = 0
    /// At most this many suggestions.
    open var maxSuggestionCount = 0
    /// At most this many ranked results (with `enableRankedResults`); the rest follow in indexing order.
    open var maxRankedResultCount = 0
    let currentSuggestion: CSSuggestion?

    public init(currentSuggestion: CSSuggestion?) {
        self.currentSuggestion = currentSuggestion
        super.init()
    }

    public override init() {
        currentSuggestion = nil
        super.init()
    }

    public required init?(coder: NSCoder) {
        currentSuggestion = coder.decodeObject(forKey: "currentSuggestion") as? CSSuggestion
        enableRankedResults = coder.decodeBool(forKey: "enableRankedResults")
        disableSemanticSearch = coder.decodeBool(forKey: "disableSemanticSearch")
        maxResultCount = coder.decodeInteger(forKey: "maxResultCount")
        maxSuggestionCount = coder.decodeInteger(forKey: "maxSuggestionCount")
        maxRankedResultCount = coder.decodeInteger(forKey: "maxRankedResultCount")
        super.init(coder: coder)
    }

    open override func encode(with coder: NSCoder) {
        super.encode(with: coder)
        coder.encode(currentSuggestion, forKey: "currentSuggestion")
        coder.encode(enableRankedResults, forKey: "enableRankedResults")
        coder.encode(disableSemanticSearch, forKey: "disableSemanticSearch")
        coder.encode(maxResultCount, forKey: "maxResultCount")
        coder.encode(maxSuggestionCount, forKey: "maxSuggestionCount")
        coder.encode(maxRankedResultCount, forKey: "maxRankedResultCount")
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = CSUserQueryContext(currentSuggestion: currentSuggestion)
        copy.fetchAttributes = fetchAttributes
        copy.filterQueries = filterQueries
        copy.keyboardLanguage = keyboardLanguage
        copy.enableRankedResults = enableRankedResults
        copy.disableSemanticSearch = disableSemanticSearch
        copy.maxResultCount = maxResultCount
        copy.maxSuggestionCount = maxSuggestionCount
        copy.maxRankedResultCount = maxRankedResultCount
        return copy
    }
}

/// A search for what the user typed. Each word must start a word of the item's text (any case and accents).
/// `start()` reports suggestions to `foundSuggestionsHandler` and items to `foundItemsHandler`; `responses`,
/// `suggestions` and `results` deliver them as async sequences.
open class CSUserQuery: CSSearchQuery, @unchecked Sendable {
    let userQueryString: String
    let userContext: CSUserQueryContext
    private let countLock = NSLock()
    private var _foundSuggestionCount = 0

    /// Called with the suggestions found.
    open var foundSuggestionsHandler: (([CSSuggestion]) -> Void)?
    /// How many suggestions the query has found so far.
    open var foundSuggestionCount: Int { countLock.withLock { _foundSuggestionCount } }

    public init(userQueryString: String?, userQueryContext: CSUserQueryContext?) {
        // With a current suggestion, the search is for the suggestion's text.
        let text = userQueryContext?.currentSuggestion?.text ?? userQueryString ?? ""
        self.userQueryString = text
        userContext = (userQueryContext?.copy() as? CSUserQueryContext) ?? CSUserQueryContext()
        super.init(queryString: "true", queryContext: userContext)
    }

    /// Runs the search: suggestions go to `foundSuggestionsHandler`, items to `foundItemsHandler`.
    open override func start() { super.start() }

    /// Stops the search; its completion handler gets `CSSearchQueryError.Code.cancelled`.
    open override func cancel() { super.cancel() }

    /// Prepares the index for queries. Nothing to prepare on Android.
    open class func prepare() {}

    /// Prepares the index for queries in these protection classes. Nothing to prepare on Android.
    open class func prepareProtectionClasses(_ protectionClasses: [FileProtectionType]) {}

    override func reportExtras() {
        let suggestions = (try? evaluateSuggestions()) ?? []
        countLock.withLock { _foundSuggestionCount = suggestions.count }
        if !suggestions.isEmpty { foundSuggestionsHandler?(suggestions) }
    }

    /// The user picked or looked at an item: it ranks higher in later queries when picked.
    open func userEngaged(
        _ item: CSUserQuery.Item, visibleItems: [CSUserQuery.Item], interaction: CSUserQuery.UserInteractionKind
    ) {
        if interaction == .select { SpotlightStore.shared.engage(item.id) }
    }

    /// The user picked or looked at a suggestion. Recorded only.
    open func userEngaged(
        _ suggestion: CSUserQuery.Suggestion, visibleSuggestions: [CSUserQuery.Suggestion],
        interaction: CSUserQuery.UserInteractionKind
    ) {}

    // MARK: Matching

    /// The words of what the user typed, folded for matching.
    private var terms: [String] {
        SpotlightQuery.words(SpotlightQuery.fold(userQueryString, ["c", "d"]))
    }

    private func texts(of item: CSSearchableItem) -> [(text: String, weight: Int)] {
        let set = item.attributeSet
        var texts: [(String, Int)] = []
        for (name, value) in set.attributes {
            let weight = ["title", "displayName"].contains(name) ? 4
                : ["keywords", "alternateNames", "contentDescription"].contains(name) ? 2 : 1
            let strings = (value as? [String]) ?? (value as? String).map { [$0] } ?? []
            texts += strings.map { (SpotlightQuery.fold($0, ["c", "d"]), weight) }
        }
        for value in set.customValues.values {
            guard let string = value as? NSString else { continue }
            texts.append((SpotlightQuery.fold(String(describing: string), ["c", "d"]), 1))
        }
        return texts
    }

    /// The item's score: what each term matched, weighted, plus how often the user picked it; nil when a term
    /// matches nothing.
    private func score(_ item: CSSearchableItem, engagement: Int) -> Int? {
        let texts = texts(of: item).map { (words: SpotlightQuery.words($0.text), weight: $0.weight) }
        var total = 0
        for term in terms {
            let best = texts.filter { $0.words.contains { $0.hasPrefix(term) } }.map(\.weight).max()
            guard let best else { return nil }
            total += best
        }
        return total * 10 + engagement + (item.attributeSet.rankingHint?.intValue ?? 0)
    }

    private func matches() throws -> [(item: CSSearchableItem, score: Int)] {
        guard !terms.isEmpty else { return [] }
        let filters = try context.filterQueries.map(parsedQuery)
        return SpotlightStore.shared.snapshot(protectionClasses: protectionClasses).compactMap { entry in
            let item = entry.record.item
            guard filters.allSatisfy({ $0.matches(item) }), let score = score(item, engagement: entry.engagement)
            else { return nil }
            return (item, score)
        }
    }

    override func evaluate() throws -> [CSSearchableItem] {
        let found = try matches()
        var results: [CSSearchableItem]
        if userContext.enableRankedResults {
            let ranked = rankedResults(found.map { ($0.item, $0.score) })
            let limit = userContext.maxRankedResultCount
            if limit > 0, ranked.count > limit {
                let top = Set(ranked.prefix(limit).map(\.uniqueIdentifier))
                let rest = found.filter { !top.contains($0.item.uniqueIdentifier) }
                    .map { result(for: $0.item, rank: 0) }
                results = Array(ranked.prefix(limit)) + rest
            } else {
                results = ranked
            }
        } else {
            results = found.map { result(for: $0.item, rank: $0.score) }
        }
        if userContext.maxResultCount > 0 { results = Array(results.prefix(userContext.maxResultCount)) }
        return results
    }

    /// Titles, display names and keywords of the matching items with a word that starts with the last term.
    func evaluateSuggestions() throws -> [CSSuggestion] {
        guard userContext.maxSuggestionCount > 0, let last = terms.last else { return [] }
        var scores: [String: Int] = [:]
        for (item, score) in try matches() {
            let set = item.attributeSet
            let candidates = [set.title, set.displayName].compactMap { $0 } + (set.keywords ?? [])
            for candidate in candidates {
                let words = SpotlightQuery.words(SpotlightQuery.fold(candidate, ["c", "d"]))
                guard words.contains(where: { $0.hasPrefix(last) }) else { continue }
                scores[candidate] = Swift.max(scores[candidate] ?? 0, score)
            }
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(userContext.maxSuggestionCount)
            .map { CSSuggestion(text: $0.key, score: $0.value) }
    }

    // MARK: Async sequences

    /// How the user engaged with a result or suggestion.
    public enum UserInteractionKind: Int, Sendable, Equatable, Hashable {
        case select = 0
        case focus = 1

        public static var `default`: CSUserQuery.UserInteractionKind { .select }
    }

    /// An item result, identified by its unique identifier.
    public struct Item: Identifiable, Hashable, Comparable, @unchecked Sendable {
        public typealias ID = String
        public var item: CSSearchableItem
        public var id: String { item.uniqueIdentifier }

        init(item: CSSearchableItem) { self.item = item }

        public static func < (lhs: CSUserQuery.Item, rhs: CSUserQuery.Item) -> Bool {
            lhs.item.compare(byRank: rhs.item) == .orderedAscending
        }

        public static func > (lhs: CSUserQuery.Item, rhs: CSUserQuery.Item) -> Bool {
            lhs.item.compare(byRank: rhs.item) == .orderedDescending
        }

        public static func == (lhs: CSUserQuery.Item, rhs: CSUserQuery.Item) -> Bool { lhs.id == rhs.id }
        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    /// A suggestion result, identified by its text.
    public struct Suggestion: Identifiable, Hashable, Comparable, @unchecked Sendable {
        public typealias ID = String
        public var suggestion: CSSuggestion
        public var id: String { suggestion.text }

        init(suggestion: CSSuggestion) { self.suggestion = suggestion }

        public static func < (lhs: CSUserQuery.Suggestion, rhs: CSUserQuery.Suggestion) -> Bool {
            lhs.suggestion.compare(byRank: rhs.suggestion) == .orderedAscending
        }

        public static func > (lhs: CSUserQuery.Suggestion, rhs: CSUserQuery.Suggestion) -> Bool {
            lhs.suggestion.compare(byRank: rhs.suggestion) == .orderedDescending
        }

        public static func == (lhs: CSUserQuery.Suggestion, rhs: CSUserQuery.Suggestion) -> Bool {
            lhs.id == rhs.id
        }

        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    /// The suggestions and then the items of a user query.
    public struct Responses: AsyncSequence, @unchecked Sendable {
        public typealias Element = CSUserQuery.Responses.Response
        public typealias AsyncIterator = CSUserQuery.Responses.Iterator
        let query: CSUserQuery

        public enum Response: Identifiable, Hashable, @unchecked Sendable {
            public typealias ID = String
            case item(CSUserQuery.Item)
            case suggestion(CSUserQuery.Suggestion)

            public var id: String {
                switch self {
                case .item(let item): return "item:" + item.id
                case .suggestion(let suggestion): return "suggestion:" + suggestion.id
                }
            }

            public static func == (a: CSUserQuery.Responses.Response, b: CSUserQuery.Responses.Response) -> Bool {
                a.id == b.id
            }

            public func hash(into hasher: inout Hasher) { hasher.combine(id) }
        }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CSUserQuery.Responses.Element
            let query: CSUserQuery
            var pending: [CSUserQuery.Responses.Response]?

            public mutating func next() async throws -> CSUserQuery.Responses.Element? {
                if query.isCancelled { throw CSSearchQueryError(.cancelled) }
                if pending == nil {
                    pending = try query.evaluateSuggestions().map { .suggestion(Suggestion(suggestion: $0)) }
                        + query.evaluate().map { .item(Item(item: $0)) }
                }
                guard let next = pending?.first else { return nil }
                pending?.removeFirst()
                return next
            }
        }

        public func makeAsyncIterator() -> CSUserQuery.Responses.Iterator { Iterator(query: query) }
    }

    /// The suggestions of a user query.
    public struct Suggestions: AsyncSequence, @unchecked Sendable {
        public typealias Element = CSUserQuery.Suggestion
        public typealias AsyncIterator = CSUserQuery.Suggestions.Iterator
        let query: CSUserQuery

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CSUserQuery.Suggestions.Element
            let query: CSUserQuery
            var pending: [CSSuggestion]?

            public mutating func next() async throws -> CSUserQuery.Suggestions.Element? {
                if query.isCancelled { throw CSSearchQueryError(.cancelled) }
                if pending == nil { pending = try query.evaluateSuggestions() }
                guard let next = pending?.first else { return nil }
                pending?.removeFirst()
                return Suggestion(suggestion: next)
            }
        }

        public func makeAsyncIterator() -> CSUserQuery.Suggestions.Iterator { Iterator(query: query) }
    }

    /// The query's suggestions, then its items.
    public var responses: CSUserQuery.Responses { Responses(query: self) }
    /// The query's suggestions.
    public var suggestions: CSUserQuery.Suggestions { Suggestions(query: self) }
}
