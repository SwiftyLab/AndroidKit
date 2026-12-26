// Core Media's time values: rational times (a count of units of 1/timescale seconds) and ranges of them, which
// AVFoundation's playback API takes and gives back. Pure Swift, the same on every platform.
import Foundation

public typealias CMTimeValue = Int64
public typealias CMTimeScale = Int32
public typealias CMTimeEpoch = Int64

/// The largest timescale a time can have.
public let kCMTimeMaxTimescale: Int = 0x7fff_ffff

public struct CMTimeFlags: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let valid = CMTimeFlags(rawValue: 1 << 0)
    public static let hasBeenRounded = CMTimeFlags(rawValue: 1 << 1)
    public static let positiveInfinity = CMTimeFlags(rawValue: 1 << 2)
    public static let negativeInfinity = CMTimeFlags(rawValue: 1 << 3)
    public static let indefinite = CMTimeFlags(rawValue: 1 << 4)
    public static let impliedValueFlagsMask: CMTimeFlags = [.positiveInfinity, .negativeInfinity, .indefinite]
}

/// How a time is rounded when it moves to another timescale.
public enum CMTimeRoundingMethod: UInt32, Sendable {
    case roundHalfAwayFromZero = 1
    case roundTowardZero = 2
    case roundAwayFromZero = 3
    case quickTime = 4
    case roundTowardPositiveInfinity = 5
    case roundTowardNegativeInfinity = 6
    public static let `default` = CMTimeRoundingMethod.roundHalfAwayFromZero
}

/// A time as `value / timescale` seconds, or one of the non-numeric times: invalid, indefinite or an infinity.
public struct CMTime: Sendable, CustomStringConvertible {
    public var value: CMTimeValue
    public var timescale: CMTimeScale
    public var flags: CMTimeFlags
    public var epoch: CMTimeEpoch

    /// Invalid: all zero.
    public init() {
        value = 0
        timescale = 0
        flags = []
        epoch = 0
    }

    public init(value: CMTimeValue, timescale: CMTimeScale, flags: CMTimeFlags, epoch: CMTimeEpoch) {
        self.value = value
        self.timescale = timescale
        self.flags = flags
        self.epoch = epoch
    }

    /// A valid time; a timescale of zero or less makes it invalid.
    public init(value: CMTimeValue, timescale: CMTimeScale) {
        self.init(value: value, timescale: timescale, flags: timescale > 0 ? .valid : [], epoch: 0)
    }

    /// The seconds in units of `1/preferredTimescale`, rounded to the nearest; NaN is invalid and an infinite
    /// number of seconds is the infinite time of its sign.
    public init(seconds: Double, preferredTimescale: CMTimeScale) {
        if seconds.isNaN || preferredTimescale <= 0 {
            self.init()
        } else if seconds.isInfinite {
            self = seconds > 0 ? .positiveInfinity : .negativeInfinity
        } else {
            let scaled = (seconds * Double(preferredTimescale)).rounded(.toNearestOrAwayFromZero)
            if scaled >= Double(Int64.max) || scaled <= Double(Int64.min) {
                self = scaled > 0 ? .positiveInfinity : .negativeInfinity
            } else {
                let rounded = scaled != seconds * Double(preferredTimescale)
                self.init(value: Int64(scaled), timescale: preferredTimescale, flags: rounded ? [.valid, .hasBeenRounded] : .valid, epoch: 0)
            }
        }
    }

    public static let zero = CMTime(value: 0, timescale: 1)
    public static let invalid = CMTime()
    public static let indefinite = CMTime(value: 0, timescale: 0, flags: [.valid, .indefinite], epoch: 0)
    public static let positiveInfinity = CMTime(value: 0, timescale: 0, flags: [.valid, .positiveInfinity], epoch: 0)
    public static let negativeInfinity = CMTime(value: 0, timescale: 0, flags: [.valid, .negativeInfinity], epoch: 0)

    public var isValid: Bool { flags.contains(.valid) }
    public var isIndefinite: Bool { isValid && flags.contains(.indefinite) }
    public var isPositiveInfinity: Bool { isValid && flags.contains(.positiveInfinity) }
    public var isNegativeInfinity: Bool { isValid && flags.contains(.negativeInfinity) }
    /// Valid and an ordinary number of seconds.
    public var isNumeric: Bool { isValid && flags.isDisjoint(with: .impliedValueFlagsMask) }
    public var hasBeenRounded: Bool { isNumeric && flags.contains(.hasBeenRounded) }

