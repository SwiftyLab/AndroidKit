// Tab, TabSection and the TabContent builder: the tabs of a `TabView` written as `Tab` values. Each tab content
// resolves to a list of entries (content, label, value, badge, state), which `TabContentBuilder.Content` turns
// into the tagged, labelled views the tab bar controller of `TabView` shows.
import UIKit

/// The tabs of a `TabView`: `Tab`s, sections of them, `ForEach` over them, or a type of your own whose `body` is
/// made of them.
@MainActor @preconcurrency
public protocol TabContent<TabValue> {
    /// The tab content this content is made of.
    associatedtype Body: TabContent

    /// The type of value that selects these tabs.
    associatedtype TabValue: Hashable = Body.TabValue

    /// The tabs this content is made of.
    @TabContentBuilder<TabValue> @MainActor @preconcurrency var body: Body { get }
}

extension Never: TabContent {
    public typealias TabValue = Never
}

/// Tab content that resolves its tabs itself: its `body` is never called.
extension TabContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

// MARK: - Entries

/// A tab's state that the tab bar item shows, besides its title, image and badge.
struct _TabMetadata {
    var isDisabled = false
    var accessibilityLabel: String?
    var accessibilityIdentifier: String?
    var accessibilityHint: String?
    var accessibilityValue: String?
}

/// One tab of a tab content, resolved.
struct _TabEntry {
    var content: AnyView
    var label: AnyView
    var value: AnyHashable?
    var badge: String?
    var isHidden = false
    var metadata = _TabMetadata()
}

/// A tab content that knows its entries itself, instead of through its `body`.
protocol _TabContentEntries {
    @MainActor func _tabEntries() -> [_TabEntry]
}

/// The tabs `content` is made of, in order.
@MainActor func _tabEntries<T: TabContent>(of content: T) -> [_TabEntry] {
    if let entries = content as? any _TabContentEntries { return entries._tabEntries() }
    return _tabEntries(of: content.body)
}

enum _TabMetadataKey: LayoutValueKey { static let defaultValue: _TabMetadata? = nil }

extension ViewNode {
    var tabMetadata: _TabMetadata? { (layoutValue(ObjectIdentifier(_TabMetadataKey.self)) as? _TabMetadata?) ?? nil }
}

/// Tab content made from a list of entries: what the builder and the modifiers return.
nonisolated struct _ResolvedTabContent<TabValue: Hashable>: TabContent, _TabContentEntries {
    let entries: @MainActor () -> [_TabEntry]
    var body: _ResolvedTabContent<TabValue> { return self }
    @MainActor func _tabEntries() -> [_TabEntry] { entries() }
}

// MARK: - Builder

/// Builds tab content from `Tab`s, `if`, `switch` and `ForEach` in a closure.
@resultBuilder
public struct TabContentBuilder<TabValue: Hashable> {
    /// The tabs of a `TabView`, as a view.
    public struct Content<C: TabContent>: View {
        let content: C

        nonisolated init(content: C) { self.content = content }

        public var body: some View { _TabEntryViews(entries: _tabEntries(of: content).filter { !$0.isHidden }) }
    }

    public static func buildExpression(_ content: some TabContent<TabValue>) -> some TabContent<TabValue> { content }

    public static func buildBlock(_ content: some TabContent<TabValue>) -> some TabContent<TabValue> { content }

