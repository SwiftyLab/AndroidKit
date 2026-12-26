// `OSAllocatedUnfairLock`: a lock that owns the state it protects. On Apple's platforms it lives in the
// `os` module (which `OSLog` re-exports); here it's in OSLog, and `os` re-exports it.

#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// Options for taking an ``OSAllocatedUnfairLock``. Accepted for compatibility; a pthread mutex has no
/// equivalent options, so they change nothing here.
public struct OSAllocatedUnfairLockFlags: OptionSet, Sendable {
    public typealias RawValue = UInt32
    public typealias Element = OSAllocatedUnfairLockFlags
    public typealias ArrayLiteralElement = OSAllocatedUnfairLockFlags

    public let rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// On Apple's platforms, spin briefly while the holder is running before waiting. Ignored here.
    public static let adaptiveSpin = OSAllocatedUnfairLockFlags(rawValue: 1 << 18)
}

/// A lock around a value of `State`, which is only reachable while the lock is held.
///
/// Apple's version is an unfair lock; this one is a pthread mutex. Like it, it isn't recursive: taking it
/// again on the thread that holds it deadlocks.
public struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
    /// Who holds the lock, for ``precondition(_:)``.
    public enum Ownership: Hashable, Sendable {
        /// The calling thread holds it.
        case owner
        /// The calling thread doesn't hold it.
        case notOwner
    }

    private final class Storage: @unchecked Sendable {
        let mutex = _PthreadMutex()
        var state: State
        /// The thread that holds the lock, when one does. Behind a lock of its own, as `precondition` reads
        /// it from threads that don't hold the mutex.
        let owner = _Locked<pthread_t?>(nil)

        init(_ state: State) { self.state = state }

        func lock() {
            mutex.lock()
            owner.current = pthread_self()
        }

        func tryLock() -> Bool {
            guard mutex.tryLock() else { return false }
            owner.current = pthread_self()
            return true
        }

        func unlock() {
            owner.current = nil
            mutex.unlock()
        }

        func with<R>(_ body: (inout State) throws -> R) rethrows -> R {
            lock()
            defer { unlock() }
            return try body(&state)
        }

        var isOwnedByCurrentThread: Bool {
            guard let owner = owner.current else { return false }
            return pthread_equal(owner, pthread_self()) != 0
        }
    }

    private let storage: Storage

    /// A lock around `initialState`, which needn't be `Sendable`: the caller makes sure nothing else
    /// reaches it.
    public init(uncheckedState initialState: State) {
        storage = Storage(initialState)
    }

    /// Runs `body` with the state while holding the lock, without checking that the closure and the result
    /// are `Sendable`.
    public func withLockUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R {
        try storage.with(body)
    }

    /// Runs `body` with the state while holding the lock.
    public func withLock<R: Sendable>(_ body: @Sendable (inout State) throws -> R) rethrows -> R {
        try storage.with(body)
    }

    /// Runs `body` with the state while holding the lock, as ``withLockUnchecked(_:)``; `flags` are ignored.
    public func withLockUnchecked<R>(flags: OSAllocatedUnfairLockFlags, _ body: (inout State) throws -> R) rethrows -> R {
        try storage.with(body)
    }

    /// Runs `body` with the state while holding the lock, as ``withLock(_:)``; `flags` are ignored.
    public func withLock<R: Sendable>(flags: OSAllocatedUnfairLockFlags, _ body: @Sendable (inout State) throws -> R) rethrows -> R {
        try storage.with(body)
    }

    /// Runs `body` with the state if the lock is free right now, without waiting; `nil` if another thread
    /// holds it.
    public func withLockIfAvailableUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R? {
        guard storage.tryLock() else { return nil }
        defer { storage.unlock() }
        return try body(&storage.state)
    }

    /// Runs `body` with the state if the lock is free right now, without waiting; `nil` if another thread
    /// holds it.
    public func withLockIfAvailable<R: Sendable>(_ body: @Sendable (inout State) throws -> R) rethrows -> R? {
        try withLockIfAvailableUnchecked(body)
    }

    /// Stops the process unless the calling thread holds the lock (`.owner`) or doesn't (`.notOwner`).
    public func precondition(_ condition: Ownership) {
        let owned = storage.isOwnedByCurrentThread
        Swift.precondition(owned == (condition == .owner), "OSAllocatedUnfairLock: the lock is \(owned ? "" : "not ")held by this thread")
    }
}

extension OSAllocatedUnfairLock where State: Sendable {
    /// A lock around `initialState`.
    public init(initialState: State) {
        self.init(uncheckedState: initialState)
    }
}

extension OSAllocatedUnfairLock where State == () {
    /// A lock without state, taken and released with ``lock()`` and ``unlock()`` or `withLock`.
    public init() {
        self.init(uncheckedState: ())
    }

    /// Takes the lock, waiting until it's free.
    public func lock() { storage.lock() }

    /// Takes the lock, as ``lock()``; `flags` are ignored.
    public func lock(flags: OSAllocatedUnfairLockFlags) { storage.lock() }

    /// Releases the lock. Call it on the thread that took it.
    public func unlock() { storage.unlock() }

    /// Takes the lock if it's free right now; `false` if another thread holds it.
    public func lockIfAvailable() -> Bool { storage.tryLock() }

    /// Runs `body` while holding the lock.
    public func withLock<R: Sendable>(_ body: @Sendable () throws -> R) rethrows -> R {
        try storage.with { _ in try body() }
    }

    /// Runs `body` while holding the lock, without checking that the closure and the result are `Sendable`.
    public func withLockUnchecked<R>(_ body: () throws -> R) rethrows -> R {
        try storage.with { _ in try body() }
    }

    /// Runs `body` while holding the lock, as ``withLock(_:)``; `flags` are ignored.
    public func withLock<R: Sendable>(flags: OSAllocatedUnfairLockFlags, _ body: @Sendable () throws -> R) rethrows -> R {
        try storage.with { _ in try body() }
    }

    /// Runs `body` while holding the lock, as ``withLockUnchecked(_:)``; `flags` are ignored.
    public func withLockUnchecked<R>(flags: OSAllocatedUnfairLockFlags, _ body: () throws -> R) rethrows -> R {
        try storage.with { _ in try body() }
    }

    /// Runs `body` if the lock is free right now, without waiting; `nil` if another thread holds it.
    public func withLockIfAvailable<R: Sendable>(_ body: @Sendable () throws -> R) rethrows -> R? {
        try withLockIfAvailableUnchecked { _ in try body() }
    }

    /// Runs `body` if the lock is free right now, without waiting, and without checking that the closure
    /// and the result are `Sendable`; `nil` if another thread holds it.
    public func withLockIfAvailableUnchecked<R>(_ body: () throws -> R) rethrows -> R? {
        try withLockIfAvailableUnchecked { _ in try body() }
    }
}
