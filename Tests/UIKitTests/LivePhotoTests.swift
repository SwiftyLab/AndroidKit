import Testing
import Foundation
import UIKitPlatform
import Rasterizer
import AVFoundation
@testable import Photos
@testable import PhotosUI
@testable import UIKit

// Live Photos from motion photos: the metadata parser, PHLivePhoto from files and from the library, the paired
// video resource, and PHLivePhotoView's playback.

/// Motion photo files for the tests. The still is "IMG" and its width and height, which the test decoder reads.
enum MotionFixtures {
    /// A small MP4: an `ftyp` box and a little `mdat`.
    static let video: Data = {
        var bytes: [UInt8] = [0, 0, 0, 0x18] + Array("ftypmp42".utf8) + [0, 0, 0, 0] + Array("isommp42".utf8)
        bytes += [0, 0, 0, 0x10] + Array("mdat".utf8) + Array("frames!!".utf8)
        return Data(bytes)
    }()

    static func still(_ width: UInt8, _ height: UInt8) -> Data { Data(Array("IMG".utf8) + [width, height]) }

    /// Google's Motion Photo format: the container directory gives the video's length.
    static func googleXMP(length: Int, timestampUs: Int = 1_500_000) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description xmlns:GCamera="http://ns.google.com/photos/1.0/camera/" xmlns:Container="http://ns.google.com/photos/1.0/container/"
          xmlns:Item="http://ns.google.com/photos/1.0/container/item/" GCamera:MotionPhoto="1" GCamera:MotionPhotoVersion="1"
          GCamera:MotionPhotoPresentationTimestampUs="\(timestampUs)">
        <Container:Directory><rdf:Seq>
        <rdf:li rdf:parseType="Resource"><Container:Item Item:Mime="image/jpeg" Item:Semantic="Primary" Item:Length="0" Item:Padding="0"/></rdf:li>
        <rdf:li rdf:parseType="Resource"><Container:Item Item:Mime="video/mp4" Item:Semantic="MotionPhoto" Item:Length="\(length)" Item:Padding="0"/></rdf:li>
        </rdf:Seq></Container:Directory></rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    /// The older Micro Video format, with its properties as elements.
    static func microVideoXMP(offset: Int) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF><rdf:Description>
        <GCamera:MicroVideo>1</GCamera:MicroVideo><GCamera:MicroVideoVersion>1</GCamera:MicroVideoVersion>
        <GCamera:MicroVideoOffset>\(offset)</GCamera:MicroVideoOffset>
        <GCamera:MicroVideoPresentationTimestampUs>250000</GCamera:MicroVideoPresentationTimestampUs>
        </rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    static func motionPhoto(width: UInt8 = 40, height: UInt8 = 30) -> Data {
        still(width, height) + Data(googleXMP(length: video.count).utf8) + video
    }
}

/// A library with a motion photo ("m") and a plain photo ("p").
final class MotionMedia: MediaServices, @unchecked Sendable {
    var library: [LibraryAsset] = [
        LibraryAsset(identifier: "m", mimeType: "image/jpeg", pixelWidth: 40, pixelHeight: 30, creationDate: 2, name: "PXL_1.MP.jpg"),
        LibraryAsset(identifier: "p", mimeType: "image/jpeg", pixelWidth: 40, pixelHeight: 30, creationDate: 1, name: "plain.jpg"),
    ]
    var files: [String: Data] = ["m": MotionFixtures.motionPhoto(), "p": MotionFixtures.still(40, 30)]
    var prefixReads: [String] = []
    var onLibraryChange: (() -> Void)?

