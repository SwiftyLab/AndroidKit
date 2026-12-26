// Result.Publisher and Result.publisher: a publisher of a result.

extension Result {
    /// A publisher that sends a success value and finishes once the subscriber requests anything, or fails
    /// straight away.
    public struct Publisher: _PublisherProtocol {
        public typealias Output = Success

        public let result: Result<Success, Failure>

        public init(_ result: Result<Success, Failure>) { self.result = result }

        public init(_ output: Success) { result = .success(output) }

        public init(_ failure: Failure) { result = .failure(failure) }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Success, S.Failure == Failure {
            switch result {
            case .success(let value):
                subscriber.receive(subscription: SingleValueSubscription(value, downstream: subscriber))
            case .failure(let error):
                subscriber.receiveImmediateCompletion(.failure(error))
            }
        }
    }

    /// A publisher of this result.
    public var publisher: Publisher { Publisher(self) }
}

extension Result.Publisher: Equatable where Success: Equatable, Failure: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.result == rhs.result }
}
