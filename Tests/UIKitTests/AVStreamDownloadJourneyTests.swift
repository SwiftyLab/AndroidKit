@testable import AVFoundation
#if canImport(_CryptoExtras)
import Crypto
import _CryptoExtras
#endif
import CoreMedia
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

// Wait for the session's terminal callback, without polling the filesystem or the task state.
private final class StreamDownloadDelegate: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
    let completion: @Sendable (URLSessionTask, (any Error)?) -> Void

    init(completion: @escaping @Sendable (URLSessionTask, (any Error)?) -> Void) {
        self.completion = completion
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        completion(task, error)
    }
}

private final class DefaultStreamDelegate: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVStreamDownloadJourneyTests {
    @Test func audioRenditionSelectionCanBeSerializedAndRestored() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let playlist = try String(contentsOf: stream.master, encoding: .utf8)
        try playlist.replacingOccurrences(of: "TYPE=SUBTITLES,", with: "TYPE=SUBTITLES,FORCED=YES,")
            .write(to: stream.master, atomically: true, encoding: .utf8)
        let source = AVURLAsset(url: stream.master)
        let result: AVMediaSelectionGroup? = await withCheckedContinuation { done in
            source.loadMediaSelectionGroup(for: .audible) { group, _ in done.resume(returning: group) }
        }
        let group = try #require(result)
        let subtitles = try #require(try await source.loadMediaSelectionGroup(for: .legible))
        let duplicate = try #require(group.copy(with: nil) as? AVMediaSelectionGroup)
        #expect(duplicate.isEqual(group) && duplicate.hash == group.hash && !group.isEqual(subtitles))
        #expect(group.customMediaSelectionScheme == nil)
        let audio = AVMediaSelectionGroup.mediaSelectionOptions(from: group.options, withMediaCharacteristics: [.audible])
        let sounds = AVMediaSelectionGroup.mediaSelectionOptions(from: group.options, withoutMediaCharacteristics: [.legible])
        try #require(audio == sounds && audio.count == 2)
        let english = audio[0], french = audio[1]
        #expect(english.hasMediaCharacteristic(.audible) && english.mediaSubTypes.isEmpty)
        let forced = try #require(subtitles.options.first)
        #expect(forced.hasMediaCharacteristic(.containsOnlyForcedSubtitles))
        #expect(english.associatedMediaSelectionOption(in: subtitles) == forced)
        #expect(french.associatedMediaSelectionOption(in: subtitles) == nil)
        #expect(french.locale?.identifier == "fr")
        #expect(french.commonMetadata.isEmpty && french.availableMetadataFormats.isEmpty)
        #expect(french.metadata(forFormat: AVMetadataFormat.iTunesMetadata.rawValue).isEmpty)
        let copied = try #require(french.copy(with: nil) as? AVMediaSelectionOption)
        #expect(copied.hash == french.hash && group.mediaSelectionOption(withPropertyList: copied.propertyList()) == french)
        #expect(group.mediaSelectionOption(withPropertyList: ["Rendition": "missing"]) == nil)
        let item = AVPlayerItem(asset: source)
        #expect(item.selectableMediaSelectionOptions(in: group) == audio)
        item.select(french, in: group)
        #expect(item.selectedMediaOption(in: group) == french)
        let manual = item.currentMediaSelection
        let restored = try #require(manual.copy() as? AVMediaSelection)
        #expect(restored.isEqual(manual) && restored.hash == manual.hash)
        #expect(!manual.mediaSelectionCriteriaCanBeAppliedAutomatically(to: group))
        item.selectMediaOptionAutomatically(in: group)
        #expect(item.currentMediaSelection.mediaSelectionCriteriaCanBeAppliedAutomatically(to: group))
        let criteria = AVPlayerMediaSelectionCriteria(principalMediaCharacteristics: [.audible], preferredLanguages: ["fr"],
                                                      preferredMediaCharacteristics: nil)
        #expect(criteria.principalMediaCharacteristics == [.audible])
        let configuration = AVAssetDownloadConfiguration(asset: source, title: "Language test")
        configuration.setInterstitialMediaSelectionCriteria([criteria], forMediaCharacteristic: .audible)
        let primary = configuration.primaryContentConfiguration
        primary.mediaSelections = [manual]
        let variant = try #require(source.variants.first)
        let qualifier = AVAssetVariantQualifier(variant: variant)
        primary.variantQualifiers = [try #require(qualifier.copy(with: nil) as? AVAssetVariantQualifier)]
        let saved = try #require(primary.copy(with: nil) as? AVAssetDownloadContentConfiguration)
        primary.mediaSelections = []
        #expect(saved.mediaSelections == [manual] && saved.variantQualifiers.first === qualifier)
        let video = try #require(variant.videoAttributes)
        #expect(video.videoRange == .sdr && video.videoLayoutAttributes.isEmpty)
        let layout = AVAssetVariant.VideoAttributes.LayoutAttributes()
        #expect(layout.stereoViewComponents.isEmpty && layout.projectionType == .rectangular)
        let rendition = try #require(variant.audioAttributes?.renditionSpecificAttributes(for: french))
        #expect(rendition.channelCount == 6 && !rendition.isBinaural && !rendition.isImmersive && !rendition.isDownmix)
        typealias Filter = AVAssetVariantQualifier
        let valid = [Filter.predicate(forChannelCount: 2, operatorType: .equalTo),
                     Filter.predicate(forBinauralAudio: false), Filter.predicate(forImmersiveAudio: false),
                     Filter.predicate(forDownmixAudio: false)]
        let unsupported = [Filter.predicate(forBinauralAudio: true, mediaSelectionOption: french),
                           Filter.predicate(forImmersiveAudio: true, mediaSelectionOption: french),
                           Filter.predicate(forDownmixAudio: true, mediaSelectionOption: french),
                           Filter.predicate(forAudioSampleRate: 48000, operatorType: .equalTo),
                           Filter.predicate(forAudioSampleRate: 44100, mediaSelectionOption: english, operatorType: .equalTo)]
        #expect(valid.allSatisfy { $0.evaluate(with: variant) })
        #expect(!unsupported.contains { $0.evaluate(with: variant) })
        let assistant = AVAssetPlaybackAssistant(asset: source)
        let options: [AVAssetPlaybackConfigurationOption] = await withCheckedContinuation { done in
            assistant.loadPlaybackConfigurationOptions { done.resume(returning: $0) }
        }
        #expect(options == [.stereoVideo])
    }

