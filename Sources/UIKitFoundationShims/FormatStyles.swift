import Foundation

// The format styles for measurements and people's names, which iOS's Foundation has and Android's lacks:
// `Measurement.formatted(_:)` with `.measurement(width:usage:numberFormatStyle:)`, and
// `PersonNameComponents.formatted(_:)` with `.name(style:)`. Numbers are formatted by Foundation's own
// `FloatingPointFormatStyle`, in the style's locale. Unit names are English for the common units; other units, and
// every unit in other languages, show their symbols.

// MARK: - Measurements

/// The usages, kept outside the generic types so every unit type shares them.
enum _MeasurementUsageKind: String, Codable, Hashable, Sendable {
    case general, asProvided, road, weather, person
}

/// The unit widths, kept outside the generic types so every unit type shares them.
enum _MeasurementUnitWidth: Int, Codable, Hashable, Sendable {
    case wide, abbreviated, narrow
}

/// What a measurement is for, which picks the unit it's shown in for a locale.
public struct MeasurementFormatUnitUsage<UnitType: Dimension>: Codable, Hashable, Sendable {
    let kind: _MeasurementUsageKind

    /// The locale's usual unit of the same size: kilometers become miles in the US, and miles kilometers elsewhere.
    public static var general: Self { Self(kind: .general) }
    /// The measurement's own unit.
    public static var asProvided: Self { Self(kind: .asProvided) }
}

extension MeasurementFormatUnitUsage where UnitType == UnitLength {
    /// Road distances: miles (and feet, or yards in the UK, for short distances) in the US and UK, and kilometers
    /// (and meters) elsewhere, rounded as road signs are.
    public static var road: Self { Self(kind: .road) }
}

extension MeasurementFormatUnitUsage where UnitType == UnitTemperature {
    /// The weather: Fahrenheit in the US, Celsius elsewhere.
    public static var weather: Self { Self(kind: .weather) }
    /// Body temperature: Fahrenheit in the US, Celsius elsewhere.
    public static var person: Self { Self(kind: .person) }
}

extension Measurement where UnitType: Dimension {
    /// Formats a measurement in a locale's units, with the unit's name or symbol.
    public struct FormatStyle: Foundation.FormatStyle, Sendable {
        /// How the unit is written.
        public struct UnitWidth: Codable, Hashable, Sendable {
            let width: _MeasurementUnitWidth

            /// The unit's name: "5 kilometers".
            public static var wide: Self { Self(width: .wide) }
            /// The unit's symbol: "5 km".
            public static var abbreviated: Self { Self(width: .abbreviated) }
            /// The symbol without a space: "5km".
            public static var narrow: Self { Self(width: .narrow) }
        }

        public var width: UnitWidth
        public var locale: Locale
        public var usage: MeasurementFormatUnitUsage<UnitType>?
        /// How the number is written. `nil` uses Foundation's default, or the usage's rounding.
        public var numberFormatStyle: FloatingPointFormatStyle<Double>?
        /// Accepted for source compatibility; there are no scale names to hide.
        public var hidesScaleName: Bool

        public init(
            width: UnitWidth, locale: Locale = .autoupdatingCurrent,
            usage: MeasurementFormatUnitUsage<UnitType> = .general,
            numberFormatStyle: FloatingPointFormatStyle<Double>? = nil
        ) {
            self.width = width
            self.locale = locale
            self.usage = usage
            self.numberFormatStyle = numberFormatStyle
            self.hidesScaleName = false
        }

        public func locale(_ locale: Locale) -> Self {
            var style = self
            style.locale = locale
            return style
        }

        public func format(_ measurement: Measurement<UnitType>) -> String {
            let (unit, increment) = MeasurementUnits.unit(
                for: measurement.value, in: measurement.unit, usage: usage?.kind ?? .asProvided, locale: locale)
            var value = measurement.unit == unit ? measurement.value : measurement.converted(to: unit as! UnitType).value
            let number: String
            if let numberFormatStyle {
                number = value.formatted(numberFormatStyle.locale(locale))
            } else if let increment {
                value = (value / increment).rounded() * increment
                number = value.formatted(.number.precision(.fractionLength(0)).locale(locale))
            } else if usage?.kind == .road {
                number = value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            } else {
                number = value.formatted(.number.locale(locale))
            }
            return MeasurementUnits.label(number, unit: unit, width: width.width, locale: locale)
        }
    }

    /// The measurement in `style`, such as `.measurement(width: .abbreviated, usage: .road)`.
    public func formatted<S: Foundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Self {
        style.format(self)
    }

