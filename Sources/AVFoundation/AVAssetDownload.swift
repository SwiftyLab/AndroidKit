import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CoreMedia
#if canImport(_CryptoExtras)
import Crypto
import _CryptoExtras
#endif

/// What an asset download delegate hears, besides `URLSessionTaskDelegate`'s completion
/// (`urlSession(_:task:didCompleteWithError:)`): where the download goes, its progress and which variants and
/// media selections it takes. Every method has a default that does nothing.
public protocol AVAssetDownloadDelegate: URLSessionTaskDelegate {
    @available(*, deprecated, message: "Use urlSession(_:assetDownloadTask:willDownloadTo:) instead")
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL)
    @available(*, deprecated, message: "Use the task's progress instead")
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange)
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didResolve resolvedMediaSelection: AVMediaSelection)
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL)
    @available(*, deprecated, message: "Use AVAssetDownloadTask instead")
    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, willDownloadTo location: URL)
    @available(*, deprecated, message: "Use AVAssetDownloadTask instead")
    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didCompleteFor mediaSelection: AVMediaSelection)
    @available(*, deprecated, message: "Use AVAssetDownloadTask instead")
    func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange, for mediaSelection: AVMediaSelection)
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadVariants variants: [AVAssetVariant])
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didReceive metricEvent: AVMetricEvent)
}

extension AVAssetDownloadDelegate {
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {}
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                           totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {}
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didResolve resolvedMediaSelection: AVMediaSelection) {}
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {}
    public func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, willDownloadTo location: URL) {}
    public func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didCompleteFor mediaSelection: AVMediaSelection) {}
    public func urlSession(_ session: URLSession, aggregateAssetDownloadTask: AVAggregateAssetDownloadTask, didLoad timeRange: CMTimeRange,
                           totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange, for mediaSelection: AVMediaSelection) {}
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadVariants variants: [AVAssetVariant]) {}
    public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didReceive metricEvent: AVMetricEvent) {}
}

/// A session that downloads assets for offline playback: HTTP Live Streaming streams (one variant's segments,
/// joined into one file, plus the chosen audio and subtitle renditions that have their own playlists) and plain
/// media files. A download is a `.movpkg` folder that `AVURLAsset(url:)` plays.
open class AVAssetDownloadURLSession: URLSession, @unchecked Sendable {
    let _assetDelegate: (any AVAssetDownloadDelegate)?
    let _queue: OperationQueue
    let _transfers: URLSession
    /// How a download fetches a playlist, key or segment. A seam for tests, which fail some requests.
    var _request: @Sendable (_ url: URL, _ headers: [String: String], _ range: (length: Int, offset: Int?)?) async throws -> (Data, URLResponse)
    /// The wait before a dropped request's first retry; each later one waits longer by as much.
    var _retryDelay: Duration = .seconds(1)

    public init(configuration: URLSessionConfiguration, assetDownloadDelegate delegate: (any AVAssetDownloadDelegate)?, delegateQueue: OperationQueue?) {
        _assetDelegate = delegate
        _queue = delegateQueue ?? {
            let queue = OperationQueue()
            queue.maxConcurrentOperationCount = 1
            return queue
        }()
        let transfers = URLSession(configuration: configuration)
        _transfers = transfers
        _request = { url, headers, range in try await _HLSPlaylist.fetch(url, headers: headers, session: transfers, range: range) }
        super.init(configuration: configuration, delegate: nil, delegateQueue: _queue)
    }

    open override var delegate: (any URLSessionDelegate)? { _assetDelegate }

    /// A task that downloads the asset to a URL of the app's choosing.
    @available(*, deprecated, message: "Use makeAssetDownloadTask(downloadConfiguration:) instead")
    open func makeAssetDownloadTask(asset URLAsset: AVURLAsset, destinationURL: URL, options: [String: Any]? = nil) -> AVAssetDownloadTask? {
        AVAssetDownloadTask(session: self, asset: URLAsset, title: nil, artwork: nil, destination: destinationURL, options: options, configuration: nil)
    }

