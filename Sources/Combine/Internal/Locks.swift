// Locks the Combine module guards its state with. They wrap Foundation's NSLock and NSRecursiveLock, which
// swift-corelibs-foundation has on Linux and Android, so the module needs nothing Darwin-only.
import Foundation

/// A non-recursive mutual-exclusion lock for short critical sections over a type's own state.
///
/// Never call out to a subscriber, a subject's subscribers or any user closure while holding one: the callee may
/// re-enter (request more, cancel, send again) on the same thread and would deadlock. Take what you need under the
/// lock, unlock, then call out.
final class CombineLock: @unchecked Sendable {
    private let mutex = NSLock()

    init() {}

    @inline(__always) func lock() { mutex.lock() }
    @inline(__always) func unlock() { mutex.unlock() }

    @inline(__always)
    func withLock<Result>(_ body: () throws -> Result) rethrows -> Result {
        mutex.lock()
        defer { mutex.unlock() }
        return try body()
    }
}

/// A lock the same thread may take again while holding it. Combine uses it to serialize deliveries to one
/// subscriber (so values sent from several threads arrive one at a time) while still letting that subscriber send
/// or request again from inside `receive(_:)`.
final class CombineRecursiveLock: @unchecked Sendable {
    private let mutex = NSRecursiveLock()

    init() {}

    @inline(__always) func lock() { mutex.lock() }
    @inline(__always) func unlock() { mutex.unlock() }

    @inline(__always)
    func withLock<Result>(_ body: () throws -> Result) rethrows -> Result {
        mutex.lock()
        defer { mutex.unlock() }
        return try body()
    }
}
