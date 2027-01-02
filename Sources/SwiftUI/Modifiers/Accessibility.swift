// Accessibility modifiers: set on a UIKit view that wraps the content, one for a run of accessibility modifiers.
import Accessibility
import UIKit

/// Traits that describe an accessibility element.
public struct AccessibilityTraits: SetAlgebra, Sendable {
    var raw: UInt64
    init(raw: UInt64) { self.raw = raw }
    public init() { raw = 0 }

    public static let isButton = AccessibilityTraits(raw: 1 << 0)
    public static let isHeader = AccessibilityTraits(raw: 1 << 1)
    public static let isSelected = AccessibilityTraits(raw: 1 << 2)
    public static let isLink = AccessibilityTraits(raw: 1 << 3)
    public static let isSearchField = AccessibilityTraits(raw: 1 << 4)
    public static let isImage = AccessibilityTraits(raw: 1 << 5)
    public static let playsSound = AccessibilityTraits(raw: 1 << 6)
    public static let isKeyboardKey = AccessibilityTraits(raw: 1 << 7)
    public static let isStaticText = AccessibilityTraits(raw: 1 << 8)
    public static let isSummaryElement = AccessibilityTraits(raw: 1 << 9)
    public static let updatesFrequently = AccessibilityTraits(raw: 1 << 10)
    public static let startsMediaSession = AccessibilityTraits(raw: 1 << 11)
    public static let allowsDirectInteraction = AccessibilityTraits(raw: 1 << 12)
    public static let causesPageTurn = AccessibilityTraits(raw: 1 << 13)
    public static let isModal = AccessibilityTraits(raw: 1 << 14)
    public static let isToggle = AccessibilityTraits(raw: 1 << 15)
    public static let isTabBar = AccessibilityTraits(raw: 1 << 16)

    public func union(_ other: Self) -> Self { Self(raw: raw | other.raw) }
    public func intersection(_ other: Self) -> Self { Self(raw: raw & other.raw) }
    public func symmetricDifference(_ other: Self) -> Self { Self(raw: raw ^ other.raw) }
    public func contains(_ member: Self) -> Bool { raw & member.raw == member.raw && member.raw != 0 }
    @discardableResult public mutating func insert(_ newMember: Self) -> (inserted: Bool, memberAfterInsert: Self) {
        let had = contains(newMember)
        raw |= newMember.raw
        return (!had, newMember)
    }
    @discardableResult public mutating func remove(_ member: Self) -> Self? {
        let had = contains(member)
        raw &= ~member.raw
        return had ? member : nil
    }
    @discardableResult public mutating func update(with newMember: Self) -> Self? { insert(newMember).inserted ? nil : newMember }
    public mutating func formUnion(_ other: Self) { raw |= other.raw }
    public mutating func formIntersection(_ other: Self) { raw &= other.raw }
    public mutating func formSymmetricDifference(_ other: Self) { raw ^= other.raw }

    var uiTraits: UIAccessibilityTraits {
        var traits: UIAccessibilityTraits = []
        let map: [(AccessibilityTraits, UIAccessibilityTraits)] = [
            (.isButton, .button), (.isHeader, .header), (.isSelected, .selected), (.isLink, .link), (.isSearchField, .searchField),
            (.isImage, .image), (.playsSound, .playsSound), (.isKeyboardKey, .keyboardKey), (.isStaticText, .staticText),
            (.isSummaryElement, .summaryElement), (.updatesFrequently, .updatesFrequently), (.startsMediaSession, .startsMediaSession),
            (.allowsDirectInteraction, .allowsDirectInteraction), (.causesPageTurn, .causesPageTurn), (.isToggle, .toggleButton),
            (.isTabBar, .tabBar),
        ]
        for (trait, ui) in map where contains(trait) { traits.insert(ui) }
        return traits
    }
}

