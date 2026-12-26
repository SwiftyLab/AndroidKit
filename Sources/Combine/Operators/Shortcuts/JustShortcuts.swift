// Just's own versions of the operators. Each works on the one value straight away and returns the simplest publisher
// of the result (`Just`, `Optional.Publisher`, `Result.Publisher` or a sequence), so the closures needn't escape.

extension Just {
    /// Whether the value satisfies `predicate`.
    public func allSatisfy(_ predicate: (Output) -> Bool) -> Just<Bool> { Just<Bool>(predicate(output)) }

    /// Whether the value satisfies a predicate that may throw; a thrown error becomes the failure.
    public func tryAllSatisfy(_ predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        Result<Bool, Error>.Publisher(Result { try predicate(output) })
    }

    /// The value followed by `elements`.
    public func append(_ elements: Output...) -> Publishers.Sequence<[Output], Failure> {
        Publishers.Sequence(sequence: [output] + elements)
    }

    /// The value followed by the elements of `elements`.
    public func append<S: Sequence>(_ elements: S) -> Publishers.Sequence<[Output], Failure> where S.Element == Output {
        Publishers.Sequence(sequence: [output] + elements)
    }

    /// `elements` followed by the value.
    public func prepend(_ elements: Output...) -> Publishers.Sequence<[Output], Failure> {
        Publishers.Sequence(sequence: elements + [output])
    }

    /// The elements of `elements` followed by the value.
    public func prepend<S: Sequence>(_ elements: S) -> Publishers.Sequence<[Output], Failure> where S.Element == Output {
        Publishers.Sequence(sequence: Array(elements) + [output])
    }

    /// The value in a one-element array.
    public func collect() -> Just<[Output]> { Just<[Output]>([output]) }

    /// The transformed value, or nothing if `transform` returns nil.
    public func compactMap<T>(_ transform: (Output) -> T?) -> Optional<T>.Publisher {
        Optional<T>.Publisher(transform(output))
    }

    /// Whether the value satisfies `predicate`.
    public func contains(where predicate: (Output) -> Bool) -> Just<Bool> { Just<Bool>(predicate(output)) }

    /// Whether the value satisfies a predicate that may throw; a thrown error becomes the failure.
    public func tryContains(where predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        Result<Bool, Error>.Publisher(Result { try predicate(output) })
    }

    /// 1, the number of values.
    public func count() -> Just<Int> { Just<Int>(1) }