    public static func buildBlock<C0: TabContent, C1: TabContent>(_ c0: C0, _ c1: C1) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue {
        _ResolvedTabContent<TabValue> { _tabEntries(of: c0) + _tabEntries(of: c1) }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue {
        _ResolvedTabContent<TabValue> { _tabEntries(of: c0) + _tabEntries(of: c1) + _tabEntries(of: c2) }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue {
        _ResolvedTabContent<TabValue> { _tabEntries(of: c0) + _tabEntries(of: c1) + _tabEntries(of: c2) + _tabEntries(of: c3) }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue {
        _ResolvedTabContent<TabValue> { _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4)]) }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue {
        _ResolvedTabContent<TabValue> {
            _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4), _tabEntries(of: c5)])
        }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue {
        _ResolvedTabContent<TabValue> {
            _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4), _tabEntries(of: c5),
                   _tabEntries(of: c6)])
        }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent,
                                  C7: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue {
        _ResolvedTabContent<TabValue> {
            _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4), _tabEntries(of: c5),
                   _tabEntries(of: c6), _tabEntries(of: c7)])
        }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent,
                                  C7: TabContent, C8: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue,
          C7.TabValue == C8.TabValue {
        _ResolvedTabContent<TabValue> {
            _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4), _tabEntries(of: c5),
                   _tabEntries(of: c6), _tabEntries(of: c7), _tabEntries(of: c8)])
        }
    }

    public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent,
                                  C7: TabContent, C8: TabContent, C9: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9
    ) -> some TabContent<TabValue>
    where TabValue == C0.TabValue, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue,
          C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue,
          C7.TabValue == C8.TabValue, C8.TabValue == C9.TabValue {
        _ResolvedTabContent<TabValue> {
            _join([_tabEntries(of: c0), _tabEntries(of: c1), _tabEntries(of: c2), _tabEntries(of: c3), _tabEntries(of: c4), _tabEntries(of: c5),
                   _tabEntries(of: c6), _tabEntries(of: c7), _tabEntries(of: c8), _tabEntries(of: c9)])
        }
    }

    public static func buildIf(_ content: (some TabContent<TabValue>)?) -> (some TabContent<TabValue>)? { content }

    public static func buildEither<T: TabContent, F: TabContent>(first: T) -> _ConditionalContent<T, F>
    where TabValue == T.TabValue, T.TabValue == F.TabValue {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TabContent, F: TabContent>(second: F) -> _ConditionalContent<T, F>
    where TabValue == T.TabValue, T.TabValue == F.TabValue {
        _ConditionalContent(storage: .falseContent(second))
    }

    public static func buildLimitedAvailability<T: TabContent>(_ content: T) -> AnyTabContent<T.TabValue> { AnyTabContent(content) }

    static func _join(_ parts: [[_TabEntry]]) -> [_TabEntry] { parts.flatMap { $0 } }
}

/// The tagged, labelled views of a tab view's entries.
struct _TabEntryViews: View {
    let entries: [_TabEntry]

    var body: some View {
        ForEach(entries.indices, id: \.self) { index in
            let entry = entries[index]
            entry.content
                .tabItem { entry.label }
                .modifier(_LayoutValueModifier(key: ObjectIdentifier(_TagKey.self), value: entry.value as AnyHashable?))
                .modifier(_LayoutValueModifier(key: ObjectIdentifier(_BadgeKey.self), value: entry.badge as String?))
                .modifier(_LayoutValueModifier(key: ObjectIdentifier(_TabMetadataKey.self), value: entry.metadata as _TabMetadata?))
        }
    }
}

extension TabView {
    /// A tab view of `Tab`s, whose selected tab is the one with the value `selection` holds.
    public init<C: TabContent>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C)
    where Content == TabContentBuilder<SelectionValue>.Content<C> {
        self.init(selection: selection as Binding<SelectionValue>?, content: { TabContentBuilder<SelectionValue>.Content(content: content()) })
    }

    /// A tab view of `Tab`s without values, which tracks its selected tab itself.
    public init<C: TabContent>(@TabContentBuilder<Never> content: () -> C)
    where SelectionValue == Never, Content == TabContentBuilder<Never>.Content<C> {
        self.init(selection: nil, content: { TabContentBuilder<Never>.Content(content: content()) })
    }
}

// MARK: - Tab

/// A tab role: what kind of tab this is. A search tab is shown like the others on Android's tab bar.
public struct TabRole: Hashable, Sendable {
    let raw: Int
    /// The tab that searches the app.
    public static var search: TabRole { TabRole(raw: 1) }
    /// A tab shown more prominently than the others. AndroidKit shows it like the others.
    public static var prominent: TabRole { TabRole(raw: 2) }
}

