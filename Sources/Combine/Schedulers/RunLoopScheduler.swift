// RunLoop as a Scheduler: its time type (wrapping Date), stride (seconds) and options.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android.
#if !canImport(Darwin)
import Dispatch
import Foundation

extension RunLoop: Scheduler {
    /// A moment on the wall clock, as a `Date`.
    public struct SchedulerTimeType: Strideable, Codable, Hashable, Sendable {
        /// The moment as a `Date`.
        public var date: Date

        /// Wraps a `Date`.
        public init(_ date: Date) {
            self.date = date
        }

        /// The time from this moment to `other`, negative if `other` is earlier.
        public func distance(to other: SchedulerTimeType) -> Stride {
            Stride(other.date.timeIntervalSince(date))
        }

        /// The moment `n` later (earlier, if `n` is negative).
        public func advanced(by n: Stride) -> SchedulerTimeType {
            SchedulerTimeType(date.addingTimeInterval(n.timeInterval))
        }

        public static func < (lhs: SchedulerTimeType, rhs: SchedulerTimeType) -> Bool { lhs.date < rhs.date }

        /// A duration in seconds. Integer and float literals are seconds.
        public struct Stride: SchedulerTimeIntervalConvertible, Comparable, SignedNumeric, ExpressibleByFloatLiteral,
            Hashable, Codable, Sendable
        {
            public typealias FloatLiteralType = TimeInterval
            public typealias IntegerLiteralType = TimeInterval
            public typealias Magnitude = TimeInterval

            /// The duration in seconds. Unlike most `SignedNumeric` types it keeps its sign.
            public var magnitude: TimeInterval

            /// The duration in seconds.
            public var timeInterval: TimeInterval { magnitude }

            /// Makes a stride of `timeInterval` seconds.
            public init(_ timeInterval: TimeInterval) { magnitude = timeInterval }

            public init(integerLiteral value: TimeInterval) { self.init(value) }
            public init(floatLiteral value: TimeInterval) { self.init(value) }

            public init?<T: BinaryInteger>(exactly source: T) {
                guard let seconds = TimeInterval(exactly: source) else { return nil }
                self.init(seconds)
            }

            public static func < (lhs: Stride, rhs: Stride) -> Bool { lhs.magnitude < rhs.magnitude }

            public static func + (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude + rhs.magnitude) }
            public static func - (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude - rhs.magnitude) }
            public static func * (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude * rhs.magnitude) }
            public static func += (lhs: inout Stride, rhs: Stride) { lhs = lhs + rhs }
            public static func -= (lhs: inout Stride, rhs: Stride) { lhs = lhs - rhs }
            public static func *= (lhs: inout Stride, rhs: Stride) { lhs = lhs * rhs }

            public static func seconds(_ s: Int) -> Stride { Stride(TimeInterval(s)) }
            public static func seconds(_ s: Double) -> Stride { Stride(s) }
            public static func milliseconds(_ ms: Int) -> Stride { Stride(TimeInterval(ms) / 1_000) }
            public static func microseconds(_ us: Int) -> Stride { Stride(TimeInterval(us) / 1_000_000) }
            public static func nanoseconds(_ ns: Int) -> Stride { Stride(TimeInterval(ns) / 1_000_000_000) }
        }
    }

    /// A run loop takes no options.
    public struct SchedulerOptions: Sendable {}

    /// The current date.
    public var now: SchedulerTimeType { SchedulerTimeType(Date()) }

    /// Zero: run loop timers take no minimum tolerance.
    public var minimumTolerance: SchedulerTimeType.Stride { 0 }

    /// Runs `action` on the next pass of the run loop, in its default mode.
    ///
    /// On Android the main thread runs Android's looper rather than a `RunLoop`, so work for `RunLoop.main` goes
    /// to the main dispatch queue instead (as does every other `schedule` method below).
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        if let queue = mainQueueStandIn {
            let action = SchedulerAction(action)
            queue.async { action.run() }
            return
        }
        schedule(after: now, tolerance: minimumTolerance, options: options, action)
    }

    /// Runs `action` on the run loop, in its default mode, once `date` has passed.
    public func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) {
        if let queue = mainQueueStandIn {
            let action = SchedulerAction(action)
            queue.asyncAfter(deadline: RunLoop.dispatchTime(for: date.date)) { action.run() }
            return
        }
        let action = SchedulerAction(action)
        let timer = Timer(fire: date.date, interval: 0, repeats: false) { _ in action.run() }
        timer.tolerance = max(0, tolerance.timeInterval)
        add(timer, forMode: .default)
    }

    /// Runs `action` on the run loop at `date` and then every `interval`, with a repeating timer. Cancelling the
    /// result, or releasing it, invalidates the timer.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        if let queue = mainQueueStandIn {
            return queue.schedule(
                after: DispatchQueue.SchedulerTimeType(RunLoop.dispatchTime(for: date.date)),
                interval: .seconds(interval.timeInterval),
                tolerance: .seconds(tolerance.timeInterval),
                options: nil,
                action
            )
        }
        let action = SchedulerAction(action)
        let timer = Timer(fire: date.date, interval: max(0, interval.timeInterval), repeats: interval.timeInterval > 0) {
            _ in action.run()
        }
        timer.tolerance = max(0, tolerance.timeInterval)
        add(timer, forMode: .default)
        return AnyCancellable { timer.invalidate() }
    }

    /// The dispatch queue that stands in for this run loop, if it can't run timers itself: the main queue for the
    /// main run loop on Android.
    var mainQueueStandIn: DispatchQueue? {
        #if os(Android)
        return self === RunLoop.main ? DispatchQueue.main : nil
        #else
        return nil
        #endif
    }

    /// The dispatch time when `date` comes round.
    static func dispatchTime(for date: Date) -> DispatchTime {
        let seconds = max(0, date.timeIntervalSinceNow)
        return .now() + .nanoseconds(Int(min(seconds * 1_000_000_000, Double(Int.max / 2))))
    }
}
#endif
