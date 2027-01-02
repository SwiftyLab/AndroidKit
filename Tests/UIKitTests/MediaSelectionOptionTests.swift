@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
@MainActor @Suite(.serialized) struct MediaSelectionOptionTests {
    @Test func unavailableFileKeepsPlaybackHintsSeparateFromDiscoveredTracks() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        let asset = AVURLAsset(url: file)
        #expect(asset.duration.isIndefinite && asset.overallDurationHint.isIndefinite)
        #expect(asset.isPlayable && !asset.isExportable && !asset.isReadable && !asset.isComposable)
        #expect(!asset.canContainFragments && !asset.containsFragments)
        #expect(asset.preferredRate == 1 && asset.preferredVolume == 1)
        #expect(asset.preferredTransform == .identity && !asset.providesPreciseDurationAndTiming)
        #expect(asset.metadata.isEmpty && asset.commonMetadata.isEmpty && asset.availableMetadataFormats.isEmpty)
        #expect(asset.metadata(forFormat: .quickTimeMetadata).isEmpty)
        #expect(asset._naturalSizeValue == .zero)
        let duration = CMTime(value: 11, timescale: 2)
        asset._learned(duration: duration, naturalSize: CGSize(width: 640, height: 480))
        #expect(asset.duration == duration && asset.overallDurationHint == duration)
        #expect(asset._naturalSizeValue == CGSize(width: 640, height: 480))
        let empty: AVAsset = AVMutableComposition()
        #expect(empty.unusedTrackID() == 1)
        #expect(try await empty.findUnusedTrackID() == 1)
    }

    @Test func segmentedMediaCarriesInitializationRangeAndResetsPerSegmentSettings() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("video.m3u8")
        let text = """
        #EXTM3U
        #EXT-X-TARGETDURATION:unknown
        #EXT-X-MEDIA-SEQUENCE:unknown
        #EXT-X-MAP:URI="header",BYTERANGE="8@5"
        #EXT-X-KEY:METHOD=AES-128,URI="key",IV=0x00000000000000000000000000000001
        #EXTINF:3,
        #EXT-X-BYTERANGE:5@8
        body.ts
        #EXT-X-KEY:METHOD=NONE
        #EXTINF:2,
        #EXT-X-BYTERANGE:6
        body.ts
        #EXT-X-KEY:URI="discard"
        #EXTINF:,
        body.ts
        #EXT-X-ENDLIST
        """
        #expect(_HLSPlaylist().duration == 0)
        #expect(_HLSPlaylist.isPlaylist(Data("\u{FEFF}#EXTM3U".utf8)))
        let media = try #require(_HLSPlaylist(data: Data(text.utf8), baseURL: file))
        #expect(media.hasEndList && media.duration == 5 && media.targetDuration == 0)
        try #require(media.segments.map(\.sequence) == [0, 1, 2])
        let first = media.segments[0]
        #expect(first.byteRange?.offset == 8 && first.byteRange?.length == 5)
        #expect(first.key?.uri?.lastPathComponent == "key")
        #expect(first.key?.iv == Data(repeating: 0, count: 15) + Data([1]))
        let second = media.segments[1]
        #expect(second.byteRange?.offset == 13 && second.byteRange?.length == 6)
        #expect(second.map?.lastPathComponent == "header")
        #expect(second.mapByteRange?.offset == 5 && second.mapByteRange?.length == 8)
        #expect(second.key == nil && media.segments[2].key == nil)
        #expect(media.segments[2].byteRange == nil)
    }

    @Test func playlistsRankAudioByTraitsAndKeepForcedCaptionsWithTheDub() throws {
        let text = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="commentary",NAME="Main",LANGUAGE="en"
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="commentary",NAME="Narrator",LANGUAGE="en",CHARACTERISTICS="story.alt,story.clear",CHANNELS="2"
        #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="text",NAME="Signs",LANGUAGE="en",FORCED=YES
        #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="text",NAME="Full",LANGUAGE="en"
        #EXT-X-STREAM-INF:AUDIO="commentary",SUBTITLES="text",BANDWIDTH=bad,CODECS="avc1.42001f"
        video.m3u8
        #EXT-X-STREAM-INF:RESOLUTION=240x160
        muted.m3u8
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="v"
        """
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("catalog.m3u8")
        let playlist = try #require(_HLSPlaylist(data: Data(text.utf8), baseURL: file))
        let groups = playlist.selectionGroups()
        try #require(groups.count == 3 && playlist.variants.count == 2)
        let audio = groups[0], textGroup = groups[1]
        let traits = [AVMediaCharacteristic(rawValue: "story.alt")]
        let narration = try #require(audio._bestOption(languages: ["en-GB"], characteristics: traits))
        #expect(narration.displayName == "Narrator")
        #expect(audio._bestOption(languages: ["de"], characteristics: traits)?.displayName == "Main")
        let forced = try #require(textGroup._bestOption(languages: ["en"], characteristics: []))
        #expect(forced.displayName == "Signs")
        #expect(narration.associatedMediaSelectionOption(in: textGroup) === forced)
        #expect(textGroup._bestOption(languages: ["en"], characteristics: traits)?.displayName == "Full")
        #expect(audio.mediaSelectionOption(withPropertyList: narration.propertyList()) === narration)
        #expect(audio.mediaSelectionOption(withPropertyList: "invalid") == nil)
        #expect(groups[2].options.first?.displayName.isEmpty == false)
        let variant = AVAssetVariant(playlist.variants[0], playlist: playlist)
        #expect(variant.peakBitRate == nil && variant.videoAttributes?.presentationSize == .zero)
        let attributes = try #require(variant.audioAttributes)
        let alternate = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible], language: "eng",
                                                extendedTag: nil, name: "Narrator")
        let info = try #require(attributes.renditionSpecificAttributes(for: alternate))
        #expect(info.channelCount == 2 && !info.isBinaural && !info.isImmersive && !info.isDownmix)
        let silent = AVAssetVariant(playlist.variants[1], playlist: playlist)
        #expect(silent.audioAttributes == nil)
        for predicate in [AVAssetVariantQualifier.predicate(forBinauralAudio: false),
                          AVAssetVariantQualifier.predicate(forImmersiveAudio: false),
                          AVAssetVariantQualifier.predicate(forDownmixAudio: false)] {
            #expect(predicate.evaluate(with: variant))
            #expect(predicate.evaluate(with: silent))
            #expect(!predicate.evaluate(with: "invalid"))
        }
    }

    @Test func fileOptionsAssociateByTrackIDAndExposeOnlyRequestedMetadata() throws {
        let title = AVMutableMetadataItem()
        title.identifier = .iTunesMetadataSongName
        title.value = "Spoken commentary" as NSString
        let dub = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible], language: "ENG",
                                         extendedTag: nil, metadata: [title], trackID: 2, associatedTrackIDs: [7])
        let caption = AVMediaSelectionOption(mediaType: .subtitle, characteristics: [.legible], language: "und",
                                             extendedTag: nil, trackID: 7)
        let unspecified = AVMediaSelectionOption(mediaType: .subtitle, characteristics: [.legible], language: "xyz",
                                                 extendedTag: nil)
        let audio = AVMediaSelectionGroup(options: [dub], defaultOption: nil, allowsEmptySelection: false, key: "audio")
        let captions = AVMediaSelectionGroup(options: [unspecified, caption], defaultOption: nil, allowsEmptySelection: true, key: "text")
        #expect(audio._bestOption(languages: ["de"], characteristics: []) === dub)
        #expect(dub.extendedLanguageTag == "en" && caption.extendedLanguageTag == nil)
        #expect(unspecified.extendedLanguageTag == "xyz" && !caption.displayName.isEmpty)
        #expect(dub.associatedMediaSelectionOption(in: captions) === caption)
        #expect(caption.associatedMediaSelectionOption(in: audio) === dub)
        #expect(captions.mediaSelectionOption(withPropertyList: caption.propertyList()) === caption)
        #expect(dub.commonMetadata.first?.stringValue == "Spoken commentary")
        let format = try #require(dub.availableMetadataFormats.first)
        #expect(dub.metadata(forFormat: format).first === title)
        #expect(dub.metadata(forFormat: "unsupported").isEmpty)
    }
}
}