    /// Nothing if the value satisfies `predicate`, else the value.
    public func drop(while predicate: (Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(predicate(output) ? nil : output)
    }

    /// The value if `count` is 0, else nothing.
    public func dropFirst(_ count: Int = 1) -> Optional<Output>.Publisher {
        precondition(count >= 0, "dropFirst(_:) needs a count of at least 0")
        return Optional<Output>.Publisher(count > 0 ? nil : output)
    }

    /// The value if it satisfies `isIncluded`, else nothing.
    public func filter(_ isIncluded: (Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(isIncluded(output) ? output : nil)
    }

    /// This publisher: its value is the first.
    public func first() -> Just<Output> { self }

    /// The value if it satisfies `predicate`, else nothing.
    public func first(where predicate: (Output) -> Bool) -> Optional<Output>.Publisher { filter(predicate) }

    /// This publisher: its value is the last.
    public func last() -> Just<Output> { self }

    /// The value if it satisfies `predicate`, else nothing.
    public func last(where predicate: (Output) -> Bool) -> Optional<Output>.Publisher { filter(predicate) }

    /// A publisher that finishes without the value.
    public func ignoreOutput() -> Empty<Output, Failure> { Empty() }

    /// The transformed value.
    public func map<T>(_ transform: (Output) -> T) -> Just<T> { Just<T>(transform(output)) }

    /// The value transformed by a closure that may throw; a thrown error becomes the failure.
    public func tryMap<T>(_ transform: (Output) throws -> T) -> Result<T, Error>.Publisher {
        Result<T, Error>.Publisher(Result { try transform(output) })
    }

    /// The value, as a publisher that could fail with `E`. `Just` never fails, so `transform` isn't called.
    public func mapError<E: Error>(_ transform: (Failure) -> E) -> Result<Output, E>.Publisher {
        Result<Output, E>.Publisher(Result<Output, E>.success(output))
    }

    /// The value, as a publisher that could fail with `E`.
    public func setFailureType<E: Error>(to failureType: E.Type) -> Result<Output, E>.Publisher {
        Result<Output, E>.Publisher(Result<Output, E>.success(output))
    }

    /// This publisher: one value is its own maximum.
    public func max(by areInIncreasingOrder: (Output, Output) -> Bool) -> Just<Output> { self }

    /// This publisher: one value is its own minimum.
    public func min(by areInIncreasingOrder: (Output, Output) -> Bool) -> Just<Output> { self }

    /// The value if `index` is 0, else nothing.
    public func output(at index: Int) -> Optional<Output>.Publisher {
        precondition(index >= 0, "Positions start at 0")
        return Optional<Output>.Publisher(index == 0 ? output : nil)
    }

    /// The value if `range` includes position 0, else nothing.
    public func output<R: RangeExpression>(in range: R) -> Optional<Output>.Publisher where R.Bound == Int {
        let positions = range.relative(to: 0..<Int.max)
        precondition(positions.lowerBound >= 0, "Positions start at 0")
        return Optional<Output>.Publisher(positions.contains(0) ? output : nil)
    }

    /// The value if `maxLength` is more than 0, else nothing.
    public func prefix(_ maxLength: Int) -> Optional<Output>.Publisher {
        precondition(maxLength >= 0, "prefix(_:) needs a length of at least 0")
        return Optional<Output>.Publisher(maxLength > 0 ? output : nil)
    }

    /// The value if it satisfies `predicate`, else nothing.
    public func prefix(while predicate: (Output) -> Bool) -> Optional<Output>.Publisher { filter(predicate) }

    /// `nextPartialResult` applied to `initialResult` and the value.
    public func reduce<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Result<T, Failure>.Publisher {
        Result<T, Failure>.Publisher(Result<T, Failure>.success(nextPartialResult(initialResult, output)))
    }

    /// `nextPartialResult` applied to `initialResult` and the value; a thrown error becomes the failure.
    public func tryReduce<T>(_ initialResult: T, _ nextPartialResult: (T, Output) throws -> T) -> Result<T, Error>.Publisher {
        Result<T, Error>.Publisher(Result { try nextPartialResult(initialResult, output) })
    }

    /// `nextPartialResult` applied to `initialResult` and the value: the only step of the scan.
    public func scan<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Result<T, Failure>.Publisher {
        reduce(initialResult, nextPartialResult)
    }

    /// `nextPartialResult` applied to `initialResult` and the value; a thrown error becomes the failure.
    public func tryScan<T>(_ initialResult: T, _ nextPartialResult: (T, Output) throws -> T) -> Result<T, Error>.Publisher {
        tryReduce(initialResult, nextPartialResult)
    }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates(by predicate: (Output, Output) -> Bool) -> Just<Output> { self }

    /// The value, as a publisher that could fail: one value has no duplicates, so `predicate` isn't called.
    public func tryRemoveDuplicates(by predicate: (Output, Output) throws -> Bool) -> Result<Output, Error>.Publisher {
        Result<Output, Error>.Publisher(Result<Output, Error>.success(output))
    }

    /// This publisher: it's never empty.
    public func replaceEmpty(with output: Output) -> Just<Output> { self }

    /// This publisher: it never fails.
    public func replaceError(with output: Output) -> Just<Output> { self }

    /// This publisher: it never fails, so there's nothing to retry.
    public func retry(_ times: Int) -> Just<Output> { self }
}

extension Just where Output: Equatable {
    /// Whether the value equals `output`.
    public func contains(_ output: Output) -> Just<Bool> { Just<Bool>(self.output == output) }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates() -> Just<Output> { self }
}

extension Just where Output: Comparable {
    /// This publisher: one value is its own minimum.
    public func min() -> Just<Output> { self }

    /// This publisher: one value is its own maximum.
    public func max() -> Just<Output> { self }
}
