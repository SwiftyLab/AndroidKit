// Tests for the scheduler-driven operators (receive(on:), subscribe(on:), delay, debounce, throttle, timeout,
// measureInterval) and autoconnect, mostly on the virtual-time scheduler so timing is exact.
import Combine
import Dispatch
import Foundation
import XCTest

final class TimeOperatorTests: XCTestCase {
    typealias Event = RecordingSubscriber<Int, TestError>.Event

    private func ms(_ value: Int) -> VirtualTime { VirtualTime(value * 1_000_000) }

    // MARK: receive(on:)

    func testReceiveOnDeliversValuesAndCompletionThroughTheScheduler() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.receive(on: scheduler, options: "main").subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription], "the subscription isn't scheduled")
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        XCTAssertEqual(upstream.send(1), .none)
        upstream.send(2)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription])
        scheduler.run()
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.failure(.failed))])
        XCTAssertEqual(scheduler.calls, Array(repeating: .immediate(options: "main"), count: 3))
    }

    func testReceiveOnForwardsTheDemandDownstreamReturns() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1), demandPerValue: { _ in .max(2) })
        upstream.receive(on: scheduler).subscribe(recorder)
        upstream.send(1)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1)])
        scheduler.run()
        XCTAssertEqual(upstream.subscription?.requested, [.max(1), .max(2)])
    }

    func testReceiveOnDropsPendingDeliveriesAfterCancel() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.receive(on: scheduler).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .finished)
        recorder.cancel()
        scheduler.run()
        XCTAssertEqual(recorder.events, [.subscription])
        XCTAssertEqual(upstream.subscription?.cancelCount, 0, "upstream had already finished")
    }

    func testReceiveOnCancelReachesUpstreamAndStopsValues() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.receive(on: scheduler).subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(1)
        scheduler.run()
        XCTAssertEqual(recorder.events, [.subscription])
        XCTAssertEqual(scheduler.pendingCount, 0)
    }

    func testReceiveOnRealQueueDeliversOnThatQueue() {
        #if !canImport(Darwin)
        let queue = DispatchQueue(label: "receive-on")
        let key = DispatchSpecificKey<Bool>()
        queue.setSpecific(key: key, value: true)
        let done = expectation(description: "finished")
        let lock = NSLock()
        var values: [Int] = []
        let cancellable = [1, 2, 3].publisher.receive(on: queue).sink(
            receiveCompletion: { _ in done.fulfill() },
            receiveValue: { value in
                XCTAssertEqual(DispatchQueue.getSpecific(key: key), true)
                lock.locked { values.append(value) }
            }
        )
        wait(for: [done], timeout: 5)
        XCTAssertEqual(lock.locked { values }, [1, 2, 3])
        cancellable.cancel()
        #endif
    }

    // MARK: subscribe(on:)

    func testSubscribeOnSubscribesRequestsAndCancelsThroughTheScheduler() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(2))
        upstream.subscribe(on: scheduler).subscribe(recorder)
        XCTAssertTrue(upstream.subscriptions.isEmpty)
        XCTAssertEqual(scheduler.calls, [.immediate(options: nil)])
        scheduler.run()
        XCTAssertEqual(upstream.subscriptions.count, 1)
        XCTAssertEqual(recorder.events, [.subscription])
        // The subscribe and then the request each went through the scheduler.
        XCTAssertEqual(scheduler.calls, [.immediate(options: nil), .immediate(options: nil)])
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        recorder.request(.max(1))
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)], "the request waits for the scheduler")
        scheduler.run()
        XCTAssertEqual(upstream.subscription?.requested, [.max(2), .max(1)])

        XCTAssertEqual(upstream.send(5), .none)
        XCTAssertEqual(recorder.values, [5], "values aren't moved")

        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
        scheduler.run()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        upstream.send(6)
        XCTAssertEqual(recorder.values, [5])
    }

    func testSubscribeOnPassesCompletionAndDemandThrough() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(demandPerValue: { _ in .max(3) })
        upstream.subscribe(on: scheduler).subscribe(recorder)
        scheduler.run()
        XCTAssertEqual(upstream.send(1), .max(3))
        upstream.send(completion: .finished)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.finished)])
    }

    // MARK: delay

    func testDelayShiftsValuesAndCompletion() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.delay(for: .milliseconds(100), scheduler: scheduler).subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription])
        upstream.send(1)
        scheduler.advance(to: ms(50))
        upstream.send(2)
        upstream.send(completion: .failure(.other))
        scheduler.advance(to: ms(99))
        XCTAssertEqual(recorder.values, [])
        scheduler.advance(to: ms(100))
        XCTAssertEqual(recorder.values, [1])
        scheduler.advance(to: ms(150))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.failure(.other))])
        XCTAssertEqual(
            scheduler.calls,
            [
                .once(at: ms(100), tolerance: .nanoseconds(0), options: nil),
                .once(at: ms(150), tolerance: .nanoseconds(0), options: nil),
                .once(at: ms(150), tolerance: .nanoseconds(0), options: nil),
            ]
        )
    }

    func testDelayPassesToleranceAndOptions() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.delay(for: .seconds(1), tolerance: .milliseconds(5), scheduler: scheduler, options: "x").subscribe(recorder)
        upstream.send(1)
        XCTAssertEqual(scheduler.calls, [.once(at: VirtualTime(1_000_000_000), tolerance: .milliseconds(5), options: "x")])
    }

    func testDelayHonoursDemandAndCancel() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        upstream.delay(for: .seconds(1), scheduler: scheduler).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1)])
        XCTAssertEqual(upstream.send(1), .none)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(upstream.subscription?.requested, [.max(1), .max(1)])
        upstream.send(2)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.values, [1])
    }

    // MARK: debounce

    func testDebounceSendsTheLastValueAfterAQuietPeriod() {
        let scheduler = VirtualTimeScheduler()
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.debounce(for: .milliseconds(250), scheduler: scheduler).subscribe(recorder)
        subject.send(1)
        scheduler.advance(to: ms(100))
        subject.send(2)
        scheduler.advance(to: ms(300))
        subject.send(3)
        XCTAssertEqual(recorder.values, [])
        scheduler.advance(to: ms(549))
        XCTAssertEqual(recorder.values, [])
        scheduler.advance(to: ms(550))
        XCTAssertEqual(recorder.values, [3])
        scheduler.advance(by: .seconds(10))
        XCTAssertEqual(recorder.values, [3])
        subject.send(4)
        scheduler.advance(by: .milliseconds(250))
        XCTAssertEqual(recorder.values, [3, 4])
    }

    func testDebounceSchedulesOneCancellableDeadlineAtNowPlusDueTime() {
        let scheduler = VirtualTimeScheduler(now: VirtualTime(1))
        let subject = PassthroughSubject<Void, Never>()
        var cancellable: AnyCancellable? = subject.debounce(for: .milliseconds(250), scheduler: scheduler, options: "o")
            .sink { _ in }
        subject.send()
        XCTAssertEqual(
            scheduler.calls,
            [.repeating(at: VirtualTime(250_000_001), interval: .milliseconds(250), tolerance: .nanoseconds(0), options: "o")]
        )
        XCTAssertEqual(scheduler.pendingDates, [VirtualTime(250_000_001)])
        subject.send()
        XCTAssertEqual(scheduler.pendingCount, 1, "a new value replaces the pending deadline")
        cancellable = nil
        XCTAssertNil(cancellable)
        XCTAssertEqual(scheduler.pendingCount, 0, "releasing the subscription calls off the deadline")
    }

    func testDebounceDeadlineIsCancelledOnceItFires() {
        let scheduler = VirtualTimeScheduler()
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.debounce(for: .seconds(1), scheduler: scheduler).subscribe(recorder)
        subject.send(1)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(scheduler.pendingCount, 0, "the repeating action doesn't run again")
        scheduler.advance(by: .seconds(5))
        XCTAssertEqual(recorder.values, [1])
    }

    func testDebounceReleasesWhatThePendingActionCaptured() {
        final class Owner {
            var cancellable: AnyCancellable?
        }
        let scheduler = VirtualTimeScheduler()
        let subject = PassthroughSubject<Void, Never>()
        var owner: Owner? = Owner()
        let box = WeakBox(owner!)
        owner!.cancellable = subject.debounce(for: .milliseconds(250), scheduler: scheduler).sink { [weak owner] in
            _ = owner
        }
        subject.send()
        XCTAssertEqual(scheduler.pendingCount, 1)
        owner = nil
        XCTAssertNil(box.object)
        XCTAssertEqual(scheduler.pendingCount, 0)
    }

    func testDebounceRequestsUnlimitedAndDropsValuesWithoutDemand() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(1))
        upstream.debounce(for: .seconds(1), scheduler: scheduler).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        upstream.send(1)
        scheduler.advance(by: .seconds(1))
        upstream.send(2)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.values, [1], "no demand left for 2")
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values, [1], "a dropped value isn't kept for later demand")
        upstream.send(3)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.values, [1, 3])
    }

    func testDebounceDropsThePendingValueOnCompletion() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.debounce(for: .seconds(1), scheduler: scheduler).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription], "the completion goes through the scheduler")
        XCTAssertEqual(scheduler.pendingCount, 1, "only the completion is left")
        scheduler.advance(by: .seconds(2))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])
    }

    func testDebounceCancelStopsEverything() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.debounce(for: .seconds(1), scheduler: scheduler).subscribe(recorder)
        upstream.send(1)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(scheduler.pendingCount, 0)
        upstream.send(2)
        upstream.send(completion: .finished)
        scheduler.advance(by: .seconds(2))
        XCTAssertEqual(recorder.events, [.subscription])
    }

    func testDebounceOnTheMainQueueWaitsForTheQuietPeriod() {
        #if !canImport(Darwin)
        let subject = PassthroughSubject<Int, Never>()
        let done = expectation(description: "debounced")
        var sentAt = DispatchTime.now()
        var received: [Int] = []
        let cancellable = subject.debounce(for: .milliseconds(100), scheduler: DispatchQueue.main).sink { value in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertGreaterThanOrEqual(DispatchTime.now().uptimeNanoseconds - sentAt.uptimeNanoseconds, 100_000_000)
            received.append(value)
            done.fulfill()
        }
        subject.send(1)
        subject.send(2)
        sentAt = DispatchTime.now()
        subject.send(3)
        wait(for: [done], timeout: 5)
        XCTAssertEqual(received, [3])
        cancellable.cancel()
        #endif
    }

    // MARK: throttle

    private func throttled(latest: Bool) -> [Int] {
        let scheduler = VirtualTimeScheduler()
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.throttle(for: .milliseconds(100), scheduler: scheduler, latest: latest).subscribe(recorder)
        // 1 opens the first window and goes out at once; 2, 3 and 4 share the next window; 5 arrives after it.
        subject.send(1)
        scheduler.run()
        scheduler.advance(to: ms(10))
        subject.send(2)
        scheduler.advance(to: ms(20))
        subject.send(3)
        subject.send(4)
        scheduler.advance(to: ms(99))
        XCTAssertEqual(recorder.values, [1])
        scheduler.advance(to: ms(100))
        scheduler.advance(to: ms(400))
        subject.send(5)
        scheduler.run()
        return recorder.values
    }

    func testThrottleLatestSendsEachWindowsLastValue() {
        XCTAssertEqual(throttled(latest: true), [1, 4, 5])
    }

    func testThrottleFirstSendsEachWindowsFirstValue() {
        XCTAssertEqual(throttled(latest: false), [1, 2, 5])
    }

    func testThrottleSendsAPendingValueBeforeTheCompletion() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.throttle(for: .seconds(1), scheduler: scheduler, latest: true).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        upstream.send(1)
        scheduler.run()
        upstream.send(2)
        upstream.send(completion: .failure(.other))
        upstream.send(3)
        XCTAssertEqual(recorder.values, [1])
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.failure(.other))])
    }

    func testThrottleCompletionWithNothingPendingGoesThroughTheScheduler() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.throttle(for: .seconds(1), scheduler: scheduler, latest: false).subscribe(recorder)
        upstream.send(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription])
        scheduler.run()
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
    }

    func testThrottleDropsValuesWithoutDemand() {
        let scheduler = VirtualTimeScheduler()
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        subject.throttle(for: .seconds(1), scheduler: scheduler, latest: true).subscribe(recorder)
        subject.send(1)
        scheduler.run()
        XCTAssertEqual(recorder.values, [])
        recorder.request(.max(1))
        subject.send(2)
        scheduler.run()
        XCTAssertEqual(recorder.values, [2])
    }

    func testThrottleCancelDropsThePendingValue() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.throttle(for: .seconds(1), scheduler: scheduler, latest: true).subscribe(recorder)
        upstream.send(1)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.values, [])
    }

    // MARK: timeout

    func testTimeoutFinishesWhenUpstreamIsQuiet() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.timeout(.seconds(1), scheduler: scheduler).subscribe(recorder)
        scheduler.advance(to: ms(999))
        XCTAssertEqual(recorder.events, [.subscription])
        scheduler.advance(to: ms(1_000))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(scheduler.pendingCount, 0)
        upstream.send(1)
        scheduler.run()
        XCTAssertEqual(recorder.values, [])
    }

    func testTimeoutFailsWithTheCustomError() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.timeout(.seconds(1), scheduler: scheduler, customError: { .other }).subscribe(recorder)
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.other))])
    }

    func testTimeoutClockRestartsWithEachValue() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(demandPerValue: { _ in .max(1) })
        upstream.timeout(.seconds(1), scheduler: scheduler, options: "q").subscribe(recorder)
        scheduler.advance(to: ms(800))
        XCTAssertEqual(upstream.send(1), .none)
        scheduler.run()
        XCTAssertEqual(recorder.values, [1], "values go through the scheduler")
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited, .max(1)])
        scheduler.advance(to: ms(1_700))
        XCTAssertEqual(recorder.completions, [])
        scheduler.advance(to: ms(1_800))
        XCTAssertEqual(recorder.completions, [.finished])
        XCTAssertEqual(scheduler.pendingCount, 0)
    }

    func testTimeoutForwardsUpstreamCompletionAndStopsTheClock() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.timeout(.seconds(1), scheduler: scheduler).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        scheduler.run()
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.failure(.failed))])
        XCTAssertEqual(scheduler.pendingCount, 0)
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
    }

    func testTimeoutWithAnImmediateSchedulerSendsTheSubscriptionFirst() {
        for initialDemand in [Subscribers.Demand.none, .unlimited] {
            let upstream = ManualPublisher<Int, TestError>()
            let recorder = RecordingSubscriber<Int, TestError>(initialDemand: initialDemand)
            upstream.timeout(.seconds(1), scheduler: ImmediateScheduler.shared).subscribe(recorder)
            XCTAssertEqual(recorder.events, [.subscription, .completion(.finished)])
        }
    }

    func testTimeoutCancelStopsTheClock() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>()
        upstream.timeout(.seconds(1), scheduler: scheduler).subscribe(recorder)
        recorder.cancel()
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(scheduler.pendingCount, 0)
        scheduler.advance(by: .seconds(2))
        XCTAssertEqual(recorder.events, [.subscription])
    }

    // MARK: measureInterval

    func testMeasureIntervalSendsTheTimeBetweenValues() {
        let scheduler = VirtualTimeScheduler(now: ms(5))
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<VirtualTime.Stride, TestError>(initialDemand: .max(2), demandPerValue: { _ in .none })
        upstream.measureInterval(using: scheduler).subscribe(recorder)
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        scheduler.advance(to: ms(25))
        upstream.send(1)
        scheduler.advance(to: ms(30))
        upstream.send(2)
        upstream.send(completion: .failure(.other))
        XCTAssertEqual(recorder.values, [.milliseconds(20), .milliseconds(5)])
        XCTAssertEqual(recorder.completions, [.failure(.other)])
    }

    // MARK: autoconnect

    /// A connectable publisher that counts its connections and sends values only while connected.
    final class CountingConnectable: ConnectablePublisher {
        typealias Output = Int
        typealias Failure = Never

        let subject = PassthroughSubject<Int, Never>()
        private(set) var connects = 0
        private(set) var disconnects = 0
        var isConnected: Bool { connects > disconnects }

        func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
            subject.receive(subscriber: subscriber)
        }

        func connect() -> Cancellable {
            connects += 1
            return AnyCancellable { self.disconnects += 1 }
        }

        func send(_ value: Int) {
            if isConnected { subject.send(value) }
        }
    }

    func testAutoconnectConnectsForTheFirstSubscriberAndDisconnectsAfterTheLast() {
        let upstream = CountingConnectable()
        let shared = upstream.autoconnect()
        XCTAssertTrue(shared.upstream === upstream)
        XCTAssertEqual(upstream.connects, 0)
        let first = RecordingSubscriber<Int, Never>()
        let second = RecordingSubscriber<Int, Never>()
        shared.subscribe(first)
        XCTAssertEqual(upstream.connects, 1)
        shared.subscribe(second)
        XCTAssertEqual(upstream.connects, 1)
        upstream.send(1)
        XCTAssertEqual(first.values, [1])
        XCTAssertEqual(second.values, [1])
        first.cancel()
        XCTAssertEqual(upstream.disconnects, 0)
        second.cancel()
        XCTAssertEqual(upstream.disconnects, 1)

        let third = RecordingSubscriber<Int, Never>()
        shared.subscribe(third)
        XCTAssertEqual(upstream.connects, 2)
        upstream.send(2)
        XCTAssertEqual(third.values, [2])
        XCTAssertEqual(first.values, [1])
    }

    func testAutoconnectDisconnectsWhenTheLastSubscriberCompletes() {
        let upstream = CountingConnectable()
        let recorder = RecordingSubscriber<Int, Never>()
        upstream.autoconnect().subscribe(recorder)
        upstream.subject.send(completion: .finished)
        XCTAssertEqual(recorder.completions, [.finished])
        XCTAssertEqual(upstream.disconnects, 1)
    }

    func testAutoconnectOverMakeConnectable() {
        let subject = PassthroughSubject<Int, Never>()
        var values: [Int] = []
        let cancellable = subject.makeConnectable().autoconnect().sink { values.append($0) }
        subject.send(1)
        subject.send(2)
        cancellable.cancel()
        subject.send(3)
        XCTAssertEqual(values, [1, 2])
    }

    // MARK: Threading

    func testDebounceUnderConcurrentSends() {
        #if !canImport(Darwin)
        let subject = PassthroughSubject<Int, Never>()
        let queue = DispatchQueue(label: "debounce-target")
        let done = expectation(description: "debounced")
        let lock = NSLock()
        var received: [Int] = []
        let cancellable = subject.debounce(for: .milliseconds(100), scheduler: queue).sink { value in
            lock.locked { received.append(value) }
            done.fulfill()
        }
        DispatchQueue.concurrentPerform(iterations: 200) { subject.send($0) }
        wait(for: [done], timeout: 5)
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(lock.locked { received.count }, 1)
        cancellable.cancel()
        #endif
    }

    func testReceiveOnUnderConcurrentCancel() {
        #if !canImport(Darwin)
        let queue = DispatchQueue(label: "receive-on", attributes: .concurrent)
        for _ in 0..<50 {
            let subject = PassthroughSubject<Int, Never>()
            let cancellable = subject.receive(on: queue).sink { _ in }
            DispatchQueue.concurrentPerform(iterations: 4) { index in
                if index == 0 { cancellable.cancel() } else { subject.send(index) }
            }
        }
        queue.sync(flags: .barrier) {}
        #endif
    }
}