/// How an accessibility element made from a view treats the elements inside.
public struct AccessibilityChildBehavior: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case ignore, combine, contain }
    let kind: Kind
    public static let ignore = AccessibilityChildBehavior(kind: .ignore)
    public static let combine = AccessibilityChildBehavior(kind: .combine)
    public static let contain = AccessibilityChildBehavior(kind: .contain)
}

/// Standard accessibility actions.
public struct AccessibilityActionKind: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case `default`, escape, magicTap, delete, showMenu, named(String) }
    let kind: Kind
    init(kind: Kind) { self.kind = kind }
    public static let `default` = AccessibilityActionKind(kind: .default)
    public static let escape = AccessibilityActionKind(kind: .escape)
    public static let magicTap = AccessibilityActionKind(kind: .magicTap)
    public static let delete = AccessibilityActionKind(kind: .delete)
    public static let showMenu = AccessibilityActionKind(kind: .showMenu)
    public init(named name: Text) { kind = .named(name.plainString(in: EnvironmentValues())) }
}

public enum AccessibilityAdjustmentDirection: Sendable { case increment, decrement }

public enum AccessibilityHeadingLevel: UInt, Sendable { case unspecified, h1, h2, h3, h4, h5, h6 }

public struct AccessibilityTextContentType: Sendable {
    let raw: Int
    public static let plain = AccessibilityTextContentType(raw: 0)
    public static let console = AccessibilityTextContentType(raw: 1)
    public static let fileSystem = AccessibilityTextContentType(raw: 2)
    public static let messaging = AccessibilityTextContentType(raw: 3)
    public static let narrative = AccessibilityTextContentType(raw: 4)
    public static let sourceCode = AccessibilityTextContentType(raw: 5)
    public static let spreadsheet = AccessibilityTextContentType(raw: 6)
    public static let wordProcessing = AccessibilityTextContentType(raw: 7)
}

/// What accessibility modifiers set on a view.
struct _AccessibilitySpec {
    var label: String?
    var hint: String?
    var value: String?
    var identifier: String?
    var hidden: Bool?
    var children: AccessibilityChildBehavior?
    var addTraits = AccessibilityTraits()
    var removeTraits = AccessibilityTraits()
    var actions: [(name: String, handler: @MainActor () -> Void)] = []
    var defaultAction: (@MainActor () -> Void)?
    var adjust: (@MainActor (AccessibilityAdjustmentDirection) -> Void)?
    /// `accessibilityCustomContent`, by key id: a later one with the same id replaces the earlier.
    var customContent: [(id: String, label: String, value: String, importance: AXCustomContent.Importance)] = []

    mutating func setCustomContent(id: String, label: String, value: String?, importance: AXCustomContent.Importance) {
        customContent.removeAll { $0.id == id }
        if let value { customContent.append((id, label, value, importance)) }
    }

    var makesElement: Bool {
        if let children { return children.kind != .contain }
        return label != nil || hint != nil || value != nil || !addTraits.isEmpty || defaultAction != nil || adjust != nil
            || !customContent.isEmpty
    }
}

struct _AccessibilityModifier: ViewModifier, _PrimitiveModifier {
    let apply: @MainActor (inout _AccessibilitySpec, EnvironmentValues) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { AccessibilityNode() }
}

/// The UIKit view an accessibility element is made from.
@MainActor final class _AccessibilityView: _SwiftUIContainerView {}

/// A run of accessibility modifiers: the outermost wraps the content in a view with all their settings.
@MainActor final class AccessibilityNode: ModifierNode<_AccessibilityModifier> {
    private let wrapper = _AccessibilityView()

    private var isOuter: Bool { !(parent is AccessibilityNode) }

    /// The settings of this modifier and those directly inside it; outer ones win, as they're applied last.
    private var spec: _AccessibilitySpec {
        var spec = (child as? AccessibilityNode)?.spec ?? _AccessibilitySpec()
        modifier.apply(&spec, environment)
        return spec
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard isOuter else {
            child?.place(in: rect, proposal: proposal, container: container)
            return
        }
        attach(wrapper, to: container, rect: rect)
        host?.resetCursor(for: wrapper)
        child?.place(in: CGRect(origin: .zero, size: rect.size), proposal: proposal, container: wrapper)
        apply(spec)
    }

