// EnvironmentValues and EnvironmentKey: values that flow down from a view to everything inside it.
import UIKit

/// A key for a value in `EnvironmentValues`. Add a computed property to `EnvironmentValues` that reads and writes
/// `self[MyKey.self]`, or declare it with `@Entry`.
public protocol EnvironmentKey {
    associatedtype Value
    /// The value when no view above has set one.
    static var defaultValue: Self.Value { get }
}

/// The values views inherit from the views around them: fonts, colors, the color scheme, size classes, actions
/// such as `dismiss`, and your own keys.
public struct EnvironmentValues: CustomStringConvertible {
    /// Shared until changed, so a view can tell cheaply whether its environment changed.
    final class Storage {
        var values: [ObjectIdentifier: Any]
        var objects: [ObjectIdentifier: AnyObject]
        /// The trait collection this environment makes, once it's asked for.
        var traits: UITraitCollection?
        init(values: [ObjectIdentifier: Any] = [:], objects: [ObjectIdentifier: AnyObject] = [:]) {
            self.values = values
            self.objects = objects
        }
    }

    var storage = Storage()

    public init() {}

    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get { storage.values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set {
            var values = storage.values
            values[ObjectIdentifier(key)] = newValue
            storage = Storage(values: values, objects: storage.objects)
        }
    }

    /// An object put in the environment by its type, with `environment(_:)` or `environmentObject(_:)`.
    subscript(object type: Any.Type) -> AnyObject? {
        get { storage.objects[ObjectIdentifier(type)] }
        set {
            var objects = storage.objects
            objects[ObjectIdentifier(type)] = newValue
            storage = Storage(values: storage.values, objects: objects)
        }
    }

    /// Whether `other` is this environment, unchanged.
    func isIdentical(to other: EnvironmentValues) -> Bool { storage === other.storage }

    /// Whether `other` holds the same values, as far as that can be told: values that can't be compared, such as
    /// closures, count as changed.
    func hasSameValues(as other: EnvironmentValues) -> Bool {
        if storage === other.storage { return true }
        let a = storage, b = other.storage
        guard a.values.count == b.values.count, a.objects.count == b.objects.count else { return false }
        for (key, object) in a.objects where b.objects[key] !== object { return false }
        for (key, value) in a.values {
            guard let other = b.values[key], SameValue.identicalAny(value, other) else { return false }
        }
        return true
    }

    public var description: String { "EnvironmentValues(\(storage.values.count) values)" }
}

/// Reads a value from the view's environment.
///
///     @Environment(\.colorScheme) private var colorScheme
///     @Environment(Model.self) private var model
@propertyWrapper
public struct Environment<Value>: DynamicProperty {
    enum Source {
        case keyPath(KeyPath<EnvironmentValues, Value>)
        case object(Any.Type, optional: Bool)
    }

    final class Link {
        var environment: EnvironmentValues?
    }

    let source: Source
    let link = Link()

    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) { source = .keyPath(keyPath) }

    /// An `@Observable` object put in the environment with `environment(_:)`; missing, it's a fatal error.
    public init(_ objectType: Value.Type) where Value: AnyObject & Observable { source = .object(objectType, optional: false) }

    /// An `@Observable` object put in the environment with `environment(_:)`, or nil.
    public init<T: AnyObject & Observable>(_ objectType: T.Type) where Value == T? { source = .object(objectType, optional: true) }

    public var wrappedValue: Value {
        let environment = link.environment ?? EnvironmentValues()
        switch source {
        case .keyPath(let keyPath):
            return environment[keyPath: keyPath]
        case .object(let type, let optional):
            let object = environment[object: type]
            if optional { return (object as Any?) as! Value }
            guard let value = object as? Value else {
                fatalError("No \(type) in the environment: put one there with .environment(_:)")
            }
            return value
        }
    }
}

extension Environment: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { link.environment = node.environment }
}

extension Environment: @unchecked Sendable where Value: Sendable {}

nonisolated extension View {
    /// Sets an environment value for this view and the views inside it.
    public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View {
        transformEnvironment(keyPath) { $0 = value }
    }

    /// Changes an environment value for this view and the views inside it.
    public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View {
        modifier(_EnvironmentModifier { transform(&$0[keyPath: keyPath]) })
    }

    /// Puts an `@Observable` object in the environment, for `@Environment(Type.self)` below.
    public func environment<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(_EnvironmentModifier { $0[object: T.self] = object })
    }

    /// Puts an `ObservableObject` in the environment, for `@EnvironmentObject` below.
    public func environmentObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(_EnvironmentModifier { $0[object: T.self] = object })
    }
}

extension ViewModifier {
    /// This modifier, with an environment value set for the views it modifies.
    public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some ViewModifier {
        concat(_EnvironmentModifier { $0[keyPath: keyPath] = value })
    }
}

/// Changes the environment of the views inside.
struct _EnvironmentModifier: ViewModifier, _PrimitiveModifier {
    let transform: (inout EnvironmentValues) -> Void
    typealias Body = Never

    func makeNode() -> ViewNode { EnvironmentModifierNode() }
}