/// The label of a tab made from a title and an image.
nonisolated public struct DefaultTabLabel: View {
    let title: Text
    let image: Image?

    public var body: some View {
        Label { title } icon: { image }
    }
}

extension DefaultTabLabel: _ContentProviding {
    var anyContent: any View { TupleView((title, image), children: [title] + (image.map { [$0] } ?? [])) }
}

/// A tab of a `TabView`: its content, and the title and image, or label, of its tab bar item.
nonisolated public struct Tab<Value: Hashable, Content: View, Label: View>: TabContent, _TabContentEntries {
    let value: Value?
    let content: Content
    let label: Label
    let role: TabRole?

    public typealias TabValue = Value

    public typealias Body = Tab<Value, Content, Label>
    public var body: Tab<Value, Content, Label> { return self }

    @MainActor func _tabEntries() -> [_TabEntry] {
        [_TabEntry(content: AnyView(content), label: AnyView(label), value: value.map { AnyHashable($0) })]
    }
}

extension Tab where Value: Hashable, Content: View, Label: View {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: nil)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: nil)
    }

    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: nil)
    }

    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: nil)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: role)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: role)
    }

    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: String, value: T, role: TabRole?, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, role: TabRole?,
                                         @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: role)
    }

    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, role: TabRole?, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: role)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)), role: nil)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: nil)
    }

    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, systemImage: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)),
                  role: nil)
    }

    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: nil)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, role: TabRole?,
                            @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)), role: role)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: role)
    }

    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, systemImage: String, value: T, role: TabRole?,
                                         @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, role: TabRole?,
                                         @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)),
                  role: role)
    }

    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, role: TabRole?,
                                                            @ContentBuilder content: () -> Content)
    where Value == T?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: role)
    }

    /// A tab with no tab bar title or image.
    nonisolated public init(value: Value, @ContentBuilder content: () -> Content) where Label == EmptyView {
        self.init(value: value, content: content(), label: EmptyView(), role: nil)
    }

    nonisolated public init<V: Hashable>(value: V, @ContentBuilder content: () -> Content) where Value == V?, Label == EmptyView {
        self.init(value: .some(value), content: content(), label: EmptyView(), role: nil)
    }

    nonisolated public init(value: Value, @ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label) {
        self.init(value: value, content: content(), label: label(), role: nil)
    }

    nonisolated public init<V: Hashable>(value: V, @ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label) where Value == V? {
        self.init(value: .some(value), content: content(), label: label(), role: nil)
    }

    /// A tab whose role gives it its title and image: Search, with a magnifying glass, for `.search`.
    nonisolated public init(value: Value, role: TabRole?, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(role: role), role: role)
    }

    nonisolated public init<V: Hashable>(value: V, role: TabRole?, @ContentBuilder content: () -> Content) where Value == V?, Label == DefaultTabLabel {
        self.init(value: .some(value), content: content(), label: DefaultTabLabel(role: role), role: role)
    }

    nonisolated public init(value: Value, role: TabRole?, @ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label) {
        self.init(value: value, content: content(), label: label(), role: role)
    }

    nonisolated public init<V: Hashable>(value: V, role: TabRole?, @ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label)
    where Value == V? {
        self.init(value: .some(value), content: content(), label: label(), role: role)
    }
}