    /// The time in seconds: NaN when invalid or indefinite, an infinity for the infinite times.
    public var seconds: Double {
        if isPositiveInfinity { return .infinity }
        if isNegativeInfinity { return -.infinity }
        guard isNumeric, timescale > 0 else { return .nan }
        return Double(value) / Double(timescale)
    }

    /// The same time in units of `1/newTimescale`, rounded as `method` says.
    public func convertScale(_ newTimescale: Int32, method: CMTimeRoundingMethod) -> CMTime {
        guard isNumeric, newTimescale > 0 else { return isNumeric ? .invalid : self }
        if newTimescale == timescale { return self }
        let (q, r) = Self.scale(value, from: timescale, to: newTimescale)
        guard let q else { return value > 0 ? .positiveInfinity : .negativeInfinity }
        var result = CMTime(value: Self.round(q, remainder: r, divisor: Int64(timescale), method: method), timescale: newTimescale,
                            flags: flags, epoch: epoch)
        if r != 0 { result.flags.insert(.hasBeenRounded) }
        return result
    }

    public var description: String {
        if !isValid { return "CMTime(invalid)" }
        if isIndefinite { return "CMTime(indefinite)" }
        if isPositiveInfinity { return "CMTime(+infinity)" }
        if isNegativeInfinity { return "CMTime(-infinity)" }
        return "CMTime(\(value)/\(timescale) = \(seconds)s)"
    }

    // MARK: Arithmetic helpers

    /// `value * to / from` as a quotient and remainder, nil when the quotient overflows.
    static func scale(_ value: Int64, from: Int32, to: Int32) -> (Int64?, Int64) {
        // The quotient must fit in 64 bits for the division not to trap.
        guard abs(Double(value) * Double(to) / Double(from)) < 9.2e18 else { return (nil, 0) }
        let (q, r) = Int64(from).dividingFullWidth(value.multipliedFullWidth(by: Int64(to)))
        return (q, r)
    }

    static func round(_ quotient: Int64, remainder: Int64, divisor: Int64, method: CMTimeRoundingMethod) -> Int64 {
        guard remainder != 0 else { return quotient }
        let negative = remainder < 0
        let awayStep: Int64 = negative ? -1 : 1
        switch method {
        case .roundTowardZero: return quotient
        case .roundAwayFromZero: return quotient + awayStep
        case .roundTowardPositiveInfinity: return negative ? quotient : quotient + 1
        case .roundTowardNegativeInfinity: return negative ? quotient - 1 : quotient
        case .roundHalfAwayFromZero, .quickTime:
            return remainder.magnitude * 2 >= divisor.magnitude ? quotient + awayStep : quotient
        }
    }

    /// A timescale both times convert to exactly, when one fits: their least common multiple.
    static func commonTimescale(_ a: Int32, _ b: Int32) -> Int32 {
        if a == b { return a }
        var x = Int64(a), y = Int64(b)
        while y != 0 { (x, y) = (y, x % y) }
        let lcm = Int64(a) / x * Int64(b)
        return lcm <= Int64(kCMTimeMaxTimescale) ? Int32(lcm) : max(a, b)
    }
}

extension CMTime: Hashable {
    /// Equal when they're the same time, whatever their timescales; all invalid times are equal.
    public static func == (a: CMTime, b: CMTime) -> Bool { CMTimeCompare(a, b) == 0 }

    public func hash(into hasher: inout Hasher) {
        if !isNumeric {
            hasher.combine(flags.intersection([.valid, .indefinite, .positiveInfinity, .negativeInfinity]).rawValue)
        } else if value == 0 {
            hasher.combine(0)
        } else {
            // In lowest terms, so equal times hash alike.
            var x = value.magnitude, y = UInt64(timescale)
            while y != 0 { (x, y) = (y, x % y) }
            hasher.combine(value / Int64(x))
            hasher.combine(Int64(timescale) / Int64(x))
        }
    }
}

extension CMTime: Comparable {
    public static func < (a: CMTime, b: CMTime) -> Bool { CMTimeCompare(a, b) < 0 }
}

extension CMTime {
    public static func + (a: CMTime, b: CMTime) -> CMTime { CMTimeAdd(a, b) }
    public static func - (a: CMTime, b: CMTime) -> CMTime { CMTimeSubtract(a, b) }
    public static prefix func - (a: CMTime) -> CMTime { CMTimeSubtract(.zero, a) }
    public static func += (a: inout CMTime, b: CMTime) { a = a + b }
    public static func -= (a: inout CMTime, b: CMTime) { a = a - b }
    public static func * (time: CMTime, multiplier: Int32) -> CMTime { CMTimeMultiply(time, multiplier: multiplier) }
    public static func * (multiplier: Int32, time: CMTime) -> CMTime { CMTimeMultiply(time, multiplier: multiplier) }
    public static func * (time: CMTime, multiplier: Double) -> CMTime { CMTimeMultiplyByFloat64(time, multiplier: multiplier) }
    public static func * (multiplier: Double, time: CMTime) -> CMTime { CMTimeMultiplyByFloat64(time, multiplier: multiplier) }
    public static func *= (time: inout CMTime, multiplier: Int32) { time = time * multiplier }
    public static func *= (time: inout CMTime, multiplier: Double) { time = time * multiplier }
}

