// The base class for an operator's per-subscriber state when it has one upstream publisher.

/// One subscription of an operator with a single upstream: the subscriber of the upstream and the subscription
/// handed downstream, in one object.
///
/// It takes care of the bookkeeping every such operator repeats: accepting exactly one upstream subscription
/// (cancelling extra ones), handing itself downstream, ignoring values and completions once terminated, and making
/// cancellation and termination idempotent and thread-safe. It never holds its lock while calling upstream,
/// downstream or a hook, so either side may re-enter from inside a call.
///
/// Subclass it and override:
/// - `receiveUpstream(_:)` (required): handle a value; return the extra demand to ask upstream for (an operator that
///   drops a value usually returns `.max(1)` to replace it).
/// - `receiveUpstream(completion:)` (required): the upstream finished or failed; forward or translate it with
///   `downstream.receive(completion:)`. The subscription is already terminal when this runs.
/// - `request(_:)` if the operator changes demand (buffers, counts); the default forwards it upstream.
/// - `didSubscribe()` to send something other than `self` downstream (the default is
///   `downstream.receive(subscription: self)`).
/// - `didTerminate()` to release resources (timers, buffers). It runs once, whichever way the subscription ended:
///   cancelled, upstream completion (after `receiveUpstream(completion:)`) or `terminate(with:)`.
/// - `description`, to name the operator.
///
/// Use `requestUpstream(_:)` to ask for more values and `terminate(with:)` to end the stream early from the
/// operator itself (for example a throwing closure failed, or `prefix` has seen enough).
class OperatorSubscription<Input, Failure: Error, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
{
    private enum Status {
        case awaitingSubscription
        case subscribed(Subscription)
        case terminal
    }

    /// The subscriber this operator delivers to.
    let downstream: Downstream

    /// Guards `status`. Subclasses may use it for their own state too, under the same no-callouts rule.
    let lock = CombineLock()
    private var status = Status.awaitingSubscription

    init(downstream: Downstream) {
        self.downstream = downstream
    }

    var description: String { "\(type(of: self))" }

    // MARK: State

    /// Whether the subscription has ended (cancelled, completed or terminated by the operator).
    var isTerminated: Bool {
        lock.withLock {
            if case .terminal = status { return true }
            return false
        }
    }

    /// The upstream subscription, if one has been received and the subscription hasn't ended.
    var upstreamSubscription: Subscription? {
        lock.withLock {
            if case .subscribed(let subscription) = status { return subscription }
            return nil
        }
    }

    // MARK: Subscriber (upstream side)

    final func receive(subscription: Subscription) {
        lock.lock()
        guard case .awaitingSubscription = status else {
            lock.unlock()
            subscription.cancel()
            return
        }
        status = .subscribed(subscription)
        lock.unlock()
        didSubscribe()
    }

    final func receive(_ input: Input) -> Subscribers.Demand {
        lock.lock()
        guard case .subscribed = status else {
            lock.unlock()
            return .none
        }
        lock.unlock()
        return receiveUpstream(input)
    }

    final func receive(completion: Subscribers.Completion<Failure>) {
        lock.lock()
        if case .terminal = status {
            lock.unlock()
            return
        }
        status = .terminal
        lock.unlock()
        receiveUpstream(completion: completion)
        didTerminate()
    }

    // MARK: Subscription (downstream side)

    func request(_ demand: Subscribers.Demand) {
        requestUpstream(demand)
    }

    final func cancel() {
        guard let upstream = enterTerminal() else { return }
        upstream?.cancel()
        didTerminate()
    }

    // MARK: Hooks

    /// Called once the upstream subscription is in. The default hands this subscription downstream.
    func didSubscribe() {
        downstream.receive(subscription: self)
    }

    /// Handles a value from upstream. Subclasses must override.
    func receiveUpstream(_ input: Input) -> Subscribers.Demand {
        fatalError("\(type(of: self)) must override receiveUpstream(_:)")
    }

    /// Handles the upstream's completion. Subclasses must override.
    func receiveUpstream(completion: Subscribers.Completion<Failure>) {
        fatalError("\(type(of: self)) must override receiveUpstream(completion:)")
    }

    /// Releases the operator's resources. Called once when the subscription ends, however it ends.
    func didTerminate() {}

    // MARK: Helpers for subclasses

    /// Asks upstream for more values, unless the subscription has ended or demand is `.none`.
    final func requestUpstream(_ demand: Subscribers.Demand) {
        guard demand > 0, let upstream = upstreamSubscription else { return }
        upstream.request(demand)
    }

    /// Ends the stream from the operator: cancels upstream, then sends `completion` downstream. Does nothing and
    /// returns false if the subscription had already ended.
    @discardableResult
    final func terminate(with completion: Subscribers.Completion<Downstream.Failure>) -> Bool {
        guard let upstream = enterTerminal() else { return false }
        upstream?.cancel()
        downstream.receive(completion: completion)
        didTerminate()
        return true
    }

    /// Moves to the terminal state. Returns nil if already terminal, otherwise the upstream subscription to cancel
    /// (which is itself nil if none had arrived yet).
    private func enterTerminal() -> Subscription?? {
        lock.withLock {
            switch status {
            case .terminal:
                return nil
            case .awaitingSubscription:
                status = .terminal
                return .some(nil)
            case .subscribed(let subscription):
                status = .terminal
                return .some(subscription)
            }
        }
    }
}

extension OperatorSubscription where Failure == Downstream.Failure {
    /// Forwards an upstream completion unchanged, for `receiveUpstream(completion:)` overrides.
    final func forward(_ completion: Subscribers.Completion<Failure>) {
        downstream.receive(completion: completion)
    }
}
