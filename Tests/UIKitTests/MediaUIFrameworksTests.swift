import Testing
import Foundation
import Rasterizer
import UIKitPlatform
import AVFoundation
@testable import AVKit
import Photos
import UniformTypeIdentifiers
@testable import PhotosUI
@testable import UIKit

// PhotosUI's picker options and thumbnails, and AVKit's speeds, Picture in Picture answers, route selection and
// playback interface values, over the fake media services of MediaFrameworksTests.

extension SharedStateTests {
@MainActor @Suite(.serialized) struct MediaUIFrameworksTests {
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

    private func wait(_ seconds: Double = 0.1) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await wait(0.02) }
    }

    private func withMedia<T>(_ body: (FakeMedia, FakeDocuments) async throws -> T) async rethrows -> T {
        let media = FakeMedia(), documents = FakeDocuments()
        MediaServicesOverride.media = media
        DocumentServicesOverride.documents = documents
        defer {
            MediaServicesOverride.media = nil
            DocumentServicesOverride.documents = nil
        }
        return try await body(media, documents)
    }

    /// A platform whose image decoder reads two-byte files as a w×h bitmap.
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

    final class PickerLog: PHPickerViewControllerDelegate {
        var results: [[PHPickerResult]] = []
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            self.results.append(results)
            picker.dismiss(animated: false)
        }
    }

    // MARK: PhotosUI

    @Test func pickerConfigurationKeepsItsOptionsAndComparesByThem() {
        var a = PHPickerConfiguration()
        a.mode = .compact
        a.disabledCapabilities = [.search, .sidebar]
        a.metadataOptions = [.removeLocation, .removeKeywords]
        a.primaryButtonType = .choose
        a.secondaryButtonType = .close
        a.searchText = PHPickerSearchText("beach")
        a.aspectRatio = PHPickerAspectRatio(1.5)
        a.title = "Pick"
        a.prompt = "Up to three"
        a.minimumSelectionLimit = 1
        a.edgesWithoutContentMargins = [.top]
        var b = a
        #expect(a == b)
        #expect(Set([a, b]).count == 1)
        b.title = "Other"
        #expect(a != b)
        #expect(PHPickerConfiguration() != PHPickerConfiguration(photoLibrary: .shared()))
        #expect(a.disabledCapabilities.rawValue == 0b1000_0001)
        #expect(PHPickerMode.default != .compact)
        #expect(PHPickerAspectRatio.device != PHPickerAspectRatio(1))
        #expect(PHPickerPrimaryButtonType(rawValue: 8) == .continue)
        #expect(PHPickerSecondaryButtonType(rawValue: 5) == .clear)
        #expect(PHPickerThumbnailSize(rawValue: 1) == .small)
        #expect(PHPickerConfigurationSelection(rawValue: 3) == .continuousAndOrdered)
        #expect(PHPickerConfigurationAssetRepresentationMode(rawValue: 2) == .compatible)
        let suggestion = UIPhotoSearchSuggestion()
        suggestion.whatValues = ["dog"]
        suggestion.whereValues = ["park"]
        #expect(PHPickerSearchText(photoSearchSuggestion: suggestion) == PHPickerSearchText("dog park"))
        var focused = PHPickerSearchText("dog park")
        focused.prefersAutomaticFocus = true
        #expect(focused != PHPickerSearchText("dog park"))
    }

    @Test func aspectRatioFiltersAreSomeImages() {
        #expect(PHPickerFilter.portraitAspectRatio.allows(video: false))
        #expect(!PHPickerFilter.landscapeAspectRatio.allows(video: true))
        #expect(PHPickerFilter.portraitAspectRatio != .landscapeAspectRatio)
        // Not landscape still leaves some images, and all videos.
        let notLandscape = PHPickerFilter.not(.landscapeAspectRatio)
        #expect(notLandscape.allows(video: false) && notLandscape.allows(video: true))
    }

    @Test func photosUIErrorsHaveTheirDomainAndCodes() {
        let error = PHPhotosUIError(.iCloudPhotosNotEnabled)
        #expect(PHPhotosUIError.errorDomain == PHPhotosUIErrorDomain)
        #expect(error.errorCode == 101)
        #expect((error as NSError).domain == "PHPhotosUIErrorDomain")
        #expect(PHPhotosUIError.Code(rawValue: 3) == .assetCollectionCreationFailed)
        #expect(PHPhotosUIError.assetCollectionNotFound == .assetCollectionNotFound)
        #expect(PHLivePhotoBadgeOptions.liveOff.rawValue == 2)
        #expect(PHLivePhotoViewPlaybackStyle(rawValue: 2) == .hint)
    }

    @Test func updatesBeforeThePickerOpensChangeWhatAndroidIsAsked() async throws {
        try await withMedia { _, documents in
            let root = UIViewController()
            _ = window(root)
            var configuration = PHPickerConfiguration()
            configuration.selectionLimit = 1
            let picker = PHPickerViewController(configuration: configuration)
            var update = PHPickerConfiguration.Update()
            update.selectionLimit = 4
            update.title = "Choose"
            picker.updatePicker(using: update)
            let log = PickerLog()
            picker.delegate = log
            root.present(picker, animated: false)
            try await until { !documents.media.isEmpty }
            #expect(documents.media.first?.limit == 4)
            // Once Android's picker is open, nothing changes.
            update.selectionLimit = 9
            picker.updatePicker(using: update)
            #expect(picker._current.selectionLimit == 4)
            #expect(picker.configuration.selectionLimit == 1)
            picker.zoomIn()
            picker.zoomOut()
            picker.scrollToInitialPosition()
            documents.pending?(.cancelled)
            try await until { !log.results.isEmpty }
            #expect(log.results == [[]])
        }
    }

    @Test func thumbnailsAreScaledDownCopiesOfPickedImages() async throws {
        try await withDecoder {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("thumb-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let file = directory.appendingPathComponent("photo.png")
            try Data([200, 100]).write(to: file)
            let provider = try #require(NSItemProvider(contentsOf: file))
            let result = PHPickerResult(itemProvider: provider, assetIdentifier: nil)
            var answer: Result<URL, any Error>?
            result.requestThumbnailImageURL(preferredSize: .small) { answer = $0 }
            try await until { answer != nil }
            let url = try #require(try answer?.get())
            defer { try? FileManager.default.removeItem(at: url) }
            let bytes = [UInt8](try Data(contentsOf: url))
            // Headless tests have no JPEG encoder: the PNG's header says the size.
            #expect(url.pathExtension == "png")
            #expect(Array(bytes[1...3]) == Array("PNG".utf8))
            func be32(_ at: Int) -> Int { bytes[at..<at + 4].reduce(0) { $0 << 8 | Int($1) } }
            #expect(be32(16) == 120)
            #expect(be32(20) == 60)

            // A video has no thumbnail.
            let video = directory.appendingPathComponent("clip.mp4")
            try Data([0, 0]).write(to: video)
            let clip = PHPickerResult(itemProvider: try #require(NSItemProvider(contentsOf: video)), assetIdentifier: nil)
            var failed: Result<URL, any Error>?
            clip.requestThumbnailImageURL(preferredSize: .standard) { failed = $0 }
            try await until { failed != nil }
            #expect(throws: CocoaError.self) { try failed?.get() }
        }
    }

    // MARK: AVKit

    @Test func speedsSelectTheRateThePlayerPlaysAt() async throws {
        try await withMedia { _, _ in
            let speeds = AVPlaybackSpeed.systemDefaultSpeeds
            #expect(speeds.map(\.rate) == [0.5, 1, 1.25, 1.5, 2])
            #expect(speeds[3].localizedNumericName.hasPrefix("1"))
            #expect(speeds[3].localizedNumericName.hasSuffix("\u{00D7}"))
            #expect(AVPlaybackSpeed(rate: 3, localizedName: "Fast") == AVPlaybackSpeed(rate: 3, localizedName: "Fast"))

            let controller = AVPlayerViewController()
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            controller.player = player
            #expect(controller.speeds.count == 5)
            #expect(controller.selectedSpeed?.rate == 1)
            controller.selectSpeed(speeds[4])
            #expect(player.defaultRate == 2)
            #expect(player.rate == 0)
            #expect(controller.selectedSpeed?.rate == 2)
            player.play()
            #expect(player.rate == 2)
            controller.selectSpeed(speeds[0])
            #expect(player.rate == 0.5)
            controller.preferredDisplayDynamicRange = .high
            controller.videoFrameAnalysisTypes = [.text, .subject]
            #expect(controller.preferredDisplayDynamicRange.rawValue == 3)
            #expect(controller.videoFrameAnalysisTypes.rawValue == 0b110)
        }
    }

    final class PiPLog: NSObject, AVPictureInPictureControllerDelegate {
        var errors: [any Error] = []
        func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                        failedToStartPictureInPictureWithError error: any Error) {
            errors.append(error)
        }
    }

    @Test func pictureInPictureIsUnsupportedAndStartingFails() async throws {
        #expect(!AVPictureInPictureController.isPictureInPictureSupported())
        let layer = AVPlayerLayer()
        let controller = try #require(AVPictureInPictureController(playerLayer: layer))
        #expect(controller.playerLayer === layer)
        #expect(controller.contentSource?.playerLayer === layer)
        #expect(!controller.isPictureInPicturePossible && !controller.isPictureInPictureActive)
        let log = PiPLog()
        controller.delegate = log
        controller.startPictureInPicture()
        try await until { !log.errors.isEmpty }
        let error = try #require(log.errors.first as? AVKitError)
        #expect(error.code == .pictureInPictureStartFailed)
        #expect((error as NSError).domain == AVKitErrorDomain)
        #expect((error as NSError).code == -1001)

        let view = UIView()
        let call = AVPictureInPictureVideoCallViewController()
        let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: view, contentViewController: call)
        #expect(source.activeVideoCallSourceView === view)
        #expect(source.activeVideoCallContentViewController === call)
        #expect(source.playerLayer == nil)
        let start = AVPictureInPictureController.pictureInPictureButtonStartImage
        #expect(abs(start.size.width - 22) < 0.5 && abs(start.size.height - 18) < 0.5)
        #expect(start.renderingMode == .alwaysTemplate)
        #expect(!PLATFORM_SUPPORTS_AVKITCORE)
    }

    @Test func routeSelectionPlaysLocally() async throws {
        let (play, route) = await AVAudioSession.sharedInstance().prepareRouteSelectionForPlayback()
        #expect(play)
        #expect(route == .local)
        #expect(AVAudioSession.RouteSelection(rawValue: 2) == .external)
        #expect(AVPlayerItem(url: URL(string: "https://example.com/b.mp4")!).interstitialTimeRanges.isEmpty)
    }

    @Test func playbackInterfaceValuesCompareByContent() {
        let range = CMTimeRange(start: .zero, duration: CMTime(seconds: 30, preferredTimescale: 600))
        let intro = AVPlaybackUserInterfaceTimelineSegment(timeRange: range, segmentType: .intro, marked: true,
                                                           requiresLinearPlayback: false, identifier: "intro")
        #expect(intro.isMarked)
        #expect(intro == AVPlaybackUserInterfaceTimelineSegment(timeRange: range, segmentType: .intro, marked: true,
                                                                 requiresLinearPlayback: false, identifier: "intro"))
        #expect(AVPlaybackUserInterfaceTimelineSegmentType(rawValue: 7) == .other)
        let artwork = AVPlaybackUserInterfaceContentArtwork.artwork(url: URL(string: "https://example.com/p.jpg")!,
                                                                    contentType: .jpeg, size: CGSize(width: 300, height: 450))
        #expect(artwork.size.height == 450)
        let metadata = AVPlaybackUserInterfaceContentMetadata(
            videoProperties: .init(presentationSize: CGSize(width: 1920, height: 1080)), title: "Episode", artworkRepresentations: [artwork])
        #expect(metadata == AVPlaybackUserInterfaceContentMetadata(
            videoProperties: .init(presentationSize: CGSize(width: 1920, height: 1080)), title: "Episode", artworkRepresentations: [artwork]))
        #expect(metadata != AVPlaybackUserInterfaceContentMetadata(title: "Episode"))
        let position = AVPlaybackUserInterfacePlaybackPosition(position: CMTime(seconds: 5, preferredTimescale: 600), hostTime: .zero, rate: 1)
        #expect(position.rate == 1)
        #expect(AVPlaybackUserInterfaceSeekCapabilities.seek.rawValue == 4)
        #expect(AVPlaybackUserInterfacePlaybackState(rawValue: 2) == .scrubbing)
        #expect(AVDisplayDynamicRange(rawValue: 2) == .constrainedHigh)
        #expect(AVCaptureEventPhase(rawValue: 1) == .ended)
    }
}
}
