// onAppear, onDisappear, task, onChange and onReceive.
import Combine
import UIKit

struct _LifecycleModifier: ViewModifier, _PrimitiveModifier {
    var onAppear: (@MainActor () -> Void)?
    var onDisappear: (@MainActor () -> Void)?
    typealias Body = Never
    func makeNode() -> ViewNode { LifecycleNode() }
}

/// Runs its actions when the view is first shown (after the layout that places it) and when it's removed.
@MainActor final class LifecycleNode: ModifierNode<_LifecycleModifier> {
    override var isTransparent: Bool { true }
    private var appeared = false

    override func didUpdateContent() {
        guard !appeared else { return }
        appeared = true
        host?.afterLayout { [weak self] in
            guard let self, self.isMounted else { return }
            self.modifier.onAppear?()
        }
    }

    override func didUnmount() {
        if appeared { modifier.onDisappear?() }
    }
}

extension View {
    /// Runs `action` when the view appears. AndroidKit runs it when the view is first added, including views in a
    /// scroll view that aren't scrolled into view yet.
    public func onAppear(perform action: (@MainActor () -> Void)? = nil) -> some View {
        modifier(_LifecycleModifier(onAppear: action))
    }

    /// Runs `action` when the view is removed.
    public func onDisappear(perform action: (@MainActor () -> Void)? = nil) -> some View {
        modifier(_LifecycleModifier(onDisappear: action))
    }
}

/// Task priorities for `task(priority:_:)`.
struct _TaskModifier: ViewModifier, _PrimitiveModifier {
    let id: AnyHashable?
    let priority: TaskPriority
    let action: @Sendable () async -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { TaskNode() }
}

@MainActor final class TaskNode: ModifierNode<_TaskModifier> {
    override var isTransparent: Bool { true }
    private var task: Task<Void, Never>?
    private var id: AnyHashable??

    override func didUpdateContent() {
        let id = modifier.id
        if let current = self.id, current == id { return }
        let restarting = self.id != nil
        self.id = .some(id)
        let start = { [weak self] in
            guard let self, self.isMounted else { return }
            self.task?.cancel()
            let action = self.modifier.action
            self.task = Task(priority: self.modifier.priority) { @MainActor in await action() }
        }
        if restarting { start() } else { host?.afterLayout(start) }
    }

    override func didUnmount() {
        task?.cancel()
        task = nil
    }
}

extension View {
    /// Runs `action` in a task when the view appears, and cancels it when the view goes. An action written where
    /// the main actor is (a view's `body`) runs on it, so it can use the view's state without hopping.
    public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(_TaskModifier(id: nil, priority: priority, action: action))
    }

    /// Runs `action` in a task when the view appears and again, cancelling the last, whenever `id` changes.
    public func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(_TaskModifier(id: AnyHashable(EquatableBox(value)), priority: priority, action: action))
    }
}

/// An equatable value as a hashable one, for task ids.
struct EquatableBox<T: Equatable>: Hashable {
    let value: T
    init(_ value: T) { self.value = value }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.value == rhs.value }
    func hash(into hasher: inout Hasher) {}
}

struct _ChangeModifier<V: Equatable>: ViewModifier, _PrimitiveModifier {
    let value: V
    let initial: Bool
    let action: @MainActor (V, V) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ChangeNode<V>() }
}

/// Calls its action after an update in which the value changed.
@MainActor final class ChangeNode<V: Equatable>: ModifierNode<_ChangeModifier<V>> {
    override var isTransparent: Bool { true }
    private var last: V?

    override func didUpdateContent() {
        let value = modifier.value
        let action = modifier.action
        if let last {
            guard last != value else { return }
            self.last = value
            host?.afterLayout { action(last, value) }
        } else {
            last = value
            if modifier.initial { host?.afterLayout { action(value, value) } }
        }
    }
}

extension View {
    /// Runs `action` with the old and new values when `value` changes.
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (_ oldValue: V, _ newValue: V) -> Void) -> some View {
        modifier(_ChangeModifier(value: value, initial: initial, action: action))
    }

    /// Runs `action` when `value` changes.
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
        modifier(_ChangeModifier(value: value, initial: initial) { _, _ in action() })
    }

    /// Runs `action` with the new value when `value` changes (deprecated on iOS).
    @_disfavoredOverload
    public func onChange<V: Equatable>(of value: V, perform action: @escaping (_ newValue: V) -> Void) -> some View {
        modifier(_ChangeModifier(value: value, initial: false) { _, new in action(new) })
    }
}

struct _ReceiveModifier<P: Publisher>: ViewModifier, _PrimitiveModifier where P.Failure == Never {
    let publisher: P
    let action: (P.Output) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { ReceiveNode<P>() }
}

@MainActor final class ReceiveNode<P: Publisher>: ModifierNode<_ReceiveModifier<P>> where P.Failure == Never {
    override var isTransparent: Bool { true }
    private var cancellable: AnyCancellable?
    private var subscribed: P?

    override func didUpdateContent() {
        let publisher = modifier!.publisher
        // Keep the subscription while the view passes the same publisher, so updating the view doesn't subscribe
        // again (and get a `@Published` value's current value again).
        if let subscribed, cancellable != nil, SameValue.identical(subscribed, publisher) { return }
        subscribed = publisher
        cancellable = publisher.sink { [weak self] value in
            Graph.onMain {
                guard let self, let modifier = self.modifier else { return }
                modifier.action(value)
            }
        }
    }

    override func didUnmount() {
        cancellable = nil
        subscribed = nil
    }
}

extension View {
    /// Runs `action` with each value `publisher` sends, on the main thread.
    public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View where P.Failure == Never {
        modifier(_ReceiveModifier(publisher: publisher, action: action))
    }
}
