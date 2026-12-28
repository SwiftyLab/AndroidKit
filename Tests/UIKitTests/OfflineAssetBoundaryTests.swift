@testable import AVFoundation
import CoreMedia
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

@Suite struct OfflineAssetBoundaryTests {
    @Test func packageNameAndManifestUseConfigurationWhenTheTaskHasNoExplicitTitle() async throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ts")
        let payload = LocalStream.segment("trailer")
        try payload.write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }

        let recorder = DownloadRecorder()
        let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: recorder, delegateQueue: nil)
        defer {
            session._transfers.invalidateAndCancel()
            session.invalidateAndCancel()
        }
        let asset = AVURLAsset(url: source)
        let configuration = AVAssetDownloadConfiguration(asset: asset, title: "Travel / Preview")
        let task = AVAssetDownloadTask(session: session, asset: asset, title: nil, artwork: nil,
                                       destination: nil, options: nil, configuration: configuration)
        task.resume()
        for _ in 0..<500 {
            if recorder.completed { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try #require(recorder.completed)
        #expect(recorder.error == nil)
        let package = try #require(recorder.finished)
        defer { try? FileManager.default.removeItem(at: package) }
        #expect(package.lastPathComponent.hasPrefix("Travel___Preview_"))
        #expect(package.pathExtension == "movpkg")
        #expect(recorder.events == ["willDownloadTo", "didFinish", "didComplete"])
        let manifest = try #require(_AssetDownloadPackage.Manifest.read(package))
        #expect(manifest.title == "Travel / Preview")
        #expect(manifest.source == source.absoluteString)
        try FileManager.default.removeItem(at: source)
        let offline = _AssetDownloadPackage.playableURL(for: package)
        #expect(offline.lastPathComponent == "media.ts")
        #expect(try Data(contentsOf: offline) == payload)
    }

    @Test func pcmTimelineAdvancesByFramesAndStopsAtItsOriginWhenChannelsAreCleared() throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 8000,
                                                channels: 2, interleaved: true))
        let bytes = Data([0, 64, 0, 192, 0, 32, 0, 224])
        let block = try CMBlockBuffer(length: bytes.count)
        try bytes.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        let sample = try CMSampleBuffer(dataBuffer: block, formatDescription: format.formatDescription, numSamples: 2,
                                        presentationTimeStamp: CMTime(value: 3, timescale: 2), packetDescriptions: [])
        var chunk = try #require(AVSampleBufferAudioRenderer._decode(sample))
        #expect(chunk.samples == [[0.5, 0.25], [-0.5, -0.25]])
        #expect(chunk.start == 1.5)
        #expect(abs(chunk.end - 1.50025) < 0.0000001)
        chunk.samples.removeAll()
        #expect(chunk.end == chunk.start)
    }
}
