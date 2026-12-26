// Tests for the operators that boil a stream down to at most one value (reduce, collect, count, contains,
// allSatisfy, min/max, first, last), for collect(_:) and for ignoreOutput.
import Combine
import Foundation
import XCTest

final class ReducingOperatorTests: XCTestCase {
    typealias Recorder<T> = RecordingSubscriber<T, TestError>

    // MARK: Shared reducing behaviour

    func testReducerRequestsUnlimitedAfterHandingOverSubscription() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .none)
        var requestedBeforeSubscription: [Subscribers.Demand]?
        recorder.onSubscribe = { _ in requestedBeforeSubscription = upstream.subscription?.requested }
        upstream.count().subscribe(recorder)
        XCTAssertEqual(requestedBeforeSubscription, [])
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        XCTAssertEqual(upstream.send(1), .none)
    }

    func testReducerWaitsForDemandBeforeSendingResult() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .none)
        upstream.reduce(0, +).subscribe(recorder)
        upstream.send(4)
        upstream.send(5)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(9), .completion(.finished)])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events.count, 3, "The result is sent once")
    }

    func testReducerCancelledWhileWaitingForDemandSendsNothing() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .none)
        upstream.count().subscribe(recorder)
        upstream.send(completion: .finished)
        recorder.cancel()
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testReducerPassesFailureWithoutDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<[Int]>(initialDemand: .none)
        upstream.collect().subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testReducerCancelForwardsUpstreamAndDropsLaterEvents() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.count().subscribe(recorder)
        upstream.send(1)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(2)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testReducerCancelledInsideReceiveSubscriptionNeverRequests() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .none)
        recorder.onSubscribe = { $0.cancel() }
        upstream.count().subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testReducerOverSynchronousPublisher() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        (1...100).publisher.reduce(0, +).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(5050), .completion(.finished)])
    }

    // MARK: reduce / tryReduce

    func testReduceOfEmptyStreamSendsInitialValue() {
        let recorder = RecordingSubscriber<String, Never>()
        Empty<String, Never>().reduce("start") { $0 + $1 }.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value("start"), .completion(.finished)])
    }

    func testTryReduceFailsAndCancelsUpstream() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, Error>()
        upstream.tryReduce(0) { sum, value in
            if value < 0 { throw TestError.other }
            return sum + value
        }.subscribe(recorder)
        upstream.send(1)
        upstream.send(-1)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.values, [])
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: collect

    func testCollectAll() {
        let recorder = RecordingSubscriber<[Int], Never>()
        [3, 1, 2].publisher.collect().subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value([3, 1, 2]), .completion(.finished)])

        let empty = RecordingSubscriber<[Int], Never>()
        Empty<Int, Never>().collect().subscribe(empty)
        XCTAssertEqual(empty.values, [[]])
    }

    func testCollectByCountScalesDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<[Int]>(initialDemand: .max(2), demandPerValue: { _ in .max(1) })
        upstream.collect(3).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(6)])
        XCTAssertEqual(upstream.send(1), .none)
        XCTAssertEqual(upstream.send(2), .none)
        XCTAssertEqual(upstream.send(3), .max(3), "One more array is three more values")
        upstream.send(4)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value([1, 2, 3]), .value([4]), .completion(.finished)])
    }

    func testCollectByCountUnlimited() {
        let recorder = RecordingSubscriber<[Int], Never>()
        (1...7).publisher.collect(2).subscribe(recorder)
        XCTAssertEqual(recorder.values, [[1, 2], [3, 4], [5, 6], [7]])
    }

    func testCollectByCountDropsLeftoverOnFailure() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<[Int]>()
        upstream.collect(2).subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        upstream.send(3)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value([1, 2]), .completion(.failure(.failed))])
    }

    func testCollectByCountExactMultipleSendsNoEmptyArray() {
        let recorder = RecordingSubscriber<[Int], Never>()
        (1...4).publisher.collect(2).subscribe(recorder)
        XCTAssertEqual(recorder.values, [[1, 2], [3, 4]])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    // MARK: count

    func testCount() {
        let recorder = RecordingSubscriber<Int, Never>()
        ["a", "b", "c"].publisher.count().subscribe(recorder)
        XCTAssertEqual(recorder.values, [3])
        let empty = RecordingSubscriber<Int, Never>()
        Empty<Int, Never>().count().subscribe(empty)
        XCTAssertEqual(empty.events, [.subscription, .value(0), .completion(.finished)])
    }

    // MARK: contains / allSatisfy

    func testContainsStopsAtMatch() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Bool>()
        upstream.contains(2).subscribe(recorder)
        upstream.send(1)
        XCTAssertEqual(recorder.values, [])
        upstream.send(2)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(3)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(true), .completion(.finished)])
    }

    func testContainsFalseWhenFinishedWithoutMatch() {
        let recorder = RecordingSubscriber<Bool, Never>()
        [1, 3].publisher.contains(2).subscribe(recorder)
        XCTAssertEqual(recorder.values, [false])
        let empty = RecordingSubscriber<Bool, Never>()
        Empty<Int, Never>().contains { _ in true }.subscribe(empty)
        XCTAssertEqual(empty.values, [false])
    }

    func testContainsWhereAndTryContainsWhere() {
        let recorder = RecordingSubscriber<Bool, Never>()
        [1, 4, 6].publisher.contains { $0.isMultiple(of: 2) }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [true])

        let failing = RecordingSubscriber<Bool, Error>()
        [1, 2].publisher.tryContains { value in
            if value == 2 { throw TestError.failed }
            return false
        }.subscribe(failing)
        XCTAssertEqual(failing.values, [])
        XCTAssertEqual(failing.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    func testAllSatisfy() {
        let yes = RecordingSubscriber<Bool, Never>()
        [2, 4].publisher.allSatisfy { $0.isMultiple(of: 2) }.subscribe(yes)
        XCTAssertEqual(yes.values, [true])

        let empty = RecordingSubscriber<Bool, Never>()
        Empty<Int, Never>().allSatisfy { _ in false }.subscribe(empty)
        XCTAssertEqual(empty.values, [true], "An empty stream satisfies any predicate")

        let upstream = ManualPublisher<Int, TestError>()
        let no = Recorder<Bool>()
        upstream.allSatisfy { $0 < 3 }.subscribe(no)
        upstream.send(1)
        upstream.send(5)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(no.events, [.subscription, .value(false), .completion(.finished)])
    }

    func testTryAllSatisfy() {
        let recorder = RecordingSubscriber<Bool, Error>()
        [1, 2].publisher.tryAllSatisfy { value in
            if value == 2 { throw TestError.other }
            return true
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: min / max

    func testMinAndMax() {
        let min = RecordingSubscriber<Int, Never>()
        [5, 2, 8, 2].publisher.min().subscribe(min)
        XCTAssertEqual(min.values, [2])
        let max = RecordingSubscriber<Int, Never>()
        [5, 2, 8, 2].publisher.max().subscribe(max)
        XCTAssertEqual(max.values, [8])
        let empty = RecordingSubscriber<Int, Never>()
        Empty<Int, Never>().max().subscribe(empty)
        XCTAssertEqual(empty.events, [.subscription, .completion(.finished)])
    }

    func testMinAndMaxByKeepFirstOfTies() {
        let words = ["bb", "a", "cc", "d"]
        let shortest = RecordingSubscriber<String, Never>()
        words.publisher.min { $0.count < $1.count }.subscribe(shortest)
        XCTAssertEqual(shortest.values, ["a"])
        let longest = RecordingSubscriber<String, Never>()
        words.publisher.max { $0.count < $1.count }.subscribe(longest)
        XCTAssertEqual(longest.values, ["bb"], "Matches Sequence.max(by:)")
        XCTAssertEqual(longest.values.first, words.max { $0.count < $1.count })
        XCTAssertEqual(shortest.values.first, words.min { $0.count < $1.count })
    }

    func testTryMinAndTryMax() {
        let ok = RecordingSubscriber<Int, Error>()
        [3, 1, 2].publisher.tryMin(by: <).subscribe(ok)
        XCTAssertEqual(ok.values, [1])
        let okMax = RecordingSubscriber<Int, Error>()
        [3, 1, 2].publisher.tryMax(by: <).subscribe(okMax)
        XCTAssertEqual(okMax.values, [3])

        let failing = RecordingSubscriber<Int, Error>()
        [3, 1, 2].publisher.tryMax { _, _ in throw TestError.failed }.subscribe(failing)
        XCTAssertEqual(failing.values, [])
        XCTAssertEqual(failing.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    // MARK: first / last

    func testFirstCancelsUpstreamAtFirstValue() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.first().subscribe(recorder)
        upstream.send(7)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(8)
        XCTAssertEqual(recorder.events, [.subscription, .value(7), .completion(.finished)])
    }

    func testFirstOfEmptyJustFinishes() {
        let recorder = RecordingSubscriber<Int, Never>()
        Empty<Int, Never>().first().subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testFirstWhereAndTryFirstWhere() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 4, 6].publisher.first { $0 > 3 }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [4])
        let none = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.first { $0 > 3 }.subscribe(none)
        XCTAssertEqual(none.events, [.subscription, .completion(.finished)])

        let failing = RecordingSubscriber<Int, Error>()
        [1, 2].publisher.tryFirst { _ in throw TestError.other }.subscribe(failing)
        XCTAssertEqual(failing.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    func testFirstWaitsForDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        [1, 2].publisher.first().subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])
    }

    func testLastVariants() {
        let last = RecordingSubscriber<Int, Never>()
        [1, 2, 3].publisher.last().subscribe(last)
        XCTAssertEqual(last.values, [3])

        let lastWhere = RecordingSubscriber<Int, Never>()
        [1, 2, 3, 5].publisher.last { $0.isMultiple(of: 2) }.subscribe(lastWhere)
        XCTAssertEqual(lastWhere.values, [2])

        let none = RecordingSubscriber<Int, Never>()
        [1, 3].publisher.last { $0.isMultiple(of: 2) }.subscribe(none)
        XCTAssertEqual(none.events, [.subscription, .completion(.finished)])

        let failing = RecordingSubscriber<Int, Error>()
        [1, 2, 3].publisher.tryLast { value in
            if value == 3 { throw TestError.failed }
            return true
        }.subscribe(failing)
        XCTAssertEqual(failing.values, [])
        XCTAssertEqual(failing.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    func testLastWaitsForUpstreamToFinish() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.last().subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        XCTAssertEqual(recorder.values, [])
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(2), .completion(.finished)])
    }

    // MARK: ignoreOutput

    func testIgnoreOutputRequestsUnlimitedAndForwardsCompletion() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Never>(initialDemand: .none)
        upstream.ignoreOutput().subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        recorder.request(.max(3))
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited], "The subscriber's requests aren't forwarded")
        XCTAssertEqual(upstream.send(1), .none)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.subscriptionCount, 1)
        XCTAssertEqual(recorder.completions, [.failure(.failed)])
    }

    func testIgnoreOutputCancel() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Never>()
        upstream.ignoreOutput().subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    // MARK: Threads

    func testCountFromManyThreadsThroughSubject() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.count().subscribe(recorder)
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for value in 0..<250 { subject.send(value) }
        }
        subject.send(completion: .finished)
        XCTAssertEqual(recorder.values, [2000])
    }
}
