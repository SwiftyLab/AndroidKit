import Foundation

/// Lets code that changes UIKit's process-wide state take turns, across modules, while it awaits.
///
/// A process has one `Platforms.current`, one app, one theme, one set of fonts and one set of accessibility
/// settings. Tests that change them and then await (for a timer, a task, a sleep) leave them changed while any
/// other main-actor code runs. SwiftPM links every test target into one process and Swift Testing runs suites in
/// parallel, so `.serialized` on one target's parent suite doesn't keep another target's tests out. Each target
/// that drives UIKit wraps every test in `run`, and only one of them runs at a time, whichever target it's in.
///
/// Waiters go in the order they asked. The lock isn't reentrant: a body that calls `run` again waits forever.
public enum _SharedStateLock {
    /// Runs `body` once no other `run` is running, then lets the next one in.
    public static func run(_ body: @Sendable () async throws -> Void) async rethrows {
        await state.acquire()
        defer { state.release() }
        try await $holding.withValue(true) { try await body() }
    }

    /// Whether the current task runs inside `run` (or was started by one that does). Another task's `run` doesn't
    /// count, so code that needs the lock can check that its own caller took it.
    public static var isHeld: Bool { holding }

    @TaskLocal private static var holding = false

    private static let state = State()

    private final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var held = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func acquire() async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let acquired = lock.withLock {
                    if held {
                        waiters.append(continuation)
                        return false
                    }
                    held = true
                    return true
                }
                if acquired { continuation.resume() }
            }
        }

        /// Hands the lock straight to the first waiter, so no newcomer can take it in between.
        func release() {
            let next: CheckedContinuation<Void, Never>? = lock.withLock {
                if waiters.isEmpty {
                    held = false
                    return nil
                }
                return waiters.removeFirst()
            }
            next?.resume()
        }
    }
}
