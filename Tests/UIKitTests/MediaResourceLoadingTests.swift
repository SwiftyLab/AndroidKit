@testable import AVFoundation
import CoreMedia
import Dispatch
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

// A transport confined to the fixture scheme. No DNS or external server is involved.
private final class LocalSegmentProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme == "fixture" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        let requested = request.value(forHTTPHeaderField: "Range") == "bytes=2-4"
        let status = requested ? 206 : 416
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: requested ? Data([2, 3, 4]) : Data())
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct MediaResourceLoadingTests {
        @Test func requestedRangesAreTranslatedToHeadersAndInvalidRangesFail() async throws {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [LocalSegmentProtocol.self]
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            let url = try #require(URL(string: "fixture://local/segment.ts"))
            let (data, response) = try await _HLSPlaylist.fetch(url, headers: [:], session: session, range: (3, 2))
            #expect((response as? HTTPURLResponse)?.statusCode == 206)
            #expect(data == Data([2, 3, 4]))
            do {
                _ = try await _HLSPlaylist.fetch(url, headers: [:], session: session, range: (3, 5))
                Issue.record("Expected a range rejection")
            } catch {
                #expect((error as NSError).code == NSURLErrorBadServerResponse)
            }
        }

        @Test func identicalSelectionsShareAnOfflineAudioRenditionAndArtwork() async throws {
            let fixture = try LocalStream()
            defer { fixture.remove() }
            let asset = AVURLAsset(url: fixture.master)
            let group = try #require(try await asset.loadMediaSelectionGroup(for: .audible))
            let english = try #require(group.options.first)
            let selection = try #require(asset.preferredMediaSelection.mutableCopy() as? AVMutableMediaSelection)
            selection.select(english, in: group)
            let config = AVAssetDownloadConfiguration(asset: asset, title: "Clip")
            config.primaryContentConfiguration.mediaSelections = [selection, selection]
            let recorder = DownloadRecorder()
            let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: recorder, delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            let folder = fixture.folder.appendingPathComponent("copy.movpkg")
            let artwork = Data([4, 8, 15, 16])
            let task = AVAssetDownloadTask(session: session, asset: asset, title: "Clip", artwork: artwork,
                                           destination: folder, options: nil, configuration: config)
            task.resume()
            for _ in 0..<500 where !recorder.completed { try await Task.sleep(for: .milliseconds(10)) }
            try #require(recorder.completed && recorder.error == nil)
            #expect(recorder.finished == folder)
            #expect(recorder.events.contains("didResolve"))
            let manifest = try #require(_AssetDownloadPackage.Manifest.read(folder))
            #expect(manifest.renditions.filter { $0.type == "AUDIO" }.map(\.language) == ["en"])
            let file = try #require(manifest.artwork)
            #expect(try Data(contentsOf: folder.appendingPathComponent(file)) == artwork)
        }

        @Test func asynchronousTrackQueriesMatchCompositionMetadataAndAssociations() async throws {
            let item = AVMetadataItem()
            item._identifier = .quickTimeMetadataTitle
            let title = AVMetadataItem(propertiesOf: item) { request in request.respond(value: "Opening" as NSString) }
            let value = try await title.load(.value)
            #expect((value as? NSString) == "Opening")
            #expect(title.dataType == "com.apple.metadata.datatype.UTF-8")
            #expect((item.key as? NSString) == "com.apple.quicktime.title")
            let track = AVCompositionTrack(composition: nil, trackID: 10, mediaType: .video)
            track._info.metadata = [title]
            track._info.associations = [.timecode: [20], .chapterList: [30]]
            let (common, associations) = try await track.load(.commonMetadata, .availableTrackAssociationTypes)
            #expect(common.first?.commonKey == .commonKeyTitle)
            #expect(track.commonMetadata.first?.commonKey == common.first?.commonKey)
            #expect(associations == [.chapterList, .timecode])
            #expect(track.availableTrackAssociationTypes == associations)
            #expect(track.metadata(forFormat: .quickTimeMetadata).first === title)
            #expect(track.associatedTracks(ofType: .timecode).isEmpty)
            #expect(AVMutableComposition().unusedTrackID() == 1)
            #expect(!AVURLAsset.isPlayableExtendedMIMEType(";;;"))
        }

        @Test func fragmentTimerNotifiesWhenTheMovieGrows() throws {
            func content(_ duration: UInt32) -> Data {
                MP4Builder.box("moov", [MP4Builder.mvhd(timescale: 600, duration: duration), MP4Builder.box("mvex", Data())])
            }
            let path = try MP4Builder.write(content(600))
            defer { try? FileManager.default.removeItem(at: path) }
            let movie = AVFragmentedMovie(url: path)
            try #require(movie.duration.seconds == 1)
            let change = DispatchSemaphore(value: 0)
            let observer = NotificationCenter.default.addObserver(forName: .AVFragmentedMovieDurationDidChange,
                                                                   object: movie, queue: nil) { _ in change.signal() }
            defer { NotificationCenter.default.removeObserver(observer) }
            try content(1800).write(to: path, options: .atomic)
            let minder = AVFragmentedMovieMinder(movie: movie, mindingInterval: 0.1)
            defer { minder.remove(movie) }
            #expect(change.wait(timeout: .now() + 5) == .success)
            #expect(movie.duration.seconds == 3)
        }
    }
}