extension Tab where Value == Never, Content: View, Label: View {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: nil)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, image: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: nil)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, role: TabRole?, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(image)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(image)), role: role)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, image: String, role: TabRole?, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(image)), role: role)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: nil)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)), role: nil)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: nil)
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)), role: role)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(titleResource), image: Image(systemName: systemImage)), role: role)
    }

    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: TabRole?, @ContentBuilder content: () -> Content)
    where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)), role: role)
    }

    nonisolated public init(@ContentBuilder content: () -> Content) where Label == EmptyView {
        self.init(value: nil, content: content(), label: EmptyView(), role: nil)
    }

    nonisolated public init(@ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label) {
        self.init(value: nil, content: content(), label: label(), role: nil)
    }

    nonisolated public init(role: TabRole?, @ContentBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(role: role), role: role)
    }

    nonisolated public init(role: TabRole?, @ContentBuilder content: () -> Content, @ContentBuilder label: () -> Label) {
        self.init(value: nil, content: content(), label: label(), role: role)
    }
}

extension DefaultTabLabel {
    /// The label a role gives a tab: Search and a magnifying glass for the search role.
    nonisolated init(role: TabRole?) {
        if role == .search {
            self.init(title: Text("Search"), image: Image(systemName: "magnifyingglass"))
        } else {
            self.init(title: Text(verbatim: ""), image: nil)
        }
    }
}

// MARK: - Sections, groups, loops

/// Tabs under a header. On a phone's tab bar, AndroidKit shows a section's tabs in the bar with the others, and
/// doesn't show the header, which iOS shows in the sidebar of the sidebar-adaptable style.
nonisolated public struct TabSection<Header: View, Content: TabContent, Footer: View, SelectionValue: Hashable>: TabContent, _TabContentEntries
where SelectionValue == Content.TabValue {
    let header: Header
    let content: Content
    let footer: Footer

    public typealias TabValue = Content.TabValue

    public typealias Body = TabSection<Header, Content, Footer, SelectionValue>
    public var body: TabSection<Header, Content, Footer, SelectionValue> { return self }

    @MainActor func _tabEntries() -> [_TabEntry] { SwiftUI._tabEntries(of: content) }
}

extension TabSection where Content: TabContent, SelectionValue: Hashable {
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, @TabContentBuilder<SelectionValue> content: () -> Content)
    where Header == Text, Footer == EmptyView {
        self.init(header: Text(titleResource), content: content(), footer: EmptyView())
    }

    @_disfavoredOverload
    nonisolated public init<V: Hashable>(_ titleResource: LocalizedStringResource, @TabContentBuilder<V?> content: () -> Content)
    where Header == Text, Footer == EmptyView, SelectionValue == V? {
        self.init(header: Text(titleResource), content: content(), footer: EmptyView())
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, @TabContentBuilder<SelectionValue> content: () -> Content) where Header == Text, Footer == EmptyView {
        self.init(header: Text(titleKey), content: content(), footer: EmptyView())
    }

    nonisolated public init<S: StringProtocol>(_ title: S, @TabContentBuilder<SelectionValue> content: () -> Content) where Header == Text, Footer == EmptyView {
        self.init(header: Text(title), content: content(), footer: EmptyView())
    }

    nonisolated public init<V: Hashable, S: StringProtocol>(_ title: S, @TabContentBuilder<V?> content: () -> Content)
    where Header == Text, Footer == EmptyView, SelectionValue == V? {
        self.init(header: Text(title), content: content(), footer: EmptyView())
    }

    nonisolated public init<V: Hashable>(_ titleKey: LocalizedStringKey, @TabContentBuilder<V?> content: () -> Content)
    where Header == Text, Footer == EmptyView, SelectionValue == V? {
        self.init(header: Text(titleKey), content: content(), footer: EmptyView())
    }

    nonisolated public init(@TabContentBuilder<SelectionValue> content: () -> Content) where Header == EmptyView, Footer == EmptyView {
        self.init(header: EmptyView(), content: content(), footer: EmptyView())
    }

    nonisolated public init<V: Hashable>(@TabContentBuilder<V?> content: () -> Content) where Header == EmptyView, Footer == EmptyView, SelectionValue == V? {
        self.init(header: EmptyView(), content: content(), footer: EmptyView())
    }

    nonisolated public init(@TabContentBuilder<SelectionValue> content: () -> Content, @ContentBuilder header: () -> Header) where Footer == EmptyView {
        self.init(header: header(), content: content(), footer: EmptyView())
    }

    nonisolated public init<V: Hashable>(@TabContentBuilder<V?> content: () -> Content, @ContentBuilder header: () -> Header)
    where Footer == EmptyView, SelectionValue == V? {
        self.init(header: header(), content: content(), footer: EmptyView())
    }
}

