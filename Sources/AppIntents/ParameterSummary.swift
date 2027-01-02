// An intent's parameter summary, the sentence Shortcuts shows it as, with `When` conditions between sentences.
// Kept as written; nothing shows it on Android.

/// The summary of an intent's parameters.
public protocol ParameterSummary {
    associatedtype Intent: AppIntent
}

@resultBuilder
public enum ParameterSummaryBuilder<Intent: AppIntent> {
    public static func buildExpression<Summary: ParameterSummary>(_ expression: Summary) -> Summary
    where Summary.Intent == Intent {
        expression
    }

    public static func buildBlock<Summary: ParameterSummary>(_ block: Summary) -> Summary
    where Summary.Intent == Intent {
        block
    }
}

/// A summary sentence, with the parameters it doesn't mention listed below it.
public struct IntentParameterSummary<Intent: AppIntent>: ParameterSummary {
    public let string: ParameterSummaryString<Intent>?
    public let table: String?
    public let additionalParameterKeyPaths: [PartialKeyPath<Intent>]

    public init(
        _ string: ParameterSummaryString<Intent>, table: String? = nil,
        @ParameterKeyPathsBuilder _ additionalParameterKeyPaths: () -> [PartialKeyPath<Intent>]
    ) {
        self.string = string
        self.table = table
        self.additionalParameterKeyPaths = additionalParameterKeyPaths()
    }

    public init(_ string: ParameterSummaryString<Intent>, table: String? = nil) {
        self.string = string
        self.table = table
        additionalParameterKeyPaths = []
    }

    public init(@ParameterKeyPathsBuilder _ additionalParameterKeyPaths: () -> [PartialKeyPath<Intent>]) {
        string = nil
        table = nil
        self.additionalParameterKeyPaths = additionalParameterKeyPaths()
    }

    public init() {
        string = nil
        table = nil
        additionalParameterKeyPaths = []
    }

    @resultBuilder
    public enum ParameterKeyPathsBuilder {
        public static func buildExpression<ValueType: _IntentValue & Sendable>(
            _ expression: KeyPath<Intent, IntentParameter<ValueType>>
        ) -> PartialKeyPath<Intent> {
            expression
        }

        public static func buildBlock(_ blocks: PartialKeyPath<Intent>...) -> [PartialKeyPath<Intent>] {
            blocks
        }
    }
}

/// A summary sentence with parameters in it, written `"Lend \(\.$book) for \(\.$days) days"`.
public struct ParameterSummaryString<Intent: AppIntent>: ExpressibleByStringInterpolation {
    /// The sentence, with each parameter as `${index}` in the order they appear.
    public let format: String
    public let parameterKeyPaths: [PartialKeyPath<Intent>]

    public init(_ value: String) {
        format = value
        parameterKeyPaths = []
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public init(stringInterpolation: StringInterpolation) {
        format = stringInterpolation.format
        parameterKeyPaths = stringInterpolation.parameterKeyPaths
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var format = ""
        var parameterKeyPaths: [PartialKeyPath<Intent>] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) {
            format += literal
        }

        public mutating func appendInterpolation<ValueType: _IntentValue & Sendable, Subject>(_ subject: Subject)
        where Subject: KeyPath<Intent, IntentParameter<ValueType>> {
            format += "${\(parameterKeyPaths.count)}"
            parameterKeyPaths.append(subject)
        }
    }
}

/// Picks a summary by whether a parameter has a value.
public enum HasValueComparisonOperator: Hashable, Sendable {
    case hasNoValue
    case hasAnyValue
}

/// Picks a summary by whether a parameter equals a value.
public enum EquatableComparisonOperator: Hashable, Sendable {
    case notEqualTo
    case equalTo
}

/// Picks a summary by whether a parameter is one of some values.
public enum OneOfComparisonOperator: Hashable, Sendable {
    case oneOf
}

/// Picks a summary by how a parameter compares to a value.
public enum ComparableComparisonOperator: Hashable, Sendable {
    case lessThan
    case lessThanOrEqualTo
    case greaterThan
    case greaterThanOrEqualTo
}

/// One summary when a parameter meets a condition, another when it doesn't, written `When(...) { } otherwise: { }`.
public struct ParameterSummaryWhenCondition<Intent: AppIntent, WhenCondition: ParameterSummary, Otherwise: ParameterSummary>:
    ParameterSummary
{
    /// The parameter the condition is on.
    public let keyPath: PartialKeyPath<Intent>
    public let whenSummary: WhenCondition
    public let otherwiseSummary: Otherwise

    public init<Parameter: AnyIntentValue>(
        _ keyPath: KeyPath<Intent, Parameter>, _ comparisonOperator: HasValueComparisonOperator,
        @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition,
        @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise
    ) {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter: AnyIntentValue>(
        _ keyPath: KeyPath<Intent, Parameter>, _ comparisonOperator: EquatableComparisonOperator,
        _ value: Parameter.Value.ValueType,
        @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition,
        @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise
    ) {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter: AnyIntentValue>(
        _ keyPath: KeyPath<Intent, Parameter>, _ comparisonOperator: OneOfComparisonOperator,
        _ values: [Parameter.Value.ValueType],
        @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition,
        @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise
    ) {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter: AnyIntentValue>(
        _ keyPath: KeyPath<Intent, Parameter>, _ comparisonOperator: ComparableComparisonOperator,
        _ value: Parameter.Value.ValueType,
        @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition,
        @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise
    ) {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }
}

// Conditions on an entity parameter's identifier, and on the widget family a configuration is shown for. Like the
// other conditions, they keep the parameter and both summaries; nothing on Android picks one.
extension ParameterSummaryWhenCondition {
    public init<IntentType, Parameter>(_ keyPath: KeyPath<IntentType, Parameter>, identifier comparisonOperator: ComparableComparisonOperator, _ value: Parameter.Value.ValueType.ID, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where IntentType : AppIntent, Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity, Parameter.Value.ValueType.ID == Int {
        self.keyPath = (keyPath as AnyKeyPath) as? PartialKeyPath<Intent> ?? \Intent.self
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<IntentType, Parameter>(_ keyPath: KeyPath<IntentType, Parameter>, identifier comparisonOperator: StringComparisonOperator, _ value: String, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where IntentType : AppIntent, Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity {
        self.keyPath = (keyPath as AnyKeyPath) as? PartialKeyPath<Intent> ?? \Intent.self
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: ComparableComparisonOperator, _ value: Parameter.Value.ValueType.ID, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity, Parameter.Value.ValueType.ID == Int {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: EquatableComparisonOperator, _ value: Parameter.Value.ValueType.ID, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity, Parameter.Value.ValueType.ID == Int {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: EquatableComparisonOperator, _ value: String, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: OneOfComparisonOperator, _ values: [Parameter.Value.ValueType.ID], @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity, Parameter.Value.ValueType.ID == Int {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: OneOfComparisonOperator, _ values: [String], @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init<Parameter>(_ keyPath: KeyPath<Intent, Parameter>, identifier comparisonOperator: StringComparisonOperator, _ value: String, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Parameter : AnyIntentValue, Parameter.Value.ValueType : AppEntity {
        self.keyPath = keyPath
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init(widgetFamily comparisonOperator: EquatableComparisonOperator, _ value: IntentWidgetFamily, @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) {
        self.keyPath = \Intent.self
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

    public init(widgetFamily comparisonOperator: OneOfComparisonOperator, _ values: [IntentWidgetFamily], @ParameterSummaryBuilder<Intent> _ when: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) {
        self.keyPath = \Intent.self
        whenSummary = when()
        otherwiseSummary = otherwise()
    }

}
