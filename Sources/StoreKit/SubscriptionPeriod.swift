import Foundation

/// The length of a subscription period.
public typealias SubscriptionPeriod = Product.SubscriptionPeriod

extension Product {
    /// A length of time a subscription or an offer lasts: `value` times `unit`.
    public struct SubscriptionPeriod: Equatable, Hashable {
        /// The unit a period is counted in.
        public enum Unit: Equatable, Hashable {
            case day
            case week
            case month
            case year
        }

        public let unit: Product.SubscriptionPeriod.Unit
        public let value: Int

        /// A period of `value` units, for store providers.
        public init(unit: Product.SubscriptionPeriod.Unit, value: Int) {
            self.unit = unit
            self.value = value
        }

        /// Reads an ISO 8601 duration with one unit, such as `P1M`, `P3D`, `P1W` or `P1Y`.
        init(iso8601 string: String) throws {
            let text = string.uppercased()
            guard text.hasPrefix("P"), text.count >= 3, let last = text.last, let value = Int(text.dropFirst().dropLast()) else {
                throw StoreKitError.unknown
            }
            switch last {
            case "D": self.init(unit: .day, value: value)
            case "W": self.init(unit: .week, value: value)
            case "M": self.init(unit: .month, value: value)
            case "Y": self.init(unit: .year, value: value)
            default: throw StoreKitError.unknown
            }
        }

        /// The ISO 8601 duration, e.g. `P1M`.
        var iso8601: String {
            let letter: String
            switch unit {
            case .day: letter = "D"
            case .week: letter = "W"
            case .month: letter = "M"
            case .year: letter = "Y"
            }
            return "P\(value)\(letter)"
        }
    }
}

extension Product.SubscriptionPeriod: CustomDebugStringConvertible {
    public var debugDescription: String { "\(value) \(unit.debugDescription)\(value == 1 ? "" : "s")" }
}

extension Product.SubscriptionPeriod.Unit: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .day: "day"
        case .week: "week"
        case .month: "month"
        case .year: "year"
        }
    }
}

extension DateComponents {
    /// Components that add up to `period`.
    public init(subscriptionPeriod period: Product.SubscriptionPeriod) {
        self.init()
        switch period.unit {
        case .day: day = period.value
        case .week: weekOfYear = period.value
        case .month: month = period.value
        case .year: year = period.value
        }
    }
}

extension Product.SubscriptionPeriod: Sendable {}
extension Product.SubscriptionPeriod.Unit: Sendable {}

extension Product.SubscriptionPeriod.Unit {
    var calendarComponent: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// How long one unit lasts in seconds, roughly (30-day months, 365-day years); for ordering only.
    fileprivate var approximateSeconds: Double {
        switch self {
        case .day: 86_400
        case .week: 604_800
        case .month: 2_592_000
        case .year: 31_536_000
        }
    }
}

extension Product.SubscriptionPeriod {
    /// The dates the period covers when it starts at `referenceDate`, in the Gregorian calendar.
    public func dateRange(referenceDate: Date = .now) -> Range<Date> {
        let calendar = Calendar(identifier: .gregorian)
        let end = calendar.date(byAdding: unit.calendarComponent, value: value, to: referenceDate)
            ?? referenceDate.addingTimeInterval(unit.approximateSeconds * Double(value))
        return referenceDate..<max(end, referenceDate)
    }

    /// The period starting at `referenceDate`, formatted as a date range.
    public func formatted<S>(_ format: S, referenceDate: Date = .now) -> S.FormatOutput where S: FormatStyle, S.FormatInput == Range<Date> {
        format.format(dateRange(referenceDate: referenceDate))
    }

    /// The period starting at `referenceDate`, formatted as a duration.
    public func formatted<S>(_ format: S, referenceDate: Date = .now) -> S.FormatOutput where S: FormatStyle, S.FormatInput == Duration {
        let range = dateRange(referenceDate: referenceDate)
        return format.format(.seconds(range.upperBound.timeIntervalSince(range.lowerBound)))
    }
}

extension Product.SubscriptionPeriod {
    public static var weekly: Product.SubscriptionPeriod { Self(unit: .week, value: 1) }
    public static var monthly: Product.SubscriptionPeriod { Self(unit: .month, value: 1) }
    public static var yearly: Product.SubscriptionPeriod { Self(unit: .year, value: 1) }
    public static var everyThreeDays: Product.SubscriptionPeriod { Self(unit: .day, value: 3) }
    public static var everyTwoWeeks: Product.SubscriptionPeriod { Self(unit: .week, value: 2) }
    public static var everyTwoMonths: Product.SubscriptionPeriod { Self(unit: .month, value: 2) }
    public static var everyThreeMonths: Product.SubscriptionPeriod { Self(unit: .month, value: 3) }
    public static var everySixMonths: Product.SubscriptionPeriod { Self(unit: .month, value: 6) }
}

extension Product.SubscriptionPeriod.Unit {
    /// Formats a unit as its name ("day", "week", "month", "year"). Names are in English whatever the locale.
    public struct FormatStyle: Foundation.FormatStyle {
        private var localeIdentifier: String

        init(locale: Locale = .autoupdatingCurrent) {
            localeIdentifier = locale.identifier
        }

        public func format(_ value: Product.SubscriptionPeriod.Unit) -> String { value.debugDescription }

        public func locale(_ locale: Locale) -> Product.SubscriptionPeriod.Unit.FormatStyle {
            var copy = self
            copy.localeIdentifier = locale.identifier
            return copy
        }

        private enum CodingKeys: String, CodingKey { case locale }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(localeIdentifier, forKey: .locale)
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            localeIdentifier = try container.decodeIfPresent(String.self, forKey: .locale) ?? Locale.autoupdatingCurrent.identifier
        }

        public typealias FormatInput = Product.SubscriptionPeriod.Unit
        public typealias FormatOutput = String
    }

    public func formatted<S>(_ format: S) -> S.FormatOutput where S: Foundation.FormatStyle, S.FormatInput == Product.SubscriptionPeriod.Unit {
        format.format(self)
    }
}

extension Product.SubscriptionPeriod.Unit: Comparable {
    public static func < (lhs: Product.SubscriptionPeriod.Unit, rhs: Product.SubscriptionPeriod.Unit) -> Bool {
        lhs.approximateSeconds < rhs.approximateSeconds
    }
}

extension Product.SubscriptionPeriod.Unit {
    /// The unit's name, in English.
    public var localizedDescription: String { debugDescription.capitalized }
}
