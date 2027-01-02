import Foundation
import Testing
import UIKitPlatform
import Photos
import UniformTypeIdentifiers
import AVFoundation
@testable import UIKit

private final class AvailabilityMonitor: PHPhotoLibraryAvailabilityObserver {
    var events = 0
    func photoLibraryDidBecomeUnavailable(_ photoLibrary: PHPhotoLibrary) { events += 1 }
}

extension SharedStateTests {
@MainActor @Suite struct PhotoLibraryJourneyTests {
    private let still = "content://library/photos/1"
    private let clip = "content://library/clips/2"

    private func installLibrary() {
        let media = FolderMedia()
        media.library = [
            LibraryAsset(identifier: still, mimeType: "image/png", pixelWidth: 80, pixelHeight: 60,
                         creationDate: 100, modificationDate: 120, name: "Screenshot.png",
                         albumIdentifier: "a", albumName: "Samples"),
            LibraryAsset(identifier: clip, isVideo: true, mimeType: "video/mp4", pixelWidth: 120, pixelHeight: 80,
                         creationDate: 200, duration: 2, name: "clip.mp4",
                         albumIdentifier: "a", albumName: "Samples")
        ]
        media.locations[still] = (40, -74)
        MediaServicesOverride.media = media
        MediaPlatform.resetAsked(.photoLibrary)
    }

    private func removeLibrary() {
        MediaServicesOverride.media = nil
        MediaPlatform.resetAsked(.photoLibrary)
    }

    @Test func fetchChangesKeepIdentifiersAndSelectionAcrossAlbumViews() throws {
        installLibrary()
        defer { removeLibrary() }
        let initial = PHAsset.fetchAssets(withLocalIdentifiers: [still], options: nil)
        let updated = PHAsset.fetchAssets(withLocalIdentifiers: [still, clip], options: nil)
        let photo = try #require(initial.firstObject)
        let index = updated.index(of: photo, in: NSRange(location: 0, length: 2))
        try #require(index != NSNotFound)
        #expect(Set([photo, updated[index]]).count == 1)
        #expect(updated.index(of: photo, in: NSRange(location: 1 - index, length: 1)) == NSNotFound)
        var visited: [Int] = []
        updated.enumerateObjects(options: .reverse) { _, i, stop in
            visited.append(i)
            stop.pointee = true
        }
        #expect(visited == [1])
        visited.removeAll()
        updated.enumerateObjects(at: IndexSet([0, 1, 5]), options: .reverse) { _, i, _ in visited.append(i) }
        #expect(visited == [1, 0])
        #expect(updated.count == 2)
        let delta = PHFetchResultChangeDetails(from: initial, to: updated, changedObjects: [photo])
        #expect(delta.changedObjects.map(\.localIdentifier) == [still])
        #expect(delta.insertedObjects.map(\.localIdentifier) == [clip])
        #expect(PHChange().changeDetails(for: photo) == nil)
        #expect(PHFetchResultChangeDetails<PHAsset>().insertedObjects.isEmpty)
        #expect(PHFetchResult<PHAsset>().count == 0)
        #expect(PHAsset.fetchAssets(withBurstIdentifier: still, options: nil).count == 0)
    }

    @Test func transientFolderPreservesMembersAndDoesNotPersist() throws {
        installLibrary()
        defer { removeLibrary() }
        let all = PHCollection.fetchTopLevelUserCollections(with: nil)
        let folder = PHCollectionList.transientCollectionList(withCollectionsFetchResult: all, title: "Selections")
        #expect(folder.canContainCollections && !folder.canContainAssets)
        #expect(folder.collectionListType == .folder)
        #expect(folder.collectionListSubtype == .regularFolder)
        #expect(folder.startDate == nil && folder.endDate == nil && folder.modificationDate == nil)
        #expect(folder.localizedLocationNames.isEmpty)
        #expect(!folder.canPerform(.rename))
        let members = PHCollection.fetchCollections(in: folder, options: nil)
        let album = try #require(members.firstObject as? PHAssetCollection)
        #expect(album.assetCollectionType == .album)
        #expect(album.canContainAssets && !album.canContainCollections)
        #expect(album.startDate == Date(timeIntervalSince1970: 100))
        #expect(album.endDate == Date(timeIntervalSince1970: 200))
        #expect(album.modificationDate == album.endDate)
        #expect(album.approximateLocation == nil && album.localizedLocationNames.isEmpty)
        #expect(album.localizedTitle == "Samples")
        #expect(PHCollectionList.fetchCollectionListsContaining(album, options: nil).count == 0)
        #expect(PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [folder.localIdentifier], options: nil).count == 0)
        #expect(PHCollectionList.fetchCollectionLists(with: .folder, subtype: .any, options: nil).count == 0)
        #expect(PHAssetCollection.fetchMoments(inMomentList: folder, options: nil).count == 0)
        #expect(PHAssetCollection.fetchMoments(with: nil).count == 0)
        #expect(PHCollectionList.fetchMomentLists(with: .any, containingMoment: album, options: nil).count == 0)
        #expect(PHCollectionList.fetchMomentLists(with: .any, options: nil).count == 0)
    }

