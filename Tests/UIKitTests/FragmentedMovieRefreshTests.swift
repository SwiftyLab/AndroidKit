@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite(.serialized) struct FragmentedMovieRefreshTests {
    @Test func fragmentMinderRefreshesDurationAfterAppendingMedia() throws {
        func content(_ seconds: UInt32) -> Data {
            MP4Builder.box("moov", [MP4Builder.mvhd(timescale: 600, duration: seconds * 600), MP4Builder.box("mvex", Data())])
        }
        let path = try MP4Builder.write(content(2))
        defer { try? FileManager.default.removeItem(at: path) }
        let movie = AVFragmentedMovie(url: path)
        let minder = AVFragmentedMovieMinder(movie: movie, mindingInterval: 3600)
        defer { minder.remove(movie) }
        #expect(movie.containsMovieFragments && movie.canContainMovieFragments)
        #expect(movie.duration.seconds == 2)
        try content(6).write(to: path)
        #expect(movie.duration.seconds == 2)
        minder._tick()
        #expect(movie.duration.seconds == 6)
        let missing = AVMovie(url: path.appendingPathExtension("absent"))
        #expect(!missing.canContainMovieFragments && !missing.containsMovieFragments)
    }

    @Test func extractorSeparatesTimedTextCaptionAndMetadataKinds() {
        let report = MediaDescription(durationSeconds: .nan, tracks: [
            .init(id: 1, mimeType: "text/cea-608"),
            .init(id: 2, mimeType: "application/x-subrip"),
            .init(id: 3, mimeType: "application/ttml+xml"),
            .init(id: 4, mimeType: "application/id3"),
            .init(id: 5, mimeType: "application/metadata"),
            .init(id: 6, mimeType: "audio/experimental")
        ])
        let info = _AssetInfo(report, isLocal: false)
        #expect(info.duration.isIndefinite && !info.isLocal)
        #expect(info.tracks.map(\.mediaType) == [.closedCaption, .subtitle, .subtitle, .metadata, .metadata, .audio])
        #expect(info.tracks.last?.isDecodable == true)
    }

    @Test func mutableMovieKeepsAlternateAudioAndCaptionAssociationsWhileEditing() throws {
        let movie = try AVMutableMovie(settingsFrom: nil)
        #expect(movie.duration == .zero)
        let dub = try #require(movie.addMutableTrack(withMediaType: .audio, copySettingsFrom: nil))
        let captions = try #require(movie.addMutableTrack(withMediaType: .subtitle, copySettingsFrom: nil))
        dub.isEnabled = false
        dub.languageCode = "eng"
        dub._info.alternateGroup = 1
        dub._info.codec = "mp4a"
        let label = AVMutableMetadataItem()
        label.identifier = .iTunesMetadataSongName
        label.value = "English" as NSString
        dub.metadata = [label]
        dub.addTrackAssociation(to: captions, type: .selectionFollower)
        dub.addTrackAssociation(to: captions, type: .metadataReferent)
        captions.isEnabled = false
        movie._invalidateInfo()
        #expect(dub.availableTrackAssociationTypes == [.metadataReferent, .selectionFollower])
        #expect(dub.commonMetadata.first?.stringValue == "English")
        #expect(dub.metadata(forFormat: .iTunesMetadata).first === label)
        #expect(dub.mediaPresentationTimeRange.duration == .zero)
        let groups = movie._selectionGroups()
        try #require(groups.count == 2)
        let option = try #require(groups[0].defaultOption)
        #expect(option.extendedLanguageTag == "en" && option.mediaSubTypes.count == 1)
        #expect(groups[1].defaultOption == nil)
        #expect(option.associatedMediaSelectionOption(in: groups[1]) === groups[1].options.first)
        #expect(AVMediaSelectionGroup.mediaSelectionOptions(from: groups[1].options, with: Locale(identifier: "en")).isEmpty)
        #expect(groups[0].isEqual(movie._selectionGroups().first))
    }
}
}
