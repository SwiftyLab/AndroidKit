// The Subject protocol: a publisher you send values into by calling methods.

/// A publisher whose values and completion are sent by calling `send(_:)` and `send(completion:)`, which makes it
/// a bridge from imperative code into a stream. A subject can also be fed by another publisher
/// (`publisher.subscribe(subject)`), in which case it's handed the upstream subscription.
public protocol Subject<Output, Failure>: AnyObject, Publisher {
    /// Sends a value to the subscribers.
    func send(_ value: Output)

    /// Sends a completion to the subscribers. Nothing can be sent afterwards.
    func send(completion: Subscribers.Completion<Failure>)

    /// Hands the subject an upstream subscription, so it can request values from the publisher feeding it.
    func send(subscription: Subscription)
}

extension Subject where Output == Void {
    /// Sends an empty value to the subscribers.
    public func send() { send(()) }
}
