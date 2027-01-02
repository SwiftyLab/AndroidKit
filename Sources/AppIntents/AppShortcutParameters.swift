// An App Shortcut's parameter presentation: one shortcut per value of a parameter, from options collections, with
// a summary naming the parameter. The shortcut keeps them; Android has no Shortcuts app that lists the values.

/// A group of a parameter's suggested values, from a dynamic options provider, under a title.
public protocol AppShortcutOptionsCollectionProtocol {
    associatedtype Provider: DynamicOptionsProvider
    var dynamicOptionsProvider: Self.Provider { get }
    var title: LocalizedStringResource { get }
    var systemImageName: String? { get }
}

public struct AppShortcutOptionsCollection<Provider: DynamicOptionsProvider>: AppShortcutOptionsCollectionProtocol {
    public let dynamicOptionsProvider: Provider
    public let title: LocalizedStringResource
    public let systemImageName: String?

    public init(_ dynamicOptionsProvider: Provider, title: LocalizedStringResource, systemImageName: String? = nil) {
        self.dynamicOptionsProvider = dynamicOptionsProvider
        self.title = title
        self.systemImageName = systemImageName
    }
}

/// The options collections of a parameter presentation, in order.
public protocol AppShortcutOptionsCollectionSpecification<Value>: Sendable, Sequence
where Self.Element == any AppShortcutOptionsCollectionProtocol {
    associatedtype Value: _IntentValue
}

/// The collections an `optionsCollections` closure lists.
public struct _AppShortcutOptionsCollections<Value: _IntentValue>: AppShortcutOptionsCollectionSpecification,
    @unchecked Sendable
{
    let collections: [any AppShortcutOptionsCollectionProtocol]

    public func makeIterator() -> IndexingIterator<[any AppShortcutOptionsCollectionProtocol]> {
        collections.makeIterator()
    }
}

@resultBuilder
public enum AppShortcutOptionsCollectionSpecificationBuilder<Value: _IntentValue> {}

extension AppShortcutOptionsCollectionSpecificationBuilder {
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol>(
        _ c0: C0
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0])
    }

    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol>(
        _ c0: C0, _ c1: C1
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol
    >(_ c0: C0, _ c1: C1, _ c2: C2) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol
    >(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol
    >(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol
    >(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol,
        C10: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9,
        _ c10: C10
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol,
        C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9,
        _ c10: C10, _ c11: C11
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol,
        C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol,
        C12: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9,
        _ c10: C10, _ c11: C11, _ c12: C12
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12])
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol,
        C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol,
        C12: AppShortcutOptionsCollectionProtocol, C13: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9,
        _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(
            collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13]
        )
    }

    public static func buildBlock<
        C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol,
        C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol,
        C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol,
        C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol,
        C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol,
        C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol,
        C12: AppShortcutOptionsCollectionProtocol, C13: AppShortcutOptionsCollectionProtocol,
        C14: AppShortcutOptionsCollectionProtocol
    >(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9,
        _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13, _ c14: C14
    ) -> some AppShortcutOptionsCollectionSpecification<Value> {
        _AppShortcutOptionsCollections<Value>(
            collections: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14]
        )
    }
}

/// How a shortcut lists a parameter's values: the parameter, a summary naming it, and where its values come from.
public struct AppShortcutParameterPresentation<Intent, Value, Parameter, ParameterKeyPath>
where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
    ParameterKeyPath: KeyPath<Intent, Parameter>
{
    let keyPath: ParameterKeyPath
    let summary: AppShortcutParameterPresentationSummary<Intent, Value, Parameter, ParameterKeyPath>
    /// The options collections, in order.
    let optionsCollections: [any AppShortcutOptionsCollectionProtocol]

    public init(
        for keyPath: ParameterKeyPath,
        summary: AppShortcutParameterPresentationSummary<Intent, Value, Parameter, ParameterKeyPath>,
        @AppShortcutOptionsCollectionSpecificationBuilder<Value.UnwrappedType> optionsCollections:
            () -> some AppShortcutOptionsCollectionSpecification<Value.UnwrappedType>
    ) {
        self.keyPath = keyPath
        self.summary = summary
        self.optionsCollections = Array(optionsCollections())
    }
}