    private func apply(_ spec: _AccessibilitySpec) {
        let view = wrapper
        view.accessibilityIdentifier = spec.identifier
        view.accessibilityElementsHidden = spec.hidden ?? false
        let element = spec.makesElement && spec.hidden != true
        view.isAccessibilityElement = element
        guard element else {
            view.accessibilityLabel = nil
            view.accessibilityHint = nil
            view.accessibilityValue = nil
            view.accessibilityTraits = []
            view.shouldGroupAccessibilityChildren = spec.children?.kind == .contain
            view.accessibilityCustomActions = nil
            return
        }
        // An element made from a view takes what the views inside would have said.
        let inner = Self.innerElements(of: view)
        var traits = inner.reduce(UIAccessibilityTraits()) { $0.union($1.accessibilityTraits) }
        traits.formUnion(spec.addTraits.uiTraits)
        traits.subtract(spec.removeTraits.uiTraits)
        let innerLabel = inner.compactMap(\.accessibilityLabel).filter { !$0.isEmpty }.joined(separator: ", ")
        view.accessibilityLabel = spec.label ?? (innerLabel.isEmpty ? nil : innerLabel)
        // Android has no rotor for custom content: important content is spoken with the value, the rest with the
        // hint.
        func joined(_ base: String?, _ importance: AXCustomContent.Importance) -> String? {
            let extra = spec.customContent.filter { $0.importance == importance }.map { "\($0.label): \($0.value)" }
            let parts = ([base].compactMap { $0 } + extra).filter { !$0.isEmpty }
            return parts.isEmpty ? base : parts.joined(separator: ", ")
        }
        view.accessibilityHint = joined(spec.hint ?? inner.compactMap(\.accessibilityHint).first, .default)
        view.accessibilityValue = joined(spec.value ?? inner.compactMap(\.accessibilityValue).first, .high)
        view.accessibilityTraits = traits
        view.accessibilityViewIsModal = spec.addTraits.contains(.isModal)
        view.accessibilityCustomActions = spec.actions.isEmpty ? nil : spec.actions.map { action in
            UIAccessibilityCustomAction(name: action.name) { _ in
                MainActor.assumeIsolated { action.handler() }
                return true
            }
        }
        let control = inner.lazy.compactMap { $0 as? UIControl }.first
        if let action = spec.defaultAction {
            view.accessibilityActivateBlock = { MainActor.assumeIsolated { action() }; return true }
        } else if let control {
            view.accessibilityActivateBlock = { [weak control] in
                MainActor.assumeIsolated { control?.sendActions(for: .touchUpInside) }
                return control != nil
            }
        } else {
            view.accessibilityActivateBlock = nil
        }
        if let adjust = spec.adjust {
            view.accessibilityTraits.insert(.adjustable)
            view.accessibilityIncrementBlock = { MainActor.assumeIsolated { adjust(.increment) } }
            view.accessibilityDecrementBlock = { MainActor.assumeIsolated { adjust(.decrement) } }
        } else {
            view.accessibilityIncrementBlock = nil
            view.accessibilityDecrementBlock = nil
        }
    }

    /// The accessibility elements inside `view`, in order.
    private static func innerElements(of view: UIView) -> [UIView] {
        var elements: [UIView] = []
        func visit(_ view: UIView) {
            for subview in view.subviews where !subview.isHidden && !subview.accessibilityElementsHidden {
                if subview is UILabel || subview is UIControl || subview is UIImageView || (subview is _AccessibilityView && subview.isAccessibilityElement) {
                    elements.append(subview)
                } else {
                    visit(subview)
                }
            }
        }
        visit(view)
        return elements
    }

    override func removeViews() { wrapper.removeFromSuperview() }
}

extension View {
    func _accessibility(_ apply: @escaping @MainActor (inout _AccessibilitySpec, EnvironmentValues) -> Void) -> some View {
        modifier(_AccessibilityModifier(apply: apply))
    }

