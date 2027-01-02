// Test doubles shared by the Combine tests: a subscriber that records what it receives and a publisher driven by
// hand. Operator and scheduler tests can reuse them.
import Combine
import Foundation
import XCTest

/// An error to fail streams with.
enum TestError: Error, Equatable {
    case failed
    case other
}

/// A subscriber that records every event, asks for `initialDemand` when subscribed and returns
/// `demandPerValue(value)` from each value. Thread-safe, so it can watch publishers driven from several threads.
final class RecordingSubscriber<Input, Failure: Error>: Subscriber, Cancellable {
    enum Event {
        case subscription
        case value(Input)
        case completion(Subscribers.Completion<Failure>)
    }

    private let lock = NSLock()
    private var recorded: [Event] = []
    private var storedSubscription: Subscription?
    private let initialDemand: Subscribers.Demand
    private let demandPerValue: (Input) -> Subscribers.Demand
    /// Runs after a value is recorded, before the demand is returned: a place to re-enter the publisher.
    var onValue: ((Input) -> Void)?
    /// Runs after the subscription is recorded, before the initial request.
    var onSubscribe: ((Subscription) -> Void)?
    var onCompletion: ((Subscribers.Completion<Failure>) -> Void)?

    init(
        initialDemand: Subscribers.Demand = .unlimited,
        demandPerValue: @escaping (Input) -> Subscribers.Demand = { _ in .none }
    ) {
        self.initialDemand = initialDemand
        self.demandPerValue = demandPerValue
    }

    var events: [Event] { lock.locked { recorded } }
    var subscription: Subscription? { lock.locked { storedSubscription } }

    var values: [Input] {
        events.compactMap { if case .value(let value) = $0 { return value } else { return nil } }
    }

    var completions: [Subscribers.Completion<Failure>] {
        events.compactMap { if case .completion(let completion) = $0 { return completion } else { return nil } }
    }

    var subscriptionCount: Int {
        events.filter { if case .subscription = $0 { return true } else { return false } }.count
    }

    func receive(subscription: Subscription) {
        lock.locked {
            recorded.append(.subscription)
            storedSubscription = subscription
        }
        onSubscribe?(subscription)
        if initialDemand > 0 { subscription.request(initialDemand) }
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        lock.locked { recorded.append(.value(input)) }
        onValue?(input)
        return demandPerValue(input)
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        lock.locked { recorded.append(.completion(completion)) }
        onCompletion?(completion)
    }

    func request(_ demand: Subscribers.Demand) { subscription?.request(demand) }

    func cancel() { subscription?.cancel() }
}

extension RecordingSubscriber.Event: Equatable where Input: Equatable, Failure: Equatable {}

/// A publisher a test drives by hand. It accepts subscribers, hands each a subscription that records the demand
/// requested and cancellations, and sends values through `send(_:)`.
final class ManualPublisher<Output, Failure: Error>: Publisher {
    final class ManualSubscription: Subscription {
        private let lock = NSLock()
        private var requestedDemands: [Subscribers.Demand] = []
        private var cancels = 0

        var requested: [Subscribers.Demand] { lock.locked { requestedDemands } }
        var cancelCount: Int { lock.locked { cancels } }
        var totalDemand: Subscribers.Demand { requested.reduce(.none, +) }

        func request(_ demand: Subscribers.Demand) { lock.locked { requestedDemands.append(demand) } }
        func cancel() { lock.locked { cancels += 1 } }
    }

    private(set) var subscribers: [AnySubscriber<Output, Failure>] = []
    private(set) var subscriptions: [ManualSubscription] = []

    var subscription: ManualSubscription? { subscriptions.last }

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        let subscription = ManualSubscription()
        subscribers.append(AnySubscriber(subscriber))
        subscriptions.append(subscription)
        subscriber.receive(subscription: subscription)
    }

    /// Sends a value to the latest subscriber, returning the demand it gave back.
    @discardableResult
    func send(_ value: Output) -> Subscribers.Demand {
        subscribers.last?.receive(value) ?? .none
    }

    func send(completion: Subscribers.Completion<Failure>) {
        subscribers.last?.receive(completion: completion)
    }
}

/// Watches an object for deallocation.
final class WeakBox<T: AnyObject> {
    weak var object: T?
    init(_ object: T) { self.object = object }
}

extension NSLock {
    /// Runs `body` holding the lock (spelled out here rather than relying on every Foundation having `withLock`).
    func locked<Result>(_ body: () throws -> Result) rethrows -> Result {
        lock()
        defer { unlock() }
        return try body()
    }
}