/// Any tab content, with its type hidden.
nonisolated public struct AnyTabContent<SelectionValue: Hashable>: TabContent, _TabContentEntries {
    let entries: @MainActor () -> [_TabEntry]

    public typealias TabValue = SelectionValue

    public init<T: TabContent>(_ tabContent: T) where SelectionValue == T.TabValue {
        entries = { SwiftUI._tabEntries(of: tabContent) }
    }

    public typealias Body = AnyTabContent<SelectionValue>
    public var body: AnyTabContent<SelectionValue> { return self }

    @MainActor func _tabEntries() -> [_TabEntry] { entries() }
}

extension Group: TabContent, _TabContentEntries where Content: TabContent {
    public typealias TabValue = Content.TabValue

    nonisolated public init<V>(@TabContentBuilder<V> content: () -> Content) where V == Content.TabValue {
        self.content = content()
    }

    nonisolated public init<V: Hashable>(@TabContentBuilder<V?> content: () -> Content) where Content.TabValue == V? {
        self.content = content()
    }

    @MainActor func _tabEntries() -> [_TabEntry] { SwiftUI._tabEntries(of: content) }
}

extension Optional: TabContent, _TabContentEntries where Wrapped: TabContent {
    public typealias TabValue = Wrapped.TabValue

    @MainActor func _tabEntries() -> [_TabEntry] { map { SwiftUI._tabEntries(of: $0) } ?? [] }
}

extension _ConditionalContent: TabContent, _TabContentEntries
where TrueContent: TabContent, FalseContent: TabContent, TrueContent.TabValue == FalseContent.TabValue {
    public typealias TabValue = TrueContent.TabValue

    @MainActor func _tabEntries() -> [_TabEntry] {
        switch storage {
        case .trueContent(let content): SwiftUI._tabEntries(of: content)
        case .falseContent(let content): SwiftUI._tabEntries(of: content)
        }
    }
}

extension ForEach: TabContent, _TabContentEntries where Content: TabContent {
    public typealias TabValue = Content.TabValue

    nonisolated public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content)
    where V == Content.TabValue {
        self.data = data
        self.content = content
        self.idOf = { $0[keyPath: id] }
    }

    nonisolated public init<V: Hashable>(_ data: Data, id: KeyPath<Data.Element, ID>, @TabContentBuilder<V?> content: @escaping (Data.Element) -> Content)
    where Content.TabValue == V? {
        self.data = data
        self.content = content
        self.idOf = { $0[keyPath: id] }
    }

    nonisolated public init<V>(_ data: Data, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content)
    where ID == Data.Element.ID, V == Content.TabValue, Data.Element: Identifiable {
        self.data = data
        self.content = content
        self.idOf = { $0.id }
    }

    nonisolated public init<V: Hashable>(_ data: Data, @TabContentBuilder<V?> content: @escaping (Data.Element) -> Content)
    where ID == Data.Element.ID, Content.TabValue == V?, Data.Element: Identifiable {
        self.data = data
        self.content = content
        self.idOf = { $0.id }
    }

    nonisolated public init<V>(_ data: Range<Int>, @TabContentBuilder<V> content: @escaping (Int) -> Content)
    where Data == Range<Int>, ID == Int, V == Content.TabValue {
        self.data = data
        self.content = content
        self.idOf = { $0 }
    }

    nonisolated public init<V: Hashable>(_ data: Range<Int>, @TabContentBuilder<V?> content: @escaping (Int) -> Content)
    where Data == Range<Int>, ID == Int, Content.TabValue == V? {
        self.data = data
        self.content = content
        self.idOf = { $0 }
    }

    @MainActor func _tabEntries() -> [_TabEntry] { data.flatMap { SwiftUI._tabEntries(of: content($0)) } }
}

