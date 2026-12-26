// os_unfair_lock through the `os` module: the C-style calls code shared with Apple's platforms makes, including
// packages that pick it with `#if canImport(os)` and also treat it as a pthread mutex.

import Dispatch
import Testing
import os

extension OSLogTests {
    @Suite struct UnfairLockTests {
        @Test func guardsACounterUnderContention() {
            let lock = os_unfair_lock_t.allocate(capacity: 1)
            lock.initialize(to: os_unfair_lock())
            defer { lock.deinitialize(count: 1); lock.deallocate() }
            final class Counter: @unchecked Sendable { var value = 0 }
            let counter = Counter()
            let shared = UInt(bitPattern: lock)
            DispatchQueue.concurrentPerform(iterations: 1000) { _ in
                let lock = os_unfair_lock_t(bitPattern: shared)!
                os_unfair_lock_lock(lock)
                counter.value += 1
                os_unfair_lock_unlock(lock)
            }
            #expect(counter.value == 1000)
        }

        @Test func tryLockFailsWhileHeld() {
            let lock = os_unfair_lock_t.allocate(capacity: 1)
            lock.initialize(to: os_unfair_lock())
            defer { lock.deallocate() }
            #expect(os_unfair_lock_trylock(lock))
            os_unfair_lock_assert_owner(lock)
            #expect(!os_unfair_lock_trylock(lock))
            os_unfair_lock_unlock(lock)
            os_unfair_lock_assert_not_owner(lock)
            #expect(os_unfair_lock_trylock(lock))
            os_unfair_lock_unlock(lock)
            #if !canImport(Darwin)
            // What swift-java's LockedState does when it takes this for a pthread mutex.
            #expect(pthread_mutex_destroy(lock) == 0)
            #endif
        }
    }
}
