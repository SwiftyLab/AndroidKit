import Foundation
@testable import Photos
import Rasterizer
import Testing
import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct AlbumServiceEdgeTests {
        @Test func aReorderedLibraryRequiresAReloadAndKeepsFilteredSnapshotsConsistent() async throws {
            let saved = MediaServicesOverride.media
            let media = FolderMedia()
            let image = LibraryAsset(identifier: "page", mimeType: "image/png", name: "page.png", albumIdentifier: "drafts")
            let clip = LibraryAsset(identifier: "clip", isVideo: true, mimeType: "video/mp4", name: "clip.mp4",
                                    albumIdentifier: "clips", albumName: "Video")
            media.library = [image, clip]
            MediaServicesOverride.media = media
            defer { MediaServicesOverride.media = saved }
            let authorization = await withCheckedContinuation { done in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { done.resume(returning: $0) }
            }
            #expect(authorization == .authorized)
            let all = PHAsset.fetchAssets(with: nil)
            #expect(all.firstObject?.localIdentifier == "clip")
            let images = PHAsset.fetchAssets(with: .image, options: nil)
            let videos = PHAsset.fetchAssets(with: .video, options: nil)
            media.library = [clip, image]
            let snapshot = _PHLibrarySnapshot()
            let change = PHChange(snapshot: snapshot)
            let reload = try #require(change.changeDetails(for: all))
            #expect(!reload.hasIncrementalChanges && reload.removedIndexes == nil)
            #expect(reload.changedIndexes == nil && reload.insertedIndexes == nil)
            #expect(reload.fetchResultAfterChanges.firstObject?.localIdentifier == "page")
            #expect(change.changeDetails(for: images) == nil)
            #expect(change.changeDetails(for: videos) == nil)
            let unrestricted = _PHQuery(mediaTypes: nil, identifiers: nil, options: nil).run(snapshot)
            #expect(unrestricted.map(\.localIdentifier) == ["page", "clip"])

            let options = PHFetchOptions()
            options.predicate = NSPredicate { value, _ in (value as? PHAssetCollection)?.localizedTitle == nil }
            let folders = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options)
            let unnamed = try #require(folders.firstObject)
            #expect(folders.count == 1 && unnamed.localizedTitle == nil)
            #expect(PHAsset.fetchAssets(in: unnamed, options: nil).firstObject?.localIdentifier == "page")
            let recent = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumRecentlyAdded, options: nil)
            let album = try #require(recent.firstObject)
            #expect(PHAsset.fetchAssets(in: album, options: nil).count == 0)
        }
    }
}
