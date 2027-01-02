// Empty: a publisher of no values.

/// A publisher that sends no values. It either finishes as soon as it's subscribed to, or never completes.
public struct Empty<Output, Failure: Error>: Publisher, Equatable {
    /// Whether subscribers get `.finished` straight away; if false they get nothing at all.
    public let completeImmediately: Bool

    public init(completeImmediately: Bool = true) {
        self.completeImmediately = completeImmediately
    }

    /// Makes an empty publisher, naming its output and failure types.
    public init(completeImmediately: Bool = true, outputType: Output.Type, failureType: Failure.Type) {
        self.init(completeImmediately: completeImmediately)
    }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        if completeImmediately {
            subscriber.receiveImmediateCompletion(.finished)
        } else {
            subscriber.receive(subscription: Subscriptions.empty)
        }
    }

    public static func == (lhs: Empty, rhs: Empty) -> Bool { lhs.completeImmediately == rhs.completeImmediately }
}
