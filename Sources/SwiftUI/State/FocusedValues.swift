// Focused values: values views publish for commands and other views to read, such as the document being edited.
// Android apps are mostly touched, not driven by a keyboard focus, so a view publishes its values while it is on
// screen; the most recently shown publisher wins when two publish the same key.
import Foundation

/// A key for a value in `FocusedValues`.
public protocol FocusedValueKey {
    associatedtype Value
}

/// The values the views on screen publish with `focusedValue(_:_:)` and `focusedSceneValue(_:_:)`.
public struct FocusedValues: Equatable {
    var storage: [ObjectIdentifier: Any] = [:]
    var version = 0

    init() {}

    /// The value for `key`, or nil when no view publishes one.
    public subscript<Key: FocusedValueKey>(key: Key.Type) -> Key.Value? {
        get { storage[ObjectIdentifier(key)] as? Key.Value }
        set { storage[ObjectIdentifier(key)] = newValue }
    }

    public static func == (lhs: FocusedValues, rhs: FocusedValues) -> Bool {
        lhs.version == rhs.version && Set(lhs.storage.keys) == Set(rhs.storage.keys)
    }
}

/// The publishers on screen and the values they make.
@MainActor final class _FocusedValuesStore {
    static let shared = _FocusedValuesStore()
    static let didChange = Notification.Name("AndroidKit.SwiftUI.FocusedValuesDidChange")

    private var publishers: [(id: ObjectIdentifier, apply: (inout FocusedValues) -> Void)] = []
    private(set) var values = FocusedValues()

    func set(_ id: ObjectIdentifier, _ apply: @escaping (inout FocusedValues) -> Void) {
        if let index = publishers.firstIndex(where: { $0.id == id }) {
            publishers[index].apply = apply
        } else {
            publishers.append((id, apply))
        }
        rebuild()
    }

    func remove(_ id: ObjectIdentifier) {
        guard let index = publishers.firstIndex(where: { $0.id == id }) else { return }
        publishers.remove(at: index)
        rebuild()
    }

    private func rebuild() {
        var next = FocusedValues()
        for publisher in publishers { publisher.apply(&next) }
        next.version = values.version + 1
        values = next
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}

struct _FocusedValueModifier: ViewModifier, _PrimitiveModifier {
    let apply: (inout FocusedValues) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { FocusedValuePublisherNode() }
}

@MainActor final class FocusedValuePublisherNode: ModifierNode<_FocusedValueModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        _FocusedValuesStore.shared.set(ObjectIdentifier(self), modifier.apply)
    }

    override func didUnmount() {
        _FocusedValuesStore.shared.remove(ObjectIdentifier(self))
        super.didUnmount()
    }
}

/// Invalidates a view that reads focused values when they change.
@MainActor final class _FocusedValuesObserver {
    weak var node: ViewNode?
    private var token: NSObjectProtocol?

    init(node: ViewNode) {
        self.node = node
        token = NotificationCenter.default.addObserver(forName: _FocusedValuesStore.didChange, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.node?.invalidate() }
        }
    }

    isolated deinit {
        if let token { NotificationCenter.default.removeObserver(token) }
    }
}

@MainActor private func _observeFocusedValues(in node: ViewNode, key: String) {
    if node.storage[key] is _FocusedValuesObserver { return }
    node.storage[key] = _FocusedValuesObserver(node: node)
}

private struct _FocusedObjectKey<T>: FocusedValueKey { typealias Value = T }

/// Reads a value a view on screen publishes.
@propertyWrapper
public struct FocusedValue<Value>: DynamicProperty, _NodeInstallable {
    let read: @MainActor (FocusedValues) -> Value?

    /// Reads the value at `keyPath`.
    public init(_ keyPath: KeyPath<FocusedValues, Value?>) { read = { $0[keyPath: keyPath] } }

    /// Reads the `@Observable` object of this type a view publishes with `focusedValue(_:)`.
    public init(_ objectType: Value.Type) where Value: AnyObject & Observable {
        read = { $0[_FocusedObjectKey<Value>.self] }
    }

    public var wrappedValue: Value? { MainActor.assumeIsolated { read(_FocusedValuesStore.shared.values) } }

    func _install(in node: ViewNode, key: String) { _observeFocusedValues(in: node, key: key) }
}

/// A binding a view on screen publishes, read and written through.
@propertyWrapper
public struct FocusedBinding<Value>: DynamicProperty, _NodeInstallable {
    let keyPath: KeyPath<FocusedValues, Binding<Value>?>

    public init(_ keyPath: KeyPath<FocusedValues, Binding<Value>?>) { self.keyPath = keyPath }

    private var binding: Binding<Value>? { MainActor.assumeIsolated { _FocusedValuesStore.shared.values[keyPath: keyPath] } }

