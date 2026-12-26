// ImmediateScheduler: a scheduler that runs every action right away, on the calling thread.

/// A scheduler that runs each action synchronously, as soon as it's scheduled, whatever time was asked for.
///
/// Its clock never moves: `now` is always the same moment, and every stride, however it was made, has zero length.
/// A repeating action runs once, immediately, and the returned cancellable does nothing.
public struct ImmediateScheduler: Scheduler, Sendable {
    /// The single moment of the immediate scheduler's clock.
    public struct SchedulerTimeType: Strideable, Hashable, Sendable {
        /// A duration on the immediate scheduler's clock. Every stride is zero long, so strides only carry the
        /// value they were made with for arithmetic and comparison.
        public struct Stride: ExpressibleByFloatLiteral, Comparable, SignedNumeric, Codable, Hashable, Sendable,
            SchedulerTimeIntervalConvertible
        {
            public typealias FloatLiteralType = Double
            public typealias IntegerLiteralType = Int
            public typealias Magnitude = Int

            /// The stride's value.
            public var magnitude: Int

            /// Makes a stride with the given value.
            public init(_ value: Int) { magnitude = value }

            public init(integerLiteral value: Int) { self.init(value) }

            public init(floatLiteral value: Double) { self.init(Int(value)) }

            public init?<T: BinaryInteger>(exactly source: T) {
                guard let value = Int(exactly: source) else { return nil }
                self.init(value)
            }

            public static func < (lhs: Stride, rhs: Stride) -> Bool { lhs.magnitude < rhs.magnitude }

            public static func == (a: ImmediateScheduler.SchedulerTimeType.Stride, b: ImmediateScheduler.SchedulerTimeType.Stride) -> Bool {
                a.magnitude == b.magnitude
            }

            public init(from decoder: any Decoder) throws {
                self.init(try decoder.singleValueContainer().decode(Int.self))
            }

            /// Encodes the stride's value as a single integer.
            public func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(magnitude)
            }

            public static func + (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude &+ rhs.magnitude) }
            public static func - (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude &- rhs.magnitude) }
            public static func * (lhs: Stride, rhs: Stride) -> Stride { Stride(lhs.magnitude &* rhs.magnitude) }
            public static func += (lhs: inout Stride, rhs: Stride) { lhs = lhs + rhs }
            public static func -= (lhs: inout Stride, rhs: Stride) { lhs = lhs - rhs }
            public static func *= (lhs: inout Stride, rhs: Stride) { lhs = lhs * rhs }

            // Time passes instantly on this scheduler, so every duration is zero.
            public static func seconds(_ s: Int) -> Stride { 0 }
            public static func seconds(_ s: Double) -> Stride { 0 }
            public static func milliseconds(_ ms: Int) -> Stride { 0 }
            public static func microseconds(_ us: Int) -> Stride { 0 }
            public static func nanoseconds(_ ns: Int) -> Stride { 0 }
        }

        /// The distance to any other moment, which is always zero.
        public func distance(to other: SchedulerTimeType) -> Stride { 0 }

        /// The same moment: the clock doesn't move.
        public func advanced(by n: Stride) -> SchedulerTimeType { self }
    }

    /// The immediate scheduler takes no options.
    public typealias SchedulerOptions = Never

    /// The shared immediate scheduler.
    public static let shared = ImmediateScheduler()

    public var now: SchedulerTimeType { SchedulerTimeType() }

    public var minimumTolerance: SchedulerTimeType.Stride { 0 }

    /// Runs `action` now.
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        action()
    }

    /// Runs `action` now: the date and tolerance are ignored.
    public func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) {
        action()
    }

    /// Runs `action` once, now, and returns a cancellable that does nothing.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        action()
        return AnyCancellable {}
    }
}
