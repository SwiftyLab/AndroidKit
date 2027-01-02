import Testing
import Foundation
import Rasterizer
import UIKitPlatform
@testable import CoreImage
import AVFoundation
import AVKit
import Photos
@testable import PhotosUI
@testable import UIKit

// Photos, PhotosUI, AVFoundation and AVKit over fake media services standing in for Android's MediaStore,
// runtime permissions and MediaPlayer; Core Image's UIKit bridges.

/// A native video player that records what it's told; a test sends its events.
final class FakePlayer: MediaPlayerHandle, @unchecked Sendable {
    var frames: [(x: Int, y: Int, width: Int, height: Int)] = []
    var visible: [Bool] = []
    var sources: [(url: String?, headers: [String: String])] = []
    var plays = 0, pauses = 0
    var seeks: [(seconds: Double, exact: Bool, id: Int)] = []
    var volumes: [Float] = []
    var rates: [Float] = []
    var scalings: [VideoScaling] = []
    var time: Double = 0
    var destroyed = false
    var onEvent: ((MediaPlayerEvent) -> Void)?

    func setFrame(x: Int, y: Int, width: Int, height: Int) { frames.append((x, y, width, height)) }
    func setVisible(_ visible: Bool) { self.visible.append(visible) }
    func setSource(_ url: String?, headers: [String: String]) { sources.append((url, headers)) }
    func play() { plays += 1 }
    func pause() { pauses += 1 }
    func seek(to seconds: Double, exact: Bool, id: Int) { seeks.append((seconds, exact, id)) }
    /// Reports the last seek finished, as the Java player does.
    func finishSeek() { onEvent?(.seekCompleted(id: seeks.last?.id ?? 0)) }
    func setVolume(_ volume: Float) { volumes.append(volume) }
    func setRate(_ rate: Float) { rates.append(rate) }
    func setScaling(_ scaling: VideoScaling) { scalings.append(scaling) }
    var currentTime: Double { time }
    func destroy() { destroyed = true }
    /// The tracks MediaPlayer reports, in its order, and the selections made in them.
    var nativeTracks: [MediaPlayerTrack] = []
    var trackSelections: [(index: Int, selected: Bool)] = []
    func tracks() -> [MediaPlayerTrack] { nativeTracks }
    func selectTrack(_ index: Int, selected: Bool) -> Bool {
        guard nativeTracks.indices.contains(index) else { return false }
        trackSelections.append((index, selected))
        nativeTracks[index].isSelected = selected
        return true
    }
}

/// Android's media permissions, MediaStore listing and thumbnails, and players, answering as a test says.
final class FakeMedia: MediaServices, @unchecked Sendable {
    var grants: [MediaPermission: MediaPermissionGrant] = [:]
    /// What the permission dialog answers; nil leaves it open (`pendingRequest`).
    var answer: MediaPermissionGrant? = .granted
    var requested: [MediaPermission] = []
    var pendingRequest: ((MediaPermissionGrant) -> Void)?
    /// The library, newest first as MediaStore lists it.
    var library: [LibraryAsset] = []
    /// Items outside the listing, found by identifier.
    var extra: [LibraryAsset] = []
    var loads: [(identifier: String, maxWidth: Int, maxHeight: Int, synchronous: Bool)] = []
    /// What was added to the library, and on which queue.
    let saved = Box<[(path: String, mime: String, video: Bool, onMain: Bool)]>([])
    /// Called before each save returns, on the saving thread.
    var onSave: (() -> Void)?
    var players: [FakePlayer] = []
    var canMakePlayers = true
    var onLibraryChange: (() -> Void)?

    func permission(_ permission: MediaPermission) -> MediaPermissionGrant { grants[permission] ?? .notGranted }

    func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool {
        requested.append(permission)
        if let answer {
            grants[permission] = answer
            completion(answer)
        } else {
            pendingRequest = completion
        }
        return true
    }

    func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset] {
        library.filter { $0.isVideo ? videos : images }
    }

    func libraryAssets(identifiers: [String]) -> [LibraryAsset] {
        identifiers.compactMap { id in (library + extra).first { $0.identifier == id } }
    }

    /// Writes two bytes, the size the image would be, which the test platform's decoder reads back.
    private func write(_ identifier: String, _ maxWidth: Int, _ maxHeight: Int, _ path: String) -> Bool {
        guard let asset = (library + extra).first(where: { $0.identifier == identifier }) else { return false }
        // A zero box asks for the full image.
        let scale = maxWidth <= 0 || maxHeight <= 0 ? 1 : min(1, Double(maxWidth) / Double(asset.pixelWidth), Double(maxHeight) / Double(asset.pixelHeight))
        let bytes = [UInt8(max(1, (Double(asset.pixelWidth) * scale).rounded())), UInt8(max(1, (Double(asset.pixelHeight) * scale).rounded()))]
        return FileManager.default.createFile(atPath: path, contents: Data(bytes))
    }

    func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String, completion: @escaping (Bool) -> Void) -> Bool {
        loads.append((identifier, maxWidth, maxHeight, false))
        let ok = write(identifier, maxWidth, maxHeight, path)
        DispatchQueue.main.async { completion(ok) }
        return true
    }

    func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool {
        loads.append((identifier, maxWidth, maxHeight, true))
        return write(identifier, maxWidth, maxHeight, path)
    }

    func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String? {
        guard FileManager.default.isReadableFile(atPath: path) else { return "No file" }
        onSave?()
        saved.value.append((path, mimeType, isVideo, MediaPlatform.isMainQueue))
        return nil
    }

    func makePlayer() -> (any MediaPlayerHandle)? {
        guard canMakePlayers else { return nil }
        let player = FakePlayer()
        players.append(player)
        return player
    }
}

