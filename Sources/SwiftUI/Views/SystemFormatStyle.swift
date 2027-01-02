// SwiftUI's own format styles for dates: timers, stopwatches, offsets and references, which `Text(_:format:)`
// shows. Each formats the date it's given (usually now) against the dates it was made with.
import Foundation

/// SwiftUI's date format styles: `.timer(countingDownIn:)`, `.timer(countingUpIn:)`, `.stopwatch(startingAt:)`,
/// `.offset(to:)` and `.reference(to:)`.
public enum SystemFormatStyle: Sendable {}

// MARK: Timers and stopwatches

/// `seconds` as `h:mm:ss`, or `m:ss` under an hour (or always, when `showsHours` is false: minutes go past 59), with
/// as many fraction digits as `precision` needs, while there are fields left of `maxFieldCount`.
func _clockText(_ seconds: Double, showsHours: Bool, maxFieldCount: Int, precision: Duration, roundsUp: Bool) -> String {
    let step = max(Double(precision.components.seconds) + Double(precision.components.attoseconds) / 1e18, 1e-6)
    let rounded = (roundsUp ? (max(0, seconds) / step - 1e-9).rounded(.up) : (max(0, seconds) / step + 1e-9).rounded(.down)) * step
    let digits = step >= 1 ? 0 : min(6, Int((-log10(step) - 1e-9).rounded(.up)))
    let whole = Int(rounded.rounded(.down))
    let fraction = rounded - Double(whole)
    let usesHours = showsHours && whole >= 3600
    let fields = usesHours ? 3 : 2
    func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
    var text: String
    if usesHours {
        text = "\(whole / 3600):\(two(whole % 3600 / 60)):\(two(whole % 60))"
    } else {
        text = "\(whole / 60):\(two(whole % 60))"
    }
    if digits > 0, fields + 1 <= maxFieldCount {
        let scaled = Int((fraction * pow(10, Double(digits)) + 1e-6).rounded(.down))
        var part = String(scaled)
        while part.count < digits { part = "0" + part }
        text += "." + part
    }
    return text
}

/// The next date after (or before) `date` at which a value that changes every `step` seconds from `origin` changes.
func _nextStep(after date: Date, origin: Date, step: Double, forward: Bool) -> Date {
    let elapsed = date.timeIntervalSince(origin)
    let steps = forward ? (elapsed / step + 1e-9).rounded(.down) + 1 : (elapsed / step - 1e-9).rounded(.up) - 1
    return origin.addingTimeInterval(steps * step)
}

extension SystemFormatStyle {
    /// The time left in an interval, or the time since it began, as a clock: `4:59`, `1:04:59`.
    public struct Timer: FormatStyle, DiscreteFormatStyle, Sendable, Codable, Hashable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        var interval: Range<Date>
        var countsDown: Bool
        var showsHours: Bool
        var maxFieldCount: Int
        var maxPrecision: Duration
        var formatLocale: Locale = .autoupdatingCurrent

