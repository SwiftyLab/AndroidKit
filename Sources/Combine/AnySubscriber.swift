// AnySubscriber: a subscriber with its concrete type hidden.

/// A type-erased subscriber. It forwards to the subscriber, subject or closures it was made from, and keeps that
/// subscriber's identifier.
public struct AnySubscriber<Input, Failure: Error>: Subscriber, CustomStringConvertible {
    private let receiveSubscriptionBody: (Subscription) -> Void
    private let receiveValueBody: (Input) -> Subscribers.Demand
    private let receiveCompletionBody: (Subscribers.Completion<Failure>) -> Void
    private let describe: () -> String

    public let combineIdentifier: CombineIdentifier

    /// Wraps a subscriber. Wrapping an `AnySubscriber` again keeps the original.
    public init<S: Subscriber>(_ subscriber: S) where S.Input == Input, S.Failure == Failure {
        if let erased = subscriber as? AnySubscriber<Input, Failure> {
            self = erased
            return
        }
        combineIdentifier = subscriber.combineIdentifier
        receiveSubscriptionBody = subscriber.receive(subscription:)
        receiveValueBody = subscriber.receive(_:)
        receiveCompletionBody = subscriber.receive(completion:)
        describe = { (subscriber as? CustomStringConvertible)?.description ?? "\(type(of: subscriber))" }
    }

    /// Wraps a subject: the subject gets the subscription, every value and the completion. Values return `.none`,
    /// since the subject asks for demand itself when it's handed the subscription.
    public init<S: Subject>(_ subject: S) where S.Output == Input, S.Failure == Failure {
        combineIdentifier = CombineIdentifier(subject)
        receiveSubscriptionBody = { subject.send(subscription: $0) }
        receiveValueBody = { subject.send($0); return .none }
        receiveCompletionBody = { subject.send(completion: $0) }
        describe = { "\(type(of: subject))" }
    }

    /// Makes a subscriber from closures; a missing closure does nothing (and a missing `receiveValue` asks for
    /// nothing more).
    public init(
        receiveSubscription: ((Subscription) -> Void)? = nil,
        receiveValue: ((Input) -> Subscribers.Demand)? = nil,
        receiveCompletion: ((Subscribers.Completion<Failure>) -> Void)? = nil
    ) {
        combineIdentifier = CombineIdentifier()
        receiveSubscriptionBody = receiveSubscription ?? { _ in }
        receiveValueBody = receiveValue ?? { _ in .none }
        receiveCompletionBody = receiveCompletion ?? { _ in }
        describe = { "Anonymous AnySubscriber" }
    }

    public var description: String { describe() }

    public func receive(subscription: Subscription) { receiveSubscriptionBody(subscription) }
    public func receive(_ value: Input) -> Subscribers.Demand { receiveValueBody(value) }
    public func receive(completion: Subscribers.Completion<Failure>) { receiveCompletionBody(completion) }
}
