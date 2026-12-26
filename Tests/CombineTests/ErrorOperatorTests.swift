// Tests for the operators that change how a stream fails: mapError, setFailureType, replaceError, replaceEmpty,
// catch, tryCatch and retry.
import Combine
import Foundation
import XCTest

private enum OtherError: Error, Equatable {
    case wrapped(TestError)
    case thrown
}

/// A publisher that hands each subscriber the next publisher from a list, so a test can see resubscriptions.
private final class SequentialPublisher<Output, Failure: Error>: Publisher {
    private var publishers: [ManualPublisher<Output, Failure>] = []
    private(set) var subscribeCount = 0

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        subscribeCount += 1
        let next = ManualPublisher<Output, Failure>()
        publishers.append(next)
        next.subscribe(subscriber)
    }

    var latest: ManualPublisher<Output, Failure>? { publishers.last }
}

final class ErrorOperatorTests: XCTestCase {
    typealias Recorder<T> = RecordingSubscriber<T, TestError>

    // MARK: mapError / setFailureType

    func testMapErrorTransformsFailureOnly() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, OtherError>(initialDemand: .max(1), demandPerValue: { _ in .max(2) })
        upstream.mapError { OtherError.wrapped($0) }.subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1)])
        XCTAssertEqual(upstream.send(1), .max(2))
        upstream.send(completion: .failure(.other))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.failure(.wrapped(.other)))])
    }

    func testMapErrorForwardsFinished() {
        let recorder = RecordingSubscriber<Int, OtherError>()
        [1].publisher.setFailureType(to: TestError.self).mapError { _ in OtherError.thrown }.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])
    }

    func testSetFailureType() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = Recorder<Int>()
        subject.setFailureType(to: TestError.self).subscribe(recorder)
        subject.send(1)
        subject.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])

        let twice = Just(1).setFailureType(to: OtherError.self).setFailureType(to: TestError.self)
        let typed: Publishers.SetFailureType<Just<Int>, TestError> = twice
        let again = Recorder<Int>()
        typed.subscribe(again)
        XCTAssertEqual(again.values, [1])
    }

    // MARK: replaceError / replaceEmpty

    func testReplaceErrorSendsValueThenFinishes() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.replaceError(with: -1).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(-1), .completion(.finished)])
    }

    func testReplaceErrorWaitsForDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        upstream.replaceError(with: -1).subscribe(recorder)
        XCTAssertEqual(upstream.send(1), .none)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.values, [1], "No demand left for the replacement yet")
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(-1), .completion(.finished)])
    }

    func testReplaceErrorCancelledWhileWaiting() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        upstream.replaceError(with: -1).subscribe(recorder)
        upstream.send(completion: .failure(.failed))
        recorder.cancel()
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testReplaceErrorPassesFinished() {
        let recorder = RecordingSubscriber<Int, Never>()
        Fail<Int, TestError>(error: .failed).replaceError(with: 0).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(0), .completion(.finished)])
        let finished = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.setFailureType(to: TestError.self).replaceError(with: 0).subscribe(finished)
        XCTAssertEqual(finished.values, [1, 2])
    }

    func testReplaceEmpty() {
        let empty = Recorder<Int>()
        Empty<Int, TestError>().replaceEmpty(with: 42).subscribe(empty)
        XCTAssertEqual(empty.events, [.subscription, .value(42), .completion(.finished)])

        let nonEmpty = RecordingSubscriber<Int, Never>()
        [1].publisher.replaceEmpty(with: 42).subscribe(nonEmpty)
        XCTAssertEqual(nonEmpty.events, [.subscription, .value(1), .completion(.finished)])

        let failed = Recorder<Int>()
        Fail<Int, TestError>(error: .other).replaceEmpty(with: 42).subscribe(failed)
        XCTAssertEqual(failed.events, [.subscription, .completion(.failure(.other))])
    }

    func testReplaceEmptyWaitsForDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .none)
        upstream.replaceEmpty(with: 3).subscribe(recorder)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(3), .completion(.finished)])
    }

    func testReplaceEmptyForwardsDemandAndCancel() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(2), demandPerValue: { _ in .max(1) })
        upstream.replaceEmpty(with: 3).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        XCTAssertEqual(upstream.send(1), .max(1))
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.values, [1])
    }

    // MARK: catch / tryCatch

    func testCatchSwitchesToReplacementWithOutstandingDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        let replacement = ManualPublisher<Int, Never>()
        var caught: [TestError] = []
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(3))
        upstream.catch { error -> ManualPublisher<Int, Never> in
            caught.append(error)
            return replacement
        }.subscribe(recorder)

        XCTAssertEqual(recorder.subscriptionCount, 1)
        XCTAssertEqual(upstream.subscription?.requested, [.max(3)])
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(caught, [.failed])
        XCTAssertEqual(replacement.subscription?.requested, [.max(2)], "The demand left over carries across")
        replacement.send(2)
        replacement.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
        XCTAssertEqual(recorder.subscriptionCount, 1, "The subscriber keeps one subscription")
    }

    func testCatchRequestsAfterSwitchGoToReplacement() {
        let upstream = ManualPublisher<Int, TestError>()
        let replacement = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        upstream.catch { _ in replacement }.subscribe(recorder)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(replacement.subscription?.requested, [])
        recorder.request(.max(4))
        XCTAssertEqual(replacement.subscription?.requested, [.max(4)])
        XCTAssertEqual(upstream.subscription?.requested, [])
        recorder.cancel()
        XCTAssertEqual(replacement.subscription?.cancelCount, 1)
    }

    func testCatchPassesFinishedWithoutCallingHandler() {
        var called = false
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.setFailureType(to: TestError.self).catch { _ -> Just<Int> in
            called = true
            return Just(0)
        }.subscribe(recorder)
        XCTAssertFalse(called)
        XCTAssertEqual(recorder.values, [1, 2])
    }

    func testCatchWithJust() {
        let recorder = RecordingSubscriber<Int, Never>()
        Fail<Int, TestError>(error: .failed).catch { _ in Just(9) }.subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(9), .completion(.finished)])
    }

    func testCatchReplacementFailurePassesThrough() {
        let recorder = RecordingSubscriber<Int, OtherError>()
        Fail<Int, TestError>(error: .failed)
            .catch { error in Fail<Int, OtherError>(error: .wrapped(error)) }
            .subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.wrapped(.failed)))])
    }

    func testCatchCancelBeforeFailureCancelsUpstream() {
        let upstream = ManualPublisher<Int, TestError>()
        var called = false
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.catch { _ -> Just<Int> in
            called = true
            return Just(0)
        }.subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(completion: .failure(.failed))
        XCTAssertFalse(called)
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testTryCatch() {
        let replaced = RecordingSubscriber<Int, Error>()
        Fail<Int, TestError>(error: .failed).tryCatch { _ in Just(5) }.subscribe(replaced)
        XCTAssertEqual(replaced.values, [5])
        XCTAssertEqual(replaced.completions.count, 1)
        XCTAssertNil(replaced.completions.first.flatMap(failedWith))

        let thrown = RecordingSubscriber<Int, Error>()
        Fail<Int, TestError>(error: .failed).tryCatch { _ -> Just<Int> in throw OtherError.thrown }.subscribe(thrown)
        XCTAssertEqual(thrown.completions.first.flatMap(failedWith) as? OtherError, .thrown)

        let replacementFails = RecordingSubscriber<Int, Error>()
        Fail<Int, TestError>(error: .failed)
            .tryCatch { _ in Fail<Int, TestError>(error: .other) }
            .subscribe(replacementFails)
        XCTAssertEqual(replacementFails.completions.first.flatMap(failedWith) as? TestError, .other)
    }

    // MARK: retry

    func testRetryResubscribesCarryingDemand() {
        let upstream = SequentialPublisher<Int, TestError>()
        let recorder = Recorder<Int>(initialDemand: .max(5))
        upstream.retry(2).subscribe(recorder)
        XCTAssertEqual(upstream.subscribeCount, 1)
        upstream.latest?.send(1)
        upstream.latest?.send(completion: .failure(.failed))
        XCTAssertEqual(upstream.subscribeCount, 2)
        XCTAssertEqual(upstream.latest?.subscription?.requested, [.max(4)])
        upstream.latest?.send(2)
        upstream.latest?.send(completion: .failure(.failed))
        XCTAssertEqual(upstream.subscribeCount, 3)
        upstream.latest?.send(completion: .failure(.other))
        XCTAssertEqual(upstream.subscribeCount, 3, "Two retries, then the failure passes on")
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.failure(.other))])
    }

    func testRetryZeroPassesFirstFailure() {
        let recorder = Recorder<Int>()
        Fail<Int, TestError>(error: .failed).retry(0).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testRetryStopsOnFinished() {
        let upstream = SequentialPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.retry(3).subscribe(recorder)
        upstream.latest?.send(completion: .failure(.failed))
        upstream.latest?.send(1)
        upstream.latest?.send(completion: .finished)
        XCTAssertEqual(upstream.subscribeCount, 2)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])
    }

    func testRetryWithSynchronousFailures() {
        var attempts = 0
        let recorder = Recorder<Int>()
        Deferred { () -> Fail<Int, TestError> in
            attempts += 1
            return Fail(error: .failed)
        }.retry(3).subscribe(recorder)
        XCTAssertEqual(attempts, 4)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testRetryUnlimitedUntilSuccess() {
        var attempts = 0
        let recorder = Recorder<Int>()
        Publishers.Retry(
            upstream: Deferred { () -> AnyPublisher<Int, TestError> in
                attempts += 1
                if attempts < 10 { return Fail(error: .failed).eraseToAnyPublisher() }
                return Just(attempts).setFailureType(to: TestError.self).eraseToAnyPublisher()
            },
            retries: nil
        ).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(10), .completion(.finished)])
    }

    func testRetryCancelStopsCurrentAttempt() {
        let upstream = SequentialPublisher<Int, TestError>()
        let recorder = Recorder<Int>()
        upstream.retry(3).subscribe(recorder)
        upstream.latest?.send(completion: .failure(.failed))
        recorder.cancel()
        XCTAssertEqual(upstream.latest?.subscription?.cancelCount, 1)
        upstream.latest?.send(completion: .failure(.failed))
        XCTAssertEqual(upstream.subscribeCount, 2, "No retry after cancel")
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testCatchReleasesItsSubscriptionWhenDone() {
        weak var weakSubscription: AnyObject?
        var values: [Int] = []
        do {
            let cancellable = Fail<Int, TestError>(error: .failed)
                .catch { _ in Just(1) }
                .handleEvents(receiveSubscription: { weakSubscription = $0 as AnyObject })
                .sink { values.append($0) }
            XCTAssertEqual(values, [1])
            _ = cancellable
        }
        XCTAssertNil(weakSubscription, "Nothing keeps the finished subscription alive")
    }

    func testCatchAndReplaceErrorUnderConcurrentRequestsAndCancel() {
        for _ in 0..<50 {
            let subject = PassthroughSubject<Int, TestError>()
            let caught = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
            let replaced = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
            subject.catch { _ in Just(-1) }.subscribe(caught)
            subject.replaceError(with: -1).subscribe(replaced)
            let group = DispatchGroup()
            DispatchQueue.global().async(group: group) {
                for value in 0..<100 { subject.send(value) }
                subject.send(completion: .failure(.failed))
            }
            DispatchQueue.global().async(group: group) {
                for _ in 0..<100 {
                    caught.request(.max(1))
                    replaced.request(.max(1))
                }
                caught.cancel()
            }
            group.wait()
            XCTAssertLessThanOrEqual(caught.completions.count, 1)
            XCTAssertLessThanOrEqual(replaced.completions.count, 1)
            XCTAssertLessThanOrEqual(replaced.values.count, 201)
        }
    }
}
