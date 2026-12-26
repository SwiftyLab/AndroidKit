// OSAllocatedUnfairLock, through the `os` module: state access, contention, try-locking, errors and
// ownership.

import Dispatch
import Testing
import os

private struct Failure: Error {}

extension OSLogTests {
    @Suite struct OSAllocatedUnfairLockTests {
        @Test func countsUnderContention() {
            let lock = OSAllocatedUnfairLock(initialState: 0)
            DispatchQueue.concurrentPerform(iterations: 1000) { _ in lock.withLock { $0 += 1 } }
            #expect(lock.withLock { $0 } == 1000)
        }

        @Test func withLockRethrowsAndReleases() {
            let lock = OSAllocatedUnfairLock(initialState: [Int]())
            #expect(throws: Failure.self) {
                try lock.withLock { state in
                    state.append(1)
                    throw Failure()
                }
            }
            #expect(lock.withLock { $0 } == [1])
        }

        @Test func uncheckedVariantsTakeNonSendableState() {
            final class Box { var value = 1 }
            let lock = OSAllocatedUnfairLock(uncheckedState: Box())
            lock.withLockUnchecked { $0.value += 1 }
            #expect(lock.withLockUnchecked { $0.value } == 2)
            #expect(lock.withLockIfAvailableUnchecked { $0.value } == 2)
        }

        @Test func ifAvailableFailsWhileAnotherThreadHoldsIt() {
            let lock = OSAllocatedUnfairLock(initialState: 5)
            #expect(lock.withLockIfAvailable { $0 } == 5)
            let held = DispatchSemaphore(value: 0)
            let release = DispatchSemaphore(value: 0)
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                lock.withLock { _ in
                    held.signal()
                    release.wait()
                }
                done.signal()
            }
            held.wait()
            #expect(lock.withLockIfAvailable { $0 } == nil)
            release.signal()
            done.wait()
            #expect(lock.withLockIfAvailable { $0 } == 5)
        }

        @Test func voidStateLockAndOwnership() {
            let lock = OSAllocatedUnfairLock()
            lock.precondition(.notOwner)
            lock.lock()
            lock.precondition(.owner)
            #expect(!lock.lockIfAvailable())
            lock.unlock()
            #expect(lock.lockIfAvailable())
            lock.unlock()
            #expect(lock.withLock { 3 } == 3)
            #expect(lock.withLockUnchecked { "x" } == "x")
            lock.withLockUnchecked { lock.precondition(.owner) }
        }

        @Test func lockIsSendable() async {
            let lock = OSAllocatedUnfairLock(initialState: 0)
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<20 { group.addTask { lock.withLock { $0 += 1 } } }
            }
            #expect(lock.withLock { $0 } == 20)
        }

        @Test func voidStateIfAvailableAndFlags() {
            let lock = OSAllocatedUnfairLock()
            #expect(lock.withLockIfAvailable { 5 } == 5)
            #expect(lock.withLockIfAvailableUnchecked { "y" } == "y")
            lock.lock()
            #expect(lock.withLockIfAvailableUnchecked { 1 } == nil)
            lock.unlock()
            #expect(lock.withLock(flags: .adaptiveSpin) { 6 } == 6)
            #expect(lock.withLockUnchecked(flags: []) { 7 } == 7)
            lock.lock(flags: .adaptiveSpin)
            lock.precondition(.owner)
            lock.unlock()

            let counter = OSAllocatedUnfairLock(initialState: 0)
            counter.withLock(flags: .adaptiveSpin) { $0 += 1 }
            counter.withLockUnchecked(flags: .adaptiveSpin) { $0 += 1 }
            #expect(counter.withLock { $0 } == 2)
        }
    }
}