/// A shortcut's title for one of a parameter's values: "Open \(\.$album)".
public struct AppShortcutParameterPresentationSummary<Intent, Value, Parameter, ParameterKeyPath>
where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
    ParameterKeyPath: KeyPath<Intent, Parameter>
{
    let summaryString: AppShortcutParameterPresentationSummaryString<Intent, Value, Parameter, ParameterKeyPath>
    let table: StaticString?

    public init(
        _ summaryString: AppShortcutParameterPresentationSummaryString<Intent, Value, Parameter, ParameterKeyPath>,
        table: StaticString? = nil
    ) {
        self.summaryString = summaryString
        self.table = table
    }
}

/// The text of a parameter presentation's summary, with the parameter interpolated as `${0}`.
public struct AppShortcutParameterPresentationSummaryString<Intent, Value, Parameter, ParameterKeyPath>:
    ExpressibleByStringInterpolation
where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
    ParameterKeyPath: KeyPath<Intent, Parameter>
{
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    /// The text, with `${0}` where the parameter goes.
    let format: String

    public init(_ value: String) { format = value }
    public init(stringLiteral value: String) { format = value }
    public init(stringInterpolation: StringInterpolation) { format = stringInterpolation.format }

    public struct StringInterpolation: StringInterpolationProtocol {
        public typealias StringLiteralType = String
        var format = ""
        public init(literalCapacity: Int, interpolationCount: Int) { format.reserveCapacity(literalCapacity) }
        public mutating func appendLiteral(_ literal: String) { format += literal }
        public mutating func appendInterpolation(_ subject: ParameterKeyPath) { format += "${0}" }
    }
}

@available(*, deprecated, message: "Use init(for:summary:optionsCollections:)")
public struct AppShortcutParameterPresentationTitle<Intent, Value, Parameter, ParameterKeyPath>
where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
    ParameterKeyPath: KeyPath<Intent, Parameter>
{
    let specific: AppShortcutParameterPresentationTitleString<Intent, Value, Parameter, ParameterKeyPath>
    let generic: StaticString
    let table: StaticString?

    public init(
        specific: AppShortcutParameterPresentationTitleString<Intent, Value, Parameter, ParameterKeyPath>,
        generic: StaticString, table: StaticString? = nil
    ) {
        self.specific = specific
        self.generic = generic
        self.table = table
    }
}

@available(*, deprecated, message: "Use init(for:summary:optionsCollections:)")
public struct AppShortcutParameterPresentationTitleString<Intent, Value, Parameter, ParameterKeyPath>:
    ExpressibleByStringInterpolation
where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
    ParameterKeyPath: KeyPath<Intent, Parameter>
{
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    let format: String

    public init(_ value: String) { format = value }
    public init(stringLiteral value: String) { format = value }
    public init(stringInterpolation: StringInterpolation) { format = stringInterpolation.format }

    public struct StringInterpolation: StringInterpolationProtocol {
        public typealias StringLiteralType = String
        var format = ""
        public init(literalCapacity: Int, interpolationCount: Int) { format.reserveCapacity(literalCapacity) }
        public mutating func appendLiteral(_ literal: String) { format += literal }
        public mutating func appendInterpolation(_ subject: ParameterKeyPath) { format += "${0}" }
    }
}

extension AppShortcutsProvider {
    public typealias OptionsCollection = AppShortcutOptionsCollection
    public typealias ParameterPresentation = AppShortcutParameterPresentation
    public typealias Summary = AppShortcutParameterPresentationSummary
    @available(*, deprecated, message: "Use init(for:summary:optionsCollections:)")
    public typealias Title = AppShortcutParameterPresentationTitle
}

extension AppShortcut {
    /// A shortcut offered once for each value of a parameter.
    public init<Intent, Value, Parameter, ParameterKeyPath>(
        intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource,
        systemImageName: String,
        parameterPresentation: AppShortcutParameterPresentation<Intent, Value, Parameter, ParameterKeyPath>
    ) where Intent: AppIntent, Value: _IntentValue, Value: Sendable, Parameter: IntentParameter<Value>,
        ParameterKeyPath: KeyPath<Intent, Parameter> {
        self.init(intent: intent, phrases: phrases, shortTitle: shortTitle, systemImageName: systemImageName)
        self.parameterPresentation = parameterPresentation
    }
}