// MARK: - Functions

public func CMTimeMake(value: Int64, timescale: Int32) -> CMTime { CMTime(value: value, timescale: timescale) }

public func CMTimeMakeWithSeconds(_ seconds: Double, preferredTimescale: Int32) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: preferredTimescale)
}

public func CMTimeMakeWithEpoch(value: Int64, timescale: Int32, epoch: Int64) -> CMTime {
    CMTime(value: value, timescale: timescale, flags: timescale > 0 ? .valid : [], epoch: epoch)
}

public func CMTimeGetSeconds(_ time: CMTime) -> Double { time.seconds }

public func CMTimeConvertScale(_ time: CMTime, timescale newTimescale: Int32, method: CMTimeRoundingMethod) -> CMTime {
    time.convertScale(newTimescale, method: method)
}

/// -1, 0 or 1. Invalid times are equal to each other and less than any other; negative infinity is less than
/// every number, positive infinity more, and indefinite more still. Then epochs, then values.
public func CMTimeCompare(_ a: CMTime, _ b: CMTime) -> Int32 {
    func rank(_ t: CMTime) -> Int {
        if !t.isValid { return 0 }
        if t.isNegativeInfinity { return 1 }
        if t.isNumeric { return 2 }
        if t.isPositiveInfinity { return 3 }
        return 4
    }
    let ra = rank(a), rb = rank(b)
    if ra != rb { return ra < rb ? -1 : 1 }
    guard ra == 2 else { return 0 }
    if a.epoch != b.epoch { return a.epoch < b.epoch ? -1 : 1 }
    if a.timescale == b.timescale { return a.value == b.value ? 0 : (a.value < b.value ? -1 : 1) }
    // Cross-multiplied in 128 bits, so nothing overflows.
    let left = a.value.multipliedFullWidth(by: Int64(b.timescale))
    let right = b.value.multipliedFullWidth(by: Int64(a.timescale))
    if left.high != right.high { return left.high < right.high ? -1 : 1 }
    if left.low != right.low { return left.low < right.low ? -1 : 1 }
    return 0
}

/// Non-numeric operands as Core Media treats them: invalid wins, then indefinite; infinities of opposite signs
/// make an invalid sum.
private func nonNumericSum(_ a: CMTime, _ b: CMTime, subtracting: Bool) -> CMTime? {
    if !a.isValid || !b.isValid { return .invalid }
    if a.isIndefinite || b.isIndefinite { return .indefinite }
    let bPositive = subtracting ? b.isNegativeInfinity : b.isPositiveInfinity
    let bNegative = subtracting ? b.isPositiveInfinity : b.isNegativeInfinity
    if (a.isPositiveInfinity && bNegative) || (a.isNegativeInfinity && bPositive) { return .invalid }
    if a.isPositiveInfinity || bPositive { return .positiveInfinity }
    if a.isNegativeInfinity || bNegative { return .negativeInfinity }
    return nil
}

private func combine(_ a: CMTime, _ b: CMTime, subtracting: Bool) -> CMTime {
    if let special = nonNumericSum(a, b, subtracting: subtracting) { return special }
    let scale = CMTime.commonTimescale(a.timescale, b.timescale)
    let x = a.convertScale(scale, method: .default), y = b.convertScale(scale, method: .default)
    guard x.isNumeric, y.isNumeric else { return combine(x, y, subtracting: subtracting) }
    let (sum, overflow) = subtracting ? x.value.subtractingReportingOverflow(y.value) : x.value.addingReportingOverflow(y.value)
    if overflow { return (subtracting ? x.value > y.value : x.value > 0) ? .positiveInfinity : .negativeInfinity }
    var flags: CMTimeFlags = .valid
    if x.flags.contains(.hasBeenRounded) || y.flags.contains(.hasBeenRounded) { flags.insert(.hasBeenRounded) }
    return CMTime(value: sum, timescale: scale, flags: flags, epoch: a.epoch)
}

public func CMTimeAdd(_ lhs: CMTime, _ rhs: CMTime) -> CMTime { combine(lhs, rhs, subtracting: false) }

