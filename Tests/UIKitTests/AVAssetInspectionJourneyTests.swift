@testable import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Testing
import UniformTypeIdentifiers

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVAssetInspectionJourneyTests {
    private func read<T: Sendable>(_ start: (@escaping @Sendable (T?, (any Error)?) -> Void) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { result in
            start { value, error in
                if let value { result.resume(returning: value) }
                else { result.resume(throwing: error ?? AVError(.unknown)) }
            }
        }
    }

    @Test func localVideoLoadingAgreesAcrossMetadataAndTrackSelectionAPIs() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let restrictions: AVAssetReferenceRestrictions = [
            .forbidRemoteReferenceToLocal, .forbidLocalReferenceToRemote, .forbidCrossSiteReference, .forbidLocalReferenceToLocal
        ]
        #expect(AVAssetReferenceRestrictions.forbidAll.isSuperset(of: restrictions))
        #expect(AVURLAsset(url: url).referenceRestrictions == .defaultPolicy)
        let source = AVURLAsset(URL: url, options: [AVURLAssetReferenceRestrictionsKey: NSNumber(value: restrictions.rawValue)])
        #expect(source.referenceRestrictions == restrictions && source.url == url)
        #expect(!source.mayRequireContentKeysForMediaDataProcessing)
        #expect(AVURLAsset.audiovisualTypes().contains(.mp4))
        #expect(AVURLAsset.audiovisualContentTypes.contains { $0.identifier == "public.mpeg-4" })
        #expect(AVURLAsset.audiovisualMIMETypes().contains("video/mp4"))
        #expect(AVURLAsset.isPlayableExtendedMIMEType("Video/MP4; codecs=avc1") && !AVURLAsset.isPlayableExtendedMIMEType("text/plain"))
        try await AVURLAsset.setUpConnection(for: url)
        let connected: Bool = await withCheckedContinuation { done in
            AVURLAsset.setUpConnection(for: url) { done.resume(returning: $0 == nil) }
        }
        #expect(connected)
        let asset: AVAsset = source
        let property = AVPartialAsyncProperty<AVAsset>.duration
        #expect(asset.status(of: property) == .notYetLoaded)
        #expect(asset.statusOfValue(forKey: "duration", error: nil) == .unknown)
        await asset.loadValues(forKeys: ["duration", "tracks"])
        #expect(asset.statusOfValue(forKey: "duration", error: nil) == .loaded)
        let (duration, hint, precise) = try await asset.load(.duration, .overallDurationHint, .providesPreciseDurationAndTiming)
        #expect(precise && duration == hint && duration.seconds == 2)
        #expect(asset.status(of: property) == .loaded(duration))
        let (offset, volume, transform) = try await asset.load(.minimumTimeOffsetFromLive, .preferredVolume, .preferredTransform)
        #expect(!offset.isValid && volume >= 0 && transform == .identity)
        let (readable, composable, compatible) = try await asset.load(.isReadable, .isComposable, .isCompatibleWithSavedPhotosAlbum)
        #expect(readable && composable && compatible && asset.isExportable)
        let (protected, fragmentable, fragmented) = try await asset.load(.hasProtectedContent, .canContainFragments, .containsFragments)
        #expect(!protected && !fragmentable && !fragmented)
        let (created, lyrics, locales, groups) = try await asset.load(.creationDate, .lyrics, .availableChapterLocales, .trackGroups)
        #expect(created?.dateValue != nil && lyrics == nil && locales.isEmpty && groups.isEmpty)
        let chapters = try await asset.loadChapterMetadataGroups(withTitleLocale: Locale(identifier: "fr"), containingItemsWithCommonKeys: [.commonKeyTitle])
        let selected: [AVTimedMetadataGroup] = try await read {
            asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["fr", "en"], completionHandler: $0)
        }
        #expect(chapters.isEmpty && selected.isEmpty)
        let items: [AVMetadataItem] = try await read { asset.loadMetadata(for: .iTunesMetadata, completionHandler: $0) }
        #expect(Set(items.compactMap(\.identifier)) == [.iTunesMetadataSongName, .iTunesMetadataArtist])
        let video: [AVAssetTrack] = try await read { asset.loadTracks(withMediaType: .video, completionHandler: $0) }
        let audio: [AVAssetTrack] = try await read { asset.loadTracks(withMediaCharacteristic: .audible, completionHandler: $0) }
        let first: AVAssetTrack = try await read { asset.loadTrack(withTrackID: 1, completionHandler: $0) }
        #expect(video.first?.trackID == first.trackID && audio.first?.trackID == 2)
        #expect(asset.tracks(withMediaCharacteristic: .visual).map(\.trackID) == [1])
        let unused: CMPersistentTrackID = await withCheckedContinuation { done in
            asset.findUnusedTrackID { value, _ in done.resume(returning: value) }
        }
        #expect(unused > 0 && unused != 1 && unused != 2)
        let group = AVAssetTrackGroup(trackIDs: video.map { NSNumber(value: $0.trackID) })
        let duplicate = try #require(group.copy(with: nil) as? AVAssetTrackGroup)
        #expect(duplicate.trackIDs.map(\.int32Value) == [1])
        let copy = try #require(asset.copy(with: nil) as? AVAsset)
        asset.cancelLoading()
        #expect(copy.duration == duration && asset.status(of: property) == .loaded(duration))
        try await checkVideo(first)
    }

    private func checkVideo(_ track: AVAssetTrack) async throws {
        let copy = try #require(track.copy(with: nil) as? AVAssetTrack)
        await copy.loadValues(forKeys: ["languageCode", "segments"])
        #expect(copy.statusOfValue(forKey: "segments", error: nil) == .loaded && copy.trackID == 1)
        let (playable, decodable, selfContained) = try await copy.load(.isPlayable, .isDecodable, .isSelfContained)
        #expect(playable && decodable && selfContained && copy.isSelfContained)
        let (tag, dependencies, reorders) = try await copy.load(.extendedLanguageTag, .hasAudioSampleDependencies, .requiresFrameReordering)
        #expect(tag == copy.extendedLanguageTag && copy.languageCode == "fra" && !dependencies && !reorders)
        let (common, metadata, formats) = try await copy.load(.commonMetadata, .metadata, .availableMetadataFormats)
        let local: [AVMetadataItem] = try await read { copy.loadMetadata(for: .iTunesMetadata, completionHandler: $0) }
        #expect(common.isEmpty && metadata.isEmpty && formats.isEmpty && local.isEmpty)
        let (associations, cursors) = try await copy.load(.availableTrackAssociationTypes, .canProvideSampleCursors)
        let chapter: [AVAssetTrack] = try await read { copy.loadAssociatedTracks(ofType: .chapterList, completionHandler: $0) }
        #expect(associations.isEmpty && !cursors && chapter.isEmpty)
        let segment: AVAssetTrackSegment = try await read { copy.loadSegment(forTrackTime: .zero, completionHandler: $0) }
        #expect(!segment.isEmpty && copy.segments.first?.timeMapping.target == segment.timeMapping.target)
        let stamp: CMTime = await withCheckedContinuation { done in
            copy.loadSamplePresentationTime(forTrackTime: .zero) { value, _ in done.resume(returning: value) }
        }
        #expect(stamp == .zero)
    }

    @Test func movieEditsTrackStorageApertureAndMediaChunkPreferences() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let movie = try AVMutableMovie(url: url, options: nil, error: ())
        let videoTracks: [AVMutableMovieTrack] = try await movie.loadTracks(withMediaType: .video)
        let audioTracks: [AVMutableMovieTrack] = try await movie.loadTracks(withMediaCharacteristic: .audible)
        let track: AVMutableMovieTrack? = try await movie.loadTrack(withTrackID: 1)
        let video = try #require(track)
        let audio = try #require(audioTracks.first)
        #expect(videoTracks.first?.trackID == video.trackID && audio.trackID == 2)
        let period = CMTime(value: 1, timescale: 2)
        let file = AVMediaDataStorage(url: url)
        movie.defaultMediaDataStorage = file
        movie.interleavingPeriod = period
        let translation = CGAffineTransform(translationX: 20, y: 40)
        movie.preferredTransform = translation
        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = "Riverside" as NSString
        movie.metadata = [title]
        #expect(movie.defaultMediaDataStorage === file && movie.interleavingPeriod == period)
        #expect(movie.preferredTransform == translation && movie.metadata.first?.stringValue == "Riverside")
        video.isModified = false
        video.alternateGroupID = 3
        video.mediaDataStorage = file
        video.extendedLanguageTag = "fr-CA"
        video.naturalSize = CGSize(width: 720, height: 480)
        video.cleanApertureDimensions = CGSize(width: 704, height: 480)
        video.productionApertureDimensions = video.naturalSize
        video.encodedPixelsDimensions = video.naturalSize
        video.metadata = [title]
        video.preferredTransform = translation
        audio.preferredVolume = 0.25
        audio.isEnabled = false
        #expect(video.isModified && video.alternateGroupID == 3 && video.mediaDataStorage === file)
        #expect(video.extendedLanguageTag == "fr-CA" && video.preferredTransform == translation)
        #expect(video.cleanApertureDimensions.width == 704 && video.productionApertureDimensions == video.encodedPixelsDimensions)
        #expect(video.metadata.first?.stringValue == title.stringValue && audio.preferredVolume == 0.25 && !audio.isEnabled)
        video.timescale = 1200
        video.timescale = 0
        video.preferredMediaChunkSize = 8192
        video.preferredMediaChunkAlignment = 4096
        video.preferredMediaChunkDuration = period
        video.sampleReferenceBaseURL = url.deletingLastPathComponent()
        #expect(video.timescale == 1200 && video.preferredMediaChunkDuration == movie.interleavingPeriod)
        #expect(video.preferredMediaChunkSize == 2 * video.preferredMediaChunkAlignment)
        #expect(video.sampleReferenceBaseURL == url.deletingLastPathComponent())
        let mix = AVMutableAudioMix(inputParameters: [AVMutableAudioMixInputParameters(track: audio)])
        let next = try #require(mix.mutableCopy(with: nil) as? AVMutableAudioMix)
        #expect(next !== mix && next.inputParameters.first?.trackID == audio.trackID)
    }
}
}
