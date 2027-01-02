// Optional.Publisher and Optional.publisher: a publisher of an optional value.

extension Optional {
    /// A publisher that sends the value and finishes once the subscriber requests anything, or just finishes if
    /// there's no value.
    public struct Publisher: _PublisherProtocol {
        public typealias Output = Wrapped
        public typealias Failure = Never

        public let output: Wrapped?

        public init(_ output: Wrapped?) { self.output = output }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Wrapped, S.Failure == Never {
            if let output {
                subscriber.receive(subscription: SingleValueSubscription(output, downstream: subscriber))
            } else {
                subscriber.receiveImmediateCompletion(.finished)
            }
        }
    }

    /// A publisher of this optional's value, if it has one.
    public var publisher: Publisher { Publisher(self) }
}

extension Optional.Publisher: Equatable where Wrapped: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.output == rhs.output }
}

extension Optional.Publisher {
    /// 1 when there's an output; nothing at all when there isn't, as on iOS (not 0).
    public func count() -> Optional<Int>.Publisher { Optional<Int>.Publisher(output.map { _ in 1 }) }
}
