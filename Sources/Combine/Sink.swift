// Subscribers.Sink and sink(receiveCompletion:receiveValue:): run closures for every value and the completion.

extension Subscribers {
    /// A subscriber that requests every value as soon as it's subscribed and passes each one, then the completion,
    /// to closures. It drops the closures (and whatever they capture) once it completes or is cancelled.
    public final class Sink<Input, Failure: Error>: Subscriber, Cancellable, CustomStringConvertible {
        private enum Status {
            case awaitingSubscription
            case subscribed(Subscription)
            case terminal
        }

        private let lock = CombineLock()
        private var status = Status.awaitingSubscription
        private var valueHandler: ((Input) -> Void)?
        private var completionHandler: ((Subscribers.Completion<Failure>) -> Void)?

        /// The closure run for each value, or one that does nothing once the sink has completed or been cancelled.
        public var receiveValue: (Input) -> Void { lock.withLock { valueHandler } ?? { _ in } }

        /// The closure run for the completion, or one that does nothing once the sink has completed or been
        /// cancelled.
        public var receiveCompletion: (Subscribers.Completion<Failure>) -> Void {
            lock.withLock { completionHandler } ?? { _ in }
        }

        public init(
            receiveCompletion: @escaping (Subscribers.Completion<Failure>) -> Void,
            receiveValue: @escaping (Input) -> Void
        ) {
            completionHandler = receiveCompletion
            valueHandler = receiveValue
        }

        public var description: String { "Sink" }

        public func receive(subscription: Subscription) {
            lock.lock()
            guard case .awaitingSubscription = status else {
                lock.unlock()
                subscription.cancel()
                return
            }
            status = .subscribed(subscription)
            lock.unlock()
            subscription.request(.unlimited)
        }

        public func receive(_ value: Input) -> Subscribers.Demand {
            let handler: ((Input) -> Void)? = lock.withLock {
                guard case .subscribed = status else { return nil }
                return valueHandler
            }
            handler?(value)
            return .none
        }

        public func receive(completion: Subscribers.Completion<Failure>) {
            let handler: ((Subscribers.Completion<Failure>) -> Void)? = lock.withLock {
                if case .terminal = status { return nil }
                status = .terminal
                defer { completionHandler = nil }
                valueHandler = nil
                return completionHandler
            }
            handler?(completion)
        }

        public func cancel() {
            let subscription: Subscription? = lock.withLock {
                guard case .subscribed(let subscription) = status else {
                    status = .terminal
                    valueHandler = nil
                    completionHandler = nil
                    return nil
                }
                status = .terminal
                valueHandler = nil
                completionHandler = nil
                return subscription
            }
            subscription?.cancel()
        }
    }
}

extension Publisher {
    /// Subscribes with closures for the values and the completion, requesting every value. The subscription lasts
    /// until the publisher completes or the returned cancellable is cancelled or deallocated.
    public func sink(
        receiveCompletion: @escaping (Subscribers.Completion<Failure>) -> Void,
        receiveValue: @escaping (Output) -> Void
    ) -> AnyCancellable {
        let sink = Subscribers.Sink<Output, Failure>(receiveCompletion: receiveCompletion, receiveValue: receiveValue)
        subscribe(sink)
        return AnyCancellable(sink)
    }
}

extension Publisher where Failure == Never {
    /// Subscribes with a closure for the values, requesting every value. The subscription lasts until the
    /// publisher completes or the returned cancellable is cancelled or deallocated.
    public func sink(receiveValue: @escaping (Output) -> Void) -> AnyCancellable {
        sink(receiveCompletion: { _ in }, receiveValue: receiveValue)
    }
}
