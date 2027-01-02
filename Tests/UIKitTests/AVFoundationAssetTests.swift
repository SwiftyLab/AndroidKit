import Testing
import Foundation
import Rasterizer
import UIKitPlatform
import AVFoundation
@testable import UIKit

// AVFoundation's assets, metadata, image generation, export and queue players: MP4 files written here and read by
// AVFoundation's own reader, and fake media services standing in for Android's MediaExtractor,
// MediaMetadataRetriever and MediaMuxer.

/// Android's media inspection, answering as a test says.
final class FakeAssets: MediaAssetServices, @unchecked Sendable {
    var descriptions: [String: MediaDescription] = [:]
    let frames = Box<[(url: String, seconds: Double, option: MediaFrameOption, maxWidth: Int, maxHeight: Int)]>([])
    let remuxes = Box<[(source: String, destination: String, start: Double, end: Double, audio: Bool, video: Bool)]>([])
    /// The frame's size, written as two bytes the test decoder reads back.
    var frameSize = (width: 64, height: 36)
    var remuxFailure: String?

    func describe(url: String, headers: [String: String]) -> MediaDescription? { descriptions[url] }

    func frame(url: String, headers: [String: String], seconds: Double, option: MediaFrameOption, maxWidth: Int, maxHeight: Int,
               to path: String) -> Double? {
        frames.value.append((url, seconds, option, maxWidth, maxHeight))
        guard seconds < 100 else { return nil }
        FileManager.default.createFile(atPath: path, contents: Data([UInt8(frameSize.width), UInt8(frameSize.height)]))
        return (seconds * 10).rounded(.down) / 10
    }

    func remux(source: String, headers: [String: String], destination: String, container: MediaContainer, start: Double, end: Double,
               audio: Bool, video: Bool, token: Int64) -> String? {
        remuxes.value.append((source, destination, start, end, audio, video))
        if let remuxFailure { return remuxFailure }
        guard let from = URL(string: source), (try? FileManager.default.copyItem(at: from, to: URL(fileURLWithPath: destination))) != nil else {
            return "copy failed"
        }
        return nil
    }

    func remuxProgress(token: Int64) -> Double { 0.5 }
    func cancelRemux(token: Int64) {}
}

/// Writes small ISO base media files: boxes, movie and track headers, sample tables and metadata.
enum MP4Builder {
    static func box(_ type: String, _ payload: Data) -> Data {
        var d = Data()
        d.append(be(UInt32(8 + payload.count)))
        d.append(contentsOf: Array(type.unicodeScalars.map { UInt8($0.value & 0xFF) }))
        d.append(payload)
        return d
    }

    static func box(_ type: String, _ children: [Data]) -> Data { box(type, children.reduce(Data(), +)) }