    @available(*, deprecated, message: "Use makeAssetDownloadTask(downloadConfiguration:) instead")
    open func makeAssetDownloadTask(asset URLAsset: AVURLAsset, assetTitle title: String, assetArtworkData artworkData: Data?,
                                    options: [String: Any]? = nil) -> AVAssetDownloadTask? {
        AVAssetDownloadTask(session: self, asset: URLAsset, title: title, artwork: artworkData, destination: nil, options: options, configuration: nil)
    }

    @available(*, deprecated, message: "Use makeAssetDownloadTask(downloadConfiguration:) instead")
    open func aggregateAssetDownloadTask(with URLAsset: AVURLAsset, mediaSelections: [AVMediaSelection], assetTitle title: String,
                                         assetArtworkData artworkData: Data?, options: [String: Any]? = nil) -> AVAggregateAssetDownloadTask? {
        AVAggregateAssetDownloadTask(session: self, asset: URLAsset, mediaSelections: mediaSelections, title: title, artwork: artworkData, options: options)
    }

    open func makeAssetDownloadTask(downloadConfiguration: AVAssetDownloadConfiguration) -> AVAssetDownloadTask {
        AVAssetDownloadTask(session: self, asset: downloadConfiguration._asset, title: downloadConfiguration._title,
                            artwork: downloadConfiguration.artworkData, destination: nil, options: nil, configuration: downloadConfiguration)
    }

    func _deliver(_ block: @escaping @Sendable () -> Void) { _queue.addOperation(block) }
}

/// Settings of a download made with `makeAssetDownloadTask(downloadConfiguration:)`.
open class AVAssetDownloadConfiguration: NSObject, @unchecked Sendable {
    let _asset: AVURLAsset
    let _title: String
    let _primary = AVAssetDownloadContentConfiguration()
    var _interstitialCriteria: [String: [AVPlayerMediaSelectionCriteria]] = [:]

    public init(asset: AVURLAsset, title: String) {
        _asset = asset
        _title = title
        super.init()
    }

    open var artworkData: Data?
    open var primaryContentConfiguration: AVAssetDownloadContentConfiguration { _primary }
    /// More media selections to download alongside the primary content's.
    open var auxiliaryContentConfigurations: [AVAssetDownloadContentConfiguration] = []
    open var optimizesAuxiliaryContentConfigurations = true
    /// Kept for the API: streams here have no interstitial assets to download.
    open var downloadsInterstitialAssets = false

    open func setInterstitialMediaSelectionCriteria(_ criteria: [AVPlayerMediaSelectionCriteria], forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) {
        _interstitialCriteria[mediaCharacteristic.rawValue] = criteria
    }
}

/// The variants and media selections to download.
open class AVAssetDownloadContentConfiguration: NSObject, NSCopying, @unchecked Sendable {
    /// Which variants may be downloaded; the one with the highest bit rate of those that pass every qualifier is.
    open var variantQualifiers: [AVAssetVariantQualifier] = []
    /// The options to download; the asset's preferred selection when empty.
    open var mediaSelections: [AVMediaSelection] = []

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVAssetDownloadContentConfiguration()
        copy.variantQualifiers = variantQualifiers
        copy.mediaSelections = mediaSelections
        return copy
    }
}

/// Downloads one asset. It runs once `resume()` is called, can be suspended between segments and cancelled; it
/// doesn't carry on after the app exits.
open class AVAssetDownloadTask: URLSessionTask, @unchecked Sendable {
    let _session: AVAssetDownloadURLSession
    let _asset: AVURLAsset
    let _title: String?
    let _artwork: Data?
    let _destination: URL?
    let _options: [String: Any]?
    let _configuration: AVAssetDownloadConfiguration?
    private let lock = NSLock()
    private var _state: URLSessionTask.State = .suspended
    private var _started = false
    private var _cancelled = false
    private var _error: (any Error)?
    private var _loaded: [CMTimeRange] = []
    private let _resumeGate = DispatchSemaphore(value: 0)
    private var _waitingToResume = false
    private let _identifier: Int
    nonisolated(unsafe) private static var nextIdentifier = 1
    private let _progress = Progress(totalUnitCount: 100)
    var _location: URL?
    /// The aggregate task this one downloads for, which its delegate hears about instead.
    weak var _aggregate: AVAggregateAssetDownloadTask?