public func CMTimeSubtract(_ lhs: CMTime, _ rhs: CMTime) -> CMTime { combine(lhs, rhs, subtracting: true) }

public func CMTimeMultiply(_ time: CMTime, multiplier: Int32) -> CMTime {
    guard time.isNumeric else {
        if multiplier < 0, time.isPositiveInfinity { return .negativeInfinity }
        if multiplier < 0, time.isNegativeInfinity { return .positiveInfinity }
        return time
    }
    let (product, overflow) = time.value.multipliedReportingOverflow(by: Int64(multiplier))
    if overflow { return (time.value > 0) == (multiplier > 0) ? .positiveInfinity : .negativeInfinity }
    return CMTime(value: product, timescale: time.timescale, flags: time.flags, epoch: time.epoch)
}

public func CMTimeMultiplyByFloat64(_ time: CMTime, multiplier: Double) -> CMTime {
    guard time.isNumeric else {
        if multiplier < 0, time.isPositiveInfinity { return .negativeInfinity }
        if multiplier < 0, time.isNegativeInfinity { return .positiveInfinity }
        return time
    }
    var result = CMTime(seconds: time.seconds * multiplier, preferredTimescale: time.timescale)
    result.epoch = time.epoch
    return result
}

public func CMTimeMultiplyByRatio(_ time: CMTime, multiplier: Int32, divisor: Int32) -> CMTime {
    guard divisor != 0 else { return .invalid }
    guard time.isNumeric else { return CMTimeMultiply(time, multiplier: (multiplier < 0) != (divisor < 0) ? -1 : 1) }
    guard abs(Double(time.value) * Double(multiplier) / Double(divisor)) < 9.2e18 else {
        return (Double(time.value) * Double(multiplier) / Double(divisor)) > 0 ? .positiveInfinity : .negativeInfinity
    }
    let (q, r) = Int64(divisor).dividingFullWidth(time.value.multipliedFullWidth(by: Int64(multiplier)))
    var result = CMTime(value: CMTime.round(q, remainder: r, divisor: Int64(divisor), method: .default), timescale: time.timescale,
                        flags: time.flags, epoch: time.epoch)
    if r != 0 { result.flags.insert(.hasBeenRounded) }
    return result
}

public func CMTimeMinimum(_ a: CMTime, _ b: CMTime) -> CMTime {
    if !a.isValid || !b.isValid { return .invalid }
    return CMTimeCompare(a, b) <= 0 ? a : b
}

public func CMTimeMaximum(_ a: CMTime, _ b: CMTime) -> CMTime {
    if !a.isValid || !b.isValid { return .invalid }
    return CMTimeCompare(a, b) >= 0 ? a : b
}

public func CMTimeAbsoluteValue(_ time: CMTime) -> CMTime {
    if time.isNegativeInfinity { return .positiveInfinity }
    guard time.isNumeric, time.value < 0 else { return time }
    return CMTimeMultiply(time, multiplier: -1)
}

public func CMTIME_IS_VALID(_ time: CMTime) -> Bool { time.isValid }
public func CMTIME_IS_INVALID(_ time: CMTime) -> Bool { !time.isValid }
public func CMTIME_IS_NUMERIC(_ time: CMTime) -> Bool { time.isNumeric }
public func CMTIME_IS_INDEFINITE(_ time: CMTime) -> Bool { time.isIndefinite }
public func CMTIME_IS_POSITIVE_INFINITY(_ time: CMTime) -> Bool { time.isPositiveInfinity }
public func CMTIME_IS_NEGATIVE_INFINITY(_ time: CMTime) -> Bool { time.isNegativeInfinity }
public func CMTIME_HAS_BEEN_ROUNDED(_ time: CMTime) -> Bool { time.hasBeenRounded }

public let kCMTimeZero = CMTime.zero
public let kCMTimeInvalid = CMTime.invalid
public let kCMTimeIndefinite = CMTime.indefinite
public let kCMTimePositiveInfinity = CMTime.positiveInfinity
public let kCMTimeNegativeInfinity = CMTime.negativeInfinity

extension CMTime: Codable {
    private enum CodingKeys: String, CodingKey { case value, timescale, flags, epoch }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(value: try c.decode(Int64.self, forKey: .value), timescale: try c.decode(Int32.self, forKey: .timescale),
                  flags: CMTimeFlags(rawValue: try c.decode(UInt32.self, forKey: .flags)), epoch: try c.decode(Int64.self, forKey: .epoch))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(value, forKey: .value)
        try c.encode(timescale, forKey: .timescale)
        try c.encode(flags.rawValue, forKey: .flags)
        try c.encode(epoch, forKey: .epoch)
    }
}