        /// The time left until the interval's end, which stops at zero.
        public init(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            self.interval = interval
            countsDown = true
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        /// The time since the interval's start, which stops at its end.
        public init(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            self.interval = interval
            countsDown = false
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        var step: Double { max(Double(maxPrecision.components.seconds) + Double(maxPrecision.components.attoseconds) / 1e18, 1e-6) }

        public func format(_ input: Date) -> AttributedString {
            let now = min(max(input, interval.lowerBound), interval.upperBound)
            let seconds = countsDown ? interval.upperBound.timeIntervalSince(now) : now.timeIntervalSince(interval.lowerBound)
            return AttributedString(_clockText(seconds, showsHours: showsHours, maxFieldCount: maxFieldCount, precision: maxPrecision, roundsUp: countsDown))
        }

        public func locale(_ locale: Locale) -> SystemFormatStyle.Timer {
            var copy = self
            copy.formatLocale = locale
            return copy
        }

        public func discreteInput(after input: Date) -> Date? {
            if input >= interval.upperBound { return nil }
            if input < interval.lowerBound { return interval.lowerBound }
            let origin = countsDown ? interval.upperBound : interval.lowerBound
            return min(_nextStep(after: input, origin: origin, step: step, forward: true), interval.upperBound)
        }

        public func discreteInput(before input: Date) -> Date? {
            if input <= interval.lowerBound { return nil }
            if input > interval.upperBound { return interval.upperBound }
            let origin = countsDown ? interval.upperBound : interval.lowerBound
            return max(_nextStep(after: input, origin: origin, step: step, forward: false), interval.lowerBound)
        }
    }

    /// The time since a start date, as a stopwatch shows it: `0:05.32`.
    public struct Stopwatch: FormatStyle, DiscreteFormatStyle, Sendable, Codable, Hashable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        var startDate: Date
        var showsHours: Bool
        var maxFieldCount: Int
        var maxPrecision: Duration
        var formatLocale: Locale = .autoupdatingCurrent

        public init(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4, maxPrecision: Duration = .milliseconds(10)) {
            self.startDate = startDate
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        var step: Double { max(Double(maxPrecision.components.seconds) + Double(maxPrecision.components.attoseconds) / 1e18, 1e-6) }

        public func format(_ input: Date) -> AttributedString {
            AttributedString(_clockText(input.timeIntervalSince(startDate), showsHours: showsHours, maxFieldCount: maxFieldCount,
                                        precision: maxPrecision, roundsUp: false))
        }

        public func locale(_ locale: Locale) -> SystemFormatStyle.Stopwatch {
            var copy = self
            copy.formatLocale = locale
            return copy
        }

        public func discreteInput(after input: Date) -> Date? {
            input < startDate ? startDate : _nextStep(after: input, origin: startDate, step: step, forward: true)
        }

        public func discreteInput(before input: Date) -> Date? {
            input <= startDate ? nil : max(_nextStep(after: input, origin: startDate, step: step, forward: false), startDate)
        }
    }
}

// MARK: Offsets and references

/// The length in seconds of the smallest of `fields` (seconds when there's none).
private func _smallestStep(_ fields: [Calendar.Component]) -> Double {
    let lengths: [(Calendar.Component, Double)] = [(.second, 1), (.minute, 60), (.hour, 3_600), (.day, 86_400), (.weekOfMonth, 604_800)]
    return lengths.first { fields.contains($0.0) }?.1 ?? 86_400
}

extension SystemFormatStyle {
    /// How far the date is from an anchor date, in fields with a sign: `+2 hours, 5 minutes`.
    ///
    /// Differs from iOS: months and years are written as weeks and days, as Android's Foundation can't name them in
    /// a length of time.
    public struct DateOffset: FormatStyle, DiscreteFormatStyle, Sendable, Codable, Hashable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        var anchor: Date
        var allowedFields: Set<Date.ComponentsFormatStyle.Field>
        var maxFieldCount: Int
        var sign: NumberFormatStyleConfiguration.SignDisplayStrategy
        var formatLocale: Locale = .autoupdatingCurrent
        var formatCalendar: Calendar = .autoupdatingCurrent

        public init(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .week, .day, .hour, .minute, .second],
                    maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) {
            self.anchor = anchor
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.sign = sign
        }

        public func format(_ referenceDate: Date) -> AttributedString {
            let seconds = referenceDate.timeIntervalSince(anchor)
            var units: Set<Duration.UnitsFormatStyle.Unit> = []
            let map: [(Date.ComponentsFormatStyle.Field, Duration.UnitsFormatStyle.Unit)] = [
                (.week, .weeks), (.day, .days), (.hour, .hours), (.minute, .minutes), (.second, .seconds),
            ]
            for (field, unit) in map where allowedFields.contains(field) { units.insert(unit) }
            // Android's Foundation can't name months and years in a duration: they're written as weeks and days.
            if allowedFields.contains(.year) || allowedFields.contains(.month) { units.formUnion([.weeks, .days]) }
            if units.isEmpty { units = [.seconds] }
            let magnitude = Duration.seconds(abs(seconds).rounded(.down))
            let text = magnitude.formatted(Duration.UnitsFormatStyle(allowedUnits: units, width: .wide, maximumUnitCount: max(maxFieldCount, 1))
                .locale(formatLocale))
            let isZero = abs(seconds) < 1
            let prefix: String
            if sign == .never {
                prefix = ""
            } else if seconds < 0 && !isZero {
                prefix = "-"
            } else if sign == .always() && !isZero || sign == .always(includingZero: true) {
                prefix = "+"
            } else {
                prefix = ""
            }
            return AttributedString(prefix + text)
        }

