// The shared subscription behind the operators that boil a whole stream down to at most one value: reduce, collect,
// count, contains, allSatisfy, min/max, first and last.

/// What a reducing operator wants after seeing one value.
enum ReduceStep<Failure: Error> {
    /// Keep going.
    case proceed
    /// The result is known: cancel upstream and deliver it.
    case finish
    /// A throwing closure failed: cancel upstream and fail.
    case fail(Failure)
}

/// One subscription of a reducing operator.
///
/// It asks upstream for everything (`.unlimited`) as soon as the subscriber is attached, feeds each value to
/// `accumulate(_:)` and, when upstream finishes (or `accumulate(_:)` returns `.finish`), sends `result()` followed by
/// `.finished`. The result waits for the subscriber's first request if none has come yet. A failure is passed on
/// straight away and drops the partial result.
///
/// Subclasses override `accumulate(_:)` and `result()` and keep their running state in their own properties. Both are
/// only called from upstream's serialized deliveries, so that state needs no lock.
class ReducingSubscription<Input, UpstreamFailure: Error, Downstream: Subscriber>: Subscriber, Subscription,
    CustomStringConvertible
{
    private enum State {
        case awaitingSubscription
        case subscribed(Subscription)
        /// Upstream is done; the result is being computed outside the lock.
        case completing
        /// The result is ready but the subscriber hasn't asked for anything yet.
        case awaitingDemand(Downstream.Input)
        case done
    }

    let downstream: Downstream
    private let mapFailure: (UpstreamFailure) -> Downstream.Failure
    private let lock = CombineLock()
    private var state = State.awaitingSubscription
    private var hasDemand = false

    init(downstream: Downstream, mapFailure: @escaping (UpstreamFailure) -> Downstream.Failure) {
        self.downstream = downstream
        self.mapFailure = mapFailure
    }

    var description: String { "\(type(of: self))" }

    // MARK: Hooks

    /// Folds one value into the running result. Subclasses must override.
    func accumulate(_ input: Input) -> ReduceStep<Downstream.Failure> {
        fatalError("\(type(of: self)) must override accumulate(_:)")
    }

    /// The value to send when the stream ends normally, or nil to just finish. Subclasses must override.
    func result() -> Downstream.Input? {
        fatalError("\(type(of: self)) must override result()")
    }

    // MARK: Subscriber

    final func receive(subscription: Subscription) {
        lock.lock()
        guard case .awaitingSubscription = state else {
            lock.unlock()
            subscription.cancel()
            return
        }
        state = .subscribed(subscription)
        lock.unlock()
        downstream.receive(subscription: self)
        // Ask for everything only once the subscriber holds its subscription, so a synchronous upstream can't deliver
        // the result before the subscriber is ready, and not at all if it cancelled straight away.
        let stillSubscribed: Bool = lock.withLock {
            if case .subscribed = state { return true }
            return false
        }
        if stillSubscribed { subscription.request(.unlimited) }
    }

    final func receive(_ input: Input) -> Subscribers.Demand {
        lock.lock()
        guard case .subscribed = state else {
            lock.unlock()
            return .none
        }
        lock.unlock()
        switch accumulate(input) {
        case .proceed:
            break
        case .finish:
            if let upstream = leaveSubscribed() {
                upstream.cancel()
                end(with: .finished)
            }
        case .fail(let error):
            if let upstream = leaveSubscribed() {
                upstream.cancel()
                end(with: .failure(error))
            }
        }
        return .none
    }

    final func receive(completion: Subscribers.Completion<UpstreamFailure>) {
        guard leaveSubscribed() != nil else { return }
        end(with: completion.mapError(mapFailure))
    }

    // MARK: Subscription

    final func request(_ demand: Subscribers.Demand) {
        guard demand > 0 else { return }
        lock.lock()
        hasDemand = true
        guard case .awaitingDemand(let value) = state else {
            lock.unlock()
            return
        }
        state = .done
        lock.unlock()
        _ = downstream.receive(value)
        downstream.receive(completion: .finished)
    }

    final func cancel() {
        let upstream: Subscription? = lock.withLock {
            defer { state = .done }
            if case .subscribed(let subscription) = state { return subscription }
            return nil
        }
        upstream?.cancel()
    }

    // MARK: Private

    /// Moves from `.subscribed` to `.completing`, returning the upstream subscription, or nil if the subscription
    /// had already moved on.
    private func leaveSubscribed() -> Subscription? {
        lock.withLock {
            guard case .subscribed(let subscription) = state else { return nil }
            state = .completing
            return subscription
        }
    }

    private func end(with completion: Subscribers.Completion<Downstream.Failure>) {
        switch completion {
        case .failure:
            guard finishCompleting() else { return }
            downstream.receive(completion: completion)
        case .finished:
            let value = result()
            lock.lock()
            guard case .completing = state else {
                lock.unlock()
                return
            }
            if let value, !hasDemand {
                state = .awaitingDemand(value)
                lock.unlock()
                return
            }
            state = .done
            lock.unlock()
            if let value { _ = downstream.receive(value) }
            downstream.receive(completion: .finished)
        }
    }

    /// Moves from `.completing` to `.done`, returning false if the subscriber cancelled meanwhile.
    private func finishCompleting() -> Bool {
        lock.withLock {
            guard case .completing = state else { return false }
            state = .done
            return true
        }
    }
}

/// A reducing subscription described by closures: a running `State`, a step that folds one value into it, and a
/// final conversion of the state into the result (nil to just finish). Every reducing operator uses it.
final class ClosureReducer<Input, UpstreamFailure: Error, Downstream: Subscriber, State>:
    ReducingSubscription<Input, UpstreamFailure, Downstream>
{
    private var state: State
    private let step: (inout State, Input) -> ReduceStep<Downstream.Failure>
    private let output: (State) -> Downstream.Input?
    private let name: String

    init(
        downstream: Downstream,
        name: String,
        initial: State,
        mapFailure: @escaping (UpstreamFailure) -> Downstream.Failure,
        step: @escaping (inout State, Input) -> ReduceStep<Downstream.Failure>,
        output: @escaping (State) -> Downstream.Input?
    ) {
        state = initial
        self.step = step
        self.output = output
        self.name = name
        super.init(downstream: downstream, mapFailure: mapFailure)
    }

    override var description: String { name }

    override func accumulate(_ input: Input) -> ReduceStep<Downstream.Failure> { step(&state, input) }

    override func result() -> Downstream.Input? { output(state) }
}

extension ReduceStep where Failure == Error {
    /// Runs a throwing step: `.fail` if it throws, otherwise what it returns.
    static func attempt(_ body: () throws -> ReduceStep) -> ReduceStep {
        do { return try body() } catch { return .fail(error) }
    }
}
