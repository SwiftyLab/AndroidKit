import Testing
import Foundation
import UIKitPlatform
import CoreLocation
import Photos
import UniformTypeIdentifiers
@testable import UIKit

// Photos' albums, smart albums, resources, content editing and change details, over a fake MediaStore that
// also hands back original files and locations.

/// A granted library whose items are in folders; originals are a few bytes named after the item.
final class FolderMedia: MediaServices, @unchecked Sendable {
    var library: [LibraryAsset] = []
    var onLibraryChange: (() -> Void)?
    var copies: [String] = []
    var locations: [String: (latitude: Double, longitude: Double)] = [:]

    func permission(_ permission: MediaPermission) -> MediaPermissionGrant { .granted }
    func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool {
        completion(.granted)
        return true
    }
    func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset] { library.filter { $0.isVideo ? videos : images } }
    func libraryAssets(identifiers: [String]) -> [LibraryAsset] {
        identifiers.compactMap { id in library.first { $0.identifier == id } }
    }
    func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String? { nil }
    func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String, completion: @escaping (Bool) -> Void) -> Bool {
        completion(false)
        return true
    }
    func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool { false }
    func makePlayer() -> (any MediaPlayerHandle)? { nil }

    func copyOriginal(identifier: String, to path: String) -> Bool {
        guard library.contains(where: { $0.identifier == identifier }) else { return false }
        copies.append(identifier)
        return FileManager.default.createFile(atPath: path, contents: Data("original \(identifier)".utf8))
    }

    func location(identifier: String) -> (latitude: Double, longitude: Double)? { locations[identifier] }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PhotosCollectionsTests {
    private func withLibrary<T>(_ body: (FolderMedia) async throws -> T) async rethrows -> T {
        let media = FolderMedia()
        let now = Date().timeIntervalSince1970
        media.library = [
            LibraryAsset(identifier: "3", isVideo: true, mimeType: "video/mp4", pixelWidth: 640, pixelHeight: 360, creationDate: now - 10,
                         duration: 4, name: "clip.mp4", albumIdentifier: "cam", albumName: "Camera", addedDate: now - 10, fileSize: 9),
            LibraryAsset(identifier: "2", mimeType: "image/png", pixelWidth: 100, pixelHeight: 200, creationDate: now - 100,
                         name: "Screenshot_1.png", albumIdentifier: "shots", albumName: "Screenshots", addedDate: now - 100, fileSize: 10),
            LibraryAsset(identifier: "1", mimeType: "image/jpeg", pixelWidth: 400, pixelHeight: 300, creationDate: 1000, isFavorite: true,
                         name: "a.jpg", albumIdentifier: "cam", albumName: "Camera", addedDate: 1000, fileSize: 10),
        ]
        MediaServicesOverride.media = media
        MediaPlatform.resetAsked(.photoLibrary)
        defer {
            MediaServicesOverride.media = nil
            MediaPlatform.resetAsked(.photoLibrary)
        }
        return try await body(media)
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(nanoseconds: 20_000_000) }
    }

    @Test func foldersAreAlbums() async throws {
        await withLibrary { _ in
            let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            #expect(albums.count == 2)
            // Newest asset first.
            #expect(albums[0].localizedTitle == "Camera")
            #expect(albums[0].estimatedAssetCount == 2)
            #expect(albums[0].assetCollectionSubtype == .albumRegular)
            #expect(albums[1].localizedTitle == "Screenshots")

            let inCamera = PHAsset.fetchAssets(in: albums[0], options: nil)
            #expect(inCamera.count == 2)
            #expect(Set((0..<inCamera.count).map { inCamera[$0].localIdentifier }) == ["1", "3"])
            #expect(PHAsset.fetchKeyAssets(in: albums[0], options: nil)?.count == 1)

            let again = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albums[1].localIdentifier], options: nil)
            #expect(again.firstObject?.localizedTitle == "Screenshots")

            let asset = PHAsset.fetchAssets(withLocalIdentifiers: ["2"], options: nil)[0]
            let containing = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
            #expect(containing.count == 1)
            #expect(containing.firstObject?.localizedTitle == "Screenshots")
            #expect(PHCollection.fetchTopLevelUserCollections(with: nil).count == 2)
        }
    }

    @Test func smartAlbumsFilterTheLibrary() async throws {
        await withLibrary { _ in
            func count(_ subtype: PHAssetCollectionSubtype) -> Int {
                let found = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil)
                return found.firstObject.map { PHAsset.fetchAssets(in: $0, options: nil).count } ?? -1
            }
            #expect(count(.smartAlbumUserLibrary) == 3)
            #expect(count(.smartAlbumFavorites) == 1)
            #expect(count(.smartAlbumVideos) == 1)
            #expect(count(.smartAlbumScreenshots) == 1)
            #expect(count(.smartAlbumRecentlyAdded) == 2)
            // Smart albums Android has nothing for aren't listed.
            #expect(count(.smartAlbumLivePhotos) == -1)

            let assets = PHAsset.fetchAssets(withLocalIdentifiers: ["1", "2"], options: nil)
            let transient = PHAssetCollection.transientAssetCollection(withAssetFetchResult: assets, title: "Picked")
            #expect(transient.localizedTitle == "Picked")
            #expect(PHAsset.fetchAssets(in: transient, options: nil).count == 2)
            let list = PHCollectionList.transientCollectionList(with: [transient], title: "List")
            #expect(PHCollection.fetchCollections(in: list, options: nil).count == 1)
        }
    }

    @Test func resourcesReadTheOriginalFile() async throws {
        try await withLibrary { media in
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: ["1"], options: nil)[0]
            let resources = PHAssetResource.assetResources(for: asset)
            #expect(resources.count == 1)
            #expect(resources[0].type == .photo)
            #expect(resources[0].filename == "a.jpg")
            #expect(resources[0].contentType == .jpeg)

            let received = Box<Data>(Data()), finished = Box<Bool>(false), failure = Box<(any Error)?>(nil)
            PHAssetResourceManager.default().requestData(for: resources[0], options: nil, dataReceivedHandler: { received.value.append($0) },
                                                         completionHandler: { failure.value = $0; finished.value = true })
            try await until { finished.value }
            #expect(failure.value == nil)
            #expect(String(decoding: received.value, as: UTF8.self) == "original 1")

            let target = FileManager.default.temporaryDirectory.appendingPathComponent("res-\(UUID().uuidString).jpg")
            defer { try? FileManager.default.removeItem(at: target) }
            try await PHAssetResourceManager.default().writeData(for: resources[0], toFile: target, options: nil)
            #expect(FileManager.default.contents(atPath: target.path) == Data("original 1".utf8))
            // An existing file isn't replaced.
            await #expect(throws: (any Error).self) {
                try await PHAssetResourceManager.default().writeData(for: resources[0], toFile: target, options: nil)
            }
            #expect(media.copies == ["1", "1"])
        }
    }

    @Test func locationsAndContentEditing() async throws {
        try await withLibrary { media in
            media.locations["1"] = (48.85, 2.35)
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: ["1"], options: nil)[0]
            #expect(asset.location?.coordinate.latitude == 48.85)
            #expect(PHAsset.fetchAssets(withLocalIdentifiers: ["2"], options: nil)[0].location == nil)

            let options = PHContentEditingInputRequestOptions()
            options.skipsDisplaySizeImage = true
            let input = Box<PHContentEditingInput?>(nil), done = Box<Bool>(false)
            asset.requestContentEditingInput(with: options) { result, _ in input.value = result; done.value = true }
            try await until { done.value }
            let editing = try #require(input.value)
            #expect(editing.mediaType == .image)
            let url = try #require(editing.fullSizeImageURL)
            #expect(FileManager.default.contents(atPath: url.path) == Data("original 1".utf8))

            let output = PHContentEditingOutput(contentEditingInput: editing)
            output.adjustmentData = PHAdjustmentData(formatIdentifier: "com.example.filter", formatVersion: "1", data: Data([1]))
            #expect(UTType(filenameExtension: output.renderedContentURL.pathExtension) == .jpeg)

            // Saving an edit isn't something Android lets an app do: the change set fails.
            await #expect(throws: (any Error).self) {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: asset).contentEditingOutput = output
                }
            }
            await #expect(throws: (any Error).self) {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: asset).rating = .five
                }
            }
        }
    }

    @Test func changeDetailsBetweenTwoResults() async throws {
        await withLibrary { _ in
            let before = PHAsset.fetchAssets(withLocalIdentifiers: ["1", "2"], options: nil)
            let after = PHAsset.fetchAssets(withLocalIdentifiers: ["2", "3"], options: nil)
            let details = PHFetchResultChangeDetails(from: before, to: after, changedObjects: [after[0]])
            #expect(details.hasIncrementalChanges)
            #expect(details.removedIndexes == IndexSet(integer: 0))
            #expect(details.insertedIndexes == IndexSet(integer: 1))
            #expect(details.changedIndexes == IndexSet(integer: 0))
            #expect(PHPhotosError.Code.limitExceeded.rawValue == 3304)
            #expect(PHPhotosError.accessUserDenied == .accessUserDenied)
        }
    }
}
}
