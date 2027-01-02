@testable import AVFoundation
import CoreGraphics
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

@Suite struct PlaylistVariantSelectionTests {
    @available(*, deprecated)
    @Test func localMasterPlaylistBalancesSizeAndRateWithoutChoosingTrickPlayTracks() throws {
        let source = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=100
        audio.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=400,RESOLUTION=640x360
        small.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=1200,RESOLUTION=1280x720
        medium.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=2400,RESOLUTION=1920x1080
        large.m3u8
        #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=5000,URI="scrub.m3u8"
        """
        let url = URL(fileURLWithPath: "/playlist/master.m3u8")
        let playlist = try #require(_HLSPlaylist(data: Data(source.utf8), baseURL: url))
        let asset = AVURLAsset(url: url)
        let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: nil, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        #expect(session._queue.maxConcurrentOperationCount == 1)
        func selected(_ options: [String: Any]) -> String? {
            let task = session.makeAssetDownloadTask(asset: asset, assetTitle: "Sample", assetArtworkData: nil, options: options)
            return task?._chooseVariant(playlist)?.uri.lastPathComponent
        }
        let rate = AVAssetDownloadTaskMinimumRequiredMediaBitrateKey
        #expect(selected([rate: 800]) == "medium.m3u8")
        #expect(selected([rate: 3000]) == "large.m3u8")
        let size = NSValue(size: CGSize(width: 640, height: 700))
        #expect(selected([AVAssetDownloadTaskMinimumRequiredPresentationSizeKey: size]) == "medium.m3u8")
        let config = AVAssetDownloadConfiguration(asset: asset, title: "Sample")
        let predicate = AVAssetVariantQualifier.predicate(forPresentationWidth: 1000, operatorType: .greaterThan)
        config.primaryContentConfiguration.variantQualifiers = [AVAssetVariantQualifier(predicate: predicate)]
        let preferred = session.makeAssetDownloadTask(downloadConfiguration: config)
        #expect(preferred._chooseVariant(playlist)?.uri.lastPathComponent == "large.m3u8")
    }
}