    func permission(_ permission: MediaPermission) -> MediaPermissionGrant { .granted }
    func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool {
        completion(.granted)
        return true
    }
    func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset] { images ? library : [] }
    func libraryAssets(identifiers: [String]) -> [LibraryAsset] { identifiers.compactMap { id in library.first { $0.identifier == id } } }
    func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String? { nil }
    func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String, completion: @escaping (Bool) -> Void) -> Bool {
        let ok = loadImageNow(identifier: identifier, maxWidth: maxWidth, maxHeight: maxHeight, to: path)
        DispatchQueue.main.async { completion(ok) }
        return true
    }
    /// The still, scaled into the box.
    func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool {
        guard files[identifier] != nil else { return false }
        let w = maxWidth > 0 ? min(40, maxWidth) : 40, h = maxHeight > 0 ? min(30, maxHeight) : 30
        return FileManager.default.createFile(atPath: path, contents: MotionFixtures.still(UInt8(w), UInt8(h)))
    }
    func makePlayer() -> (any MediaPlayerHandle)? { nil }
    func copyOriginal(identifier: String, to path: String) -> Bool {
        guard let data = files[identifier] else { return false }
        return FileManager.default.createFile(atPath: path, contents: data)
    }
    func copyOriginalPrefix(identifier: String, maxLength: Int, to path: String) -> Bool {
        prefixReads.append(identifier)
        guard let data = files[identifier] else { return false }
        return FileManager.default.createFile(atPath: path, contents: data.prefix(maxLength))
    }
}

/// Motion photo metadata, read from bytes alone.
@Suite struct MotionPhotoParsingTests {
    @Test func googleContainerGivesTheVideosLengthAndTime() throws {
        let file = MotionFixtures.motionPhoto()
        let info = try #require(_MotionPhoto.info(head: file))
        #expect(info.videoLength == MotionFixtures.video.count)
        #expect(info.photoTime == 1.5)
        let range = try #require(_MotionPhoto.videoRange(in: file, info: info))
        #expect(file.subdata(in: range) == MotionFixtures.video)
    }

    @Test func microVideoElementsAreRead() throws {
        let file = MotionFixtures.still(4, 4) + Data(MotionFixtures.microVideoXMP(offset: MotionFixtures.video.count).utf8) + MotionFixtures.video
        let info = try #require(_MotionPhoto.info(head: file))
        #expect(info.videoLength == MotionFixtures.video.count)
        #expect(info.photoTime == 0.25)
        #expect(_MotionPhoto.videoRange(in: file, info: info).map { file.subdata(in: $0) } == MotionFixtures.video)
    }

    @Test func aWrongLengthFallsBackToTheMP4Box() throws {
        // The metadata's length is off by a few bytes (padding): the video is found by its `ftyp` box instead.
        let file = MotionFixtures.still(4, 4) + Data(MotionFixtures.googleXMP(length: MotionFixtures.video.count + 3).utf8)
            + MotionFixtures.video
        let info = try #require(_MotionPhoto.info(head: file))
        #expect(_MotionPhoto.videoRange(in: file, info: info).map { file.subdata(in: $0) } == MotionFixtures.video)
    }

    @Test func aMarkerWithoutMetadataIsAMotionPhoto() throws {
        let file = MotionFixtures.still(4, 4) + Data("MotionPhoto_Data".utf8) + MotionFixtures.video
        let info = try #require(_MotionPhoto.info(head: file))
        #expect(info.videoLength == nil)
        #expect(_MotionPhoto.videoRange(in: file, info: info).map { file.subdata(in: $0) } == MotionFixtures.video)
    }

    @Test func otherPhotosAreNot() {
        #expect(_MotionPhoto.info(head: MotionFixtures.still(4, 4)) == nil)
        let off = MotionFixtures.still(4, 4) + Data(MotionFixtures.googleXMP(length: 10).replacingOccurrences(of: "MotionPhoto=\"1\"", with: "MotionPhoto=\"0\"").utf8)
        #expect(_MotionPhoto.info(head: off) == nil)
        // A property whose name only starts with the one looked for doesn't count.
        #expect(_MotionPhoto.value(of: "MotionPhoto", in: "<x:xmpmeta GCamera:MotionPhotoVersion=\"1\"/>") == nil)
        #expect(_MotionPhoto.videoRange(in: MotionFixtures.still(4, 4), info: nil) == nil)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct LivePhotoTests {
    private func withLibrary<T>(_ body: (MotionMedia) async throws -> T) async rethrows -> T {
        let media = MotionMedia()
        let saved = Platforms.current
        let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
        platform.imageDecoder = { bytes in
            guard bytes.count >= 5, bytes[0] == 0x49, bytes[1] == 0x4D, bytes[2] == 0x47 else { return nil }
            return Bitmap(width: Int(bytes[3]), height: Int(bytes[4]), pixels: [UInt8](repeating: 255, count: Int(bytes[3]) * Int(bytes[4]) * 4))
        }
        Platforms.current = platform
        MediaServicesOverride.media = media
        _MotionPhotoCache.reset()
        MediaPlatform.resetAsked(.photoLibrary)
        defer {
            MediaServicesOverride.media = nil
            Platforms.current = saved
            _MotionPhotoCache.reset()
            MediaPlatform.resetAsked(.photoLibrary)
        }
        return try await body(media)
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func scratch(_ name: String, _ data: Data) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)-\(name)")
        FileManager.default.createFile(atPath: url.path, contents: data)
        return url
    }