    init(session: AVAssetDownloadURLSession, asset: AVURLAsset, title: String?, artwork: Data?, destination: URL?, options: [String: Any]?,
         configuration: AVAssetDownloadConfiguration?) {
        _session = session
        _asset = asset
        _title = title
        _artwork = artwork
        _destination = destination
        _options = options
        _configuration = configuration
        _identifier = Self.lockedNextIdentifier()
        super.init()
    }

    private static let identifierLock = NSLock()
    private static func lockedNextIdentifier() -> Int {
        identifierLock.withLock {
            defer { nextIdentifier += 1 }
            return nextIdentifier
        }
    }

    open var urlAsset: AVURLAsset { _asset }
    @available(*, deprecated, message: "Use the location urlSession(_:assetDownloadTask:willDownloadTo:) gives instead")
    open var destinationURL: URL { lock.withLock { _location } ?? _destination ?? _AssetDownloadPackage.newLocation(title: _title) }
    @available(*, deprecated, message: "Use makeAssetDownloadTask(downloadConfiguration:) instead")
    open var options: [String: Any]? { _options }
    @available(*, deprecated, message: "Use the task's progress instead")
    open var loadedTimeRanges: [NSValue] { lock.withLock { _loaded.map { NSValue(timeRange: $0) } } }

    open override var taskIdentifier: Int { _identifier }
    open override var originalRequest: URLRequest? { URLRequest(url: _asset.url) }
    open override var currentRequest: URLRequest? {
        get { URLRequest(url: _asset.url) }
        set {}
    }
    open override var state: URLSessionTask.State {
        get { lock.withLock { _state } }
        set { lock.withLock { _state = newValue } }
    }
    open override var error: (any Error)? { lock.withLock { _error } }
    open override var progress: Progress { _progress }

    open override func resume() {
        let action: Int = lock.withLock {
            guard !_cancelled, _state != .completed else { return 0 }
            _state = .running
            if !_started { _started = true; return 1 }
            if _waitingToResume { _waitingToResume = false; return 2 }
            return 0
        }
        if action == 1 { Task.detached { [self] in await _run() } }
        if action == 2 { _resumeGate.signal() }
    }

    open override func suspend() {
        lock.withLock { if _state == .running { _state = .suspended } }
    }

