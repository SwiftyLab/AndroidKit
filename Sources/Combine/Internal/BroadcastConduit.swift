// The per-subscriber subscription that subjects and @Published hand out: it counts that subscriber's demand and
// serializes deliveries to it.

/// One subscriber's link to a broadcasting publisher (a subject, `@Published`, `ObservableObjectPublisher`).
///
/// The parent offers each value to every conduit; a conduit delivers it only if its subscriber has demand left, and
/// otherwise drops it (or, with `replaysCurrentValue`, remembers to deliver the parent's then-current value as soon
/// as demand arrives). Deliveries to one subscriber are serialized with a recursive lock, so values sent from
/// several threads arrive one at a time while the subscriber may still send, request or cancel from inside
/// `receive(_:)`. The state lock is never held while calling the subscriber.
///
/// The parent's closures are held strongly until the subscriber cancels or the conduit finishes, so a live
/// subscription keeps its parent alive, as on iOS: a subscriber that requests later still gets the replayed value
/// even if nothing else holds the parent.
final class BroadcastConduit<Output, Failure: Error>: Subscription, CustomStringConvertible {
    private let lock = CombineLock()
    private let deliveryLock = CombineRecursiveLock()
    private var downstream: AnySubscriber<Output, Failure>?
    private var demand = DemandCounter()
    /// Whether the parent's current value is owed to the subscriber once it has demand.
    private var owesCurrentValue: Bool
    private var currentValue: (() -> Output?)?
    private var onCancel: ((BroadcastConduit) -> Void)?

    /// - Parameters:
    ///   - currentValue: For replaying parents (`CurrentValueSubject`, `@Published`), reads the value to replay;
    ///     nil when the parent has no current value.
    ///   - onCancel: Called once if the subscriber cancels, for the parent to forget this conduit.
    init<S: Subscriber>(
        _ subscriber: S,
        currentValue: (() -> Output?)? = nil,
        onCancel: @escaping (BroadcastConduit) -> Void
    ) where S.Input == Output, S.Failure == Failure {
        downstream = AnySubscriber(subscriber)
        self.currentValue = currentValue
        owesCurrentValue = currentValue != nil
        self.onCancel = onCancel
    }

    var description: String { "Conduit" }

    /// Hands the subscriber this subscription. Call once, after the parent has recorded the conduit.
    func attach() {
        attach { true }
    }

    /// Records the conduit with the parent and hands the subscriber this subscription, holding the delivery lock
    /// across both so a completion sent from another thread right after `register` can't reach the subscriber
    /// before its subscription does.
    ///
    /// - Parameter register: Records the conduit under the parent's lock; returns false if the parent can't take
    ///   it (it has completed), in which case the subscriber is not handed this subscription.
    /// - Returns: The value `register` returned.
    @discardableResult
    func attach(registering register: () -> Bool) -> Bool {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        guard register() else { return false }
        guard let downstream = lock.withLock({ self.downstream }) else { return true }
        downstream.receive(subscription: self)
        return true
    }

    /// Delivers a value if the subscriber has demand for it; returns whether it did.
    @discardableResult
    func offer(_ value: Output) -> Bool {
        lock.lock()
        guard downstream != nil else {
            lock.unlock()
            return false
        }
        guard demand.consumeOne() else {
            if currentValue != nil { owesCurrentValue = true }
            lock.unlock()
            return false
        }
        owesCurrentValue = false
        lock.unlock()
        deliver(value)
        return true
    }

    /// Sends the completion and releases the subscriber.
    func finish(_ completion: Subscribers.Completion<Failure>) {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        let downstream: AnySubscriber<Output, Failure>? = lock.withLock {
            defer { self.downstream = nil; onCancel = nil; currentValue = nil }
            return self.downstream
        }
        downstream?.receive(completion: completion)
    }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        lock.lock()
        guard downstream != nil else {
            lock.unlock()
            return
        }
        demand.add(more)
        guard owesCurrentValue, let currentValue = self.currentValue else {
            lock.unlock()
            return
        }
        lock.unlock()
        // The parent may hold its own lock while reading; call it without ours.
        guard let value = currentValue() else { return }
        lock.lock()
        guard downstream != nil, owesCurrentValue, demand.consumeOne() else {
            lock.unlock()
            return
        }
        owesCurrentValue = false
        lock.unlock()
        deliver(value)
    }

    func cancel() {
        let onCancel: ((BroadcastConduit) -> Void)? = lock.withLock {
            guard downstream != nil else { return nil }
            downstream = nil
            currentValue = nil
            defer { self.onCancel = nil }
            return self.onCancel
        }
        onCancel?(self)
    }

    private func deliver(_ value: Output) {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        // The subscriber may have cancelled while another thread was delivering.
        guard let downstream = lock.withLock({ self.downstream }) else { return }
        let more = downstream.receive(value)
        guard more > 0 else { return }
        lock.withLock {
            if self.downstream != nil { demand.add(more) }
        }
    }
}

/// The subscribers of a broadcasting publisher, in subscription order, and its completion. Not thread-safe on its
/// own: the parent guards it with its lock and calls the conduits after unlocking.
struct ConduitList<Output, Failure: Error> {
    private(set) var conduits: [BroadcastConduit<Output, Failure>] = []
    private(set) var completion: Subscribers.Completion<Failure>?

    var isActive: Bool { completion == nil }

    mutating func append(_ conduit: BroadcastConduit<Output, Failure>) { conduits.append(conduit) }

    mutating func remove(_ conduit: BroadcastConduit<Output, Failure>) {
        if let index = conduits.firstIndex(where: { $0 === conduit }) { conduits.remove(at: index) }
    }

    /// Records the completion and returns the conduits to finish, or nil if already complete.
    mutating func complete(_ completion: Subscribers.Completion<Failure>) -> [BroadcastConduit<Output, Failure>]? {
        guard self.completion == nil else { return nil }
        self.completion = completion
        defer { conduits = [] }
        return conduits
    }
}

extension Subscriber {
    /// Sends an empty subscription and then a completion, for a publisher that's already done.
    func receiveImmediateCompletion(_ completion: Subscribers.Completion<Failure>) {
        receive(subscription: Subscriptions.empty)
        receive(completion: completion)
    }
}
