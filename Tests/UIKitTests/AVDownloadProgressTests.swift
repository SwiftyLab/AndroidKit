@testable import AVFoundation
import CoreMedia
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

/// Records a download's per-segment callbacks and its end.
private final class SegmentRecorder: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _loaded: [(CMTimeRange, [CMTimeRange], CMTimeRange)] = []
    private var _aggregateEvents: [String] = []
    let done: @Sendable (URLSessionTask, (any Error)?) -> Void

    init(done: @escaping @Sendable (URLSessionTask, (any Error)?) -> Void) {
        self.done = done
    }

    var loaded: [(CMTimeRange, [CMTimeRange], CMTimeRange)] { lock.withLock { _loaded } }
    var aggregateEvents: [String] { lock.withLock { _aggregateEvents } }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        lock.withLock { _loaded.append((timeRange, loadedTimeRanges.map(\.timeRangeValue), timeRangeExpectedToLoad)) }
    }

    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, willDownloadTo location: URL) {
        lock.withLock { _aggregateEvents.append("willDownloadTo") }
    }

    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange, for mediaSelection: AVMediaSelection) {
        lock.withLock {
            _aggregateEvents.append("didLoad")
            _loaded.append((timeRange, loadedTimeRanges.map(\.timeRangeValue), timeRangeExpectedToLoad))
        }
    }

    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didCompleteFor mediaSelection: AVMediaSelection) {
        lock.withLock { _aggregateEvents.append("didCompleteFor") }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        done(task, error)
    }
}

/// The fractions an observation of a progress heard.
private final class FractionLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _values: [Double] = []
    var values: [Double] { lock.withLock { _values } }
    func add(_ value: Double) { lock.withLock { _values.append(value) } }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVDownloadProgressTests {
    /// A session's delegate queue is serial, as Apple asks, so its callbacks arrive in order.
    private func serialQueue() -> OperationQueue {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }

    @Test func streamDownloadProgressRisesPerSegmentToOne() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let source = AVURLAsset(url: stream.master)
        let log = FractionLog()
        var observation: NSKeyValueObservation?
        var recorder: SegmentRecorder?
        let task: URLSessionTask = try await withCheckedThrowingContinuation { finished in
            let delegate = SegmentRecorder { task, error in
                if let error { finished.resume(throwing: error) } else { finished.resume(returning: task) }
            }
            recorder = delegate
            let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: delegate, delegateQueue: serialQueue())
            let configuration = AVAssetDownloadConfiguration(asset: source, title: "Progress")
            let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
            observation = task.progress.observe(\.fractionCompleted, options: [.new]) { _, change in
                if let value = change.newValue { log.add(value) }
            }
            task.resume()
        }
        observation?.invalidate()
        // Two segments: halfway after the first, done after the second.
        #expect(log.values == [0.5, 1.0])
        #expect(task.progress.fractionCompleted == 1 && task.progress.completedUnitCount == task.progress.totalUnitCount)
        let segments = try #require(recorder?.loaded)
        try #require(segments.count == 2)
        let four = CMTime(seconds: 4, preferredTimescale: 1000)
        #expect(segments[0].0 == CMTimeRange(start: .zero, duration: four))
        #expect(segments[1].0 == CMTimeRange(start: four, duration: four))
        #expect(segments[1].1 == [CMTimeRange(start: .zero, duration: four + four)])
        #expect(segments[1].2 == CMTimeRange(start: .zero, duration: four + four))
    }

    /// Downloads the local stream through a session whose first request for each URL in `failing` fails with `error`.
    private func download(failing: @escaping @Sendable (URL) -> Bool, with error: NSError) async throws -> (error: (any Error)?, requests: [URL]) {
        let stream = try LocalStream()
        defer { stream.remove() }
        final class Requests: @unchecked Sendable {
            let lock = NSLock()
            var urls: [URL] = []
            func add(_ url: URL) -> Int { lock.withLock { urls.append(url); return urls.filter { $0 == url }.count } }
        }
        let requests = Requests()
        let failed: (any Error)? = await withCheckedContinuation { finished in
            let delegate = SegmentRecorder { _, error in finished.resume(returning: error) }
            let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: delegate, delegateQueue: serialQueue())
            session._retryDelay = .zero
            session._request = { url, headers, range in
                if requests.add(url) == 1, failing(url) { throw error }
                return try await _HLSPlaylist.fetch(url, headers: headers, range: range)
            }
            let task = session.makeAssetDownloadTask(downloadConfiguration: AVAssetDownloadConfiguration(asset: AVURLAsset(url: stream.master), title: "Retry"))
            task.resume()
        }
        return (failed, requests.lock.withLock { requests.urls })
    }

    @Test func aDroppedConnectionIsTriedAgain() async throws {
        let lost = NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)
        let result = try await download(failing: { $0.pathExtension == "ts" }, with: lost)
        #expect(result.error == nil)
        let segments = result.requests.filter { $0.pathExtension == "ts" }
        #expect(!segments.isEmpty && Set(segments).allSatisfy { url in segments.filter { $0 == url }.count == 2 })
    }

    @Test func aServerErrorIsntTriedAgain() async throws {
        let refused = NSError(domain: NSURLErrorDomain, code: NSURLErrorBadServerResponse)
        let result = try await download(failing: { $0.pathExtension == "ts" }, with: refused)
        #expect((result.error as? NSError)?.code == NSURLErrorBadServerResponse)
        #expect(result.requests.filter { $0.pathExtension == "ts" }.count == 1)
    }

    @Test func aggregateDownloadReportsToItsOwnCallbacks() async throws {
        let stream = try LocalStream()
        defer { stream.remove() }
        let source = AVURLAsset(url: stream.master)
        let selection = try await source.load(.preferredMediaSelection)
        let log = FractionLog()
        var observation: NSKeyValueObservation?
        var recorder: SegmentRecorder?
        var made: AVAggregateAssetDownloadTask?
        let task: URLSessionTask = try await withCheckedThrowingContinuation { finished in
            let delegate = SegmentRecorder { task, error in
                if let error { finished.resume(throwing: error) } else { finished.resume(returning: task) }
            }
            recorder = delegate
            let session = AVAssetDownloadURLSession(configuration: .default, assetDownloadDelegate: delegate, delegateQueue: serialQueue())
            guard let task = session.aggregateAssetDownloadTask(with: source, mediaSelections: [selection], assetTitle: "Aggregate",
                                                                assetArtworkData: nil) else {
                finished.resume(throwing: AVError(.unknown))
                return
            }
            made = task
            observation = task.progress.observe(\.fractionCompleted, options: [.new]) { _, change in
                if let value = change.newValue { log.add(value) }
            }
            task.resume()
        }
        observation?.invalidate()
        #expect(task === made)
        #expect(log.values.last == 1.0 && log.values == log.values.sorted())
        #expect(recorder?.aggregateEvents == ["willDownloadTo", "didLoad", "didLoad", "didCompleteFor"])
    }
}
}