    @Test func localDownloadPacksOnlyTheSelectedAudioAndReportsItInTheCache() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let source = AVURLAsset(url: stream.master)
        let audio = try #require(try await source.loadMediaSelectionGroup(for: .audible))
        let selection = try #require(source.preferredMediaSelection.mutableCopy() as? AVMutableMediaSelection)
        let french = try #require(audio.options.last)
        selection.select(french, in: audio)
        let folder = stream.folder.appendingPathComponent("offline.movpkg")
        let key = AVAssetDownloadTaskMinimumRequiredMediaBitrateKey
        let options: [String: Any] = [key: NSNumber(value: 700000), AVAssetDownloadTaskMediaSelectionKey: selection]
        let task: AVAssetDownloadTask = try await withCheckedThrowingContinuation { done in
            let delegate = StreamDownloadDelegate { finished, error in
                if let error { done.resume(throwing: error) }
                else if let completed = finished as? AVAssetDownloadTask { done.resume(returning: completed) }
                else { done.resume(throwing: AVError(.unknown)) }
            }
            let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: delegate, delegateQueue: OperationQueue())
            guard let task = session.makeAssetDownloadTask(asset: source, destinationURL: folder, options: options) else {
                done.resume(throwing: AVError(.unknown))
                return
            }
            task.resume()
        }
        #expect(task.urlAsset === source && task.originalRequest?.url == stream.master)
        #expect(task.options?[key] as? NSNumber == 700000)
        let offline = AVURLAsset(url: folder)
        let cache = try #require(offline.assetCache)
        #expect(cache.isPlayableOffline && cache.mediaPresentationLanguages(for: audio) == ["fr"])
        #expect(cache.mediaSelectionOptions(in: audio) == [french] && cache.mediaPresentationSettings(for: audio).isEmpty)
        #expect(task.state == .completed && task.error == nil && !task.loadedTimeRanges.isEmpty)
        let bytes = try Data(contentsOf: folder.appendingPathComponent("media.ts"))
        #expect(bytes == LocalStream.segment("low0") + LocalStream.segment("low1"))
        let policy = AVMutableAssetDownloadStorageManagementPolicy()
        policy.priority = .important
        policy.expirationDate = Date(timeIntervalSince1970: 2_000_000_000)
        let snapshot = try #require(policy.copy(with: nil) as? AVAssetDownloadStorageManagementPolicy)
        let editing = try #require(snapshot.mutableCopy(with: nil) as? AVMutableAssetDownloadStorageManagementPolicy)
        editing.priority = .default
        #expect(snapshot.priority == .important && editing.expirationDate == snapshot.expirationDate)
    }

    @Test func cancelledAggregateAndIndividualTasksCannotRestart() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let source = AVURLAsset(url: stream.master)
        let selection = try await source.load(.preferredMediaSelection)
        let delegate = DefaultStreamDelegate()
        let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: delegate, delegateQueue: OperationQueue())
        #expect(session.delegate === delegate)
        let single = try #require(session.makeAssetDownloadTask(asset: source, assetTitle: "Film", assetArtworkData: nil))
        let group = try #require(session.aggregateAssetDownloadTask(with: source, mediaSelections: [selection], assetTitle: "Alternate",
                                                                   assetArtworkData: nil))
        #expect(group.urlAsset === source && group.taskIdentifier != single.taskIdentifier)
        single.currentRequest = nil
        #expect(single.currentRequest?.url == source.url)
        single.state = .suspended
        single.suspend()
        group.state = .suspended
        group.suspend()
        #expect(group.state == .suspended && group.progress.completedUnitCount == 0)
        let location = stream.folder.appendingPathComponent("alternate.movpkg")
        delegate.urlSession(session, aggregateAssetDownloadTask: group, willDownloadTo: location)
        let part = CMTimeRange(start: .zero, duration: CMTime(value: 4, timescale: 1))
        delegate.urlSession(session, aggregateAssetDownloadTask: group, didLoad: part, totalTimeRangesLoaded: [NSValue(timeRange: part)],
                            timeRangeExpectedToLoad: part, for: selection)
        delegate.urlSession(session, aggregateAssetDownloadTask: group, didCompleteFor: selection)
        single.cancel()
        group.cancel()
        group.resume()
        #expect(group.state == .completed && single.state == .completed)
        #expect((single.error as NSError?)?.code == NSURLErrorCancelled && (group.error as NSError?)?.code == NSURLErrorCancelled)
        #expect(!FileManager.default.fileExists(atPath: location.path))
    }
}
}

