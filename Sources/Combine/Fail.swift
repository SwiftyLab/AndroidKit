// Fail: a publisher that fails straight away.

/// A publisher that sends no values and fails with `error` as soon as it's subscribed to.
public struct Fail<Output, Failure: Error>: Publisher {
    public let error: Failure

    public init(error: Failure) { self.error = error }

    /// Makes a failing publisher, naming its output type.
    public init(outputType: Output.Type, failure: Failure) { error = failure }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        subscriber.receiveImmediateCompletion(.failure(error))
    }
}

extension Fail: Equatable where Failure: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.error == rhs.error }
}
