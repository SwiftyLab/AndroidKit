// Tests of the combining and sharing operators: merge, combineLatest, zip, flatMap, switchToLatest, append and
// prepend, drop/prefix(untilOutputFrom:), share, multicast and makeConnectable.
import Combine
import Foundation
import XCTest

/// A publisher that counts its subscriptions and sends a fixed sequence to each subscriber.
private final class CountingPublisher<Output>: Publisher {
    typealias Failure = Never
    private let lock = NSLock()
    private var count = 0
    private let elements: [Output]

    init(_ elements: [Output]) { self.elements = elements }

    var subscriptionCount: Int { lock.locked { count } }

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Never {
        lock.locked { count += 1 }
        elements.publisher.receive(subscriber: subscriber)
    }
}

final class MergeTests: XCTestCase {
    func testMergesValuesInArrivalOrderAndFinishesWhenAllFinish() {
        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        a.merge(with: b).subscribe(recorder)

        a.send(1)
        b.send(2)
        a.send(3)
        a.send(completion: .finished)
        XCTAssertTrue(recorder.completions.isEmpty)
        b.send(4)
        b.send(completion: .finished)

        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .value(3), .value(4), .completion(.finished)])
    }

    func testForwardsDemandToEveryUpstream() {
        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2), demandPerValue: { _ in .max(1) })
        a.merge(with: b).subscribe(recorder)

        XCTAssertEqual(a.subscription?.requested, [.max(2)])
        XCTAssertEqual(b.subscription?.requested, [.max(2)])
        a.send(1)
        XCTAssertEqual(a.subscription?.requested, [.max(2), .max(1)])
        XCTAssertEqual(b.subscription?.requested, [.max(2), .max(1)])
    }

    func testBuffersSurplusUntilDemandArrives() {
        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        a.merge(with: b).subscribe(recorder)

        a.send(1)
        b.send(2)
        b.send(completion: .finished)
        a.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(1)])

        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    func testFailureCancelsTheOtherUpstreams() {
        let a = ManualPublisher<Int, TestError>()
        let b = ManualPublisher<Int, TestError>()
        let c = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        a.merge(with: b, c).subscribe(recorder)

        b.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
        XCTAssertEqual(a.subscription?.cancelCount, 1)
        XCTAssertEqual(c.subscription?.cancelCount, 1)
        XCTAssertEqual(a.send(5), .none)
        XCTAssertEqual(recorder.values, [])
    }

    func testCancelCancelsEveryUpstream() {
        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        a.merge(with: b).subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(a.subscription?.cancelCount, 1)
        XCTAssertEqual(b.subscription?.cancelCount, 1)
        a.send(1)
        XCTAssertEqual(recorder.values, [])
    }

    func testMergeUpToEightPublishers() {
        let p = { (value: Int) in Just(value) }
        var received: [Int] = []
        _ = p(1).merge(with: p(2), p(3), p(4), p(5), p(6), p(7), p(8)).sink { received.append($0) }
        XCTAssertEqual(received.sorted(), Array(1...8))

        let merge3: Publishers.Merge3<Just<Int>, Just<Int>, Just<Int>> = p(1).merge(with: p(2)).merge(with: p(3))
        received = []
        _ = merge3.sink { received.append($0) }
        XCTAssertEqual(received, [1, 2, 3])
        XCTAssertEqual(merge3, Publishers.Merge3(p(1), p(2), p(3)))
    }

    func testMergeManyAndEmptyMergeMany() {
        var received: [Int] = []
        var finished = false
        _ = Publishers.MergeMany([1, 2].publisher, [3].publisher).merge(with: [4].publisher)
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { received.append($0) })
        XCTAssertEqual(received, [1, 2, 3, 4])
        XCTAssertTrue(finished)

        let recorder = RecordingSubscriber<Int, Never>()
        Publishers.MergeMany<Just<Int>>([]).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testSendingFromInsideReceiveDoesNotRecurse() {
        let a = PassthroughSubject<Int, Never>()
        let b = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        var depth = 0
        var maxDepth = 0
        recorder.onValue = { value in
            depth += 1
            maxDepth = max(maxDepth, depth)
            if value < 3 { b.send(value + 1) }
            depth -= 1
        }
        a.merge(with: b).subscribe(recorder)
        a.send(1)
        XCTAssertEqual(recorder.values, [1, 2, 3])
        XCTAssertEqual(maxDepth, 1)
    }

    func testConcurrentSendsAreAllDelivered() {
        let subjects = (0..<4).map { _ in PassthroughSubject<Int, Never>() }
        let recorder = RecordingSubscriber<Int, Never>()
        Publishers.MergeMany(subjects).subscribe(recorder)
        DispatchQueue.concurrentPerform(iterations: 4) { index in
            for value in 0..<250 { subjects[index].send(index * 1000 + value) }
            subjects[index].send(completion: .finished)
        }
        XCTAssertEqual(recorder.values.count, 1000)
        XCTAssertEqual(recorder.completions.count, 1)
    }
}

