import Testing
import Foundation
import Rasterizer
import UIKitPlatform
import AVFoundation
@testable import UIKit

// AVFoundation's media selection, HLS variants and downloads, playback logs and video compositions: MP4 files
// and HLS playlists written here, read by AVFoundation's own parsers, with the fake platform players.

/// A small HLS stream in a temporary folder: two video variants, two audio renditions and a subtitle rendition,
/// each with two segments.
struct LocalStream {
    let folder: URL
    var master: URL { folder.appendingPathComponent("master.m3u8") }

    static func segment(_ name: String) -> Data { Data("segment \(name);".utf8) }

    init(live: Bool = false) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("LocalStream-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let master = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,CHANNELS="2",URI="audio-en.m3u8"
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="French",LANGUAGE="fr",AUTOSELECT=YES,CHANNELS="6",URI="audio-fr.m3u8"
        #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="English",LANGUAGE="en",AUTOSELECT=YES,URI="subs-en.m3u8"
        #EXT-X-STREAM-INF:BANDWIDTH=800000,AVERAGE-BANDWIDTH=700000,RESOLUTION=640x360,FRAME-RATE=30.000,CODECS="avc1.4d401e,mp4a.40.2",AUDIO="aud",SUBTITLES="subs"
        low.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=2400000,RESOLUTION=1280x720,FRAME-RATE=30.000,CODECS="avc1.640028,mp4a.40.2",AUDIO="aud",SUBTITLES="subs",REQ-VIDEO-LAYOUT="CH-STEREO"
        high.m3u8

        """
        try Data(master.utf8).write(to: self.master)
        for (name, ext) in [("low", "ts"), ("high", "ts"), ("audio-en", "aac"), ("audio-fr", "aac"), ("subs-en", "vtt")] {
            var playlist = "#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:4\n"
            if !live { playlist += "#EXT-X-PLAYLIST-TYPE:VOD\n" }
            for i in 0..<2 {
                playlist += "#EXTINF:4.0,\n\(name)\(i).\(ext)\n"
                try Self.segment("\(name)\(i)").write(to: folder.appendingPathComponent("\(name)\(i).\(ext)"))
            }
            if !live { playlist += "#EXT-X-ENDLIST\n" }
            try Data(playlist.utf8).write(to: folder.appendingPathComponent("\(name).m3u8"))
        }
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }
}

/// Records what a download tells its delegate.
final class DownloadRecorder: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _events: [String] = []
    private var _finished: URL?
    private var _completed = false
    private var _error: (any Error)?
    var events: [String] { lock.withLock { _events } }
    var finished: URL? { lock.withLock { _finished } }
    var completed: Bool { lock.withLock { _completed } }
    var error: (any Error)? { lock.withLock { _error } }

    private func note(_ event: String) { lock.withLock { _events.append(event) } }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) { note("willDownloadTo") }
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadVariants variants: [AVAssetVariant]) {
        note("variants \(variants.map { Int($0.peakBitRate ?? 0) })")
    }
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didResolve resolvedMediaSelection: AVMediaSelection) { note("didResolve") }
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        lock.withLock { _finished = location }
        note("didFinish")
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        lock.withLock {
            _error = error
            _events.append("didComplete")
            _completed = true
        }
    }
}

/// Counts what a video composition's validation finds.
final class ValidationRecorder: NSObject, AVVideoCompositionValidationHandling, @unchecked Sendable {
    var invalidKeys: [String] = []
    var emptyRanges: [CMTimeRange] = []
    var invalidTrackIDs: [CMPersistentTrackID] = []

    func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingInvalidValueForKey key: String) -> Bool {
        invalidKeys.append(key)
        return true
    }
    func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingEmptyTimeRange timeRange: CMTimeRange) -> Bool {
        emptyRanges.append(timeRange)
        return true
    }
    func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingInvalidTrackIDIn videoCompositionInstruction: any AVVideoCompositionInstructionProtocol,
                          layerInstruction: AVVideoCompositionLayerInstruction, asset: AVAsset) -> Bool {
        invalidTrackIDs.append(layerInstruction.trackID)
        return true
    }
}

extension MP4Builder {
    /// A 2-second movie with 640×360 video and two audio tracks, English (track 2) then French (track 3).
    static func twoLanguageMovie() -> Data {
        let video = trak(id: 1, handler: "vide", codec: "avc1", timescale: 600, samples: 60, delta: 20, sampleSize: 1000, width: 640, height: 360)
        let english = trak(id: 2, handler: "soun", codec: "mp4a", timescale: 44100, samples: 86, delta: 1024, sampleSize: 400, language: "eng")
        let french = trak(id: 3, handler: "soun", codec: "mp4a", timescale: 44100, samples: 86, delta: 1024, sampleSize: 400, language: "fra")
        let moov = box("moov", [mvhd(timescale: 600, duration: 1200), video, english, french])
        return box("ftyp", Data("isom".utf8) + be(UInt32(0)) + Data("isommp42".utf8)) + moov + box("mdat", Data(count: 16))
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVFoundationPlaybackModelTests {
    private func wait(_ seconds: Double = 0.05) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<250 where !condition() { try await wait(0.02) }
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

    // MARK: Media selection

    @Test func fileAudioTracksMakeASelectionGroup() async throws {
        let url = try MP4Builder.write(MP4Builder.twoLanguageMovie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let characteristics = try await asset.load(.availableMediaCharacteristicsWithMediaSelectionOptions)
        #expect(characteristics == [.audible])
        let group = try #require(try await asset.loadMediaSelectionGroup(for: .audible))
        #expect(try await asset.loadMediaSelectionGroup(for: .legible) == nil)
        #expect(group.options.count == 2)
        #expect(group.options.map(\.extendedLanguageTag) == ["en", "fr"])
        #expect(group.options.allSatisfy { $0.mediaType == .audio && $0.isPlayable })
        #expect(group.defaultOption == group.options.first)
        #expect(!group.allowsEmptySelection)
        #expect(AVMediaSelectionGroup.mediaSelectionOptions(from: group.options, with: Locale(identifier: "fr")).map(\.extendedLanguageTag) == ["fr"])
        #expect(AVMediaSelectionGroup.playableMediaSelectionOptions(from: group.options).count == 2)

        let preferred = try await asset.load(.preferredMediaSelection)
        #expect(preferred.selectedMediaOption(in: group) == group.options.first)
        let changed = try #require(preferred.mutableCopy() as? AVMutableMediaSelection)
        changed.select(group.options[1], in: group)
        #expect(changed.selectedMediaOption(in: group) == group.options[1])
        #expect(preferred.selectedMediaOption(in: group) == group.options.first)
        #expect(try await asset.load(.allMediaSelections).count == 2)
    }

    @Test func choosingAnAudioOptionSwitchesTheNativeTrack() async throws {
        try await withAssets { _, media in
            let url = try MP4Builder.write(MP4Builder.twoLanguageMovie())
            defer { try? FileManager.default.removeItem(at: url) }
            let asset = AVURLAsset(url: url)
            let group = try #require(try await asset.loadMediaSelectionGroup(for: .audible))
            let item = AVPlayerItem(asset: asset)
            let player = AVPlayer(playerItem: item)
            let native = try #require(media.players.first)
            native.nativeTracks = [MediaPlayerTrack(kind: .video, language: "und"), MediaPlayerTrack(kind: .audio, language: "eng", isSelected: true),
                                   MediaPlayerTrack(kind: .audio, language: "fra")]
            native.onEvent?(.prepared(duration: 2, width: 640, height: 360))
            #expect(native.trackSelections.last?.index == 1)
            #expect(item.currentMediaSelection.selectedMediaOption(in: group) == group.options[0])

            item.select(group.options[1], in: group)
            #expect(native.trackSelections.last?.index == 2)
            #expect(native.trackSelections.last?.selected == true)
            #expect(item.currentMediaSelection.selectedMediaOption(in: group) == group.options[1])

            // Criteria preferring French pick it for an automatic group.
            item.selectMediaOptionAutomatically(in: group)
            player.setMediaSelectionCriteria(AVPlayerMediaSelectionCriteria(preferredLanguages: ["fr"], preferredMediaCharacteristics: nil),
                                             forMediaCharacteristic: .audible)
            #expect(player.mediaSelectionCriteria(forMediaCharacteristic: .audible)?.preferredLanguages == ["fr"])
            #expect(item.currentMediaSelection.selectedMediaOption(in: group) == group.options[1])
            _ = player
        }
    }

    // MARK: HLS

    @Test func streamRenditionsAndVariantsComeFromTheMultivariantPlaylist() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let asset = AVURLAsset(url: stream.master)
        let audio = try #require(try await asset.loadMediaSelectionGroup(for: .audible))
        #expect(audio.options.map(\.displayName) == ["English", "French"])
        #expect(audio.options.map(\.extendedLanguageTag) == ["en", "fr"])
        #expect(audio.defaultOption == audio.options.first)
        let subtitles = try #require(try await asset.loadMediaSelectionGroup(for: .legible))
        #expect(subtitles.allowsEmptySelection)
        #expect(subtitles.options.map(\.mediaType) == [.subtitle])

        let variants = try await asset.load(.variants)
        #expect(variants.count == 2)
        #expect(variants.map(\.peakBitRate) == [800_000, 2_400_000])
        #expect(variants[0].averageBitRate == 700_000)
        #expect(variants[1].averageBitRate == nil)
        let video = try #require(variants[0].videoAttributes)
        #expect(video.presentationSize == CGSize(width: 640, height: 360))
        #expect(video.nominalFrameRate == 30)
        #expect(video.codecTypes == [kCMVideoCodecType_H264])
        #expect(variants[0].audioAttributes?.formatIDs == [kAudioFormatMPEG4AAC])
        let french = try #require(variants[0].audioAttributes?.renditionSpecificAttributes(for: audio.options[1]))
        #expect(french.channelCount == 6)

        let wide = AVAssetVariantQualifier.predicate(forPresentationWidth: 1000, operatorType: .greaterThan)
        #expect(variants.filter { wide.evaluate(with: $0) }.map(\.peakBitRate) == [2_400_000])
        let surround = AVAssetVariantQualifier.predicate(forChannelCount: 6, mediaSelectionOption: audio.options[1], operatorType: .equalTo)
        #expect(variants.allSatisfy { surround.evaluate(with: $0) })
        let stereo = AVAssetVariantQualifier.predicate(forChannelCount: 6, mediaSelectionOption: audio.options[0], operatorType: .equalTo)
        #expect(!variants.contains { stereo.evaluate(with: $0) })

        let options = await AVAssetPlaybackAssistant(asset: asset).playbackConfigurationOptions
        #expect(options == [.stereoVideo])
    }

    @Test func downloadsAStreamIntoAPackageThatPlaysOffline() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let recorder = DownloadRecorder()
        // The ordering assertions below require a serial delegate queue.
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: recorder, delegateQueue: queue)
        let asset = AVURLAsset(url: stream.master)
        let configuration = AVAssetDownloadConfiguration(asset: asset, title: "Neutral Title")
        configuration.primaryContentConfiguration.variantQualifiers = [
            AVAssetVariantQualifier(predicate: AVAssetVariantQualifier.predicate(forPresentationHeight: 720, operatorType: .equalTo)),
        ]
        let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        #expect(task.state == .suspended)
        task.resume()
        try await until { recorder.completed }
        #expect(recorder.completed)
        #expect(recorder.error == nil)
        #expect(task.state == .completed)
        let location = try #require(recorder.finished)
        defer { try? FileManager.default.removeItem(at: location) }
        #expect(location.pathExtension == "movpkg")
        #expect(recorder.events.first == "willDownloadTo")
        #expect(recorder.events.contains("variants [2400000]"))
        #expect(recorder.events.contains("didResolve"))
        #expect(recorder.events.suffix(2) == ["didFinish", "didComplete"])
        #expect(task.progress.fractionCompleted == 1)

        // The chosen variant's segments, joined; and the default audio rendition beside them.
        let joined = try Data(contentsOf: location.appendingPathComponent("media.ts"))
        #expect(joined == LocalStream.segment("high0") + LocalStream.segment("high1"))
        let files = try FileManager.default.contentsOfDirectory(atPath: location.path)
        #expect(files.contains { $0.hasPrefix("rendition-0") })

        // The package opens as an asset of its own.
        let offline = AVURLAsset(url: location)
        #expect(offline.assetCache?.isPlayableOffline == true)

        // Its storage policy is kept.
        let policy = AVMutableAssetDownloadStorageManagementPolicy()
        policy.priority = .important
        policy.expirationDate = Date(timeIntervalSinceNow: 3600)
        AVAssetDownloadStorageManager.shared().setStorageManagementPolicy(policy, for: location)
        let stored = try #require(AVAssetDownloadStorageManager.shared().storageManagementPolicy(for: location))
        #expect(stored.priority == .important)
        #expect(abs(stored.expirationDate.timeIntervalSince(policy.expirationDate)) < 1)
        #expect(AVAssetDownloadedAssetEvictionPriority.default.rawValue == "Default")
    }

    @Test func liveStreamsCantBeDownloaded() async throws {
        let stream = try LocalStream(live: true)
        defer { stream.remove() }
        let recorder = DownloadRecorder()
        let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: recorder, delegateQueue: OperationQueue())
        let task = session.makeAssetDownloadTask(downloadConfiguration: AVAssetDownloadConfiguration(asset: AVURLAsset(url: stream.master), title: "Live"))
        task.resume()
        try await until { recorder.completed }
        #expect(recorder.error != nil)
        #expect(task.state == .completed)
        try? FileManager.default.removeItem(at: task.destinationURL)
    }

    // MARK: Logs

    @Test func playbackFillsTheAccessAndErrorLogs() async throws {
        try await withAssets { _, media in
            let url = URL(string: "https://example.com/neutral.mp4")!
            let item = AVPlayerItem(url: url)
            #expect(item.accessLog() == nil)
            var stalls = 0
            let observer = NotificationCenter.default.addObserver(forName: AVPlayerItem.playbackStalledNotification, object: item, queue: nil) { _ in stalls += 1 }
            defer { NotificationCenter.default.removeObserver(observer) }
            let player = AVPlayer(playerItem: item)
            let native = try #require(media.players.first)
            native.onEvent?(.prepared(duration: 30, width: 640, height: 360))
            player.play()
            native.onEvent?(.buffering(true))
            native.onEvent?(.buffering(false))
            player.seek(to: CMTime(seconds: 5, preferredTimescale: 600))
            native.finishSeek()
            let event = try #require(item.accessLog()?.events.first)
            #expect(item.accessLog()?.events.count == 1)
            #expect(event.uri == url.absoluteString)
            #expect(event.playbackType == "VOD")
            #expect(event.numberOfStalls == 1)
            #expect(event.numberOfMediaRequests == 1)
            #expect(event.playbackSessionID != nil)
            #expect(stalls == 1)
            #expect(event.numberOfDroppedVideoFrames == -1)
            let text = try #require(item.accessLog()?.extendedLogData())
            #expect(String(decoding: text, as: UTF8.self).hasPrefix("#Version: 1.0"))

            #expect(item.errorLog() == nil)
            native.onEvent?(.failed(what: 1, extra: -1004))
            let failure = try #require(item.errorLog()?.events.first)
            #expect(failure.errorStatusCode == -1004)
            #expect(failure.uri == url.absoluteString)
        }
    }

    // MARK: Metadata

    @Test func dateRangeGroupsKeepTheirDates() throws {
        let start = Date(timeIntervalSince1970: 1_000), end = Date(timeIntervalSince1970: 2_000)
        let item = AVMutableMetadataItem()
        item.identifier = .commonIdentifierTitle
        item.value = "Neutral" as NSString
        let group = AVDateRangeMetadataGroup(items: [item], start: start, end: end)
        #expect(group.startDate == start && group.endDate == end)
        #expect(group.items.count == 1)
        let mutable = try #require(group.mutableCopy() as? AVMutableDateRangeMetadataGroup)
        mutable.endDate = nil
        mutable.items = []
        #expect(mutable.endDate == nil && mutable.items.isEmpty)
        #expect(group.endDate == end && group.items.count == 1)
    }

    // MARK: Video compositions

    @Test func newCompositionsAndInstructionsHaveIOSDefaults() {
        let composition = AVMutableVideoComposition()
        #expect(!composition.frameDuration.isValid)
        #expect(composition.renderSize == .zero)
        #expect(composition.renderScale == 1)
        #expect(AVVideoComposition.Configuration().frameDuration == .zero)

        let instruction = AVMutableVideoCompositionInstruction()
        #expect(!instruction.timeRange.isValid)
        #expect(instruction.enablePostProcessing)
        #expect(instruction.passthroughTrackID == kCMPersistentTrackID_Invalid)
        #expect(!instruction.containsTweening)
        #expect(instruction.requiredSourceTrackIDs.isEmpty)

        let layer = AVMutableVideoCompositionLayerInstruction()
        layer.trackID = 7
        layer.setOpacityRamp(fromStartOpacity: 0, toEndOpacity: 1, timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        instruction.layerInstructions = [layer]
        #expect(instruction.containsTweening)
        #expect(instruction.requiredSourceTrackIDs.compactMap { ($0 as? NSNumber)?.int32Value } == [7])
    }

    @Test func layerRampsHoldAndInterpolateAsOnIOS() {
        let second = { (s: Int64) in CMTime(value: s, timescale: 1) }
        let layer = AVMutableVideoCompositionLayerInstruction()
        layer.setOpacity(0.5, at: second(1))
        layer.setOpacityRamp(fromStartOpacity: 0.5, toEndOpacity: 1, timeRange: CMTimeRange(start: second(2), duration: second(2)))
        var start: Float = 0, end: Float = 0
        var range = CMTimeRange.invalid

        // A held value lasts until the next ramp.
        #expect(layer.getOpacityRamp(for: CMTime(value: 3, timescale: 2), startOpacity: &start, endOpacity: &end, timeRange: &range))
        #expect(start == 0.5 && end == 0.5)
        #expect(range == CMTimeRange(start: second(1), duration: second(1)))
        // Before the first ramp: the first ramp.
        #expect(layer.getOpacityRamp(for: .zero, startOpacity: &start, endOpacity: &end, timeRange: &range))
        #expect(range.start == second(1))
        // Past the last ramp's end: false, with the last ramp.
        #expect(!layer.getOpacityRamp(for: second(5), startOpacity: &start, endOpacity: &end, timeRange: &range))
        #expect(start == 0.5 && end == 1)
        #expect(range == CMTimeRange(start: second(2), duration: second(2)))

        var configuration = AVVideoCompositionLayerInstruction.Configuration(trackID: 3)
        configuration.addOpacityRamp(.init(timeRange: CMTimeRange(start: second(2), duration: second(2)), start: 0, end: 1))
        let built = AVVideoCompositionLayerInstruction(configuration: configuration)
        #expect(built.trackID == 3)
        #expect(built.opacityRamp(at: second(3))?.end == 1)
    }

    @Test func validationReportsGapsBadValuesAndUnknownTracks() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let layer = AVVideoCompositionLayerInstruction(configuration: .init(trackID: 9))
        let instruction = AVVideoCompositionInstruction(configuration: .init(layerInstructions: [layer],
                                                                             timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1))))
        let composition = AVVideoComposition(configuration: .init(frameDuration: CMTime(value: 1, timescale: 30), instructions: [instruction],
                                                                  renderSize: CGSize(width: 640, height: 360)))
        let recorder = ValidationRecorder()
        let valid = try await composition.isValid(for: asset, timeRange: CMTimeRange(start: .zero, duration: .positiveInfinity), validationDelegate: recorder)
        #expect(!valid)
        #expect(recorder.invalidKeys.isEmpty)
        #expect(recorder.invalidTrackIDs == [9])
        #expect(recorder.emptyRanges == [CMTimeRange(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 1200, timescale: 600))])

        let empty = AVVideoComposition(configuration: .init())
        let second = ValidationRecorder()
        #expect(try await !empty.isValid(for: nil, timeRange: .invalid, validationDelegate: second))
        #expect(second.invalidKeys == ["frameDuration", "renderSize"])

        let fromAsset = try await AVVideoComposition.videoComposition(withPropertiesOf: asset)
        #expect(fromAsset.renderSize == CGSize(width: 640, height: 360))
        #expect(fromAsset.frameDuration == CMTime(value: 1, timescale: 30))
        #expect(try await fromAsset.isValid(for: asset, timeRange: CMTimeRange(start: .zero, duration: .positiveInfinity), validationDelegate: nil))
    }

    @Test func imageGeneratorDrawsThroughAVideoComposition() async throws {
        try await withAssets { _, _ in
            try await withDecoder {
                let url = try MP4Builder.write(MP4Builder.movie())
                defer { try? FileManager.default.removeItem(at: url) }
                let asset = AVURLAsset(url: url)
                let generator = AVAssetImageGenerator(asset: asset)
                let composition = AVMutableVideoComposition()
                composition.frameDuration = CMTime(value: 1, timescale: 30)
                composition.renderSize = CGSize(width: 32, height: 18)
                generator.videoComposition = composition
                let (image, _) = try await generator.image(at: .zero)
                #expect(image.width == 32 && image.height == 18)

                composition.renderSize = .zero
                generator.videoComposition = composition
                do {
                    _ = try await generator.image(at: .zero)
                    Issue.record("Drew a composition without a size")
                } catch AVError.invalidVideoComposition {
                }
            }
        }
    }

    @Test func exportsThatCopySamplesRefuseAVideoComposition() async throws {
        try await withAssets { _, _ in
            let source = try MP4Builder.write(MP4Builder.movie())
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).m4a")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: destination)
            }
            let asset = AVURLAsset(url: source)
            let session = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A))
            #expect(session.audioTimePitchAlgorithm == .spectral)
            session.videoComposition = try await AVVideoComposition.videoComposition(withPropertiesOf: asset)
            do {
                try await session.export(to: destination, as: .m4a)
                Issue.record("Exported with a video composition")
            } catch AVError.invalidVideoComposition {
            }
            #expect(session.status == .failed)
        }
    }
}
}
