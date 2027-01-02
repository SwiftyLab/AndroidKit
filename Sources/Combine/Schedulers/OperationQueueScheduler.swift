// OperationQueue as a Scheduler: its time type (wrapping Date), stride (seconds) and options.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android.
#if !canImport(Darwin)
import Dispatch
import Foundation

extension OperationQueue: Scheduler {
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

    /// An operation queue takes no options.
    public struct SchedulerOptions: Sendable {}

    /// The current date.
    public var now: SchedulerTimeType { SchedulerTimeType(Date()) }

    /// Zero: operation queues take no minimum tolerance.
    public var minimumTolerance: SchedulerTimeType.Stride { 0 }

    /// Adds `action` to the queue as an operation.
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        let action = SchedulerAction(action)
        addOperation { action.run() }
    }

    /// Adds `action` to the queue once `date` has passed (a dispatch timer waits for it). `tolerance` is ignored.
    public func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) {
        let action = SchedulerAction(action)
        DispatchQueue.global().asyncAfter(deadline: RunLoop.dispatchTime(for: date.date)) {
            self.addOperation { action.run() }
        }
    }

    /// Adds `action` to the queue at `date` and then every `interval`. Cancelling the result, or releasing it,
    /// stops the repetition; operations already added still run.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        let action = SchedulerAction(action)
        weak let queue: OperationQueue? = self
        return DispatchQueue.global().schedule(
            after: DispatchQueue.SchedulerTimeType(RunLoop.dispatchTime(for: date.date)),
            interval: .seconds(interval.timeInterval),
            tolerance: .seconds(max(0, tolerance.timeInterval)),
            options: nil
        ) {
            queue?.addOperation { action.run() }
        }
    }
}
#endif
