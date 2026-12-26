// Cancellable and AnyCancellable: handles that stop work, such as a subscription.

/// Something whose work can be stopped. Cancelling frees what the work holds; cancelling twice does nothing more.
public protocol Cancellable {
    func cancel()
}

extension Cancellable {
    /// Wraps this cancellable in an `AnyCancellable` and adds it to a collection, which then keeps it alive.
    public func store<C>(in collection: inout C) where C: RangeReplaceableCollection, C.Element == AnyCancellable {
        AnyCancellable(self).store(in: &collection)
    }

    /// Wraps this cancellable in an `AnyCancellable` and adds it to a set, which then keeps it alive.
    public func store(in set: inout Set<AnyCancellable>) {
        AnyCancellable(self).store(in: &set)
    }
}

/// A type-erased cancellable that cancels itself when it's deallocated, so storing one ties a subscription's
/// lifetime to its owner. Two `AnyCancellable`s are equal only if they're the same instance.
public final class AnyCancellable: Cancellable, Hashable {
    private let lock = CombineLock()
    private var cancelAction: (() -> Void)?

    /// Makes a cancellable that runs `cancel` the first time it's cancelled or deallocated.
    public init(_ cancel: @escaping () -> Void) {
        cancelAction = cancel
    }

    /// Makes a cancellable that cancels `canceller` the first time it's cancelled or deallocated.
    public init<C: Cancellable>(_ canceller: C) {
        cancelAction = canceller.cancel
    }

    deinit {
        // Nothing else can reach self here, so no lock is needed.
        let action = cancelAction
        cancelAction = nil
        action?()
    }

    public func cancel() {
        let action: (() -> Void)? = lock.withLock {
            defer { cancelAction = nil }
            return cancelAction
        }
        action?()
    }

    public static func == (lhs: AnyCancellable, rhs: AnyCancellable) -> Bool { lhs === rhs }

    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    /// Adds this cancellable to a collection, which then keeps the subscription alive.
    public func store<C: RangeReplaceableCollection>(in collection: inout C) where C.Element == AnyCancellable {
        collection.append(self)
    }

    /// Adds this cancellable to a set, which then keeps the subscription alive.
    public func store(in set: inout Set<AnyCancellable>) {
        set.insert(self)
    }
}
