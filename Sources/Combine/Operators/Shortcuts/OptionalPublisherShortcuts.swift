// Optional.Publisher's own versions of the operators. Each works on the value (if there is one) straight away and
// returns another optional publisher, a `Just` or an `Empty`, so the closures needn't escape.

extension Optional.Publisher {
    /// Whether the value satisfies `predicate`, or nothing if there's no value.
    public func allSatisfy(_ predicate: (Output) -> Bool) -> Optional<Bool>.Publisher {
        Optional<Bool>.Publisher(output.map(predicate))
    }

    /// The value in a one-element array, or an empty array if there's no value.
    public func collect() -> Optional<[Output]>.Publisher { Optional<[Output]>.Publisher(output.map { [$0] } ?? []) }

    /// The transformed value, or nothing if there's no value or `transform` returns nil.
    public func compactMap<T>(_ transform: (Output) -> T?) -> Optional<T>.Publisher {
        Optional<T>.Publisher(output.flatMap(transform))
    }

    /// Whether the value satisfies `predicate`, or nothing if there's no value.
    public func contains(where predicate: (Output) -> Bool) -> Optional<Bool>.Publisher {
        Optional<Bool>.Publisher(output.map(predicate))
    }

    /// Nothing if the value satisfies `predicate`, else the value.
    public func drop(while predicate: (Output) -> Bool) -> Optional<Wrapped>.Publisher {
        Optional<Wrapped>.Publisher(output.flatMap { predicate($0) ? nil : $0 })
    }

    /// The value if `count` is 0, else nothing.
    public func dropFirst(_ count: Int = 1) -> Optional<Wrapped>.Publisher {
        precondition(count >= 0, "dropFirst(_:) needs a count of at least 0")
        return Optional<Wrapped>.Publisher(count > 0 ? nil : output)
    }

    /// The value if it satisfies `isIncluded`, else nothing.
    public func filter(_ isIncluded: (Output) -> Bool) -> Optional<Wrapped>.Publisher {
        Optional<Wrapped>.Publisher(output.flatMap { isIncluded($0) ? $0 : nil })
    }

    /// This publisher: its value, if any, is the first.
    public func first() -> Optional<Wrapped>.Publisher { self }

    /// The value if it satisfies `predicate`, else nothing.
    public func first(where predicate: (Output) -> Bool) -> Optional<Wrapped>.Publisher { filter(predicate) }

    /// This publisher: its value, if any, is the last.
    public func last() -> Optional<Wrapped>.Publisher { self }

    /// The value if it satisfies `predicate`, else nothing.
    public func last(where predicate: (Output) -> Bool) -> Optional<Wrapped>.Publisher { filter(predicate) }

    /// A publisher that finishes without the value.
    public func ignoreOutput() -> Empty<Output, Failure> { Empty() }

    /// The transformed value, or nothing if there's no value.
    public func map<T>(_ transform: (Output) -> T) -> Optional<T>.Publisher { Optional<T>.Publisher(output.map(transform)) }

    /// This publisher: one value is its own maximum.
    public func max(by areInIncreasingOrder: (Output, Output) -> Bool) -> Optional<Wrapped>.Publisher { self }

    /// This publisher: one value is its own minimum.
    public func min(by areInIncreasingOrder: (Output, Output) -> Bool) -> Optional<Wrapped>.Publisher { self }

    /// The value if `index` is 0, else nothing.
    public func output(at index: Int) -> Optional<Wrapped>.Publisher {
        precondition(index >= 0, "Positions start at 0")
        return Optional<Wrapped>.Publisher(index == 0 ? output : nil)
    }

    /// The value if `range` includes position 0, else nothing.
    public func output<R: RangeExpression>(in range: R) -> Optional<Wrapped>.Publisher where R.Bound == Int {
        let positions = range.relative(to: 0..<Int.max)
        precondition(positions.lowerBound >= 0, "Positions start at 0")
        return Optional<Wrapped>.Publisher(positions.contains(0) ? output : nil)
    }

    /// The value if `maxLength` is more than 0, else nothing.
    public func prefix(_ maxLength: Int) -> Optional<Wrapped>.Publisher {
        precondition(maxLength >= 0, "prefix(_:) needs a length of at least 0")
        return Optional<Wrapped>.Publisher(maxLength > 0 ? output : nil)
    }

    /// The value if it satisfies `predicate`, else nothing.
    public func prefix(while predicate: (Output) -> Bool) -> Optional<Wrapped>.Publisher { filter(predicate) }

    /// `nextPartialResult` applied to `initialResult` and the value, or nothing if there's no value.
    public func reduce<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Optional<T>.Publisher {
        Optional<T>.Publisher(output.map { nextPartialResult(initialResult, $0) })
    }

    /// `nextPartialResult` applied to `initialResult` and the value, or nothing if there's no value.
    public func scan<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Optional<T>.Publisher {
        reduce(initialResult, nextPartialResult)
    }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates(by predicate: (Output, Output) -> Bool) -> Optional<Wrapped>.Publisher { self }

    /// The value, or `output` if there's none.
    public func replaceEmpty(with output: Output) -> Just<Wrapped> { Just(self.output ?? output) }

    /// This publisher: it never fails.
    public func replaceError(with output: Output) -> Optional<Output>.Publisher { self }

    /// This publisher: it never fails, so there's nothing to retry.
    public func retry(_ times: Int) -> Optional<Wrapped>.Publisher { self }
}

extension Optional.Publisher where Wrapped: Equatable {
    /// Whether the value equals `output`, or nothing if there's no value.
    public func contains(_ output: Output) -> Optional<Bool>.Publisher {
        Optional<Bool>.Publisher(self.output.map { $0 == output })
    }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates() -> Optional<Wrapped>.Publisher { self }
}

extension Optional.Publisher where Wrapped: Comparable {
    /// This publisher: one value is its own minimum.
    public func min() -> Optional<Wrapped>.Publisher { self }

    /// This publisher: one value is its own maximum.
    public func max() -> Optional<Wrapped>.Publisher { self }
}
