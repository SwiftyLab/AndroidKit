@testable import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
@MainActor @Suite(.serialized) struct VideoCompositionEditingTests {
    private func time(_ second: Int64) -> CMTime { CMTime(value: second, timescale: 1) }

    private func interval(_ start: Int64, _ seconds: Int64) -> CMTimeRange {
        CMTimeRange(start: time(start), duration: time(seconds))
    }

    @Test func fragmentedMovieWithExtendedHeaderFindsTrackMetadataAndAssociations() async throws {
        let body = MP4Builder.trak(id: 1, handler: "vide", codec: "avc1", timescale: 600,
                                   samples: 90, delta: 20, sampleSize: 100, width: 40, height: 32)
        let audio = MP4Builder.trak(id: 2, handler: "soun", codec: "mp4a", timescale: 48000,
                                    samples: 20, delta: 1024, sampleSize: 12)
        let reference = MP4Builder.be(UInt32(2))
        let relations = MP4Builder.box("tref", [MP4Builder.box("cdsc", reference), MP4Builder.box("folw", reference)])
        let title = MP4Builder.ilst([("©nam", "Viewfinder")])
        let lang = MP4Builder.box("mdia", [MP4Builder.box("elng", Data(count: 4) + Data("en-CA".utf8))])
        let video = MP4Builder.box("trak", [Data(body.dropFirst(8)), relations, title, lang])
        let iso = Data(count: 4) + MP4Builder.be(MP4Builder.language("eng"))
        let notes = MP4Builder.box("udta", [MP4Builder.box("titl", iso + Data("Preview\0suffix".utf8)),
                                           MP4Builder.box("auth", iso)])
        var header = Data([1, 0, 0, 0])
        header += MP4Builder.be(UInt64(2_082_844_801))
        header += MP4Builder.be(UInt64(0))
        header += MP4Builder.be(UInt32(600))
        header += MP4Builder.be(UInt64.max)
        header += MP4Builder.fixed(1)
        header += MP4Builder.be(UInt16(256))
        header += Data(count: 10)
        header += MP4Builder.matrix()
        let payload = MP4Builder.box("mvhd", header) + MP4Builder.box("mvex", Data()) + video + audio + notes
        let longHeader = MP4Builder.be(UInt32(1)) + Data("moov".utf8) + MP4Builder.be(UInt64(16 + payload.count))
        let movie = longHeader + payload
        let inMemory = try #require(_MP4Reader.read(data: movie))
        #expect(inMemory.canContainFragments && inMemory.duration == time(3))
        #expect(inMemory.creationDate?.timeIntervalSince1970 == 1)
        #expect(inMemory.metadata.first?.stringValue == "Preview")
        #expect(_MP4Reader.read(data: Data(movie.dropLast())) == nil)
        let path = try MP4Builder.write(movie)
        defer { try? FileManager.default.removeItem(at: path) }
        let asset = AVURLAsset(url: path)
        let visual = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(visual.extendedLanguageTag == "en-CA")
        #expect(visual.availableTrackAssociationTypes == [.metadataReferent, .selectionFollower])
        #expect(visual.commonMetadata.first?.stringValue == "Viewfinder")
        #expect(visual.metadata(forFormat: .iTunesMetadata).first?.stringValue == "Viewfinder")
        let loaded = try await visual.loadMetadata(for: .iTunesMetadata)
        #expect(loaded.first?.identifier == .iTunesMetadataSongName)
        let associated = try await visual.loadAssociatedTracks(ofType: .selectionFollower)
        let sound = try #require(associated.first)
        #expect(sound.trackID == 2 && sound.mediaType == .audio)
        #expect(sound.formatDescriptions.count == 1 && visual.formatDescriptions.count == 1)
        let toEOF = Data(count: 4) + Data("moov".utf8) + payload
        try toEOF.write(to: path)
        #expect(_MP4Reader.read(url: path)?.duration == time(3))
    }

    @Test func opacityAndCropRampsDeterminePassThroughAndTheLastRenderedFrame() throws {
        let layer = AVMutableVideoCompositionLayerInstruction()
        layer.trackID = 7
        layer.setTransform(.identity, at: .zero)
        layer.setOpacity(1, at: .zero)
        let clip = AVMutableVideoCompositionInstruction()
        clip.timeRange = interval(0, 4)
        clip.layerInstructions = [layer]
        #expect(clip.containsTweening && clip.passthroughTrackID == 7)
        let range = interval(1, 2)
        layer.setTransformRamp(fromStart: .identity, toEnd: CGAffineTransform(translationX: 8, y: 4), timeRange: range)
        layer.setOpacityRamp(fromStartOpacity: 1, toEndOpacity: 0, timeRange: range)
        layer.setCropRectangleRamp(fromStartCropRectangle: CGRect(x: 0, y: 0, width: 12, height: 8),
            toEndCropRectangle: CGRect(x: 4, y: 2, width: 8, height: 4), timeRange: range)
        #expect(clip.passthroughTrackID == 0)
        #expect(layer._transform(at: time(2)) == CGAffineTransform(translationX: 4, y: 2))
        #expect(layer._opacity(at: time(2)) == 0.5 && layer._opacity(at: time(4)) == 0)
        #expect(layer._crop(at: time(2)) == CGRect(x: 2, y: 1, width: 10, height: 6))
        #expect(layer._crop(at: .zero) == CGRect(x: 0, y: 0, width: 12, height: 8))
        let movie = AVMutableVideoComposition()
        movie.frameDuration = CMTime(value: 1, timescale: 24)
        movie.renderSize = CGSize(width: 16, height: 16)
        movie.instructions = [clip]
        #expect(movie._instruction(at: time(4))?.timeRange == clip.timeRange)
        #expect(movie._instruction(at: time(5)) == nil)
        let frame = try #require(movie._render(at: time(4), frames: [:]))
        #expect(frame.width == 16 && frame.height == 16)
    }

    @Test func validationRejectsInvalidSettingsAndDiscontinuousInstructionsWithoutDelegate() throws {
        let asset = AVMutableComposition()
        let track = try #require(asset.addMutableTrack(withMediaType: .video, preferredTrackID: 3))
        let movie = AVMutableVideoComposition()
        let first = AVMutableVideoCompositionInstruction()
        first.timeRange = interval(0, 2)
        let second = AVMutableVideoCompositionInstruction()
        second.timeRange = interval(2, 2)
        movie.instructions = [first, second]
        let whole = interval(0, 4)
        func valid() -> Bool {
            movie.isValid(for: [track], assetDuration: whole.duration, timeRange: whole, validationDelegate: nil)
        }
        #expect(!valid())
        movie.frameDuration = CMTime(value: 1, timescale: 25)
        #expect(!valid())
        movie.renderSize = CGSize(width: 320, height: 180)
        movie.renderScale = 0.5
        #expect(!valid())
        movie.renderScale = 1
        #expect(valid())
        for range in [CMTimeRange.invalid, interval(1, 3), interval(3, 1), interval(2, 1)] {
            second.timeRange = range
            #expect(!valid())
        }
        second.timeRange = interval(2, 2)
        let layer = AVMutableVideoCompositionLayerInstruction()
        layer.trackID = 5
        second.layerInstructions = [layer]
        #expect(!valid())
        layer.trackID = track.trackID
        #expect(valid())
    }
}
}
