// ConnectablePublisher: a publisher that starts sending only when told to.

/// A publisher that waits for `connect()` before it subscribes upstream or sends values, so several subscribers
/// can attach first.
public protocol ConnectablePublisher<Output, Failure>: Publisher {
    /// Starts the publisher. Cancel the result to stop it.
    func connect() -> Cancellable
}
