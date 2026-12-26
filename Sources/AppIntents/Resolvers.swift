// Resolvers turn a value of one type into a parameter's type (a string into a number, a number into text) and
// check it against the parameter's limits. A parameter's resolvers are kept as declared; the conversions run
// wherever the app calls them, as nothing else on Android hands parameters values to convert.

/// Turns an `Input` into a parameter's `Output`, or nil when it can't.
public protocol Resolver: Hashable, Sendable {
    associatedtype Input: _IntentValue
    associatedtype Output: _IntentValue where Output: Sendable

    func resolve(from input: Input, context: IntentParameterContext<Output>) async throws -> Output?
}

extension Resolver {
    public typealias Context = IntentParameterContext
}

/// The resolvers of a parameter, in order.
public protocol ResolverSpecification: Hashable, Sendable, Sequence where Element == any Resolver {
    associatedtype Output: _IntentValue
}

/// No resolvers.
public struct EmptyResolverSpecification<Value: _IntentValue>: ResolverSpecification {
    public typealias Output = Value
    public typealias Element = any Resolver
    public typealias Iterator = IndexingIterator<[any Resolver]>

    public init() {}

    public func makeIterator() -> IndexingIterator<[any Resolver]> { [any Resolver]().makeIterator() }
}

/// Builds a parameter's resolvers from a list of them, written `resolvers: { IntFromStringResolver() }`.
@resultBuilder
public enum ResolverSpecificationBuilder<Property: _IntentValue> {
    /// Some resolvers. Kept type-erased: they're only listed, in order.
    public struct Specification<Output: _IntentValue, each R: Resolver>: ResolverSpecification, @unchecked Sendable {
        public typealias Element = any Resolver
        public typealias Iterator = IndexingIterator<[any Resolver]>

        let elements: [AnyHashable]

        init(_ elements: [AnyHashable]) {
            self.elements = elements
        }

        public func makeIterator() -> IndexingIterator<[any Resolver]> {
            elements.map { $0.base as! any Resolver }.makeIterator()
        }
    }

    public static func buildExpression<ResolverType: Resolver>(_ expression: ResolverType) -> ResolverType
    where Property == ResolverType.Output {
        expression
    }

    public static func buildBlock() -> EmptyResolverSpecification<Property> { EmptyResolverSpecification() }

    public static func buildPartialBlock<R0: Resolver>(first: R0) -> Specification<Property, R0> {
        Specification([AnyHashable(first)])
    }

    public static func buildPartialBlock<each A: Resolver, R: Resolver>(
        accumulated: Specification<Property, repeat each A>, next: R
    ) -> Specification<Property, repeat each A, R> {
        Specification(accumulated.elements + [AnyHashable(next)])
    }
}

/// A resolver that checks a value against its parameter's `inclusiveRange`.
public protocol RangeCheckingResolver: Resolver {}

extension RangeCheckingResolver {
    /// Throws when `value` is outside the parameter's range.
    public func checkParameterRangeContains<Value: RangeComparableProperty>(
        value: Value, context: IntentParameterContext<Self.Output>
    ) throws where Value == Self.Output.ValueType, Self.Output: Sendable {
        guard let range = context._options.value(for: "inclusiveRange") as (lowerBound: Value, upperBound: Value)?
        else { return }
        guard value >= range.lowerBound && value <= range.upperBound else {
            throw AppIntentError(.outOfRange, dialog: nil)
        }
    }
}

/// A value a range can bound: numbers.
public protocol RangeComparableProperty: _IntentValue, Comparable {}

extension Int: RangeComparableProperty {}
extension Double: RangeComparableProperty {}

// MARK: Resolvers

/// Checks an integer against the parameter's range.
public struct IntResolver: RangeCheckingResolver {
    public typealias Input = Int
    public typealias Output = Int

    public init() {}

    public func resolve(from input: Int, context: IntentParameterContext<Int>) async throws -> Int? {
        try checkParameterRangeContains(value: input, context: context)
        return input
    }
}