final class CombineLatestTests: XCTestCase {
    func testWaitsForEveryUpstreamThenSendsOnEachValue() {
        let a = PassthroughSubject<Int, Never>()
        let b = PassthroughSubject<String, Never>()
        var received: [String] = []
        let cancellable = a.combineLatest(b).sink { received.append("\($0)\($1)") }

        a.send(1)
        a.send(2)
        XCTAssertEqual(received, [])
        b.send("x")
        a.send(3)
        b.send("y")
        XCTAssertEqual(received, ["2x", "3x", "3y"])
        cancellable.cancel()
    }

    func testFinishesWhenAllFinishOrOneFinishesEmpty() {
        let a = PassthroughSubject<Int, Never>()
        let b = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<(Int, Int), Never>()
        a.combineLatest(b).subscribe(recorder)
        a.send(1)
        b.send(2)
        a.send(completion: .finished)
        XCTAssertTrue(recorder.completions.isEmpty)
        b.send(3)
        b.send(completion: .finished)
        XCTAssertEqual(recorder.values.map { [$0.0, $0.1] }, [[1, 2], [1, 3]])
        XCTAssertEqual(recorder.completions.count, 1)

        let c = PassthroughSubject<Int, Never>()
        let d = PassthroughSubject<Int, Never>()
        let second = RecordingSubscriber<(Int, Int), Never>()
        c.combineLatest(d).subscribe(second)
        c.send(1)
        d.send(completion: .finished)
        XCTAssertEqual(second.completions.count, 1)
        XCTAssertTrue(second.values.isEmpty)
    }

    func testKeepsOnlyLatestCombinationWithoutDemand() {
        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<(Int, Int), Never>(initialDemand: .max(1))
        a.combineLatest(b).subscribe(recorder)
        XCTAssertEqual(a.subscription?.requested, [.max(1)])
        XCTAssertEqual(b.subscription?.requested, [.max(1)])

        a.send(1)
        b.send(10)
        // Upstreams that over-send (beyond demand) only overwrite the stored latest values.
        a.send(2)
        a.send(3)
        XCTAssertEqual(recorder.values.map { [$0.0, $0.1] }, [[1, 10]])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values.map { [$0.0, $0.1] }, [[1, 10], [3, 10]])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values.count, 2)
    }

    func testFailureAndCancellation() {
        let a = ManualPublisher<Int, TestError>()
        let b = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<(Int, Int), TestError>()
        a.combineLatest(b).subscribe(recorder)
        a.send(completion: .failure(.other))
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertEqual(b.subscription?.cancelCount, 1)

        let c = ManualPublisher<Int, Never>()
        let d = ManualPublisher<Int, Never>()
        let second = RecordingSubscriber<(Int, Int), Never>()
        c.combineLatest(d).subscribe(second)
        second.cancel()
        XCTAssertEqual(c.subscription?.cancelCount, 1)
        XCTAssertEqual(d.subscription?.cancelCount, 1)
    }

    func testThreeAndFourWayAndTransforms() {
        let a = CurrentValueSubject<Int, Never>(1)
        let b = CurrentValueSubject<Int, Never>(2)
        let c = CurrentValueSubject<Int, Never>(3)
        let d = CurrentValueSubject<Int, Never>(4)
        var sums: [Int] = []
        var tuples: [[Int]] = []
        let cancellables = [
            a.combineLatest(b) { $0 + $1 }.sink { sums.append($0) },
            a.combineLatest(b, c) { $0 + $1 + $2 }.sink { sums.append($0) },
            a.combineLatest(b, c, d) { $0 + $1 + $2 + $3 }.sink { sums.append($0) },
            a.combineLatest(b, c, d).sink { tuples.append([$0.0, $0.1, $0.2, $0.3]) },
            Publishers.CombineLatest3(a, b, c).sink { tuples.append([$0.0, $0.1, $0.2]) },
        ]
        XCTAssertEqual(sums, [3, 6, 10])
        XCTAssertEqual(tuples, [[1, 2, 3, 4], [1, 2, 3]])
        d.send(10)
        XCTAssertEqual(sums, [3, 6, 10, 16])
        XCTAssertEqual(cancellables.count, 5)
        XCTAssertEqual(Publishers.CombineLatest(Just(1), Just(2)), Publishers.CombineLatest(Just(1), Just(2)))
    }
}