    open override func cancel() {
        let wake: Bool = lock.withLock {
            guard _state != .completed else { return false }
            _cancelled = true
            _state = .canceling
            defer { _waitingToResume = false }
            return _waitingToResume
        }
        if wake { _resumeGate.signal() }
        if lock.withLock({ !_started }) {
            _finish(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [NSLocalizedDescriptionKey: "cancelled"]))
        }
    }

    /// Waits while the task is suspended; false once it's cancelled.
    /// Fetches what the download needs. As iOS's downloads ride out a short loss of the network, a request whose
    /// connection drops, times out or can't be made is tried twice more, a second and then two seconds later.
    private func _fetch(_ url: URL, headers: [String: String], range: (length: Int, offset: Int?)? = nil) async throws -> (Data, URLResponse) {
        var attempt = 0
        while true {
            do {
                return try await _session._request(url, headers, range)
            } catch where attempt < 2 && Self._isTransient(error) && !lock.withLock({ _cancelled }) {
                attempt += 1
                try? await Task.sleep(for: _session._retryDelay * attempt)
            }
        }
    }

    /// Whether a request failed because of the network rather than the server or the request.
    static func _isTransient(_ error: any Error) -> Bool {
        let error = error as NSError
        switch error.domain {
        case NSURLErrorDomain:
            return [NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut, NSURLErrorCannotConnectToHost,
                    NSURLErrorNotConnectedToInternet, NSURLErrorDNSLookupFailed].contains(error.code)
        case NSPOSIXErrorDomain:
            return [Int(ECONNABORTED), Int(ECONNRESET), Int(ETIMEDOUT), Int(ENETDOWN), Int(ENETUNREACH)].contains(error.code)
        default:
            return false
        }
    }

    private func _checkpoint() -> Bool {
        let wait: Bool = lock.withLock {
            if _cancelled { return false }
            if _state == .suspended { _waitingToResume = true; return true }
            return false
        }
        if wait { _resumeGate.wait() }
        return lock.withLock { !_cancelled }
    }

    private var _delegate: (any AVAssetDownloadDelegate)? { _session._assetDelegate }

    /// Sets the progress and announces it: Android's `Progress` doesn't announce its own changes, so observations
    /// of `fractionCompleted` (or the unit counts) hear of them from here.
    private func _setProgress(completed: Int64, total: Int64? = nil) {
        let oldFraction = _progress.fractionCompleted, oldCompleted = _progress.completedUnitCount, oldTotal = _progress.totalUnitCount
        if let total { _progress.totalUnitCount = total }
        _progress.completedUnitCount = completed
        if let total, total != oldTotal { KeyValueObservers.didChange(_progress, key: "totalUnitCount", from: oldTotal, to: total) }
        if completed != oldCompleted { KeyValueObservers.didChange(_progress, key: "completedUnitCount", from: oldCompleted, to: completed) }
        let fraction = _progress.fractionCompleted
        if fraction != oldFraction { KeyValueObservers.didChange(_progress, key: "fractionCompleted", from: oldFraction, to: fraction) }
    }

    func _finish(_ failure: (any Error)?) {
        let first: Bool = lock.withLock {
            guard _state != .completed else { return false }
            _state = .completed
            _error = failure
            return true
        }
        guard first else { return }
        let session = _session
        let aggregate = _aggregate
        _session._deliver { [self] in
            if let aggregate {
                if failure == nil { for selection in aggregate._selections { _delegate?.urlSession(session, aggregateAssetDownloadTask: aggregate, didCompleteFor: selection) } }
                _delegate?.urlSession(session, task: aggregate, didCompleteWithError: failure)
                return
            }
            if failure == nil, let location = lock.withLock({ _location }) {
                (_delegate as (any AVAssetDownloadDelegate)?)?.urlSession(session, assetDownloadTask: self, didFinishDownloadingTo: location)
            }
            _delegate?.urlSession(session, task: self, didCompleteWithError: failure)
        }
    }

    /// The variant to download: the highest peak bit rate of those that pass the qualifiers and the options' minimums.
    func _chooseVariant(_ playlist: _HLSPlaylist) -> _HLSPlaylist.Variant? {
        let candidates = playlist.variants.filter { !$0.isIFrameOnly }
        let wrapped = candidates.map { AVAssetVariant($0, playlist: playlist) }
        if let configuration = _configuration, !configuration._primary.variantQualifiers.isEmpty {
            let accepted = wrapped.filter { v in configuration._primary.variantQualifiers.allSatisfy { $0._accepts(v) } }
            return accepted.max { $0._variant.bandwidth < $1._variant.bandwidth }?._variant
        }
        var pool = candidates
        if let minimum = (_options?[AVAssetDownloadTaskMinimumRequiredMediaBitrateKey] as? NSNumber)?.doubleValue {
            let enough = pool.filter { $0.bandwidth >= minimum }
            // The lowest bit rate that's still enough, as iOS picks.
            return enough.min { $0.bandwidth < $1.bandwidth } ?? pool.max { $0.bandwidth < $1.bandwidth }
        }
        if let size = (_options?[AVAssetDownloadTaskMinimumRequiredPresentationSizeKey] as? NSValue)?.cgSizeValue {
            let enough = pool.filter { ($0.resolution?.width ?? 0) >= size.width && ($0.resolution?.height ?? 0) >= size.height }
            if !enough.isEmpty { pool = enough }
            return pool.min { $0.bandwidth < $1.bandwidth }
        }
        return pool.max { $0.bandwidth < $1.bandwidth }
    }

    private func _selections(_ asset: AVURLAsset) -> [AVMediaSelection] {
        if let configuration = _configuration {
            let all = [configuration._primary] + configuration.auxiliaryContentConfigurations
            let chosen = all.flatMap(\.mediaSelections)
            return chosen.isEmpty ? [asset._preferredSelection()] : chosen
        }
        if let selection = _options?[AVAssetDownloadTaskMediaSelectionKey] as? AVMediaSelection { return [selection] }
        return [asset._preferredSelection()]
    }

    func _run() async {
        let location = _destination ?? _AssetDownloadPackage.newLocation(title: _title ?? _configuration?._title)
        lock.withLock { _location = location }
        let session = _session
        let aggregate = _aggregate
        _session._deliver { [self] in
            if let aggregate {
                _delegate?.urlSession(session, aggregateAssetDownloadTask: aggregate, willDownloadTo: location)
            } else {
                _delegate?.urlSession(session, assetDownloadTask: self, willDownloadTo: location)
            }
        }
        do {
            try FileManager.default.createDirectory(at: location, withIntermediateDirectories: true)
            var manifest = _AssetDownloadPackage.Manifest(source: _asset.url.absoluteString, title: _title ?? _configuration?._title)
            manifest.artwork = _artwork.map { _ in "artwork.dat" }
            if let artwork = _artwork { try artwork.write(to: location.appendingPathComponent("artwork.dat")) }
            let headers = _asset._headers
            let (data, response) = try await _fetch(_asset.url, headers: headers)
            let base = response.url ?? _asset.url
            if let playlist = _HLSPlaylist(data: data, baseURL: base) {
                var media = playlist
                if playlist.isMultivariant {
                    await _asset._loadStreamPlaylist()
                    guard let variant = _chooseVariant(playlist) else {
                        throw AVError(.noCompatibleAlternatesForExternalDisplay, userInfo: [NSLocalizedDescriptionKey: "No variant of the stream matches the download's qualifiers"])
                    }
                    let wrapped = AVAssetVariant(variant, playlist: playlist)
                    _session._deliver { [self] in _delegate?.urlSession(session, assetDownloadTask: self, willDownloadVariants: [wrapped]) }
                    manifest.variant = variant.uri.absoluteString
                    let (mediaData, mediaResponse) = try await _fetch(variant.uri, headers: headers)
                    guard let parsed = _HLSPlaylist(data: mediaData, baseURL: mediaResponse.url ?? variant.uri) else {
                        throw AVError(.fileFormatNotRecognized)
                    }
                    media = parsed
                    // Renditions with their own playlists, for the chosen options.
                    let selections = _selections(_asset)
                    let groups = _asset._selectionGroups()
                    var renditions: [_HLSPlaylist.Rendition] = []
                    for selection in selections {
                        for group in groups {
                            guard let option = selection.selectedMediaOption(in: group), let key = option._rendition,
                                  let rendition = playlist.renditions.first(where: { _HLSPlaylist.renditionKey($0) == key && $0.uri != nil }),
                                  !renditions.contains(where: { $0.uri == rendition.uri }) else { continue }
                            renditions.append(rendition)
                        }
                    }
                    for (index, rendition) in renditions.enumerated() {
                        guard _checkpoint(), let uri = rendition.uri else { break }
                        let (rData, rResponse) = try await _fetch(uri, headers: headers)
                        guard let rPlaylist = _HLSPlaylist(data: rData, baseURL: rResponse.url ?? uri) else { continue }
                        let ext = rendition.type == "AUDIO" ? _AssetDownloadPackage.mediaExtension(rPlaylist) : "vtt"
                        let name = "rendition-\(index).\(ext)"
                        try await _downloadSegments(rPlaylist, to: location.appendingPathComponent(name), headers: headers, reportsProgress: false)
                        manifest.renditions.append(.init(file: name, type: rendition.type, name: rendition.name, language: rendition.language))
                    }
                    if let resolved = selections.first {
                        _session._deliver { [self] in _delegate?.urlSession(session, assetDownloadTask: self, didResolve: resolved) }
                    }
                }
                guard media.hasEndList || media.playlistType == "VOD" else {
                    throw AVError(.operationNotSupportedForAsset, userInfo: [NSLocalizedDescriptionKey: "A live stream can't be downloaded"])
                }
                let name = "media.\(_AssetDownloadPackage.mediaExtension(media))"
                try await _downloadSegments(media, to: location.appendingPathComponent(name), headers: headers, reportsProgress: true)
                manifest.media = name
                manifest.duration = media.duration
            } else {
                // A plain file: the first request's body is the whole of it.
                let ext = _asset.url.pathExtension.isEmpty ? "mp4" : _asset.url.pathExtension
                let name = "media.\(ext)"
                try data.write(to: location.appendingPathComponent(name))
                manifest.media = name
                _setProgress(completed: 1, total: 1)
            }
            guard _checkpoint() else { throw NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [NSLocalizedDescriptionKey: "cancelled"]) }
            try manifest.write(to: location)
            _finish(nil)
        } catch {
            _finish(error)
        }
    }

    /// Fetches a media playlist's segments (decrypting AES-128 ones) into one file: MPEG-2 transport stream segments
    /// join as they are, fragmented MP4 segments after their initialization section.
    private func _downloadSegments(_ playlist: _HLSPlaylist, to file: URL, headers: [String: String], reportsProgress: Bool) async throws {
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        var keys: [URL: Data] = [:]
        var lastMap: URL?
        let total = playlist.duration
        var loaded = 0.0
        if reportsProgress { _setProgress(completed: 0, total: Int64(max(1, playlist.segments.count))) }
        for (index, segment) in playlist.segments.enumerated() {
            guard _checkpoint() else { throw NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [NSLocalizedDescriptionKey: "cancelled"]) }
            if let map = segment.map, map != lastMap {
                let (initData, _) = try await _fetch(map, headers: headers, range: segment.mapByteRange)
                try handle.write(contentsOf: initData)
                lastMap = map
            }
            var (body, _) = try await _fetch(segment.uri, headers: headers, range: segment.byteRange)
            if let key = segment.key {
                guard key.method == "AES-128", key.format == nil || key.format == "identity", let keyURL = key.uri else {
                    throw AVError(.contentIsProtected, userInfo: [NSLocalizedDescriptionKey: "The stream's \(key.method) encryption can't be downloaded on Android"])
                }
                if keys[keyURL] == nil { keys[keyURL] = try await _fetch(keyURL, headers: headers).0 }
                body = try _AssetDownloadPackage.decrypt(body, key: keys[keyURL]!, iv: key.iv ?? _AssetDownloadPackage.sequenceIV(segment.sequence))
            }
            try handle.write(contentsOf: body)
            guard reportsProgress else { continue }
            let start = CMTime(seconds: loaded, preferredTimescale: 1000)
            loaded += segment.duration
            let range = CMTimeRange(start: start, duration: CMTime(seconds: segment.duration, preferredTimescale: 1000))
            let all: [NSValue] = lock.withLock {
                _loaded = [CMTimeRange(start: .zero, duration: CMTime(seconds: loaded, preferredTimescale: 1000))]
                return _loaded.map { NSValue(timeRange: $0) }
            }
            _setProgress(completed: Int64(index + 1))
            let expected = CMTimeRange(start: .zero, duration: CMTime(seconds: total, preferredTimescale: 1000))
            let session = _session
            let aggregate = _aggregate
            _session._deliver { [self] in
                if let aggregate {
                    let selection = aggregate._selections.first ?? _asset._preferredSelection()
                    _delegate?.urlSession(session, aggregateAssetDownloadTask: aggregate, didLoad: range, totalTimeRangesLoaded: all,
                                          timeRangeExpectedToLoad: expected, for: selection)
                } else {
                    (_delegate as (any AVAssetDownloadDelegate)?)?.urlSession(session, assetDownloadTask: self, didLoad: range, totalTimeRangesLoaded: all,
                                                                              timeRangeExpectedToLoad: expected)
                }
            }
        }
    }
}