    static func be<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }

    static func fixed(_ value: Double) -> Data { be(Int32(value * 65536)) }

    static func matrix(a: Double = 1, b: Double = 0, c: Double = 0, d: Double = 1, tx: Double = 0, ty: Double = 0) -> Data {
        var m = fixed(a)
        m += fixed(b)
        m += be(UInt32(0))
        m += fixed(c)
        m += fixed(d)
        m += be(UInt32(0))
        m += fixed(tx)
        m += fixed(ty)
        m += be(UInt32(0x4000_0000))
        return m
    }

    static func mvhd(timescale: UInt32, duration: UInt32) -> Data {
        var d = be(UInt32(0))
        d += be(UInt32(3_786_825_600))
        d += be(UInt32(0))
        d += be(timescale)
        d += be(duration)
        d += fixed(1)
        d += be(UInt16(0x0100))
        d += Data(count: 10)
        d += matrix()
        d += Data(count: 24)
        d += be(UInt32(3))
        return box("mvhd", d)
    }

    static func language(_ code: String) -> UInt16 {
        code.unicodeScalars.reduce(UInt16(0)) { $0 << 5 | UInt16($1.value - 0x60) }
    }

    /// A track: `samples` samples of `delta` units each at the timescale, of `sampleSize` bytes.
    static func trak(id: UInt32, handler: String, codec: String, timescale: UInt32, samples: UInt32, delta: UInt32, sampleSize: UInt32,
                     width: Double = 0, height: Double = 0, language: String = "eng", transform: Data = matrix()) -> Data {
        let duration = samples * delta
        var header = be(UInt32(0x0000_0003))
        header += be(UInt32(0))
        header += be(UInt32(0))
        header += be(id)
        header += be(UInt32(0))
        header += be(duration)
        header += Data(count: 8)
        header += be(UInt32(0))
        header += be(UInt16(handler == "soun" ? 0x0100 : 0))
        header += be(UInt16(0))
        header += transform
        header += fixed(width)
        header += fixed(height)
        let tkhd = box("tkhd", header)
        var media = be(UInt32(0))
        media += be(UInt32(0))
        media += be(UInt32(0))
        media += be(timescale)
        media += be(duration)
        media += be(self.language(language))
        media += be(UInt16(0))
        let mdhd = box("mdhd", media)
        let hdlr = box("hdlr", be(UInt32(0)) + be(UInt32(0)) + Data(handler.utf8) + Data(count: 12) + Data("Handler\0".utf8))
        var entry = Data(count: 6) + be(UInt16(1))
        if handler == "vide" {
            entry += Data(count: 16) + be(UInt16(width)) + be(UInt16(height)) + Data(count: 50)
        } else {
            entry += Data(count: 8) + be(UInt16(2)) + be(UInt16(16)) + Data(count: 4) + be(UInt32(44100 << 16))
        }
        let stsd = box("stsd", be(UInt32(0)) + be(UInt32(1)) + box(codec, entry))
        let stts = box("stts", be(UInt32(0)) + be(UInt32(1)) + be(samples) + be(delta))
        let stsz = box("stsz", be(UInt32(0)) + be(sampleSize) + be(samples))
        let stbl = box("stbl", [stsd, stts, stsz])
        let minf = box("minf", [stbl])
        return box("trak", [tkhd, box("mdia", [mdhd, hdlr, minf])])
    }

    /// iTunes items (`©nam` and friends) with UTF-8 values.
    static func ilst(_ items: [(String, String)]) -> Data {
        let entries = items.map { key, value -> Data in
            let bytes = Data(key.unicodeScalars.map { $0 == "©" ? 0xA9 : UInt8($0.value) })
            var d = Data()
            d.append(be(UInt32(8 + 16 + value.utf8.count)))
            d.append(bytes)
            d.append(box("data", be(UInt32(1)) + be(UInt32(0)) + Data(value.utf8)))
            return d
        }
        return box("udta", [box("meta", be(UInt32(0)) + box("hdlr", be(UInt32(0)) + be(UInt32(0)) + Data("mdir".utf8) + Data(count: 12) + Data([0]))
                                    + box("ilst", entries.reduce(Data(), +)))])
    }

    /// QuickTime metadata (`keys` and `ilst`), as cameras write it.
    static func quickTimeMeta(_ items: [(String, String)]) -> Data {
        var keys = be(UInt32(0)) + be(UInt32(items.count))
        for (key, _) in items { keys += be(UInt32(8 + key.utf8.count)) + Data("mdta".utf8) + Data(key.utf8) }
        var list = Data()
        for (i, item) in items.enumerated() {
            let data = box("data", be(UInt32(1)) + be(UInt32(0)) + Data(item.1.utf8))
            list += be(UInt32(8 + data.count)) + be(UInt32(i + 1)) + data
        }
        return box("meta", [box("hdlr", be(UInt32(0)) + be(UInt32(0)) + Data("mdta".utf8) + Data(count: 12) + Data([0])), box("keys", keys), box("ilst", list)])
    }

    /// A 2-second movie: 640×360 video at 30 fps (French) and AAC audio, with a title and an artist.
    static func movie(rotated: Bool = false) -> Data {
        let video = trak(id: 1, handler: "vide", codec: "avc1", timescale: 600, samples: 60, delta: 20, sampleSize: 1000, width: 640, height: 360,
                         language: "fra", transform: rotated ? matrix(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0) : matrix())
        let audio = trak(id: 2, handler: "soun", codec: "mp4a", timescale: 44100, samples: 86, delta: 1024, sampleSize: 400)
        let moov = box("moov", [mvhd(timescale: 600, duration: 1200), video, audio, ilst([("©nam", "Test Clip"), ("©ART", "Someone")]),
                                quickTimeMeta([("com.apple.quicktime.location.ISO6709", "+48.8577+002.2950/"), ("com.apple.quicktime.make", "Maker")])])
        return box("ftyp", Data("isom".utf8) + be(UInt32(0)) + Data("isommp42".utf8)) + moov + box("mdat", Data(count: 16))
    }

    static func write(_ data: Data, name: String = "clip.mp4") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AVFoundationAssetTests-\(UUID().uuidString)-\(name)")
        try data.write(to: url)
        return url
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVFoundationAssetTests {
    private func wait(_ seconds: Double = 0.05) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<150 where !condition() { try await wait(0.02) }
    }

    private func withAssets<T>(_ body: (FakeAssets, FakeMedia) async throws -> T) async rethrows -> T {
        let assets = FakeAssets(), media = FakeMedia()
        MediaAssetServicesOverride.assets = assets
        MediaServicesOverride.media = media
        defer {
            MediaAssetServicesOverride.assets = nil
            MediaServicesOverride.media = nil
        }
        return try await body(assets, media)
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

    // MARK: Reading MP4 files

    @Test func assetsLoadDurationTracksAndFormatsFromAnMP4File() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        #expect(asset.status(of: .duration) == .notYetLoaded)
        let (duration, tracks, rate) = try await asset.load(.duration, .tracks, .preferredRate)
        #expect(duration == CMTime(value: 1200, timescale: 600))
        #expect(rate == 1)
        #expect(tracks.map(\.trackID) == [1, 2])
        #expect(asset.status(of: .duration) == .loaded(CMTime(value: 1200, timescale: 600)))

        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(video.mediaType == .video)
        #expect(try await video.load(.naturalSize) == CGSize(width: 640, height: 360))
        #expect(try await video.load(.nominalFrameRate) == 30)
        #expect(try await video.load(.minFrameDuration) == CMTime(value: 20, timescale: 600))
        #expect(try await video.load(.naturalTimeScale) == 600)
        #expect(try await video.load(.timeRange) == CMTimeRange(start: .zero, duration: CMTime(value: 1200, timescale: 600)))
        #expect(try await video.load(.languageCode) == "fra")
        #expect(try await video.load(.totalSampleDataLength) == 60_000)
        #expect(try await video.load(.estimatedDataRate) == 240_000)
        #expect(try await video.load(.isEnabled))
        #expect(try await video.load(.mediaCharacteristics).contains(.visual))
        #expect(video.asset === asset)

        let audio = try #require(try await asset.loadTracks(withMediaCharacteristic: .audible).first)
        #expect(audio.trackID == 2)
        #expect(try await audio.load(.naturalTimeScale) == 44100)
        #expect(try await audio.load(.preferredVolume) == 1)
        #expect(try await asset.loadTrack(withTrackID: 2) === audio)
        #expect(try await asset.loadTrack(withTrackID: 9) == nil)
        #expect(try await asset.findUnusedTrackID() == 3)
        #expect(try await asset.load(.isPlayable))
        #expect(try await asset.load(.isExportable))
        #expect(try await asset.load(.isCompatibleWithAirPlayVideo) == false)
    }

    @Test func rotatedVideoKeepsItsTransform() async throws {
        let url = try MP4Builder.write(MP4Builder.movie(rotated: true))
        defer { try? FileManager.default.removeItem(at: url) }
        let video = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let transform = try await video.load(.preferredTransform)
        #expect(transform == CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0))
        let shown = CGRect(origin: .zero, size: try await video.load(.naturalSize)).applying(transform)
        #expect(shown.size == CGSize(width: 360, height: 640))
    }

    @Test func metadataFromITunesAndQuickTimeBoxes() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVAsset(url: url)
        let metadata = try await asset.load(.metadata)
        #expect(Set(metadata.compactMap(\.identifier)) == [.iTunesMetadataSongName, .iTunesMetadataArtist, .quickTimeMetadataLocationISO6709,
                                                            .quickTimeMetadataMake])
        #expect(try await asset.load(.availableMetadataFormats) == [.iTunesMetadata, .quickTimeMetadata])

        let common = try await asset.load(.commonMetadata)
        let title = try #require(AVMetadataItem.metadataItems(from: common, filteredByIdentifier: .commonIdentifierTitle).first)
        #expect(try await title.load(.stringValue) == "Test Clip")
        #expect(title.commonKey == .commonKeyTitle)
        #expect(title.keySpace == .common)
        #expect(AVMetadataItem.metadataItems(from: common, withKey: AVMetadataKey.commonKeyArtist.rawValue, keySpace: .common).first?.stringValue == "Someone")
        #expect(common.contains { $0.commonKey == .commonKeyLocation })

        let iTunes = try await asset.loadMetadata(for: .iTunesMetadata)
        #expect(iTunes.count == 2)
        #expect(iTunes.first?.keySpace == .iTunes)
        #expect((iTunes.first?.key as? NSNumber)?.int32Value == Int32(bitPattern: 0xA96E_616D))
        #expect(iTunes.first?.dataType == "com.apple.metadata.datatype.UTF-8")

        // Sharing drops where it was filmed and on what.
        let shared = AVMetadataItem.metadataItems(from: metadata, filteredBy: .forSharing())
        #expect(Set(shared.compactMap(\.identifier)) == [.iTunesMetadataSongName, .iTunesMetadataArtist])
    }

    @Test func synchronousPropertiesReadLocalFiles() throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        #expect(asset.duration.seconds == 2)
        #expect(asset.tracks(withMediaType: .audio).count == 1)
        #expect(asset.track(withTrackID: 1)?.naturalSize == CGSize(width: 640, height: 360))
        #expect(asset.commonMetadata.contains { $0.commonKey == .commonKeyTitle })
        #expect(asset.isReadable)
    }

    @Test func loadingFailuresThrowAndAreRemembered() async throws {
        let missing = AVURLAsset(url: URL(fileURLWithPath: "/nonexistent/clip.mp4"))
        await #expect(throws: (any Error).self) { try await missing.load(.duration) }
        guard case .failed(let error) = missing.status(of: .duration) else {
            Issue.record("Expected a failed status")
            return
        }
        #expect(error.domain == NSURLErrorDomain)
        #expect(error.code == NSURLErrorFileDoesNotExist)

        let text = try MP4Builder.write(Data("not a movie".utf8), name: "notes.txt")
        defer { try? FileManager.default.removeItem(at: text) }
        do {
            _ = try await AVURLAsset(url: text).load(.tracks)
            Issue.record("A text file loaded as media")
        } catch AVError.fileFormatNotRecognized {
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    @Test func otherMediaComesFromThePlatform() async throws {
        try await withAssets { assets, _ in
            let url = "https://example.com/song.mp3"
            assets.descriptions[url] = MediaDescription(
                durationSeconds: 185.5,
                tracks: [.init(id: 1, mimeType: "video/avc", durationSeconds: 185.5, width: 1920, height: 1080, frameRate: 25, bitRate: 4_000_000),
                         .init(id: 2, mimeType: "audio/mp4a-latm", bitRate: 128_000, language: "deu", sampleRate: 48000, channelCount: 2)],
                rotation: 90, tags: ["title": "Remote", "artist": "Band"], artwork: Data([1, 2, 3]))
            let asset = AVURLAsset(url: URL(string: url)!)
            #expect(try await asset.load(.duration) == CMTime(seconds: 185.5, preferredTimescale: 1000))
            let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
            #expect(try await video.load(.naturalSize) == CGSize(width: 1920, height: 1080))
            #expect(try await video.load(.nominalFrameRate) == 25)
            #expect(try await video.load(.preferredTransform) == CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0))
            let audio = try #require(try await asset.loadTracks(withMediaType: .audio).first)
            #expect(try await audio.load(.languageCode) == "deu")
            #expect(try await audio.load(.naturalTimeScale) == 48000)
            let common = try await asset.load(.commonMetadata)
            #expect(common.first { $0.commonKey == .commonKeyTitle }?.stringValue == "Remote")
            #expect(common.first { $0.commonKey == .commonKeyArtwork }?.dataValue == Data([1, 2, 3]))
            await #expect(throws: (any Error).self) { try await AVURLAsset(url: URL(string: "https://example.com/unknown.mp3")!).load(.duration) }
        }
    }

    // MARK: Metadata items

    @Test func identifiersKeysAndKeySpacesMatchIOS() {
        #expect(AVMetadataItem.identifier(forKey: "@nam", keySpace: .iTunes) == .iTunesMetadataSongName)
        #expect(AVMetadataItem.identifier(forKey: "\u{A9}nam", keySpace: .iTunes)?.rawValue == "itsk/%A9nam")
        #expect(AVMetadataItem.identifier(forKey: NSNumber(value: Int32(bitPattern: 0xA96E_616D)), keySpace: .quickTimeUserData)?.rawValue == "udta/%A9nam")
        #expect(AVMetadataItem.identifier(forKey: "a b/c%", keySpace: .quickTimeMetadata)?.rawValue == "mdta/a%20b%2Fc%25")
        #expect(AVMetadataItem.identifier(forKey: "TIT2", keySpace: .id3) == .id3MetadataTitleDescription)
        #expect(AVMetadataItem.identifier(forKey: "title", keySpace: .common) == .commonIdentifierTitle)
        #expect(AVMetadataItem.keySpace(forIdentifier: .id3MetadataTitleDescription) == .id3)
        #expect(AVMetadataItem.keySpace(forIdentifier: .commonIdentifierTitle) == .common)
        #expect((AVMetadataItem.key(forIdentifier: .iTunesMetadataSongName) as? NSNumber)?.int32Value == -1_452_383_891)
        #expect((AVMetadataItem.key(forIdentifier: .quickTimeMetadataTitle) as? NSString) == "com.apple.quicktime.title")

        let item = AVMutableMetadataItem()
        item.identifier = .id3MetadataLeadPerformer
        item.value = "Singer" as NSString
        item.extendedLanguageTag = "en-GB"
        #expect(item.commonKey == .commonKeyArtist)
        #expect(item.keySpace == .id3)
        #expect(item.stringValue == "Singer")
        let copy = item.copy() as! AVMetadataItem
        #expect(copy.identifier == .id3MetadataLeadPerformer)
        #expect(!(copy is AVMutableMetadataItem))

        let english = AVMutableMetadataItem(), french = AVMutableMetadataItem(), none = AVMutableMetadataItem()
        english.extendedLanguageTag = "en"
        french.extendedLanguageTag = "fr-FR"
        let sorted = AVMetadataItem.metadataItems(from: [english, none, french], filteredAndSortedAccordingToPreferredLanguages: ["fr", "en"])
        #expect(sorted.map { $0 === french ? "fr" : $0 === english ? "en" : "-" } == ["fr", "en", "-"])
        let germanOnly = AVMetadataItem.metadataItems(from: [english, french], filteredAndSortedAccordingToPreferredLanguages: ["de"])
        #expect(germanOnly.isEmpty)
    }

    @Test func valueLoadingHandlersProvideValuesOnLoad() async throws {
        let template = AVMutableMetadataItem()
        template.identifier = .commonIdentifierDescription
        let lazy = AVMetadataItem(propertiesOf: template) { request in request.respond(value: "Loaded later" as NSString) }
        #expect(lazy.identifier == .commonIdentifierDescription)
        #expect(lazy.status(of: .stringValue) == .notYetLoaded)
        #expect(try await lazy.load(.stringValue) == "Loaded later")
        #expect(lazy.status(of: .stringValue) == .loaded("Loaded later"))

        let failing = AVMetadataItem(propertiesOf: template) { request in request.respond(error: AVError(.decodeFailed)) }
        await #expect(throws: (any Error).self) { try await failing.load(.value) }

        let group = AVMutableTimedMetadataGroup(items: [template], timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 5, timescale: 1)))
        group.timeRange = CMTimeRange(start: CMTime(value: 1, timescale: 1), duration: CMTime(value: 2, timescale: 1))
        #expect((group.copy() as! AVTimedMetadataGroup).timeRange.end == CMTime(value: 3, timescale: 1))
    }

    // MARK: Values and errors

    @Test func constantsHaveIOSValues() {
        #expect(AVFileType.mp4.rawValue == "public.mpeg-4")
        #expect(AVFileType.mov.rawValue == "com.apple.quicktime-movie")
        #expect(AVMediaCharacteristic.audible.rawValue == "AVMediaCharacteristicAudible")
        #expect(AVMetadataKeySpace.iTunes.rawValue == "itsk")
        #expect(AVMetadataFormat.quickTimeMetadata.rawValue == "com.apple.quicktime.mdta")
        #expect(AVVideoCodecType.h264.rawValue == "avc1")
        #expect(AVVideoCodecKey == "AVVideoCodecKey")
        #expect(AVAssetExportPresetPassthrough == "AVAssetExportPresetPassthrough")
        #expect(AVError.Code.fileAlreadyExists.rawValue == -11823)
        #expect(AVError.Code.exportFailed.rawValue == -11820)
        #expect(AVError.fileAlreadyExists == .fileAlreadyExists)
        #expect(NSNotification.Name.AVAssetDurationDidChange.rawValue == "AVAssetDurationDidChangeNotification")
    }

    @Test func errorsReadTheirUserInfo() {
        let error = AVError(.diskFull, userInfo: [AVErrorFileSizeKey: NSNumber(value: 1024), AVErrorPersistentTrackIDKey: NSNumber(value: 2),
                                                 AVErrorMediaTypeKey: "vide", AVErrorTimeKey: CMTime(value: 3, timescale: 1),
                                                 AVErrorFileTypeKey: AVFileType.mp4.rawValue])
        #expect(error.fileSize == 1024)
        #expect(error.persistentTrackID == 2)
        #expect(error.mediaType == .video)
        #expect(error.time == CMTime(value: 3, timescale: 1))
        #expect(error.fileType == .mp4)
        #expect(error.recordingSuccessfullyFinished == nil)
        let ns = error as NSError
        #expect(ns.domain == AVFoundationErrorDomain)
        #expect(ns.code == -11807)
        #expect(AVError.Code.diskFull ~= error)
        #expect(!(AVError.Code.unknown ~= error))
    }

    @Test func timesBoxAndArchive() throws {
        let time = CMTime(value: 1001, timescale: 30000)
        #expect(NSValue(time: time).timeValue == time)
        let range = CMTimeRange(start: CMTime(value: 2, timescale: 1), duration: .positiveInfinity)
        let boxed = NSValue(timeRange: range).timeRangeValue
        #expect(boxed.start == range.start)
        #expect(boxed.duration.isPositiveInfinity)

        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(time, forKey: "t")
        archiver.encode(range, forKey: "r")
        archiver.finishEncoding()
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        #expect(unarchiver.decodeTime(forKey: "t") == time)
        #expect(unarchiver.decodeTimeRange(forKey: "r").start == range.start)
        #expect(!unarchiver.decodeTime(forKey: "missing").isValid)
    }

    // MARK: Images

    @Test func imageGeneratorMakesFramesThroughThePlatform() async throws {
        try await withDecoder {
            try await withAssets { assets, _ in
                let url = URL(string: "https://example.com/clip.mp4")!
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
                let (image, actual) = try await generator.image(at: CMTime(seconds: 1.25, preferredTimescale: 600))
                #expect(image.width == 64 && image.height == 36)
                #expect(actual.seconds == 1.2)
                #expect(assets.frames.value.last?.option == .closestSync)

                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                generator.maximumSize = CGSize(width: 32, height: 32)
                let small = try await generator.image(at: CMTime(value: 2, timescale: 1)).image
                #expect(assets.frames.value.last?.option == .closest)
                #expect(assets.frames.value.last?.maxWidth == 32)
                #expect(small.width == 32 && small.height == 18)

                await #expect(throws: (any Error).self) { try await generator.image(at: CMTime(value: 500, timescale: 1)) }

                var results: [AVAssetImageGenerator.Result] = []
                for await element in generator.images(for: [CMTime(value: 1, timescale: 1), CMTime(value: 200, timescale: 1)]) {
                    results.append((try? element.image) != nil ? .succeeded : .failed)
                }
                #expect(results == [.succeeded, .failed])

                let done = Box<[(CMTime, AVAssetImageGenerator.Result)]>([])
                generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: .zero), NSValue(time: CMTime(value: 300, timescale: 1))]) { requested, _, _, result, _ in
                    done.value.append((requested, result))
                }
                try await until { done.value.count == 2 }
                #expect(done.value.map(\.1) == [.succeeded, .failed])
            }
        }
    }

    @Test func imageGeneratorWithoutThePlatformFails() async throws {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(string: "https://example.com/clip.mp4")!))
        do {
            _ = try await generator.image(at: .zero)
            Issue.record("Made an image without a decoder")
        } catch AVError.decoderNotFound {
        }
    }

    // MARK: Export

    @Test func exportCopiesSamplesIntoANewFile() async throws {
        try await withAssets { assets, _ in
            let source = try MP4Builder.write(MP4Builder.movie())
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).mp4")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: destination)
            }
            let asset = AVURLAsset(url: source)
            #expect(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) == nil)
            #expect(await AVAssetExportSession.compatibility(ofExportPreset: AVAssetExportPresetAppleM4A, with: asset, outputFileType: .m4a))
            #expect(await !AVAssetExportSession.compatibility(ofExportPreset: AVAssetExportPresetAppleM4A, with: asset, outputFileType: .mov))

            let session = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough))
            session.timeRange = CMTimeRange(start: CMTime(value: 1, timescale: 2), duration: CMTime(value: 1, timescale: 1))
            #expect(await session.compatibleFileTypes.contains(.mp4))
            #expect(try await session.estimatedMaximumDuration == CMTime(seconds: 1, preferredTimescale: 600))
            #expect(try await session.estimatedOutputFileLengthInBytes > 0)
            try await session.export(to: destination, as: .mp4)
            #expect(FileManager.default.fileExists(atPath: destination.path))
            let copy = try #require(assets.remuxes.value.last)
            #expect(copy.start == 0.5 && copy.end == 1.5)
            #expect(copy.audio && copy.video)
            #expect(session.status == .completed)

            // A file already there isn't replaced.
            let again = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A))
            do {
                try await again.export(to: destination, as: .m4a)
                Issue.record("Exported over an existing file")
            } catch AVError.fileAlreadyExists {
            }
            #expect(again.status == .failed)
        }
    }

    @Test func deprecatedExportReportsStatusAndAudioOnly() async throws {
        try await withAssets { assets, _ in
            let source = try MP4Builder.write(MP4Builder.movie())
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).m4a")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: destination)
            }
            let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetAppleM4A))
            session.outputURL = destination
            session.outputFileType = .m4a
            await session.export()
            #expect(session.status == .completed)
            #expect(assets.remuxes.value.last?.video == false)

            assets.remuxFailure = "codec not supported"
            let failing = try #require(AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetPassthrough))
            failing.outputURL = destination.deletingPathExtension().appendingPathExtension("second.mp4")
            failing.outputFileType = .mp4
            await failing.export()
            #expect(failing.status == .failed)
            #expect((failing.error as NSError?)?.code == AVError.Code.exportFailed.rawValue)
        }
    }

    // MARK: Queue players

    @Test func queuePlayerAdvancesThroughItsItems() async throws {
        try await withAssets { _, media in
            let items = (1...3).map { AVPlayerItem(url: URL(string: "https://example.com/\($0).mp4")!) }
            let player = AVQueuePlayer(items: items)
            #expect(player.actionAtItemEnd == .advance)
            #expect(player.items() == items)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 3, width: 10, height: 10))
            player.play()
            native.onEvent?(.completed)
            #expect(player.currentItem === items[1])
            #expect(player.rate == 1)
            #expect(native.sources.last?.url == "https://example.com/2.mp4")

            let extra = AVPlayerItem(url: URL(string: "https://example.com/extra.mp4")!)
            #expect(player.canInsert(extra, after: items[1]))
            #expect(!player.canInsert(items[2], after: nil))
            player.insert(extra, after: items[1])
            #expect(player.items() == [items[1], extra, items[2]])
            player.remove(items[2])
            player.advanceToNextItem()
            #expect(player.items() == [extra])
            native.onEvent?(.prepared(duration: 3, width: 10, height: 10))
            native.onEvent?(.completed)
            #expect(player.currentItem == nil)
            #expect(player.rate == 0)
            player.insert(items[0], after: nil)
            #expect(player.currentItem === items[0])
            player.removeAllItems()
            #expect(player.items().isEmpty)
        }
    }

    @Test func looperRequeuesCopiesOfItsItem() async throws {
        try await withAssets { _, media in
            let player = AVQueuePlayer()
            let template = AVPlayerItem(url: URL(string: "https://example.com/loop.mp4")!)
            let looper = AVPlayerLooper(player: player, templateItem: template)
            #expect(looper.status == .ready)
            #expect(looper.loopingPlayerItems.count == 3)
            #expect(looper.loopingPlayerItems.allSatisfy { $0.template === template && $0 !== template })
            #expect(player.items() == looper.loopingPlayerItems)
            let native = try #require(media.players.first)
            player.play()
            for loop in 1...4 {
                native.onEvent?(.prepared(duration: 1, width: 10, height: 10))
                native.onEvent?(.completed)
                try await wait()
                #expect(looper.loopCount == loop)
                #expect(player.items().count == 3)
            }
            looper.disableLooping()
            #expect(player.items().count == 1)
            #expect(looper.status == .cancelled)
        }
    }

    @Test func aLooperThatStopsLoopingStillEndsTheCopyAtTheRangesEnd() async throws {
        try await withAssets { _, media in
            let player = AVQueuePlayer()
            let template = AVPlayerItem(url: URL(string: "https://example.com/loop.mp4")!)
            let range = CMTimeRange(start: CMTime(value: 2, timescale: 1), end: CMTime(value: 6, timescale: 1))
            let looper = AVPlayerLooper(player: player, templateItem: template, timeRange: range)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 20, width: 10, height: 10))
            player.play()
            native.finishSeek()
            native.time = 3
            try await wait(0.15)
            looper.disableLooping()
            #expect(player.items().count == 1)
            native.time = 6.5
            try await until { player.currentItem == nil }
            #expect(player.currentItem == nil)
            #expect(looper.loopCount == 1)
        }
    }

    @Test func boundaryObserversFireWhenPlaybackCrossesTheirTimes() async throws {
        try await withAssets { _, media in
            let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 10, width: 10, height: 10))
            let fired = Box(0)
            let observer = player.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(value: 2, timescale: 1))], queue: .main) { fired.value += 1 }
            player.play()
            native.time = 1
            try await wait(0.15)
            native.time = 2.5
            try await until { fired.value == 1 }
            #expect(fired.value == 1)
            player.removeTimeObserver(observer)
            native.time = 1
            try await wait(0.1)
            native.time = 3
            try await wait(0.15)
            #expect(fired.value == 1)

            #expect(await player.preroll(atRate: 1))
            player.pause()
        }
    }
}
}