final class ZipTests: XCTestCase {
    func testPairsValuesInOrder() {
        let a = PassthroughSubject<Int, Never>()
        let b = PassthroughSubject<String, Never>()
        var received: [String] = []
        let cancellable = a.zip(b).sink { received.append("\($0)\($1)") }
        a.send(1)
        a.send(2)
        b.send("x")
        a.send(3)
        b.send("y")
        b.send("z")
        b.send("w")
        XCTAssertEqual(received, ["1x", "2y", "3z"])
        cancellable.cancel()
    }

    func testFinishesWhenAFinishedUpstreamIsUsedUp() {
        let a = PassthroughSubject<Int, Never>()
        let b = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<(Int, Int), Never>()
        a.zip(b).subscribe(recorder)
        a.send(1)
        a.send(2)
        a.send(completion: .finished)
        XCTAssertTrue(recorder.completions.isEmpty)
        b.send(10)
        XCTAssertTrue(recorder.completions.isEmpty)
        b.send(20)
        XCTAssertEqual(recorder.values.map { [$0.0, $0.1] }, [[1, 10], [2, 20]])
        XCTAssertEqual(recorder.completions.count, 1)
    }

    func testSequencesAndDemand() {
        let recorder = RecordingSubscriber<(Int, Int), Never>(initialDemand: .max(2))
        [1, 2, 3].publisher.zip([10, 20, 30].publisher).subscribe(recorder)
        XCTAssertEqual(recorder.values.map { [$0.0, $0.1] }, [[1, 10], [2, 20]])
        XCTAssertTrue(recorder.completions.isEmpty)
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values.count, 3)
        XCTAssertEqual(recorder.completions.count, 1)

        let a = ManualPublisher<Int, Never>()
        let b = ManualPublisher<Int, Never>()
        let manual = RecordingSubscriber<(Int, Int), Never>(initialDemand: .max(3))
        a.zip(b).subscribe(manual)
        XCTAssertEqual(a.subscription?.requested, [.max(3)])
        XCTAssertEqual(b.subscription?.requested, [.max(3)])
    }

    func testThreeAndFourWayTransformsAndFailure() {
        var sums: [Int] = []
        _ = [1, 2].publisher.zip([10, 20].publisher) { $0 + $1 }.sink { sums.append($0) }
        _ = [1].publisher.zip([10].publisher, [100].publisher) { $0 + $1 + $2 }.sink { sums.append($0) }
        _ = [1].publisher.zip([10].publisher, [100].publisher, [1000].publisher) { $0 + $1 + $2 + $3 }
            .sink { sums.append($0) }
        _ = Publishers.Zip4(Just(1), Just(2), Just(3), Just(4)).sink { sums.append($0.0 + $0.1 + $0.2 + $0.3) }
        XCTAssertEqual(sums, [11, 22, 111, 1111, 10])

        let a = PassthroughSubject<Int, TestError>()
        let b = PassthroughSubject<Int, TestError>()
        let recorder = RecordingSubscriber<(Int, Int), TestError>()
        a.zip(b).subscribe(recorder)
        a.send(1)
        b.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.completions.count, 1)
        if case .failure(let error)? = recorder.completions.first { XCTAssertEqual(error, .failed) } else { XCTFail() }
    }
}