    @Test func photoMetadataTravelsFromResourceThroughEditingOutput() async throws {
        installLibrary()
        defer { removeLibrary() }
        let photo = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [still], options: nil).firstObject)
        #expect(photo.modificationDate == Date(timeIntervalSince1970: 120))
        #expect(photo.sourceType == .typeUserLibrary && photo.rating == .unset)
        #expect(!photo.isHidden && !photo.canPerform(.content))
        #expect(photo.pixelWidth == 80 && photo.pixelHeight == 60)
        #expect(photo.playbackVariation == .none)
        #expect(!photo.representsBurst && photo.burstIdentifier == nil)
        #expect(photo.burstSelectionTypes == PHAssetBurstSelectionType(rawValue: 0))
        #expect(!photo.hasAdjustments && photo.adjustmentsState == .none)
        #expect(photo.adjustmentFormatIdentifier == nil && photo.adjustmentTimestamp == nil)
        #expect(photo.originalResourceChoice == .compressed)
        #expect(photo.extendedMetadata.originalFilename == "Screenshot.png")
        let original = try #require(PHAssetResource.assetResources(for: photo).first)
        #expect(original.originalFilename == "Screenshot.png")
        #expect(original.pixelWidth == photo.pixelWidth && original.pixelHeight == photo.pixelHeight)
        #expect(original.uniformTypeIdentifier == UTType.png.identifier)
        let request = PHAssetResourceRequestOptions()
        #expect(!request.isNetworkAccessAllowed)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try await PHAssetResourceManager.default().writeData(for: original, toFile: url, options: request)
        let editing = try await editingInput(photo)
        #expect(editing.mediaSubtypes.contains(.photoScreenshot))
        #expect(editing.creationDate == photo.creationDate)
        #expect(editing.location?.coordinate.longitude == -74)
        #expect(editing.contentType == .png)
        #expect(editing.uniformTypeIdentifier == original.uniformTypeIdentifier)
        #expect(editing.playbackStyle == .image)
        #expect(editing.adjustmentData == nil && editing.displaySizeImage == nil)
        #expect(editing.fullSizeImageOrientation == 1 && editing.audiovisualAsset == nil)
        let file = try #require(editing.fullSizeImageURL)
        #expect(try Data(contentsOf: file) == Data(contentsOf: url))
        let output = PHContentEditingOutput(contentEditingInput: editing)
        defer { try? FileManager.default.removeItem(at: output.renderedContentURL.deletingLastPathComponent()) }
        #expect(output.supportedRenderedContentTypes == [.jpeg, .heic, .png])
        let rendered = try output.renderedContentURL(for: .png)
        #expect(UTType(filenameExtension: rendered.pathExtension) == .png)
        #expect(throws: (any Error).self) { try output.renderedContentURL(for: .movie) }
    }

    private func editingInput(_ asset: PHAsset) async throws -> PHContentEditingInput {
        let options = PHContentEditingInputRequestOptions()
        options.skipsDisplaySizeImage = true
        let input: PHContentEditingInput? = await withCheckedContinuation { continuation in
            asset.requestContentEditingInput(with: options) { value, _ in continuation.resume(returning: value) }
        }
        return try #require(input)
    }

    @Test func playerAndEditingRequestsResolveOnlyTheVideoURL() async throws {
        installLibrary()
        defer { removeLibrary() }
        let video = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [clip], options: nil).firstObject)
        let photo = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [still], options: nil).firstObject)
        let input = try await editingInput(video)
        #expect((input.audiovisualAsset as? AVURLAsset)?.url.absoluteString == clip)
        #expect((input.avAsset as? AVURLAsset)?.url.absoluteString == clip)
        let output = PHContentEditingOutput(contentEditingInput: input)
        defer { try? FileManager.default.removeItem(at: output.renderedContentURL.deletingLastPathComponent()) }
        #expect(output.supportedRenderedContentTypes == [.quickTimeMovie, .mpeg4Movie])
        let options = PHVideoRequestOptions()
        let manager = PHCachingImageManager()
        manager.startCachingImages(for: [photo], targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit, options: nil)
        let item: AVPlayerItem? = await withCheckedContinuation { continuation in
            manager.requestPlayerItem(forVideo: video, options: options) { value, _ in continuation.resume(returning: value) }
        }
        #expect((item?.asset as? AVURLAsset)?.url.absoluteString == clip)
        let movie: AVAsset? = await withCheckedContinuation { continuation in
            manager.requestAVAsset(forVideo: video, options: options) { value, _, _ in continuation.resume(returning: value) }
        }
        #expect((movie as? AVURLAsset)?.url.absoluteString == clip)
        let code: Int? = await withCheckedContinuation { continuation in
            manager.requestAVAsset(forVideo: photo, options: options) { _, _, info in
                continuation.resume(returning: (info?[PHImageErrorKey] as? NSError)?.code)
            }
        }
        #expect(code == PHPhotosError.requestNotSupportedForAsset.rawValue)
        manager.stopCachingImages(for: [photo], targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit, options: nil)
        manager.stopCachingImagesForAllAssets()
    }

    @Test func authorizationAndPickerRefreshPreserveLibraryAvailability() async {
        installLibrary()
        defer { removeLibrary() }
        let monitor = AvailabilityMonitor()
        let library = PHPhotoLibrary.shared()
        library.register(monitor)
        defer { library.unregisterAvailabilityObserver(monitor) }
        let status: PHAuthorizationStatus = await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization { continuation.resume(returning: $0) }
        }
        #expect(status == .authorized)
        let presenter = UIViewController()
        let ids: [String] = await withCheckedContinuation { continuation in
            library.presentLimitedLibraryPicker(from: presenter) { continuation.resume(returning: $0) }
        }
        let refreshed = await library.presentLimitedLibraryPicker(from: presenter)
        #expect(ids.isEmpty && refreshed.isEmpty)
        #expect(library.unavailabilityReason == nil && monitor.events == 0)
    }
}
}
