// Shared machinery for the operators that subscribe to more than one publisher (merge, combineLatest, zip,
// flatMap, switchToLatest): a subscription that serializes its deliveries downstream by draining, and the small
// subscriber each upstream is attached through.

/// The subscription handed downstream by an operator with several upstreams.
///
/// Upstream events from any thread only update state under `lock` and then call `drain()`. One thread at a time
/// drains: it asks `nextAction()` what to send, sends it with the lock released, and repeats until there's nothing
/// left. A thread that calls `drain()` while another is draining returns at once, and the running loop picks up
/// what it changed, so the downstream subscriber is never called concurrently or re-entrantly from a request it
/// makes inside `receive(_:)`.
///
/// Subclasses override:
/// - `nextAction()` (required, lock held): the next value (only while `demand.canSend`) or completion to send.
/// - `takeUpstreams()` (required, lock held): hand over and forget every upstream subscription, for cancelling.
/// - `demandAdded(_:)`: the downstream granted more demand, by `request(_:)` or by returning it from a value.
/// - `didDeliver(tag:)`: a value tagged with `tag` was delivered.
/// - `didTerminate()`: release resources; runs once, however the subscription ended.
///
/// Call `start()` once to hand the subscription downstream; nothing is delivered before that.
class DrainingSubscription<Downstream: Subscriber>: Subscription, CustomStringConvertible {
    enum Action {
        /// Sends a value downstream; the base class uses up one demand for it.
        case value(Downstream.Input, tag: Int)
        /// Ends the stream: upstreams are cancelled, then the completion is sent.
        case completion(Subscribers.Completion<Downstream.Failure>)
    }

    let downstream: Downstream
    /// Guards the base state and the subclass's own state. Never call out while holding it.
    let lock = CombineLock()
    /// Demand the downstream has granted and not yet used. Guarded by `lock`.
    var demand = DemandCounter()
    /// Whether the subscription has been cancelled or completed. Guarded by `lock`.
    private(set) var isTerminal = false
    private var isDraining = false
    private var isStarted = false

    init(downstream: Downstream) {
        self.downstream = downstream
    }

    var description: String { "\(type(of: self))" }

    /// Hands this subscription downstream, then sends whatever is already waiting.
    final func start() {
        downstream.receive(subscription: self)
        lock.withLock { isStarted = true }
        drain()
    }

    final func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        lock.lock()
        guard !isTerminal else {
            lock.unlock()
            return
        }
        demand.add(more)
        lock.unlock()
        demandAdded(more)
        drain()
    }

    final func cancel() {
        let upstreams: [Subscription]? = lock.withLock {
            guard !isTerminal else { return nil }
            isTerminal = true
            return takeUpstreams()
        }
        guard let upstreams else { return }
        for upstream in upstreams { upstream.cancel() }
        didTerminate()
    }

    /// Sends values and the completion downstream while `nextAction()` has any. Safe to call from any thread at
    /// any time, including from inside a delivery.
    final func drain() {
        lock.lock()
        guard isStarted, !isDraining else {
            lock.unlock()
            return
        }
        isDraining = true
        while !isTerminal, let action = nextAction() {
            switch action {
            case .value(let value, let tag):
                _ = demand.consumeOne()
                lock.unlock()
                let extra = downstream.receive(value)
                lock.lock()
                let addsDemand = extra > 0 && !isTerminal
                if addsDemand { demand.add(extra) }
                lock.unlock()
                didDeliver(tag: tag)
                if addsDemand { demandAdded(extra) }
                lock.lock()
            case .completion(let completion):
                isTerminal = true
                let upstreams = takeUpstreams()
                isDraining = false
                lock.unlock()
                for upstream in upstreams { upstream.cancel() }
                downstream.receive(completion: completion)
                didTerminate()
                return
            }
        }
        isDraining = false
        lock.unlock()
    }

    // MARK: Hooks

    /// What to send next, or nil when nothing can be sent now. Called with `lock` held.
    func nextAction() -> Action? {
        fatalError("\(type(of: self)) must override nextAction()")
    }

    /// Returns every upstream subscription still held and forgets them. Called with `lock` held.
    func takeUpstreams() -> [Subscription] {
        fatalError("\(type(of: self)) must override takeUpstreams()")
    }

    /// The downstream granted `demand` more. Called without the lock.
    func demandAdded(_ demand: Subscribers.Demand) {}

    /// A value from `nextAction()` was delivered. Called without the lock.
    func didDeliver(tag: Int) {}

    /// Called once, without the lock, after the subscription was cancelled or completed.
    func didTerminate() {}
}

/// The subscriber an operator attaches to each of its upstreams. It passes the events on to closures and drops them
/// after the completion, which also breaks the reference cycle back to the operator.
final class InnerSubscriber<Input, Failure: Error>: Subscriber, CustomStringConvertible {
    private struct Handlers {
        let subscription: (Subscription) -> Void
        let value: (Input) -> Subscribers.Demand
        let completion: (Subscribers.Completion<Failure>) -> Void
    }

    private let lock = CombineLock()
    private var handlers: Handlers?
    let description: String

    init(
        _ description: String,
        receiveSubscription: @escaping (Subscription) -> Void,
        receiveValue: @escaping (Input) -> Subscribers.Demand,
        receiveCompletion: @escaping (Subscribers.Completion<Failure>) -> Void
    ) {
        self.description = description
        handlers = Handlers(subscription: receiveSubscription, value: receiveValue, completion: receiveCompletion)
    }

