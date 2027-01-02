// The rest of Core Media's time functions: comparison operators, clamping, folding and mapping between ranges,
// dictionaries (the keys are iOS's, so dictionaries written on either platform read back on the other) and
// descriptions. Pure Swift.
import Foundation

extension CMTime {
    public static func != (time1: CMTime, time2: CMTime) -> Bool { CMTimeCompare(time1, time2) != 0 }
    public static func <= (time1: CMTime, time2: CMTime) -> Bool { CMTimeCompare(time1, time2) <= 0 }
    public static func > (time1: CMTime, time2: CMTime) -> Bool { CMTimeCompare(time1, time2) > 0 }
    public static func >= (time1: CMTime, time2: CMTime) -> Bool { CMTimeCompare(time1, time2) >= 0 }
}

extension CMTimeRange {
    public static func == (range1: CMTimeRange, range2: CMTimeRange) -> Bool {
        range1.start == range2.start && range1.duration == range2.duration
    }

    public static func != (range1: CMTimeRange, range2: CMTimeRange) -> Bool { !(range1 == range2) }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(start)
        hasher.combine(duration)
    }
}

public func CMTIME_IS_POSITIVEINFINITY(_ time: CMTime) -> Bool { time.isPositiveInfinity }
public func CMTIME_IS_NEGATIVEINFINITY(_ time: CMTime) -> Bool { time.isNegativeInfinity }

public func CMTIMERANGE_IS_VALID(_ range: CMTimeRange) -> Bool { range.isValid }
public func CMTIMERANGE_IS_INVALID(_ range: CMTimeRange) -> Bool { !range.isValid }
public func CMTIMERANGE_IS_INDEFINITE(_ range: CMTimeRange) -> Bool { range.isIndefinite }
public func CMTIMERANGE_IS_EMPTY(_ range: CMTimeRange) -> Bool { range.isEmpty }

/// The time, moved to the range's start when it's before it and to its end when it's after it.
public func CMTimeClampToRange(_ time: CMTime, range: CMTimeRange) -> CMTime {
    guard time.isValid, range.isValid else { return .invalid }
    if CMTimeCompare(time, range.start) < 0 { return range.start }
    let end = range.end
    if CMTimeCompare(time, end) > 0 { return end }
    return time
}

/// The time wrapped into the range, as if the range repeated forever in both directions.
public func CMTimeFoldIntoRange(_ time: CMTime, foldRange: CMTimeRange) -> CMTime {
    guard time.isValid, foldRange.isValid else { return .invalid }
    if foldRange.containsTime(time) { return time }
    guard time.isNumeric, foldRange.start.isNumeric, foldRange.duration.isNumeric, foldRange.duration.value > 0 else {
        return CMTimeClampToRange(time, range: foldRange)
    }
    let offset = time - foldRange.start
    let scale = CMTime.commonTimescale(offset.timescale, foldRange.duration.timescale)
    let o = offset.convertScale(scale, method: .default), d = foldRange.duration.convertScale(scale, method: .default)
    guard o.isNumeric, d.isNumeric, d.value > 0 else { return CMTimeClampToRange(time, range: foldRange) }
    var r = o.value % d.value
    if r < 0 { r += d.value }
    return foldRange.start + CMTime(value: r, timescale: scale)
}

/// `t`'s place in `fromRange`, as the same proportion of `toRange`.
public func CMTimeMapTimeFromRangeToRange(_ t: CMTime, fromRange: CMTimeRange, toRange: CMTimeRange) -> CMTime {
    guard t.isValid, fromRange.isValid, toRange.isValid else { return .invalid }
    let offset = t - fromRange.start
    return toRange.start + CMTimeMapDurationFromRangeToRange(offset, fromRange: fromRange, toRange: toRange)
}

/// The duration scaled by how much longer `toRange` is than `fromRange`.
public func CMTimeMapDurationFromRangeToRange(_ dur: CMTime, fromRange: CMTimeRange, toRange: CMTimeRange) -> CMTime {
    guard dur.isValid, fromRange.isValid, toRange.isValid else { return .invalid }
    if fromRange.duration == toRange.duration { return dur }
    guard dur.isNumeric, fromRange.duration.isNumeric, toRange.duration.isNumeric else {
        return CMTimeMultiplyByFloat64(dur, multiplier: toRange.duration.seconds / fromRange.duration.seconds)
    }
    guard fromRange.duration.value != 0 else { return .invalid }
    // dur × to / from in floating point, rounded to a timescale shared by the duration and the target range.
    let scale = CMTime.commonTimescale(dur.timescale, toRange.duration.timescale)
    let seconds = dur.seconds * (toRange.duration.seconds / fromRange.duration.seconds)
    var result = CMTime(seconds: seconds, preferredTimescale: scale)
    result.epoch = dur.epoch
    return result
}

// MARK: Dictionaries

private func _int64(_ value: Any?) -> Int64? {
    switch value {
    case let n as NSNumber: return n.int64Value
    case let n as Int64: return n
    case let n as Int: return Int64(n)
    case let n as Int32: return Int64(n)
    case let n as UInt32: return Int64(n)
    case let n as Double: return Int64(n)
    default: return nil
    }
}