final class FlatMapTests: XCTestCase {
    func testMergesInnerPublishersAndFinishesAfterAll() {
        let upstream = PassthroughSubject<Int, Never>()
        let inners = [PassthroughSubject<String, Never>(), PassthroughSubject<String, Never>()]
        let recorder = RecordingSubscriber<String, Never>()
        upstream.flatMap { inners[$0] }.subscribe(recorder)

        upstream.send(0)
        upstream.send(1)
        inners[0].send("a")
        inners[1].send("b")
        inners[0].send("c")
        upstream.send(completion: .finished)
        inners[0].send(completion: .finished)
        XCTAssertTrue(recorder.completions.isEmpty)
        inners[1].send(completion: .finished)
        XCTAssertEqual(recorder.values, ["a", "b", "c"])
        XCTAssertEqual(recorder.completions.count, 1)
    }

    func testMaxPublishersLimitsUpstreamDemand() {
        let upstream = ManualPublisher<Int, Never>()
        let inners = [PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>()]
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.flatMap(maxPublishers: .max(1)) { inners[$0] }.subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1)])

        XCTAssertEqual(upstream.send(0), .none)
        inners[0].send(1)
        inners[0].send(completion: .finished)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1), .max(1)])
        upstream.send(1)
        inners[1].send(2)
        XCTAssertEqual(recorder.values, [1, 2])

        let unlimited = ManualPublisher<Int, Never>()
        unlimited.flatMap { Just($0) }.subscribe(RecordingSubscriber<Int, Never>())
        XCTAssertEqual(unlimited.subscription?.requested, [.unlimited])
    }

    func testHonoursDownstreamDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        [1, 2].publisher.flatMap { [$0 * 10, $0 * 10 + 1].publisher }.subscribe(recorder)
        XCTAssertEqual(recorder.values.count, 2)
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values.count, 3)
        recorder.request(.unlimited)
        XCTAssertEqual(recorder.values.sorted(), [10, 11, 20, 21])
        XCTAssertEqual(recorder.completions.count, 1)
    }

    func testInnerFailureEndsTheStreamAndCancelsTheRest() {
        let upstream = ManualPublisher<Int, TestError>()
        let healthy = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.flatMap { value -> AnyPublisher<Int, TestError> in
            value == 0 ? healthy.eraseToAnyPublisher() : Fail(error: .failed).eraseToAnyPublisher()
        }.subscribe(recorder)
        upstream.send(0)
        upstream.send(1)
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertEqual(healthy.subscription?.cancelCount, 1)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testCancelCancelsUpstreamAndInners() {
        let upstream = ManualPublisher<Int, Never>()
        let inner = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.flatMap { _ in inner }.subscribe(recorder)
        upstream.send(0)
        XCTAssertEqual(inner.subscription?.requested, [.max(1)])
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(inner.subscription?.cancelCount, 1)
    }

    func testFailureTypeOverloads() {
        var received: [Int] = []
        var failures = 0
        // Upstream can't fail, inner can.
        let a: Publishers.FlatMap<Fail<Int, TestError>, Publishers.SetFailureType<Just<Int>, TestError>> =
            Just(1).flatMap { _ in Fail<Int, TestError>(error: .failed) }
        // Upstream can fail, inner can't.
        let b: Publishers.FlatMap<Publishers.SetFailureType<Just<Int>, TestError>, Fail<Int, TestError>> =
            Fail<Int, TestError>(error: .other).flatMap { Just($0) }
        // Neither can fail.
        let c: Publishers.FlatMap<Just<Int>, Just<Int>> = Just(1).flatMap { Just($0 + 1) }
        _ = a.sink(receiveCompletion: { if case .failure = $0 { failures += 1 } }, receiveValue: { received.append($0) })
        _ = b.sink(receiveCompletion: { if case .failure = $0 { failures += 1 } }, receiveValue: { received.append($0) })
        _ = c.sink { received.append($0) }
        XCTAssertEqual(received, [2])
        XCTAssertEqual(failures, 2)
    }
}

