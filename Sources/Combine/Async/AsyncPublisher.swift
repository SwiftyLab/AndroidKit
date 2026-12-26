// AsyncPublisher, AsyncThrowingPublisher and Publisher.values: a publisher read with `for await`.

/// An asynchronous sequence of a publisher that can't fail. Each iterator subscribes afresh and asks for one value
/// at a time, when `next()` is called. Cancelling the task waiting in `next()` cancels the subscription, and that
/// `next()` (and any later one) returns nil.
public struct AsyncPublisher<P: Publisher>: AsyncSequence where P.Failure == Never {
    public typealias Element = P.Output

    private let publisher: P

    public init(_ publisher: P) { self.publisher = publisher }

    public typealias AsyncIterator = AsyncPublisher<P>.Iterator

    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = P.Output

        private let handle: AsyncSubscriberHandle<P.Output, Never>

        fileprivate init(_ publisher: P) {
            handle = AsyncSubscriberHandle(publisher)
        }

        public mutating func next() async -> P.Output? {
            // A Never-failing publisher can't throw.
            try! await handle.subscriber.next()
        }
    }

    public func makeAsyncIterator() -> Iterator { Iterator(publisher) }
}

/// An asynchronous sequence of a publisher that can fail: `next()` throws the publisher's failure. Each iterator
/// subscribes afresh and asks for one value at a time. Cancelling the task waiting in `next()` cancels the
/// subscription, and that `next()` (and any later one) returns nil.
public struct AsyncThrowingPublisher<P: Publisher>: AsyncSequence {
    public typealias Element = P.Output

    private let publisher: P

    public init(_ publisher: P) { self.publisher = publisher }

    public typealias AsyncIterator = AsyncThrowingPublisher<P>.Iterator

    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = P.Output

        private let handle: AsyncSubscriberHandle<P.Output, P.Failure>

        fileprivate init(_ publisher: P) {
            handle = AsyncSubscriberHandle(publisher)
        }

        public mutating func next() async throws -> P.Output? {
            try await handle.subscriber.next()
        }
    }

    public func makeAsyncIterator() -> Iterator { Iterator(publisher) }
}

extension Publisher where Failure == Never {
    /// This publisher's values as an asynchronous sequence.
    public var values: AsyncPublisher<Self> { AsyncPublisher(self) }
}

extension Publisher {
    /// This publisher's values as an asynchronous sequence that throws the publisher's failure.
    public var values: AsyncThrowingPublisher<Self> { AsyncThrowingPublisher(self) }
}

/// Owned by an iterator: cancels the subscription when the iterator goes away, since the upstream keeps the
/// subscriber alive otherwise.
final class AsyncSubscriberHandle<Input, Failure: Error> {
    let subscriber = AsyncSubscriber<Input, Failure>()

    init<P: Publisher>(_ publisher: P) where P.Output == Input, P.Failure == Failure {
        publisher.subscribe(subscriber)
    }

    deinit { subscriber.cancel() }
}

/// The subscriber behind the async iterators: requests one value per `next()` call and hands it to the waiting
/// continuation.
final class AsyncSubscriber<Input, Failure: Error>: Subscriber, Cancellable, CustomStringConvertible {
    private enum Terminal {
        case finished
        case failure(Failure)
    }

    private let lock = CombineLock()
    private var subscription: Subscription?
    private var continuation: CheckedContinuation<Input?, Error>?
    /// A `next()` call made before the subscription arrived, still owed a request.
    private var owesRequest = false
    private var terminal: Terminal?
    /// Whether the failure was already thrown; afterwards `next()` returns nil.
    private var reportedTerminal = false

    var description: String { "AsyncPublisher" }

    func receive(subscription: Subscription) {
        let request: Bool? = lock.withLock {
            guard self.subscription == nil, terminal == nil else { return nil }
            self.subscription = subscription
            defer { owesRequest = false }
            return owesRequest
        }
        switch request {
        case nil: subscription.cancel()
        case true?: subscription.request(.max(1))
        case false?: break
        }
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        let continuation: CheckedContinuation<Input?, Error>? = lock.withLock {
            defer { self.continuation = nil }
            return self.continuation
        }
        // A value with nobody waiting wasn't requested; it's dropped.
        continuation?.resume(returning: input)
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        let continuation: CheckedContinuation<Input?, Error>? = lock.withLock {
            guard terminal == nil else { return nil }
            switch completion {
            case .finished: terminal = .finished
            case .failure(let error): terminal = .failure(error)
            }
            subscription = nil
            defer { self.continuation = nil }
            return self.continuation
        }
        guard let continuation else { return }
        resume(continuation, with: completion)
    }

    func cancel() {
        let (subscription, continuation): (Subscription?, CheckedContinuation<Input?, Error>?) = lock.withLock {
            if terminal == nil { terminal = .finished }
            reportedTerminal = true
            defer {
                self.subscription = nil
                self.continuation = nil
            }
            return (self.subscription, self.continuation)
        }
        subscription?.cancel()
        continuation?.resume(returning: nil)
    }

    /// Waits for the next value; nil once the publisher finished or the task was cancelled.
    func next() async throws -> Input? {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Input?, Error>) in
                lock.lock()
                if let terminal {
                    let report = !reportedTerminal
                    reportedTerminal = true
                    lock.unlock()
                    if report, case .failure(let error) = terminal {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: nil)
                    }
                    return
                }
                if Task.isCancelled {
                    lock.unlock()
                    continuation.resume(returning: nil)
                    cancel()
                    return
                }
                precondition(self.continuation == nil, "next() called again before the previous call returned")
                self.continuation = continuation
                let subscription = self.subscription
                if subscription == nil { owesRequest = true }
                lock.unlock()
                subscription?.request(.max(1))
            }
        } onCancel: {
            cancel()
        }
    }

    private func resume(_ continuation: CheckedContinuation<Input?, Error>, with completion: Subscribers.Completion<Failure>) {
        lock.withLock { reportedTerminal = true }
        switch completion {
        case .finished: continuation.resume(returning: nil)
        case .failure(let error): continuation.resume(throwing: error)
        }
    }
}