// MARK: - Modifiers

/// Tab content with a change made to each of its tabs.
nonisolated struct _ModifiedTabContent<Base: TabContent>: TabContent, _TabContentEntries {
    let base: Base
    let change: @MainActor (inout _TabEntry) -> Void

    typealias TabValue = Base.TabValue

    var body: _ModifiedTabContent<Base> { return self }

    @MainActor func _tabEntries() -> [_TabEntry] {
        SwiftUI._tabEntries(of: base).map { entry in
            var entry = entry
            change(&entry)
            return entry
        }
    }
}

/// The tab placements on a phone's tab bar: everything but the sidebar of iPad's adaptable style.
public struct AdaptableTabBarPlacement: Hashable, Sendable {
    let raw: Int
    /// Wherever the tab view shows its tabs.
    public static var automatic: AdaptableTabBarPlacement { AdaptableTabBarPlacement(raw: 0) }
    /// The tab bar.
    public static var tabBar: AdaptableTabBarPlacement { AdaptableTabBarPlacement(raw: 1) }
    /// The sidebar, which AndroidKit's tab view doesn't have.
    public static var sidebar: AdaptableTabBarPlacement { AdaptableTabBarPlacement(raw: 2) }
}

/// Whether the user can customize a tab: AndroidKit's tab bar can't be customized.
public struct TabCustomizationBehavior: Equatable, Sendable {
    let raw: Int
    public static var automatic: TabCustomizationBehavior { TabCustomizationBehavior(raw: 0) }
    public static var reorderable: TabCustomizationBehavior { TabCustomizationBehavior(raw: 1) }
    public static var disabled: TabCustomizationBehavior { TabCustomizationBehavior(raw: 2) }
}

/// Where a tab goes in a customizable tab bar.
public struct TabPlacement: Hashable, Sendable {
    let raw: Int
    public static var automatic: TabPlacement { TabPlacement(raw: 0) }
    public static var pinned: TabPlacement { TabPlacement(raw: 1) }
    public static var sidebarOnly: TabPlacement { TabPlacement(raw: 2) }
}

/// Whether a tab section starts expanded in a sidebar.
public struct TabSectionExpansion: Hashable, Sendable {
    let raw: Int
    public static var automatic: TabSectionExpansion { TabSectionExpansion(raw: 0) }
    public static var expanded: TabSectionExpansion { TabSectionExpansion(raw: 1) }
    public static var collapsed: TabSectionExpansion { TabSectionExpansion(raw: 2) }
}

extension TabContent {
    nonisolated func _changingTabs(_ change: @escaping @MainActor (inout _TabEntry) -> Void) -> _ModifiedTabContent<Self> {
        _ModifiedTabContent(base: self, change: change)
    }

    /// A number on the tab's tab bar item; zero shows none.
    nonisolated public func badge(_ count: Int) -> some TabContent<Self.TabValue> {
        _changingTabs { $0.badge = count == 0 ? nil : String(count) }
    }

    nonisolated public func badge(_ label: Text?) -> some TabContent<Self.TabValue> {
        _changingTabs { $0.badge = label?.plainString(in: EnvironmentValues()) }
    }

    nonisolated public func badge(_ key: LocalizedStringKey) -> some TabContent<Self.TabValue> { badge(Text(key)) }

    @_disfavoredOverload
    nonisolated public func badge(_ resource: LocalizedStringResource) -> some TabContent<Self.TabValue> { badge(Text(resource)) }

    @_disfavoredOverload
    nonisolated public func badge<S: StringProtocol>(_ label: S) -> some TabContent<Self.TabValue> {
        let label = String(label)
        return _changingTabs { $0.badge = label }
    }

    /// Hides the tab from the tab bar.
    nonisolated public func hidden(_ hidden: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { if hidden { $0.isHidden = true } }
    }

