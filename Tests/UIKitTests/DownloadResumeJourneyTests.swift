import Foundation
import FoundationNetworking
import Testing
@testable import WebKit

// Serves a file from the fixture scheme. On its first request "hold" sends no data, "pause" sends the first chunk
// and waits, and "drop" loses the connection after it. Ranges are honored while If-Range matches the current tag.
private final class DownloadTransport: URLProtocol, @unchecked Sendable {
    struct Request: Equatable { var path: String; var range: String?; var ifRange: String? }

    static let body = Data((0..<65_536).map { UInt8(($0 * 7) % 251) })
    static let chunk = 16_384
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _requests: [Request] = []
    nonisolated(unsafe) private static var _tag = "\"v1\""

    static var requests: [Request] { lock.withLock { _requests } }
    static var tag: String {
        get { lock.withLock { _tag } }
        set { lock.withLock { _tag = newValue } }
    }
    static func reset() { lock.withLock { _requests = []; _tag = "\"v1\"" } }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme == "fixture" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let range = request.value(forHTTPHeaderField: "Range")
        let ifRange = request.value(forHTTPHeaderField: "If-Range")
        let tag = Self.tag
        let first = Self.lock.withLock {
            Self._requests.append(Request(path: url.path, range: range, ifRange: ifRange))
            return Self._requests.filter { $0.path == url.path }.count == 1
        }
        var start = 0
        if let range, range.hasPrefix("bytes="), ifRange == nil || ifRange == tag {
            start = Int(range.dropFirst(6).prefix { $0 != "-" }) ?? 0
        }
        let body = Self.body.suffix(from: start)
        var fields = ["ETag": tag, "Content-Length": "\(body.count)"]
        if start > 0 { fields["Content-Range"] = "bytes \(start)-\(Self.body.count - 1)/\(Self.body.count)" }
        let response = HTTPURLResponse(url: url, statusCode: start > 0 ? 206 : 200, httpVersion: "HTTP/1.1", headerFields: fields)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        switch url.path {
        case "/hold" where first:
            return
        case "/pause" where first, "/drop" where first:
            client?.urlProtocol(self, didLoad: body.prefix(Self.chunk))
            if url.path == "/drop" { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }
            return
        default:
            client?.urlProtocol(self, didLoad: Data(body))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

@MainActor private final class Saver: NSObject, WKDownloadDelegate {
    let destination: URL
    var asked = 0
    var finished = false
    var failure: (code: Int, resumeData: Data?)?

    init(_ destination: URL) { self.destination = destination }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        asked += 1
        return destination
    }

    func downloadDidFinish(_ download: WKDownload) { finished = true }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        failure = ((error as NSError).code, resumeData)
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct DownloadResumeJourneyTests {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("downloads-\(UUID().uuidString)")
        var file: URL { folder.appendingPathComponent("archive.bin") }

        init() throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        private func withTransport<T>(_ body: () async throws -> T) async rethrows -> T {
            let saved = WKDownload._configuration
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [DownloadTransport.self]
            WKDownload._configuration = configuration
            DownloadTransport.reset()
            defer {
                WKDownload._configuration = saved
                try? FileManager.default.removeItem(at: folder)
            }
            return try await body()
        }

        private func until(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
            try #require(condition())
        }

        private func size() -> Int {
            ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.intValue ?? -1
        }

        private func start(_ path: String, _ page: WKWebView, _ saver: Saver) async throws -> WKDownload {
            let download = await page.startDownload(using: URLRequest(url: try #require(URL(string: "fixture://files\(path)"))))
            download.delegate = saver
            return download
        }

        /// Starts a paused download and cancels it once its first chunk is on disk.
        private func paused(_ page: WKWebView) async throws -> Data {
            let saver = Saver(file)
            let download = try await start("/pause", page, saver)
            try await until { size() == DownloadTransport.chunk }
            let data = try #require(await download.cancel())
            #expect(saver.failure == nil && !saver.finished)
            return data
        }

        @Test func cancellingKeepsThePartialFileAndResumingContinuesItWithoutAskingAgain() async throws {
            try await withTransport {
                let page = WKWebView(frame: .zero)
                let data = try await paused(page)
                #expect(size() == DownloadTransport.chunk)
                let saver = Saver(folder.appendingPathComponent("elsewhere.bin"))
                let resumed = await page.resumeDownload(fromResumeData: data)
                resumed.delegate = saver
                try await until { saver.finished || saver.failure != nil }
                #expect(saver.finished && saver.asked == 0)
                #expect(resumed.originalRequest == nil && resumed.webView === page)
                #expect(try Data(contentsOf: file) == DownloadTransport.body)
                #expect(DownloadTransport.requests.last == .init(path: "/pause", range: "bytes=16384-", ifRange: "\"v1\""))
            }
        }

        @Test func resumingStartsOverWithoutThePartialFileOrWhenTheFileChanged() async throws {
            try await withTransport {
                let page = WKWebView(frame: .zero)
                let gone = try await paused(page)
                try FileManager.default.removeItem(at: file)
                let first = Saver(file)
                (await page.resumeDownload(fromResumeData: gone)).delegate = first
                try await until { first.finished || first.failure != nil }
                #expect(first.finished && DownloadTransport.requests.last?.range == nil)
                #expect(try Data(contentsOf: file) == DownloadTransport.body)

                try FileManager.default.removeItem(at: file)
                DownloadTransport.reset()
                let changed = try await paused(page)
                DownloadTransport.tag = "\"v2\""
                let second = Saver(file)
                (await page.resumeDownload(fromResumeData: changed)).delegate = second
                try await until { second.finished || second.failure != nil }
                #expect(second.finished && DownloadTransport.requests.last?.ifRange == "\"v1\"")
                #expect(try Data(contentsOf: file) == DownloadTransport.body)
            }
        }

        @Test func aLostConnectionGivesResumeDataThatCompletesTheFile() async throws {
            try await withTransport {
                let page = WKWebView(frame: .zero)
                let saver = Saver(file)
                _ = try await start("/drop", page, saver)
                try await until { saver.failure != nil || saver.finished }
                #expect(saver.failure?.code == URLError.networkConnectionLost.rawValue)
                let data = try #require(saver.failure?.resumeData)
                #expect(size() == DownloadTransport.chunk)
                let resumed = Saver(file)
                (await page.resumeDownload(fromResumeData: data)).delegate = resumed
                try await until { resumed.finished || resumed.failure != nil }
                #expect(resumed.finished && resumed.asked == 0)
                #expect(try Data(contentsOf: file) == DownloadTransport.body)
            }
        }

        @Test func cancellingBeforeAnyDataGivesNoResumeDataAndLeavesNoFile() async throws {
            try await withTransport {
                let page = WKWebView(frame: .zero)
                let saver = Saver(file)
                let download = try await start("/hold", page, saver)
                try await until { saver.asked == 1 && size() == 0 }
                #expect(await download.cancel() == nil)
                #expect(!FileManager.default.fileExists(atPath: file.path))
                #expect(saver.failure == nil && !saver.finished)
            }
        }

        @Test func anExistingDestinationCancelsTheDownloadAndKeepsTheFile() async throws {
            try await withTransport {
                try Data("keep".utf8).write(to: file)
                let saver = Saver(file)
                _ = try await start("/complete", WKWebView(frame: .zero), saver)
                try await until { saver.failure != nil || saver.finished }
                #expect(saver.failure?.code == URLError.cancelled.rawValue && saver.failure?.resumeData == nil)
                #expect(try Data(contentsOf: file) == Data("keep".utf8))
            }
        }

        #if !os(Android)
        @Test func dataThatIsntResumeDataStopsTheApp() async {
            await #expect(processExitsWith: .failure) {
                await MainActor.run {
                    WKWebView(frame: .zero).resumeDownload(fromResumeData: Data("not a download".utf8)) { _ in }
                }
            }
        }
        #endif
    }
}
