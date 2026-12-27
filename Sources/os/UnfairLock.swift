// `os_unfair_lock` and the C library, as `import os` gives them on Apple's platforms. Packages that support both
// Apple's platforms and Linux often pick their lock with `#if canImport(os)`; with AndroidKit's `os` module in the
// build that check is true on Android too, so this module has to provide what they then use. (swift-java's
// SwiftJavaJNICore is one: see docs/frameworks/README.md, "swift-java".)

#if canImport(Android)
@_exported import Android
#elseif canImport(Glibc)
@_exported import Glibc
#elseif canImport(Musl)
@_exported import Musl
#endif

#if !canImport(Darwin)
/// A lock that isn't recursive. Here it's a pthread mutex: `os_unfair_lock()` makes an unlocked one (an all-zero
/// mutex is a valid default mutex on Bionic and glibc), so code written for Apple's lock works unchanged, and code that
/// also treats it as a pthread mutex (calling `pthread_mutex_destroy` on it) does too. Like Apple's, it must not be
/// moved while in use: keep it in memory of its own, not in a Swift `var` whose address changes.
public typealias os_unfair_lock = pthread_mutex_t
public typealias os_unfair_lock_t = UnsafeMutablePointer<os_unfair_lock>

/// Waits for the lock and takes it.
@inlinable
public func os_unfair_lock_lock(_ lock: os_unfair_lock_t) {
    pthread_mutex_lock(lock)
}

/// Takes the lock if it's free, and returns whether it did.
@inlinable
public func os_unfair_lock_trylock(_ lock: os_unfair_lock_t) -> Bool {
    pthread_mutex_trylock(lock) == 0
}

/// Releases the lock, which the calling thread must hold.
@inlinable
public func os_unfair_lock_unlock(_ lock: os_unfair_lock_t) {
    pthread_mutex_unlock(lock)
}

/// Checks that the calling thread holds the lock. A default pthread mutex doesn't record its owner, so this checks
/// only that someone holds it.
@inlinable
public func os_unfair_lock_assert_owner(_ lock: os_unfair_lock_t) {
    let free = pthread_mutex_trylock(lock) == 0
    if free { pthread_mutex_unlock(lock) }
    precondition(!free, "os_unfair_lock_assert_owner: the lock isn't held")
}

/// Apple's checks that the calling thread doesn't hold the lock; a default pthread mutex can't tell, so this does
/// nothing.
@inlinable
public func os_unfair_lock_assert_not_owner(_ lock: os_unfair_lock_t) {}
#endif
