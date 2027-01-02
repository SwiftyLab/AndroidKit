import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Rasterizer
import Testing
import UIKit
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVExportWorkflowJourneyTests {
    @Test func editingMovieTracksKeepsTheSelectedTimeAndTrackAttributes() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let source = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        let second = CMTime(value: 1, timescale: 1)
        let span = CMTimeRange(start: .zero, duration: second)
        let inserted: Bool = await withCheckedContinuation { done in
            composition.insertTimeRange(span, of: source, at: .zero) { done.resume(returning: $0 == nil) }
        }
        try #require(inserted)
        let visual: [AVMutableCompositionTrack] = try await composition.loadTracks(withMediaCharacteristic: .visual)
        let track = try #require(visual.first)
        let (descriptions, segments) = try await track.load(.formatDescriptions, .segments)
        #expect(!descriptions.isEmpty && segments.first?.timeMapping.target == span)
        let segment = AVCompositionTrackSegment(URL: url, trackID: 1, sourceTimeRange: span, targetTimeRange: span)
        #expect(segment.sourceURL == url && segment.sourceTrackID == 1 && !segment.isEmpty)
        composition.naturalSize = CGSize(width: 360, height: 640)
        track.isEnabled = false
        track.naturalTimeScale = 1200
        track.languageCode = "fra"
        track.extendedLanguageTag = "fr-FR"
        track.preferredTransform = CGAffineTransform(rotationAngle: .pi / 2)
        track.preferredVolume = 0.5
        #expect(track.languageCode == "fra" && track.extendedLanguageTag == "fr-FR")
        #expect(track.preferredVolume == 0.5 && track.naturalTimeScale == 1200 && !track.isEnabled)
        let snapshot = try #require(composition.copy() as? AVComposition)
        let restored: AVCompositionTrack? = try await snapshot.loadTrack(withTrackID: track.trackID)
        #expect(restored?.preferredTransform == track.preferredTransform && restored?.timeRange == span)
        #expect(snapshot.naturalSize == composition.naturalSize && snapshot.duration == second)
    }

    @Test func exportCapabilityAndEstimatesAgreeAcrossAsyncAndCallbackInterfaces() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let preset = AVAssetExportPresetPassthrough
        let available = AVAssetExportSession.allExportPresets()
        let compatible = AVAssetExportSession.exportPresets(compatibleWith: asset)
        #expect(Set(compatible).isSubset(of: Set(available)) && compatible.contains(preset))
        let playable: Bool = await withCheckedContinuation { done in
            AVAssetExportSession.determineCompatibility(ofExportPreset: preset, with: asset, outputFileType: .mp4) {
                done.resume(returning: $0)
            }
        }
        let export = try #require(AVAssetExportSession(asset: asset, presetName: preset))
        #expect(playable && export.customVideoCompositor == nil)
        let types: [AVFileType] = await withCheckedContinuation { done in
            export.determineCompatibleFileTypes { done.resume(returning: $0) }
        }
        #expect(types == export.supportedFileTypes && types.contains(.mp4))
        let bytes: Int64 = await withCheckedContinuation { done in
            export.estimateOutputFileLength { value, _ in done.resume(returning: value) }
        }
        let duration: CMTime = await withCheckedContinuation { done in
            export.estimateMaximumDuration { value, _ in done.resume(returning: value) }
        }
        #expect(duration.seconds == 2 && duration == export.maxDuration)
        #expect(bytes > 0 && bytes == export.estimatedOutputFileLength)
        let resume = await export.configureForResumableExport()
        guard case let .notResumable(reason) = resume else {
            Issue.record("The passthrough exporter cannot resume")
            return
        }
        typealias Reason = AVAssetExportSession.ResumptionFailureReason
        #expect(Reason(reason.rawValue) == .unsupportedForPresetOnPlatform && Reason(rawValue: reason.rawValue) == reason)
        for await state in export.states(updateInterval: .infinity) {
            if case .pending = state { #expect(export.progress == 0) }
            else { Issue.record("Unexpected pre-export state") }
            break
        }
        export.cancelExport()
        #expect(!FileManager.default.fileExists(atPath: url.path + ".mp4"))
    }

    @Test func thumbnailRequestsReportSourceTimesAndKeepInvalidRequestsInSequence() async throws {
        let saved = Platforms.current
        let services = MediaAssetServicesOverride.assets
        let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
        platform.imageDecoder = { bytes in
            guard bytes.count == 2 else { return nil }
            let width = Int(bytes[0]), height = Int(bytes[1])
            return Bitmap(width: width, height: height, pixels: Array(repeating: 255, count: width * height * 4))
        }
        Platforms.current = platform
        MediaAssetServicesOverride.assets = FakeAssets()
        defer {
            Platforms.current = saved
            MediaAssetServicesOverride.assets = services
        }
        let source = AVURLAsset(url: URL(fileURLWithPath: "/thumbnail-fixture.mp4"))
        let generator = AVAssetImageGenerator(asset: source)
        #expect(generator.customVideoCompositor == nil)
        let request = CMTime(value: 125, timescale: 100)
        var actual = CMTime.invalid
        let frame = try generator.copyCGImage(at: request, actualTime: &actual)
        #expect(frame.width == 64 && frame.height == 36 && actual.seconds == 1.2)
        let stamp: CMTime = await withCheckedContinuation { done in
            generator.generateCGImageAsynchronously(for: request) { image, time, error in
                done.resume(returning: image != nil && error == nil ? time : .invalid)
            }
        }
        #expect(stamp == actual)
        let beyond = CMTime(value: 200, timescale: 1)
        var requested: [CMTime] = []
        for await element in generator.images(for: [request, beyond]) {
            requested.append(element.requestedTime)
            let returned = try? element.actualTime
            if element.requestedTime == request { #expect(returned == actual) }
            else { #expect(returned == nil) }
        }
        #expect(requested == [request, beyond])
        generator.cancelAllCGImageGeneration()
    }
}
}