final class SwitchToLatestTests: XCTestCase {
    func testSwitchesToTheNewestInnerAndCancelsTheOld() {
        let upstream = PassthroughSubject<ManualPublisher<Int, Never>, Never>()
        let first = ManualPublisher<Int, Never>()
        let second = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.switchToLatest().subscribe(recorder)

        upstream.send(first)
        first.send(1)
        upstream.send(second)
        XCTAssertEqual(first.subscription?.cancelCount, 1)
        first.send(99)
        second.send(2)
        XCTAssertEqual(recorder.values, [1, 2])

        upstream.send(completion: .finished)
        XCTAssertTrue(recorder.completions.isEmpty)
        second.send(completion: .finished)
        XCTAssertEqual(recorder.completions.count, 1)
    }

    func testPassesOutstandingDemandToEachNewInner() {
        let upstream = ManualPublisher<ManualPublisher<Int, Never>, Never>()
        let first = ManualPublisher<Int, Never>()
        let second = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(3))
        upstream.switchToLatest().subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])

        upstream.send(first)
        XCTAssertEqual(first.subscription?.requested, [.max(3)])
        first.send(1)
        upstream.send(second)
        XCTAssertEqual(second.subscription?.requested, [.max(2)])
        recorder.request(.max(5))
        XCTAssertEqual(second.subscription?.requested, [.max(2), .max(5)])
        XCTAssertEqual(first.subscription?.requested, [.max(3)])
    }

    func testFinishesWhenUpstreamFinishesWithNoInnerAndFailsOnInnerFailure() {
        let empty = RecordingSubscriber<Int, Never>()
        Empty<Just<Int>, Never>().switchToLatest().subscribe(empty)
        XCTAssertEqual(empty.events, [.subscription, .completion(.finished)])

        let upstream = PassthroughSubject<AnyPublisher<Int, TestError>, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.switchToLatest().subscribe(recorder)
        upstream.send(Fail(error: .failed).eraseToAnyPublisher())
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testFailureTypeOverloadsAndCancel() {
        var received: [Int] = []
        let neverOuter = PassthroughSubject<Fail<Int, TestError>, Never>()
        let a = neverOuter.switchToLatest().sink(receiveCompletion: { _ in }, receiveValue: { received.append($0) })
        let neverInner = PassthroughSubject<Just<Int>, TestError>()
        let b = neverInner.switchToLatest().sink(receiveCompletion: { _ in }, receiveValue: { received.append($0) })
        let neither = PassthroughSubject<Just<Int>, Never>()
        let c = neither.switchToLatest().sink { received.append($0) }
        neverInner.send(Just(1))
        neither.send(Just(2))
        XCTAssertEqual(received, [1, 2])
        [a, b, c].forEach { $0.cancel() }

        let inner = ManualPublisher<Int, Never>()
        let outer = PassthroughSubject<ManualPublisher<Int, Never>, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        outer.switchToLatest().subscribe(recorder)
        outer.send(inner)
        recorder.cancel()
        XCTAssertEqual(inner.subscription?.cancelCount, 1)
    }
}

