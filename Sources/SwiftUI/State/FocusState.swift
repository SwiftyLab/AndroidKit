// @FocusState and focused(_:): which text field has the keyboard, as state.
import UIKit

/// Whether a view has focus, or which of several does: bind fields to it with `focused(_:)` or
/// `focused(_:equals:)`, and set it to move the keyboard.
@propertyWrapper
public struct FocusState<Value: Hashable>: DynamicProperty {
    let state: State<Value>

    public init() where Value == Bool { state = State(wrappedValue: false) }

    public init<T: Hashable>() where Value == T? { state = State(wrappedValue: nil) }

    public var wrappedValue: Value {
        get { state.wrappedValue }
        nonmutating set { state.wrappedValue = newValue }
    }

    /// A binding to the focus, for `focused(_:)`.
    public struct Binding {
        let base: SwiftUI.Binding<Value>
        public var wrappedValue: Value {
            get { base.wrappedValue }
            nonmutating set { base.wrappedValue = newValue }
        }
        public var projectedValue: Binding { self }
    }

    public var projectedValue: Binding { Binding(base: state.projectedValue) }
}

extension FocusState: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { state._install(in: node, key: key) }
}

/// What a focusable view inside a `focused` modifier reads and writes.
struct FocusLink {
    let isFocused: Bool
    let set: (Bool) -> Void
}

enum _FocusLinkKey: EnvironmentKey { static var defaultValue: FocusLink? { nil } }

extension EnvironmentValues {
    var focusLink: FocusLink? {
        get { self[_FocusLinkKey.self] }
        set { self[_FocusLinkKey.self] = newValue }
    }
}

extension View {
    /// Binds the focus of a field inside to a Boolean.
    public func focused(_ condition: FocusState<Bool>.Binding) -> some View {
        let base = condition.base
        return modifier(_EnvironmentModifier {
            $0.focusLink = FocusLink(isFocused: base.wrappedValue) { focused in
                if base.wrappedValue != focused { base.wrappedValue = focused }
            }
            $0.isFocused = base.wrappedValue
        })
    }

    /// Binds the focus of a field inside to one value of a focus state.
    public func focused<Value: Hashable>(_ binding: FocusState<Value>.Binding, equals value: Value) -> some View {
        let base = binding.base
        return modifier(_EnvironmentModifier {
            let isFocused = base.wrappedValue == value
            $0.focusLink = FocusLink(isFocused: isFocused) { focused in
                if focused, base.wrappedValue != value { base.wrappedValue = value }
                if !focused, base.wrappedValue == value, let none = Optional<Any>.none as? Value { base.wrappedValue = none }
            }
            $0.isFocused = isFocused
        })
    }

    public func focusable(_ isFocusable: Bool = true) -> some View { self }
}
