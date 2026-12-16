#if canImport(Android)
import Android
import CAndroidNDK

/// An activity's `AAssetManager`, which any thread may read from (the NDK locks it) as long as the activity lives.
/// Reads share `lock` and changing the manager excludes them, so the main thread, letting go of an activity in its
/// `onDestroy`, first waits for reads in progress on other threads.
final class SharedAssetManager: @unchecked Sendable {
    private let lock = UnsafeMutablePointer<pthread_rwlock_t>.allocate(capacity: 1)
    private var manager: OpaquePointer?

    init() {
        lock.initialize(to: pthread_rwlock_t())
        pthread_rwlock_init(lock, nil)
    }

    deinit {
        pthread_rwlock_destroy(lock)
        lock.deallocate()
    }

    func set(_ newManager: OpaquePointer?) {
        pthread_rwlock_wrlock(lock)
        manager = newManager
        pthread_rwlock_unlock(lock)
    }

    /// The asset's bytes, or nil if there's none (or no activity).
    func read(_ path: String) -> [UInt8]? {
        pthread_rwlock_rdlock(lock)
        defer { pthread_rwlock_unlock(lock) }
        guard let manager, let asset = AAssetManager_open(manager, path, Int32(AASSET_MODE_BUFFER)) else { return nil }
        defer { AAsset_close(asset) }
        let length = Int(AAsset_getLength64(asset))
        var bytes = [UInt8](repeating: 0, count: length)
        let read = bytes.withUnsafeMutableBytes { AAsset_read(asset, $0.baseAddress, length) }
        return read == length ? bytes : nil
    }
}
#endif