    public var wrappedValue: Value? {
        get { binding?.wrappedValue }
        nonmutating set { if let newValue { binding?.wrappedValue = newValue } }
    }

    public var projectedValue: Binding<Value?> {
        let keyPath = keyPath
        return Binding(get: { MainActor.assumeIsolated { _FocusedValuesStore.shared.values[keyPath: keyPath]?.wrappedValue } },
                       set: { value in
                           guard let value else { return }
                           MainActor.assumeIsolated { _FocusedValuesStore.shared.values[keyPath: keyPath]?.wrappedValue = value }
                       })
    }

    func _install(in node: ViewNode, key: String) { _observeFocusedValues(in: node, key: key) }
}

/// Reads the observable object of this type a view on screen publishes with `focusedObject(_:)`.
@propertyWrapper
public struct FocusedObject<ObjectType: ObservableObject>: DynamicProperty, _NodeInstallable {
    /// `$object.property` bindings.
    @dynamicMemberLookup @frozen
    public struct Wrapper {
        let object: ObjectType

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            _objectBinding(object, keyPath)
        }
    }

    public init() {}

    public var wrappedValue: ObjectType? { MainActor.assumeIsolated { _FocusedValuesStore.shared.values[_FocusedObjectKey<ObjectType>.self] } }

    public var projectedValue: Wrapper? { wrappedValue.map { Wrapper(object: $0) } }

    func _install(in node: ViewNode, key: String) { _observeFocusedValues(in: node, key: key) }
}

/// Which default focus wins when several apply.
public struct DefaultFocusEvaluationPriority: Sendable {
    let raw: Int
    public static let automatic = DefaultFocusEvaluationPriority(raw: 0)
    public static let userInitiated = DefaultFocusEvaluationPriority(raw: 1)
}

/// The ways a focusable view takes part in focus.
public struct FocusInteractions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let activate = FocusInteractions(rawValue: 1 << 0)
    public static let edit = FocusInteractions(rawValue: 1 << 1)
    public static var automatic: FocusInteractions { [.activate, .edit] }
}

extension View {
    /// Publishes `value` at `keyPath` while this view is on screen.
    public func focusedValue<Value>(_ keyPath: WritableKeyPath<FocusedValues, Value?>, _ value: Value) -> some View {
        modifier(_FocusedValueModifier { $0[keyPath: keyPath] = value })
    }

    /// Publishes `value` at `keyPath` while this view is on screen; nil publishes nothing.
    public func focusedValue<Value>(_ keyPath: WritableKeyPath<FocusedValues, Value?>, _ value: Value?) -> some View {
        modifier(_FocusedValueModifier { if let value { $0[keyPath: keyPath] = value } })
    }

    /// Publishes an `@Observable` object, read with `@FocusedValue(Type.self)`.
    public func focusedValue<T>(_ object: T?) -> some View where T: AnyObject & Observable {
        modifier(_FocusedValueModifier { if let object { $0[_FocusedObjectKey<T>.self] = object } })
    }

    /// Publishes `value` at `keyPath` for the whole screen. Same as `focusedValue(_:_:)` here.
    public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T) -> some View {
        focusedValue(keyPath, value)
    }

    public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T?) -> some View {
        focusedValue(keyPath, value)
    }

    public func focusedSceneValue<T>(_ object: T?) -> some View where T: AnyObject & Observable { focusedValue(object) }

    /// Publishes an observable object, read with `@FocusedObject`.
    public func focusedObject<T>(_ object: T) -> some View where T: ObservableObject {
        modifier(_FocusedValueModifier { $0[_FocusedObjectKey<T>.self] = object })
    }

    public func focusedObject<T>(_ object: T?) -> some View where T: ObservableObject {
        modifier(_FocusedValueModifier { if let object { $0[_FocusedObjectKey<T>.self] = object } })
    }

    public func focusedSceneObject<T>(_ object: T) -> some View where T: ObservableObject { focusedObject(object) }
    public func focusedSceneObject<T>(_ object: T?) -> some View where T: ObservableObject { focusedObject(object) }

    /// Focuses `value` when the view first appears.
    public func defaultFocus<V>(_ binding: FocusState<V>.Binding, _ value: V, priority: DefaultFocusEvaluationPriority = .automatic) -> some View
    where V: Hashable {
        onAppear {
            DispatchQueue.main.async { binding.wrappedValue = value }
        }
    }

    /// Whether the view can take focus, and how. AndroidKit's views take focus as their UIKit views do.
    public func focusable(_ isFocusable: Bool = true, interactions: FocusInteractions) -> some View { focusable(isFocusable) }

    /// Turns off the focus ring. AndroidKit draws none.
    public func focusEffectDisabled(_ disabled: Bool = true) -> some View {
        environment(\.isFocusEffectEnabled, !disabled)
    }
}