    /// The label VoiceOver reads for this view.
    public func accessibilityLabel(_ label: Text) -> some View { _accessibility { $0.label = label.plainString(in: $1) } }
    public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> some View { accessibilityLabel(Text(labelKey)) }
    @_disfavoredOverload
    public func accessibilityLabel<S: StringProtocol>(_ label: S) -> some View { accessibilityLabel(Text(label)) }
    public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> some View {
        _accessibility { if isEnabled { $0.label = label.plainString(in: $1) } }
    }
    /// The label VoiceOver reads, as the text in a view: `accessibilityLabel { _ in configuration.label }`. The
    /// closure is given the view's own label as a placeholder, which adds nothing here: with no text in the view,
    /// the label is what the views inside say, as without the modifier.
    public func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        let label = content(PlaceholderContentView(content: self))
        return _accessibility { spec, environment in
            if let text = ViewInspection.text(in: label, environment: environment) { spec.label = text }
        }
    }

    /// What happens when the view is activated, read after the label.
    public func accessibilityHint(_ hint: Text) -> some View { _accessibility { $0.hint = hint.plainString(in: $1) } }
    public func accessibilityHint(_ hintKey: LocalizedStringKey) -> some View { accessibilityHint(Text(hintKey)) }
    @_disfavoredOverload
    public func accessibilityHint<S: StringProtocol>(_ hint: S) -> some View { accessibilityHint(Text(hint)) }

    /// The view's current value, for VoiceOver.
    public func accessibilityValue(_ value: Text) -> some View { _accessibility { $0.value = value.plainString(in: $1) } }
    public func accessibilityValue(_ valueKey: LocalizedStringKey) -> some View { accessibilityValue(Text(valueKey)) }
    @_disfavoredOverload
    public func accessibilityValue<S: StringProtocol>(_ value: S) -> some View { accessibilityValue(Text(value)) }

    /// An identifier for UI tests.
    public func accessibilityIdentifier(_ identifier: String) -> some View { _accessibility { spec, _ in spec.identifier = identifier } }
    public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> some View {
        _accessibility { spec, _ in if isEnabled { spec.identifier = identifier } }
    }

    /// Hides the view from VoiceOver.
    public func accessibilityHidden(_ hidden: Bool) -> some View { _accessibility { spec, _ in spec.hidden = hidden } }
    public func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> some View {
        _accessibility { spec, _ in if isEnabled { spec.hidden = hidden } }
    }

    /// Makes the view one accessibility element, or a container of the elements inside.
    public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View {
        _accessibility { spec, _ in spec.children = children }
    }

    public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> some View {
        _accessibility { spec, _ in spec.addTraits.formUnion(traits); spec.removeTraits.subtract(traits) }
    }

    public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> some View {
        _accessibility { spec, _ in spec.removeTraits.formUnion(traits); spec.addTraits.subtract(traits) }
    }

    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> some View { accessibilityAddTraits(.isHeader) }

    /// An action VoiceOver can perform.
    public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ action: @escaping @MainActor () -> Void) -> some View {
        _accessibility { spec, _ in
            switch actionKind.kind {
            case .default: spec.defaultAction = action
            case .named(let name): spec.actions.append((name, action))
            case .escape, .magicTap, .delete, .showMenu: break
            }
        }
    }

    public func accessibilityAction(named name: Text, _ action: @escaping @MainActor () -> Void) -> some View {
        _accessibility { spec, environment in spec.actions.append((name.plainString(in: environment), action)) }
    }

    public func accessibilityAction(named nameKey: LocalizedStringKey, _ action: @escaping @MainActor () -> Void) -> some View {
        accessibilityAction(named: Text(nameKey), action)
    }

    @_disfavoredOverload
    public func accessibilityAction<S: StringProtocol>(named name: S, _ action: @escaping @MainActor () -> Void) -> some View {
        accessibilityAction(named: Text(name), action)
    }

    /// A named action whose name is the label view's text.
    public func accessibilityAction<L: View>(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) -> some View {
        let label = label()
        return _accessibility { spec, environment in
            spec.actions.append((ViewInspection.text(in: label, environment: environment) ?? "", action))
        }
    }

    public func accessibilityAdjustableAction(_ handler: @escaping @MainActor (AccessibilityAdjustmentDirection) -> Void) -> some View {
        _accessibility { spec, _ in spec.adjust = handler }
    }

    /// Named actions made from the buttons in `content`, which isn't shown: each button's label names an action
    /// that runs the button's action. Other views in `content` add nothing.
    public func accessibilityActions<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let content = content()
        return _accessibility { spec, environment in
            for button in ViewInspection.buttons(in: content, environment: environment) {
                spec.actions.append((button.title, button.action))
            }
        }
    }

    /// Named actions in a category. TalkBack has no categories, so they're listed with the others.
    public func accessibilityActions<Content: View>(category: AccessibilityActionCategory, @ViewBuilder _ content: () -> Content) -> some View {
        accessibilityActions(content)
    }

    // MARK: Custom content

    /// Extra information about the element under a label, such as a rating. Android has no rotor for it: content
    /// of `.high` importance is read with the value and the rest with the hint. A nil value removes the key's
    /// content.
    public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContent.Importance = .default) -> some View {
        _accessibility { spec, environment in
            spec.setCustomContent(id: key.id, label: key.label.plainString(in: environment), value: value?.plainString(in: environment), importance: importance)
        }
    }

    public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(key, Text(valueKey), importance: importance)
    }

    @_disfavoredOverload
    public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(key, Text(value), importance: importance)
    }

    public func accessibilityCustomContent(_ label: Text, _ value: Text, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(AccessibilityCustomContentKey(label), value, importance: importance)
    }

    public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(Text(labelKey), value, importance: importance)
    }

    public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(Text(labelKey), Text(valueKey), importance: importance)
    }

    @_disfavoredOverload
    public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(Text(labelKey), Text(value), importance: importance)
    }

    @_disfavoredOverload
    public func accessibilityCustomContent<L: StringProtocol, V: StringProtocol>(_ label: L, _ value: V, importance: AXCustomContent.Importance = .default) -> some View {
        accessibilityCustomContent(Text(label), Text(value), importance: importance)
    }

    // MARK: The older `accessibility(...)` modifiers

    @available(*, deprecated, renamed: "accessibilityLabel(_:)")
    public func accessibility(label: Text) -> some View { accessibilityLabel(label) }
    @available(*, deprecated, renamed: "accessibilityHint(_:)")
    public func accessibility(hint: Text) -> some View { accessibilityHint(hint) }
    @available(*, deprecated, renamed: "accessibilityValue(_:)")
    public func accessibility(value: Text) -> some View { accessibilityValue(value) }
    @available(*, deprecated, renamed: "accessibilityHidden(_:)")
    public func accessibility(hidden: Bool) -> some View { accessibilityHidden(hidden) }
    @available(*, deprecated, renamed: "accessibilityIdentifier(_:)")
    public func accessibility(identifier: String) -> some View { accessibilityIdentifier(identifier) }
    @available(*, deprecated, renamed: "accessibilityAddTraits(_:)")
    public func accessibility(addTraits traits: AccessibilityTraits) -> some View { accessibilityAddTraits(traits) }
    @available(*, deprecated, renamed: "accessibilityRemoveTraits(_:)")
    public func accessibility(removeTraits traits: AccessibilityTraits) -> some View { accessibilityRemoveTraits(traits) }
    @available(*, deprecated, renamed: "accessibilityInputLabels(_:)")
    public func accessibility(inputLabels: [Text]) -> some View { self }
    @available(*, deprecated, renamed: "accessibilitySortPriority(_:)")
    public func accessibility(sortPriority: Double) -> some View { self }
    @available(*, deprecated)
    public func accessibility(selectionIdentifier: AnyHashable) -> some View { self }
    @available(*, deprecated)
    public func accessibility(activationPoint: CGPoint) -> some View { self }
    @available(*, deprecated)
    public func accessibility(activationPoint: UnitPoint) -> some View { self }

    // Settings AndroidKit accepts and doesn't use.
    public func accessibilitySortPriority(_ sortPriority: Double) -> some View { self }
    public func accessibilityShowsLargeContentViewer() -> some View { self }
    public func accessibilityShowsLargeContentViewer<V: View>(@ViewBuilder _ largeContentView: () -> V) -> some View { self }
    public func accessibilityInputLabels(_ inputLabels: [Text]) -> some View { self }
    public func accessibilityInputLabels(_ inputLabels: [LocalizedStringKey]) -> some View { self }
    @_disfavoredOverload
    public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> some View { self }
    public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> some View { self }
    public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> some View { self }
    public func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { self }
    public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { self }
    public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> some View { self }
    public func accessibilityIgnoresInvertColors(_ active: Bool = true) -> some View { self }
    public func accessibilityFocused(_ binding: AccessibilityFocusState<Bool>.Binding) -> some View { self }
    public func accessibilityFocused<V: Hashable>(_ binding: AccessibilityFocusState<V>.Binding, equals value: V) -> some View { self }
    public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> some View { self }
    public func speechSpellsOutCharacters(_ value: Bool = true) -> some View { self }
    public func speechAdjustedPitch(_ value: Double) -> some View { self }
    public func speechAnnouncementsQueued(_ value: Bool = true) -> some View { self }
}