    @Test func motionPhotosAreLivePhotoAssets() async throws {
        try await withLibrary { media in
            let all = PHAsset.fetchAssets(with: .image, options: nil)
            let motion = try #require((0..<all.count).map { all[$0] }.first { $0.localIdentifier == "m" })
            let plain = try #require((0..<all.count).map { all[$0] }.first { $0.localIdentifier == "p" })
            #expect(motion.mediaSubtypes.contains(.photoLive))
            #expect(motion.playbackStyle == .livePhoto)
            #expect(!plain.mediaSubtypes.contains(.photoLive))
            #expect(plain.playbackStyle == .image)
            // Read once per item, then remembered.
            _ = motion.mediaSubtypes
            #expect(media.prefixReads.filter { $0 == "m" }.count == 1)
        }
    }

    @Test func aMotionPhotoHasAPairedVideoResource() async throws {
        try await withLibrary { _ in
            let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["m"], options: nil).firstObject)
            let resources = PHAssetResource.assetResources(for: asset)
            #expect(resources.map(\.type) == [.photo, .pairedVideo])
            let video = resources[1]
            #expect(video.filename == "PXL_1.MP.mp4")
            #expect(video.contentType == .mpeg4Movie)
            #expect(video.dataSize == MotionFixtures.video.count)

            let received = Box<Data>(Data()), finished = Box<Bool>(false), failure = Box<(any Error)?>(nil)
            PHAssetResourceManager.default().requestData(for: video, options: nil, dataReceivedHandler: { received.value.append($0) },
                                                         completionHandler: { failure.value = $0; finished.value = true })
            try await until { finished.value }
            #expect(failure.value == nil)
            #expect(received.value == MotionFixtures.video)

