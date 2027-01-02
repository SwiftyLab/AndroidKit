import Testing
import Foundation
import UIKitPlatform
import AVFoundation
@testable import UIKit

// Compositions, movies and fragmented assets: their segments, editing operations and typed tracks, over MP4 files
// written by MP4Builder (AVFoundationAssetTests.swift).

private func t(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }

private func range(_ start: Double, _ end: Double) -> CMTimeRange { CMTimeRange(start: t(start), end: t(end)) }

/// Each segment as (source start, source end, target start, target end) in seconds; nil source for an empty one.
private func spans(_ segments: [AVAssetTrackSegment]) -> [[Double?]] {
    segments.map { s in
        let m = s.timeMapping
        return s.isEmpty ? [nil, nil, m.target.start.seconds, m.target.end.seconds]
            : [m.source.start.seconds, m.source.end.seconds, m.target.start.seconds, m.target.end.seconds]
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVFoundationEditingTests {
    private func movieFile() throws -> URL { try MP4Builder.write(MP4Builder.movie(), name: "edit.mp4") }

    // MARK: Tracks read from files

    @Test func fileTracksHaveOneSegmentAndFormatDescriptions() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let segment = try #require(try await video.loadSegment(forTrackTime: t(1)))
        #expect(spans([segment]) == [[0, 2, 0, 2]])
        // Past the end, the closest segment.
        #expect(try await video.loadSegment(forTrackTime: t(5)).map { spans([$0]) } == [[0, 2, 0, 2]])
        // 30 frames a second: the frame showing at 0.51s starts at 0.5s.
        #expect(abs(try await video.loadSamplePresentationTime(forTrackTime: t(0.51)).seconds - 0.5) < 0.0001)
        let formats = video.formatDescriptions as? [CMFormatDescription]
        #expect(formats?.count == 1)
        #expect(formats?.first?.dimensions == CMVideoDimensions(width: 640, height: 360))
        #expect(formats?.first?.mediaSubType == CMFormatDescription.MediaSubType(string: "avc1"))
    }

    // MARK: Compositions

    @Test func compositionTracksInsertRemoveAndScaleSegments() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)

        let composition = AVMutableComposition()
        let track = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
        #expect(track.trackID == 1)
        #expect(composition.addMutableTrack(withMediaType: .audio, preferredTrackID: 1)?.trackID == 2)
        try track.insertTimeRange(range(0, 1), of: video, at: .zero)
        try track.insertTimeRange(range(0.5, 1.5), of: video, at: t(0.5))
        #expect(spans(track.segments) == [[0, 0.5, 0, 0.5], [0.5, 1.5, 0.5, 1.5], [0.5, 1, 1.5, 2]])
        #expect(track.timeRange == range(0, 2))
        #expect(track.naturalSize == CGSize(width: 640, height: 360))
        #expect(track.segments.allSatisfy { $0.sourceURL == url && $0.sourceTrackID == 1 })
        #expect(track.segment(forTrackTime: t(1.7))?.timeMapping.source.start == t(0.5))
        #expect(track.isSelfContained == false)
        #expect((track.formatDescriptions as? [CMFormatDescription])?.count == 1)

        // Removing joins what's around the range; scaling stretches what's in it.
        track.removeTimeRange(range(0.25, 0.75))
        #expect(spans(track.segments) == [[0, 0.25, 0, 0.25], [0.75, 1.5, 0.25, 1], [0.5, 1, 1, 1.5]])
        track.scaleTimeRange(range(0, 0.25), toDuration: t(0.5))
        #expect(spans(track.segments) == [[0, 0.25, 0, 0.5], [0.75, 1.5, 0.5, 1.25], [0.5, 1, 1.25, 1.75]])
        track.insertEmptyTimeRange(range(0, 0.25))
        #expect(spans(track.segments).first == [nil, nil, 0, 0.25])
        #expect(track.timeRange.end == t(2))

        // Inserting past the end leaves a gap.
        try track.insertTimeRange(range(0, 0.5), of: video, at: t(3))
        #expect(spans(track.segments).suffix(2) == [[nil, nil, 2, 3], [0, 0.5, 3, 3.5]])
        #expect(composition.duration == t(3.5))
        #expect(try await composition.load(.duration) == t(3.5))

        // The typed accessors hand back the composition's own track type.
        let tracks: [AVMutableCompositionTrack] = composition.tracks
        #expect(tracks.count == 2)
        let videos: [AVMutableCompositionTrack] = composition.tracks(withMediaType: .video)
        #expect(videos.first === track)
        let loaded: [AVMutableCompositionTrack] = try await composition.loadTracks(withMediaType: .video)
        #expect(loaded.first === track)
        let byID: AVMutableCompositionTrack? = composition.track(withTrackID: 1)
        #expect(byID === track)
        #expect(try await composition.loadTrack(withTrackID: 2)?.mediaType == .audio)
        let asAsset: AVAsset = composition
        #expect(asAsset.tracks.count == 2)
        #expect(try await asAsset.load(.tracks).count == 2)

        // A track of another media type doesn't go in.
        let audio = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        #expect(throws: AVError.self) { try track.insertTimeRange(range(0, 1), of: audio, at: .zero) }
    }

    @Test func compositionInsertsWholeAssetsIntoTracksOfTheirMediaTypes() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        try await composition.insertTimeRange(range(0, 2), of: asset, at: .zero)
        try await composition.insertTimeRange(range(0, 1), of: asset, at: t(2))
        #expect(composition.tracks.map(\.mediaType) == [.video, .audio])
        #expect(composition.duration == t(3))
        #expect(composition.tracks(withMediaCharacteristic: .audible).count == 1)
        // A track the insertion doesn't fill moves with the others.
        let extra = try #require(composition.addMutableTrack(withMediaType: .text, preferredTrackID: 9))
        try await composition.insertTimeRange(range(0, 1), of: asset, at: .zero)
        #expect(composition.duration == t(4))
        #expect(extra.segments.isEmpty)
        composition.removeTimeRange(range(0, 1))
        #expect(composition.duration == t(3))
        composition.scaleTimeRange(range(0, 3), toDuration: t(6))
        #expect(composition.duration == t(6))
        composition.removeTrack(extra)
        #expect(composition.track(withTrackID: 9) == nil)
        #expect(composition.mutableTrack(compatibleWith: try #require(asset.tracks.first))?.mediaType == .video)
    }

    @Test func segmentsAreValidatedAndCanBeSet() throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let composition = AVMutableComposition()
        let track = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 1))
        let first = AVCompositionTrackSegment(url: url, trackID: 1, sourceTimeRange: range(0, 1), targetTimeRange: range(0, 1))
        let gap = AVCompositionTrackSegment(url: url, trackID: 1, sourceTimeRange: range(0, 1), targetTimeRange: range(2, 3))
        let empty = AVCompositionTrackSegment(timeRange: range(1, 2))
        #expect(empty.isEmpty && empty.sourceURL == nil)
        #expect(throws: AVError.self) { try track.validateSegments([first, gap]) }
        try track.validateSegments([first, empty, gap])
        track.segments = [first, empty, gap]
        #expect(spans(track.segments) == [[0, 1, 0, 1], [nil, nil, 1, 2], [0, 1, 2, 3]])
        #expect(composition.duration == t(3))
        track.segments = [first, gap]
        #expect(track.segments.count == 3)
    }

    @Test func compositionsNestCopyAndExportTrims() async throws {
        try await withFakeAssets { assets in
            let url = try movieFile()
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("trim-\(UUID().uuidString).mp4")
            defer {
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.removeItem(at: destination)
            }
            let asset = AVURLAsset(url: url)
            let inner = AVMutableComposition()
            try await inner.insertTimeRange(range(0.5, 1.5), of: asset, at: .zero)

            // Inserting a composition's track copies its segments, which still name the file.
            let outer = AVMutableComposition()
            let track = try #require(outer.addMutableTrack(withMediaType: .video, preferredTrackID: 0))
            try track.insertTimeRange(range(0.25, 0.75), of: try #require(inner.tracks.first), at: .zero)
            #expect(spans(track.segments) == [[0.75, 1.25, 0, 0.5]])
            #expect(track.segments.first?.sourceURL == url)

            let snapshot = try #require(inner.copy() as? AVComposition)
            #expect(!(snapshot is AVMutableComposition))
            let editable = try #require(inner.mutableCopy() as? AVMutableComposition)
            editable.removeTimeRange(range(0, 0.5))
            #expect(inner.duration == t(1) && snapshot.duration == t(1) && editable.duration == t(0.5))
            let snapshotTracks: [AVCompositionTrack] = snapshot.tracks
            #expect(snapshotTracks.count == 2)

            // A trim exports by copying that stretch of the file; a join doesn't export.
            #expect(inner.isExportable)
            let session = try #require(AVAssetExportSession(asset: inner, presetName: AVAssetExportPresetPassthrough))
            try await session.export(to: destination, as: .mp4)
            let copy = try #require(assets.remuxes.value.last)
            #expect(copy.source == url.absoluteString && copy.start == 0.5 && copy.end == 1.5 && copy.audio && copy.video)
            try await inner.insertTimeRange(range(0, 1), of: asset, at: t(1))
            #expect(!inner.isExportable)
            let failing = try #require(AVAssetExportSession(asset: inner, presetName: AVAssetExportPresetPassthrough))
            await #expect(throws: AVError.self) { try await failing.export(to: destination, as: .mp4) }
        }
    }

    // MARK: Movies

    @Test func moviesReadTheirTracksAsMovieTracks() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = AVMovie(url: url)
        let tracks: [AVMovieTrack] = try await movie.loadTracks(withMediaType: .video)
        #expect(tracks.count == 1)
        #expect(tracks.first?.mediaDataStorage?.url() == url)
        #expect(tracks.first?.mediaPresentationTimeRange == CMTimeRange(start: .zero, duration: CMTime(value: 1200, timescale: 600)))
        #expect(movie.url == url && movie.data == nil)
        #expect(movie.is(compatibleWithFileType: .mov) && !movie.is(compatibleWithFileType: .wav))
        let typed: AVMovieTrack? = try await movie.loadTrack(withTrackID: 2)
        #expect(typed?.mediaType == .audio)

        let fromData = AVMovie(data: try Data(contentsOf: url))
        #expect(fromData.url == nil && fromData.data != nil)
        #expect(try await fromData.load(.duration) == CMTime(value: 1200, timescale: 600))
    }

    @Test func mutableMoviesEditTheirTracksAndSettings() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = try AVMutableMovie(url: url, options: nil, error: ())
        let tracks: [AVMutableMovieTrack] = movie.tracks
        #expect(tracks.map(\.trackID) == [1, 2])
        #expect(!movie.isModified)
        let video = try #require(movie.track(withTrackID: 1))
        #expect(spans(video.segments) == [[0, 2, 0, 2]])
        #expect(video.isSelfContained)

        movie.preferredRate = 2
        movie.preferredVolume = 0.5
        movie.timescale = 1000
        #expect(movie.preferredRate == 2 && movie.preferredVolume == 0.5 && movie.timescale == 1000)
        #expect(try await movie.load(.preferredRate) == 2)
        #expect(movie.isModified)
        movie.isModified = false

        movie.removeTimeRange(range(0, 0.5))
        #expect(movie.duration == t(1.5))
        #expect(movie.isModified)
        let other = AVURLAsset(url: url)
        try movie.insertTimeRange(range(0, 1), of: other, at: movie.duration, copySampleData: false)
        #expect(movie.duration == t(2.5))
        #expect(spans(video.segments) == [[0.5, 2, 0, 1.5], [0, 1, 1.5, 2.5]])
        movie.scale(range(0, 2.5), toDuration: t(5))
        #expect(movie.duration == t(5))

        // A track's own media can be placed again; a new track has none.
        #expect(video.insertMediaTimeRange(range(0, 0.5), into: range(0, 0.5)))
        #expect(movie.duration == t(5.5))
        let added = try #require(movie.addMutableTrack(withMediaType: .video, copySettingsFrom: video))
        #expect(added.naturalSize == CGSize(width: 640, height: 360))
        #expect(!added.insertMediaTimeRange(range(0, 0.5), into: range(0, 0.5)))
        added.layer = 2
        added.languageCode = "deu"
        #expect(added.layer == 2 && added.languageCode == "deu" && added.isModified)
        movie.removeTrack(added)
        #expect(movie.tracks.count == 2)
        #expect(movie.mutableTrack(compatibleWith: video) === video)

        let empty = try AVMutableMovie(settingsFrom: movie, options: nil)
        #expect(empty.tracks.isEmpty && empty.timescale == 1000 && empty.preferredRate == 2)
        let copy = try #require(AVMovie(url: url).mutableCopy() as? AVMutableMovie)
        #expect(copy.tracks.count == 2 && copy.duration == t(2))
    }

    // MARK: Fragmented assets

    @Test func fragmentMindersAssociateAndRereadTheirAssets() async throws {
        let url = try movieFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = AVFragmentedMovie(url: url)
        let tracks: [AVFragmentedMovieTrack] = try await movie.loadTracks(withMediaType: .audio)
        #expect(tracks.count == 1)
        #expect(!movie.isAssociatedWithFragmentMinder)
        let minder = AVFragmentedMovieMinder(movie: movie, mindingInterval: 60)
        #expect(movie.isAssociatedWithFragmentMinder)
        #expect(minder.movies.first === movie)
        minder.mindingInterval = 30
        #expect(minder.mindingInterval == 30)
        minder.remove(movie)
        #expect(!movie.isAssociatedWithFragmentMinder && minder.movies.isEmpty)

        let asset = AVFragmentedAsset(url: url, options: nil)
        let assetTracks: [AVFragmentedAssetTrack] = try await asset.loadTracks(withMediaType: .video)
        #expect(assetTracks.count == 1)
        let assetMinder = AVFragmentedAssetMinder(asset: asset, mindingInterval: 60)
        #expect(asset.isAssociatedWithFragmentMinder && assetMinder.assets.count == 1)
        assetMinder.removeFragmentedAsset(asset)
        #expect(!asset.isAssociatedWithFragmentMinder)
    }

    // MARK: Small redeclarations

    @Test func mutableMetadataValuesAndBackgroundPolicyReadDirectly() {
        let item = AVMutableMetadataItem()
        item.value = "42" as NSString
        #expect(item.stringValue == "42")
        #expect(item.numberValue?.intValue == 42)
        #expect(item.dataValue == Data("42".utf8))
        let group = AVTimedMetadataGroup(items: [item], timeRange: range(0, 1))
        #expect(group.items.count == 1)
        let policy: AVPlayer.AudiovisualBackgroundPlaybackPolicy = AVPlayerAudiovisualBackgroundPlaybackPolicy.pauses
        #expect(policy.rawValue == 2)
    }

    private func withFakeAssets<T>(_ body: (FakeAssets) async throws -> T) async rethrows -> T {
        let assets = FakeAssets()
        MediaAssetServicesOverride.assets = assets
        defer { MediaAssetServicesOverride.assets = nil }
        return try await body(assets)
    }
}
}