/// Which view has VoiceOver focus. AndroidKit keeps the value but doesn't move focus.
@propertyWrapper
public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {
    @State private var value: Value

    public init() where Value == Bool { _value = State(initialValue: false) }

    public init<T: Hashable>() where Value == T? { _value = State(initialValue: nil) }

    public var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }

    public var projectedValue: Binding { Binding(binding: $value) }

    /// A binding to accessibility focus, for `accessibilityFocused`.
    @propertyWrapper
    public struct Binding {
        let binding: SwiftUI.Binding<Value>
        public var wrappedValue: Value {
            get { binding.wrappedValue }
            nonmutating set { binding.wrappedValue = newValue }
        }
        public var projectedValue: Binding { self }
    }
}

/// The key of a piece of accessibility custom content: its label, and an id that tells pieces with the same label
/// apart.
public struct AccessibilityCustomContentKey: Equatable {
    let label: Text
    let id: String

    public init(_ label: Text, id: String) {
        self.label = label
        self.id = id
    }

    public init(_ labelKey: LocalizedStringKey, id: String) { self.init(Text(labelKey), id: id) }

    /// A key whose id is its label.
    public init(_ labelKey: LocalizedStringKey) {
        let label = Text(labelKey)
        self.init(label, id: label.plainString(in: EnvironmentValues()))
    }

    init(_ label: Text) { self.init(label, id: label.plainString(in: EnvironmentValues())) }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

/// A group of accessibility actions. TalkBack shows every action in one list.
public struct AccessibilityActionCategory: Equatable, Sendable {
    let name: String
    public static let `default` = AccessibilityActionCategory(name: "")
    public static let edit = AccessibilityActionCategory(name: "Edit")
    init(name: String) { self.name = name }
    public init(_ name: Text) { self.name = name.plainString(in: EnvironmentValues()) }
    public init(_ nameKey: LocalizedStringKey) { self.init(Text(nameKey)) }
    @_disfavoredOverload
    public init(_ name: some StringProtocol) { self.name = String(name) }
}

/// The text a view shows, for accessibility labels made from views.
enum _AccessibilityText {
    @MainActor static func of(_ view: any View, in environment: EnvironmentValues) -> String? {
        switch view {
        case let text as Text: return text.plainString(in: environment)
        case let any as AnyView: return of(any.view, in: environment)
        case let content as _ContentProviding: return of(content.anyContent, in: environment)
        default: return nil
        }
    }
}
