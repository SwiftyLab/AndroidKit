// Subscriptions for publishers that produce their values themselves: one value, or the elements of a sequence.

/// Sends one value and then `.finished` as soon as the subscriber requests anything. Used by `Just`,
/// `Optional.Publisher`, `Result.Publisher` and `Future`; reusable by any publisher with a single known value.
final class SingleValueSubscription<Downstream: Subscriber>: Subscription, CustomStringConvertible {
    private let lock = CombineLock()
    private var downstream: Downstream?
    private var value: Downstream.Input?

    init(_ value: Downstream.Input, downstream: Downstream) {
        self.value = value
        self.downstream = downstream
    }

    var description: String { "Just" }

    func request(_ demand: Subscribers.Demand) {
        guard demand > 0 else { return }
        let taken: (Downstream, Downstream.Input)? = lock.withLock {
            guard let downstream, let value else { return nil }
            self.downstream = nil
            self.value = nil
            return (downstream, value)
        }
        guard let (downstream, value) = taken else { return }
        _ = downstream.receive(value)
        downstream.receive(completion: .finished)
    }

    func cancel() {
        lock.withLock {
            downstream = nil
            value = nil
        }
    }
}

/// Sends a sequence's elements as demand allows, then `terminal` right after the last one (without waiting for
/// more demand). Requests made from inside `receive(_:)` add to the demand of the loop already running instead of
/// recursing. Used by `Publishers.Sequence` and `Record`.
final class SequenceSubscription<Downstream: Subscriber, Elements: Swift.Sequence>: Subscription, CustomStringConvertible
where Elements.Element == Downstream.Input {
    private let lock = CombineLock()
    private var downstream: Downstream?
    private var iterator: Elements.Iterator
    /// The element after the one about to be sent, read ahead so the completion can follow the last element.
    private var nextElement: Elements.Element?
    private let terminal: Subscribers.Completion<Downstream.Failure>
    private var demand = DemandCounter()
    private var isEmitting = false

    /// Subscribes `downstream`: sends the terminal completion straight away if the sequence is empty, and a
    /// subscription otherwise.
    static func start(
        _ elements: Elements,
        then terminal: Subscribers.Completion<Downstream.Failure>,
        downstream: Downstream
    ) {
        var iterator = elements.makeIterator()
        guard let first = iterator.next() else {
            downstream.receiveImmediateCompletion(terminal)
            return
        }
        let subscription = SequenceSubscription(iterator: iterator, first: first, terminal: terminal, downstream: downstream)
        downstream.receive(subscription: subscription)
    }

    private init(
        iterator: Elements.Iterator,
        first: Elements.Element,
        terminal: Subscribers.Completion<Downstream.Failure>,
        downstream: Downstream
    ) {
        self.iterator = iterator
        nextElement = first
        self.terminal = terminal
        self.downstream = downstream
    }

    var description: String { "Sequence" }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        lock.lock()
        guard downstream != nil else {
            lock.unlock()
            return
        }
        demand.add(more)
        // A request from inside receive(_:) only adds demand; the running loop sends the values.
        guard !isEmitting else {
            lock.unlock()
            return
        }
        isEmitting = true
        while let downstream = self.downstream, let element = nextElement, demand.consumeOne() {
            // Only the emitting thread touches the iterator, so it can run (user code) without the lock.
            lock.unlock()
            let following = iterator.next()
            lock.lock()
            guard self.downstream != nil else { break }
            nextElement = following
            if following == nil { self.downstream = nil }
            lock.unlock()

            let extra = downstream.receive(element)
            if following == nil {
                downstream.receive(completion: terminal)
                lock.lock()
                break
            }
            lock.lock()
            if self.downstream != nil { demand.add(extra) }
        }
        isEmitting = false
        lock.unlock()
    }

    func cancel() {
        lock.withLock {
            downstream = nil
            nextElement = nil
        }
    }
}
