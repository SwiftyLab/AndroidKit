@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct PlaybackOptionsFrameworkEdgeTests {
        @Test func cachedValueIsReloadedWhenTheRequestedRepresentationChanges() async throws {
            let asset = AVAsset()
            let key = "local.duration"
            let count = AVAsyncProperty<AVAsset, Int>(key: key) { _ in 2 }
            let time = AVAsyncProperty<AVAsset, CMTime>(key: key) { _ in CMTime(value: 2, timescale: 1) }
            let seconds = try await asset.load(count)
            #expect(seconds == 2 && asset.status(of: count) == .loaded(2))
            #expect(asset.status(of: time) == .notYetLoaded)
            let resolved = try await asset.load(time)
            #expect(resolved.seconds == 2)
            #expect(asset.status(of: time) == .loaded(resolved))
            #expect(asset.status(of: count) == .notYetLoaded)
        }

        @Test func playbackAssistantSkipsFlatVideoAndDeduplicatesImmersiveOptions() async throws {
            let url = URL(fileURLWithPath: "/fixtures/master.m3u8")
            let text = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=200,REQ-VIDEO-LAYOUT="PROJ-RECT"
            flat.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=400,REQ-VIDEO-LAYOUT="PROJ-EQUI,CH-STEREO"
            panorama.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=800,REQ-VIDEO-LAYOUT="PROJ-EQUI"
            high.m3u8
            """
            let asset = AVURLAsset(url: url)
            let playlist = try #require(_HLSPlaylist(data: Data(text.utf8), baseURL: url))
            asset._playlist.value = .some(playlist)
            let assistant = AVAssetPlaybackAssistant(asset: asset)
            let options: [AVAssetPlaybackConfigurationOption] = await withCheckedContinuation { done in
                assistant.loadPlaybackConfigurationOptions { done.resume(returning: $0) }
            }
            #expect(options == [.nonRectilinearProjection, .stereoVideo])
            let file = AVURLAsset(url: url.deletingPathExtension().appendingPathExtension("mov"))
            let local = await AVAssetPlaybackAssistant(asset: file).playbackConfigurationOptions
            #expect(local.isEmpty && file._playlist.value == nil)
        }

        @Test func optionsWithoutLanguageOrRecognizedCharacteristicsKeepTheirDisplayNames() throws {
            let unknown = AVMediaSelectionOption(mediaType: .subtitle, characteristics: [.legible], language: "und",
                                                 extendedTag: nil, name: "Captions")
            #expect(unknown.extendedLanguageTag == nil && unknown.locale == nil)
            let fields = try #require(unknown.propertyList() as? [String: Any])
            #expect(fields["LanguageTag"] == nil)
            let fallback = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible], language: nil,
                                                  extendedTag: "zz-ZZ")
            #expect(!fallback.displayName(with: Locale(identifier: "en")).isEmpty)
            let url = URL(fileURLWithPath: "/fixtures/alternate.m3u8")
            let alternate = """
            #EXTM3U
            #EXT-X-MEDIA:TYPE=OTHER,GROUP-ID="alt",NAME="Transcript",URI="words.vtt"
            """
            let playlist = try #require(_HLSPlaylist(data: Data(alternate.utf8), baseURL: url))
            let rendition = try #require(playlist.renditions.first)
            let option = playlist.option(for: rendition)
            #expect(option.displayName == "Transcript")
            #expect(!option.hasMediaCharacteristic(.audible) && !option.hasMediaCharacteristic(.visual))
        }

        @Test func outputLengthCallbackCountsOnlyAudioWithinTheRequestedRange() async throws {
            let composition = AVMutableComposition()
            let video = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 1))
            let audio = try #require(composition.addMutableTrack(withMediaType: .audio, preferredTrackID: 2))
            let span = CMTimeRange(start: .zero, duration: CMTime(value: 5, timescale: 1))
            video.segments = [AVCompositionTrackSegment(timeRange: span)]
            audio.segments = [AVCompositionTrackSegment(timeRange: span)]
            video._info.estimatedDataRate = 2_000_000
            audio._info.estimatedDataRate = 128_000
            let format = AVAssetExportPresetAppleM4A
            let compatible = await withCheckedContinuation { done in
                AVAssetExportSession.determineCompatibility(ofExportPreset: format, with: composition, outputFileType: nil) {
                    done.resume(returning: $0)
                }
            }
            #expect(compatible)
            let session = try #require(AVAssetExportSession(asset: composition, presetName: format))
            session.timeRange = CMTimeRange(start: CMTime(value: 3, timescale: 1), duration: span.duration)
            let measured: Int64 = try await withCheckedThrowingContinuation { done in
                session.estimateOutputFileLength { bytes, error in
                    if let error { done.resume(throwing: error) }
                    else { done.resume(returning: bytes) }
                }
            }
            #expect(measured == 32_000)
            #expect(session.supportedFileTypes == [.m4a])
            #expect(session.status == .unknown)
        }

        @Test func unavailableAssetReturnsNoSynchronousEstimateOrPlayableTracks() throws {
            let url = try #require(URL(string: "preview://local/placeholder"))
            let asset = AVURLAsset(url: url)
            let session = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough))
            #expect(session.estimatedOutputFileLength == 0)
            #expect(session.supportedFileTypes.isEmpty)
            let item = AVPlayerItem(asset: asset)
            #expect(item.currentTime() == .zero)
            #expect(item.tracks.isEmpty)
        }

        @Test func periodicAndBoundaryTokensCanBeRemovedBeforePlaybackBegins() {
            let player = AVPlayer()
            let interval = CMTime(value: 1, timescale: 1)
            let periodic = player.addPeriodicTimeObserver(forInterval: interval, queue: nil) { _ in
                Issue.record("A paused player sent a progress update")
            }
            let crossing = player.addBoundaryTimeObserver(forTimes: [NSValue(time: interval)], queue: nil) {
                Issue.record("An idle player crossed a future boundary")
            }
            player.removeTimeObserver(crossing)
            player.removeTimeObserver(periodic)
            #expect(player.currentItem == nil && player.rate == 0)
        }
    }
}
