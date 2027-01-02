import os.log

// This file imports only `os.log`, as Apple-platform code often does: `Logger`, `os_log` and `os_unfair_lock`
// come through the Swift `os` module, the C module's overlay. It doesn't import Testing (see ReexportTests.swift).

/// Logs one message each way, and takes and releases an unfair lock; returns the logger's type name. It logs to
/// `OSLog.disabled`, so that nothing reaches OSLogTests' capture of everything written, which may be running.
func loggingThroughOSLogSubmodule() -> String {
    let logger = Logger(OSLog.disabled)
    logger.info("hello \(1)")
    os_log("hello %d", log: .disabled, type: .debug, 2)
    let lock = os_unfair_lock_t.allocate(capacity: 1)
    lock.initialize(to: os_unfair_lock())
    os_unfair_lock_lock(lock)
    os_unfair_lock_unlock(lock)
    lock.deallocate()
    return String(describing: type(of: logger))
}
