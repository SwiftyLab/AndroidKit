#if os(Android)
import Foundation
import NDKPlatform
import UIKitPlatform

@MainActor
func testUndeclaredPermissions() async throws {
    guard let platform = Platforms.current as? NDKPlatform, let media = platform.mediaServices,
          let location = platform.locationService, let local = platform.localNotifications,
          let notifications = platform.userNotifications, let documents = platform.documentServices,
          let cache = documents.cacheDirectory else { throw CheckFailure(module: "Permission services") }

    // TestActivity verifies the manifest before starting Swift. Android rejects runtime
    // permissions absent from the manifest. Wait for each callback before the next request.
    let access = await withCheckedContinuation { continuation in
        location.requestPermission(background: false) { continuation.resume(returning: $0.access) }
    }
    try check("Location permission unavailable", access != .whileInUse && access != .always)
    let camera = await withCheckedContinuation { continuation in
        let started = media.requestPermission(.camera) { continuation.resume(returning: $0) }
        if !started { continuation.resume(returning: MediaPermissionGrant.notGranted) }
    }
    try check("Camera permission unavailable", camera == .notGranted)
    let enabled = await withCheckedContinuation { continuation in
        local.requestAuthorization { continuation.resume(returning: $0) }
    }
    let authorized = await withCheckedContinuation { continuation in
        notifications.requestAuthorization { continuation.resume(returning: $0) }
    }
    try check("Notification authorization", enabled == authorized && enabled == local.areNotificationsEnabled)

    let previousObserver = media.onLibraryChange
    defer { media.onLibraryChange = previousObserver }
    media.onLibraryChange = {}
    try check("Library observer registration", media.onLibraryChange != nil)
    media.onLibraryChange = nil
    try check("Library observer removal", media.onLibraryChange == nil)

    // A non-image MIME type and missing input must never publish an item to the library.
    let missing = URL(fileURLWithPath: cache).appendingPathComponent(UUID().uuidString + ".txt").path
    let failed = await withCheckedContinuation { continuation in
        let started = documents.saveToPhotos(path: missing, mimeType: "text/plain", isVideo: false) { error in
            continuation.resume(returning: error != nil)
        }
        if !started { continuation.resume(returning: false) }
    }
    try check("Invalid photo import", failed)
    let error = media.saveToLibrary(path: missing, mimeType: "text/plain", isVideo: false)
    try check("Invalid library import", error != nil)
}
#endif