/// The time's four fields as numbers under `kCMTimeValueKey`, `kCMTimeScaleKey`, `kCMTimeEpochKey` and
/// `kCMTimeFlagsKey`.
public func CMTimeCopyAsDictionary(_ time: CMTime, allocator: CFAllocator?) -> CFDictionary? {
    [
        kCMTimeValueKey: NSNumber(value: time.value),
        kCMTimeScaleKey: NSNumber(value: time.timescale),
        kCMTimeEpochKey: NSNumber(value: time.epoch),
        kCMTimeFlagsKey: NSNumber(value: time.flags.rawValue),
    ]
}

/// The time a dictionary from `CMTimeCopyAsDictionary` describes, or invalid when it isn't one.
public func CMTimeMakeFromDictionary(_ dictionaryRepresentation: CFDictionary?) -> CMTime {
    let d = _stringKeyed(dictionaryRepresentation)
    guard let value = _int64(d[kCMTimeValueKey]), let scale = _int64(d[kCMTimeScaleKey]),
          let flags = _int64(d[kCMTimeFlagsKey]) else { return .invalid }
    return CMTime(value: value, timescale: Int32(truncatingIfNeeded: scale),
                  flags: CMTimeFlags(rawValue: UInt32(truncatingIfNeeded: flags)), epoch: _int64(d[kCMTimeEpochKey]) ?? 0)
}

public func CMTimeRangeCopyAsDictionary(_ range: CMTimeRange, allocator: CFAllocator?) -> CFDictionary? {
    [
        kCMTimeRangeStartKey: CMTimeCopyAsDictionary(range.start, allocator: allocator) as Any,
        kCMTimeRangeDurationKey: CMTimeCopyAsDictionary(range.duration, allocator: allocator) as Any,
    ]
}

public func CMTimeRangeMakeFromDictionary(_ dictionaryRepresentation: CFDictionary) -> CMTimeRange {
    let d = _stringKeyed(dictionaryRepresentation)
    return CMTimeRange(start: CMTimeMakeFromDictionary(d[kCMTimeRangeStartKey] as? CFDictionary),
                       duration: CMTimeMakeFromDictionary(d[kCMTimeRangeDurationKey] as? CFDictionary))
}

public func CMTimeMappingCopyAsDictionary(_ mapping: CMTimeMapping, allocator: CFAllocator?) -> CFDictionary? {
    [
        kCMTimeMappingSourceKey: CMTimeRangeCopyAsDictionary(mapping.source, allocator: allocator) as Any,
        kCMTimeMappingTargetKey: CMTimeRangeCopyAsDictionary(mapping.target, allocator: allocator) as Any,
    ]
}

public func CMTimeMappingMakeFromDictionary(_ dictionaryRepresentation: CFDictionary) -> CMTimeMapping {
    let d = _stringKeyed(dictionaryRepresentation)
    func range(_ key: String) -> CMTimeRange {
        (d[key] as? CFDictionary).map(CMTimeRangeMakeFromDictionary) ?? .invalid
    }
    return CMTimeMapping(source: range(kCMTimeMappingSourceKey), target: range(kCMTimeMappingTargetKey))
}

// MARK: Mappings

/// A mapping that plays `source` in `target`.
public func CMTimeMappingMake(source: CMTimeRange, target: CMTimeRange) -> CMTimeMapping {
    CMTimeMapping(source: source, target: target)
}

/// An empty edit: nothing plays in `target`.
public func CMTimeMappingMakeEmpty(target: CMTimeRange) -> CMTimeMapping {
    CMTimeMapping(source: .invalid, target: target)
}

// MARK: Descriptions

func _timeDescription(_ time: CMTime) -> String {
    if !time.isValid { return "{INVALID}" }
    if time.isIndefinite { return "{INDEFINITE}" }
    if time.isPositiveInfinity { return "{+INFINITY}" }
    if time.isNegativeInfinity { return "{-INFINITY}" }
    let seconds = String(format: "%.3f", time.seconds)
    let rounded = time.hasBeenRounded ? "~" : ""
    return time.epoch == 0 ? "{\(time.value)/\(time.timescale) = \(rounded)\(seconds)}"
        : "{\(time.value)/\(time.timescale) = \(rounded)\(seconds), epoch = \(time.epoch)}"
}

func _rangeDescription(_ range: CMTimeRange) -> String {
    "{\(_timeDescription(range.start)), \(_timeDescription(range.duration))}"
}

/// The time as text, such as `{3/2 = 1.500}`.
public func CMTimeCopyDescription(allocator: CFAllocator?, time: CMTime) -> CFString? { _timeDescription(time) }

public func CMTimeRangeCopyDescription(allocator: CFAllocator?, range: CMTimeRange) -> CFString? {
    _rangeDescription(range)
}

public func CMTimeMappingCopyDescription(allocator: CFAllocator?, mapping: CMTimeMapping) -> CFString? {
    "{source = \(_rangeDescription(mapping.source)), target = \(_rangeDescription(mapping.target))}"
}

/// Prints the time's description.
public func CMTimeShow(_ time: CMTime) { print(_timeDescription(time)) }

public func CMTimeRangeShow(_ range: CMTimeRange) { print(_rangeDescription(range)) }

public func CMTimeMappingShow(_ mapping: CMTimeMapping) {
    print(CMTimeMappingCopyDescription(allocator: nil, mapping: mapping) ?? "")
}
