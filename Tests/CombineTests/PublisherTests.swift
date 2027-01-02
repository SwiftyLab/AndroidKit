// Tests for the publishers that produce values themselves: Just, Empty, Fail, Deferred, Future, Record,
// Publishers.Sequence, Result.Publisher and Optional.Publisher.
import Combine
import Foundation
import XCTest

final class PublisherTests: XCTestCase {
    typealias Event<T> = RecordingSubscriber<T, Never>.Event

    // MARK: Just

    func testJustWaitsForDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        Just(5).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.none)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(5), .completion(.finished)])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values, [5], "Sent once")
    }

    func testJustCancelBeforeDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        Just(5).subscribe(recorder)
        recorder.cancel()
        recorder.request(.unlimited)
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testJustEquatable() {
        XCTAssertEqual(Just(1), Just(1))
        XCTAssertNotEqual(Just(1), Just(2))
        XCTAssertEqual(Just(3).output, 3)
    }

    // MARK: Empty and Fail

    func testEmptyCompletesImmediately() {
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        Empty<Int, TestError>().subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testEmptyNeverCompleting() {
        let recorder = RecordingSubscriber<Int, Never>()
        Empty(completeImmediately: false, outputType: Int.self, failureType: Never.self).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription])
        XCTAssertEqual(Empty<Int, Never>(), Empty<Int, Never>(completeImmediately: true))
        XCTAssertNotEqual(Empty<Int, Never>(), Empty<Int, Never>(completeImmediately: false))
    }

    func testFailFailsImmediatelyWithoutDemand() {
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        Fail(outputType: Int.self, failure: TestError.failed).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
        XCTAssertEqual(Fail<Int, TestError>(error: .other), Fail<Int, TestError>(error: .other))
    }

    // MARK: Deferred

    func testDeferredMakesPublisherPerSubscriber() {
        var made = 0
        let deferred = Deferred { () -> Just<Int> in
            made += 1
            return Just(made)
        }
        XCTAssertEqual(made, 0)
        let first = RecordingSubscriber<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        deferred.subscribe(first)
        deferred.subscribe(second)
        XCTAssertEqual(made, 2)
        XCTAssertEqual(first.values, [1])
        XCTAssertEqual(second.values, [2])
    }

    // MARK: Sequence

    func testSequenceHonoursDemandAndFinishesAfterLast() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        [1, 2, 3].publisher.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2)])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .value(3), .completion(.finished)])
    }

    func testSequenceFinishesRightAfterLastElementWithoutMoreDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        [1, 2].publisher.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    func testEmptySequenceFinishesImmediately() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        [Int]().publisher.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testSequenceDemandReturnedFromReceive() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1), demandPerValue: { $0 < 3 ? .max(1) : .none })
        (1...5).publisher.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 2, 3])
        XCTAssertEqual(recorder.completions, [])
    }

    func testSequenceReentrantRequestDoesNotRecurse() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        var depth = 0
        var maxDepth = 0
        recorder.onValue = { _ in
            depth += 1
            maxDepth = max(maxDepth, depth)
            recorder.request(.max(1))
            depth -= 1
        }
        (1...1000).publisher.subscribe(recorder)
        XCTAssertEqual(recorder.values.count, 1000)
        XCTAssertEqual(recorder.completions, [.finished])
        XCTAssertEqual(maxDepth, 1)
    }

    func testSequenceCancelFromInsideReceive() {
        let recorder = RecordingSubscriber<Int, Never>()
        recorder.onValue = { if $0 == 2 { recorder.cancel() } }
        (1...5).publisher.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 2])
        XCTAssertEqual(recorder.completions, [])
    }

    func testSequenceIteratesAfreshPerSubscriber() {
        let publisher = Publishers.Sequence<[String], TestError>(sequence: ["a", "b"])
        let first = RecordingSubscriber<String, TestError>()
        let second = RecordingSubscriber<String, TestError>()
        publisher.subscribe(first)
        publisher.subscribe(second)
        XCTAssertEqual(first.values, ["a", "b"])
        XCTAssertEqual(second.values, ["a", "b"])
        XCTAssertEqual(publisher, Publishers.Sequence(sequence: ["a", "b"]))
    }

    func testSequenceConcurrentRequestsDeliverEachElementOnce() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        (0..<2000).publisher.subscribe(recorder)
        DispatchQueue.concurrentPerform(iterations: 2000) { _ in recorder.request(.max(1)) }
        XCTAssertEqual(recorder.values, Array(0..<2000))
        XCTAssertEqual(recorder.completions, [.finished])
    }

    // MARK: Record

    func testRecordReplaysValuesThenCompletion() {
        let record = Record<Int, TestError> { recording in
            recording.receive(1)
            recording.receive(2)
            recording.receive(completion: .failure(.failed))
        }
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1))
        record.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1)])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.failure(.failed))])
    }

    func testRecordOpenRecordingFinishes() {
        let record = Record<Int, Never> { $0.receive(7) }
        XCTAssertEqual(record.recording.output, [7])
        XCTAssertEqual(record.recording.completion, .finished)
        let empty = Record<Int, TestError>(output: [], completion: .failure(.other))
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        empty.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.other))])
    }

    func testRecordCodable() throws {
        struct CodableError: Error, Codable, Equatable {}
        let record = Record<String, CodableError>(output: ["x", "y"], completion: .failure(CodableError()))
        let decoded = try JSONDecoder().decode(Record<String, CodableError>.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(decoded.recording.output, ["x", "y"])
        XCTAssertEqual(decoded.recording.completion, .failure(CodableError()))
    }

    // MARK: Result and Optional

    func testResultPublisher() {
        let success = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        Result<Int, TestError>.success(3).publisher.subscribe(success)
        XCTAssertEqual(success.events, [.subscription])
        success.request(.max(1))
        XCTAssertEqual(success.events, [.subscription, .value(3), .completion(.finished)])

        let failure = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        Result<Int, TestError>.Publisher(TestError.failed).subscribe(failure)
        XCTAssertEqual(failure.events, [.subscription, .completion(.failure(.failed))])
        XCTAssertEqual(Result<Int, TestError>.Publisher(4), Result<Int, TestError>.Publisher(.success(4)))
    }

    func testOptionalPublisher() {
        let some = RecordingSubscriber<Int, Never>()
        Optional(9).publisher.subscribe(some)
        XCTAssertEqual(some.events, [.subscription, .value(9), .completion(.finished)])

        let none = RecordingSubscriber<Int, Never>(initialDemand: .none)
        Optional<Int>.none.publisher.subscribe(none)
        XCTAssertEqual(none.events, [.subscription, .completion(.finished)])
    }

    func testOptionalPublisherCountIsAnOptionalPublisher() {
        let some: Optional<Int>.Publisher = Optional("a").publisher.count()
        XCTAssertEqual(some.output, 1)
        XCTAssertNil(Optional<String>.none.publisher.count().output, "No value to count sends nothing, as on iOS")
    }

    // MARK: Future

    func testFutureRunsClosureEagerlyOnceAndReplays() {
        var runs = 0
        var promise: Future<Int, TestError>.Promise?
        let future = Future<Int, TestError> { runs += 1; promise = $0 }
        XCTAssertEqual(runs, 1)
        let early = RecordingSubscriber<Int, TestError>()
        future.subscribe(early)
        XCTAssertEqual(early.events, [.subscription])
        promise?(.success(1))
        promise?(.success(2))
        promise?(.failure(.failed))
        XCTAssertEqual(early.events, [.subscription, .value(1), .completion(.finished)])

        let late = RecordingSubscriber<Int, TestError>()
        future.subscribe(late)
        XCTAssertEqual(late.events, [.subscription, .value(1), .completion(.finished)])
        XCTAssertEqual(runs, 1)
    }

    func testFutureValueWaitsForDemand() {
        let future = Future<Int, Never> { $0(.success(4)) }
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        future.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(4), .completion(.finished)])
    }

    func testFutureFailureDoesNotWaitForDemand() {
        var promise: Future<Int, TestError>.Promise?
        let future = Future<Int, TestError> { promise = $0 }
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        future.subscribe(recorder)
        promise?(.failure(.other))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.other))])
    }

    func testFutureCancelledSubscriberGetsNothing() {
        var promise: Future<Int, Never>.Promise?
        let future = Future<Int, Never> { promise = $0 }
        let recorder = RecordingSubscriber<Int, Never>()
        future.subscribe(recorder)
        recorder.cancel()
        promise?(.success(1))
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testFutureFulfilledFromAnotherThread() {
        let future = Future<String, Never> { promise in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { promise(.success("done")) }
        }
        let finished = expectation(description: "finished")
        var received: [String] = []
        let cancellable = future.sink(receiveCompletion: { _ in finished.fulfill() }, receiveValue: { received.append($0) })
        wait(for: [finished], timeout: 5)
        XCTAssertEqual(received, ["done"])
        _ = cancellable
    }

    func testFutureSubscribeRacingFailureGetsSubscriptionFirst() {
        var outOfOrder = 0
        for _ in 0..<20_000 {
            var promise: Future<Int, TestError>.Promise?
            let future = Future<Int, TestError> { promise = $0 }
            let fulfil = promise!
            let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
            DispatchQueue.concurrentPerform(iterations: 2) { index in
                if index == 0 { future.subscribe(recorder) } else { fulfil(.failure(.failed)) }
            }
            if let first = recorder.events.first, case .subscription = first {} else { outOfOrder += 1 }
            XCTAssertEqual(recorder.completions, [.failure(.failed)])
        }
        XCTAssertEqual(outOfOrder, 0)
    }

    func testFutureForgetsCancelledSubscribers() {
        let future = Future<Int, Never> { _ in }
        for _ in 0..<100 { future.sink { _ in }.cancel() }
        let waiting = Mirror(reflecting: future).children.first { $0.label == "waiting" }?.value
        XCTAssertNotNil(waiting)
        XCTAssertEqual((waiting as? [Any])?.count, 0, "cancelled subscriptions don't pile up")
    }
}
