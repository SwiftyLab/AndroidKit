// Subscribers.Demand: how many values a subscriber has asked for, and the arithmetic publishers do on it.

extension Subscribers {
    /// A number of values a subscriber wants: a count (`.max(n)`), or `.unlimited`.
    ///
    /// The arithmetic saturates rather than trapping: a sum or product past `Int.max` is `.unlimited`, anything
    /// combined with `.unlimited` stays `.unlimited` (except that subtracting `.unlimited` from a count gives
    /// `.none`), and a result below zero is `.none`.
    public struct Demand: Equatable, Comparable, Hashable, Codable, Sendable, CustomStringConvertible {
        /// The count, with `UInt.max` meaning unlimited. Finite counts never exceed `Int.max`.
        let rawValue: UInt

        private static let unlimitedRawValue = UInt.max

        private init(rawValue: UInt) { self.rawValue = rawValue }

        /// Every value the publisher has.
        public static let unlimited = Demand(rawValue: unlimitedRawValue)

        /// No values.
        public static let none = Demand(rawValue: 0)

        /// At most `value` values. `value` must not be negative.
        @inline(__always)
        public static func max(_ value: Int) -> Demand {
            precondition(value >= 0, "A demand can't be negative")
            return Demand(rawValue: UInt(value))
        }

        /// A demand from a count that may be out of range: negative counts are `.none`, counts past `Int.max`
        /// are `.unlimited`.
        private static func clamped(_ value: UInt) -> Demand {
            value > UInt(Int.max) ? .unlimited : Demand(rawValue: value)
        }

        /// The count, or nil when unlimited.
        public var max: Int? { rawValue == Demand.unlimitedRawValue ? nil : Int(rawValue) }

        public var description: String {
            rawValue == Demand.unlimitedRawValue ? "unlimited" : "max(\(rawValue))"
        }

        // MARK: Arithmetic between demands

        public static func + (lhs: Demand, rhs: Demand) -> Demand {
            if lhs == .unlimited || rhs == .unlimited { return .unlimited }
            // Both are at most Int.max, so the sum fits in UInt.
            return clamped(lhs.rawValue + rhs.rawValue)
        }

        public static func - (lhs: Demand, rhs: Demand) -> Demand {
            if lhs == .unlimited { return .unlimited }
            if rhs == .unlimited { return .none }
            return lhs.rawValue > rhs.rawValue ? Demand(rawValue: lhs.rawValue - rhs.rawValue) : .none
        }

        public static func * (lhs: Demand, rhs: Int) -> Demand {
            if lhs == .unlimited { return .unlimited }
            if rhs <= 0 { return .none }
            let (product, overflow) = lhs.rawValue.multipliedReportingOverflow(by: UInt(rhs))
            return overflow ? .unlimited : clamped(product)
        }

        public static func += (lhs: inout Demand, rhs: Demand) { lhs = lhs + rhs }
        public static func -= (lhs: inout Demand, rhs: Demand) { lhs = lhs - rhs }
        public static func *= (lhs: inout Demand, rhs: Int) { lhs = lhs * rhs }

        // MARK: Arithmetic with counts

        public static func + (lhs: Demand, rhs: Int) -> Demand {
            if lhs == .unlimited { return .unlimited }
            if rhs < 0 { return lhs.subtracting(rhs.magnitude) }
            return clamped(lhs.rawValue + UInt(rhs))
        }

        public static func - (lhs: Demand, rhs: Int) -> Demand {
            if lhs == .unlimited { return .unlimited }
            if rhs < 0 { return clamped(lhs.rawValue + rhs.magnitude) }
            return lhs.subtracting(UInt(rhs))
        }

        /// A finite demand less `count`, floored at `.none`.
        private func subtracting(_ count: UInt) -> Demand {
            rawValue > count ? Demand(rawValue: rawValue - count) : .none
        }

        public static func += (lhs: inout Demand, rhs: Int) { lhs = lhs + rhs }
        public static func -= (lhs: inout Demand, rhs: Int) { lhs = lhs - rhs }

        // MARK: Comparison (`.unlimited` is greater than every count)

        public static func < (lhs: Demand, rhs: Demand) -> Bool { lhs.rawValue < rhs.rawValue }

        public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }

        public static func == (lhs: Demand, rhs: Int) -> Bool { lhs.max == rhs }
        public static func != (lhs: Demand, rhs: Int) -> Bool { lhs.max != rhs }
        public static func == (lhs: Int, rhs: Demand) -> Bool { rhs.max == lhs }
        public static func != (lhs: Int, rhs: Demand) -> Bool { rhs.max != lhs }

        public static func < (lhs: Demand, rhs: Int) -> Bool { compare(lhs, rhs) < 0 }
        public static func <= (lhs: Demand, rhs: Int) -> Bool { compare(lhs, rhs) <= 0 }
        public static func > (lhs: Demand, rhs: Int) -> Bool { compare(lhs, rhs) > 0 }
        public static func >= (lhs: Demand, rhs: Int) -> Bool { compare(lhs, rhs) >= 0 }
        public static func < (lhs: Int, rhs: Demand) -> Bool { compare(rhs, lhs) > 0 }
        public static func <= (lhs: Int, rhs: Demand) -> Bool { compare(rhs, lhs) >= 0 }
        public static func > (lhs: Int, rhs: Demand) -> Bool { compare(rhs, lhs) < 0 }
        public static func >= (lhs: Int, rhs: Demand) -> Bool { compare(rhs, lhs) <= 0 }

        /// -1, 0 or 1 as `demand` is less than, equal to or greater than `count`.
        private static func compare(_ demand: Demand, _ count: Int) -> Int {
            guard let max = demand.max else { return 1 }
            return max < count ? -1 : (max == count ? 0 : 1)
        }

        // MARK: Codable (the raw count, with UInt.max for unlimited)

        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(UInt.self)
            self = raw == Demand.unlimitedRawValue ? .unlimited : Demand.clamped(raw)
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }
}

/// Bookkeeping for the demand a downstream subscriber has granted and not yet used. Not thread-safe on its own:
/// keep it inside state guarded by a lock. Internal helper for operators and subjects.
struct DemandCounter {
    private(set) var demand: Subscribers.Demand = .none

    init(_ demand: Subscribers.Demand = .none) { self.demand = demand }

    /// Whether at least one more value may be sent.
    var canSend: Bool { demand > 0 }

    /// Adds demand granted by `request(_:)` or returned from `receive(_:)`.
    mutating func add(_ more: Subscribers.Demand) { demand += more }

    /// Uses up one value of demand if there is any, returning whether a value may be sent.
    mutating func consumeOne() -> Bool {
        guard demand > 0 else { return false }
        demand -= 1
        return true
    }

    mutating func reset() { demand = .none }
}
