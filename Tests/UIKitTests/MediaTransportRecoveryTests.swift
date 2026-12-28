@testable import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct MediaTransportRecoveryTests {
        @Test func combiningDamagedUnknownAndValidSourcesOnlyAdvertisesDecodableFormats() throws {
            let path = try MP4Builder.write(MP4Builder.box("moov", MP4Builder.mvhd(timescale: 600, duration: 600)))
            defer { try? FileManager.default.removeItem(at: path) }
            let asset = AVURLAsset(url: path)
            let interval = CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1))
            let composition = AVMutableComposition()
            let video = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 1))
            var info = _TrackInfo()
            info.mediaType = .video
            info.trackID = 2
            info.timeRange = interval
            info.naturalSize = CGSize(width: 160, height: 90)
            let unknown = AVAssetTrack(asset: asset, info: info)
            try video.insertTimeRange(interval, of: unknown, at: .zero)
            info.codec = "avc1"
            info.naturalSize = CGSize(width: -1, height: 90)
            let damaged = AVAssetTrack(asset: asset, info: info)
            try video.insertTimeRange(interval, of: damaged, at: interval.end)
            #expect(video.formatDescriptions.isEmpty)
            info.naturalSize = CGSize(width: 160, height: 90)
            let valid = AVAssetTrack(asset: asset, info: info)
            for second in 2...3 {
                try video.insertTimeRange(interval, of: valid, at: CMTime(value: Int64(second), timescale: 1))
            }
            let formats = video.formatDescriptions.compactMap { $0 as? CMFormatDescription }
            #expect(formats.count == 1)
            #expect(formats.first?.dimensions.width == 160)
            #expect(composition.duration.seconds == 4)
        }

        @Test func offlinePackageMatchesTheRenditionWhenTheDisplayNameChanges() throws {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let manifest = _AssetDownloadPackage.Manifest(source: "archive", media: "program.mp4",
                renditions: [.init(file: "audio.aac", type: "AUDIO", name: "Dub", language: "es")])
            try manifest.write(to: directory)
            let cache = try #require(AVURLAsset(url: directory).assetCache)
            #expect(!cache.isPlayableOffline)
            try Data([0]).write(to: directory.appendingPathComponent("program.mp4"))
            #expect(cache.isPlayableOffline)
            let primary = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible],
                language: nil, extendedTag: "en", name: "Main", trackID: 1)
            let dub = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible],
                language: nil, extendedTag: "es", name: "Spanish", rendition: "AUDIO|tracks|Dub")
            let group = AVMediaSelectionGroup(options: [primary, dub], defaultOption: primary,
                                               allowsEmptySelection: false, key: "audio")
            #expect(cache.mediaSelectionOptions(in: group) == [dub])
            #expect(cache.mediaPresentationLanguages(for: group) == ["es"])
        }

        @Test func malformedTextDoesNotMoveTheParserPastTheNextBox() {
            var reader = _Bytes(Data([0x41, 0xff, 0x42]) + Data("trak".utf8))
            let label = reader.string(3)
            #expect(label == "A�B")
            #expect(reader.fourCC() == "trak")
            #expect(reader.remaining == 0)
        }

        @Test func disconnectedMixersChooseTheFirstInputFormatOrTheOutputFormat() throws {
            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            let mix = AVAudioMixerNode()
            let bus = AVAudioMixerNode()
            engine.attach(player)
            engine.attach(mix)
            engine.attach(bus)
            engine.attach(bus)
            let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1))
            engine.connect(player, to: mix, format: input)
            #expect(mix.outputFormat(forBus: 0).sampleRate == 22050)
            engine.connect(bus, to: engine.outputNode, format: nil)
            #expect(bus.outputFormat(forBus: 0).sampleRate == engine.outputNode.inputFormat(forBus: 0).sampleRate)
            engine.connect(mix, to: bus, format: nil)
            #expect(bus.inputFormat(forBus: 0).channelCount == 1)
            #expect(!engine.isRunning)
            engine.detach(mix)
            #expect(!engine.attachedNodes.contains(mix))
        }

        @Test func lateReadinessCallbacksLeaveUnattachedPreviewAndPlayerIdle() {
            let preview = AVCaptureVideoPreviewLayer()
            preview._previewingChanged()
            #expect(!preview.isPreviewing && preview.connection == nil)
            let item = AVPlayerItem(asset: AVMutableComposition())
            item._applyAutomaticSelection()
            #expect(item.status == .unknown)
            #expect(item.currentMediaSelection.asset === item.asset)
        }
    }
}