/// Downloads several media selections of an asset into one package.
@available(*, deprecated, message: "Use AVAssetDownloadTask instead")
open class AVAggregateAssetDownloadTask: URLSessionTask, @unchecked Sendable {
    let _inner: AVAssetDownloadTask
    let _selections: [AVMediaSelection]

    init(session: AVAssetDownloadURLSession, asset: AVURLAsset, mediaSelections: [AVMediaSelection], title: String, artwork: Data?, options: [String: Any]?) {
        var merged = options ?? [:]
        merged[AVAssetDownloadTaskMediaSelectionKey] = mediaSelections.first
        let configuration = AVAssetDownloadConfiguration(asset: asset, title: title)
        configuration.primaryContentConfiguration.mediaSelections = mediaSelections
        _inner = AVAssetDownloadTask(session: session, asset: asset, title: title, artwork: artwork, destination: nil, options: merged,
                                     configuration: configuration)
        _selections = mediaSelections
        super.init()
        _inner._aggregate = self
    }

    open var urlAsset: AVURLAsset { _inner.urlAsset }
    open override var taskIdentifier: Int { _inner.taskIdentifier }
    open override var state: URLSessionTask.State {
        get { _inner.state }
        set {}
    }
    open override var error: (any Error)? { _inner.error }
    open override var progress: Progress { _inner.progress }
    open override func resume() { _inner.resume() }
    open override func suspend() { _inner.suspend() }
    open override func cancel() { _inner.cancel() }
}

