// The Publisher protocol, the Publishers namespace and the ways to attach a subscriber or a subject.

/// A type that sends a sequence of values over time to subscribers, then optionally a completion.
///
/// A publisher sends each subscriber a subscription first, then no more values than the subscriber has requested
/// through it, then at most one completion. After the completion, or once the subscription is cancelled, it sends
/// nothing more.
public protocol Publisher<Output, Failure> {
    associatedtype Output
    associatedtype Failure: Error

    /// Attaches a subscriber. Call `subscribe(_:)` instead; publishers implement this.
    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure
}

/// The protocol under another name, for nested types called `Publisher` (`Optional.Publisher`,
/// `Published.Publisher`) whose own name hides it.
typealias _PublisherProtocol = Publisher

extension Publisher {
    /// Attaches a subscriber to this publisher.
    public func subscribe<S: Subscriber>(_ subscriber: S) where S.Input == Output, S.Failure == Failure {
        receive(subscriber: subscriber)
    }

    /// Forwards this publisher's values and completion to a subject. Cancel the result to detach.
    public func subscribe<S: Subject>(_ subject: S) -> AnyCancellable where S.Output == Output, S.Failure == Failure {
        let forwarder = SubjectForwarder(subject)
        receive(subscriber: forwarder)
        return AnyCancellable(forwarder)
    }
}

/// The namespace of publisher types, operators included.
public enum Publishers {}

/// Feeds an upstream publisher into a subject: hands the subject the subscription (the subject decides how much to
/// request) and forwards values and the completion until cancelled.
final class SubjectForwarder<S: Subject>: Subscriber, Cancellable, CustomStringConvertible {
    typealias Input = S.Output
    typealias Failure = S.Failure

    private let lock = CombineLock()
    private var subject: S?
    private var upstream: Subscription?
    private var isTerminal = false

    init(_ subject: S) { self.subject = subject }

    var description: String { "Subject" }

    func receive(subscription: Subscription) {
        lock.lock()
        guard !isTerminal, upstream == nil, let subject else {
            lock.unlock()
            subscription.cancel()
            return
        }
        upstream = subscription
        lock.unlock()
        subject.send(subscription: subscription)
    }

    func receive(_ input: S.Output) -> Subscribers.Demand {
        guard let subject = lock.withLock({ isTerminal ? nil : subject }) else { return .none }
        subject.send(input)
        return .none
    }

    func receive(completion: Subscribers.Completion<S.Failure>) {
        let subject: S? = lock.withLock {
            guard !isTerminal else { return nil }
            isTerminal = true
            upstream = nil
            defer { self.subject = nil }
            return self.subject
        }
        subject?.send(completion: completion)
    }

    func cancel() {
        let upstream: Subscription? = lock.withLock {
            guard !isTerminal else { return nil }
            isTerminal = true
            subject = nil
            defer { self.upstream = nil }
            return self.upstream
        }
        upstream?.cancel()
    }
}
