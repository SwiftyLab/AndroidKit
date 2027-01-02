// `Switch` in a parameter summary: a summary for each value of a parameter (or of the widget family), with a
// default. Kept as written; nothing shows it on Android.

/// A case of a parameter summary's `Switch`.
public protocol _ParameterSummarySwitchCase {
    associatedtype Intent: AppIntent
    associatedtype Value: _IntentValue
    associatedtype Summary: ParameterSummary
}

/// `Case(value) { summary }`: the summary for some of the parameter's values.
public struct ParameterSummaryCaseCondition<Intent, Value, Summary>: _ParameterSummarySwitchCase
where Intent: AppIntent, Value: _IntentValue, Summary: ParameterSummary {
    let values: [Value]
    let summary: Summary

    public init(_ value: Value, @ParameterSummaryBuilder<Intent> _ parameterSummary: () -> Summary) {
        values = [value]
        summary = parameterSummary()
    }

    public init(_ value: [Value], @ParameterSummaryBuilder<Intent> _ parameterSummary: () -> Summary) {
        values = value
        summary = parameterSummary()
    }
}

/// `DefaultCase { summary }`: the summary for the values no case names.
public struct ParameterSummaryDefaultCaseCondition<Intent, Value, Summary>: _ParameterSummarySwitchCase
where Intent: AppIntent, Value: _IntentValue, Summary: ParameterSummary {
    let summary: Summary

    public init(@ParameterSummaryBuilder<Intent> _ parameterSummary: () -> Summary) {
        summary = parameterSummary()
    }
}

/// The cases of a `Switch`, in order, the default last.
public struct ParameterSummaryTupleCaseCondition<Intent, Value, ValueType>: _ParameterSummarySwitchCase
where Intent: AppIntent, Value: _IntentValue {
    public typealias Summary = Never
    let cases: ValueType
}

@resultBuilder
public enum ParameterSummaryCaseBuilder<Intent: AppIntent, Value: _IntentValue> {
    public static func buildExpression<C0: _ParameterSummarySwitchCase>(_ expression: C0) -> C0
    where C0.Intent == Intent, C0.Value == Value {
        expression
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, C10: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent, C10.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, C10: _ParameterSummarySwitchCase, C11: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10, C11, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent, C10.Intent == Intent, C11.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, C10: _ParameterSummarySwitchCase, C11: _ParameterSummarySwitchCase, C12: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10, C11, C12, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent, C10.Intent == Intent, C11.Intent == Intent, C12.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, C10: _ParameterSummarySwitchCase, C11: _ParameterSummarySwitchCase, C12: _ParameterSummarySwitchCase, C13: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10, C11, C12, C13, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent, C10.Intent == Intent, C11.Intent == Intent, C12.Intent == Intent, C13.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, `default`))
    }
}

extension ParameterSummaryCaseBuilder {
    public static func buildBlock<C0: _ParameterSummarySwitchCase, C1: _ParameterSummarySwitchCase, C2: _ParameterSummarySwitchCase, C3: _ParameterSummarySwitchCase, C4: _ParameterSummarySwitchCase, C5: _ParameterSummarySwitchCase, C6: _ParameterSummarySwitchCase, C7: _ParameterSummarySwitchCase, C8: _ParameterSummarySwitchCase, C9: _ParameterSummarySwitchCase, C10: _ParameterSummarySwitchCase, C11: _ParameterSummarySwitchCase, C12: _ParameterSummarySwitchCase, C13: _ParameterSummarySwitchCase, C14: _ParameterSummarySwitchCase, DefaultSummary: ParameterSummary>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13, _ c14: C14, _ default: ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>
    ) -> ParameterSummaryTupleCaseCondition<Intent, Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10, C11, C12, C13, C14, ParameterSummaryDefaultCaseCondition<Intent, Value, DefaultSummary>)>
    where C0.Intent == Intent, C1.Intent == Intent, C2.Intent == Intent, C3.Intent == Intent, C4.Intent == Intent, C5.Intent == Intent, C6.Intent == Intent, C7.Intent == Intent, C8.Intent == Intent, C9.Intent == Intent, C10.Intent == Intent, C11.Intent == Intent, C12.Intent == Intent, C13.Intent == Intent, C14.Intent == Intent {
        ParameterSummaryTupleCaseCondition(cases: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, `default`))
    }
}

/// `Switch(\.$parameter) { Case(…) { … } DefaultCase { … } }`.
public struct ParameterSummarySwitchCondition<Intent, Value, CaseCondition>: ParameterSummary
where Intent: AppIntent, Value: _IntentValue, CaseCondition: _ParameterSummarySwitchCase {
    /// The parameter switched on; nil for the widget family.
    let keyPath: PartialKeyPath<Intent>?
    let cases: CaseCondition

    public init(
        _ keyPath: KeyPath<Intent, IntentParameter<Value>>,
        @ParameterSummaryCaseBuilder<Intent, Value> _ builder: () -> CaseCondition
    ) where Value: Sendable {
        self.keyPath = keyPath
        cases = builder()
    }

    public init(
        _ widgetFamily: WidgetFamily,
        @ParameterSummaryCaseBuilder<Intent, IntentWidgetFamily> _ builder: () -> CaseCondition
    ) where Value == IntentWidgetFamily {
        keyPath = nil
        cases = builder()
    }

    /// What a `Switch` can switch on besides a parameter.
    public enum WidgetFamily: Hashable {
        /// The family of the widget the intent configures.
        case widgetFamily
    }
}

extension ParameterSummarySwitchCondition {
    /// A switch on the case of a union value parameter.
    public init(
        _ keyPath: KeyPath<Intent, IntentParameter<Value>>,
        @ParameterSummaryCaseBuilder<Intent, Value.ValueType.Cases> _ builder: () -> CaseCondition
    ) where Value: Sendable, Value.ValueType: AppUnionValue {
        self.keyPath = keyPath
        cases = builder()
    }
}

extension AppIntent {
    public typealias Switch<Value: _IntentValue, CaseCondition: _ParameterSummarySwitchCase> =
        ParameterSummarySwitchCondition<Self, Value, CaseCondition>
    public typealias Case = ParameterSummaryCaseCondition
    public typealias DefaultCase = ParameterSummaryDefaultCaseCondition
}
