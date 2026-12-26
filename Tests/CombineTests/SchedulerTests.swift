// Tests for the Scheduler protocol and its conformances (ImmediateScheduler, DispatchQueue, RunLoop and
// OperationQueue), plus the virtual-time scheduler the time operator tests drive by hand.
import Combine
import Dispatch
import Foundation
import XCTest

// MARK: - Virtual time

/// A moment on `VirtualTimeScheduler`'s clock, in nanoseconds.
struct VirtualTime: Strideable, Hashable, CustomStringConvertible {
    struct Stride: SchedulerTimeIntervalConvertible, Comparable, SignedNumeric, Hashable, CustomStringConvertible {
        var magnitude: Int

        init(_ nanoseconds: Int) { magnitude = nanoseconds }
        init(integerLiteral value: Int) { magnitude = value * 1_000_000_000 }
        init?<T: BinaryInteger>(exactly source: T) {
            guard let seconds = Int(exactly: source) else { return nil }
            magnitude = seconds * 1_000_000_000
        }

        static func < (lhs: Stride, rhs: Stride) -> Bool { lhs.magnitude < rhs.magnitude }
        static func + (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude + rhs.magnitude) }
        static func - (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude - rhs.magnitude) }
        static func * (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude * rhs.magnitude) }
        static func *= (lhs: inout Stride, rhs: Stride) { lhs = lhs * rhs }

        static func seconds(_ s: Int) -> Stride { Stride(s * 1_000_000_000) }
        static func seconds(_ s: Double) -> Stride { Stride(Int(s * 1_000_000_000)) }
        static func milliseconds(_ ms: Int) -> Stride { Stride(ms * 1_000_000) }
        static func microseconds(_ us: Int) -> Stride { Stride(us * 1_000) }
        static func nanoseconds(_ ns: Int) -> Stride { Stride(ns) }

        var description: String { "\(magnitude)ns" }
    }

    var nanoseconds: Int

    init(_ nanoseconds: Int) { self.nanoseconds = nanoseconds }

    func distance(to other: VirtualTime) -> Stride { Stride(other.nanoseconds - nanoseconds) }
    func advanced(by n: Stride) -> VirtualTime { VirtualTime(nanoseconds + n.magnitude) }

    var description: String { "t=\(nanoseconds)ns" }
}

/// A scheduler whose clock only moves when the test advances it. Actions run on the advancing thread, in time
/// order (then in the order they were scheduled). It records every call so tests can check which `schedule`
/// requirement an operator used.
final class VirtualTimeScheduler: Scheduler {
    typealias SchedulerTimeType = VirtualTime
    typealias SchedulerOptions = String

    enum Call: Equatable {
        case immediate(options: String?)
        case once(at: VirtualTime, tolerance: VirtualTime.Stride, options: String?)
        case repeating(at: VirtualTime, interval: VirtualTime.Stride, tolerance: VirtualTime.Stride, options: String?)
    }

    private struct Job {
        let id: Int
        var due: VirtualTime
        let interval: VirtualTime.Stride?
        let action: () -> Void
    }

    private let lock = NSLock()
    private var clock: VirtualTime
    private var jobs: [Job] = []
    private var nextID = 0
    private var recordedCalls: [Call] = []

    init(now: VirtualTime = VirtualTime(0)) { clock = now }

    var now: VirtualTime { lock.locked { clock } }
    var minimumTolerance: VirtualTime.Stride { .nanoseconds(0) }

    var calls: [Call] { lock.locked { recordedCalls } }
    /// How many actions are waiting.
    var pendingCount: Int { lock.locked { jobs.count } }
    /// When the waiting actions are due, earliest first.
    var pendingDates: [VirtualTime] { lock.locked { jobs.map(\.due).sorted() } }

    func schedule(options: String?, _ action: @escaping () -> Void) {
        lock.locked {
            recordedCalls.append(.immediate(options: options))
            enqueue(at: clock, interval: nil, action)
        }
    }

    func schedule(after date: VirtualTime, tolerance: VirtualTime.Stride, options: String?, _ action: @escaping () -> Void) {
        lock.locked {
            recordedCalls.append(.once(at: date, tolerance: tolerance, options: options))
            enqueue(at: date, interval: nil, action)
        }
    }

    func schedule(
        after date: VirtualTime,
        interval: VirtualTime.Stride,
        tolerance: VirtualTime.Stride,
        options: String?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        let id: Int = lock.locked {
            recordedCalls.append(.repeating(at: date, interval: interval, tolerance: tolerance, options: options))
            return enqueue(at: date, interval: interval, action)
        }
        return AnyCancellable { [weak self] in
            guard let self else { return }
            self.lock.locked { self.jobs.removeAll { $0.id == id } }
        }
    }

