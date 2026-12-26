// Accessibility rotors. TalkBack has no rotor, so the rotor modifiers keep the view as it is and add nothing:
// their entries are never asked for. They compile as on iOS, so views that add rotors work unchanged.
import Foundation

/// Entries of an accessibility rotor.
@MainActor @preconcurrency
public protocol AccessibilityRotorContent {
    associatedtype Body: AccessibilityRotorContent
    @AccessibilityRotorContentBuilder var body: Body { get }
}

extension Never: AccessibilityRotorContent {}

extension AccessibilityRotorContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

extension Optional: AccessibilityRotorContent where Wrapped: AccessibilityRotorContent {
    public typealias Body = Never
}

/// Rotor entries a builder made, already collected.
public struct _AccessibilityRotorList: AccessibilityRotorContent {
    public typealias Body = Never
    /// How many entries the content had, for tests.
    let count: Int

    @MainActor static func count<C: AccessibilityRotorContent>(of content: C) -> Int {
        if let list = content as? _AccessibilityRotorList { return list.count }
        if content is any _AccessibilityRotorEntryProtocol { return 1 }
        if let counted = content as? any _AccessibilityRotorCounting { return counted._rotorEntryCount }
        if C.Body.self == Never.self { return 0 }
        return count(of: content.body)
    }
}

protocol _AccessibilityRotorEntryProtocol {}

protocol _AccessibilityRotorCounting {
    @MainActor var _rotorEntryCount: Int { get }
}

/// Builds a rotor's entries from `AccessibilityRotorEntry` values, `ForEach`, `Group`, `if` and `switch`.
@resultBuilder
public enum AccessibilityRotorContentBuilder {
    public static func buildExpression<C: AccessibilityRotorContent>(_ content: C) -> _AccessibilityRotorList {
        MainActor.assumeIsolated { _AccessibilityRotorList(count: _AccessibilityRotorList.count(of: content)) }
    }
    public static func buildBlock(_ lists: _AccessibilityRotorList...) -> _AccessibilityRotorList {
        _AccessibilityRotorList(count: lists.reduce(0) { $0 + $1.count })
    }
    public static func buildIf(_ list: _AccessibilityRotorList?) -> _AccessibilityRotorList { list ?? _AccessibilityRotorList(count: 0) }
    public static func buildOptional(_ list: _AccessibilityRotorList?) -> _AccessibilityRotorList { list ?? _AccessibilityRotorList(count: 0) }
    public static func buildEither(first: _AccessibilityRotorList) -> _AccessibilityRotorList { first }
    public static func buildEither(second: _AccessibilityRotorList) -> _AccessibilityRotorList { second }
    public static func buildArray(_ lists: [_AccessibilityRotorList]) -> _AccessibilityRotorList {
        _AccessibilityRotorList(count: lists.reduce(0) { $0 + $1.count })
    }
    public static func buildLimitedAvailability(_ list: _AccessibilityRotorList) -> _AccessibilityRotorList { list }
}

/// One entry of a rotor: a label, and the view (by id) or text range it goes to. Kept as made; nothing reads it on
/// Android.
public struct AccessibilityRotorEntry<ID: Hashable>: AccessibilityRotorContent, _AccessibilityRotorEntryProtocol {
    public typealias Body = Never

    let label: Text?
    let id: ID?
    let namespace: Namespace.ID?
    let textRange: Range<String.Index>?
    let prepare: () -> Void

    init(label: Text?, id: ID?, namespace: Namespace.ID?, textRange: Range<String.Index>?, prepare: @escaping () -> Void) {
        self.label = label
        self.id = id
        self.namespace = namespace
        self.textRange = textRange
        self.prepare = prepare
    }

    public init(_ label: Text, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: label, id: id, namespace: namespace, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(label), id: id, namespace: namespace, textRange: textRange, prepare: prepare)
    }

    public init(_ labelKey: LocalizedStringKey, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(labelKey), id: id, namespace: namespace, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, _ id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(label), id: id, namespace: namespace, textRange: textRange, prepare: prepare)
    }

    public init(_ label: Text, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: label, id: id, namespace: nil, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(label), id: id, namespace: nil, textRange: textRange, prepare: prepare)
    }

    public init(_ labelKey: LocalizedStringKey, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(labelKey), id: id, namespace: nil, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(label: Text(label), id: id, namespace: nil, textRange: textRange, prepare: prepare)
    }

    public init(_ label: Text? = nil, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) where ID == Never {
        self.init(label: label, id: nil, namespace: nil, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) where ID == Never {
        self.init(label: Text(label), id: nil, namespace: nil, textRange: textRange, prepare: prepare)
    }

    public init(_ labelKey: LocalizedStringKey, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) where ID == Never {
        self.init(label: Text(labelKey), id: nil, namespace: nil, textRange: textRange, prepare: prepare)
    }

    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) where ID == Never {
        self.init(label: Text(label), id: nil, namespace: nil, textRange: textRange, prepare: prepare)
    }
}

/// One of VoiceOver's own rotors, which a rotor can replace the entries of.
public struct AccessibilitySystemRotor: Sendable, Hashable {
    enum Kind: Hashable, Sendable {
        case links(visited: Bool?), headings(AccessibilityHeadingLevel?), boldText, italicText, underlineText
        case misspelledWords, images, textFields, tables, lists, landmarks
    }

    let kind: Kind

