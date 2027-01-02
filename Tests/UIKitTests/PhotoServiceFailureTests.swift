import AVFoundation
import Foundation
@testable import Photos
@testable import PhotosUI
import Testing
import UIKit
import UIKitPlatform
import UniformTypeIdentifiers

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct PhotoServiceFailureTests {
        @Test func missingMediaServiceReportsBothThumbnailAndEditingFailures() async throws {
            let saved = Platforms.current
            let previous = MediaServicesOverride.media
            Platforms.current = HeadlessPlatform(fontDirectories: ["build/fonts"])
            MediaServicesOverride.media = nil
            defer {
                MediaServicesOverride.media = previous
                Platforms.current = saved
            }
            let snapshot = _PHLibrarySnapshot()
            #expect(snapshot.assets(identifiers: ["detached", "missing"]).isEmpty)
            let asset = PHAsset(LibraryAsset(identifier: "detached", mimeType: "image/x-sample-card"))
            let options = PHImageRequestOptions()
            options.isSynchronous = true
            var failure: NSError?
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 20, height: 20),
                                                  contentMode: .aspectFit, options: options) { image, info in
                #expect(image == nil)
                failure = info?[PHImageErrorKey] as? NSError
            }
            let thumbnail = try #require(failure)
            let missing: NSError? = await withCheckedContinuation { done in
                asset.requestContentEditingInput(with: nil) { input, info in
                    #expect(input == nil)
                    #expect(info[PHContentEditingInputResultIsInCloudKey] as? Bool == false)
                    done.resume(returning: info[PHContentEditingInputErrorKey] as? NSError)
                }
            }
            #expect(missing?.domain == thumbnail.domain && missing?.code == thumbnail.code)
        }

        @Test func missingStillFileCannotCreateALivePhotoOrItsVideo() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
            let result = PHLivePhoto.load(fileURLs: [url], targetSize: .zero, contentMode: .default)
            #expect(throws: (any Error).self) { try result.get() }
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }

        @Test func anExtensionlessPickerFileProvidesAPNGThroughItsMIMEType() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let bytes = Data([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10])
            try bytes.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let controller = PHPickerViewController(configuration: PHPickerConfiguration())
            let file = PickedFile(path: url.path, name: "Poster.png", mimeType: "image/png")
            let choice = try #require(controller.result(for: file))
            #expect(choice.itemProvider.suggestedName == "Poster")
            let copied: Data? = await withCheckedContinuation { result in
                _ = choice.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.png.identifier) { copy, _ in
                    result.resume(returning: copy.flatMap { try? Data(contentsOf: $0) })
                }
            }
            #expect(copied == bytes)
        }

        @Test func livePhotoWithoutATimestampStartsMutedAndReturnsToTheStillAtEnd() async throws {
            let previous = MediaServicesOverride.media
            MediaServicesOverride.media = FakeMedia()
            defer { MediaServicesOverride.media = previous }
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let photo = PHLivePhoto(imageURL: root.appendingPathExtension("jpg"), videoURL: root.appendingPathExtension("mp4"),
                                    size: CGSize(width: 48, height: 24), photoTime: nil, image: nil, ownedFiles: [])
            let view = PHLivePhotoView(frame: CGRect(x: 0, y: 0, width: 48, height: 24))
            defer { view.stopPlayback() }
            view.livePhoto = photo
            view.startPlayback(with: .hint)
            view.isMuted = false
            let surface = try #require(view.subviews.compactMap { $0 as? _PHLivePhotoPlayerView }.first)
            #expect(surface.playerLayer.player?.isMuted == true)
            let item = try #require(surface.playerLayer.player?.currentItem)
            await withCheckedContinuation { done in
                OperationQueue.main.addOperation {
                    NotificationCenter.default.post(name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
                    done.resume()
                }
            }
            #expect(surface.isHidden && surface.playerLayer.player == nil)
            #expect(view._playingStyle == nil)
        }
    }
}

private final class UnknownPhotoOutput: PHContentEditingOutput, @unchecked Sendable {
    override var defaultRenderedContentType: UTType? { nil }
}

extension SharedStateTests.PhotoServiceFailureTests {
    @Test func editingWithoutAPreferredFormatKeepsExplicitRenderingOptions() throws {
        let asset = PHAsset(LibraryAsset(identifier: "edited", mimeType: "image/png"))
        let input = PHContentEditingInput(asset: asset, fullSizeImageURL: nil, displaySizeImage: nil)
        let output = UnknownPhotoOutput(contentEditingInput: input)
        let fallback = output.renderedContentURL
        defer { try? FileManager.default.removeItem(at: fallback.deletingLastPathComponent()) }
        #expect(fallback.lastPathComponent == "Rendered.jpg")
        let png = try output.renderedContentURL(for: .png)
        #expect(png == fallback.deletingPathExtension().appendingPathExtension("png"))
        #expect(throws: (any Error).self) { try output.renderedContentURL(for: .mpeg4Movie) }
        #expect(!FileManager.default.fileExists(atPath: fallback.path))
    }

    @Test func emptyImageFailsBeforeWritingToTheLibraryAndTheNextChangeCanSucceed() throws {
        let previous = MediaServicesOverride.media
        let media = FakeMedia()
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = previous }
        let library = PHPhotoLibrary.shared()
        do {
            try library.performChangesAndWait {
                _ = PHAssetChangeRequest.creationRequestForAsset(from: UIImage())
            }
            Issue.record("A placeholder with no pixels should not be stored")
        } catch {
            #expect((error as NSError).domain == PHPhotosErrorDomain)
            #expect((error as NSError).code == PHPhotosError.invalidResource.rawValue)
        }
        #expect(media.saved.value.isEmpty)
        try library.performChangesAndWait {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: Data([0x89, 0x50, 0x4e, 0x47]), options: nil)
        }
        #expect(media.saved.value.map(\.mime) == ["image/png"])
    }
}