private final class UnlocatedPlaylistResponse: URLResponse, @unchecked Sendable {
    override var url: URL? { nil }
}

/// A custom transport that returns playlist contents without a response location.
private final class OfflinePlaylistTransport: URLProtocol {
    static let master = Data("""
    #EXTM3U
    #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Narration",LANGUAGE="en",DEFAULT=YES,URI="audio/list.m3u8"
    #EXT-X-STREAM-INF:BANDWIDTH=64000,AUDIO="audio"
    video/list.m3u8
    """.utf8)

    override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme == "localplaylist" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let location = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let body: Data
        switch location.path {
        case "/show/master.m3u8": body = Self.master
        case "/show/audio/list.m3u8", "/show/video/list.m3u8":
            body = Data("#EXTM3U\n#EXT-X-TARGETDURATION:2\n#EXTINF:2,\npart.ts\n#EXT-X-ENDLIST\n".utf8)
        case "/show/video/part.ts": body = Data([1, 2, 3])
        case "/show/audio/part.ts": body = Data([4, 5])
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        let response = UnlocatedPlaylistResponse(url: location, mimeType: nil, expectedContentLength: body.count,
                                                  textEncodingName: nil)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension SharedStateTests.MediaResourceLoadingTests {
    @Test func missingResponseLocationsResolveEachSegmentAgainstItsOwnPlaylistRequest() async throws {
        let url = try #require(URL(string: "localplaylist://clips/show/master.m3u8"))
        let asset = AVURLAsset(url: url)
        // Inspection normally uses the shared URL session. Seed it from the same local master document.
        let playlist = try #require(_HLSPlaylist(data: OfflinePlaylistTransport.master, baseURL: url))
        asset._playlist.value = .some(playlist)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OfflinePlaylistTransport.self]
        let log = DownloadRecorder()
        let session = AVAssetDownloadURLSession(configuration: config, assetDownloadDelegate: log, delegateQueue: nil)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".movpkg")
        defer {
            session.invalidateAndCancel()
            try? FileManager.default.removeItem(at: folder)
        }
        let task = AVAssetDownloadTask(session: session, asset: asset, title: "Show", artwork: nil,
                                       destination: folder, options: nil, configuration: nil)
        task.resume()
        for _ in 0..<500 where !log.completed { try await Task.sleep(for: .milliseconds(10)) }
        try #require(log.completed && log.error == nil)
        let manifest = try #require(_AssetDownloadPackage.Manifest.read(folder))
        #expect(manifest.duration == 2)
        #expect(manifest.variant == "localplaylist://clips/show/video/list.m3u8")
        let video = try #require(manifest.media)
        let audio = try #require(manifest.renditions.first)
        #expect(audio.language == "en")
        #expect(try Data(contentsOf: folder.appendingPathComponent(video)) == Data([1, 2, 3]))
        #expect(try Data(contentsOf: folder.appendingPathComponent(audio.file)) == Data([4, 5]))
    }
}