extension SharedStateTests.AVStreamDownloadJourneyTests {
    private final class EmptyTask: URLSessionDataTask, @unchecked Sendable {
        let complete: @Sendable () -> Void
        init(complete: @escaping @Sendable () -> Void) {
            self.complete = complete
            super.init()
        }
        override func resume() { complete() }
    }

    private final class EmptySession: URLSession, @unchecked Sendable {
        override func dataTask(
            with request: URLRequest,
            completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void
        ) -> URLSessionDataTask {
            EmptyTask { completionHandler(nil, nil, nil) }
        }
    }

    @Test func emptyTransportCallbackPreservesTheRequestedPlaylistURL() async throws {
        let url = try #require(URL(string: "https://example.invalid/stream.m3u8"))
        let session = EmptySession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await _HLSPlaylist.fetch(url, headers: [:], session: session)
        #expect(data.isEmpty)
        #expect(response.url == url && response.expectedContentLength == 0)
    }

    #if canImport(_CryptoExtras)
    @Test func offlinePlaylistUsesEachSegmentSequenceWhenTheIVIsOmitted() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let key = Data(0..<16)
        try key.write(to: stream.folder.appendingPathComponent("local.key"))
        let playlist = """
        #EXTM3U
        #EXT-X-TARGETDURATION:4
        #EXT-X-MEDIA-SEQUENCE:12
        #EXT-X-KEY:METHOD=AES-128,URI="local.key",KEYFORMAT="identity"
        #EXTINF:4.0,
        first.ts
        #EXTINF:4.0,
        second.ts
        #EXT-X-ENDLIST
        """
        try Data(playlist.utf8).write(to: stream.master)
        let names = ["first", "second"]
        for (index, name) in names.enumerated() {
            let bytes = Data(repeating: UInt8(0), count: 15) + Data([UInt8(12 + index)])
            let encoded = try AES._CBC.encrypt(LocalStream.segment(name), using: SymmetricKey(data: key),
                                               iv: AES._CBC.IV(ivBytes: bytes))
            try Data(encoded).write(to: stream.folder.appendingPathComponent(name + ".ts"))
        }
        let destination = stream.folder.appendingPathComponent("saved.movpkg")
        let source = AVURLAsset(url: stream.master)
        let task: AVAssetDownloadTask = try await withCheckedThrowingContinuation { done in
            let delegate = StreamDownloadDelegate { finished, error in
                if let error { done.resume(throwing: error) }
                else if let result = finished as? AVAssetDownloadTask { done.resume(returning: result) }
                else { done.resume(throwing: AVError(.unknown)) }
            }
            let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: delegate,
                                                    delegateQueue: OperationQueue())
            guard let download = session.makeAssetDownloadTask(asset: source, destinationURL: destination) else {
                done.resume(throwing: AVError(.unknown))
                return
            }
            download.resume()
        }
        let saved = try Data(contentsOf: destination.appendingPathComponent("media.ts"))
        #expect(saved == LocalStream.segment("first") + LocalStream.segment("second"))
        #expect(task.state == .completed && task.progress.completedUnitCount == 2)
        #expect(AVURLAsset(url: destination).assetCache?.isPlayableOffline == true)
    }
    #endif
}

