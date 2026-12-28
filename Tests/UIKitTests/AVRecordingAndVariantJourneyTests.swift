import AVFoundation
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

private final class VariantDownloadObserver: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVRecordingAndVariantJourneyTests {
    @Test func preparingARecordingKeepsTheRequestedChannelLayoutWithoutStartingCapture() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let recorder = try AVAudioRecorder(url: url, format: format)
        #expect(recorder.url == url && !recorder.isRecording)
        #expect(recorder.format.channelCount == 1 && recorder.format.sampleRate == 16_000)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func variantsResolveRelativeToTheirManifestBeforeTheDownloadStarts() throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let asset = AVURLAsset(url: stream.master)
        let variants = asset.variants
        #expect(Set(variants.map { $0.url.lastPathComponent }) == ["low.m3u8", "high.m3u8"])
        let low = try #require(variants.first { $0.url.lastPathComponent == "low.m3u8" })
        #expect(low.peakBitRate == 800000)
        let observer = VariantDownloadObserver()
        let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: observer, delegateQueue: OperationQueue())
        let task = try #require(session.makeAssetDownloadTask(asset: asset, assetTitle: "Preview", assetArtworkData: nil))
        defer { task.cancel() }
        observer.urlSession(session, assetDownloadTask: task, didReceive: AVMetricEvent())
        #expect(task.urlAsset === asset && task.state == .suspended && task.error == nil)
    }
}
}
