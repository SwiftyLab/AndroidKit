import AVFoundation
import Foundation
import Testing
import UIKit

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVAssetAccessJourneyTests {
    private func response<T: Sendable>(_ start: (@escaping @Sendable (T?, (any Error)?) -> Void) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { done in
            start { value, error in
                if let value { done.resume(returning: value) }
                else { done.resume(throwing: error ?? AVError(.unknown)) }
            }
        }
    }

    // Each concrete type has its own typed overloads for the synchronous and callback APIs.
    private func checkTracks(_ asset: AVMovie) async throws {
        let all: [AVMovieTrack] = asset.tracks
        let video: [AVMovieTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVMovieTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVMovieTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVMovieTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVMovieTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    private func checkTracks(_ asset: AVMutableMovie) async throws {
        let all: [AVMutableMovieTrack] = asset.tracks
        let video: [AVMutableMovieTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVMutableMovieTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVMutableMovieTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVMutableMovieTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVMutableMovieTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    private func checkTracks(_ asset: AVFragmentedMovie) async throws {
        let all: [AVFragmentedMovieTrack] = asset.tracks
        let video: [AVFragmentedMovieTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVFragmentedMovieTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVFragmentedMovieTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVFragmentedMovieTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVFragmentedMovieTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    private func checkTracks(_ asset: AVFragmentedAsset) async throws {
        let all: [AVFragmentedAssetTrack] = asset.tracks
        let video: [AVFragmentedAssetTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVFragmentedAssetTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVFragmentedAssetTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVFragmentedAssetTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVFragmentedAssetTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    private func checkTracks(_ asset: AVComposition) async throws {
        let all: [AVCompositionTrack] = asset.tracks
        let video: [AVCompositionTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVCompositionTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVCompositionTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVCompositionTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVCompositionTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    private func checkTracks(_ asset: AVMutableComposition) async throws {
        let all: [AVMutableCompositionTrack] = asset.tracks
        let video: [AVMutableCompositionTrack] = asset.tracks(withMediaType: .video)
        let audio: [AVMutableCompositionTrack] = asset.tracks(withMediaCharacteristic: .audible)
        #expect(all.map(\.trackID) == [1, 2] && video.first?.trackID == 1 && audio.first?.trackID == 2)
        #expect(asset.track(withTrackID: 1)?.mediaType == .video && asset.track(withTrackID: 99) == nil)
        let loaded: AVMutableCompositionTrack = try await response { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        let byType: [AVMutableCompositionTrack] = try await response { asset.loadTracks(withMediaType: .audio, completionHandler: $0) }
        let visual: [AVMutableCompositionTrack] = try await response { asset.loadTracks(withMediaCharacteristic: .visual, completionHandler: $0) }
        #expect(loaded.trackID == 1 && byType.map(\.trackID) == [2] && visual.map(\.trackID) == [1])
    }

    @Test func fileBackedTracksKeepTheirTypesWhenLoadedByIDAndCharacteristic() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = AVMovie(URL: url)
        try await checkTracks(movie)
        try await checkTracks(AVFragmentedMovie(url: url))
        try await checkTracks(AVFragmentedAsset(url: url, options: nil))
        #expect(!movie.canContainMovieFragments && !movie.containsMovieFragments)
        #expect(movie.defaultMediaDataStorage == nil)
        #expect(AVMediaDataStorage(URL: url).url() == url)
        let track = try #require(movie.track(withTrackID: 1))
        #expect(track.alternateGroupID == 0 && track.mediaDecodeTimeRange == track.mediaPresentationTimeRange)
        inspectVideo(track)
        // The source movie reads its creation date from the MP4 header. Edits carry metadata items only.
        inspectAsset(movie, creationDate: Date(timeIntervalSince1970: 1_703_980_800))
    }

    private func inspectVideo(_ track: AVAssetTrack) {
        #expect(track.isEnabled && track.isPlayable && track.isDecodable)
        #expect(track.hasMediaCharacteristic(.visual) && !track.hasMediaCharacteristic(.audible))
        #expect(track.timeRange.start == .zero && track.timeRange.duration.seconds == 2)
        #expect(track.naturalSize == CGSize(width: 640, height: 360) && track.naturalTimeScale > 0)
        #expect(track.preferredTransform == .identity && track.preferredVolume >= 0)
        #expect(track.totalSampleDataLength > 0 && track.estimatedDataRate > 0)
        #expect(track.nominalFrameRate == 30 && abs(track.minFrameDuration.seconds - 1.0 / 30) < 1e-5)
        #expect(!track.requiresFrameReordering && !track.hasAudioSampleDependencies)
        #expect(track.formatDescriptions.count == 1 && track.segment(forTrackTime: .zero)?.isEmpty == false)
        #expect(track.samplePresentationTime(forTrackTime: .zero) == .zero)
        #expect(track.metadata.isEmpty && track.commonMetadata.isEmpty && track.availableMetadataFormats.isEmpty)
        #expect(track.metadata(forFormat: .quickTimeMetadata).isEmpty)
        #expect(track.availableTrackAssociationTypes.isEmpty && track.associatedTracks(ofType: .chapterList).isEmpty)
    }

    private func inspectAsset(_ asset: AVAsset, creationDate: Date? = nil) {
        #expect(asset.duration.seconds == 2 && asset.overallDurationHint == asset.duration)
        #expect(asset.preferredRate == 1 && asset.preferredVolume == 1 && asset.preferredTransform == .identity)
        #expect(!asset.minimumTimeOffsetFromLive.isValid && asset.providesPreciseDurationAndTiming)
        #expect(asset.trackGroups.isEmpty && asset.lyrics == nil)
        #expect(asset.creationDate?.dateValue == creationDate)
        #expect(asset.availableChapterLocales.isEmpty && asset.availableMediaCharacteristicsWithMediaSelectionOptions.isEmpty)
        #expect(!asset.hasProtectedContent && !asset.canContainFragments && !asset.containsFragments)
        #expect(asset.isPlayable && asset.isReadable && asset.isComposable)
        #expect(asset.isCompatibleWithSavedPhotosAlbum && !asset.isCompatibleWithAirPlayVideo)
        #expect(asset.metadata(forFormat: .iTunesMetadata).isEmpty == asset.metadata.isEmpty)
        #expect(asset.commonMetadata.isEmpty == asset.availableMetadataFormats.isEmpty)
        #expect(asset.chapterMetadataGroups(withTitleLocale: Locale(identifier: "en"), containingItemsWithCommonKeys: nil).isEmpty)
        #expect(asset.chapterMetadataGroups(bestMatchingPreferredLanguages: ["en"]).isEmpty)
        #expect(asset.mediaSelectionGroup(forMediaCharacteristic: .legible) == nil)
        #expect(asset.preferredMediaSelection.asset === asset && asset.allMediaSelections.first?.asset === asset)
        #expect(asset.unusedTrackID() == 3)
    }

    @Test func editingAnImportedMoviePreservesItsSourceAndSettings() async throws {
        let data = MP4Builder.movie()
        let url = try MP4Builder.write(data)
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = try AVMutableMovie(URL: url, error: ())
        try await checkTracks(movie)
        inspectAsset(movie)
        let video = try #require(movie.track(withTrackID: 1))
        let audio = try #require(movie.track(withTrackID: 2))
        inspectVideo(video)
        #expect(!video.canProvideSampleCursors && !video.hasProtectedContent)
        #expect(video.mediaDecodeTimeRange == video.mediaPresentationTimeRange)
        video.addTrackAssociation(to: audio, type: .chapterList)
        #expect(video.associatedTracks(ofType: .chapterList).first === audio)
        video.removeTrackAssociation(to: audio, type: .chapterList)
        #expect(video.availableTrackAssociationTypes.isEmpty)
        let copy = try AVMutableMovie(data: data, error: ())
        let empty = try AVMutableMovie(settingsFromMovie: copy, options: nil)
        let tracks = empty.addMutableTracksCopyingSettings(from: [video, audio])
        #expect(tracks.map(\.mediaType) == [.video, .audio])
        #expect(tracks.first?.naturalSize == video.naturalSize && empty.duration == .zero)
        movie.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 2)))
        #expect(video.segments.first?.isEmpty == true && movie.duration.seconds == 2.5)
        #expect(!movie.isExportable && copy.duration.seconds == 2)
    }

    private func insert(_ range: CMTimeRange, from source: AVAsset, into composition: AVMutableComposition) throws {
        try composition.insertTimeRange(range, of: source, at: .zero)
    }

    @Test func immutableCompositionKeepsItsTrackGraphAfterFurtherEdits() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let source = AVURLAsset(url: url)
        let composition = AVMutableComposition(URLAssetInitializationOptions: ["mode": "preview"])
        let span = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
        try insert(span, from: source, into: composition)
        try await checkTracks(composition)
        let snapshot = try #require(composition.copy() as? AVComposition)
        try await checkTracks(snapshot)
        inspectAsset(snapshot)
        #expect(snapshot.naturalSize == composition.naturalSize)
        #expect(snapshot.urlAssetInitializationOptions["mode"] as? String == "preview")
        let video = try #require(snapshot.track(withTrackID: 1))
        inspectVideo(video)
        #expect(!video.canProvideSampleCursors)
        #expect(video.languageCode == "fra" && video.extendedLanguageTag != nil)
        let editable = try #require(composition.track(withTrackID: 1))
        let audio = try #require(composition.track(withTrackID: 2))
        editable.addTrackAssociation(to: audio, type: .chapterList)
        #expect(editable.associatedTracks(ofType: .chapterList).first === audio)
        editable.removeTrackAssociation(to: audio, type: .chapterList)
        #expect(editable.associatedTracks(ofType: .chapterList).isEmpty)
        let part = NSValue(timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 2)))
        try editable.insertTimeRanges([part, part], of: [video, video], at: span.end)
        #expect(editable.timeRange.duration.seconds == 3 && video.timeRange == span)
        #expect(throws: AVError.self) { try editable.insertTimeRanges([part], of: [], at: .zero) }
        composition.insertEmptyTimeRange(part.timeRangeValue)
        #expect(composition.duration.seconds == 3.5 && snapshot.duration == span.duration)
    }
}
}