        public func locale(_ locale: Locale) -> SystemFormatStyle.DateOffset {
            var copy = self
            copy.formatLocale = locale
            return copy
        }

        public func calendar(_ calendar: Calendar) -> SystemFormatStyle.DateOffset {
            var copy = self
            copy.formatCalendar = calendar
            return copy
        }

        private var step: Double {
            let map: [(Date.ComponentsFormatStyle.Field, Calendar.Component)] = [(.second, .second), (.minute, .minute), (.hour, .hour), (.day, .day), (.week, .weekOfMonth)]
            return _smallestStep(map.filter { allowedFields.contains($0.0) }.map(\.1))
        }

        public func discreteInput(after referenceDate: Date) -> Date? {
            _nextStep(after: referenceDate, origin: anchor, step: min(step, 86_400), forward: true)
        }

        public func discreteInput(before referenceDate: Date) -> Date? {
            _nextStep(after: referenceDate, origin: anchor, step: min(step, 86_400), forward: false)
        }

        public func input(after referenceDate: Date) -> Date? {
            Date(timeIntervalSinceReferenceDate: referenceDate.timeIntervalSinceReferenceDate.nextUp)
        }

        public func input(before referenceDate: Date) -> Date? {
            Date(timeIntervalSinceReferenceDate: referenceDate.timeIntervalSinceReferenceDate.nextDown)
        }
    }

    /// The date relative to a reference date, in words: `in 2 hours`, `5 minutes ago`.
    ///
    /// Differs from iOS: it names one field, the largest that isn't zero (`maxFieldCount` is treated as 1), and
    /// `thresholdField` isn't used.
    public struct DateReference: FormatStyle, DiscreteFormatStyle, Sendable, Codable, Hashable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        var date: Date
        var allowedFields: Set<Date.RelativeFormatStyle.Field>
        var maxFieldCount: Int
        var thresholdField: Date.RelativeFormatStyle.Field
        var formatLocale: Locale = .autoupdatingCurrent
        var formatCalendar: Calendar = .autoupdatingCurrent

        public init(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
                    maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day) {
            self.date = date
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.thresholdField = thresholdField
        }

        public func format(_ referenceDate: Date) -> AttributedString {
            let style = Date.RelativeFormatStyle(allowedFields: allowedFields.isEmpty ? [.second] : allowedFields, presentation: .numeric,
                                                 unitsStyle: .wide, locale: formatLocale, calendar: formatCalendar)
            // The style formats against now: move the date by as much as the reference date is away from now.
            let now = Date()
            return AttributedString(style.format(now.addingTimeInterval(date.timeIntervalSince(referenceDate))))
        }

        public func locale(_ locale: Locale) -> SystemFormatStyle.DateReference {
            var copy = self
            copy.formatLocale = locale
            return copy
        }

        public func calendar(_ calendar: Calendar) -> SystemFormatStyle.DateReference {
            var copy = self
            copy.formatCalendar = calendar
            return copy
        }

        private var step: Double {
            let map: [(Date.RelativeFormatStyle.Field, Calendar.Component)] = [(.second, .second), (.minute, .minute), (.hour, .hour), (.day, .day), (.week, .weekOfMonth)]
            return _smallestStep(map.filter { allowedFields.contains($0.0) }.map(\.1))
        }

        public func discreteInput(after referenceDate: Date) -> Date? {
            _nextStep(after: referenceDate, origin: date, step: min(step, 86_400), forward: true)
        }

        public func discreteInput(before referenceDate: Date) -> Date? {
            _nextStep(after: referenceDate, origin: date, step: min(step, 86_400), forward: false)
        }

        public func input(after referenceDate: Date) -> Date? {
            Date(timeIntervalSinceReferenceDate: referenceDate.timeIntervalSinceReferenceDate.nextUp)
        }

        public func input(before referenceDate: Date) -> Date? {
            Date(timeIntervalSinceReferenceDate: referenceDate.timeIntervalSinceReferenceDate.nextDown)
        }
    }
}