    @discardableResult
    private func enqueue(at due: VirtualTime, interval: VirtualTime.Stride?, _ action: @escaping () -> Void) -> Int {
        nextID += 1
        jobs.append(Job(id: nextID, due: due, interval: interval, action: action))
        return nextID
    }

    /// Runs everything that's due now, without moving the clock.
    func run() { advance(by: .nanoseconds(0)) }

    /// Moves the clock forward by `stride`, running each action as its time comes.
    func advance(by stride: VirtualTime.Stride) {
        advance(to: now.advanced(by: stride))
    }

    /// Moves the clock to `target`, running each action as its time comes.
    func advance(to target: VirtualTime) {
        while true {
            let job: Job? = lock.locked {
                let due = jobs.filter { $0.due <= target }
                guard let next = due.min(by: { ($0.due, $0.id) < ($1.due, $1.id) }) else { return nil }
                if next.due > clock { clock = next.due }
                if let interval = next.interval, interval.magnitude > 0,
                    let index = jobs.firstIndex(where: { $0.id == next.id })
                {
                    jobs[index].due = next.due.advanced(by: interval)
                } else {
                    jobs.removeAll { $0.id == next.id }
                }
                return next
            }
            guard let job else { break }
            job.action()
        }
        lock.locked { if target > clock { clock = target } }
    }
}

// MARK: - Tests

final class SchedulerTests: XCTestCase {
    // MARK: Protocol conveniences

    func testConveniencesUseTheMinimumToleranceAndNoOptions() {
        let scheduler = VirtualTimeScheduler(now: VirtualTime(10))
        var runs: [String] = []
        scheduler.schedule { runs.append("now") }
        scheduler.schedule(after: VirtualTime(20)) { runs.append("after") }
        scheduler.schedule(after: VirtualTime(30), tolerance: .nanoseconds(5)) { runs.append("tolerance") }
        let first = scheduler.schedule(after: VirtualTime(40), interval: .nanoseconds(100)) { runs.append("every") }
        let second = scheduler.schedule(after: VirtualTime(50), interval: .nanoseconds(100), tolerance: .nanoseconds(7)) {
            runs.append("every with tolerance")
        }
        XCTAssertEqual(
            scheduler.calls,
            [
                .immediate(options: nil),
                .once(at: VirtualTime(20), tolerance: .nanoseconds(0), options: nil),
                .once(at: VirtualTime(30), tolerance: .nanoseconds(5), options: nil),
                .repeating(at: VirtualTime(40), interval: .nanoseconds(100), tolerance: .nanoseconds(0), options: nil),
                .repeating(at: VirtualTime(50), interval: .nanoseconds(100), tolerance: .nanoseconds(7), options: nil),
            ]
        )
        scheduler.advance(to: VirtualTime(60))
        XCTAssertEqual(runs, ["now", "after", "tolerance", "every", "every with tolerance"])
        first.cancel()
        second.cancel()
        XCTAssertEqual(scheduler.pendingCount, 0)
    }

    func testVirtualSchedulerRunsInTimeOrderAndRepeatsUntilCancelled() {
        let scheduler = VirtualTimeScheduler()
        var runs: [String] = []
        scheduler.schedule(after: VirtualTime(30)) { runs.append("c") }
        scheduler.schedule(after: VirtualTime(10)) { runs.append("a") }
        scheduler.schedule(after: VirtualTime(10)) { runs.append("b") }
        let ticks = scheduler.schedule(after: VirtualTime(5), interval: .nanoseconds(10)) { runs.append("tick") }
        scheduler.advance(to: VirtualTime(30))
        XCTAssertEqual(runs, ["tick", "a", "b", "tick", "tick", "c"])
        scheduler.advance(to: VirtualTime(35))
        XCTAssertEqual(runs.last, "tick")
        ticks.cancel()
        scheduler.advance(by: .seconds(1))
        XCTAssertEqual(runs.count, 7)
        XCTAssertEqual(scheduler.now, VirtualTime(1_000_000_035))
    }

    func testStrideConversionsOfTheVirtualClock() {
        XCTAssertEqual(VirtualTime.Stride.seconds(2).magnitude, 2_000_000_000)
        XCTAssertEqual(VirtualTime.Stride.seconds(0.5).magnitude, 500_000_000)
        XCTAssertEqual(VirtualTime.Stride.milliseconds(3).magnitude, 3_000_000)
        XCTAssertEqual(VirtualTime(0).advanced(by: .milliseconds(250)), VirtualTime(250_000_000))
    }

