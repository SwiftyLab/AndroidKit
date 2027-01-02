import Foundation
import Testing
import Photos
import UIKitPlatform
import UniformTypeIdentifiers
@testable import PhotosUI
@testable import UIKit

@MainActor private final class PickerRecorder: NSObject, PHPickerViewControllerDelegate, PHLivePhotoViewDelegate {
    var selections: [[PHPickerResult]] = []
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        selections.append(results)
    }
}

extension SharedStateTests {
@MainActor @Suite struct PhotoPickerJourneyTests {
    @Test func pickerUpdatesKeepInitialConfigurationAndResultsHaveProviderIdentity() {
        var settings = PHPickerConfiguration(photoLibrary: .shared())
        settings.filter = .playbackStyle(.videoLooping)
        settings.selectionLimit = 2
        settings.preselectedAssetIdentifiers = ["a", "b"]
        settings.disabledCapabilities = [.stagingArea, .collectionNavigation, .selectionActions,
                                         .sensitivityAnalysisIntervention, .automaticInteractiveDismissal,
                                         .automaticPreferredContentSize]
        settings.metadataOptions = [.removeCaptions, .removeAppleReferenceImage]
        settings.aspectRatio = PHPickerAspectRatio(1.5)
        let picker = PHPickerViewController(configuration: settings)
        let recorder = PickerRecorder()
        picker.delegate = recorder
        var update = PHPickerConfiguration.Update()
        update.selectionLimit = 4
        update.searchText = PHPickerSearchText("harbor")
        update.title = "Select clips"
        var replacement = update
        replacement.selectionLimit = 6
        #expect(Set([update, replacement, update]).count == 2)
        picker.updatePicker(using: update)
        #expect(picker._current.searchText == update.searchText)
        #expect(picker._current.selectionLimit == 4)
        #expect(picker.configuration.selectionLimit == 2)
        #expect(picker._current.disabledCapabilities.rawValue == 126)
        #expect(picker._current.metadataOptions.rawValue == 6)
        #expect(Set([picker.configuration, settings]).count == 1)
        #expect(Set([PHPickerAspectRatio.device, PHPickerAspectRatio(1.5), settings.aspectRatio!]).count == 2)
        #expect(Set([PHPickerFilter.playbackStyle(.image), .images, .playbackStyle(.video), .videos]).count == 2)
        #expect(picker.configuration.filter == .videos)
        picker.moveAsset(withIdentifier: "a", afterAssetWithIdentifier: "b")
        picker.deselectAssets(withIdentifiers: ["b"])
        #expect(picker._current.preselectedAssetIdentifiers == ["a", "b"])
        picker.delegate?.pickerDidPerformPrimaryAction(picker)
        picker.delegate?.pickerDidPerformSecondaryAction(picker)
        #expect(recorder.selections.isEmpty)
        let provider = NSItemProvider()
        let a = PHPickerResult(itemProvider: provider, assetIdentifier: "a")
        let same = PHPickerResult(itemProvider: provider, assetIdentifier: "a")
        let other = PHPickerResult(itemProvider: NSItemProvider(), assetIdentifier: "a")
        picker.delegate?.picker(picker, didFinishPicking: [a, same, other])
        #expect(Set(recorder.selections.flatMap { $0 }).count == 2)
    }

