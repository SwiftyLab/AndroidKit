// DispatchQueue as a Scheduler: its time type (wrapping DispatchTime), stride (nanoseconds) and options.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android. (AndroidKit never builds for Apple platforms; this only keeps host checks
// of the rest of the module compiling.)
#if !canImport(Darwin)
import Dispatch
import Foundation

extension DispatchQueue: Scheduler {
    /// A moment on the dispatch clock (`DispatchTime`, which doesn't advance while the device sleeps).
    public struct SchedulerTimeType: Strideable, Codable, Hashable, Sendable {
        /// The moment as a `DispatchTime`.
        public var dispatchTime: DispatchTime

        /// Wraps a `DispatchTime`.
        public init(_ time: DispatchTime) {
            dispatchTime = time
        }

        /// The time from this moment to `other`, negative if `other` is earlier.
        public func distance(to other: SchedulerTimeType) -> Stride {
            let start = dispatchTime.uptimeNanoseconds
            let end = other.dispatchTime.uptimeNanoseconds
            if end >= start {
                return Stride(nanoseconds: Int(clamping: end - start))
            }
            let back = start - end
            return Stride(nanoseconds: back > UInt64(Int.max) ? Int.min : -Int(back))
        }

        /// The moment `n` later (earlier, if `n` is negative), kept within the clock's range.
        public func advanced(by n: Stride) -> SchedulerTimeType {
            let start = dispatchTime.uptimeNanoseconds
            let moved: UInt64
            if n.magnitude >= 0 {
                let (sum, overflow) = start.addingReportingOverflow(UInt64(n.magnitude))
                moved = overflow ? .max : sum
            } else {
                let back = UInt64(n.magnitude.magnitude)
                moved = back >= start ? 0 : start - back
            }
            return SchedulerTimeType(Self.dispatchTime(uptimeNanoseconds: moved))
        }

        /// Makes a `DispatchTime`, treating anything at or past `Int64.max` nanoseconds as `.distantFuture`.
        /// libdispatch on Linux and Android reads a raw time with its top bit set as a wall-clock time (one in the
        /// past), so such a deadline would fire at once instead of never.
        static func dispatchTime(uptimeNanoseconds ns: UInt64) -> DispatchTime {
            ns >= UInt64(Int64.max) ? .distantFuture : DispatchTime(uptimeNanoseconds: ns)
        }

        public static func == (lhs: SchedulerTimeType, rhs: SchedulerTimeType) -> Bool {
            lhs.dispatchTime.uptimeNanoseconds == rhs.dispatchTime.uptimeNanoseconds
        }

        public static func < (lhs: SchedulerTimeType, rhs: SchedulerTimeType) -> Bool {
            lhs.dispatchTime.uptimeNanoseconds < rhs.dispatchTime.uptimeNanoseconds
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(dispatchTime.uptimeNanoseconds)
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            self.init(Self.dispatchTime(uptimeNanoseconds: try container.decode(UInt64.self)))
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(dispatchTime.uptimeNanoseconds)
        }

        /// A duration on the dispatch clock, counted in nanoseconds. Integer and float literals are seconds.
        public struct Stride: SchedulerTimeIntervalConvertible, Comparable, SignedNumeric, ExpressibleByFloatLiteral,
            Hashable, Codable, Sendable
        {
            public typealias FloatLiteralType = Double
            public typealias IntegerLiteralType = Int
            public typealias Magnitude = Int

            /// The duration in nanoseconds. Unlike most `SignedNumeric` types it keeps its sign.
            public var magnitude: Int

            /// The duration as a `DispatchTimeInterval` (in nanoseconds).
            public var timeInterval: DispatchTimeInterval {
                .nanoseconds(magnitude)
            }

            fileprivate init(nanoseconds: Int) {
                magnitude = nanoseconds
            }

            /// Makes a stride from a `DispatchTimeInterval`. `.never` is the longest stride there is.
            public init(_ timeInterval: DispatchTimeInterval) {
                switch timeInterval {
                case .seconds(let s): self.init(nanoseconds: Stride.scaled(s, by: 1_000_000_000))
                case .milliseconds(let ms): self.init(nanoseconds: Stride.scaled(ms, by: 1_000_000))
                case .microseconds(let us): self.init(nanoseconds: Stride.scaled(us, by: 1_000))
                case .nanoseconds(let ns): self.init(nanoseconds: ns)
                case .never: self.init(nanoseconds: .max)
                @unknown default: self.init(nanoseconds: .max)
                }
            }

            /// Makes a stride of `timeInterval` seconds.
            public init(_ timeInterval: Double) {
                self.init(nanoseconds: Stride.nanoseconds(fromSeconds: timeInterval))
            }

            /// Makes a stride of `timeInterval` seconds.
            public init(_ timeInterval: Int) {
                self.init(nanoseconds: Stride.scaled(timeInterval, by: 1_000_000_000))
            }

            public init(floatLiteral value: Double) {
                self.init(value)
            }

            public init(integerLiteral value: Int) {
                self.init(value)
            }

            /// Makes a stride of `source` seconds, or nil if that many nanoseconds don't fit in an `Int`.
            public init?<T: BinaryInteger>(exactly source: T) {
                guard let seconds = Int(exactly: source) else { return nil }
                let (ns, overflow) = seconds.multipliedReportingOverflow(by: 1_000_000_000)
                guard !overflow else { return nil }
                self.init(nanoseconds: ns)
            }

            public static func < (lhs: Stride, rhs: Stride) -> Bool { lhs.magnitude < rhs.magnitude }

            public static func + (lhs: Stride, rhs: Stride) -> Stride {
                Stride(nanoseconds: saturating(lhs.magnitude.addingReportingOverflow(rhs.magnitude)))
            }

            public static func - (lhs: Stride, rhs: Stride) -> Stride {
                Stride(nanoseconds: saturating(lhs.magnitude.subtractingReportingOverflow(rhs.magnitude)))
            }

            /// Multiplies the two durations' nanosecond counts (as `SignedNumeric` requires). To scale a duration,
            /// multiply it by an `Int` value; an integer literal operand is read as a stride of that many seconds.
            public static func * (lhs: Stride, rhs: Stride) -> Stride {
                Stride(nanoseconds: scaled(lhs.magnitude, by: rhs.magnitude))
            }

            /// The duration `rhs` times over.
            public static func * (lhs: Stride, rhs: Int) -> Stride {
                Stride(nanoseconds: scaled(lhs.magnitude, by: rhs))
            }

            /// The duration `lhs` times over.
            public static func * (lhs: Int, rhs: Stride) -> Stride {
                rhs * lhs
            }

            public static func += (lhs: inout Stride, rhs: Stride) { lhs = lhs + rhs }
            public static func -= (lhs: inout Stride, rhs: Stride) { lhs = lhs - rhs }
            public static func *= (lhs: inout Stride, rhs: Stride) { lhs = lhs * rhs }

            public static func seconds(_ s: Int) -> Stride { Stride(s) }
            public static func seconds(_ s: Double) -> Stride { Stride(s) }
            public static func milliseconds(_ ms: Int) -> Stride { Stride(nanoseconds: scaled(ms, by: 1_000_000)) }
            public static func microseconds(_ us: Int) -> Stride { Stride(nanoseconds: scaled(us, by: 1_000)) }
            public static func nanoseconds(_ ns: Int) -> Stride { Stride(nanoseconds: ns) }

            public init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                self.init(nanoseconds: try container.decode(Int.self))
            }

