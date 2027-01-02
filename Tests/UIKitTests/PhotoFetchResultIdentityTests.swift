import Foundation
@testable import Photos
import Testing
import UIKitPlatform
import UniformTypeIdentifiers

@Suite struct PhotoFetchResultIdentityTests {
    @available(*, deprecated)
    @Test func unnamedFilesKeepTheMediaFamilyAndLocalIdentifier() {
        for isVideo in [false, true] {
            let record = LibraryAsset(identifier: "unnamed", isVideo: isVideo)
            let resource = PHAssetResource(record)
            #expect(resource.originalFilename.isEmpty)
            #expect(resource.filename == nil)
            #expect(resource.contentType == (isVideo ? UTType.movie : UTType.image))
            #expect(resource.assetLocalIdentifier == "unnamed")
        }
    }

    @Test func plainObjectsUseReferenceIdentityForInsertionAndRemoval() {
        final class Item {}
        let removed = Item(), kept = Item(), inserted = Item()
        let before = PHFetchResult<Item>(objects: [removed, kept], query: nil)
        let after = PHFetchResult<Item>(objects: [kept, inserted], query: nil)
        #expect(before.index(of: kept) == 1)
        #expect(before.index(of: inserted) == NSNotFound)
        let changes = PHFetchResultChangeDetails(from: before, to: after, changedObjects: [kept])
        #expect(changes.removedObjects.first === removed)
        #expect(changes.changedObjects.first === kept)
        #expect(changes.insertedObjects.first === inserted)
    }
}
