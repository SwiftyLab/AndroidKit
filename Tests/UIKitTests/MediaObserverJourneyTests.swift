import CoreLocation
import Foundation
import Photos
import PhotosUI
import Testing
import UIKitPlatform
@testable import UIKit
@testable import WebKit

private struct LocalPagePolicy: WebPage.NavigationDeciding, WebPage.DialogPresenting {}

extension SharedStateTests {
    @MainActor @Suite struct MediaObserverJourneyTests {
        @Test func unsupportedMetadataWritesFailIndividuallyAndLeaveTheOriginalUntouched() throws {
            let media = FolderMedia()
            media.library = [LibraryAsset(identifier: "museum", name: "print.jpg")]
            let previous = MediaServicesOverride.media
            MediaServicesOverride.media = media
            defer { MediaServicesOverride.media = previous }
            let library = PHPhotoLibrary.shared()
            let original = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["museum"], options: nil).firstObject)
            let writes: [(PHAssetChangeRequest) -> Void] = [
                { $0.creationDate = Date(timeIntervalSince1970: 1000) },
                { $0.isFavorite = true },
                { $0.isHidden = true },
                { $0.caption = "North gallery" },
                { $0.location = CLLocation(latitude: 20, longitude: 10) },
                { $0.timeZone = TimeZone(secondsFromGMT: 3600) }
            ]
            for change in writes {
                do {
                    try library.performChangesAndWait { change(PHAssetChangeRequest(for: original)) }
                    Issue.record("A metadata modification was unexpectedly accepted")
                } catch {
                    #expect((error as NSError).code == PHPhotosError.changeNotSupported.rawValue)
                }
            }
            let fetched = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["museum"], options: nil).firstObject)
            #expect(fetched.creationDate == original.creationDate && fetched.location == nil)
            #expect(!fetched.isFavorite && !fetched.isHidden && media.library.map(\.identifier) == ["museum"])
        }

        @Test func mutingAndCroppingThePreviewDoesNotChangeItsLayoutBounds() throws {
            let preview = PHLivePhotoView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
            let still = try #require(preview.subviews.compactMap { $0 as? UIImageView }.first)
            let crop = CGRect(x: 0.25, y: 0, width: 0.5, height: 1)
            preview.isMuted = true
            preview.contentsRect = crop
            preview.layoutIfNeeded()
            #expect(preview.isMuted && still.layer.contentsRect == crop && still.frame == preview.bounds)
            preview.isMuted = false
            preview.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            #expect(!preview.isMuted && still.layer.contentsRect == preview.contentsRect)
        }

        @Test func changingAnUnloadedExtensionIdentifierPreservesItsResourceMapping() async throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let manifest = #"{"manifest_version":3,"name":"Bookmarks","version":"1.0","description":"Offline page tools"}"#
            try manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            let resource = try await WKWebExtension(resourceBaseURL: folder)
            let context = WKWebExtensionContext(for: resource)
            let controller = WKWebExtensionController(configuration: .nonPersistent())
            let page = context.baseURL.appendingPathComponent("index.html")
            for id in ["first", "second"] {
                context.uniqueIdentifier = id
                try controller.load(context)
                #expect(context.uniqueIdentifier == id && controller.extensionContext(for: page) === context)
                try controller.unload(context)
                #expect(!context.isLoaded && controller.extensionContext(for: page) == nil)
            }
        }

        @Test func combinedWebPoliciesAndLegacyPreferencesUseAnOfflinePage() throws {
            let old = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = old }
            let policy = LocalPagePolicy()
            let page = WebPage(configuration: .init(), navigationDecider: policy, dialogPresenter: policy)
            let base = try #require(URL(string: "https://example.org/offline"))
            page.load(html: "<h1>Schedule</h1>", baseURL: base)
            let engine = try #require(service.made.first)
            engine.didStartLoad?(base.absoluteString)
            engine.didCommitLoad?(base.absoluteString)
            engine.didFinishLoad?(base.absoluteString)
            #expect(page.url == base && !page.isLoading)
            let legacy = UIWebView(frame: .zero)
            legacy.loadHTMLString("<video></video>", baseURL: nil)
            legacy.scalesPageToFit = true
            legacy.mediaPlaybackRequiresUserAction = false
            #expect(legacy.scalesPageToFit && !legacy.mediaPlaybackRequiresUserAction)
        }
    }
}