            public func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(magnitude)
            }

            private static func scaled(_ value: Int, by factor: Int) -> Int {
                let (product, overflow) = value.multipliedReportingOverflow(by: factor)
                guard overflow else { return product }
                return (value < 0) != (factor < 0) ? .min : .max
            }

            private static func saturating(_ result: (partialValue: Int, overflow: Bool)) -> Int {
                guard result.overflow else { return result.partialValue }
                // Overflow past the top wraps negative, and the other way round.
                return result.partialValue < 0 ? .max : .min
            }

            private static func nanoseconds(fromSeconds seconds: Double) -> Int {
                let ns = (seconds * 1_000_000_000).rounded()
                guard ns.isFinite else { return seconds.isNaN ? 0 : (seconds < 0 ? .min : .max) }
                if ns >= Double(Int.max) { return .max }
                if ns <= Double(Int.min) { return .min }
                return Int(ns)
            }
        }
    }

    /// Settings for a closure scheduled on a dispatch queue.
    public struct SchedulerOptions: @unchecked Sendable {
        /// The quality of service the closure runs at.
        public var qos: DispatchQoS
        /// The work item flags (for example `.barrier`).
        public var flags: DispatchWorkItemFlags
        /// A group the closure belongs to until it has run.
        public var group: DispatchGroup?

        public init(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], group: DispatchGroup? = nil) {
            self.qos = qos
            self.flags = flags
            self.group = group
        }
    }

    /// The current dispatch time.
    public var now: SchedulerTimeType {
        SchedulerTimeType(.now())
    }

    /// Zero: dispatch queues take no minimum tolerance.
    public var minimumTolerance: SchedulerTimeType.Stride {
        .nanoseconds(0)
    }

    /// Runs `action` asynchronously on the queue.
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        let options = options ?? SchedulerOptions()
        let action = SchedulerAction(action)
        async(group: options.group, qos: options.qos, flags: options.flags) { action.run() }
    }

    /// Runs `action` on the queue at `date`. Dispatch has no leeway for one-shot work, so `tolerance` is ignored.
    public func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) {
        let options = options ?? SchedulerOptions()
        let action = SchedulerAction(action)
        guard let group = options.group else {
            asyncAfter(deadline: date.dispatchTime, qos: options.qos, flags: options.flags) { action.run() }
            return
        }
        group.enter()
        asyncAfter(deadline: date.dispatchTime, qos: options.qos, flags: options.flags) {
            action.run()
            group.leave()
        }
    }

    /// Runs `action` on the queue at `date` and then every `interval`, with a dispatch timer whose leeway is
    /// `tolerance`. Cancelling the result, or releasing it, stops the timer. A zero or negative interval runs the
    /// action once.
    public func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: SchedulerOptions?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        let options = options ?? SchedulerOptions()
        let timer = DispatchSource.makeTimerSource(queue: self)
        let repeating: DispatchTimeInterval = interval.magnitude > 0 ? interval.timeInterval : .never
        timer.schedule(
            deadline: date.dispatchTime,
            repeating: repeating,
            leeway: .nanoseconds(max(0, tolerance.magnitude))
        )
        let action = SchedulerAction(action)
        timer.setEventHandler(qos: options.qos, flags: options.flags) { action.run() }
        timer.resume()
        return AnyCancellable { timer.cancel() }
    }
}
#endif