/// Where downloads go and how a downloaded package is read back.
enum _AssetDownloadPackage {
    struct Manifest: Codable {
        struct Rendition: Codable {
            var file: String
            var type: String
            var name: String
            var language: String?
        }

        var source: String
        var title: String?
        var media: String?
        var variant: String?
        var duration: Double?
        var artwork: String?
        var renditions: [Rendition] = []

        static let fileName = "AndroidKitDownload.json"

        func write(to package: URL) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(self).write(to: package.appendingPathComponent(Self.fileName), options: .atomic)
        }

        static func read(_ package: URL) -> Manifest? {
            guard let data = try? Data(contentsOf: package.appendingPathComponent(fileName)) else { return nil }
            return try? JSONDecoder().decode(Manifest.self, from: data)
        }
    }

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("AVAssetDownloads", isDirectory: true)
    }

    static func newLocation(title: String?) -> URL {
        let allowed = (title ?? "Asset").unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" }
        let name = String(allowed.prefix(48))
        return root.appendingPathComponent("\(name.isEmpty ? "Asset" : name)_\(UUID().uuidString.prefix(8)).movpkg", isDirectory: true)
    }

    /// The file a downloaded package plays: its media file; other URLs are themselves.
    static func playableURL(for url: URL) -> URL {
        guard url.isFileURL, let manifest = Manifest.read(url), let media = manifest.media else { return url }
        return url.appendingPathComponent(media)
    }

    static func mediaExtension(_ playlist: _HLSPlaylist) -> String {
        if playlist.segments.contains(where: { $0.map != nil }) { return "mp4" }
        let ext = playlist.segments.first?.uri.pathExtension.lowercased() ?? ""
        switch ext {
        case "aac", "mp3", "ac3", "ec3", "vtt", "webvtt": return ext == "webvtt" ? "vtt" : ext
        case "m4s", "mp4", "m4a", "m4v", "cmfv", "cmfa": return "mp4"
        default: return "ts"
        }
    }

    static func sequenceIV(_ sequence: Int) -> Data {
        var iv = Data(count: 16)
        var value = UInt64(max(0, sequence)).bigEndian
        withUnsafeBytes(of: &value) { iv.replaceSubrange(8..<16, with: $0) }
        return iv
    }

    static func decrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
        #if canImport(_CryptoExtras)
        return try AES._CBC.decrypt(data, using: SymmetricKey(data: key), iv: AES._CBC.IV(ivBytes: iv))
        #else
        throw AVError(.contentIsProtected)
        #endif
    }
}