extension FormatStyle where Self == SystemFormatStyle.Timer {
    /// The time left until the interval's end, as a clock.
    public static func timer(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                             maxPrecision: Duration = .seconds(1)) -> SystemFormatStyle.Timer {
        SystemFormatStyle.Timer(countingDownIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }

    /// The time since the interval's start, as a clock.
    public static func timer(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                             maxPrecision: Duration = .seconds(1)) -> SystemFormatStyle.Timer {
        SystemFormatStyle.Timer(countingUpIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}

extension FormatStyle where Self == SystemFormatStyle.Stopwatch {
    /// The time since `startDate`, as a stopwatch.
    public static func stopwatch(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4,
                                 maxPrecision: Duration = .milliseconds(10)) -> SystemFormatStyle.Stopwatch {
        SystemFormatStyle.Stopwatch(startingAt: startDate, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}

extension FormatStyle where Self == SystemFormatStyle.DateOffset {
    /// How far the date is from `anchor`.
    public static func offset(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second],
                              maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) -> SystemFormatStyle.DateOffset {
        SystemFormatStyle.DateOffset(to: anchor, allowedFields: allowedFields, maxFieldCount: maxFieldCount, sign: sign)
    }
}

extension FormatStyle where Self == SystemFormatStyle.DateReference {
    /// The date relative to `date`, in words.
    public static func reference(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
                                 maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day) -> SystemFormatStyle.DateReference {
        SystemFormatStyle.DateReference(to: date, allowedFields: allowedFields, maxFieldCount: maxFieldCount, thresholdField: thresholdField)
    }
}

extension Text {
    /// The time left in (or gone of) `timerInterval` when the text is made, as a clock: `4:59`.
    ///
    /// Differs from iOS: the text doesn't count by itself; it shows the time when the view is updated.
    public init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
        let now = min(max(pauseTime ?? Date(), timerInterval.lowerBound), timerInterval.upperBound)
        let seconds = countsDown ? timerInterval.upperBound.timeIntervalSince(now) : now.timeIntervalSince(timerInterval.lowerBound)
        self.init(verbatim: _timerText(seconds, showsHours: showsHours))
    }
}

extension Text {
    /// Shows a value formatted by a format style that makes attributed text, such as SwiftUI's timers.
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
        self.init(format.format(input))
    }

    /// Shows the dates of an interval in a range style.
    public init(_ interval: DateInterval) {
        self.init(interval.start...interval.end)
    }
}

/// A date range as SwiftUI shows it: under a day, the two times joined by an en dash, with a shared AM or PM
/// written once at the end ("9:30–11:15 AM"); from a day on, the two days without times ("Mar 5 – Mar 7").
func _formattedDateInterval(_ dates: ClosedRange<Date>, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    guard dates.upperBound.timeIntervalSince(dates.lowerBound) < 86_400 else {
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: dates.lowerBound) + " \u{2013} " + formatter.string(from: dates.upperBound)
    }
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    var start = formatter.string(from: dates.lowerBound)
    let end = formatter.string(from: dates.upperBound)
    for symbol in [formatter.amSymbol, formatter.pmSymbol].compactMap({ $0 }) where !symbol.isEmpty
        && start.hasSuffix(symbol) && end.hasSuffix(symbol) {
        start = String(start.dropLast(symbol.count)).trimmingCharacters(in: CharacterSet.whitespaces.union(["\u{202F}"]))
    }
    return start + "\u{2013}" + end
}

extension LocalizedStringKey.StringInterpolation {
    /// A value formatted by a format style that makes attributed text, as its characters.
    public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
        appendInterpolation(String(format.format(input).characters))
    }

    /// The dates between two, in a range style.
    public mutating func appendInterpolation(_ dates: ClosedRange<Date>) {
        appendInterpolation(_formattedDateInterval(dates))
    }

    /// The dates of an interval, in a range style.
    public mutating func appendInterpolation(_ interval: DateInterval) {
        appendInterpolation(interval.start...interval.end)
    }
}