extension SharedStateTests.AVStreamDownloadJourneyTests {
    @Test func insertingBeforeTheFirstSegmentDoesNotCreatePhantomMedia() throws {
        let composition = AVMutableComposition()
        let source = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 41))
        let destination = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 42))
        let second = CMTime(value: 1, timescale: 1)
        let visible = CMTimeRange(start: CMTime(value: 3, timescale: 1), duration: second)
        source.segments = [AVCompositionTrackSegment(timeRange: visible)]
        let movie = try AVMutableMovie(settingsFrom: nil)
        let movieTrack = try #require(movie.addMutableTrack(withMediaType: .video, copySettingsFrom: nil))
        let preroll = CMTimeRange(start: .zero, duration: second)
        try destination.insertTimeRange(preroll, of: source, at: .zero)
        try movieTrack.insertTimeRange(preroll, of: source, at: .zero, copySampleData: false)
        #expect(destination.timeRange.duration == .zero)
        #expect(movieTrack.timeRange.duration == .zero)
        try destination.insertTimeRange(visible, of: source, at: .zero)
        try movieTrack.insertTimeRange(visible, of: source, at: .zero, copySampleData: false)
        #expect(destination.timeRange.duration == second)
        #expect(movieTrack.timeRange.duration == second)
    }
}
