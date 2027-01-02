// @State: a value a view owns, kept by the view's node across updates.

/// Where a `@State` value lives once its view is shown: its node keeps this across updates of the view.
final class StateLocation<Value>: @unchecked Sendable {
    var value: Value
    weak var node: ViewNode?

    init(_ value: Value) { self.value = value }

    func set(_ newValue: Value, transaction: Transaction = Transaction()) {
        // As on iOS, writing a value equal to the one there doesn't update the view.
        let unchanged = SameValue.equal(value, newValue)
        value = newValue
        guard !unchanged else { return }
        let node = node
        Graph.onMain { node?.invalidate() }
    }
}

/// Shared by the copies of one `State`: the location it reads and writes, once it has one.
final class StateLink<Value>: @unchecked Sendable {
    var location: StateLocation<Value>?
}

/// A value a view owns. The view's node keeps it while the view is shown, and changing it updates the view.
///
/// The initial value is used only the first time the view appears; later values the parent passes are ignored.
@propertyWrapper
public struct State<Value>: DynamicProperty {
    let initialValue: Value
    let link = StateLink<Value>()

    public init(wrappedValue value: Value) { initialValue = value }

    public init(initialValue value: Value) { initialValue = value }

    var location: StateLocation<Value> {
        if let location = link.location { return location }
        let location = StateLocation(initialValue)
        link.location = location
        return location
    }

    public var wrappedValue: Value {
        get { link.location?.value ?? initialValue }
        nonmutating set { location.set(newValue) }
    }

    /// A binding to the value.
    public var projectedValue: Binding<Value> {
        let location = location
        return Binding(get: { location.value }, set: { location.set($0, transaction: $1) })
    }
}

extension State where Value: ExpressibleByNilLiteral {
    public init() { self.init(wrappedValue: nil) }
}

extension State: _NodeInstallable {
    func _install(in node: ViewNode, key: String) {
        if let stored = node.storage[key] as? StateLocation<Value> {
            link.location = stored
        } else {
            let location = location
            location.node = node
            node.storage[key] = location
        }
    }
}

extension State: @unchecked Sendable where Value: Sendable {}
