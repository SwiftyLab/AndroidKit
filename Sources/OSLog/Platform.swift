// The C library and a small pthread mutex wrapper the rest of the module builds on. OSLog doesn't use
// Foundation, so it links nothing beyond the C library and CAndroidNDK.

#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// A heap-allocated pthread mutex. It's never moved, which pthread requires, because only its pointer is
/// shared.
final class _PthreadMutex: @unchecked Sendable {
    private let mutex: UnsafeMutablePointer<pthread_mutex_t>

    init() {
        mutex = UnsafeMutablePointer<pthread_mutex_t>.allocate(capacity: 1)
        mutex.initialize(to: pthread_mutex_t())
        let status = pthread_mutex_init(mutex, nil)
        precondition(status == 0, "OSLog: pthread_mutex_init failed (\(status))")
    }

    deinit {
        pthread_mutex_destroy(mutex)
        mutex.deinitialize(count: 1)
        mutex.deallocate()
    }

    func lock() {
        let status = pthread_mutex_lock(mutex)
        precondition(status == 0, "OSLog: pthread_mutex_lock failed (\(status))")
    }

    /// Takes the lock if no other thread holds it; `false` if one does.
    func tryLock() -> Bool {
        pthread_mutex_trylock(mutex) == 0
    }

    func unlock() {
        let status = pthread_mutex_unlock(mutex)
        precondition(status == 0, "OSLog: pthread_mutex_unlock failed (\(status))")
    }

    func withLock<R>(_ body: () throws -> R) rethrows -> R {
        lock()
        defer { unlock() }
        return try body()
    }
}

/// A value behind a mutex, for the module's global settings.
final class _Locked<Value>: @unchecked Sendable {
    private let mutex = _PthreadMutex()
    private var value: Value

    init(_ value: Value) { self.value = value }

    func withLock<R>(_ body: (inout Value) throws -> R) rethrows -> R {
        try mutex.withLock { try body(&value) }
    }

    var current: Value {
        get { withLock { $0 } }
        set { withLock { $0 = newValue } }
    }
}

/// Formats one printf conversion of a single argument with the C library (`vsnprintf`). Only used for
/// numbers, whose `CVarArg` encodings are the same everywhere.
func _cFormat(_ spec: String, _ argument: CVarArg) -> String {
    withVaList([argument]) { list -> String in
        var buffer = [CChar](repeating: 0, count: 128)
        let needed = spec.withCString { vsnprintf(&buffer, buffer.count, $0, list) }
        if needed < 0 { return "" }
        if Int(needed) < buffer.count { return _string(fromNulTerminated: buffer) }
        // Too long for the stack-sized buffer (wide fields): format again into one that fits.
        return withVaList([argument]) { list2 in
            var large = [CChar](repeating: 0, count: Int(needed) + 1)
            _ = spec.withCString { vsnprintf(&large, large.count, $0, list2) }
            return _string(fromNulTerminated: large)
        }
    }
}

func _string(fromNulTerminated buffer: [CChar]) -> String {
    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
}