            let photo = PHAsset.fetchAssets(withLocalIdentifiers: ["p"], options: nil)[0]
            #expect(PHAssetResource.assetResources(for: photo).map(\.type) == [.photo])
        }
    }

    @Test func imageManagerLoadsTheLivePhoto() async throws {
        try await withLibrary { _ in
            let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["m"], options: nil).firstObject)
            var result: (PHLivePhoto?, [AnyHashable: Any]?)?
            let id = PHImageManager.default().requestLivePhoto(for: asset, targetSize: CGSize(width: 20, height: 20), contentMode: .aspectFit,
                                                               options: PHLivePhotoRequestOptions()) { live, info in
                #expect(MediaPlatform.isMainQueue)
                result = (live, info)
            }
            try await until { result != nil }
            let live = try #require(result?.0)
            #expect(result?.1?[PHLivePhotoInfoIsDegradedKey] as? Bool == false)
            #expect(result?.1?[PHImageResultRequestIDKey] as? PHImageRequestID == id)
            #expect(live.size == CGSize(width: 20, height: 15))
            #expect(FileManager.default.contents(atPath: live._videoURL.path) == MotionFixtures.video)
            #expect(live._photoTime == 1.5)
            let resources = PHAssetResource.assetResources(for: live)
            #expect(resources.map(\.type) == [.photo, .pairedVideo])

            // A plain photo has none.
            let plain = PHAsset.fetchAssets(withLocalIdentifiers: ["p"], options: nil)[0]
            var failed: [AnyHashable: Any]?
            PHImageManager.default().requestLivePhoto(for: plain, targetSize: .zero, contentMode: .default, options: nil) { live, info in
                #expect(live == nil)
                failed = info
            }
            try await until { failed != nil }
            #expect((failed?[PHLivePhotoInfoErrorKey] as? NSError)?.code == PHPhotosError.Code.requestNotSupportedForAsset.rawValue)

            // Cancelled through the image manager.
            var cancelled: [AnyHashable: Any]?
            let cancelID = PHImageManager.default().requestLivePhoto(for: asset, targetSize: .zero, contentMode: .default, options: nil) { _, info in
                cancelled = info
            }
            PHImageManager.default().cancelImageRequest(cancelID)
            try await until { cancelled != nil }
            #expect(cancelled?[PHLivePhotoInfoCancelledKey] as? Bool == true)
        }
    }

    @Test func livePhotosFromFiles() async throws {
        try await withLibrary { _ in
            // One motion photo file.
            let motion = scratch("motion.jpg", MotionFixtures.motionPhoto(width: 60, height: 40))
            defer { try? FileManager.default.removeItem(at: motion) }
            var results: [(PHLivePhoto?, [AnyHashable: Any])] = []
            PHLivePhoto.request(withResourceFileURLs: [motion], placeholderImage: nil, targetSize: .zero, contentMode: .default) { results.append(($0, $1)) }
            try await until { !results.isEmpty }
            let live = try #require(results.first?.0)
            #expect(live.size == CGSize(width: 60, height: 40))
            #expect(FileManager.default.contents(atPath: live._videoURL.path) == MotionFixtures.video)

            // A photo and a video, with a placeholder: a degraded result first.
            let still = scratch("still.jpg", MotionFixtures.still(10, 8)), video = scratch("clip.mov", MotionFixtures.video)
            defer { try? FileManager.default.removeItem(at: still); try? FileManager.default.removeItem(at: video) }
            results = []
            PHLivePhoto.request(withResourceFileURLs: [video, still], placeholderImage: UIImage(), targetSize: CGSize(width: 5, height: 5),
                                contentMode: .aspectFit) { results.append(($0, $1)) }
            try await until { results.count == 2 }
            #expect(results.map { $0.1[PHLivePhotoInfoIsDegradedKey] as? Bool } == [true, false])
            #expect(results[1].0?.size == CGSize(width: 5, height: 4))
            #expect(results[1].0?._videoURL == video)

            // A plain photo isn't a Live Photo.
            let plain = scratch("plain.jpg", MotionFixtures.still(10, 8))
            defer { try? FileManager.default.removeItem(at: plain) }
            results = []
            PHLivePhoto.request(withResourceFileURLs: [plain], placeholderImage: nil, targetSize: .zero, contentMode: .default) { results.append(($0, $1)) }
            try await until { !results.isEmpty }
            #expect(results[0].0 == nil)
            #expect(results[0].1[PHLivePhotoInfoErrorKey] != nil)
        }
    }

    @Test func livePhotosArchiveAndCopy() async throws {
        try await withLibrary { _ in
            let motion = scratch("motion.jpg", MotionFixtures.motionPhoto())
            defer { try? FileManager.default.removeItem(at: motion) }
            let live = try PHLivePhoto.load(fileURLs: [motion], targetSize: .zero, contentMode: .default).get()
            #expect(live.copy() as? PHLivePhoto === live)
            #expect(PHLivePhoto.supportsSecureCoding)
            let data = try NSKeyedArchiver.archivedData(withRootObject: live, requiringSecureCoding: false)
            let decoded = try #require(try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? PHLivePhoto)
            #expect(decoded.size == live.size)
            #expect(decoded._videoURL == live._videoURL)
            #expect(decoded._photoTime == live._photoTime)
        }
    }

    @Test func editingInputHasTheLivePhoto() async throws {
        try await withLibrary { _ in
            let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["m"], options: nil).firstObject)
            var input: PHContentEditingInput?
            asset.requestContentEditingInput(with: nil) { got, _ in input = got }
            try await until { input != nil }
            let live = try #require(input?.livePhoto)
            #expect(FileManager.default.contents(atPath: live._videoURL.path) == MotionFixtures.video)
            #expect(input?.livePhoto === live)

            let plain = PHAsset.fetchAssets(withLocalIdentifiers: ["p"], options: nil)[0]
            var plainInput: PHContentEditingInput?
            plain.requestContentEditingInput(with: nil) { got, _ in plainInput = got }
            try await until { plainInput != nil }
            #expect(plainInput != nil && plainInput?.livePhoto == nil)
        }
    }

    @Test func turningOffTheVideoIsAChangeAndroidRefuses() async throws {
        try await withLibrary { _ in
            let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["m"], options: nil).firstObject)
            #expect(throws: (any Error).self) {
                try PHPhotoLibrary.shared().performChangesAndWait {
                    PHAssetChangeRequest(for: asset).setLivePhotoVideoPlaybackEnabled(false)
                }
            }
        }
    }

    // MARK: The view

    private final class Recorder: NSObject, PHLivePhotoViewDelegate {
        var events: [String] = []
        var allow = true
        func livePhotoView(_ livePhotoView: PHLivePhotoView, canBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) -> Bool {
            events.append("can \(playbackStyle.rawValue)")
            return allow
        }
        func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {
            events.append("will \(playbackStyle.rawValue)")
        }
        func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {
            events.append("end \(playbackStyle.rawValue)")
        }
    }

    @Test func viewShowsTheStillAndPlaysTheVideo() async throws {
        try await withLibrary { _ in
            let motion = scratch("motion.jpg", MotionFixtures.motionPhoto())
            defer { try? FileManager.default.removeItem(at: motion) }
            let live = try PHLivePhoto.load(fileURLs: [motion], targetSize: .zero, contentMode: .default).get()
            let view = PHLivePhotoView(frame: CGRect(x: 0, y: 0, width: 80, height: 60))
            let recorder = Recorder()
            view.delegate = recorder
            view.contentMode = .scaleAspectFill

            // Nothing to play without a Live Photo.
            view.startPlayback(with: .full)
            #expect(recorder.events.isEmpty)

            view.livePhoto = live
            let still = try #require(view.subviews.compactMap { $0 as? UIImageView }.first)
            #expect(still.image?.size == CGSize(width: 40, height: 30))
            #expect(still.contentMode == .scaleAspectFill)
            let video = try #require(view.subviews.compactMap { $0 as? _PHLivePhotoPlayerView }.first)
            #expect(video.isHidden)

            view.startPlayback(with: .full)
            #expect(recorder.events == ["can 1", "will 1"])
            #expect(!video.isHidden)
            #expect(video.playerLayer.player?.currentItem != nil)
            #expect(video.playerLayer.videoGravity == .resizeAspectFill)
            #expect(video.playerLayer.player?.isMuted == false)
            view.stopPlayback()
            #expect(recorder.events.last == "end 1")
            #expect(video.isHidden && video.playerLayer.player == nil)

            // A hint plays muted, and stops by itself.
            view.startPlayback(with: .hint)
            #expect(video.playerLayer.player?.isMuted == true)
            try await until { recorder.events.last == "end 2" }
            #expect(recorder.events.last == "end 2")

            // The delegate can say no.
            recorder.allow = false
            recorder.events = []
            view.startPlayback(with: .full)
            #expect(recorder.events == ["can 1"])
            #expect(video.isHidden)

            // A new Live Photo stops what's playing.
            recorder.allow = true
            view.startPlayback(with: .full)
            view.livePhoto = nil
            #expect(recorder.events.last == "end 1")
            #expect(view.playbackGestureRecognizer is UILongPressGestureRecognizer)
            #expect(view.gestureRecognizers?.contains { $0 === view.playbackGestureRecognizer } == true)
        }
    }

    @Test func badgeImages() {
        let badge = PHLivePhotoView.livePhotoBadgeImage()
        #expect(badge.size == CGSize(width: 24, height: 24))
        #expect(PHLivePhotoView.livePhotoBadgeImage(options: [.overContent, .liveOff]).size == badge.size)
    }
}
}

extension MotionPhotoParsingTests {
    @Test func pairedResourcePreservesMissingAndEmptyDisplayNames() throws {
        let motion = try #require(_MotionPhoto.info(head: MotionFixtures.motionPhoto()))
        for name: String? in [nil, "", "street.party.jpg"] {
            let item = LibraryAsset(identifier: "motion", mimeType: "image/jpeg", pixelWidth: 40,
                                    pixelHeight: 30, creationDate: 1, name: name)
            let still = PHAssetResource(item)
            let video = PHAssetResource(item, motionVideo: motion)
            #expect(still.filename == name)
            #expect(video.type == .pairedVideo)
            #expect(video.assetLocalIdentifier == still.assetLocalIdentifier)
            if name == nil {
                #expect(video.filename == nil)
            } else if name == "" {
                #expect(video.filename == (("" as NSString).appendingPathExtension("mp4") ?? ""))
            } else {
                #expect(video.filename == "street.party.mp4")
            }
        }
    }
}