    // MARK: ImmediateScheduler

    func testImmediateSchedulerRunsEverythingSynchronously() {
        let scheduler = ImmediateScheduler.shared
        var runs: [Int] = []
        scheduler.schedule { runs.append(1) }
        scheduler.schedule(after: scheduler.now.advanced(by: .seconds(10))) { runs.append(2) }
        let repeating = scheduler.schedule(after: scheduler.now, interval: .seconds(1)) { runs.append(3) }
        XCTAssertEqual(runs, [1, 2, 3])
        repeating.cancel()
        XCTAssertEqual(runs, [1, 2, 3])
    }

    func testImmediateSchedulerClockNeverMoves() {
        let scheduler = ImmediateScheduler.shared
        let start = scheduler.now
        XCTAssertEqual(start.advanced(by: .seconds(5)), start)
        XCTAssertEqual(start.distance(to: scheduler.now), .zero)
        XCTAssertEqual(ImmediateScheduler.SchedulerTimeType.Stride.milliseconds(250), .zero)
        XCTAssertEqual(scheduler.minimumTolerance, .zero)
        let stride: ImmediateScheduler.SchedulerTimeType.Stride = 3
        XCTAssertEqual(stride + 4, 7)
        XCTAssertLessThan(stride, 4)
    }

    func testImmediateSchedulerDrivesOperators() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.debounce(for: .seconds(1), scheduler: ImmediateScheduler.shared).subscribe(recorder)
        subject.send(1)
        subject.send(2)
        XCTAssertEqual(recorder.values, [1, 2])
    }

    // MARK: Erasing a scheduler

    /// A scheduler that forwards to another through closures, the way an app hides which scheduler it uses.
    struct ForwardingScheduler<Time: Strideable, Options>: Scheduler where Time.Stride: SchedulerTimeIntervalConvertible {
        typealias SchedulerTimeType = Time
        typealias SchedulerOptions = Options

        private let currentTime: () -> Time
        private let tolerance: () -> Time.Stride
        private let soon: (Options?, @escaping () -> Void) -> Void
        private let later: (Time, Time.Stride, Options?, @escaping () -> Void) -> Void
        private let every: (Time, Time.Stride, Time.Stride, Options?, @escaping () -> Void) -> Cancellable

        init<S: Scheduler>(_ base: S) where S.SchedulerTimeType == Time, S.SchedulerOptions == Options {
            currentTime = { base.now }
            tolerance = { base.minimumTolerance }
            soon = { base.schedule(options: $0, $1) }
            later = { base.schedule(after: $0, tolerance: $1, options: $2, $3) }
            every = { base.schedule(after: $0, interval: $1, tolerance: $2, options: $3, $4) }
        }

        var now: Time { currentTime() }
        var minimumTolerance: Time.Stride { tolerance() }

        func schedule(options: Options?, _ action: @escaping () -> Void) { soon(options, action) }

        func schedule(after date: Time, tolerance: Time.Stride, options: Options?, _ action: @escaping () -> Void) {
            later(date, tolerance, options, action)
        }

        func schedule(
            after date: Time,
            interval: Time.Stride,
            tolerance: Time.Stride,
            options: Options?,
            _ action: @escaping () -> Void
        ) -> Cancellable {
            every(date, interval, tolerance, options, action)
        }
    }

    func testForwardingSchedulerNestsAndForwardsEveryRequirement() {
        let base = VirtualTimeScheduler(now: VirtualTime(7))
        let erased = ForwardingScheduler(ForwardingScheduler(base))
        XCTAssertEqual(erased.now, VirtualTime(7))
        var runs = 0
        erased.schedule(options: "a") { runs += 1 }
        erased.schedule(after: VirtualTime(9), tolerance: .nanoseconds(1), options: "b") { runs += 1 }
        let repeating = erased.schedule(after: VirtualTime(8), interval: .nanoseconds(5), tolerance: .nanoseconds(2), options: "c") {
            runs += 1
        }
        XCTAssertEqual(
            base.calls,
            [
                .immediate(options: "a"),
                .once(at: VirtualTime(9), tolerance: .nanoseconds(1), options: "b"),
                .repeating(at: VirtualTime(8), interval: .nanoseconds(5), tolerance: .nanoseconds(2), options: "c"),
            ]
        )
        base.advance(to: VirtualTime(9))
        XCTAssertEqual(runs, 3)
        repeating.cancel()
        XCTAssertEqual(base.pendingCount, 0)
    }

    #if !canImport(Darwin)
    // MARK: DispatchQueue

    typealias DispatchTimeType = DispatchQueue.SchedulerTimeType
    typealias DispatchStride = DispatchQueue.SchedulerTimeType.Stride

    func testDispatchTimeWrapsDispatchTime() {
        let time = DispatchTimeType(DispatchTime(uptimeNanoseconds: 1))
        XCTAssertEqual(time.dispatchTime.uptimeNanoseconds, 1)
        XCTAssertEqual(time, DispatchTimeType(DispatchTime(uptimeNanoseconds: 1)))
        XCTAssertEqual([time.advanced(by: .milliseconds(250))], [DispatchTimeType(DispatchTime(uptimeNanoseconds: 250_000_001))])
        XCTAssertEqual(time.distance(to: time.advanced(by: .seconds(2))), .seconds(2))
        XCTAssertEqual(time.advanced(by: .seconds(2)).distance(to: time), .seconds(-2))
        XCTAssertLessThan(time, time.advanced(by: .nanoseconds(1)))
        XCTAssertEqual(Set([time, time]).count, 1)
    }

    func testDispatchTimeClampsAtTheEndsOfTheClock() {
        let start = DispatchTimeType(DispatchTime(uptimeNanoseconds: 10))
        XCTAssertEqual(start.advanced(by: .nanoseconds(-100)).dispatchTime.uptimeNanoseconds, 0)
        let late = DispatchTimeType(DispatchTime(uptimeNanoseconds: UInt64.max - 5))
        XCTAssertEqual(late.advanced(by: .seconds(1)).dispatchTime.uptimeNanoseconds, UInt64.max)
    }

    func testDispatchTimeMapsTheFarFutureToDistantFuture() {
        let now = DispatchQueue.main.now
        XCTAssertEqual(now.advanced(by: .nanoseconds(Int.max)).dispatchTime, .distantFuture)
        XCTAssertEqual(now.advanced(by: DispatchStride(.never)).dispatchTime, .distantFuture)
        let decoded = try? JSONDecoder().decode([DispatchTimeType].self, from: Data("[\(UInt64(Int64.max) + 1)]".utf8))
        XCTAssertEqual(decoded?.first?.dispatchTime, .distantFuture)
    }

    func testDispatchFarFutureDeadlinesNeverFire() {
        let queue = DispatchQueue(label: "scheduler-tests")
        let lock = NSLock()
        var runs = 0
        queue.schedule(after: queue.now.advanced(by: .nanoseconds(Int.max))) { lock.locked { runs += 1 } }
        let timer = queue.schedule(after: queue.now.advanced(by: DispatchStride(.never)), interval: .seconds(1)) {
            lock.locked { runs += 1 }
        }
        Thread.sleep(forTimeInterval: 0.2)
        queue.sync {}
        XCTAssertEqual(lock.locked { runs }, 0)
        timer.cancel()
    }

    func testDispatchStrideUnitsAndLiterals() {
        XCTAssertEqual(DispatchStride.seconds(1).magnitude, 1_000_000_000)
        XCTAssertEqual(DispatchStride.seconds(1.5).magnitude, 1_500_000_000)
        XCTAssertEqual(DispatchStride.milliseconds(250).magnitude, 250_000_000)
        XCTAssertEqual(DispatchStride.microseconds(3).magnitude, 3_000)
        XCTAssertEqual(DispatchStride.nanoseconds(42).magnitude, 42)
        XCTAssertEqual(DispatchStride.zero.magnitude, 0)
        let integer: DispatchStride = 2
        let float: DispatchStride = 0.25
        XCTAssertEqual(integer, .seconds(2))
        XCTAssertEqual(float, .milliseconds(250))
        XCTAssertEqual(DispatchStride(.milliseconds(5)), .milliseconds(5))
        XCTAssertEqual(DispatchStride(.seconds(1)), .seconds(1))
        XCTAssertEqual(DispatchStride(.never).magnitude, .max)
        XCTAssertEqual(DispatchStride(exactly: 3), .seconds(3))
        XCTAssertNil(DispatchStride(exactly: Int.max))
        if case .nanoseconds(let ns) = DispatchStride.milliseconds(1).timeInterval {
            XCTAssertEqual(ns, 1_000_000)
        } else {
            XCTFail("expected nanoseconds")
        }
    }

    func testDispatchStrideArithmeticSaturates() {
        XCTAssertEqual(DispatchStride.seconds(1) + .milliseconds(500), .milliseconds(1_500))
        XCTAssertEqual(DispatchStride.seconds(1) - .seconds(3), .seconds(-2))
        // An Int operand scales; a literal on its own would be read as a stride (seconds), as on iOS.
        let four = 4
        let three = 3
        XCTAssertEqual(DispatchStride.milliseconds(250) * four, .seconds(1))
        XCTAssertEqual(three * DispatchStride.seconds(1), .seconds(3))
        XCTAssertEqual((DispatchStride.nanoseconds(.max) + .nanoseconds(1)).magnitude, .max)
        XCTAssertEqual((DispatchStride.nanoseconds(.min) - .nanoseconds(1)).magnitude, .min)
        XCTAssertEqual(DispatchStride.seconds(Double.infinity).magnitude, .max)
        var stride = DispatchStride.seconds(1)
        stride += .seconds(1)
        stride -= .milliseconds(500)
        XCTAssertEqual(stride, .milliseconds(1_500))
        XCTAssertLessThan(DispatchStride.milliseconds(1), .seconds(1))
    }

    func testDispatchTimeAndStrideAreCodable() throws {
        let time = DispatchTimeType(DispatchTime(uptimeNanoseconds: 123_456))
        let decodedTime = try JSONDecoder().decode(DispatchTimeType.self, from: JSONEncoder().encode(time))
        XCTAssertEqual(decodedTime, time)
        let stride = DispatchStride.milliseconds(-7)
        let decodedStride = try JSONDecoder().decode(DispatchStride.self, from: JSONEncoder().encode(stride))
        XCTAssertEqual(decodedStride, stride)
    }

    func testDispatchSchedulerOptionsDefaults() {
        let options = DispatchQueue.SchedulerOptions()
        XCTAssertEqual(options.qos, .unspecified)
        XCTAssertEqual(options.flags, [])
        XCTAssertNil(options.group)
        XCTAssertEqual(DispatchQueue.main.minimumTolerance, .zero)
    }

    func testDispatchQueueRunsActionsOnTheQueue() {
        let done = expectation(description: "ran")
        DispatchQueue.main.schedule {
            XCTAssertTrue(Thread.isMainThread)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
    }

    func testDispatchQueueWaitsForTheDate() {
        let queue = DispatchQueue(label: "scheduler-tests")
        let done = expectation(description: "ran")
        let start = DispatchTime.now()
        queue.schedule(after: queue.now.advanced(by: .milliseconds(100))) {
            XCTAssertGreaterThanOrEqual(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds, 100_000_000)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
    }

    func testDispatchQueueOptionsGroupTracksTheWork() {
        let queue = DispatchQueue(label: "scheduler-tests", attributes: .concurrent)
        let group = DispatchGroup()
        let lock = NSLock()
        var runs = 0
        let options = DispatchQueue.SchedulerOptions(qos: .utility, group: group)
        queue.schedule(options: options) { lock.locked { runs += 1 } }
        queue.schedule(after: queue.now.advanced(by: .milliseconds(20)), tolerance: .zero, options: options) {
            lock.locked { runs += 1 }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(lock.locked { runs }, 2)
    }

    func testDispatchQueueRepeatsUntilCancelled() {
        let queue = DispatchQueue(label: "scheduler-tests")
        let lock = NSLock()
        var runs = 0
        let threeRuns = expectation(description: "three runs")
        var timer: Cancellable?
        timer = queue.schedule(after: queue.now, interval: .milliseconds(10)) {
            let count = lock.locked { () -> Int in
                runs += 1
                return runs
            }
            if count == 3 {
                timer?.cancel()
                threeRuns.fulfill()
            }
        }
        wait(for: [threeRuns], timeout: 5)
        queue.sync {}
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(lock.locked { runs }, 3)
    }

    func testReleasingARepeatingDispatchActionStopsIt() {
        let queue = DispatchQueue(label: "scheduler-tests")
        let lock = NSLock()
        var runs = 0
        var timer: Cancellable? = queue.schedule(after: queue.now.advanced(by: .milliseconds(50)), interval: .milliseconds(10)) {
            lock.locked { runs += 1 }
        }
        XCTAssertNotNil(timer)
        timer = nil
        Thread.sleep(forTimeInterval: 0.2)
        queue.sync {}
        XCTAssertEqual(lock.locked { runs }, 0)
    }

    func testErasedMainQueueSchedulerWithDispatchTypes() {
        typealias Erased = ForwardingScheduler<DispatchQueue.SchedulerTimeType, DispatchQueue.SchedulerOptions>
        let scheduler = Erased(Erased(DispatchQueue.main))
        let subject = PassthroughSubject<Int, Never>()
        let done = expectation(description: "debounced")
        let sent = DispatchTime.now()
        var received: [Int] = []
        let cancellable = subject.debounce(for: .milliseconds(250), scheduler: scheduler).sink { value in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertGreaterThanOrEqual(DispatchTime.now().uptimeNanoseconds - sent.uptimeNanoseconds, 250_000_000)
            received.append(value)
            done.fulfill()
        }
        subject.send(1)
        subject.send(2)
        wait(for: [done], timeout: 5)
        XCTAssertEqual(received, [2])
        cancellable.cancel()
    }

    // MARK: RunLoop

    typealias RunLoopStride = RunLoop.SchedulerTimeType.Stride

    func testRunLoopTimeAndStride() throws {
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let time = RunLoop.SchedulerTimeType(date)
        XCTAssertEqual(time.advanced(by: .milliseconds(500)).date, Date(timeIntervalSinceReferenceDate: 100.5))
        XCTAssertEqual(time.distance(to: RunLoop.SchedulerTimeType(Date(timeIntervalSinceReferenceDate: 98))), .seconds(-2))
        XCTAssertEqual(RunLoopStride.seconds(2).timeInterval, 2)
        XCTAssertEqual(RunLoopStride.microseconds(5).timeInterval, 0.000_005, accuracy: 1e-12)
        XCTAssertEqual(RunLoopStride.nanoseconds(5).timeInterval, 0.000_000_005, accuracy: 1e-15)
        let literal: RunLoopStride = 1
        XCTAssertEqual(literal + 0.5, .seconds(1.5))
        let decoded = try JSONDecoder().decode(RunLoop.SchedulerTimeType.self, from: JSONEncoder().encode(time))
        XCTAssertEqual(decoded, time)
    }

    func testRunLoopRunsActionsWhenItRuns() {
        let runLoop = RunLoop.current
        var runs: [String] = []
        runLoop.schedule { runs.append("now") }
        runLoop.schedule(after: runLoop.now.advanced(by: .milliseconds(50))) { runs.append("later") }
        XCTAssertEqual(runs, [])
        let deadline = Date().addingTimeInterval(5)
        while runs.count < 2, Date() < deadline {
            _ = runLoop.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(runs, ["now", "later"])
    }

    func testRunLoopRepeatsUntilCancelled() {
        let runLoop = RunLoop.current
        var runs = 0
        let timer = runLoop.schedule(after: runLoop.now, interval: .milliseconds(10)) { runs += 1 }
        let deadline = Date().addingTimeInterval(5)
        while runs < 3, Date() < deadline {
            _ = runLoop.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        timer.cancel()
        let stopped = runs
        runLoop.run(until: Date().addingTimeInterval(0.1))
        XCTAssertGreaterThanOrEqual(stopped, 3)
        XCTAssertEqual(runs, stopped)
    }

    // MARK: OperationQueue

    func testOperationQueueRunsActionsAsOperations() {
        let queue = OperationQueue()
        let lock = NSLock()
        var runs: [String] = []
        let done = expectation(description: "ran")
        done.expectedFulfillmentCount = 2
        queue.schedule {
            lock.locked { runs.append("now") }
            done.fulfill()
        }
        queue.schedule(after: queue.now.advanced(by: .milliseconds(50))) {
            lock.locked { runs.append("later") }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(lock.locked { runs }, ["now", "later"])
    }

    func testOperationQueueRepeatsUntilCancelled() {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let lock = NSLock()
        var runs = 0
        let threeRuns = expectation(description: "three runs")
        let timer = queue.schedule(after: queue.now, interval: .milliseconds(10)) {
            let count = lock.locked { () -> Int in
                runs += 1
                return runs
            }
            if count == 3 { threeRuns.fulfill() }
        }
        wait(for: [threeRuns], timeout: 5)
        timer.cancel()
        Thread.sleep(forTimeInterval: 0.05)
        queue.waitUntilAllOperationsAreFinished()
        let stopped = lock.locked { runs }
        Thread.sleep(forTimeInterval: 0.1)
        queue.waitUntilAllOperationsAreFinished()
        XCTAssertEqual(lock.locked { runs }, stopped)
    }
    #endif
}
