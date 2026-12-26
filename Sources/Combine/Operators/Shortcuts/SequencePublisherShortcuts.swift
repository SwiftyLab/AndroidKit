// Publishers.Sequence's own versions of the operators. Each works on the whole sequence straight away and returns
// another sequence publisher, or a `Just`, optional or result publisher of the answer, so the closures needn't escape.

extension Publishers.Sequence {
    /// Whether every element satisfies `predicate`.
    public func allSatisfy(_ predicate: (Output) -> Bool) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(Result<Bool, Failure>.success(sequence.allSatisfy(predicate)))
    }

    /// Whether every element satisfies a predicate that may throw; a thrown error becomes the failure.
    public func tryAllSatisfy(_ predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        Result<Bool, Error>.Publisher(Result { try sequence.allSatisfy(predicate) })
    }

    /// The elements in an array.
    public func collect() -> Result<[Output], Failure>.Publisher {
        Result<[Output], Failure>.Publisher(Result<[Output], Failure>.success(Array(sequence)))
    }

    /// The elements transformed, without the ones `transform` returns nil for.
    public func compactMap<T>(_ transform: (Output) -> T?) -> Publishers.Sequence<[T], Failure> {
        Publishers.Sequence<[T], Failure>(sequence: sequence.compactMap(transform))
    }

    /// Whether an element satisfies `predicate`.
    public func contains(where predicate: (Output) -> Bool) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(Result<Bool, Failure>.success(sequence.contains(where: predicate)))
    }

    /// Whether an element satisfies a predicate that may throw; a thrown error becomes the failure.
    public func tryContains(where predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        Result<Bool, Error>.Publisher(Result { try sequence.contains(where: predicate) })
    }

    /// The elements after the leading ones that satisfy `predicate`.
    public func drop(while predicate: (Elements.Element) -> Bool) -> Publishers.Sequence<DropWhileSequence<Elements>, Failure> {
        Publishers.Sequence<DropWhileSequence<Elements>, Failure>(sequence: sequence.drop(while: predicate))
    }

    /// The elements after the first `count`.
    public func dropFirst(_ count: Int = 1) -> Publishers.Sequence<DropFirstSequence<Elements>, Failure> {
        Publishers.Sequence<DropFirstSequence<Elements>, Failure>(sequence: sequence.dropFirst(count))
    }

    /// The elements that satisfy `isIncluded`.
    public func filter(_ isIncluded: (Output) -> Bool) -> Publishers.Sequence<[Output], Failure> {
        Publishers.Sequence<[Output], Failure>(sequence: sequence.filter(isIncluded))
    }

    /// A publisher that finishes without the elements.
    public func ignoreOutput() -> Empty<Output, Failure> { Empty() }

    /// The elements transformed.
    public func map<T>(_ transform: (Elements.Element) -> T) -> Publishers.Sequence<[T], Failure> {
        Publishers.Sequence<[T], Failure>(sequence: sequence.map(transform))
    }

    /// The first `maxLength` elements.
    public func prefix(_ maxLength: Int) -> Publishers.Sequence<PrefixSequence<Elements>, Failure> {
        Publishers.Sequence<PrefixSequence<Elements>, Failure>(sequence: sequence.prefix(maxLength))
    }

    /// The leading elements that satisfy `predicate`.
    public func prefix(while predicate: (Elements.Element) -> Bool) -> Publishers.Sequence<[Elements.Element], Failure> {
        Publishers.Sequence<[Elements.Element], Failure>(sequence: sequence.prefix(while: predicate))
    }

    /// The elements combined, starting from `initialResult`.
    public func reduce<T>(
        _ initialResult: T,
        _ nextPartialResult: @escaping (T, Output) -> T
    ) -> Result<T, Failure>.Publisher {
        Result<T, Failure>.Publisher(Result<T, Failure>.success(sequence.reduce(initialResult, nextPartialResult)))
    }

    /// The elements combined by a closure that may throw, starting from `initialResult`; a thrown error becomes the
    /// failure.
    public func tryReduce<T>(
        _ initialResult: T,
        _ nextPartialResult: @escaping (T, Output) throws -> T
    ) -> Result<T, Error>.Publisher {
        Result<T, Error>.Publisher(Result { try sequence.reduce(initialResult, nextPartialResult) })
    }

    /// The elements with each nil replaced by `output`.
    public func replaceNil<T>(with output: T) -> Publishers.Sequence<[Output], Failure> where Elements.Element == T? {
        Publishers.Sequence<[Output], Failure>(sequence: sequence.map { element -> T? in element ?? output })
    }

    /// Each step of combining the elements, starting from `initialResult`.
    public func scan<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> Publishers.Sequence<[T], Failure> {
        var accumulated = initialResult
        return Publishers.Sequence<[T], Failure>(
            sequence: sequence.map { element -> T in
                accumulated = nextPartialResult(accumulated, element)
                return accumulated
            }
        )
    }

    /// The same elements, as a publisher that could fail with `E`.
    public func setFailureType<E: Error>(to error: E.Type) -> Publishers.Sequence<Elements, E> {
        Publishers.Sequence<Elements, E>(sequence: sequence)
    }
}