// MARK: Downloaded assets

/// What a downloaded asset has on disk.
open class AVAssetCache: NSObject, @unchecked Sendable {
    let _manifest: _AssetDownloadPackage.Manifest
    let _package: URL

    init(manifest: _AssetDownloadPackage.Manifest, package: URL) {
        _manifest = manifest
        _package = package
        super.init()
    }

    /// Whether the package's media is all there.
    open var isPlayableOffline: Bool {
        guard let media = _manifest.media else { return false }
        return FileManager.default.fileExists(atPath: _package.appendingPathComponent(media).path)
    }

    /// The options of the group whose renditions were downloaded.
    open func mediaSelectionOptions(in mediaSelectionGroup: AVMediaSelectionGroup) -> [AVMediaSelectionOption] {
        mediaSelectionGroup._options.filter { option in
            _manifest.renditions.contains { $0.name == option._name || (option._rendition?.contains("|\($0.name)") ?? false) }
        }
    }

    open func mediaPresentationLanguages(for mediaSelectionGroup: AVMediaSelectionGroup) -> [String] {
        mediaSelectionOptions(in: mediaSelectionGroup).compactMap(\.extendedLanguageTag)
    }

    /// Empty: no asset here has custom media presentation settings.
    open func mediaPresentationSettings(for mediaSelectionGroup: AVMediaSelectionGroup) -> [AVMediaPresentationSelector: [AVMediaPresentationSetting]] { [:] }
}

