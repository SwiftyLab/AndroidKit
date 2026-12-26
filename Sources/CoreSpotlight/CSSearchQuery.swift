// CSSearchQuery over the app's index: the query string is parsed (see QueryLanguage.swift) and matched against
// every item that hasn't expired. Results carry the attributes the context asks for.

import Foundation

/// What a query fetches and how it filters.
open class CSSearchQueryContext: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    /// The attributes results carry; the others are left out of their attribute sets.
    open var fetchAttributes: [String] = []
    /// More queries every result must also match.
    open var filterQueries: [String] = []
    /// The language of the keyboard the user typed the query with. Recorded only.
    open var keyboardLanguage: String?

    public override init() { super.init() }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(fetchAttributes, forKey: "fetchAttributes")
        coder.encode(filterQueries, forKey: "filterQueries")
        coder.encode(keyboardLanguage, forKey: "keyboardLanguage")
    }

    public required init?(coder: NSCoder) {
        fetchAttributes = coder.decodeObject(forKey: "fetchAttributes") as? [String] ?? []
        filterQueries = coder.decodeObject(forKey: "filterQueries") as? [String] ?? []
        keyboardLanguage = coder.decodeObject(forKey: "keyboardLanguage") as? String
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CSSearchQueryContext()
        copy.fetchAttributes = fetchAttributes
        copy.filterQueries = filterQueries
        copy.keyboardLanguage = keyboardLanguage
        return copy
    }
}

/// A query of the app's index. `start()` reports results to `foundItemsHandler` and then `completionHandler`, on a
/// background queue; `results` delivers them as an async sequence.
open class CSSearchQuery: NSObject, @unchecked Sendable {
    let queryString: String
    let context: CSSearchQueryContext
    private let lock = NSLock()
    private var started = false
    private var _isCancelled = false
    private var _foundItemCount = 0

    /// Whether `cancel()` was called.
    open var isCancelled: Bool { lock.withLock { _isCancelled } }
    /// How many items the query has found so far.
    open var foundItemCount: Int { lock.withLock { _foundItemCount } }
    /// Called with each batch of results.
    open var foundItemsHandler: (([CSSearchableItem]) -> Void)?
    /// Called once the query finishes, with an error when it failed or was cancelled.
    open var completionHandler: (((any Error)?) -> Void)?
    /// Only items indexed with these protection classes match; all items when empty.
    open var protectionClasses: [FileProtectionType] = []

    public init(queryString: String, queryContext: CSSearchQueryContext?) {
        self.queryString = queryString
        context = (queryContext?.copy() as? CSSearchQueryContext) ?? CSSearchQueryContext()
        super.init()
    }

    @available(iOS, introduced: 10.0, deprecated: 16.0, message: "Use initWithQueryString:queryContext instead")
    public convenience init(queryString: String, attributes: [String]?) {
        let context = CSSearchQueryContext()
        context.fetchAttributes = attributes ?? []
        self.init(queryString: queryString, queryContext: context)
    }

    /// Runs the query once. Calling it again does nothing.
    open func start() {
        let first: Bool = lock.withLock {
            defer { started = true }
            return !started
        }
        guard first else { return }
        DispatchQueue.global().async { [self] in
            let outcome = Result { try evaluate() }
            let (items, error): ([CSSearchableItem], (any Error)?)
            switch outcome {
            case .success(let found): (items, error) = (found, nil)
            case .failure(let failure): (items, error) = ([], failure)
            }
            if error == nil, !isCancelled { reportExtras() }
            if !items.isEmpty, !isCancelled {
                lock.withLock { _foundItemCount = items.count }
                foundItemsHandler?(items)
            }
            completionHandler?(isCancelled ? CSSearchQueryError(.cancelled) : error)
        }
    }

    /// Reports what a subclass finds besides items, before the items.
    func reportExtras() {}

    /// Stops the query; its completion handler gets `CSSearchQueryError.Code.cancelled`.
    open func cancel() {
        lock.withLock { _isCancelled = true }
    }

    /// The matching items, best first, as copies with the fetched attributes.
    func evaluate() throws -> [CSSearchableItem] {
        let query = try parsedQuery(queryString)
        let filters = try context.filterQueries.map(parsedQuery)
        let matches = SpotlightStore.shared.snapshot(protectionClasses: protectionClasses).filter { entry in
            query.matches(entry.record.item) && filters.allSatisfy { $0.matches(entry.record.item) }
        }
        return rankedResults(matches.map { ($0.record.item, ($0.record.item.attributeSet.rankingHint?.intValue ?? 0)) })
    }

    func parsedQuery(_ string: String) throws -> SpotlightQuery {
        guard let query = SpotlightQuery.parse(string) else { throw CSSearchQueryError(.invalidQuery) }
        return query
    }

    /// Copies of the items with their scores as ranks, sorted best first (stable for equal scores).
    func rankedResults(_ scored: [(CSSearchableItem, Int)]) -> [CSSearchableItem] {
        scored.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map { result(for: $0.element.0, rank: $0.element.1) }
    }

    /// A copy of an indexed item for a result, with only the fetched attributes.
    func result(for item: CSSearchableItem, rank: Int) -> CSSearchableItem {
        let copy = item.copy() as! CSSearchableItem
        let fetched = Set(context.fetchAttributes)
        copy.attributeSet.attributes = copy.attributeSet.attributes.filter { fetched.contains($0.key) }
        copy.attributeSet.customValues = copy.attributeSet.customValues.filter { fetched.contains($0.key) }
        copy.rank = rank
        return copy
    }

    /// The results as an async sequence, which runs the query when it's iterated.
    public var results: CSSearchQuery.Results { Results(query: self) }

    /// The results of a query as an async sequence.
    public struct Results: AsyncSequence, @unchecked Sendable {
        public typealias Element = CSSearchQuery.Results.Item
        public typealias AsyncIterator = CSSearchQuery.Results.Iterator

        let query: CSSearchQuery

        /// A result: an item, identified by its unique identifier.
        public struct Item: Identifiable, Hashable, Comparable, @unchecked Sendable {
            public typealias ID = String
            public var item: CSSearchableItem
            public var id: String { item.uniqueIdentifier }

            init(item: CSSearchableItem) { self.item = item }

            /// Ordered by rank: the better match is the greater.
            public static func < (lhs: CSSearchQuery.Results.Item, rhs: CSSearchQuery.Results.Item) -> Bool {
                lhs.item.compare(byRank: rhs.item) == .orderedAscending
            }

            public static func > (lhs: CSSearchQuery.Results.Item, rhs: CSSearchQuery.Results.Item) -> Bool {
                lhs.item.compare(byRank: rhs.item) == .orderedDescending
            }

            public static func == (lhs: CSSearchQuery.Results.Item, rhs: CSSearchQuery.Results.Item) -> Bool {
                lhs.id == rhs.id
            }

            public func hash(into hasher: inout Hasher) { hasher.combine(id) }
        }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CSSearchQuery.Results.Item
            let query: CSSearchQuery
            var pending: [CSSearchableItem]?

            public mutating func next() async throws -> CSSearchQuery.Results.Item? {
                if query.isCancelled { throw CSSearchQueryError(.cancelled) }
                if pending == nil { pending = try query.evaluate() }
                guard let item = pending?.first else { return nil }
                pending?.removeFirst()
                return Item(item: item)
            }
        }

        public func makeAsyncIterator() -> CSSearchQuery.Results.Iterator { Iterator(query: query) }
    }
}
