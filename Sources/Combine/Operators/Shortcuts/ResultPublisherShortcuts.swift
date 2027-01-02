// Result.Publisher's own versions of the operators. Each works on the success value straight away (a failure passes
// through) and returns another result publisher or an `Empty`, so the closures needn't escape.

extension Result.Publisher {
    /// The success value transformed by a closure that may throw, or the failure.
    private func tryTransform<T>(_ transform: (Success) throws -> T) -> Result<T, Error>.Publisher {
        switch result {
        case .success(let value): Result<T, Error>.Publisher(Result<T, Error> { try transform(value) })
        case .failure(let error): Result<T, Error>.Publisher(Result<T, Error>.failure(error))
        }
    }

    /// The result with its failure as any error.
    private var erased: Result<Output, Error>.Publisher {
        Result<Output, Error>.Publisher(result.mapError { $0 as Error })
    }

    /// Whether the success value satisfies `predicate`, or the failure.
    public func allSatisfy(_ predicate: (Output) -> Bool) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(result.map(predicate))
    }

    /// Whether the success value satisfies a predicate that may throw, or the failure.
    public func tryAllSatisfy(_ predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        tryTransform(predicate)
    }

    /// The success value in a one-element array, or the failure.
    public func collect() -> Result<[Output], Failure>.Publisher {
        Result<[Output], Failure>.Publisher(result.map { [$0] })
    }

    /// Whether the success value satisfies `predicate`, or the failure.
    public func contains(where predicate: (Output) -> Bool) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(result.map(predicate))
    }

    /// Whether the success value satisfies a predicate that may throw, or the failure.
    public func tryContains(where predicate: (Output) throws -> Bool) -> Result<Bool, Error>.Publisher {
        tryTransform(predicate)
    }

    /// 1, the number of values, or the failure.
    public func count() -> Result<Int, Failure>.Publisher { Result<Int, Failure>.Publisher(result.map { _ in 1 }) }

    /// This publisher: its value is the first.
    public func first() -> Result<Output, Failure>.Publisher { self }

    /// This publisher: its value is the last.
    public func last() -> Result<Output, Failure>.Publisher { self }

    /// A publisher that finishes without a value.
    public func ignoreOutput() -> Empty<Output, Failure> { Empty() }

    /// The transformed success value, or the failure.
    public func map<T>(_ transform: (Output) -> T) -> Result<T, Failure>.Publisher {
        Result<T, Failure>.Publisher(result.map(transform))
    }

    /// The success value transformed by a closure that may throw, or the failure.
    public func tryMap<T>(_ transform: (Output) throws -> T) -> Result<T, Error>.Publisher { tryTransform(transform) }

    /// The success value, or the transformed failure.
    public func mapError<E: Error>(_ transform: (Failure) -> E) -> Result<Output, E>.Publisher {
        Result<Output, E>.Publisher(result.mapError(transform))
    }

    /// This publisher: one value is its own maximum.
    public func max(by areInIncreasingOrder: (Output, Output) -> Bool) -> Result<Output, Failure>.Publisher { self }

    /// This publisher with its failure as any error: one value is its own maximum.
    public func tryMax(by areInIncreasingOrder: (Output, Output) throws -> Bool) -> Result<Output, Error>.Publisher {
        erased
    }

    /// This publisher: one value is its own minimum.
    public func min(by areInIncreasingOrder: (Output, Output) -> Bool) -> Result<Output, Failure>.Publisher { self }

    /// This publisher with its failure as any error: one value is its own minimum.
    public func tryMin(by areInIncreasingOrder: (Output, Output) throws -> Bool) -> Result<Output, Error>.Publisher {
        erased
    }

    /// `nextPartialResult` applied to `initialResult` and the success value, or the failure.
    public func reduce<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Result<T, Failure>.Publisher {
        Result<T, Failure>.Publisher(result.map { nextPartialResult(initialResult, $0) })
    }

    /// `nextPartialResult` applied to `initialResult` and the success value, or the failure.
    public func tryReduce<T>(_ initialResult: T, _ nextPartialResult: (T, Output) throws -> T) -> Result<T, Error>.Publisher {
        tryTransform { try nextPartialResult(initialResult, $0) }
    }

    /// `nextPartialResult` applied to `initialResult` and the success value: the only step of the scan.
    public func scan<T>(_ initialResult: T, _ nextPartialResult: (T, Output) -> T) -> Result<T, Failure>.Publisher {
        reduce(initialResult, nextPartialResult)
    }

    /// `nextPartialResult` applied to `initialResult` and the success value, or the failure.
    public func tryScan<T>(_ initialResult: T, _ nextPartialResult: (T, Output) throws -> T) -> Result<T, Error>.Publisher {
        tryReduce(initialResult, nextPartialResult)
    }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates(by predicate: (Output, Output) -> Bool) -> Result<Output, Failure>.Publisher { self }

    /// This publisher with its failure as any error: one value has no duplicates.
    public func tryRemoveDuplicates(by predicate: (Output, Output) throws -> Bool) -> Result<Output, Error>.Publisher {
        erased
    }

    /// This publisher: it's never empty.
    public func replaceEmpty(with output: Output) -> Result<Output, Failure>.Publisher { self }

    /// The success value, or `output` in place of the failure.
    public func replaceError(with output: Output) -> Result<Output, Never>.Publisher {
        switch result {
        case .success(let value): Result<Output, Never>.Publisher(Result<Output, Never>.success(value))
        case .failure: Result<Output, Never>.Publisher(Result<Output, Never>.success(output))
        }
    }

    /// This publisher: retrying a result gives the same result.
    public func retry(_ times: Int) -> Result<Output, Failure>.Publisher { self }
}

extension Result.Publisher where Success: Equatable {
    /// Whether the success value equals `output`, or the failure.
    public func contains(_ output: Output) -> Result<Bool, Failure>.Publisher {
        Result<Bool, Failure>.Publisher(result.map { $0 == output })
    }

    /// This publisher: one value has no duplicates.
    public func removeDuplicates() -> Result<Output, Failure>.Publisher { self }
}

extension Result.Publisher where Success: Comparable {
    /// This publisher: one value is its own minimum.
    public func min() -> Result<Output, Failure>.Publisher { self }

    /// This publisher: one value is its own maximum.
    public func max() -> Result<Output, Failure>.Publisher { self }
}

extension Result.Publisher where Failure == Never {
    /// The success value, as a publisher that could fail with `E`.
    public func setFailureType<E: Error>(to failureType: E.Type) -> Result<Output, E>.Publisher {
        Result<Output, E>.Publisher(Result<Output, E>.success(result.get()))
    }
}