extension AVURLAsset {
    /// What's downloaded of the asset, for an asset of a downloaded package (nil otherwise).
    public var assetCache: AVAssetCache? {
        guard url.isFileURL, let manifest = _AssetDownloadPackage.Manifest.read(url) else { return nil }
        return AVAssetCache(manifest: manifest, package: url)
    }
}

/// When downloaded packages may be removed: `AVAssetDownloadStorageManager` removes a package once its policy's
/// expiration date has passed (checked when the app first asks for the shared manager).
open class AVAssetDownloadStorageManagementPolicy: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _priority: AVAssetDownloadedAssetEvictionPriority = .default
    var _expirationDate: Date = .distantFuture

    open var priority: AVAssetDownloadedAssetEvictionPriority { _priority }
    open var expirationDate: Date { _expirationDate }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVAssetDownloadStorageManagementPolicy()
        copy._priority = _priority
        copy._expirationDate = _expirationDate
        return copy
    }

    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableAssetDownloadStorageManagementPolicy()
        copy._priority = _priority
        copy._expirationDate = _expirationDate
        return copy
    }
}

open class AVMutableAssetDownloadStorageManagementPolicy: AVAssetDownloadStorageManagementPolicy, @unchecked Sendable {
    open override var priority: AVAssetDownloadedAssetEvictionPriority {
        get { _priority }
        set { _priority = newValue }
    }

    open override var expirationDate: Date {
        get { _expirationDate }
        set { _expirationDate = newValue }
    }
}

/// Keeps downloaded packages' storage policies, in `UserDefaults`.
open class AVAssetDownloadStorageManager: NSObject, @unchecked Sendable {
    private static let key = "AndroidKit.AVAssetDownloadStorageManager.policies"
    nonisolated(unsafe) private static let instance: AVAssetDownloadStorageManager = {
        let manager = AVAssetDownloadStorageManager()
        manager._removeExpired()
        return manager
    }()
    private let lock = NSLock()

    open class func shared() -> AVAssetDownloadStorageManager { instance }

    private func _policies() -> [String: [String: Any]] { UserDefaults.standard.dictionary(forKey: Self.key) as? [String: [String: Any]] ?? [:] }

    open func setStorageManagementPolicy(_ storageManagementPolicy: AVAssetDownloadStorageManagementPolicy, for downloadStorageURL: URL) {
        lock.withLock {
            var all = _policies()
            all[downloadStorageURL.standardizedFileURL.path] = [
                "priority": storageManagementPolicy.priority.rawValue,
                "expiration": storageManagementPolicy.expirationDate.timeIntervalSince1970,
            ]
            UserDefaults.standard.set(all, forKey: Self.key)
        }
    }

    open func storageManagementPolicy(for downloadStorageURL: URL) -> AVAssetDownloadStorageManagementPolicy? {
        lock.withLock {
            guard let entry = _policies()[downloadStorageURL.standardizedFileURL.path] else { return nil }
            let policy = AVAssetDownloadStorageManagementPolicy()
            policy._priority = AVAssetDownloadedAssetEvictionPriority(rawValue: entry["priority"] as? String ?? AVAssetDownloadedAssetEvictionPriority.default.rawValue)
            policy._expirationDate = Date(timeIntervalSince1970: (entry["expiration"] as? Double) ?? Date.distantFuture.timeIntervalSince1970)
            return policy
        }
    }

    func _removeExpired() {
        lock.withLock {
            var all = _policies()
            let now = Date().timeIntervalSince1970
            for (path, entry) in all where ((entry["expiration"] as? Double) ?? .infinity) < now {
                try? FileManager.default.removeItem(atPath: path)
                all[path] = nil
            }
            UserDefaults.standard.set(all, forKey: Self.key)
        }
    }
}
