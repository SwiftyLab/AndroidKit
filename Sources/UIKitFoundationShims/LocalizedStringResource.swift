import Foundation

// Foundation's localized-string values, which swift-corelibs-foundation lacks: `String.LocalizationValue`,
// `LocalizedStringResource`, `CustomLocalizedStringResourceConvertible` and `String(localized:)`. App Intents and
// UIKit's API take them.

extension String {
    /// A localizable string with its interpolated values: the key is the literal text with a format specifier in
    /// place of each value (`%@` for strings, `%lld` for integers, `%lf` for floating-point numbers), and the values
    /// are kept to fill it in once the key is looked up.
    public struct LocalizationValue: Hashable, Sendable, ExpressibleByStringInterpolation, CustomDebugStringConvertible {
        /// One interpolated value, kept as the type its format specifier expects.
        enum Argument: Hashable, Sendable {
            case string(String)
            case int(Int64)
            case uint(UInt64)
            case double(Double)
            indirect case resource(LocalizedStringResource)
        }

        /// The format string that's also the lookup key, e.g. `Table for %lld`.
        var key: String
        var arguments: [Argument]

        /// A value whose key is `value` as it is, with no interpolations.
        public init(_ value: String) {
            key = value
            arguments = []
        }

        public init(stringLiteral value: String) {
            self.init(value)
        }

        public init(stringInterpolation: StringInterpolation) {
            key = stringInterpolation.key
            arguments = stringInterpolation.arguments
        }

        public var debugDescription: String { key }

        /// The value formatted with `format` in place of the key, e.g. a translation of it.
        func formatted(_ format: String, locale: Locale, bundle: Bundle = .main) -> String {
            guard !arguments.isEmpty else { return format }
            let values: [any CVarArg] = arguments.map { argument in
                switch argument {
                case .string(let string): return NSString(string: string)
                case .int(let value): return value
                case .uint(let value): return value
                case .double(let value): return value
                case .resource(let resource): return NSString(string: String(localized: resource))
                }
            }
            return _LocalizedPlurals.format(format, locale: locale, arguments: values, bundle: bundle)
                ?? String(format: format, locale: locale, arguments: values)
        }

        public struct StringInterpolation: StringInterpolationProtocol, Sendable {
            var key = ""
            var arguments: [Argument] = []

            public init(literalCapacity: Int, interpolationCount: Int) {
                key.reserveCapacity(literalCapacity + 4 * interpolationCount)
            }

            public mutating func appendLiteral(_ literal: String) {
                key += literal.replacingOccurrences(of: "%", with: "%%")
            }

            public mutating func appendInterpolation(_ string: String) {
                key += "%@"
                arguments.append(.string(string))
            }

            public mutating func appendInterpolation<S: StringProtocol>(_ string: S) {
                appendInterpolation(String(string))
            }

            public mutating func appendInterpolation<I: BinaryInteger>(_ value: I) {
                if I.isSigned, let value = Int64(exactly: value) {
                    key += "%lld"
                    arguments.append(.int(value))
                } else if let value = UInt64(exactly: value) {
                    key += "%llu"
                    arguments.append(.uint(value))
                } else {
                    appendInterpolation(String(value))
                }
            }

            public mutating func appendInterpolation<F: BinaryFloatingPoint>(_ value: F) {
                key += "%lf"
                arguments.append(.double(Double(value)))
            }

            public mutating func appendInterpolation(_ resource: LocalizedStringResource) {
                key += "%@"
                arguments.append(.resource(resource))
            }

            /// Any other value, by its description.
            @_disfavoredOverload
            public mutating func appendInterpolation<T: CustomStringConvertible>(_ value: T) {
                appendInterpolation(value.description)
            }
        }
    }

    /// The localized text of `resource`, in its locale.
    public init(localized resource: LocalizedStringResource) {
        self = resource._resolved()
    }

    /// The localized text for `keyAndValue`, which is both the key and the text used when no translation has it.
    public init(
        localized keyAndValue: String.LocalizationValue, table: String? = nil, bundle: Bundle? = nil,
        locale: Locale = .current, comment: StaticString? = nil
    ) {
        self.init(localized: LocalizedStringResource(
            keyAndValue, table: table, locale: locale, bundle: bundle.map { .atURL($0.bundleURL) } ?? .main
        ))
    }

    /// The localized text for `key`, or `defaultValue` when no translation has it.
    public init(
        localized key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil,
        bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil
    ) {
        self.init(localized: LocalizedStringResource(
            key, defaultValue: defaultValue, table: table, locale: locale,
            bundle: bundle.map { .atURL($0.bundleURL) } ?? .main
        ))
    }
}

/// A string to localize later, in a given locale: its key, the text to use when no translation has it, and the
/// table and bundle to look it up in.
public struct LocalizedStringResource: Hashable, Sendable, ExpressibleByStringInterpolation,
    CustomLocalizedStringResourceConvertible, CustomDebugStringConvertible
{
    /// Where a resource's translations are.
    public enum BundleDescription: Hashable, @unchecked Sendable {
        case main
        case forClass(AnyClass)
        case atURL(URL)

        var bundle: Bundle {
            switch self {
            case .main: return .main
            case .forClass(let type): return Bundle(for: type)
            case .atURL(let url): return Bundle(url: url) ?? .main
            }
        }

        public static func == (a: BundleDescription, b: BundleDescription) -> Bool {
            switch (a, b) {
            case (.main, .main): return true
            case (.forClass(let a), .forClass(let b)): return ObjectIdentifier(a) == ObjectIdentifier(b)
            case (.atURL(let a), .atURL(let b)): return a == b
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .main: hasher.combine(0)
            case .forClass(let type): hasher.combine(ObjectIdentifier(type))
            case .atURL(let url): hasher.combine(url)
            }
        }
    }

    public var key: String
    public var defaultValue: String.LocalizationValue
    public var table: String?
    public var locale: Locale
    public var bundle: BundleDescription

    /// A resource whose key is the text with its format specifiers, e.g. `"Table for \(count)"`.
    public init(
        _ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current,
        bundle: BundleDescription = .main, comment: StaticString? = nil
    ) {
        key = keyAndValue.key
        defaultValue = keyAndValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    /// A resource with a key of its own, and `defaultValue` for when no translation has it.
    public init(
        _ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current,
        bundle: BundleDescription = .main, comment: StaticString? = nil
    ) {
        self.key = key.description
        self.defaultValue = defaultValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    public init(stringLiteral value: String) {
        self.init(String.LocalizationValue(value))
    }

    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) {
        self.init(String.LocalizationValue(stringInterpolation: stringInterpolation))
    }

    public var localizedStringResource: LocalizedStringResource { self }

    public var debugDescription: String { key }

    /// Looks the key up in the bundle's tables for the app's current language (Android has no per-call language
    /// choice), then fills in the values with `locale`'s number formatting.
    func _resolved() -> String {
        let format = bundle.bundle.localizedString(forKey: key, value: defaultValue.key, table: table)
        return defaultValue.formatted(format, locale: locale, bundle: bundle.bundle)
    }
}

/// A type that has a localizable description, such as an error App Intents shows the user.
public protocol CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { get }
}
