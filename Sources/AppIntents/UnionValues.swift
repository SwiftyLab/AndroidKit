// Union values: an enum of which each case carries a value of a different type, written `@UnionValue`.

/// A value that stands for one of several intent value types, such as a union value's cases.
public protocol _IntentValueRepresentable: _IntentValue {
    static var allIntentValueTypes: [any _IntentValue.Type] { get }
    nonisolated var asIntentValue: any _IntentValue { get }
}

/// An enum made by `@UnionValue`: its `Cases` name its cases.
public protocol AppUnionValue: TypeDisplayRepresentable {
    associatedtype Cases: AppUnionValueCasesProviding where Self == Self.Cases.UnionValue
    static var caseDisplayRepresentations: [Self.Cases: DisplayRepresentation] { get }
}

extension AppUnionValue {
    /// The type's name in words.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource(String.LocalizationValue(_words(String(describing: Self.self)))))
    }

    /// Each case's name in words.
    public static var caseDisplayRepresentations: [Self.Cases: DisplayRepresentation] {
        Dictionary(uniqueKeysWithValues: Cases.allCases.map { value in
            (value, DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(
                _words(String(describing: value))
            ))))
        })
    }
}

/// The case names of a union value, which `@UnionValue` makes as its `Cases`.
public protocol AppUnionValueCasesProviding: AppEnum {
    associatedtype UnionValue: AppUnionValue where Self == Self.UnionValue.Cases
}

extension AppUnionValueCasesProviding {
    /// The union's.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation { UnionValue.typeDisplayRepresentation }

    /// The union's.
    public static var caseDisplayRepresentations: [Self: DisplayRepresentation] { UnionValue.caseDisplayRepresentations }
}