    @Test func resourcesCreateSeparateItemsAndRejectUnsupportedBatchesBeforeSaving() throws {
        let media = FakeMedia()
        let previous = MediaServicesOverride.media
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = previous }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        try Data([0, 0, 0, 8]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let photo = NSNumber(value: PHAssetResourceType.photo.rawValue)
        let video = NSNumber(value: PHAssetResourceType.video.rawValue)
        #expect(PHAssetCreationRequest.supportsAssetResourceTypes([photo, video]))
        #expect(!PHAssetCreationRequest.supportsAssetResourceTypes([NSNumber(value: PHAssetResourceType.audio.rawValue)]))
        let library = PHPhotoLibrary.shared()
        var placeholder: PHObjectPlaceholder?
        let data = Data([0x89, 0x50, 0x4e, 0x47])
        try library.performChangesAndWait {
            let request = PHAssetCreationRequest.forAsset()
            placeholder = request.placeholderForCreatedAsset
            let options = PHAssetResourceCreationOptions()
            options.contentType = .png
            options.originalFilename = "still.png"
            request.addResource(with: .photo, data: data, options: options)
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        }
        let created = try #require(placeholder)
        let output = PHContentEditingOutput(placeholderForCreatedAsset: created)
        defer { try? FileManager.default.removeItem(at: output.renderedContentURL.deletingLastPathComponent()) }
        #expect(output.defaultRenderedContentType == .jpeg)
        #expect(media.saved.value.map(\.mime) == ["image/png", "video/mp4"])
        #expect(media.saved.value.map(\.video) == [false, true])
        do {
            try library.performChangesAndWait {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
                request.addResource(with: .video, fileURL: url, options: nil)
            }
            Issue.record("Expected the two-resource request to be rejected")
        } catch {
            #expect((error as NSError).domain == PHPhotosErrorDomain)
            #expect((error as NSError).code == PHPhotosError.changeNotSupported.rawValue)
        }
        #expect(media.saved.value.count == 2)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func existingItemEditsFailWithoutChangingLibraryContents() throws {
        let media = FolderMedia()
        media.library = [LibraryAsset(identifier: "old", name: "original.jpg")]
        let previous = MediaServicesOverride.media
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = previous }
        let original = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["old"], options: nil).firstObject)
        let changes: [(PHAssetChangeRequest) -> Void] = [
            { $0.addKeyword("sample") }, { $0.removeKeyword("sample") },
            { $0.revertAssetContentToOriginal() }, { $0.revertAssetContent(to: .compressed) }
        ]
        for change in changes {
            do {
                try PHPhotoLibrary.shared().performChangesAndWait { change(PHAssetChangeRequest(for: original)) }
                Issue.record("Expected existing asset edits to be rejected")
            } catch {
                #expect((error as NSError).code == PHPhotosError.changeNotSupported.rawValue)
            }
        }
        #expect(original.extendedMetadata.keywords.isEmpty)
        #expect(media.library.count == 1)
    }

    @Test func frameworkErrorsRemainDistinctWhenBridged() {
        let codes = [
            PHPhotosError.internalError, PHPhotosError.userCancelled, PHPhotosError.libraryVolumeOffline,
            PHPhotosError.relinquishingLibraryBundleToWriter, PHPhotosError.switchingSystemPhotoLibrary,
            PHPhotosError.networkAccessRequired, PHPhotosError.networkError, PHPhotosError.identifierNotFound,
            PHPhotosError.multipleIdentifiersFound, PHPhotosError.changeNotSupported, PHPhotosError.operationInterrupted,
            PHPhotosError.invalidResource, PHPhotosError.missingResource, PHPhotosError.notEnoughSpace,
            PHPhotosError.requestNotSupportedForAsset, PHPhotosError.limitExceeded, PHPhotosError.accessRestricted,
            PHPhotosError.accessUserDenied, PHPhotosError.libraryInFileProviderSyncRoot,
            PHPhotosError.persistentChangeTokenExpired, PHPhotosError.persistentChangeDetailsUnavailable
        ]
        #expect(PHPhotosError.invalid == PHPhotosError.internalError)
        let errors = codes.map { PHPhotosError($0, userInfo: ["asset": "a"]) }
        #expect(Set(errors + errors).count == codes.count)
        for error in errors {
            let bridged = error as NSError
            #expect(bridged.domain == PHPhotosErrorDomain)
            #expect(bridged.code == error.code.rawValue)
            #expect(bridged.userInfo["asset"] as? String == "a")
        }
        let pickerCodes = [
            PHPhotosUIError.assetCollectionNotFound, PHPhotosUIError.assetCollectionNotWritable,
            PHPhotosUIError.assetCollectionCreationFailed, PHPhotosUIError.sharedAlbumMigrationInProgress,
            PHPhotosUIError.iCloudPhotosNotEnabled
        ]
        let uiErrors = pickerCodes.map { PHPhotosUIError($0, userInfo: ["album": "samples"]) }
        #expect(Set(uiErrors + uiErrors).count == 5)
        for error in uiErrors {
            #expect(error.userInfo["album"] as? String == "samples")
            #expect((error as NSError).domain == PHPhotosUIErrorDomain)
        }
    }
}
}
