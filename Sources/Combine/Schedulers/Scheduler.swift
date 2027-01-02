// The Scheduler protocol, the stride conversions schedulers' time types share, and the shorter ways to schedule.

/// A stride that can be made from a number of seconds, milliseconds, microseconds or nanoseconds, so time-based
/// operators can be written without knowing a scheduler's time type.
public protocol SchedulerTimeIntervalConvertible {
    static func seconds(_ s: Int) -> Self
    static func seconds(_ s: Double) -> Self
    static func milliseconds(_ ms: Int) -> Self
    static func microseconds(_ us: Int) -> Self
    static func nanoseconds(_ ns: Int) -> Self
}

/// Something that runs closures now or at a time of its own clock: a queue, a run loop, a test's virtual clock.
///
/// Time-based operators (`debounce`, `delay`, `throttle`, `timeout`, `receive(on:)` and others) take one, so the
/// same chain can run on a real queue in the app and on a hand-advanced clock in tests.
public protocol Scheduler<SchedulerTimeType> {
    /// The scheduler's notion of a moment. Its stride is a duration.
    associatedtype SchedulerTimeType: Strideable where SchedulerTimeType.Stride: SchedulerTimeIntervalConvertible

    /// Extra settings for each scheduled closure (for example a queue's quality of service).
    associatedtype SchedulerOptions

    /// The scheduler's current time.
    var now: SchedulerTimeType { get }

    /// The smallest tolerance the scheduler honours; operators pass it when they have none of their own.
    var minimumTolerance: SchedulerTimeType.Stride { get }

    /// Runs `action` as soon as the scheduler can.
    func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void)

    /// Runs `action` once, at or after `date`, give or take `tolerance`.
    func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    )

    /// Runs `action` at `date` and then every `interval` until the result is cancelled.
    ///
    /// Operators that need to call off a pending one-shot action (`debounce`, `timeout`) use this form and cancel
    /// the result after the first run, since it's the only one that can be cancelled.
    func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> Cancellable
}

extension Scheduler {
    /// Runs `action` as soon as the scheduler can, with no options.
    public func schedule(_ action: @escaping () -> Void) {
        schedule(options: nil, action)
    }

    /// Runs `action` once at or after `date`, with the scheduler's minimum tolerance and no options.
    public func schedule(after date: SchedulerTimeType, _ action: @escaping () -> Void) {
        schedule(after: date, tolerance: minimumTolerance, options: nil, action)
    }

    /// Runs `action` once at or after `date`, give or take `tolerance`, with no options.
    public func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        _ action: @escaping () -> Void
    ) {
        schedule(after: date, tolerance: tolerance, options: nil, action)
    }

    /// Runs `action` at `date` and then every `interval`, with the scheduler's minimum tolerance and no options.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        schedule(after: date, interval: interval, tolerance: minimumTolerance, options: nil, action)
    }

    /// Runs `action` at `date` and then every `interval`, give or take `tolerance`, with no options.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        schedule(after: date, interval: interval, tolerance: tolerance, options: nil, action)
    }
}

/// A one-shot action scheduled through the cancellable (repeating) form of `schedule`, which the owner can call
/// off before it runs. Internal helper for operators that restart or abandon a pending action (`debounce`,
/// `timeout`).
///
/// The action runs at most once: the repetition is cancelled as soon as it has run, including when the scheduler
/// runs it before `schedule` has even returned.
final class ScheduledOnce {
    private let lock = CombineLock()
    private var cancellable: Cancellable?
    private var isDone = false

    private init() {}

    /// Schedules `action` to run once at `date`.
    static func schedule<S: Scheduler>(
        on scheduler: S,
        after date: S.SchedulerTimeType,
        interval: S.SchedulerTimeType.Stride,
        tolerance: S.SchedulerTimeType.Stride,
        options: S.SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> ScheduledOnce {
        let once = ScheduledOnce()
        let cancellable = scheduler.schedule(after: date, interval: interval, tolerance: tolerance, options: options) {
            [weak once] in
            guard let once, once.finish() else { return }
            action()
        }
        let keep: Bool = once.lock.withLock {
            guard !once.isDone else { return false }
            once.cancellable = cancellable
            return true
        }
        if !keep { cancellable.cancel() }
        return once
    }

    /// Marks the action done; returns false if it already ran or was cancelled.
    private func finish() -> Bool {
        let cancellable: Cancellable?? = lock.withLock {
            guard !isDone else { return nil }
            isDone = true
            defer { self.cancellable = nil }
            return .some(self.cancellable)
        }
        guard let cancellable else { return false }
        cancellable?.cancel()
        return true
    }

    /// Calls the action off if it hasn't run yet, and releases it.
    func cancel() {
        _ = finish()
    }
}

/// A scheduled action, marked `Sendable` so it can go to Dispatch and Foundation APIs that take `@Sendable`
/// closures. The `Scheduler` protocol takes plain closures, as on iOS: running them where the scheduler runs work is
/// the caller's choice.
struct SchedulerAction: @unchecked Sendable {
    let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }
}