    /// The measurement with its unit's symbol, in the locale's usual unit.
    public func formatted() -> String {
        FormatStyle(width: .abbreviated).format(self)
    }
}

extension Foundation.FormatStyle {
    /// Formats a measurement: `distance.formatted(.measurement(width: .abbreviated, usage: .road))`.
    public static func measurement<UnitType: Dimension>(
        width: Measurement<UnitType>.FormatStyle.UnitWidth = .wide,
        usage: MeasurementFormatUnitUsage<UnitType> = .general,
        numberFormatStyle: FloatingPointFormatStyle<Double>? = nil
    ) -> Self where Self == Measurement<UnitType>.FormatStyle {
        Measurement<UnitType>.FormatStyle(width: width, usage: usage, numberFormatStyle: numberFormatStyle)
    }
}

/// The units a locale shows a measurement in, and their names.
enum MeasurementUnits {
    enum System { case metric, us, uk }

    static func system(of locale: Locale) -> System {
        switch locale.measurementSystem {
        case .us: .us
        case .uk: .uk
        default: .metric
        }
    }

    /// Units of about the same size in the metric and US systems, by symbol.
    static var counterparts: [String: (metric: Dimension, us: Dimension)] {
        let pairs: [(Dimension, Dimension)] = [
            (UnitLength.millimeters, UnitLength.inches), (UnitLength.centimeters, UnitLength.inches),
            (UnitLength.meters, UnitLength.feet), (UnitLength.kilometers, UnitLength.miles),
            (UnitMass.grams, UnitMass.ounces), (UnitMass.kilograms, UnitMass.pounds),
            (UnitTemperature.celsius, UnitTemperature.fahrenheit),
            (UnitSpeed.kilometersPerHour, UnitSpeed.milesPerHour),
            (UnitVolume.liters, UnitVolume.gallons), (UnitVolume.milliliters, UnitVolume.fluidOunces),
        ]
        var table: [String: (metric: Dimension, us: Dimension)] = [:]
        for (metric, us) in pairs {
            table[metric.symbol] = (metric, us)
            if table[us.symbol] == nil { table[us.symbol] = (metric, us) }
        }
        return table
    }

    /// The unit to show `value` (in `unit`) in, and the step to round to, if the usage rounds.
    static func unit(
        for value: Double, in unit: Dimension, usage: _MeasurementUsageKind, locale: Locale
    ) -> (Dimension, Double?) {
        let system = system(of: locale)
        switch usage {
        case .asProvided:
            return (unit, nil)
        case .general:
            guard let pair = counterparts[unit.symbol] else { return (unit, nil) }
            // The UK uses metric units except for roads, speeds and a few others.
            let usesUS = system == .us || (system == .uk && unit is UnitSpeed)
            return (usesUS ? pair.us : pair.metric, nil)
        case .weather, .person:
            guard unit is UnitTemperature else { return (unit, nil) }
            return (system == .us ? UnitTemperature.fahrenheit : UnitTemperature.celsius, nil)
        case .road:
            guard let length = unit as? UnitLength else { return (unit, nil) }
            let meters = Measurement(value: abs(value), unit: length).converted(to: .meters).value
            // CLDR's road preferences: the long unit from about half a mile (0.9 km), the short one rounded to 50
            // from 500 ft or yd (300 m), and to 10 below that.
            switch system {
            case .us, .uk:
                let short: UnitLength = system == .us ? .feet : .yards
                if meters >= Measurement(value: 0.5, unit: UnitLength.miles).converted(to: .meters).value {
                    return (UnitLength.miles, nil)
                }
                let shortValue = Measurement(value: meters, unit: UnitLength.meters).converted(to: short).value
                return (short, shortValue >= 500 ? 50 : 10)
            case .metric:
                if meters >= 900 { return (UnitLength.kilometers, nil) }
                return (UnitLength.meters, meters >= 300 ? 50 : 10)
            }
        }
    }

    /// English names (singular, plural) of the common units, by symbol.
    static let englishNames: [String: (String, String)] = [
        "mm": ("millimeter", "millimeters"), "cm": ("centimeter", "centimeters"), "m": ("meter", "meters"),
        "km": ("kilometer", "kilometers"), "in": ("inch", "inches"), "ft": ("foot", "feet"),
        "yd": ("yard", "yards"), "mi": ("mile", "miles"), "g": ("gram", "grams"), "kg": ("kilogram", "kilograms"),
        "oz": ("ounce", "ounces"), "lb": ("pound", "pounds"), "°C": ("degree Celsius", "degrees Celsius"),
        "°F": ("degree Fahrenheit", "degrees Fahrenheit"), "km/h": ("kilometer per hour", "kilometers per hour"),
        "mph": ("mile per hour", "miles per hour"), "L": ("liter", "liters"), "mL": ("milliliter", "milliliters"),
        "gal": ("gallon", "gallons"), "fl oz": ("fluid ounce", "fluid ounces"), "s": ("second", "seconds"),
        "min": ("minute", "minutes"), "hr": ("hour", "hours"),
    ]

