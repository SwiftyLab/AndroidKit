// Tests for the operators that transform, filter or slice a stream value by value: map and its variants,
// compactMap, filter, removeDuplicates, scan, dropFirst, drop(while:), prefix and output.
import Combine
import Foundation
import XCTest

private struct Point: Equatable {
    var x: Int
    var y: Int
    var label: String
}

final class TransformOperatorTests: XCTestCase {
    typealias Recorder<T> = RecordingSubscriber<T, TestError>
    typealias TryRecorder<T> = RecordingSubscriber<T, Error>

    // MARK: map

    func testMapTransformsValuesAndForwardsCompletion() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<String>(initialDemand: .max(2), demandPerValue: { _ in .max(1) })
        upstream.map { "#\($0)" }.subscribe(recorder)

        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        XCTAssertEqual(upstream.send(1), .max(1), "The subscriber's extra demand goes back upstream")
        upstream.send(2)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value("#1"), .value("#2"), .completion(.failure(.failed))])
    }

    func testMapForwardsCancel() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.map { $0 * 2 }.subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(upstream.send(1), .none, "Values after cancel are dropped")
        XCTAssertEqual(recorder.values, [])
    }

    func testMapOverSequence() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2, 3].publisher.map { $0 * 10 }.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(10), .value(20), .value(30), .completion(.finished)])
    }

    func testTryMapFailsWithThrownErrorAndCancelsUpstream() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = TryRecorder<Int>()
        upstream.tryMap { value -> Int in
            if value == 2 { throw TestError.other }
            return value
        }.subscribe(recorder)

        upstream.send(1)
        XCTAssertEqual(upstream.send(2), .none)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(3)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.values, [1])
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    func testTryMapPassesUpstreamFailureAsError() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = TryRecorder<Int>()
        upstream.tryMap { $0 }.subscribe(recorder)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    func testMapKeyPaths() {
        let points = [Point(x: 1, y: 2, label: "a"), Point(x: 3, y: 4, label: "b")]
        let one = RecordingSubscriber<Int, Never>()
        points.publisher.map(\.x).subscribe(one)
        XCTAssertEqual(one.values, [1, 3])

        var pairs: [String] = []
        _ = points.publisher.map(\.x, \.label).sink { pairs.append("\($0.0)\($0.1)") }
        XCTAssertEqual(pairs, ["1a", "3b"])

        var triples: [String] = []
        _ = points.publisher.map(\.x, \.y, \.label).sink { triples.append("\($0.0)\($0.1)\($0.2)") }
        XCTAssertEqual(triples, ["12a", "34b"])
    }

    func testReplaceNil() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, nil, 3].publisher.replaceNil(with: 0).subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 0, 3])
    }

    // MARK: compactMap / filter

    func testCompactMapDropsNilAndReplacesDemand() {
        let upstream = ManualPublisher<String, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(1))
        upstream.compactMap { Int($0) }.subscribe(recorder)

        XCTAssertEqual(upstream.send("x"), .max(1), "A dropped value is replaced")
        XCTAssertEqual(upstream.send("7"), .none)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(7), .completion(.finished)])
    }

    func testTryCompactMap() {
        let recorder = RecordingSubscriber<Int, Error>()
        ["1", "x", "3", "boom", "5"].publisher.tryCompactMap { text -> Int? in
            if text == "boom" { throw TestError.failed }
            return Int(text)
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 3])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    func testFilterRespectsDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        (1...10).publisher.filter { $0.isMultiple(of: 3) }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [3, 6], "Rejected values don't use up demand")
        XCTAssertEqual(recorder.completions, [])
        recorder.request(.unlimited)
        XCTAssertEqual(recorder.values, [3, 6, 9])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    func testTryFilter() {
        let recorder = RecordingSubscriber<Int, Error>()
        (1...5).publisher.tryFilter { value in
            if value == 4 { throw TestError.other }
            return value.isMultiple(of: 2)
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [2])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: removeDuplicates

    func testRemoveDuplicatesDropsConsecutiveRepeatsOnly() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 1, 2, 2, 2, 1, 3, 3].publisher.removeDuplicates().subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 2, 1, 3])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    func testRemoveDuplicatesComparesWithLastSentValue() {
        let recorder = RecordingSubscriber<Int, Never>()
        var calls: [[Int]] = []
        [1, 2, 4, 5, 9].publisher.removeDuplicates { previous, next in
            calls.append([previous, next])
            return next - previous < 3
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 4, 9])
        XCTAssertEqual(calls, [[1, 2], [1, 4], [4, 5], [4, 9]])
    }

    func testRemoveDuplicatesReplacesDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(1))
        upstream.removeDuplicates().subscribe(recorder)
        XCTAssertEqual(upstream.send(1), .none)
        XCTAssertEqual(upstream.send(1), .max(1))
    }

    func testTryRemoveDuplicates() {
        let recorder = RecordingSubscriber<Int, Error>()
        [1, 1, 2, 3].publisher.tryRemoveDuplicates { previous, next in
            if next == 3 { throw TestError.failed }
            return previous == next
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 2])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    // MARK: scan

    func testScanSendsRunningResults() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2, 3, 4].publisher.scan(0, +).subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 3, 6, 10])
    }

    func testScanStartsOverForEachSubscriber() {
        let publisher = [1, 2].publisher.scan(10, +)
        let first = RecordingSubscriber<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        publisher.subscribe(first)
        publisher.subscribe(second)
        XCTAssertEqual(first.values, [11, 13])
        XCTAssertEqual(second.values, [11, 13])
    }

    func testTryScan() {
        let recorder = RecordingSubscriber<Int, Error>()
        [1, 2, 3].publisher.tryScan(0) { sum, value in
            if value == 3 { throw TestError.other }
            return sum + value
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 3])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: dropFirst / drop(while:)

    func testDropFirstAddsCountToFirstRequestOnly() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(2))
        upstream.dropFirst(3).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(5)])
        recorder.request(.max(1))
        XCTAssertEqual(upstream.subscription?.requested, [.max(5), .max(1)])

        for value in 1...5 { XCTAssertEqual(upstream.send(value), .none) }
        XCTAssertEqual(recorder.values, [4, 5])
    }

    func testDropFirstDefaultsToOne() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2, 3].publisher.dropFirst().subscribe(recorder)
        XCTAssertEqual(recorder.values, [2, 3])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    func testDropFirstMoreThanAvailable() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.dropFirst(5).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testDropWhileStopsDroppingAtFirstRejection() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2, 5, 1, 2].publisher.drop { $0 < 3 }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [5, 1, 2])
    }

    func testDropWhileReplacesDroppedDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(1))
        upstream.drop { $0 < 3 }.subscribe(recorder)
        XCTAssertEqual(upstream.send(1), .max(1))
        XCTAssertEqual(upstream.send(4), .none)
    }

    func testTryDropWhile() {
        let recorder = RecordingSubscriber<Int, Error>()
        [1, 2, 3].publisher.tryDrop { value in
            if value == 2 { throw TestError.failed }
            return true
        }.subscribe(recorder)
        XCTAssertEqual(recorder.values, [])
        XCTAssertEqual(recorder.completions.first.flatMap(failedWith) as? TestError, .failed)
    }

    // MARK: prefix / output

    func testPrefixFinishesAndCancelsUpstreamAfterLastValue() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.prefix(2).subscribe(recorder)
        upstream.send(1)
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
        upstream.send(2)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(3)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    func testPrefixZeroFinishesImmediately() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.prefix(0).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testPrefixOfShorterStream() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.prefix(5).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    func testPrefixRespectsDemand() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        (1...10).publisher.prefix(3).subscribe(recorder)
        XCTAssertEqual(recorder.values, [1])
        recorder.request(.max(5))
        XCTAssertEqual(recorder.values, [1, 2, 3])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    func testOutputAt() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(1))
        upstream.output(at: 2).subscribe(recorder)
        XCTAssertEqual(upstream.send(10), .max(1), "Values before the range are replaced")
        XCTAssertEqual(upstream.send(11), .max(1))
        upstream.send(12)
        XCTAssertEqual(recorder.events, [.subscription, .value(12), .completion(.finished)])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testOutputInRanges() {
        let closed = RecordingSubscriber<Int, Never>()
        (0..<10).publisher.output(in: 2...4).subscribe(closed)
        XCTAssertEqual(closed.values, [2, 3, 4])
        XCTAssertEqual(closed.completions, [.finished])

        let halfOpen = RecordingSubscriber<Int, Never>()
        (0..<10).publisher.output(in: 7...).subscribe(halfOpen)
        XCTAssertEqual(halfOpen.values, [7, 8, 9])

        let upTo = RecordingSubscriber<Int, Never>()
        (0..<10).publisher.output(in: ..<2).subscribe(upTo)
        XCTAssertEqual(upTo.values, [0, 1])
    }

    func testOutputPassesFailureBeforeRange() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.output(at: 5).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testPrefixWhileDropsFirstRejectedValueAndFinishes() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.prefix { $0 < 3 }.subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        upstream.send(3)
        upstream.send(1)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testTryPrefixWhile() {
        let finished = RecordingSubscriber<Int, Error>()
        [1, 2, 3].publisher.tryPrefix { $0 < 2 }.subscribe(finished)
        XCTAssertEqual(finished.values, [1])
        XCTAssertEqual(finished.completions.count, 1)
        XCTAssertNil(finished.completions.first.flatMap(failedWith))

        let failed = RecordingSubscriber<Int, Error>()
        [1, 2, 3].publisher.tryPrefix { value in
            if value == 2 { throw TestError.other }
            return true
        }.subscribe(failed)
        XCTAssertEqual(failed.values, [1])
        XCTAssertEqual(failed.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: Chains

    func testLongChainThroughSubject() {
        let subject = PassthroughSubject<Int, Never>()
        var received: [String] = []
        let cancellable = subject
            .filter { $0 > 0 }
            .map { $0 * 2 }
            .removeDuplicates()
            .dropFirst()
            .prefix(3)
            .map(String.init)
            .sink { received.append($0) }
        for value in [1, -1, 2, 2, 3, 4, 5, 6] { subject.send(value) }
        XCTAssertEqual(received, ["4", "6", "8"])
        cancellable.cancel()
    }
}

/// The error of a failure completion, as `Error`, or nil for `.finished`.
func failedWith<F: Error>(_ completion: Subscribers.Completion<F>) -> Error? {
    if case .failure(let error) = completion { return error }
    return nil
}