/// Values handed over from other queues.
final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct MediaFrameworksTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.3) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    /// Waits for a condition other queues make true, for up to two seconds.
    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await wait(0.02) }
    }

    private func withMedia<T>(_ body: (FakeMedia, FakeDocuments) async throws -> T) async rethrows -> T {
        let media = FakeMedia(), documents = FakeDocuments()
        MediaServicesOverride.media = media
        DocumentServicesOverride.documents = documents
        for p in [MediaPermission.camera, .microphone, .photoLibrary] { MediaPlatform.resetAsked(p) }
        defer {
            MediaServicesOverride.media = nil
            DocumentServicesOverride.documents = nil
            for p in [MediaPermission.camera, .microphone, .photoLibrary] { MediaPlatform.resetAsked(p) }
        }
        return try await body(media, documents)
    }

    /// A platform whose image decoder reads the fake's two-byte files as a w×h bitmap.
    private func withDecoder<T>(_ body: () async throws -> T) async rethrows -> T {
        let saved = Platforms.current
        let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
        platform.imageDecoder = { bytes in
            guard bytes.count == 2 else { return nil }
            return Bitmap(width: Int(bytes[0]), height: Int(bytes[1]), pixels: [UInt8](repeating: 255, count: Int(bytes[0]) * Int(bytes[1]) * 4))
        }
        Platforms.current = platform
        defer { Platforms.current = saved }
        return try await body()
    }

    private static func asset(_ id: String, video: Bool = false, width: Int = 400, height: Int = 300, created: Double) -> LibraryAsset {
        LibraryAsset(identifier: id, isVideo: video, mimeType: video ? "video/mp4" : "image/jpeg", pixelWidth: width, pixelHeight: height,
                     creationDate: created, modificationDate: created, duration: video ? 12.5 : 0, isFavorite: false, name: "\(id).jpg")
    }

    // MARK: Permissions

    @Test func withoutServicesEverythingIsRestricted() async throws {
        #expect(PHPhotoLibrary.authorizationStatus(for: .readWrite) == .restricted)
        #expect(PHPhotoLibrary.authorizationStatus(for: .addOnly) == .restricted)
        #expect(AVCaptureDevice.authorizationStatus(for: .video) == .restricted)
        #expect(PHAsset.fetchAssets(with: .image, options: nil).count == 0)
        let answer = Box<PHAuthorizationStatus?>(nil)
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { answer.value = $0 }
        try await until { answer.value != nil }
        #expect(answer.value == .restricted)
        let player = AVPlayer(url: URL(string: "https://example.com/v.mp4")!)
        try await wait(0.1)
        #expect(player.currentItem?.status == .failed)
        #expect(player.currentItem?.error != nil)
    }

    @Test func photoLibraryAuthorizationAsksOnceThenRemembers() async throws {
        try await withMedia { media, _ in
            #expect(PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined)
            #expect(PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized)
            media.answer = .limited
            let answer = Box<PHAuthorizationStatus?>(nil)
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { answer.value = $0 }
            try await until { answer.value != nil }
            #expect(answer.value == .limited)
            #expect(media.requested == [.photoLibrary])
            #expect(PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited)

            // Refused: denied from then on, without asking again once granted state is known.
            media.grants[.photoLibrary] = nil
            #expect(PHPhotoLibrary.authorizationStatus() == .denied)
            media.grants[.photoLibrary] = .granted
            let again = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            #expect(again == .authorized)
            #expect(media.requested == [.photoLibrary])
        }
    }

    @Test func cameraAndMicrophoneAccess() async throws {
        try await withMedia { media, _ in
            #expect(AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined)
            media.answer = .notGranted
            let granted = Box<Bool?>(nil)
            AVCaptureDevice.requestAccess(for: .video) { granted.value = $0 }
            try await until { granted.value != nil }
            #expect(granted.value == false)
            #expect(AVCaptureDevice.authorizationStatus(for: .video) == .denied)
            media.answer = .granted
            #expect(await AVCaptureDevice.requestAccess(for: .audio))
            #expect(media.requested == [.camera, .microphone])
            #expect(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
            #expect(AVAudioSession.sharedInstance().recordPermission == .granted)
            #expect(AVCaptureDevice.default(for: .video) == nil)
        }
    }

    @Test func audioSessionKeepsItsSettings() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.ambient)
        #expect(session.category == .ambient)
        try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        #expect(session.category == .playback)
        #expect(session.mode == .moviePlayback)
        #expect(session.categoryOptions.contains(.mixWithOthers))
        try session.setActive(true)
        try session.setCategory(.soloAmbient)
        #expect(AVAudioSession.interruptionNotification.rawValue.isEmpty == false)
    }

    // MARK: Fetching

    @Test func fetchesFilterSortAndLimit() async throws {
        try await withMedia { media, _ in
            media.library = [
                Self.asset("c", video: true, created: 300),
                Self.asset("b", width: 100, created: 200),
                Self.asset("a", width: 800, created: 100),
            ]
            // No access, no assets.
            #expect(PHAsset.fetchAssets(with: .image, options: nil).count == 0)
            media.grants[.photoLibrary] = .granted

            let images = PHAsset.fetchAssets(with: .image, options: nil)
            #expect(images.count == 2)
            // Oldest first without sort descriptors.
            #expect(images.firstObject?.localIdentifier == "a")
            #expect(images.object(at: 1).creationDate == Date(timeIntervalSince1970: 200))
            #expect(images.countOfAssets(with: .image) == 2)

            let all = PHAsset.fetchAssets(with: nil)
            #expect(all.count == 3)
            #expect(all.lastObject?.mediaType == .video)
            #expect(all.lastObject?.duration == 12.5)

            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(keyPath: \PHAsset.pixelWidth, ascending: false)]
            options.fetchLimit = 2
            let widest = PHAsset.fetchAssets(with: .image, options: options)
            #expect(widest.count == 2)
            #expect(widest[0].localIdentifier == "a")
            #expect(widest[1].localIdentifier == "b")

            options.sortDescriptors = nil
            options.fetchLimit = 0
            options.predicate = NSPredicate { object, _ in (object as? PHAsset)?.pixelWidth ?? 0 > 200 }
            #expect(PHAsset.fetchAssets(with: options).count == 2)

            var seen: [String] = []
            all.enumerateObjects { asset, _, stop in
                seen.append(asset.localIdentifier)
                if seen.count == 2 { stop.pointee = true }
            }
            #expect(seen == ["a", "b"])
            #expect(all.index(of: all[2]) == 2)
            #expect(all.contains(PHAsset.fetchAssets(withLocalIdentifiers: ["b"], options: nil)[0]))
        }
    }

    @Test func fetchingByIdentifierKeepsTheOrderAskedFor() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .limited
            media.library = [Self.asset("x", created: 2), Self.asset("y", created: 1)]
            media.extra = [Self.asset("picked", created: 5)]
            let found = PHAsset.fetchAssets(withLocalIdentifiers: ["y", "missing", "picked", "x"], options: nil)
            #expect((0..<found.count).map { found[$0].localIdentifier } == ["y", "picked", "x"])
            #expect(PHAsset.fetchAssets(withLocalIdentifiers: [], options: nil).count == 0)
            // The same off the main thread, where status checks and lookups happen on the calling thread.
            let off = await Task.detached {
                let result = PHAsset.fetchAssets(withLocalIdentifiers: ["picked", "x"], options: nil)
                return ((0..<result.count).map { result[$0].localIdentifier }, PHPhotoLibrary.authorizationStatus(for: .readWrite))
            }.value
            #expect(off.0 == ["picked", "x"])
            #expect(off.1 == .limited)
        }
    }

    @Test func sortDescriptorsByKeyName() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .granted
            media.library = [Self.asset("c", width: 300, created: 30), Self.asset("b", width: 200, created: 20), Self.asset("a", width: 100, created: 10)]
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let newest = PHAsset.fetchAssets(with: .image, options: options)
            #expect((0..<newest.count).map { newest[$0].localIdentifier } == ["c", "b", "a"])
            options.sortDescriptors = [NSSortDescriptor(key: "pixelWidth", ascending: true)]
            let narrowest = PHAsset.fetchAssets(with: options)
            #expect((0..<narrowest.count).map { narrowest[$0].localIdentifier } == ["a", "b", "c"])
            // An unknown key keeps the fetch's order.
            options.sortDescriptors = [NSSortDescriptor(key: "notAKey", ascending: false)]
            let same = PHAsset.fetchAssets(with: options)
            #expect((0..<same.count).map { same[$0].localIdentifier } == ["a", "b", "c"])
        }
    }

    // MARK: Changes

    final class ChangeLog: PHPhotoLibraryChangeObserver, @unchecked Sendable {
        let fetch: PHFetchResult<PHAsset>
        let details = Box<[PHFetchResultChangeDetails<PHAsset>?]>([])
        let onMain = Box<[Bool]>([])
        init(_ fetch: PHFetchResult<PHAsset>) { self.fetch = fetch }
        func photoLibraryDidChange(_ changeInstance: PHChange) {
            onMain.value.append(MediaPlatform.isMainQueue)
            details.value.append(changeInstance.changeDetails(for: fetch))
        }
    }

    @Test func changeObserversGetDetailsOffTheMainThread() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .granted
            media.library = [Self.asset("b", created: 2), Self.asset("a", created: 1)]
            let fetch = PHAsset.fetchAssets(with: .image, options: nil)
            let log = ChangeLog(fetch)
            PHPhotoLibrary.shared().register(log)
            defer { PHPhotoLibrary.shared().unregisterChangeObserver(log) }

            // A new photo, and "a" edited (its modification date moves): two quick changes make one notification.
            media.library.insert(Self.asset("c", created: 3), at: 0)
            media.library[2].modificationDate = 50
            media.onLibraryChange?()
            media.onLibraryChange?()
            try await until { !log.details.value.isEmpty }
            try await wait(0.4)
            #expect(log.details.value.count == 1)
            #expect(log.onMain.value == [false])
            let details = try #require(log.details.value.first ?? nil)
            #expect(details.hasIncrementalChanges)
            #expect(details.insertedIndexes == IndexSet(integer: 2))
            #expect(details.removedIndexes == IndexSet())
            #expect(details.changedIndexes == IndexSet(integer: 0))
            #expect(details.fetchResultAfterChanges.count == 3)
            #expect(details.fetchResultBeforeChanges === fetch)
            #expect(!details.hasMoves)
            var moves = 0
            details.enumerateMoves { _, _ in moves += 1 }
            #expect(moves == 0)

            // A deletion.
            media.library.removeAll { $0.identifier == "b" }
            media.onLibraryChange?()
            try await until { log.details.value.count == 2 }
            let removed = try #require(log.details.value.last ?? nil)
            #expect(removed.removedIndexes == IndexSet(integer: 1))
            #expect(removed.removedObjects.map(\.localIdentifier) == ["b"])
        }
    }

    @Test func pickedAssetsOutsideTheListingDontLookRemoved() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .limited
            media.library = [Self.asset("listed", created: 1)]
            media.extra = [Self.asset("picked", created: 2)]
            let fetch = PHAsset.fetchAssets(withLocalIdentifiers: ["picked", "listed"], options: nil)
            #expect(fetch.count == 2)
            let log = ChangeLog(fetch)
            PHPhotoLibrary.shared().register(log)
            defer { PHPhotoLibrary.shared().unregisterChangeObserver(log) }
            media.onLibraryChange?()
            try await until { !log.details.value.isEmpty }
            #expect(log.details.value.count == 1)
            // Nothing they hold changed.
            #expect(log.details.value.first.map { $0 == nil } == true)
        }
    }

    @Test func performChangesSavesNewPhotosAndRefusesEdits() async throws {
        try await withMedia { media, _ in
            let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
                UIColor.red.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
            }
            let result = Box<(Bool, (any Error)?)?>(nil)
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                #expect(request.placeholderForCreatedAsset != nil)
            }, completionHandler: { ok, error in result.value = (ok, error) })
            try await until { result.value != nil }
            #expect(result.value?.0 == true)
            #expect(result.value?.1 == nil)
            #expect(media.saved.value.count == 1)
            #expect(media.saved.value.first?.video == false)
            #expect(media.saved.value.first?.onMain == false)
            // The encoded copy is removed once saved.
            #expect(media.saved.value.first.map { FileManager.default.fileExists(atPath: $0.path) } == false)

            // Deleting isn't something Android lets an app do this way: the whole change fails.
            await #expect(throws: (any Error).self) {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets([] as NSArray)
                }
            }
            await #expect(throws: (any Error).self) {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(PHAsset.fetchAssets(with: nil))
                }
            }
            #expect(media.saved.value.count == 1)

            let video = FileManager.default.temporaryDirectory.appendingPathComponent("clip-\(UUID().uuidString).mp4")
            try Data([0, 0, 0, 0x18]).write(to: video)
            defer { try? FileManager.default.removeItem(at: video) }
            try await Task.detached {
                try PHPhotoLibrary.shared().performChangesAndWait {
                    _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: video)
                }
            }.value
            #expect(media.saved.value.last?.video == true)
            #expect(media.saved.value.last?.mime == "video/mp4")

            // Waiting on the main thread works too: the changes are made on the waiting thread.
            try PHPhotoLibrary.shared().performChangesAndWait {
                _ = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: video)
            }
            #expect(media.saved.value.count == 3)
            #expect(media.saved.value.last?.onMain == true)
        }
    }

    @Test func changeBlocksOnDifferentThreadsKeepTheirOwnRequests() async throws {
        try await withMedia { media, _ in
            let a = FileManager.default.temporaryDirectory.appendingPathComponent("a-\(UUID().uuidString).mp4")
            let b = FileManager.default.temporaryDirectory.appendingPathComponent("b-\(UUID().uuidString).jpg")
            try Data([1]).write(to: a)
            try Data([2]).write(to: b)
            defer {
                try? FileManager.default.removeItem(at: a)
                try? FileManager.default.removeItem(at: b)
            }
            // One block is under way on the library's queue when the other starts on this thread.
            let started = DispatchSemaphore(value: 0), proceed = DispatchSemaphore(value: 0)
            let done = Box<Bool?>(nil)
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: a)
                started.signal()
                proceed.wait()
            }, completionHandler: { ok, error in done.value = ok && error == nil })
            started.wait()
            // Requests made on another thread aren't the running block's.
            let other = Box<Bool?>(nil)
            Thread.detachNewThread {
                _ = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: b)
                other.value = true
            }
            try await until { other.value != nil }
            proceed.signal()
            try await until { done.value != nil }
            #expect(done.value == true)
            #expect(media.saved.value.map(\.path) == [a.path])

            try await Task.detached {
                try PHPhotoLibrary.shared().performChangesAndWait {
                    _ = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: b)
                }
            }.value
            #expect(media.saved.value.map(\.path) == [a.path, b.path])
        }
    }

    final class WaitingObserver: PHPhotoLibraryChangeObserver, @unchecked Sendable {
        let file: URL
        let result = Box<Bool?>(nil)
        init(_ file: URL) { self.file = file }
        func photoLibraryDidChange(_ changeInstance: PHChange) {
            guard result.value == nil else { return }
            result.value = (try? PHPhotoLibrary.shared().performChangesAndWait {
                _ = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: self.file)
            }) != nil
        }
    }

    @Test func observersCanWaitForChanges() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .granted
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("w-\(UUID().uuidString).jpg")
            try Data([1]).write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let observer = WaitingObserver(file)
            PHPhotoLibrary.shared().register(observer)
            defer { PHPhotoLibrary.shared().unregisterChangeObserver(observer) }
            media.onLibraryChange?()
            try await until { observer.result.value != nil }
            #expect(observer.result.value == true)
            #expect(media.saved.value.count == 1)
        }
    }

    // MARK: Images

    @Test func imageManagerScalesToTheTargetAndDeliversOnce() async throws {
        try await withDecoder {
            try await withMedia { media, _ in
                media.grants[.photoLibrary] = .granted
                media.library = [Self.asset("p", width: 200, height: 100, created: 1)]
                let asset = try #require(PHAsset.fetchAssets(with: .image, options: nil).firstObject)

                // Synchronous: the handler runs before requestImage returns.
                let options = PHImageRequestOptions()
                options.isSynchronous = true
                options.deliveryMode = .highQualityFormat
                var got: (UIImage?, [AnyHashable: Any]?)?
                let id = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 50, height: 50), contentMode: .aspectFit,
                                                               options: options) { image, info in got = (image, info) }
                #expect(got?.0?.size == CGSize(width: 50, height: 25))
                #expect(got?.1?[PHImageResultIsDegradedKey] as? Bool == false)
                #expect(got?.1?[PHImageResultRequestIDKey] as? PHImageRequestID == id)
                #expect(media.loads.last?.synchronous == true)

                // Asynchronous, filling the target: on the main thread, once.
                var calls = 0
                var image: UIImage?
                PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 50, height: 50), contentMode: .aspectFill,
                                                      options: nil) { i, _ in
                    calls += 1
                    image = i
                    #expect(MediaPlatform.isMainQueue)
                }
                #expect(calls == 0)
                try await until { calls > 0 }
                try await wait(0.1)
                #expect(calls == 1)
                #expect(image?.size == CGSize(width: 100, height: 50))
                #expect(media.loads.last?.maxWidth == 100)

                // The full size.
                var full: UIImage?
                PHImageManager.default().requestImage(for: asset, targetSize: PHImageManagerMaximumSize, contentMode: .default, options: options) { i, _ in full = i }
                #expect(full?.size == CGSize(width: 200, height: 100))

                // Cancelled before delivery: the handler hears of it, with no image.
                var cancelled: [AnyHashable: Any]?
                let cancelID = PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 10, height: 10), contentMode: .aspectFit,
                                                                     options: nil) { i, info in
                    #expect(i == nil)
                    cancelled = info
                }
                PHImageManager.default().cancelImageRequest(cancelID)
                try await until { cancelled != nil }
                #expect(cancelled?[PHImageCancelledKey] as? Bool == true)
            }
        }
    }

    @Test func imageManagerReportsMissingImages() async throws {
        try await withMedia { media, _ in
            media.grants[.photoLibrary] = .granted
            media.library = [Self.asset("gone", created: 1)]
            let asset = try #require(PHAsset.fetchAssets(with: .image, options: nil).firstObject)
            media.library = []
            var info: [AnyHashable: Any]?
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 10, height: 10), contentMode: .aspectFit, options: nil) { _, i in info = i }
            try await until { info != nil }
            #expect(info?[PHImageErrorKey] != nil)
        }
    }

    // MARK: Picker

    final class PickerLog: PHPickerViewControllerDelegate {
        var results: [[PHPickerResult]] = []
        var stillPresented: [Bool] = []
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            self.results.append(results)
            stillPresented.append(picker.presentingViewController != nil)
            picker.dismiss(animated: false)
        }
    }

    @Test func pickerStartsThePhotoPickerAndHandsBackItemProviders() async throws {
        try await withDecoder {
            try await withMedia { _, documents in
                let root = UIViewController()
                _ = window(root)
                var configuration = PHPickerConfiguration(photoLibrary: .shared())
                configuration.selectionLimit = 3
                configuration.filter = .any(of: [.livePhotos, .images])
                let picker = PHPickerViewController(configuration: configuration)
                let log = PickerLog()
                picker.delegate = log
                root.present(picker, animated: false)
                try await wait(0.1)
                #expect(documents.media.count == 1)
                #expect(documents.media.first?.images == true)
                #expect(documents.media.first?.videos == false)
                #expect(documents.media.first?.limit == 3)

                let directory = FileManager.default.temporaryDirectory.appendingPathComponent("picked-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let file = directory.appendingPathComponent("photo.png")
                try Data([3, 2]).write(to: file)
                documents.pending?(.picked([PickedFile(path: file.path, name: "photo.png", mimeType: "image/png", sourceURI: "content://media/1")]))
                try await wait(0.1)
                #expect(log.stillPresented == [true])
                #expect(root.presentedViewController == nil)
                let result = try #require(log.results.first?.first)
                #expect(result.assetIdentifier == "content://media/1")
                #expect(result.itemProvider.canLoadObject(ofClass: UIImage.self))
                var loaded: UIImage?
                _ = result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                    DispatchQueue.main.async { loaded = object as? UIImage }
                }
                try await until { loaded != nil }
                #expect(loaded?.size == CGSize(width: 3, height: 2))
            }
        }
    }

    @Test func pickerWithoutTheLibraryHasNoIdentifiersAndCancelsEmpty() async throws {
        try await withMedia { _, documents in
            let root = UIViewController()
            _ = window(root)
            var configuration = PHPickerConfiguration()
            configuration.filter = .videos
            let picker = PHPickerViewController(configuration: configuration)
            let log = PickerLog()
            picker.delegate = log
            root.present(picker, animated: false)
            try await wait(0.1)
            #expect(documents.media.first?.images == false)
            #expect(documents.media.first?.videos == true)
            documents.pending?(.cancelled)
            try await wait(0.1)
            #expect(log.results.count == 1)
            #expect(log.results.first?.isEmpty == true)
            #expect(root.presentedViewController == nil)
            #expect(PHPickerFilter.any(of: [.images, .videos]) != PHPickerFilter.images)
        }
        // Compound filters: a subset of images is still some images.
        let stills = PHPickerFilter.all(of: [.images, .not(.screenshots)])
        #expect(stills.allows(video: false))
        #expect(!stills.allows(video: true))
        let mixed = PHPickerFilter.any(of: [.videos, stills])
        #expect(mixed.allows(video: false) && mixed.allows(video: true))
        #expect(!PHPickerFilter.not(.images).allows(video: false))
        #expect(PHPickerFilter.not(.images).allows(video: true))
        #expect(PHPickerFilter.not(.livePhotos).allows(video: false))
        // Without the services the delegate still hears, with nothing.
        let root = UIViewController()
        _ = window(root)
        let picker = PHPickerViewController(configuration: PHPickerConfiguration())
        let log = PickerLog()
        picker.delegate = log
        root.present(picker, animated: false)
        try await wait(0.2)
        #expect(log.results.count == 1)
    }

    // MARK: Playback

    @Test func playerLoadsPlaysAndReportsThroughObservation() async throws {
        try await withMedia { media, _ in
            let asset = AVURLAsset(url: URL(string: "https://example.com/clip.mp4")!, options: [AVURLAssetHTTPHeaderFieldsKey: ["X-Test": "1"]])
            let item = AVPlayerItem(asset: asset)
            var statuses: [AVPlayerItem.Status] = []
            let itemObservation: NSKeyValueObservation? = item.observe(\.status, options: [.initial]) { item, _ in statuses.append(item.status) }
            let player = AVPlayer(playerItem: item)
            var controls: [AVPlayer.TimeControlStatus] = []
            let observation = player.observe(\.timeControlStatus, options: [.new]) { _, change in
                if let value = change.newValue { controls.append(value) }
            }
            defer { observation.invalidate(); itemObservation?.invalidate() }
            #expect(player.status == .readyToPlay)
            let native = try #require(media.players.first)
            #expect(native.sources.last?.url == "https://example.com/clip.mp4")
            #expect(native.sources.last?.headers == ["X-Test": "1"])
            #expect(item.status == .unknown)
            #expect(item.duration.isIndefinite)

            player.play()
            #expect(player.rate == 1)
            #expect(player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
            #expect(native.plays == 0)
            native.onEvent?(.prepared(duration: 30, width: 640, height: 360))
            #expect(item.status == .readyToPlay)
            #expect(statuses == [.unknown, .readyToPlay])
            #expect(item.duration == CMTime(seconds: 30, preferredTimescale: 1000))
            #expect(item.presentationSize == CGSize(width: 640, height: 360))
            #expect(native.plays == 1)
            #expect(player.timeControlStatus == .playing)

            native.onEvent?(.buffering(true))
            #expect(player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
            #expect(player.reasonForWaitingToPlay == .toMinimizeStalls)
            native.onEvent?(.buffering(false))
            native.time = 4.25
            #expect(player.currentTime().seconds == 4.25)
            player.pause()
            #expect(native.pauses == 1)
            #expect(controls == [.waitingToPlayAtSpecifiedRate, .playing, .waitingToPlayAtSpecifiedRate, .playing, .paused])

            player.isMuted = true
            try await wait(0.05)
            #expect(native.volumes.last == 0)
        }
    }

    @Test func seeksCompleteAndReplaceEachOther() async throws {
        try await withMedia { media, _ in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            // Before the item is ready, the seek waits.
            let first = Box<Bool?>(nil), second = Box<Bool?>(nil)
            player.seek(to: CMTime(value: 2, timescale: 1)) { first.value = $0 }
            #expect(native.seeks.isEmpty)
            #expect(player.currentTime() == CMTime(value: 2, timescale: 1))
            player.seek(to: CMTime(value: 5, timescale: 1), toleranceBefore: .zero, toleranceAfter: .zero) { second.value = $0 }
            #expect(first.value == false)
            native.onEvent?(.prepared(duration: 10, width: 0, height: 0))
            #expect(native.seeks.count == 1)
            #expect(native.seeks.first?.seconds == 5)
            #expect(native.seeks.first?.exact == true)
            native.finishSeek()
            #expect(second.value == true)
            // An approximate seek once ready goes straight to the player.
            player.seek(to: CMTime(value: 1, timescale: 1))
            #expect(native.seeks.last?.seconds == 1)
            #expect(native.seeks.last?.exact == false)
        }
    }

    @Test func scrubbingCompletesOnlyTheLatestSeek() async throws {
        try await withMedia { media, _ in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 10, width: 0, height: 0))
            let first = Box<Bool?>(nil), second = Box<Bool?>(nil)
            player.seek(to: CMTime(value: 2, timescale: 1), toleranceBefore: .zero, toleranceAfter: .zero) { first.value = $0 }
            let firstID = try #require(native.seeks.last?.id)
            player.seek(to: CMTime(value: 7, timescale: 1), toleranceBefore: .zero, toleranceAfter: .zero) { second.value = $0 }
            #expect(first.value == false)
            #expect(native.seeks.count == 2)
            #expect(native.seeks.last?.id != firstID)
            // A completion for the replaced seek doesn't finish the latest one.
            native.onEvent?(.seekCompleted(id: firstID))
            #expect(second.value == nil)
            #expect(player.currentTime() == CMTime(value: 7, timescale: 1))
            native.finishSeek()
            #expect(second.value == true)
        }
    }

    @Test func hdrAndBackgroundPolicyMatchTheirTypes() {
        #expect(AVPlayer.availableHDRModes.isEmpty)
        #expect(!AVPlayer.availableHDRModes.contains(.hlg))
        let player = AVPlayer()
        #expect(player.audiovisualBackgroundPlaybackPolicy == .automatic)
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        #expect(player.audiovisualBackgroundPlaybackPolicy.rawValue == 2)
    }

    @Test func videoPausesInTheBackgroundUnlessAskedToContinue() async throws {
        try await withMedia { media, _ in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 10, width: 640, height: 360))
            player.play()
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            #expect(player.rate == 0)
            player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
            player.play()
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            #expect(player.rate == 1)
            // Sound only keeps playing.
            let audio = AVPlayer(url: URL(string: "https://example.com/a.m4a")!)
            try #require(media.players.last).onEvent?(.prepared(duration: 10, width: 0, height: 0))
            audio.play()
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            #expect(audio.rate == 1)
            player.pause()
        }
    }

    @Test func playingToTheEndNotifiesAndFollowsTheEndAction() async throws {
        try await withMedia { media, _ in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 3, width: 10, height: 10))
            var ended = 0
            let token = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: nil) { _ in
                ended += 1
            }
            defer { NotificationCenter.default.removeObserver(token) }
            player.play()
            native.onEvent?(.completed)
            #expect(ended == 1)
            #expect(player.rate == 0)
            #expect(player.currentTime() == CMTime(seconds: 3, preferredTimescale: 1000))

            // Looping: with no end action the app seeks back and keeps playing.
            player.actionAtItemEnd = .none
            player.seek(to: .zero)
            native.finishSeek()
            player.play()
            native.onEvent?(.completed)
            #expect(ended == 2)
            #expect(player.rate == 1)
        }
    }

    @Test func failuresAndPeriodicObservers() async throws {
        try await withMedia { media, _ in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 3, width: 10, height: 10))
            let ticks = Box<[Double]>([])
            let observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { ticks.value.append($0.seconds) }
            player.play()
            native.time = 0.5
            try await wait(0.3)
            #expect(ticks.value.count >= 2)
            #expect(ticks.value.last == 0.5)
            player.removeTimeObserver(observer)
            let count = ticks.value.count
            try await wait(0.2)
            #expect(ticks.value.count == count)

            var failed = 0
            let token = NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: nil) { _ in
                failed += 1
            }
            defer { NotificationCenter.default.removeObserver(token) }
            native.onEvent?(.failed(what: 1, extra: -1004))
            #expect(player.currentItem?.status == .failed)
            #expect((player.currentItem?.error as? NSError)?.domain == AVFoundationErrorDomain)
            #expect(failed == 1)
            #expect(player.timeControlStatus == .paused)

            // A new item starts over.
            player.replaceCurrentItem(with: AVPlayerItem(url: URL(string: "https://example.com/b.mp4")!))
            #expect(native.sources.last?.url == "https://example.com/b.mp4")
            #expect(player.currentItem?.status == .unknown)
            player.replaceCurrentItem(with: nil)
            #expect(native.sources.last?.url == nil)
        }
    }

    final class VideoView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    @Test func playerLayerPlacesTheVideoOverItsView() async throws {
        try await withMedia { media, _ in
            let root = UIViewController()
            let w = window(root)
            let view = VideoView(frame: CGRect(x: 20, y: 40, width: 160, height: 90))
            root.view.addSubview(view)
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            view.playerLayer.player = player
            view.playerLayer.videoGravity = .resizeAspectFill
            let native = try #require(media.players.first)
            try await until { native.visible.last == true }
            let scale = w.screen.scale
            let frame = try #require(native.frames.last)
            #expect(frame.x == Int((20 * scale).rounded()))
            #expect(frame.y == Int((40 * scale).rounded()))
            #expect(frame.width == Int((160 * scale).rounded()))
            #expect(frame.height == Int((90 * scale).rounded()))
            #expect(native.scalings.last == .aspectFill)

            native.onEvent?(.prepared(duration: 3, width: 320, height: 90))
            #expect(view.playerLayer.isReadyForDisplay)
            view.playerLayer.videoGravity = .resizeAspect
            #expect(view.playerLayer.videoRect == CGRect(x: 0, y: 22.5, width: 160, height: 45))

            // Moving, then hiding, follow the view.
            view.frame.origin.x = 30
            try await until { native.frames.last?.x == Int((30 * scale).rounded()) }
            #expect(native.frames.last?.x == Int((30 * scale).rounded()))
            view.isHidden = true
            try await until { native.visible.last == false }
            #expect(native.visible.last == false)
            view.isHidden = false
            try await until { native.visible.last == true }
            view.removeFromSuperview()
            try await until { native.visible.last == false }
            #expect(native.visible.last == false)
        }
    }

    @Test func aLayerOffScreenDoesntHideTheVideoOnScreen() async throws {
        try await withMedia { media, _ in
            let root = UIViewController()
            let w = window(root)
            let view = VideoView(frame: CGRect(x: 20, y: 40, width: 160, height: 90))
            root.view.addSubview(view)
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            view.playerLayer.player = player
            let native = try #require(media.players.first)
            try await until { native.visible.last == true }

            // A second layer for the same player, in no window (as one made for Picture in Picture is): the video
            // stays over the view that shows it, as it does on iOS.
            let offScreen = AVPlayerLayer(player: player)
            let settled = native.visible.count
            try await until { native.visible.count > settled }
            #expect(native.visible.last == true)
            #expect(native.frames.last?.x == Int((20 * w.screen.scale).rounded()))
            withExtendedLifetime(offScreen) {}

            // With the view gone too, nothing shows it.
            view.removeFromSuperview()
            try await until { native.visible.last == false }
            #expect(native.visible.last == false)
        }
    }

    @Test func playerViewControllerShowsItsPlayer() async throws {
        try await withMedia { media, _ in
            let controller = AVPlayerViewController()
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            controller.player = player
            controller.videoGravity = .resizeAspectFill
            _ = window(controller)
            let native = try #require(media.players.first)
            try await until { native.visible.last == true }
            #expect(native.visible.last == true)
            #expect(native.scalings.last == .aspectFill)
            #expect(controller.contentOverlayView != nil)
            #expect(controller.showsPlaybackControls)
            controller.showsPlaybackControls = false
            native.onEvent?(.prepared(duration: 3, width: 16, height: 9))
            #expect(controller.isReadyForDisplay)
        }
    }

    @Test func avMakeRectFitsTheAspectRatio() {
        #expect(AVMakeRect(aspectRatio: CGSize(width: 16, height: 9), insideRect: CGRect(x: 0, y: 0, width: 100, height: 100))
                == CGRect(x: 0, y: 21.875, width: 100, height: 56.25))
        #expect(AVMakeRect(aspectRatio: CGSize(width: 1, height: 2), insideRect: CGRect(x: 10, y: 10, width: 100, height: 100))
                == CGRect(x: 35, y: 10, width: 50, height: 100))
    }

    // MARK: Core Image and UIKit

    @Test func coreImageBridgesToUIKit() throws {
        let ci = CIImage(color: CIColor(color: .red)).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 3))
        let image = UIImage(ciImage: ci)
        #expect(image.size == CGSize(width: 4, height: 3))
        let cg = try #require(image.cgImage)
        #expect(Array(cg.bitmap.pixels[0..<4]) == [255, 0, 0, 255])
        let back = try #require(CIImage(image: image))
        #expect(back.extent == CGRect(x: 0, y: 0, width: 4, height: 3))
        let color = UIColor(ciColor: CIColor(red: 0, green: 0, blue: 1))
        var b: CGFloat = 0
        color.getRed(nil, green: nil, blue: &b, alpha: nil)
        #expect(b == 1)
        // Blurring and desaturating an image, as a background effect would.
        let effect = back.clampedToExtent().applyingGaussianBlur(sigma: 1).cropped(to: back.extent)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let rendered = try #require(CIContext(options: [.workingColorSpace: CGColorSpaceCreateDeviceRGB()]).createCGImage(effect, from: effect.extent))
        let p = Array(rendered.bitmap.pixels[0..<4])
        #expect(p[0] == p[1] && p[1] == p[2])
    }

    // MARK: Route picking, media selection and video export

    @Test func routePickerAndMediaSelectionValues() throws {
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 30, height: 30))
        #expect(picker.intrinsicContentSize == CGSize(width: 30, height: 30))
        #expect(picker.activeTintColor != nil)
        picker.prioritizesVideoDevices = true
        #expect(picker.prioritizesVideoDevices)
        let english = AVPlaybackUserInterfaceMediaSelectionOption(displayName: "English", identifier: "en", language: Locale.Language(identifier: "en"),
                                                                  mediaCharacteristics: [.legible])
        #expect(english.displayName == "English")
        #expect(english.mediaCharacteristics == [.legible])
        let archived = try NSKeyedArchiver.archivedData(withRootObject: english, requiringSecureCoding: true)
        let restored = try #require(try NSKeyedUnarchiver.unarchivedObject(ofClass: AVPlaybackUserInterfaceMediaSelectionOption.self, from: archived))
        #expect(restored.identifier == "en")
        #expect(restored.isEqual(english))
        let item = AVPlayerItem(url: URL(string: "https://example.com/v.mp4")!)
        #expect(item.externalMetadata.isEmpty)
        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = "Trailer" as NSString
        item.externalMetadata = [title]
        #expect(item.externalMetadata.count == 1)
        #expect(AVPlayerViewController.mediaCharacteristicsForSupportedCustomMediaSelectionSchemes.isEmpty)
    }

    @Test func exportsLibraryVideos() async throws {
        try await withMedia { media, _ in
            media.library = [Self.asset("content://media/video/7", video: true, created: 2), Self.asset("content://media/image/8", created: 1)]
            media.grants[.photoLibrary] = .granted
            let video = PHAsset.fetchAssets(with: .video, options: nil)[0]
            let image = PHAsset.fetchAssets(with: .image, options: nil)[0]
            let session = Box<AVAssetExportSession?>(nil), failure = Box<[AnyHashable: Any]?>(nil)
            let first = Box(false), second = Box(false)
            PHImageManager.default().requestExportSession(forVideo: video, options: nil, exportPreset: AVAssetExportPresetPassthrough) { s, _ in
                session.value = s
                first.value = true
            }
            PHImageManager.default().requestExportSession(forVideo: image, options: nil, exportPreset: AVAssetExportPresetPassthrough) { _, info in
                failure.value = info
                second.value = true
            }
            try await until { first.value && second.value }
            #expect(session.value?.presetName == AVAssetExportPresetPassthrough)
            #expect((session.value?.asset as? AVURLAsset)?.url.absoluteString == "content://media/video/7")
            #expect(failure.value?[PHImageErrorKey] != nil)
        }
    }
}
}
