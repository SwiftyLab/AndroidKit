// Tests for PassthroughSubject, CurrentValueSubject and feeding a subject from a publisher.
import Combine
import Foundation
import XCTest

final class SubjectTests: XCTestCase {
    // MARK: PassthroughSubject

    func testPassthroughBroadcastsInSubscriptionOrder() {
        let subject = PassthroughSubject<Int, Never>()
        var log: [String] = []
        let first = subject.sink { log.append("first \($0)") }
        let second = subject.sink { log.append("second \($0)") }
        subject.send(1)
        XCTAssertEqual(log, ["first 1", "second 1"])
        _ = (first, second)
    }

    func testPassthroughDropsValuesForSubscribersWithoutDemand() {
        let subject = PassthroughSubject<Int, Never>()
        let limited = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        let unlimited = RecordingSubscriber<Int, Never>()
        subject.subscribe(limited)
        subject.subscribe(unlimited)
        subject.send(1)
        subject.send(2)
        limited.request(.max(1))
        subject.send(3)
        subject.send(4)
        XCTAssertEqual(limited.values, [1, 3], "2 and 4 were sent with no demand")
        XCTAssertEqual(unlimited.values, [1, 2, 3, 4])
    }

    func testPassthroughDemandReturnedFromReceive() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1), demandPerValue: { $0 == 1 ? .max(1) : .none })
        subject.subscribe(recorder)
        for value in 1...4 { subject.send(value) }
        XCTAssertEqual(recorder.values, [1, 2])
    }

    func testPassthroughValuesBeforeSubscriptionAreLost() {
        let subject = PassthroughSubject<Int, Never>()
        subject.send(1)
        let recorder = RecordingSubscriber<Int, Never>()
        subject.subscribe(recorder)
        subject.send(2)
        XCTAssertEqual(recorder.values, [2])
    }

    func testPassthroughCompletionIsTerminalAndReplayed() {
        let subject = PassthroughSubject<Int, TestError>()
        let early = RecordingSubscriber<Int, TestError>()
        subject.subscribe(early)
        subject.send(completion: .failure(.failed))
        subject.send(1)
        subject.send(completion: .finished)
        XCTAssertEqual(early.events, [.subscription, .completion(.failure(.failed))])

        let late = RecordingSubscriber<Int, TestError>()
        subject.subscribe(late)
        XCTAssertEqual(late.events, [.subscription, .completion(.failure(.failed))])
    }

    func testPassthroughCompletionReachesSubscribersWithoutDemand() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        subject.subscribe(recorder)
        subject.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testPassthroughCancelRemovesSubscriber() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.subscribe(recorder)
        subject.send(1)
        recorder.cancel()
        recorder.cancel()
        subject.send(2)
        subject.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(1)])
    }

    func testPassthroughReleasesSubscribersOnCancelAndCompletion() {
        let subject = PassthroughSubject<Int, Never>()
        var cancelled: RecordingSubscriber<Int, Never>? = RecordingSubscriber()
        var completed: RecordingSubscriber<Int, Never>? = RecordingSubscriber()
        let cancelledWatcher = WeakBox(cancelled!)
        let completedWatcher = WeakBox(completed!)
        subject.subscribe(cancelled!)
        subject.subscribe(completed!)
        cancelled?.cancel()
        cancelled = nil
        XCTAssertNil(cancelledWatcher.object)
        // The subscriber keeps its subscription, which keeps the subscriber until the completion breaks the cycle.
        completed = nil
        XCTAssertNotNil(completedWatcher.object)
        subject.send(completion: .finished)
        XCTAssertNil(completedWatcher.object)
    }

    func testPassthroughCancelOtherSubscriberDuringSend() {
        let subject = PassthroughSubject<Int, Never>()
        let first = RecordingSubscriber<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        first.onValue = { _ in second.cancel() }
        subject.subscribe(first)
        subject.subscribe(second)
        subject.send(1)
        XCTAssertEqual(first.values, [1])
        XCTAssertEqual(second.values, [], "Cancelled before its turn")
    }

    func testPassthroughReentrantSendAndSubscribe() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        let joiner = RecordingSubscriber<Int, Never>()
        recorder.onValue = { value in
            if value == 1 {
                subject.subscribe(joiner)
                subject.send(2)
            }
        }
        subject.subscribe(recorder)
        subject.send(1)
        XCTAssertEqual(recorder.values, [1, 2])
        XCTAssertEqual(joiner.values, [2], "Joined during the send of 1")
    }

    func testPassthroughCompletionFromInsideReceive() {
        let subject = PassthroughSubject<Int, Never>()
        let first = RecordingSubscriber<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        first.onValue = { _ in subject.send(completion: .finished) }
        subject.subscribe(first)
        subject.subscribe(second)
        subject.send(1)
        XCTAssertEqual(first.events, [.subscription, .value(1), .completion(.finished)])
        XCTAssertEqual(second.events, [.subscription, .completion(.finished)])
    }

    func testVoidSend() {
        let subject = PassthroughSubject<Void, Never>()
        var count = 0
        let cancellable = subject.sink { count += 1 }
        subject.send()
        subject.send()
        XCTAssertEqual(count, 2)
        _ = cancellable
    }

    // MARK: Feeding a subject

    func testSubjectFedByPublisherRequestsUnlimited() {
        let upstream = ManualPublisher<Int, TestError>()
        let subject = PassthroughSubject<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        subject.subscribe(recorder)
        let cancellable = upstream.subscribe(subject)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        upstream.send(1)
        upstream.send(completion: .failure(.other))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.failure(.other))])
        _ = cancellable
    }

    func testCancellingSubjectFeedCancelsUpstream() {
        let upstream = ManualPublisher<Int, Never>()
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.subscribe(recorder)
        let cancellable = upstream.subscribe(subject)
        upstream.send(1)
        cancellable.cancel()
        upstream.send(2)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(recorder.values, [1])
    }

    func testCompletedSubjectCancelsNewUpstream() {
        let subject = PassthroughSubject<Int, Never>()
        subject.send(completion: .finished)
        let upstream = ManualPublisher<Int, Never>.ManualSubscription()
        subject.send(subscription: upstream)
        XCTAssertEqual(upstream.cancelCount, 1)
        XCTAssertEqual(upstream.requested, [])
    }

    func testSequenceIntoSubject() {
        let subject = CurrentValueSubject<Int, Never>(0)
        let cancellable = [1, 2, 3].publisher.subscribe(subject)
        XCTAssertEqual(subject.value, 3)
        _ = cancellable
    }

    // MARK: CurrentValueSubject

    func testCurrentValueReplaysThenSends() {
        let subject = CurrentValueSubject<Int, Never>(1)
        let recorder = RecordingSubscriber<Int, Never>()
        subject.subscribe(recorder)
        subject.send(2)
        subject.value = 3
        XCTAssertEqual(recorder.values, [1, 2, 3])
        XCTAssertEqual(subject.value, 3)
    }

    func testCurrentValueStoresBeforeSending() {
        let subject = CurrentValueSubject<Int, Never>(0)
        var seen: [Int] = []
        let cancellable = subject.sink { _ in seen.append(subject.value) }
        subject.send(5)
        XCTAssertEqual(seen, [0, 5])
        _ = cancellable
    }

    func testCurrentValueWaitsForDemandAndSendsLatest() {
        let subject = CurrentValueSubject<String, Never>("a")
        let recorder = RecordingSubscriber<String, Never>(initialDemand: .none)
        subject.subscribe(recorder)
        XCTAssertEqual(recorder.values, [])
        subject.send("b")
        subject.send("c")
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values, ["c"])
        subject.send("d")
        XCTAssertEqual(recorder.values, ["c"])
        recorder.request(.max(2))
        XCTAssertEqual(recorder.values, ["c", "d"], "The missed value is replayed")
        subject.send("e")
        XCTAssertEqual(recorder.values, ["c", "d", "e"])
    }

    func testCurrentValueAfterCompletion() {
        let subject = CurrentValueSubject<Int, TestError>(1)
        subject.send(completion: .failure(.failed))
        subject.send(2)
        subject.value = 3
        XCTAssertEqual(subject.value, 1, "Values after the completion are ignored")
        let late = RecordingSubscriber<Int, TestError>()
        subject.subscribe(late)
        XCTAssertEqual(late.events, [.subscription, .completion(.failure(.failed))])
    }

    func testCurrentValueReentrantSetFromSubscriber() {
        let subject = CurrentValueSubject<Int, Never>(0)
        var seen: [Int] = []
        let cancellable = subject.sink { value in
            seen.append(value)
            if value < 3 { subject.value = value + 1 }
        }
        XCTAssertEqual(seen, [0, 1, 2, 3])
        XCTAssertEqual(subject.value, 3)
        _ = cancellable
    }

    // MARK: Threads

    func testConcurrentSendsAllArriveSerially() {
        let subject = PassthroughSubject<Int, Never>()
        let lock = NSLock()
        var count = 0
        var inside = 0
        var overlapped = false
        let cancellable = subject.sink { _ in
            lock.locked {
                inside += 1
                if inside > 1 { overlapped = true }
            }
            lock.locked {
                count += 1
                inside -= 1
            }
        }
        DispatchQueue.concurrentPerform(iterations: 8) { thread in
            for value in 0..<1000 { subject.send(thread * 1000 + value) }
        }
        XCTAssertEqual(count, 8000)
        XCTAssertFalse(overlapped, "Deliveries to one subscriber don't overlap")
        _ = cancellable
    }

    func testConcurrentSubscribeCancelAndSend() {
        let subject = CurrentValueSubject<Int, Never>(0)
        let done = DispatchGroup()
        for _ in 0..<4 {
            DispatchQueue.global().async(group: done) {
                for value in 0..<500 { subject.send(value) }
            }
            DispatchQueue.global().async(group: done) {
                for _ in 0..<200 {
                    let cancellable = subject.sink { _ in }
                    cancellable.cancel()
                }
            }
        }
        XCTAssertEqual(done.wait(timeout: .now() + 20), .success)
        subject.send(completion: .finished)
        let late = RecordingSubscriber<Int, Never>()
        subject.subscribe(late)
        XCTAssertEqual(late.events, [.subscription, .completion(.finished)])
    }

    // MARK: Subscribing while another thread completes

    /// Subscribes on one thread while another completes the subject, many times, and counts the subscribers whose
    /// first event wasn't their subscription.
    private func outOfOrderSubscriptions<S: Subject>(
        iterations: Int = 20_000,
        make: () -> S
    ) -> Int where S.Output == Int, S.Failure == TestError {
        var outOfOrder = 0
        for _ in 0..<iterations {
            let subject = make()
            let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
            DispatchQueue.concurrentPerform(iterations: 2) { index in
                if index == 0 { subject.subscribe(recorder) } else { subject.send(completion: .failure(.failed)) }
            }
            if let first = recorder.events.first, case .subscription = first {} else { outOfOrder += 1 }
            XCTAssertEqual(recorder.completions, [.failure(.failed)])
        }
        return outOfOrder
    }

    func testPassthroughSubscribeRacingCompletionGetsSubscriptionFirst() {
        XCTAssertEqual(outOfOrderSubscriptions { PassthroughSubject<Int, TestError>() }, 0)
    }

    func testCurrentValueSubscribeRacingCompletionGetsSubscriptionFirst() {
        XCTAssertEqual(outOfOrderSubscriptions { CurrentValueSubject<Int, TestError>(0) }, 0)
    }

    // MARK: Lifetime

    func testCurrentValueSubscriptionKeepsSubjectAliveForALateRequest() {
        let recorder = RecordingSubscriber<String, Never>(initialDemand: .none)
        weak var released: CurrentValueSubject<String, Never>?
        do {
            let subject = CurrentValueSubject<String, Never>("value")
            released = subject
            subject.eraseToAnyPublisher().subscribe(recorder)
        }
        XCTAssertNotNil(released, "the live subscription holds the subject")
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value("value")])
        recorder.cancel()
        XCTAssertNil(released, "cancelling lets the subject go")
    }

    func testSubjectsAreReleasedOnceSubscriptionsEnd() {
        weak var passthrough: PassthroughSubject<Int, Never>?
        weak var current: CurrentValueSubject<Int, Never>?
        var cancellables: [AnyCancellable] = []
        do {
            let first = PassthroughSubject<Int, Never>()
            let second = CurrentValueSubject<Int, Never>(0)
            passthrough = first
            current = second
            cancellables.append(first.sink { _ in })
            cancellables.append(second.sink { _ in })
            second.send(completion: .finished)
        }
        XCTAssertNotNil(passthrough)
        XCTAssertNil(current, "completion ends the subscription and lets the subject go")
        cancellables = []
        XCTAssertNil(passthrough, "cancelling lets the subject go")
    }
}