extension Publishers.Sequence where Elements.Element: Equatable {
    /// Whether an element equals `output`.
    public func contains(_ output: Elements.Element) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(Result<Bool, Failure>.success(sequence.contains(output)))
    }

    /// The elements without those equal to the one before.
    public func removeDuplicates() -> Publishers.Sequence<[Output], Failure> {
        var previous: Output?
        var kept: [Output] = []
        for element in sequence where element != previous {
            kept.append(element)
            previous = element
        }
        return Publishers.Sequence<[Output], Failure>(sequence: kept)
    }
}

extension Publishers.Sequence where Failure == Never {
    /// The first element that satisfies `predicate`, if any.
    public func first(where predicate: (Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(sequence.first(where: predicate))
    }

    /// The largest element by `areInIncreasingOrder`, if there are any.
    public func max(by areInIncreasingOrder: (Output, Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(sequence.max(by: areInIncreasingOrder))
    }

    /// The smallest element by `areInIncreasingOrder`, if there are any.
    public func min(by areInIncreasingOrder: (Output, Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(sequence.min(by: areInIncreasingOrder))
    }
}

extension Publishers.Sequence where Failure == Never, Elements.Element: Comparable {
    /// The largest element, if there are any.
    public func max() -> Optional<Output>.Publisher { Optional<Output>.Publisher(sequence.max()) }

    /// The smallest element, if there are any.
    public func min() -> Optional<Output>.Publisher { Optional<Output>.Publisher(sequence.min()) }
}

extension Publishers.Sequence where Elements: Collection {
    /// The number of elements.
    public func count() -> Result<Int, Failure>.Publisher {
        Result<Int, Failure>.Publisher(Result<Int, Failure>.success(sequence.count))
    }

    /// The elements in `range`.
    public func output(in range: Range<Elements.Index>) -> Publishers.Sequence<[Output], Failure> {
        Publishers.Sequence<[Output], Failure>(sequence: Array(sequence[range]))
    }
}

extension Publishers.Sequence where Elements: Collection, Failure == Never {
    /// The first element, if there are any.
    public func first() -> Optional<Output>.Publisher { Optional<Output>.Publisher(sequence.first) }

    /// The element at `index`, or nothing if the collection has no such index.
    public func output(at index: Elements.Index) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(sequence.indices.contains(index) ? sequence[index] : nil)
    }
}

extension Publishers.Sequence where Elements: BidirectionalCollection, Failure == Never {
    /// The last element, if there are any.
    public func last() -> Optional<Output>.Publisher { Optional<Output>.Publisher(sequence.last) }

    /// The last element that satisfies `predicate`, if any.
    public func last(where predicate: (Output) -> Bool) -> Optional<Output>.Publisher {
        Optional<Output>.Publisher(sequence.last(where: predicate))
    }
}

extension Publishers.Sequence where Elements: RandomAccessCollection {
    /// The number of elements.
    public func count() -> Result<Int, Failure>.Publisher {
        Result<Int, Failure>.Publisher(Result<Int, Failure>.success(sequence.count))
    }

    /// The elements in `range`.
    public func output(in range: Range<Elements.Index>) -> Publishers.Sequence<[Output], Failure> {
        Publishers.Sequence<[Output], Failure>(sequence: Array(sequence[range]))
    }
}

extension Publishers.Sequence where Elements: RandomAccessCollection, Failure == Never {
    /// The number of elements.
    public func count() -> Just<Int> { Just(sequence.count) }

    /// The element at `index`, or nothing if it's outside the collection.
    public func output(at index: Elements.Index) -> Optional<Output>.Publisher {
        let inside = index >= sequence.startIndex && index < sequence.endIndex
        return Optional<Output>.Publisher(inside ? sequence[index] : nil)
    }
}

extension Publishers.Sequence where Elements: RangeReplaceableCollection {
    /// The elements followed by `elements`.
    public func append(_ elements: Output...) -> Publishers.Sequence<Elements, Failure> { appending(elements) }

    /// The elements followed by those of `elements`.
    public func append<S: Swift.Sequence>(_ elements: S) -> Publishers.Sequence<Elements, Failure>
    where S.Element == Elements.Element {
        appending(elements)
    }

    /// The elements followed by those of `publisher`.
    public func append(_ publisher: Publishers.Sequence<Elements, Failure>) -> Publishers.Sequence<Elements, Failure> {
        appending(publisher.sequence)
    }

    /// `elements` followed by the elements.
    public func prepend(_ elements: Output...) -> Publishers.Sequence<Elements, Failure> { prepending(elements) }

    /// The elements of `elements` followed by the elements.
    public func prepend<S: Swift.Sequence>(_ elements: S) -> Publishers.Sequence<Elements, Failure>
    where S.Element == Elements.Element {
        prepending(elements)
    }

    /// The elements of `publisher` followed by the elements.
    public func prepend(_ publisher: Publishers.Sequence<Elements, Failure>) -> Publishers.Sequence<Elements, Failure> {
        prepending(publisher.sequence)
    }

    private func appending<S: Swift.Sequence>(_ elements: S) -> Publishers.Sequence<Elements, Failure>
    where S.Element == Elements.Element {
        var joined = sequence
        joined.append(contentsOf: elements)
        return Publishers.Sequence<Elements, Failure>(sequence: joined)
    }

    private func prepending<S: Swift.Sequence>(_ elements: S) -> Publishers.Sequence<Elements, Failure>
    where S.Element == Elements.Element {
        var joined = Elements(elements)
        joined.append(contentsOf: sequence)
        return Publishers.Sequence<Elements, Failure>(sequence: joined)
    }
}
