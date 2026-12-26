// Future: a publisher of one result that some work produces later.

/// A publisher that runs a closure once, when it's made, and hands it a promise to call with the result. Every
/// subscriber, including ones that subscribe after the result is in, gets the same result: a value (once the
/// subscriber requests anything) followed by `.finished`, or the failure straight away. Calls to the promise after
/// the first are ignored.
public final class Future<Output, Failure: Error>: Publisher {
    /// The closure that reports the result.
    public typealias Promise = (Result<Output, Failure>) -> Void

    private let lock = CombineLock()
    private var result: Result<Output, Failure>?
    private var waiting: [FutureConduit] = []

    public init(_ attemptToFulfill: @escaping (@escaping Promise) -> Void) {
        attemptToFulfill { [self] result in fulfill(result) }
    }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        let conduit = FutureConduit(subscriber) { [weak self] in self?.forget($0) }
        var result: Result<Output, Failure>?
        conduit.attach {
            lock.withLock {
                result = self.result
                if result == nil { waiting.append(conduit) }
            }
        }
        if let result { conduit.fulfill(result) }
    }

    private func fulfill(_ result: Result<Output, Failure>) {
        let conduits: [FutureConduit]? = lock.withLock {
            guard self.result == nil else { return nil }
            self.result = result
            defer { waiting = [] }
            return waiting
        }
        for conduit in conduits ?? [] { conduit.fulfill(result) }
    }

    /// Drops a cancelled conduit, so a Future that's never fulfilled doesn't pile up dead subscriptions.
    private func forget(_ conduit: FutureConduit) {
        lock.withLock {
            if let index = waiting.firstIndex(where: { $0 === conduit }) { waiting.remove(at: index) }
        }
    }

    /// One subscriber's subscription: holds the result until the subscriber has demand.
    ///
    /// Delivery waits on a recursive lock that `attach(registering:)` holds from before the conduit is recorded
    /// until the subscription has been handed over, so a promise fulfilled on another thread in between can't send
    /// its result before the subscription arrives.
    private final class FutureConduit: Subscription, CustomStringConvertible {
        private let lock = CombineLock()
        private let deliveryLock = CombineRecursiveLock()
        private var downstream: AnySubscriber<Output, Failure>?
        private var hasDemand = false
        private var result: Result<Output, Failure>?
        private var onCancel: ((FutureConduit) -> Void)?

        init<S: Subscriber>(
            _ subscriber: S,
            onCancel: @escaping (FutureConduit) -> Void
        ) where S.Input == Output, S.Failure == Failure {
            downstream = AnySubscriber(subscriber)
            self.onCancel = onCancel
        }

        var description: String { "Future" }

        /// Runs `register` (which records the conduit with the Future) and then hands the subscriber this
        /// subscription, holding the delivery lock across both.
        func attach(registering register: () -> Void) {
            deliveryLock.lock()
            defer { deliveryLock.unlock() }
            register()
            guard let downstream = lock.withLock({ self.downstream }) else { return }
            downstream.receive(subscription: self)
        }

        func fulfill(_ result: Result<Output, Failure>) {
            lock.lock()
            self.result = result
            lock.unlock()
            deliverIfReady()
        }

        func request(_ demand: Subscribers.Demand) {
            guard demand > 0 else { return }
            lock.withLock { hasDemand = true }
            deliverIfReady()
        }

        func cancel() {
            let onCancel: ((FutureConduit) -> Void)? = lock.withLock {
                downstream = nil
                result = nil
                defer { self.onCancel = nil }
                return self.onCancel
            }
            onCancel?(self)
        }

        private func deliverIfReady() {
            deliveryLock.lock()
            defer { deliveryLock.unlock() }
            let ready: (AnySubscriber<Output, Failure>, Result<Output, Failure>)? = lock.withLock {
                guard let downstream, let result else { return nil }
                if case .success = result, !hasDemand { return nil }
                self.downstream = nil
                self.result = nil
                onCancel = nil
                return (downstream, result)
            }
            guard let (downstream, result) = ready else { return }
            switch result {
            case .success(let value):
                _ = downstream.receive(value)
                downstream.receive(completion: .finished)
            case .failure(let error):
                downstream.receive(completion: .failure(error))
            }
        }
    }
}

extension Future where Failure == Never {
    /// The promised value, waiting for it if the promise hasn't been fulfilled yet.
    public final var value: Output {
        get async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Output, Never>) in
                _await { result in
                    switch result {
                    case .success(let value): continuation.resume(returning: value)
                    }
                }
            }
        }
    }
}

extension Future {
    /// The promised value, waiting for it if the promise hasn't been fulfilled yet; throws the failure.
    public final var value: Output {
        get async throws {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Output, any Error>) in
                _await { result in
                    switch result {
                    case .success(let value): continuation.resume(returning: value)
                    case .failure(let error): continuation.resume(throwing: error)
                    }
                }
            }
        }
    }

    /// Subscribes once for the result and hands it to `body`, keeping the subscription alive until it comes.
    fileprivate func _await(_ body: @escaping (Result<Output, Failure>) -> Void) {
        let box = _FutureWait()
        var output: Output?
        box.cancellable = sink(
            receiveCompletion: { completion in
                switch completion {
                case .finished:
                    if let output { body(.success(output)) }
                case .failure(let error):
                    body(.failure(error))
                }
                box.cancellable = nil
            },
            receiveValue: { output = $0 }
        )
    }
}

/// Keeps a `value` subscription alive: the subscription holds the box, the box the cancellable.
private final class _FutureWait {
    var cancellable: AnyCancellable?
}