final class ConcatenateTests: XCTestCase {
    func testAppendAndPrependVariants() {
        var received: [Int] = []
        _ = [3, 4].publisher.prepend(1, 2).append(5, 6).sink { received.append($0) }
        XCTAssertEqual(received, [1, 2, 3, 4, 5, 6])
        received = []
        _ = Just(2).prepend([0, 1]).append(stride(from: 3, to: 5, by: 1)).sink { received.append($0) }
        XCTAssertEqual(received, [0, 1, 2, 3, 4])
        received = []
        _ = Just(2).prepend(Just(1)).append(Just(3)).sink { received.append($0) }
        XCTAssertEqual(received, [1, 2, 3])
        XCTAssertEqual(Just(1).append(Just(2)), Publishers.Concatenate(prefix: Just(1), suffix: Just(2)))
    }

    func testSuffixReceivesRemainingDemandAndStartsAfterPrefix() {
        let prefix = ManualPublisher<Int, Never>()
        let suffix = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(3))
        prefix.append(suffix).subscribe(recorder)
        XCTAssertNil(suffix.subscription)
        prefix.send(1)
        prefix.send(completion: .finished)
        XCTAssertEqual(suffix.subscription?.requested, [.max(2)])
        suffix.send(2)
        suffix.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
        XCTAssertEqual(recorder.subscriptionCount, 1)
    }

    func testPrefixFailureSkipsSuffixAndCancelReachesCurrent() {
        var subscribed = false
        let recorder = RecordingSubscriber<Int, TestError>()
        Fail<Int, TestError>(error: .failed)
            .append(Deferred { () -> Empty<Int, TestError> in subscribed = true; return Empty() })
            .subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
        XCTAssertFalse(subscribed)

        let prefix = ManualPublisher<Int, Never>()
        let suffix = ManualPublisher<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        prefix.append(suffix).subscribe(second)
        prefix.send(completion: .finished)
        second.cancel()
        XCTAssertEqual(suffix.subscription?.cancelCount, 1)
    }
}

final class UntilOutputTests: XCTestCase {
    func testDropUntilOutput() {
        let upstream = ManualPublisher<Int, Never>()
        let trigger = PassthroughSubject<Void, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        upstream.drop(untilOutputFrom: trigger).subscribe(recorder)
        // A dropped value hands its demand back upstream.
        XCTAssertEqual(upstream.send(1), .max(1))
        trigger.send()
        XCTAssertEqual(upstream.send(2), .none)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(2), .completion(.finished)])

        var received: [Int] = []
        _ = [1, 2, 3].publisher.drop(untilOutputFrom: Just(())).sink { received.append($0) }
        XCTAssertEqual(received, [1, 2, 3])
    }

    func testDropUntilOutputFailsWithTrigger() {
        let upstream = ManualPublisher<Int, TestError>()
        let trigger = PassthroughSubject<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.drop(untilOutputFrom: trigger).subscribe(recorder)
        trigger.send(completion: .failure(.other))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.other))])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)

        let immediate = RecordingSubscriber<Int, TestError>()
        [1].publisher.setFailureTypeForTest().drop(untilOutputFrom: Fail<Int, TestError>(error: .failed)).subscribe(immediate)
        XCTAssertEqual(immediate.events, [.subscription, .completion(.failure(.failed))])
    }

    func testPrefixUntilOutput() {
        let upstream = ManualPublisher<Int, Never>()
        let trigger = PassthroughSubject<String, TestError>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.prefix(untilOutputFrom: trigger).subscribe(recorder)
        upstream.send(1)
        trigger.send("stop")
        upstream.send(2)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)

        let immediate = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.prefix(untilOutputFrom: Just(0)).subscribe(immediate)
        XCTAssertEqual(immediate.events, [.subscription, .completion(.finished)])

        // A trigger that ends without a value leaves the upstream running.
        let other = ManualPublisher<Int, Never>()
        let failing = PassthroughSubject<Int, TestError>()
        let running = RecordingSubscriber<Int, Never>()
        other.prefix(untilOutputFrom: failing).subscribe(running)
        failing.send(completion: .failure(.failed))
        other.send(5)
        XCTAssertEqual(running.values, [5])
    }

    func testCancelReleasesTrigger() {
        let trigger = PassthroughSubject<Int, Never>()
        let upstream = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.prefix(untilOutputFrom: trigger).subscribe(recorder)
        recorder.cancel()
        trigger.send(1)
        XCTAssertEqual(recorder.events, [.subscription])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }
}