    /// Whether the tab can be selected.
    nonisolated public func disabled(_ disabled: Bool) -> some TabContent<Self.TabValue> {
        _changingTabs { if disabled { $0.metadata.isDisabled = true } }
    }

    /// Hides the tab from the tab bar for `.tabBar` or `.automatic`; `.sidebar` doesn't apply to AndroidKit's tab
    /// view.
    nonisolated public func defaultVisibility(_ visibility: Visibility, for placements: AdaptableTabBarPlacement...) -> some TabContent<Self.TabValue> {
        let applies = placements.isEmpty || placements.contains(.tabBar) || placements.contains(.automatic)
        return _changingTabs { if applies, visibility == .hidden { $0.isHidden = true } }
    }

    /// A popover for the tab, shown as a sheet over its content, as iOS shows popovers on a phone.
    nonisolated public func popover<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                                   arrowEdge: Edge? = nil, @ContentBuilder content: @escaping () -> Content) -> some TabContent<Self.TabValue> {
        _changingTabs { entry in
            entry.content = AnyView(entry.content.popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content))
        }
    }

    nonisolated public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                                                       arrowEdge: Edge? = nil,
                                                                       @ContentBuilder content: @escaping (Item) -> Content) -> some TabContent<Self.TabValue> {
        _changingTabs { entry in
            entry.content = AnyView(entry.content.popover(item: item, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content))
        }
    }

    // The tab bar of a phone has no customization, sidebar, tooltips, context menus or drop targets on its items:
    // these keep the tabs as they are, as iOS does on iPhone.

    nonisolated public func customizationBehavior(_ behavior: TabCustomizationBehavior, for placements: AdaptableTabBarPlacement...) -> some TabContent<Self.TabValue> {
        _changingTabs { _ in }
    }

    nonisolated public func customizationID(_ id: String) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func defaultSectionExpansion(_ expansion: TabSectionExpansion) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func tabPlacement(_ placement: TabPlacement) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func springLoadingBehavior(_ behavior: SpringLoadingBehavior) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func sectionActions<Content: View>(@ContentBuilder content: () -> Content) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func help(_ text: Text) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func help(_ textKey: LocalizedStringKey) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    @_disfavoredOverload
    nonisolated public func help(_ textResource: LocalizedStringResource) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    @_disfavoredOverload
    nonisolated public func help<S: StringProtocol>(_ text: S) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func contextMenu<M: View>(@ContentBuilder menuItems: () -> M) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true,
                                                  @ContentBuilder content: () -> T) -> some TabContent<Self.TabValue> {
        _changingTabs { _ in }
    }

    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T]) -> Void) -> some TabContent<Self.TabValue> {
        _changingTabs { _ in }
    }

    // MARK: Accessibility of the tab bar item

    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { if isEnabled { $0.metadata.accessibilityLabel = label.plainString(in: EnvironmentValues()) } }
    }

    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityLabel(Text(labelKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityLabel(Text(label), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityLabel(Text(label), isEnabled: isEnabled)
    }

    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { if isEnabled { $0.metadata.accessibilityHint = hint.plainString(in: EnvironmentValues()) } }
    }

    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityHint(Text(hintKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityHint(_ hint: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityHint(Text(hint), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityHint(Text(hint), isEnabled: isEnabled)
    }

    nonisolated public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { if isEnabled { $0.metadata.accessibilityValue = valueDescription.plainString(in: EnvironmentValues()) } }
    }

    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityValue(Text(valueKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityValue(Text(valueResource), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityValue(Text(value), isEnabled: isEnabled)
    }

    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { if isEnabled { $0.metadata.accessibilityIdentifier = identifier } }
    }

    /// Voice Control's names for the tab: Android has no Voice Control input labels, so these change nothing.
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool = true) -> some TabContent<Self.TabValue> { _changingTabs { _ in } }

    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { _ in }
    }

    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        _changingTabs { _ in }
    }
}
