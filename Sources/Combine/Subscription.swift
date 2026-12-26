// The Subscription protocol, and Subscriptions.empty.

/// The link between one publisher and one subscriber: the subscriber requests values and cancels through it.
public protocol Subscription: Cancellable, CustomCombineIdentifierConvertible {
    /// Asks for up to `demand` more values. Demand adds up; requesting `.none` does nothing.
    func request(_ demand: Subscribers.Demand)
}

/// Ready-made subscriptions.
public enum Subscriptions {
    /// A subscription that ignores requests and cancellation, for publishers that complete straight away.
    public static var empty: Subscription { EmptySubscription.shared }
}

private final class EmptySubscription: Subscription, CustomStringConvertible {
    static let shared = EmptySubscription()
    let combineIdentifier = CombineIdentifier()
    func request(_ demand: Subscribers.Demand) {}
    func cancel() {}
    var description: String { "Empty" }
}
