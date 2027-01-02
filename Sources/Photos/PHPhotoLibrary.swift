import Foundation
import UIKit
import UIKitPlatform

/// The shared photo library: Android's MediaStore. Reading it needs the `READ_MEDIA_IMAGES` and
/// `READ_MEDIA_VIDEO` permissions (`READ_EXTERNAL_STORAGE` before Android 13); adding to it needs none.
open class PHPhotoLibrary: NSObject, @unchecked Sendable {
    private static let library = PHPhotoLibrary()
    private let lock = NSLock()
    private var observers: [ObjectIdentifier: () -> (any PHPhotoLibraryChangeObserver)?] = [:]
    /// The services whose library changes it hears about: they're made again for a new activity.
    private weak var listeningTo: (any MediaServices)?
    private var changePending = false
    static let changeQueue = DispatchQueue(label: "PHPhotoLibrary.changes")

    open class func shared() -> PHPhotoLibrary { library }

    // MARK: Authorization

    private static func status(_ state: MediaPermissionStatus) -> PHAuthorizationStatus {
        switch state {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized: return .authorized
        case .limited: return .limited
        }
    }

    /// Read and write access: from the media permissions. Restricted without the Java helper.
    open class func authorizationStatus() -> PHAuthorizationStatus { authorizationStatus(for: .readWrite) }

    /// Adding needs no permission on Android, so add-only access is always authorized (with the Java helper).
    open class func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus {
        guard MediaPlatform.current != nil else { return .restricted }
        if accessLevel == .addOnly { return .authorized }
        return status(MediaPlatform.status(.photoLibrary))
    }

    /// Asks for the media permissions if the app hasn't yet; the handler gets the result on a background queue.
    open class func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void) {
        nonisolated(unsafe) let handler = handler
        requestAuthorization(for: .readWrite) { handler($0) }
    }

    open class func requestAuthorization(for accessLevel: PHAccessLevel, handler: @escaping @Sendable (PHAuthorizationStatus) -> Void) {
        guard MediaPlatform.current != nil else {
            DispatchQueue.global().async { handler(.restricted) }
            return
        }
        if accessLevel == .addOnly {
            DispatchQueue.global().async { handler(.authorized) }
            return
        }
        MediaPlatform.request(.photoLibrary) { state in
            let result = status(state)
            if result == .authorized || result == .limited { shared()._libraryChanged() }
            DispatchQueue.global().async { handler(result) }
        }
    }

    open class func requestAuthorization(for accessLevel: PHAccessLevel) async -> PHAuthorizationStatus {
        await withCheckedContinuation { c in requestAuthorization(for: accessLevel) { c.resume(returning: $0) } }
    }

    /// Asks again, which on Android 14 lets the user pick more photos; nothing happens before it.
    @preconcurrency @MainActor open func presentLimitedLibraryPicker(from controller: UIViewController) {
        MediaPlatform.resetAsked(.photoLibrary)
        MediaPlatform.request(.photoLibrary) { _ in PHPhotoLibrary.shared()._libraryChanged() }
    }

    @preconcurrency @MainActor open func presentLimitedLibraryPicker(from controller: UIViewController, completionHandler: @escaping @Sendable ([String]) -> Void) {
        presentLimitedLibraryPicker(from: controller)
        completionHandler([])
    }

    /// Android doesn't say which items the user picked: this returns none.
    @preconcurrency @MainActor open func presentLimitedLibraryPicker(from controller: UIViewController) async -> [String] {
        MediaPlatform.resetAsked(.photoLibrary)
        MediaPlatform.request(.photoLibrary) { _ in PHPhotoLibrary.shared()._libraryChanged() }
        return []
    }

    // MARK: Observers

    /// Kept weakly, as on iOS.
    open func register(_ observer: any PHPhotoLibraryChangeObserver) {
        lock.withLock {
            observers[ObjectIdentifier(observer)] = { [weak observer] in observer }
        }
        _onMain { self._startListening() }
    }

    open func unregisterChangeObserver(_ observer: any PHPhotoLibraryChangeObserver) {
        lock.withLock { observers[ObjectIdentifier(observer)] = nil }
    }

    open func register(_ observer: any PHPhotoLibraryAvailabilityObserver) {}
    /// Persistent change history isn't written yet, like `fetchPersistentChanges(since:)`.
    open func register(_ observer: any PHPhotoLibraryPersistentChangesObserver) { _unimplemented("PHPhotoLibrary.register(_:)") }
    open func unregisterAvailabilityObserver(_ observer: any PHPhotoLibraryAvailabilityObserver) {}

    open var unavailabilityReason: (any Error)? { nil }

    private func _startListening() {
        guard let services = MediaPlatform.current, services !== listeningTo else { return }
        listeningTo = services
        let previous = services.onLibraryChange
        services.onLibraryChange = { [weak self] in
            previous?()
            self?._libraryChanged()
        }
    }

    /// Several changes close together make one notification, built from the library as it is after them.
    func _libraryChanged() {
        _onMain {
            guard !self.changePending else { return }
            self.changePending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.changePending = false
                let live = self.lock.withLock { self.observers.values.compactMap { $0() } }
                guard !live.isEmpty else { return }
                // Read from the library when an observer compares something with it, on the change queue.
                let change = PHChange(snapshot: _PHLibrarySnapshot())
                PHPhotoLibrary.changeQueue.async {
                    for observer in live { observer.photoLibraryDidChange(change) }
                }
            }
        }
    }

    // MARK: Changes

    /// Runs the block (on a background queue), then makes the changes it requested. Android lets apps add
    /// photos and videos; deleting, editing and albums aren't supported and fail the whole set of changes.
    /// The completion runs on a background queue.
    open func performChanges(_ changeBlock: @escaping () -> Void, completionHandler: (@Sendable (Bool, (any Error)?) -> Void)? = nil) {
        PHPhotoLibrary.changeQueue.async {
            let error = _PHChangeTransaction.perform(changeBlock)
            if error == nil { self._libraryChanged() }
            if let completionHandler { DispatchQueue.global().async { completionHandler(error == nil, error) } }
        }
    }

    open func performChanges(_ changeBlock: @escaping () -> Void) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
            performChanges(changeBlock) { _, error in
                if let error { c.resume(throwing: error) } else { c.resume() }
            }
        }
    }

    /// Runs the block and makes the changes on the calling thread, which may be the main thread or an observer's,
    /// blocking it until they're made. Change sets are made one at a time: this waits for one under way.
    open func performChangesAndWait(_ changeBlock: @escaping () -> Void) throws {
        if let failure = _PHChangeTransaction.perform(changeBlock) { throw failure }
        _libraryChanged()
    }
}

/// Runs on the main thread: now if this is it, else soon.
func _onMain(_ body: @escaping () -> Void) {
    if MediaPlatform.isMainQueue { body() } else { DispatchQueue.main.async(execute: body) }
}