    func receive(subscription: Subscription) {
        guard let handlers = lock.withLock({ handlers }) else {
            subscription.cancel()
            return
        }
        handlers.subscription(subscription)
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        guard let handlers = lock.withLock({ handlers }) else { return .none }
        return handlers.value(input)
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        let handlers: Handlers? = lock.withLock {
            defer { self.handlers = nil }
            return self.handlers
        }
        handlers?.completion(completion)
    }

    /// Stops passing events on, for when the operator no longer cares about this upstream.
    func detach() {
        lock.withLock { handlers = nil }
    }
}

/// The subscription of merge, combineLatest and zip: a fixed number of upstreams with the same failure type, each
/// given every bit of demand the downstream grants. Subclasses store the values (`record(_:at:)`), say what to send
/// (`nextOutput()`) and when the stream is over (`isExhausted`); this class handles subscriptions, demand,
/// failures and completion.
class MultiUpstreamSubscription<Value, Downstream: Subscriber>: DrainingSubscription<Downstream> {
    /// Each upstream's subscription, once it has arrived and until that upstream completes.
    private var upstreams: [Subscription?]
    /// Whether each upstream has completed. Guarded by `lock`.
    private(set) var finished: [Bool]
    /// All the demand forwarded so far, given in one go to an upstream whose subscription arrives late.
    private var forwarded = Subscribers.Demand.none
    private var failure: Downstream.Failure?

    init(downstream: Downstream, count: Int) {
        upstreams = Array(repeating: nil, count: count)
        finished = Array(repeating: false, count: count)
        super.init(downstream: downstream)
    }

    /// The subscriber to attach to upstream `index`; `convert` turns its values into the stored `Value`.
    final func child<Input>(
        at index: Int,
        _ convert: @escaping (Input) -> Value
    ) -> InnerSubscriber<Input, Downstream.Failure> {
        InnerSubscriber(
            description,
            receiveSubscription: { [self] in upstreamSubscribed($0, at: index) },
            receiveValue: { [self] in upstreamSent(convert($0), at: index) },
            receiveCompletion: { [self] in upstreamCompleted($0, at: index) }
        )
    }

    // MARK: Subclass hooks (all called with the lock held)

    /// Stores a value from upstream `index`.
    func record(_ value: Value, at index: Int) {
        fatalError("\(type(of: self)) must override record(_:at:)")
    }

    /// Takes the next output if one is ready. Called only while there is demand.
    func nextOutput() -> Downstream.Input? {
        fatalError("\(type(of: self)) must override nextOutput()")
    }

    /// Whether the stream should finish now (no more output is possible or none is left). Called after
    /// `nextOutput()` had nothing to send or there was no demand.
    var isExhausted: Bool {
        fatalError("\(type(of: self)) must override isExhausted")
    }

    // MARK: Upstream events

    private func upstreamSubscribed(_ subscription: Subscription, at index: Int) {
        lock.lock()
        guard !isTerminal, !finished[index], upstreams[index] == nil else {
            lock.unlock()
            subscription.cancel()
            return
        }
        upstreams[index] = subscription
        let pending = forwarded
        lock.unlock()
        if pending > 0 { subscription.request(pending) }
    }

    private func upstreamSent(_ value: Value, at index: Int) -> Subscribers.Demand {
        lock.lock()
        guard !isTerminal, !finished[index] else {
            lock.unlock()
            return .none
        }
        record(value, at: index)
        lock.unlock()
        drain()
        return .none
    }

    private func upstreamCompleted(_ completion: Subscribers.Completion<Downstream.Failure>, at index: Int) {
        lock.lock()
        guard !isTerminal, !finished[index] else {
            lock.unlock()
            return
        }
        finished[index] = true
        upstreams[index] = nil
        if case .failure(let error) = completion, failure == nil { failure = error }
        lock.unlock()
        drain()
    }

    // MARK: DrainingSubscription

    override final func nextAction() -> Action? {
        if let failure { return .completion(.failure(failure)) }
        if demand.canSend, let output = nextOutput() { return .value(output, tag: 0) }
        return isExhausted ? .completion(.finished) : nil
    }

    override final func takeUpstreams() -> [Subscription] {
        defer { upstreams = upstreams.map { _ in nil } }
        return upstreams.compactMap { $0 }
    }

    override final func demandAdded(_ demand: Subscribers.Demand) {
        let targets: [Subscription] = lock.withLock {
            guard !isTerminal else { return [] }
            forwarded += demand
            return upstreams.compactMap { $0 }
        }
        for upstream in targets { upstream.request(demand) }
    }
}

/// A first-in, first-out buffer with amortized O(1) removal from the front.
struct FIFOBuffer<Element> {
    private var storage: [Element] = []
    private var head = 0

    var isEmpty: Bool { head == storage.count }
    var count: Int { storage.count - head }

    mutating func append(_ element: Element) { storage.append(element) }

    mutating func popFirst() -> Element? {
        guard head < storage.count else { return nil }
        let element = storage[head]
        head += 1
        if head >= 32, head * 2 >= storage.count {
            storage.removeFirst(head)
            head = 0
        }
        return element
    }

    mutating func removeAll() {
        storage = []
        head = 0
    }
}
