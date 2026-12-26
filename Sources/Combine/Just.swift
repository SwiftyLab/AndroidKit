// Just: a publisher of one value.

/// A publisher that sends one value and finishes, to each subscriber, once the subscriber requests anything.
public struct Just<Output>: Publisher {
    public typealias Failure = Never

    /// The value sent to each subscriber.
    public let output: Output

    public init(_ output: Output) { self.output = output }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Never {
        subscriber.receive(subscription: SingleValueSubscription(output, downstream: subscriber))
    }
}

extension Just: Equatable where Output: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.output == rhs.output }
}
