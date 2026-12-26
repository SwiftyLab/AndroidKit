// Tests for the internal base class operators build on, through a small map operator defined here.
@testable import Combine
import Foundation
import XCTest

/// A map operator built on OperatorSubscription, as an operator file would build one.
private struct TestMap<Upstream: Publisher, Output>: Publisher {
    typealias Failure = Upstream.Failure
    let upstream: Upstream
    let transform: (Upstream.Output) -> Output
    let log: TerminationLog

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        upstream.subscribe(Inner(downstream: subscriber, transform: transform, log: log))
    }

    final class Inner<Downstream: Subscriber>: OperatorSubscription<Upstream.Output, Upstream.Failure, Downstream>
    where Downstream.Input == Output, Downstream.Failure == Upstream.Failure {
        let transform: (Upstream.Output) -> Output
        let log: TerminationLog

        init(downstream: Downstream, transform: @escaping (Upstream.Output) -> Output, log: TerminationLog) {
            self.transform = transform
            self.log = log
            super.init(downstream: downstream)
        }

        override func receiveUpstream(_ input: Upstream.Output) -> Subscribers.Demand {
            downstream.receive(transform(input))
        }

        override func receiveUpstream(completion: Subscribers.Completion<Upstream.Failure>) {
            forward(completion)
        }

        override func didTerminate() { log.count += 1 }

        override var description: String { "TestMap" }
    }
}

private final class TerminationLog {
    var count = 0
}

final class OperatorSubscriptionTests: XCTestCase {
    private func makeChain(
        initialDemand: Subscribers.Demand = .unlimited
    ) -> (ManualPublisher<Int, TestError>, RecordingSubscriber<String, TestError>, TerminationLog) {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<String, TestError>(initialDemand: initialDemand, demandPerValue: { _ in .max(1) })
        let log = TerminationLog()
        TestMap(upstream: upstream, transform: { "\($0)" }, log: log).subscribe(recorder)
        return (upstream, recorder, log)
    }

    func testForwardsSubscriptionValuesDemandAndCompletion() {
        let (upstream, recorder, log) = makeChain(initialDemand: .max(2))
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        XCTAssertEqual(upstream.send(1), .max(1), "Downstream's extra demand goes back upstream")
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value("1"), .completion(.failure(.failed))])
        XCTAssertEqual(log.count, 1)
        XCTAssertEqual(recorder.subscription.map { "\($0)" }, "TestMap")
    }

    func testRequestNoneIsNotForwarded() {
        let (upstream, recorder, _) = makeChain(initialDemand: .none)
        recorder.request(.none)
        XCTAssertEqual(upstream.subscription?.requested, [])
    }

    func testCancelIsIdempotentAndStopsEverything() {
        let (upstream, recorder, log) = makeChain()
        recorder.cancel()
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(upstream.send(1), .none)
        upstream.send(completion: .finished)
        recorder.request(.max(3))
        XCTAssertEqual(recorder.events, [.subscription])
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        XCTAssertEqual(log.count, 1)
    }

    func testSecondUpstreamSubscriptionIsCancelled() {
        let (upstream, _, _) = makeChain()
        let extra = ManualPublisher<Int, TestError>.ManualSubscription()
        upstream.subscribers.last?.receive(subscription: extra)
        XCTAssertEqual(extra.cancelCount, 1)
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
    }

    func testCompletionAfterCompletionIsIgnored() {
        let (upstream, recorder, log) = makeChain()
        upstream.send(completion: .finished)
        upstream.send(completion: .failure(.failed))
        recorder.cancel()
        XCTAssertEqual(recorder.completions, [.finished])
        XCTAssertEqual(upstream.subscription?.cancelCount, 0, "Nothing to cancel after completion")
        XCTAssertEqual(log.count, 1)
    }

    func testTerminateCancelsUpstreamAndCompletesOnce() throws {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<String, TestError>()
        let log = TerminationLog()
        let inner = TestMap<ManualPublisher<Int, TestError>, String>.Inner(downstream: recorder, transform: { "\($0)" }, log: log)
        upstream.subscribe(inner)
        XCTAssertFalse(inner.isTerminated)
        XCTAssertTrue(inner.terminate(with: .failure(.other)))
        XCTAssertFalse(inner.terminate(with: .finished))
        XCTAssertTrue(inner.isTerminated)
        XCTAssertNil(inner.upstreamSubscription)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(recorder.completions, [.failure(.other)])
        XCTAssertEqual(log.count, 1)
    }

    func testCancelFromInsideDownstreamReceive() {
        let (upstream, recorder, _) = makeChain()
        recorder.onValue = { _ in recorder.cancel() }
        upstream.send(1)
        XCTAssertEqual(upstream.send(2), .none)
        XCTAssertEqual(recorder.values, ["1"])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testWithSubjectAcrossThreads() {
        let subject = PassthroughSubject<Int, TestError>()
        let log = TerminationLog()
        let lock = NSLock()
        var count = 0
        let cancellable = TestMap(upstream: subject, transform: { $0 * 2 }, log: log)
            .sink(receiveCompletion: { _ in }, receiveValue: { _ in lock.locked { count += 1 } })
        DispatchQueue.concurrentPerform(iterations: 4) { _ in
            for value in 0..<500 { subject.send(value) }
        }
        cancellable.cancel()
        subject.send(1)
        XCTAssertEqual(count, 2000)
        XCTAssertEqual(log.count, 1)
    }

    func testDemandCounter() {
        var counter = DemandCounter()
        XCTAssertFalse(counter.consumeOne())
        counter.add(.max(2))
        XCTAssertTrue(counter.canSend)
        XCTAssertTrue(counter.consumeOne())
        XCTAssertTrue(counter.consumeOne())
        XCTAssertFalse(counter.consumeOne())
        counter.add(.unlimited)
        XCTAssertTrue(counter.consumeOne())
        XCTAssertEqual(counter.demand, .unlimited)
        counter.reset()
        XCTAssertEqual(counter.demand, .none)
    }
}