private extension Publisher where Failure == Never {
    /// A stand-in for setFailureType(to:), which lives in another operator group.
    func setFailureTypeForTest() -> AnyPublisher<Output, TestError> {
        Publishers.SetFailureType<Self, TestError>(upstream: self).eraseToAnyPublisher()
    }
}

final class ShareTests: XCTestCase {
    func testSubscribesUpstreamOnceForAllSubscribers() {
        let subject = PassthroughSubject<Int, Never>()
        var subscriptions = 0
        let shared = Deferred { () -> PassthroughSubject<Int, Never> in subscriptions += 1; return subject }.share()
        var first: [Int] = []
        var second: [Int] = []
        let a = shared.sink { first.append($0) }
        let b = shared.sink { second.append($0) }
        subject.send(1)
        XCTAssertEqual(subscriptions, 1)
        XCTAssertEqual(first, [1])
        XCTAssertEqual(second, [1])
        XCTAssertEqual(shared, shared)
        a.cancel()
        b.cancel()
    }

    func testReconnectsAfterLastSubscriberCancels() {
        let upstream = PassthroughSubject<Int, Never>()
        var subscriptions = 0
        let shared = Deferred { () -> PassthroughSubject<Int, Never> in subscriptions += 1; return upstream }.share()
        let a = shared.sink { _ in }
        a.cancel()
        let b = shared.sink { _ in }
        XCTAssertEqual(subscriptions, 2)
        b.cancel()
    }

    func testLateSubscriberAfterCompletionGetsCompletionOnly() {
        let counting = CountingPublisher([1, 2])
        let shared = counting.share()
        var values: [Int] = []
        _ = shared.sink { values.append($0) }
        XCTAssertEqual(values, [1, 2])
        let late = RecordingSubscriber<Int, Never>()
        shared.subscribe(late)
        XCTAssertEqual(late.events, [.subscription, .completion(.finished)])
        XCTAssertEqual(counting.subscriptionCount, 1)
    }
}

final class MulticastTests: XCTestCase {
    func testWaitsForConnect() {
        let counting = CountingPublisher([1, 2, 3])
        var createdSubjects = 0
        let multicast = counting.multicast { () -> PassthroughSubject<Int, Never> in
            createdSubjects += 1
            return PassthroughSubject()
        }
        let a = RecordingSubscriber<Int, Never>()
        let b = RecordingSubscriber<Int, Never>()
        multicast.subscribe(a)
        multicast.subscribe(b)
        XCTAssertEqual(counting.subscriptionCount, 0)
        let connection = multicast.connect()
        XCTAssertEqual(counting.subscriptionCount, 1)
        XCTAssertEqual(a.values, [1, 2, 3])
        XCTAssertEqual(b.values, [1, 2, 3])
        XCTAssertEqual(createdSubjects, 1)
        connection.cancel()
    }

    func testConnectWhileConnectedReusesAndCancelStops() {
        let upstream = ManualPublisher<Int, Never>()
        let multicast = upstream.multicast(subject: PassthroughSubject<Int, Never>())
        let recorder = RecordingSubscriber<Int, Never>()
        multicast.subscribe(recorder)
        let first = multicast.connect()
        let second = multicast.connect()
        XCTAssertEqual(upstream.subscriptions.count, 1)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        upstream.send(1)
        first.cancel()
        second.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(2)
        XCTAssertEqual(recorder.values, [1])
        _ = multicast.connect()
        XCTAssertEqual(upstream.subscriptions.count, 2)
    }

    func testMakeConnectable() {
        let counting = CountingPublisher([1, 2])
        let connectable = counting.makeConnectable()
        var values: [Int] = []
        let sink = connectable.sink { values.append($0) }
        XCTAssertEqual(values, [])
        let connection = connectable.connect()
        XCTAssertEqual(values, [1, 2])
        XCTAssertEqual(counting.subscriptionCount, 1)
        sink.cancel()
        connection.cancel()
    }
}