    static func label(_ number: String, unit: Dimension, width: _MeasurementUnitWidth, locale: Locale) -> String {
        let symbol = unit.symbol
        let isDegrees = symbol.hasPrefix("°")
        switch width {
        case .wide:
            if locale.language.languageCode == .english, let (singular, plural) = englishNames[symbol] {
                // Singular when the number shown is 1, e.g. 0.9998 mi rounded.
                let isOne = number == 1.formatted(.number.locale(locale))
                return "\(number) \(isOne ? singular : plural)"
            }
            return isDegrees ? "\(number)\(symbol)" : "\(number) \(symbol)"
        case .abbreviated:
            return isDegrees ? "\(number)\(symbol)" : "\(number) \(symbol)"
        case .narrow:
            return isDegrees ? "\(number)°" : "\(number)\(symbol)"
        }
    }
}

// MARK: - People's names

extension PersonNameComponents {
    /// Formats a person's name: given name first, or family name first for Chinese, Japanese and Korean names.
    public struct FormatStyle: Foundation.FormatStyle, Codable, Hashable, Sendable {
        /// How much of the name to show.
        public enum Style: Int, Codable, Hashable, Sendable {
            /// As `medium`.
            case `default`
            /// The nickname or given name: "Johnny".
            case short
            /// The given and family names: "John Appleseed".
            case medium
            /// Every part: "Dr. John Ronald Appleseed Jr.".
            case long
            /// Initials: "JA".
            case abbreviated
        }

        public var style: Style
        public var locale: Locale

        public init(style: Style = .default, locale: Locale = .autoupdatingCurrent) {
            self.style = style
            self.locale = locale
        }

        public func locale(_ locale: Locale) -> Self {
            var style = self
            style.locale = locale
            return style
        }

        public func format(_ components: PersonNameComponents) -> String {
            func part(_ string: String?) -> String? {
                guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty else {
                    return nil
                }
                return string
            }
            let given = part(components.givenName), family = part(components.familyName)
            let middle = part(components.middleName), nickname = part(components.nickname)
            let prefix = part(components.namePrefix), suffix = part(components.nameSuffix)
            let familyFirst = [given, family, middle].contains { $0.map(Self.isCJK) == true }

            switch style {
            case .short:
                if familyFirst { return [family, given].compactMap { $0 }.joined() }
                return nickname ?? given ?? family ?? ""
            case .default, .medium:
                if familyFirst { return [family, given].compactMap { $0 }.joined() }
                return [given, family].compactMap { $0 }.joined(separator: " ")
            case .long:
                if familyFirst { return [prefix, family, middle, given, suffix].compactMap { $0 }.joined() }
                return [prefix, given, middle, family, suffix].compactMap { $0 }.joined(separator: " ")
            case .abbreviated:
                if familyFirst { return family.map { String($0.prefix(1)) } ?? given.map { String($0.prefix(1)) } ?? "" }
                return [given, family].compactMap { $0?.first.map { String($0).uppercased(with: locale) } }.joined()
            }
        }

        /// Whether `string` is written in Han, kana or Hangul.
        static func isCJK(_ string: String) -> Bool {
            string.unicodeScalars.contains { scalar in
                switch scalar.value {
                case 0x1100...0x11FF, 0x3040...0x30FF, 0x3130...0x318F, 0x31F0...0x31FF, 0x3400...0x4DBF,
                    0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0x20000...0x2FA1F:
                    true
                default:
                    false
                }
            }
        }
    }

    /// The name in `style`, such as `.name(style: .short)`.
    public func formatted<S: Foundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Self {
        style.format(self)
    }

    /// The name in the default style.
    public func formatted() -> String {
        FormatStyle().format(self)
    }
}

extension Foundation.FormatStyle where Self == PersonNameComponents.FormatStyle {
    /// Formats a person's name: `components.formatted(.name(style: .short))`.
    public static func name(style: PersonNameComponents.FormatStyle.Style) -> Self {
        PersonNameComponents.FormatStyle(style: style)
    }
}
