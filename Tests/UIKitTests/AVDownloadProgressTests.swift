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