/// Reads an integer from text, in a radix.
public struct IntFromStringResolver: RangeCheckingResolver {
    public typealias Input = String
    public typealias Output = Int
    public var radix: Int

    public init(radix: Int = 10) {
        self.radix = radix
    }

    public func resolve(from input: String, context: IntentParameterContext<Int>) async throws -> Int? {
        guard let value = Int(input.trimmingCharacters(in: .whitespacesAndNewlines), radix: radix) else { return nil }
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// Rounds a number to an integer.
public struct IntFromDoubleResolver: RangeCheckingResolver {
    public typealias Input = Double
    public typealias Output = Int
    public var roundingRule: FloatingPointRoundingRule

    public init(roundingRule: FloatingPointRoundingRule = .towardZero) {
        self.roundingRule = roundingRule
    }

    public func resolve(from input: Double, context: IntentParameterContext<Int>) async throws -> Int? {
        guard let value = Int(exactly: input.rounded(roundingRule)) else { return nil }
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// Checks a number against the parameter's range.
public struct DoubleResolver: RangeCheckingResolver {
    public typealias Input = Double
    public typealias Output = Double

    public init() {}

    public func resolve(from input: Double, context: IntentParameterContext<Double>) async throws -> Double? {
        try checkParameterRangeContains(value: input, context: context)
        return input
    }
}

/// Reads a number from text, in the current locale or as a plain decimal.
public struct DoubleFromStringResolver: RangeCheckingResolver {
    public typealias Input = String
    public typealias Output = Double

    public init() {}

    public func resolve(from input: String, context: IntentParameterContext<Double>) async throws -> Double? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        guard let value = Double(text) ?? formatter.number(from: text)?.doubleValue else { return nil }
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// Makes a number of an integer.
public struct DoubleFromIntResolver: RangeCheckingResolver {
    public typealias Input = Int
    public typealias Output = Double

    public init() {}

    public func resolve(from input: Int, context: IntentParameterContext<Double>) async throws -> Double? {
        let value = Double(input)
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// Writes an integer as text.
public struct StringFromIntResolver<Input: _IntentValue, Output: _IntentValue & Sendable>: Resolver
where Output.ValueType == String {
    public init() {}

    public func resolve(from input: Input, context: IntentParameterContext<Output>) async throws -> Output? {
        String(describing: input) as? Output
    }
}

/// Writes a number as text.
public struct StringFromDoubleResolver: Resolver {
    public typealias Input = Double
    public typealias Output = String

    public init() {}

    public func resolve(from input: Double, context: IntentParameterContext<String>) async throws -> String? {
        input.rounded() == input && abs(input) < 1e15 ? String(Int(input)) : String(input)
    }
}

/// Reads a URL from text.
public struct URLFromStringResolver: Resolver {
    public typealias Input = String
    public typealias Output = URL

    public init() {}

    public func resolve(from input: String, context: IntentParameterContext<URL>) async throws -> URL? {
        URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Reads a Boolean from text: true, yes, on or 1, and false, no, off or 0.
public struct BoolFromStringResolver: Resolver {
    public typealias Input = String
    public typealias Output = Bool

    public init() {}

    public func resolve(from input: String, context: IntentParameterContext<Bool>) async throws -> Bool? {
        switch input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "yes", "on", "1": return true
        case "false", "no", "off", "0": return false
        default: return nil
        }
    }
}

/// Makes attributed text of plain text.
public struct AttributedStringFromStringResolver: Resolver {
    public typealias Input = String
    public typealias Output = AttributedString

    public init() {}

    public func resolve(from input: String, context: IntentParameterContext<AttributedString>) async throws
        -> AttributedString?
    {
        AttributedString(input)
    }
}

/// Makes a text search of text.
public struct StringSearchCriteriaFromStringResolverSpecificification: Resolver {
    public typealias Input = String
    public typealias Output = StringSearchCriteria

    public init() {}

    public func resolve(from input: String, context: IntentParameterContext<StringSearchCriteria>) async throws
        -> StringSearchCriteria?
    {
        StringSearchCriteria(term: input)
    }
}