    public static var links: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .links(visited: nil)) }
    public static func links(visited: Bool) -> AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .links(visited: visited)) }
    public static var headings: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .headings(nil)) }
    public static func headings(level: AccessibilityHeadingLevel) -> AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .headings(level)) }
    public static var boldText: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .boldText) }
    public static var italicText: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .italicText) }
    public static var underlineText: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .underlineText) }
    public static var misspelledWords: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .misspelledWords) }
    public static var images: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .images) }
    public static var textFields: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .textFields) }
    public static var tables: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .tables) }
    public static var lists: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .lists) }
    public static var landmarks: AccessibilitySystemRotor { AccessibilitySystemRotor(kind: .landmarks) }
}

// MARK: ForEach and Group of entries

extension ForEach: AccessibilityRotorContent, _AccessibilityRotorCounting where Content: AccessibilityRotorContent {
    /// An entry (or entries) for each element, identified by the key path `id`.
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @AccessibilityRotorContentBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.idOf = { $0[keyPath: id] }
    }

    /// An entry (or entries) for each element of a collection of `Identifiable` elements.
    public init(_ data: Data, @AccessibilityRotorContentBuilder content: @escaping (Data.Element) -> Content)
    where Data.Element: Identifiable, ID == Data.Element.ID {
        self.data = data
        self.content = content
        self.idOf = { $0.id }
    }

    @MainActor var _rotorEntryCount: Int { data.reduce(0) { $0 + _AccessibilityRotorList.count(of: content($1)) } }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: AccessibilityRotorContent {
    /// An entry (or entries) for each number in a range that doesn't change.
    public init(_ data: Range<Int>, @AccessibilityRotorContentBuilder content: @escaping (Int) -> Content) {
        self.data = data
        self.content = content
        self.idOf = { $0 }
    }
}

extension Group: AccessibilityRotorContent, _AccessibilityRotorCounting where Content: AccessibilityRotorContent {
    public init(@AccessibilityRotorContentBuilder content: () -> Content) { self.content = content() }

    @MainActor var _rotorEntryCount: Int { _AccessibilityRotorList.count(of: content) }
}

// MARK: Modifiers

extension View {
    /// A custom rotor. TalkBack has no rotors, so the view is unchanged and `entries` is never called.
    public func accessibilityRotor<Content: AccessibilityRotorContent>(
        _ label: Text, @AccessibilityRotorContentBuilder entries: @escaping () -> Content
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<Content: AccessibilityRotorContent>(
        _ label: LocalizedStringResource, @AccessibilityRotorContentBuilder entries: @escaping () -> Content
    ) -> some View { self }

    public func accessibilityRotor<Content: AccessibilityRotorContent>(
        _ labelKey: LocalizedStringKey, @AccessibilityRotorContentBuilder entries: @escaping () -> Content
    ) -> some View { self }

    /// Replaces a system rotor's entries. TalkBack has no rotors: the view is unchanged.
    public func accessibilityRotor<Content: AccessibilityRotorContent>(
        _ systemRotor: AccessibilitySystemRotor, @AccessibilityRotorContentBuilder entries: @escaping () -> Content
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<L: StringProtocol, Content: AccessibilityRotorContent>(
        _ label: L, @AccessibilityRotorContentBuilder entries: @escaping () -> Content
    ) -> some View { self }

    /// A rotor with an entry per model value. TalkBack has no rotors: the view is unchanged.
    public func accessibilityRotor<EntryModel, ID: Hashable>(
        _ rotorLabel: Text, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<EntryModel, ID: Hashable>(
        _ rotorLabelResource: LocalizedStringResource, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>,
        entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    public func accessibilityRotor<EntryModel, ID: Hashable>(
        _ rotorLabelKey: LocalizedStringKey, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>,
        entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    public func accessibilityRotor<EntryModel, ID: Hashable>(
        _ systemRotor: AccessibilitySystemRotor, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>,
        entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<L: StringProtocol, EntryModel, ID: Hashable>(
        _ rotorLabel: L, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    public func accessibilityRotor<EntryModel: Identifiable>(
        _ rotorLabel: Text, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<EntryModel: Identifiable>(
        _ rotorLabelResource: LocalizedStringResource, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    public func accessibilityRotor<EntryModel: Identifiable>(
        _ rotorLabelKey: LocalizedStringKey, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    public func accessibilityRotor<EntryModel: Identifiable>(
        _ systemRotor: AccessibilitySystemRotor, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<L: StringProtocol, EntryModel: Identifiable>(
        _ rotorLabel: L, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>
    ) -> some View { self }

    /// A rotor over ranges of the view's text. TalkBack has no rotors (its reading controls move by character, word
    /// and line): the view is unchanged.
    public func accessibilityRotor(_ label: Text, textRanges: [Range<String.Index>]) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor(_ label: LocalizedStringResource, textRanges: [Range<String.Index>]) -> some View { self }

    public func accessibilityRotor(_ labelKey: LocalizedStringKey, textRanges: [Range<String.Index>]) -> some View { self }

    public func accessibilityRotor(_ systemRotor: AccessibilitySystemRotor, textRanges: [Range<String.Index>]) -> some View { self }

    @_disfavoredOverload
    public func accessibilityRotor<L: StringProtocol>(_ label: L, textRanges: [Range<String.Index>]) -> some View { self }

    /// Marks the view as the target of rotor entries with this id. Nothing goes to it on Android: the view is
    /// unchanged.
    public func accessibilityRotorEntry<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { self }
}
