import Foundation
import CoreMedia
import UIKitPlatform

/// Writes an asset's media to a new file through Android's `MediaExtractor` and `MediaMuxer`, copying the samples
/// as they are: the passthrough and highest-quality presets write the video and audio, `AVAssetExportPresetAppleM4A`
/// the audio only, between the start and end of `timeRange` (cut at the sync frame before the start). Presets that
/// re-encode to a size or quality aren't offered (`init(asset:presetName:)` returns nil for them).
open class AVAssetExportSession: NSObject, @unchecked Sendable {
    public enum Status: Int, Sendable {
        case unknown = 0, waiting = 1, exporting = 2, completed = 3, failed = 4, cancelled = 5
    }

    /// Where an export is, for `states(updateInterval:)`.
    public enum State: @unchecked Sendable {
        case pending
        case waiting
        case exporting(progress: Progress)
    }

    /// Why an export can't pick up where it stopped.
    public struct ResumptionFailureReason: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let incompatibleSessionSettings = ResumptionFailureReason(rawValue: "IncompatibleSessionSettings")
        public static let incompatibleTemporaryDirectoryContents = ResumptionFailureReason(rawValue: "IncompatibleTemporaryDirectoryContents")
        public static let temporaryDirectoryDoesNotExist = ResumptionFailureReason(rawValue: "TemporaryDirectoryDoesNotExist")
        public static let unsupportedForPresetOnPlatform = ResumptionFailureReason(rawValue: "UnsupportedForPresetOnPlatform")
    }

    public enum ResumptionState: Sendable {
        case resumable(isResumingFromPreviousState: Bool)
        case notResumable(failureReason: ResumptionFailureReason)
    }

    /// The presets Android exports, by copying samples.
    static let copyingPresets: Set<String> = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality, AVAssetExportPresetAppleM4A]

    public let asset: AVAsset
    public let presetName: String
    private let lock = NSLock()
    private var _status: Status = .unknown
    private var _error: (any Error)?
    private var _progress: Float = 0
    private var _token: Int64 = 0
    private var _cancelled = false
    private var _stateContinuations: [UUID: AsyncStream<State>.Continuation] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1

    @available(*, deprecated, message: "Use export(to:as:isolation:) instead")
    open var outputURL: URL?
    @available(*, deprecated, message: "Use export(to:as:isolation:) instead")
    open var outputFileType: AVFileType?
    /// The part of the asset to write; the whole asset by default.
    open var timeRange: CMTimeRange = CMTimeRange(start: .zero, duration: .positiveInfinity)
    /// Kept for the API: `MediaMuxer` writes no metadata items.
    open var metadata: [AVMetadataItem]?
    open var metadataItemFilter: AVMetadataItemFilter?
    /// Kept for the API: `MediaMuxer` places the movie header itself.
    open var shouldOptimizeForNetworkUse = false
    /// Kept for the API: the file isn't cut at a length.
    open var fileLengthLimit: Int64 = 0
    open var canPerformMultiplePassesOverSourceMediaData = false
    open var directoryForTemporaryFiles: URL?
    /// Kept for the API: Android plays the asset's own mix.
    open var audioMix: AVAudioMix?
    /// How the video is drawn. A passthrough export copies the samples and leaves it out, as iOS's does; the other
    /// presets copy samples too, so they fail with `AVError.invalidVideoComposition` when one is set, rather than
    /// writing video that ignores it.
    open var videoComposition: AVVideoComposition?
    /// Nil: custom compositors don't run on Android.
    open var customVideoCompositor: (any AVVideoCompositing)? { nil }
    /// Kept for the API: samples are copied at their own rate, so there's no pitch to keep.
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm = .spectral
    /// Whether alternate audio tracks (an alternate group's other languages) are written too; the copy writes
    /// every enabled audio track either way.
    open var audioTrackGroupHandling: AVAssetTrackGroupOutputHandling = []

    public init?(asset: AVAsset, presetName: String) {
        guard Self.copyingPresets.contains(presetName) else { return nil }
        self.asset = asset
        self.presetName = presetName
        super.init()
        if MediaPlatform.isMainQueue { _ = _AssetLoader.services() }
    }

    // MARK: Presets and types

    open class func allExportPresets() -> [String] {
        [AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality, AVAssetExportPresetHighestQuality, AVAssetExportPresetHEVCHighestQuality,
         AVAssetExportPresetHEVCHighestQualityWithAlpha, AVAssetExportPreset640x480, AVAssetExportPreset960x540, AVAssetExportPreset1280x720,
         AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160, AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC1920x1080WithAlpha,
         AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetHEVC3840x2160WithAlpha, AVAssetExportPresetAppleM4A, AVAssetExportPresetPassthrough]
    }

    /// The presets that work for the asset here: the copying ones, M4A only when it has audio.
    @available(*, deprecated, message: "Use compatibility(ofExportPreset:with:outputFileType:) instead")
    open class func exportPresets(compatibleWith asset: AVAsset) -> [String] {
        _presets(for: asset._infoNow())
    }

    private static func _presets(for info: _AssetInfo?) -> [String] {
        guard let info, !info.tracks.isEmpty else { return [] }
        var presets = [AVAssetExportPresetPassthrough]
        if info.tracks.contains(where: { $0.mediaType == .video }) { presets.append(AVAssetExportPresetHighestQuality) }
        if info.tracks.contains(where: { $0.mediaType == .audio }) { presets.append(AVAssetExportPresetAppleM4A) }
        return presets
    }

    private static func _fileTypes(preset: String, info: _AssetInfo?) -> [AVFileType] {
        guard let info, !info.tracks.isEmpty else { return [] }
        if preset == AVAssetExportPresetAppleM4A { return info.tracks.contains { $0.mediaType == .audio } ? [.m4a] : [] }
        let hasVideo = info.tracks.contains { $0.mediaType == .video }
        return hasVideo ? [.mp4, .m4v, .mov, .mobile3GPP] : [.mp4, .m4a, .mobile3GPP]
    }

    open class func compatibility(ofExportPreset presetName: String, with asset: AVAsset, outputFileType: AVFileType?) async -> Bool {
        let info = try? await asset._loadInfo()
        guard _presets(for: info).contains(presetName) else { return false }
        return outputFileType.map { _fileTypes(preset: presetName, info: info).contains($0) } ?? true
    }

    open class func determineCompatibility(ofExportPreset presetName: String, with asset: AVAsset, outputFileType: AVFileType?,
                                           completionHandler handler: @escaping @Sendable (Bool) -> Void) {
        Task { handler(await compatibility(ofExportPreset: presetName, with: asset, outputFileType: outputFileType)) }
    }

    /// The file types the session writes: MPEG-4 (also for `.mov` and `.m4v`, which MediaMuxer writes as MPEG-4) and 3GPP.
    open var supportedFileTypes: [AVFileType] { Self._fileTypes(preset: presetName, info: asset._infoNow()) }

    open var compatibleFileTypes: [AVFileType] {
        get async { Self._fileTypes(preset: presetName, info: try? await asset._loadInfo()) }
    }

    open func determineCompatibleFileTypes(completionHandler handler: @escaping @Sendable ([AVFileType]) -> Void) {
        Task { handler(await compatibleFileTypes) }
    }

    // MARK: Estimates

    private func _range(_ info: _AssetInfo) -> (start: Double, end: Double) {
        let total = info.duration.isNumeric ? info.duration.seconds : .infinity
        guard timeRange.isValid, timeRange.start.isNumeric else { return (0, total) }
        let start = max(0, timeRange.start.seconds)
        let end = timeRange.duration.isNumeric ? min(total, start + timeRange.duration.seconds) : total
        return (start, end)
    }

    private func _estimate(_ info: _AssetInfo) -> Int64 {
        let (start, end) = _range(info)
        guard end.isFinite else { return 0 }
        let audioOnly = presetName == AVAssetExportPresetAppleM4A
        let rate = info.tracks.filter { !audioOnly || $0.mediaType == .audio }.reduce(0.0) { $0 + Double($1.estimatedDataRate) }
        return Int64(rate / 8 * max(0, end - start))
    }

    open var estimatedOutputFileLengthInBytes: Int64 {
        get async throws { _estimate(try await asset._loadInfo()) }
    }

    open func estimateOutputFileLength(completionHandler handler: @escaping @Sendable (Int64, (any Error)?) -> Void) {
        Task {
            do { handler(try await estimatedOutputFileLengthInBytes, nil) } catch { handler(0, error) }
        }
    }

    @available(*, deprecated, message: "Use estimatedOutputFileLengthInBytes instead")
    open var estimatedOutputFileLength: Int64 { asset._infoNow().map(_estimate) ?? 0 }

    /// The asset's duration in the time range: the file isn't cut at a length here.
    open var estimatedMaximumDuration: CMTime {
        get async throws {
            let (start, end) = _range(try await asset._loadInfo())
            return end.isFinite ? CMTime(seconds: end - start, preferredTimescale: 600) : .indefinite
        }
    }

    open func estimateMaximumDuration(completionHandler handler: @escaping @Sendable (CMTime, (any Error)?) -> Void) {
        Task {
            do { handler(try await estimatedMaximumDuration, nil) } catch { handler(.invalid, error) }
        }
    }

    @available(*, deprecated, message: "Use estimatedMaximumDuration instead")
    open var maxDuration: CMTime {
        guard let info = asset._infoNow() else { return .invalid }
        let (start, end) = _range(info)
        return end.isFinite ? CMTime(seconds: end - start, preferredTimescale: 600) : .indefinite
    }

    /// Not resumable: an export starts over.
    open func configureForResumableExport() async -> ResumptionState {
        .notResumable(failureReason: .unsupportedForPresetOnPlatform)
    }

    // MARK: State

    @available(*, deprecated, message: "Use states(updateInterval:) instead")
    open var status: Status { lock.withLock { _status } }
    @available(*, deprecated, message: "Use the error export(to:as:isolation:) throws instead")
    open var error: (any Error)? { lock.withLock { _error } }
    @available(*, deprecated, message: "Use states(updateInterval:) instead")
    open var progress: Float {
        let (status, token) = lock.withLock { (_status, _token) }
        guard status == .exporting, let services = _AssetLoader.services() else { return lock.withLock { _progress } }
        let now = Float(services.remuxProgress(token: token))
        lock.withLock { _progress = max(_progress, now) }
        return lock.withLock { _progress }
    }

    /// The export's state, every `updateInterval` seconds while it runs (or only on changes with infinity).
    open func states(updateInterval: TimeInterval = .infinity) -> some Sendable & AsyncSequence<State, Never> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<State>.makeStream()
        let current = lock.withLock { () -> Status in
            _stateContinuations[id] = continuation
            return _status
        }
        continuation.yield(current == .exporting ? .exporting(progress: _progressObject()) : current == .waiting ? .waiting : .pending)
        if updateInterval.isFinite, updateInterval > 0 {
            Task { [weak self] in
                while let self, self.lock.withLock({ self._stateContinuations[id] != nil }) {
                    try? await Task.sleep(nanoseconds: UInt64(updateInterval * 1e9))
                    if self.lock.withLock({ self._status == .exporting }) { continuation.yield(.exporting(progress: self._progressObject())) }
                }
            }
        }
        continuation.onTermination = { [weak self] _ in _ = self?.lock.withLock { self?._stateContinuations.removeValue(forKey: id) } }
        return stream
    }

    private func _progressObject() -> Progress {
        let progress = Progress(totalUnitCount: 1000)
        progress.completedUnitCount = Int64(self.progress * 1000)
        return progress
    }

    private func _set(_ status: Status, error: (any Error)? = nil) {
        let continuations = lock.withLock { () -> [AsyncStream<State>.Continuation] in
            _status = status
            if let error { _error = error }
            if status == .completed { _progress = 1 }
            return Array(_stateContinuations.values)
        }
        for c in continuations {
            switch status {
            case .waiting: c.yield(.waiting)
            case .exporting: c.yield(.exporting(progress: _progressObject()))
            case .completed, .failed, .cancelled: c.finish()
            case .unknown: c.yield(.pending)
            }
        }
    }

    // MARK: Exporting

    /// Writes the file; throws when it couldn't.
    public final func export(to url: URL, as fileType: AVFileType, isolation: isolated (any Actor)? = #isolation) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            _start(url: url, fileType: fileType) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    @available(*, deprecated, message: "Use export(to:as:isolation:) instead")
    open func exportAsynchronously(completionHandler handler: @escaping @Sendable () -> Void) {
        guard let url = outputURL, let type = outputFileType else {
            _set(.failed, error: AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "Set outputURL and outputFileType before exporting"]))
            DispatchQueue.global().async(execute: handler)
            return
        }
        _start(url: url, fileType: type) { _ in handler() }
    }

    @available(*, deprecated, message: "Use export(to:as:isolation:) instead")
    open func export() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in exportAsynchronously { continuation.resume() } }
    }

    @available(*, deprecated, message: "Cancel the task running export(to:as:isolation:) instead")
    open func cancelExport() {
        let (status, token) = lock.withLock { () -> (Status, Int64) in
            _cancelled = true
            return (_status, _token)
        }
        if status == .exporting { _AssetLoader.services()?.cancelRemux(token: token) }
    }

    private func _start(url: URL, fileType: AVFileType, done: @escaping @Sendable ((any Error)?) -> Void) {
        let alreadyStarted = lock.withLock { () -> Bool in
            guard _status == .unknown else { return true }
            _status = .waiting
            _token = Self.nextToken
            Self.nextToken += 1
            return false
        }
        guard !alreadyStarted else {
            done(AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "An export session exports once"]))
            return
        }
        _set(.waiting)
        let services = _AssetLoader.services()
        _AssetLoader.queue.async { [self] in
            let error = _run(url: url, fileType: fileType, services: services)
            let cancelled = lock.withLock { _cancelled }
            if cancelled {
                try? FileManager.default.removeItem(at: url)
                _set(.cancelled, error: AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "Cancelled"]))
                done(CancellationError())
            } else if let error {
                _set(.failed, error: error)
                done(error)
            } else {
                _set(.completed)
                done(nil)
            }
        }
    }

    private func _run(url: URL, fileType: AVFileType, services: (any MediaAssetServices)?) -> (any Error)? {
        func failure(_ code: AVError.Code, _ reason: String) -> AVError {
            AVError(code, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed", NSLocalizedFailureReasonErrorKey: reason])
        }
        guard url.isFileURL else { return failure(.exportFailed, "The output must be a file URL") }
        if FileManager.default.fileExists(atPath: url.path) { return failure(.fileAlreadyExists, "A file exists at \(url.path)") }
        // A composition or edited movie exports when it's a trim: one stretch of one file, which is copied.
        let edited = (asset as? AVComposition)?._exportSource ?? (asset as? AVMutableMovie)?._exportSource
        if asset is AVComposition || asset is AVMutableMovie, edited == nil {
            return failure(.operationNotSupportedForAsset, "On Android a composition exports only when it plays one stretch of one file")
        }
        guard let source = edited?.url ?? asset._source else { return failure(.operationNotSupportedForAsset, "Only URL assets export on Android") }
        if videoComposition != nil, presetName != AVAssetExportPresetPassthrough {
            return failure(.invalidVideoComposition, "Exports on Android copy samples, so they can't draw a video composition")
        }
        let info: _AssetInfo
        switch asset._infoNow().map({ Result<_AssetInfo, NSError>.success($0) }) ?? asset._describe() {
        case .success(let value): info = value
        case .failure(let error): return error
        }
        let types = Self._fileTypes(preset: presetName, info: info)
        guard types.contains(fileType) else { return failure(.exportFailed, "\(presetName) doesn't write \(fileType.rawValue) for this asset") }
        guard let services else { return failure(.exportFailed, "Exporting needs Android's MediaMuxer (the AssetBridge helper)") }
        var (start, end) = _range(info)
        if let range = edited?.range {
            start += range.start.seconds
            end = min(range.end.seconds, range.start.seconds + end)
        }
        let token = lock.withLock { _token }
        _set(.exporting)
        if lock.withLock({ _cancelled }) { return nil }
        let container: MediaContainer = fileType == .mobile3GPP ? .threeGPP : .mpeg4
        let audioOnly = presetName == AVAssetExportPresetAppleM4A
        // An edited asset copies the media types of its enabled tracks.
        let kinds = Set(edited == nil ? [AVMediaType.audio, .video] : asset._tracks().filter(\.isEnabled).map(\.mediaType))
        if let reason = services.remux(source: source.absoluteString, headers: asset._headers, destination: url.path, container: container,
                                       start: start, end: end, audio: kinds.contains(.audio), video: !audioOnly && kinds.contains(.video), token: token) {
            try? FileManager.default.removeItem(at: url)
            if reason == "cancelled" { return nil }
            return failure(.exportFailed, reason)
        }
        return nil
    }
}
