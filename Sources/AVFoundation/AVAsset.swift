import Foundation
import CoreGraphics
import CoreMedia
import UniformTypeIdentifiers
import UIKitPlatform

/// Options for `AVURLAsset(url:options:)`.
public let AVURLAssetPreferPreciseDurationAndTimingKey = "AVURLAssetPreferPreciseDurationAndTimingKey"
/// HTTP headers for the asset's requests, as a `[String: String]` (iOS doesn't document it, but players take it).
public let AVURLAssetHTTPHeaderFieldsKey = "AVURLAssetHTTPHeaderFieldsKey"

/// Timed media: its duration, tracks and metadata, which `load(_:)` reads from the file. MP4, M4A, M4V, MOV and 3GP
/// files are read in Swift; other formats and remote or `content` URLs go through Android's `MediaExtractor` and
/// `MediaMetadataRetriever`. The deprecated synchronous properties read a local file when asked; for a remote
/// asset they answer from what's loaded or what a player has learned.
open class AVAsset: NSObject, NSCopying, AVAsynchronousKeyValueLoading, _AsyncValueStoring, @unchecked Sendable {
    let _asyncValues = _AsyncValues()
    /// The media's URL, for `AVAsset(url:)` and `AVURLAsset`.
    let _source: URL?
    let _options: [String: Any]
    private let lock = NSLock()
    private var _info: Result<_AssetInfo, NSError>?
    private var _waiting: [(Result<_AssetInfo, NSError>) -> Void] = []
    private var _loading = false
    private var _trackObjects: [AVAssetTrack]?
    private var _learnedDuration: CMTime = .indefinite
    private var _naturalSize: CGSize = .zero
    /// A stream's multivariant playlist, once fetched (nil inside when the URL isn't one).
    let _playlist = _AssetCache<_HLSPlaylist?>()

    public override init() {
        _source = nil
        _options = [:]
        super.init()
    }

    init(_source source: URL?, options: [String: Any]?) {
        // A downloaded package (`AVAssetDownloadTask`) plays its media file.
        _source = source.map(_AssetDownloadPackage.playableURL(for:))
        _options = options ?? [:]
        super.init()
        if source != nil, MediaPlatform.isMainQueue { _ = _AssetLoader.services() }
    }

    /// An asset of the media at the URL (as iOS's, which makes an `AVURLAsset`).
    public convenience init(url: URL) {
        self.init(_source: url, options: nil)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    // MARK: Loading

    /// The HTTP headers the player and the inspection send (`AVURLAssetHTTPHeaderFieldsKey`).
    var _headers: [String: String] { _options[AVURLAssetHTTPHeaderFieldsKey] as? [String: String] ?? [:] }

    /// How the description is read; compositions build theirs.
    func _describe() -> Result<_AssetInfo, NSError> {
        guard let url = _source else {
            var empty = _AssetInfo()
            empty.duration = .zero
            empty.isLocal = true
            return .success(empty)
        }
        return _AssetLoader.describe(url: url, headers: _headers)
    }

    /// Forgets the description, for compositions that change.
    func _invalidateInfo() {
        lock.withLock {
            guard !_loading else { return }
            _info = nil
            _trackObjects = nil
        }
    }

    /// Reads the description once, off the calling thread, and calls back with it.
    func _requestInfo(_ done: @escaping (Result<_AssetInfo, NSError>) -> Void) {
        enum Action { case now(Result<_AssetInfo, NSError>), wait, start }
        let action: Action = lock.withLock {
            if let info = _info { return .now(info) }
            _waiting.append(done)
            if _loading { return .wait }
            _loading = true
            return .start
        }
        switch action {
        case .now(let info): done(info)
        case .wait: break
        case .start: _AssetLoader.queue.async { [self] in _store(_describe()) }
        }
    }

    private func _store(_ result: Result<_AssetInfo, NSError>) {
        let waiting: [(Result<_AssetInfo, NSError>) -> Void] = lock.withLock {
            _info = result
            _loading = false
            defer { _waiting = [] }
            return _waiting
        }
        for w in waiting { w(result) }
    }

    func _loadInfo() async throws -> _AssetInfo {
        if let info = lock.withLock({ _info }) { return try info.get() }
        return try await withCheckedThrowingContinuation { continuation in
            _requestInfo { continuation.resume(with: $0.mapError { $0 as any Error }) }
        }
    }

    /// The description if it's loaded, or (for a local file, which reads quickly) read now; nil for a remote asset
    /// that hasn't loaded.
    func _infoNow() -> _AssetInfo? {
        if let info = lock.withLock({ _info }) { return try? info.get() }
        let local = _source.map { $0.isFileURL } ?? true
        guard local else { return nil }
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: Result<_AssetInfo, NSError>?
        _requestInfo {
            result = $0
            semaphore.signal()
        }
        semaphore.wait()
        return try? result?.get()
    }

    /// The asset's tracks, made once from its description.
    func _tracks() -> [AVAssetTrack] {
        if let made = lock.withLock({ _trackObjects }) { return made }
        guard let info = _infoNow() else { return [] }
        let made = _makeTracks(info)
        return lock.withLock {
            if let existing = _trackObjects { return existing }
            _trackObjects = made
            return made
        }
    }

    func _makeTracks(_ info: _AssetInfo) -> [AVAssetTrack] { info.tracks.map { AVAssetTrack(asset: self, info: $0) } }

    func _trackGroups() -> [AVAssetTrackGroup] { [] }

    func _selectionCharacteristics() -> [AVMediaCharacteristic] { _selectionCharacteristicsFromGroups() }

    func _commonMetadata() -> [AVMetadataItem] { (_infoNow()?.metadata ?? []).compactMap { $0._asCommon() } }

    func _creationDateItem() -> AVMetadataItem? {
        let info = _infoNow()
        if let item = info?.metadata.first(where: { $0.commonKey == .commonKeyCreationDate }) { return item._asCommon() }
        guard let date = info?.creationDate else { return nil }
        return AVMetadataItem(_common: .commonKeyCreationDate, value: date as NSDate)
    }

    func _lyrics() -> String? {
        _infoNow()?.metadata.first { $0.identifier == .iTunesMetadataLyrics }?.stringValue
    }

    @available(*, deprecated, message: "Use status(of:) instead")
    open func statusOfValue(forKey key: String, error outError: UnsafeMutablePointer<NSError?>?) -> AVKeyValueStatus {
        lock.withLock {
            switch _info {
            case .success?: return .loaded
            case .failure(let error)?:
                outError?.pointee = error
                return .failed
            case nil: return _loading ? .loading : .unknown
            }
        }
    }

    /// Reads the asset's description, then calls the handler on a background queue.
    @available(*, deprecated, message: "Use load(_:) instead")
    open func loadValuesAsynchronously(forKeys keys: [String], completionHandler handler: (@Sendable () -> Void)? = nil) {
        _requestInfo { _ in
            guard let handler else { return }
            DispatchQueue.global().async(execute: handler)
        }
    }

    /// Stops reporting loads as under way; a read already started still finishes.
    open func cancelLoading() { _asyncValues.cancel() }

    // MARK: Tracks

    @_disfavoredOverload
    open func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVAssetTrack] {
        _ = try await _loadInfo()
        return _tracks().filter { $0.mediaType == mediaType }
    }

    @_disfavoredOverload
    open func loadTracks(withMediaType mediaType: AVMediaType, completionHandler: @escaping @Sendable ([AVAssetTrack]?, (any Error)?) -> Void) {
        Self._complete({ try await self.loadTracks(withMediaType: mediaType) }, completionHandler)
    }

    @_disfavoredOverload
    open func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVAssetTrack] {
        _ = try await _loadInfo()
        return _tracks().filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    @_disfavoredOverload
    open func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                         completionHandler: @escaping @Sendable ([AVAssetTrack]?, (any Error)?) -> Void) {
        Self._complete({ try await self.loadTracks(withMediaCharacteristic: mediaCharacteristic) }, completionHandler)
    }

    open func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVAssetTrack? {
        _ = try await _loadInfo()
        return _tracks().first { $0.trackID == trackID }
    }

    open func loadTrack(withTrackID trackID: Int32, completionHandler: @escaping @Sendable (AVAssetTrack?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await loadTrack(withTrackID: trackID), nil) } catch { completionHandler(nil, error) }
        }
    }

    open func loadMetadata(for format: AVMetadataFormat) async throws -> [AVMetadataItem] {
        try await _loadInfo().metadata.filter { $0._format == format }
    }

    open func loadMetadata(for format: AVMetadataFormat, completionHandler: @escaping @Sendable ([AVMetadataItem]?, (any Error)?) -> Void) {
        Self._complete({ try await self.loadMetadata(for: format) }, completionHandler)
    }

    /// None: chapter tracks aren't read.
    open func loadChapterMetadataGroups(withTitleLocale locale: Locale,
                                        containingItemsWithCommonKeys commonKeys: [AVMetadataKey] = []) async throws -> [AVTimedMetadataGroup] {
        _ = try await _loadInfo()
        return []
    }

    /// None: chapter tracks aren't read.
    open func loadChapterMetadataGroups(bestMatchingPreferredLanguages preferredLanguages: [String]) async throws -> [AVTimedMetadataGroup] {
        _ = try await _loadInfo()
        return []
    }

    open func loadChapterMetadataGroups(bestMatchingPreferredLanguages preferredLanguages: [String],
                                        completionHandler: @escaping @Sendable ([AVTimedMetadataGroup]?, (any Error)?) -> Void) {
        Self._complete({ try await self.loadChapterMetadataGroups(bestMatchingPreferredLanguages: preferredLanguages) }, completionHandler)
    }

    /// A track ID that none of the asset's tracks uses.
    open func findUnusedTrackID() async throws -> CMPersistentTrackID {
        _ = try await _loadInfo()
        return (_tracks().map(\.trackID).max() ?? 0) + 1
    }

    open func findUnusedTrackID(completionHandler: @escaping @Sendable (CMPersistentTrackID, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await findUnusedTrackID(), nil) } catch { completionHandler(0, error) }
        }
    }

    @available(*, deprecated, message: "Use findUnusedTrackID() instead")
    open func unusedTrackID() -> CMPersistentTrackID { (_tracks().map(\.trackID).max() ?? 0) + 1 }

    static func _complete<T>(_ work: @escaping @Sendable () async throws -> T, _ handler: @escaping @Sendable (T?, (any Error)?) -> Void) {
        Task {
            do { handler(try await work(), nil) } catch { handler(nil, error) }
        }
    }

    // MARK: Synchronous properties (deprecated on iOS)

    @available(*, deprecated, message: "Use load(.duration) instead")
    open var duration: CMTime { _infoNow()?.duration ?? lock.withLock { _learnedDuration } }
    @available(*, deprecated, message: "Use load(.isPlayable) instead")
    open var isPlayable: Bool { _infoNow()?.isPlayable ?? true }
    @available(*, deprecated, message: "Use load(.isExportable) instead")
    open var isExportable: Bool { _infoNow().map { $0.isLocal && !$0.tracks.isEmpty } ?? false }
    @available(*, deprecated, message: "Use load(.isReadable) instead")
    open var isReadable: Bool { _infoNow().map { $0.isLocal && !$0.tracks.isEmpty } ?? false }
    @available(*, deprecated, message: "Use load(.isComposable) instead")
    open var isComposable: Bool { _infoNow().map { $0.isLocal && !$0.tracks.isEmpty } ?? false }
    @available(*, deprecated, message: "Use load(.hasProtectedContent) instead")
    open var hasProtectedContent: Bool { false }
    @available(*, deprecated, message: "Use load(.isCompatibleWithSavedPhotosAlbum) instead")
    open var isCompatibleWithSavedPhotosAlbum: Bool { _tracks().contains { $0.mediaType == .video } }
    /// False: there's no AirPlay on Android.
    @available(*, deprecated, message: "Use load(.isCompatibleWithAirPlayVideo) instead")
    open var isCompatibleWithAirPlayVideo: Bool { false }
    @available(*, deprecated, message: "Use load(.canContainFragments) instead")
    open var canContainFragments: Bool { _infoNow()?.canContainFragments ?? false }
    @available(*, deprecated, message: "Use load(.containsFragments) instead")
    open var containsFragments: Bool { _infoNow()?.canContainFragments ?? false }
    @available(*, deprecated, message: "Use load(.preferredRate) instead")
    open var preferredRate: Float { _infoNow()?.preferredRate ?? 1 }
    @available(*, deprecated, message: "Use load(.preferredVolume) instead")
    open var preferredVolume: Float { _infoNow()?.preferredVolume ?? 1 }
    @available(*, deprecated, message: "Use load(.preferredTransform) instead")
    open var preferredTransform: CGAffineTransform { _infoNow()?.preferredTransform ?? .identity }
    @available(*, deprecated, message: "Use load(.providesPreciseDurationAndTiming) instead")
    open var providesPreciseDurationAndTiming: Bool { _infoNow()?.isLocal ?? false }
    @available(*, deprecated, message: "Use load(.overallDurationHint) instead")
    open var overallDurationHint: CMTime { _infoNow()?.duration ?? lock.withLock { _learnedDuration } }
    @available(*, deprecated, message: "Use load(.minimumTimeOffsetFromLive) instead")
    open var minimumTimeOffsetFromLive: CMTime { .invalid }
    @available(*, deprecated, message: "Use load(.tracks) instead")
    @_disfavoredOverload
    open var tracks: [AVAssetTrack] { _tracks() }
    @available(*, deprecated, message: "Use load(.trackGroups) instead")
    open var trackGroups: [AVAssetTrackGroup] { _trackGroups() }
    @available(*, deprecated, message: "Use load(.metadata) instead")
    open var metadata: [AVMetadataItem] { _infoNow()?.metadata ?? [] }
    @available(*, deprecated, message: "Use load(.commonMetadata) instead")
    open var commonMetadata: [AVMetadataItem] { _commonMetadata() }
    @available(*, deprecated, message: "Use load(.availableMetadataFormats) instead")
    open var availableMetadataFormats: [AVMetadataFormat] { _infoNow()?.metadataFormats ?? [] }
    @available(*, deprecated, message: "Use load(.creationDate) instead")
    open var creationDate: AVMetadataItem? { _creationDateItem() }
    @available(*, deprecated, message: "Use load(.lyrics) instead")
    open var lyrics: String? { _lyrics() }
    @available(*, deprecated, message: "Use load(.availableChapterLocales) instead")
    open var availableChapterLocales: [Locale] { [] }
    @available(*, deprecated, message: "Use load(.availableMediaCharacteristicsWithMediaSelectionOptions) instead")
    open var availableMediaCharacteristicsWithMediaSelectionOptions: [AVMediaCharacteristic] { _selectionCharacteristics() }
    /// The group of options for a characteristic (`.audible`, `.legible`), or nil when the asset has none.
    @available(*, deprecated, message: "Use loadMediaSelectionGroup(for:) instead")
    open func mediaSelectionGroup(forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> AVMediaSelectionGroup? {
        _group(for: mediaCharacteristic)
    }
    /// Each group's default option.
    @available(*, deprecated, message: "Use load(.preferredMediaSelection) instead")
    open var preferredMediaSelection: AVMediaSelection { _preferredSelection() }
    /// Every combination of one option per group (and none, in groups that allow it).
    @available(*, deprecated, message: "Use load(.allMediaSelections) instead")
    open var allMediaSelections: [AVMediaSelection] { _allSelections() }
    /// What references a movie may follow, from `AVURLAssetReferenceRestrictionsKey`; AndroidKit follows none.
    open var referenceRestrictions: AVAssetReferenceRestrictions {
        (_options[AVURLAssetReferenceRestrictionsKey] as? NSNumber).map { AVAssetReferenceRestrictions(rawValue: $0.uintValue) } ?? .defaultPolicy
    }

    @available(*, deprecated, message: "Use loadTracks(withMediaType:) instead")
    @_disfavoredOverload
    open func tracks(withMediaType mediaType: AVMediaType) -> [AVAssetTrack] { _tracks().filter { $0.mediaType == mediaType } }
    @available(*, deprecated, message: "Use loadTracks(withMediaCharacteristic:) instead")
    @_disfavoredOverload
    open func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVAssetTrack] {
        _tracks().filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }
    @available(*, deprecated, message: "Use loadTrack(withTrackID:) instead")
    open func track(withTrackID trackID: CMPersistentTrackID) -> AVAssetTrack? { _tracks().first { $0.trackID == trackID } }
    @available(*, deprecated, message: "Use loadMetadata(for:) instead")
    open func metadata(forFormat format: AVMetadataFormat) -> [AVMetadataItem] { (_infoNow()?.metadata ?? []).filter { $0._format == format } }
    @available(*, deprecated, message: "Use loadChapterMetadataGroups(withTitleLocale:containingItemsWithCommonKeys:) instead")
    open func chapterMetadataGroups(withTitleLocale locale: Locale, containingItemsWithCommonKeys commonKeys: [AVMetadataKey]?) -> [AVTimedMetadataGroup] { [] }
    @available(*, deprecated, message: "Use loadChapterMetadataGroups(bestMatchingPreferredLanguages:) instead")
    open func chapterMetadataGroups(bestMatchingPreferredLanguages preferredLanguages: [String]) -> [AVTimedMetadataGroup] { [] }

    // MARK: From the player

    /// What a player learned while preparing an item of the asset, for a remote asset that hasn't loaded.
    func _learned(duration: CMTime, naturalSize: CGSize) {
        lock.withLock {
            _learnedDuration = duration
            _naturalSize = naturalSize
        }
    }

    var _naturalSizeValue: CGSize { lock.withLock { _naturalSize } }
}

public enum AVKeyValueStatus: Int, Sendable {
    case unknown = 0, loading = 1, loaded = 2, failed = 3, cancelled = 4
}

/// Which references between movie files an asset may follow.
public struct AVAssetReferenceRestrictions: OptionSet, Hashable, Sendable {
    public var rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var forbidRemoteReferenceToLocal: AVAssetReferenceRestrictions { AVAssetReferenceRestrictions(rawValue: 1) }
    public static var forbidLocalReferenceToRemote: AVAssetReferenceRestrictions { AVAssetReferenceRestrictions(rawValue: 2) }
    public static var forbidCrossSiteReference: AVAssetReferenceRestrictions { AVAssetReferenceRestrictions(rawValue: 4) }
    public static var forbidLocalReferenceToLocal: AVAssetReferenceRestrictions { AVAssetReferenceRestrictions(rawValue: 8) }
    public static var forbidAll: AVAssetReferenceRestrictions { AVAssetReferenceRestrictions(rawValue: 0xFFFF) }
    public static var defaultPolicy: AVAssetReferenceRestrictions { .forbidLocalReferenceToRemote }
}

/// A track of an asset: its media type, timing, size and format, from the file.
open class AVAssetTrack: NSObject, NSCopying, AVAsynchronousKeyValueLoading, _AsyncValueStoring, @unchecked Sendable {
    /// How one track relates to another.
    public struct AssociationType: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let audioFallback = AssociationType(rawValue: "fall")
        public static let chapterList = AssociationType(rawValue: "chap")
        public static let forcedSubtitlesOnly = AssociationType(rawValue: "forc")
        public static let selectionFollower = AssociationType(rawValue: "folw")
        public static let timecode = AssociationType(rawValue: "tmcd")
        public static let metadataReferent = AssociationType(rawValue: "cdsc")
        public static let renderMetadataSource = AssociationType(rawValue: "rndr")
    }

    let _asyncValues = _AsyncValues()
    var _info: _TrackInfo
    open private(set) weak var asset: AVAsset?

    init(asset: AVAsset?, info: _TrackInfo) {
        self.asset = asset
        _info = info
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open var trackID: CMPersistentTrackID { _info.trackID }
    open var mediaType: AVMediaType { _info.mediaType }

    @available(*, deprecated, message: "Use load(.isPlayable) instead")
    open var isPlayable: Bool { _info.isDecodable }
    @available(*, deprecated, message: "Use load(.isDecodable) instead")
    open var isDecodable: Bool { _info.isDecodable }
    @available(*, deprecated, message: "Use load(.isEnabled) instead")
    open var isEnabled: Bool { _info.isEnabled }
    @available(*, deprecated, message: "Use load(.isSelfContained) instead")
    open var isSelfContained: Bool { true }
    @available(*, deprecated, message: "Use load(.totalSampleDataLength) instead")
    open var totalSampleDataLength: Int64 { _info.totalSampleDataLength }
    @available(*, deprecated, message: "Use load(.timeRange) instead")
    open var timeRange: CMTimeRange { _info.timeRange }
    @available(*, deprecated, message: "Use load(.naturalTimeScale) instead")
    open var naturalTimeScale: CMTimeScale { _info.timescale }
    @available(*, deprecated, message: "Use load(.estimatedDataRate) instead")
    open var estimatedDataRate: Float { _info.estimatedDataRate }
    @available(*, deprecated, message: "Use load(.languageCode) instead")
    open var languageCode: String? { _info.languageCode }
    @available(*, deprecated, message: "Use load(.extendedLanguageTag) instead")
    open var extendedLanguageTag: String? { _info.extendedLanguageTag }
    @available(*, deprecated, message: "Use load(.naturalSize) instead")
    open var naturalSize: CGSize { _info.naturalSize }
    @available(*, deprecated, message: "Use load(.preferredTransform) instead")
    open var preferredTransform: CGAffineTransform { _info.preferredTransform }
    @available(*, deprecated, message: "Use load(.preferredVolume) instead")
    open var preferredVolume: Float { _info.volume }
    @available(*, deprecated, message: "Use load(.hasAudioSampleDependencies) instead")
    open var hasAudioSampleDependencies: Bool { false }
    @available(*, deprecated, message: "Use load(.nominalFrameRate) instead")
    open var nominalFrameRate: Float { _info.nominalFrameRate }
    @available(*, deprecated, message: "Use load(.minFrameDuration) instead")
    open var minFrameDuration: CMTime { _info.minFrameDuration }
    @available(*, deprecated, message: "Use load(.requiresFrameReordering) instead")
    open var requiresFrameReordering: Bool { _info.requiresFrameReordering }
    @available(*, deprecated, message: "Use load(.metadata) instead")
    open var metadata: [AVMetadataItem] { _info.metadata }
    @available(*, deprecated, message: "Use load(.commonMetadata) instead")
    open var commonMetadata: [AVMetadataItem] { _info.metadata.compactMap { $0._asCommon() } }
    @available(*, deprecated, message: "Use load(.availableMetadataFormats) instead")
    open var availableMetadataFormats: [AVMetadataFormat] { _AssetInfo.formats(of: _info.metadata) }
    @available(*, deprecated, message: "Use load(.availableTrackAssociationTypes) instead")
    open var availableTrackAssociationTypes: [AssociationType] { _info.associations.keys.sorted { $0.rawValue < $1.rawValue } }

    @available(*, deprecated, message: "Use load(.mediaCharacteristics) instead")
    open func hasMediaCharacteristic(_ mediaCharacteristic: AVMediaCharacteristic) -> Bool {
        _info.characteristics.contains(mediaCharacteristic)
    }

    @available(*, deprecated, message: "Use loadMetadata(for:) instead")
    open func metadata(forFormat format: AVMetadataFormat) -> [AVMetadataItem] { _info.metadata.filter { $0._format == format } }

    open func loadMetadata(for format: AVMetadataFormat) async throws -> [AVMetadataItem] { _info.metadata.filter { $0._format == format } }

    open func loadMetadata(for format: AVMetadataFormat, completionHandler: @escaping @Sendable ([AVMetadataItem]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadMetadata(for: format) }, completionHandler)
    }

    func _associated(_ type: AssociationType) -> [AVAssetTrack] {
        let ids = _info.associations[type] ?? []
        return (asset?._tracks() ?? []).filter { ids.contains($0.trackID) }
    }

    @available(*, deprecated, message: "Use loadAssociatedTracks(ofType:) instead")
    open func associatedTracks(ofType trackAssociationType: AssociationType) -> [AVAssetTrack] { _associated(trackAssociationType) }

    open func loadAssociatedTracks(ofType trackAssociationType: AssociationType) async throws -> [AVAssetTrack] {
        _associated(trackAssociationType)
    }

    open func loadAssociatedTracks(ofType trackAssociationType: AssociationType,
                                   completionHandler: @escaping @Sendable ([AVAssetTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadAssociatedTracks(ofType: trackAssociationType) }, completionHandler)
    }

    @available(*, deprecated, message: "Use status(of:) instead")
    open func statusOfValue(forKey key: String, error outError: UnsafeMutablePointer<NSError?>?) -> AVKeyValueStatus { .loaded }

    /// A track's values come with its asset's, so the handler runs right away (on a global queue).
    @available(*, deprecated, message: "Use load(_:) instead")
    open func loadValuesAsynchronously(forKeys keys: [String], completionHandler handler: (@Sendable () -> Void)? = nil) {
        guard let handler else { return }
        DispatchQueue.global().async(execute: handler)
    }

    // MARK: Segments

    /// How the track's media maps onto its timeline. A track read from a file plays its media as it is, so it has
    /// one segment over its time range; composition and movie tracks list their edits.
    @available(*, deprecated, message: "Use load(.segments) instead")
    @_disfavoredOverload
    open var segments: [AVAssetTrackSegment] { _segmentList() }

    func _segmentList() -> [AVAssetTrackSegment] {
        let range = _info.timeRange
        guard range.isValid, range.duration.isNumeric, range.duration > .zero else { return [] }
        let source = _info.mediaStart.isValid ? CMTimeRange(start: _info.mediaStart, duration: range.duration) : range
        return [AVAssetTrackSegment(_timeMapping: CMTimeMapping(source: source, target: range), isEmpty: false)]
    }

    /// The segment whose target range holds the time, or else the one closest to it.
    @available(*, deprecated, message: "Use loadSegment(forTrackTime:) instead")
    open func segment(forTrackTime trackTime: CMTime) -> AVAssetTrackSegment? { _closestSegment(_segmentList(), to: trackTime) }

    func _closestSegment<S: AVAssetTrackSegment>(_ list: [S], to time: CMTime) -> S? {
        guard time.isNumeric else { return nil }
        if let hit = list.first(where: { $0.timeMapping.target.containsTime(time) }) { return hit }
        func distance(_ s: S) -> Double {
            let target = s.timeMapping.target
            return time < target.start ? (target.start - time).seconds : (time - target.end).seconds
        }
        return list.min { distance($0) < distance($1) }
    }

    /// The track time at which the sample showing at `trackTime` starts: the time rounded down to the start of its
    /// frame (by the frame rate) for video, the time itself for other media.
    @available(*, deprecated, message: "Use loadSamplePresentationTime(forTrackTime:) instead")
    open func samplePresentationTime(forTrackTime trackTime: CMTime) -> CMTime { _samplePresentationTime(trackTime) }

    func _samplePresentationTime(_ trackTime: CMTime) -> CMTime {
        guard trackTime.isNumeric, let segment = _closestSegment(_segmentList(), to: trackTime), !segment.isEmpty else { return .invalid }
        let mapping = segment.timeMapping
        let clamped = CMTimeClampToRange(trackTime, range: mapping.target)
        var media = CMTimeMapTimeFromRangeToRange(clamped, fromRange: mapping.target, toRange: mapping.source)
        let frame = _info.minFrameDuration
        if mediaType == .video, frame.isNumeric, frame > .zero, media >= mapping.source.start {
            let offset = (media - mapping.source.start).seconds
            let frames = (offset / frame.seconds).rounded(.down)
            media = mapping.source.start + CMTime(seconds: frames * frame.seconds, preferredTimescale: max(frame.timescale, 600))
        }
        return CMTimeMapTimeFromRangeToRange(media, fromRange: mapping.source, toRange: mapping.target)
    }

    open func loadSegment(forTrackTime trackTime: CMTime) async throws -> AVAssetTrackSegment? { _closestSegment(_segmentList(), to: trackTime) }

    open func loadSegment(forTrackTime trackTime: CMTime, completionHandler: @escaping @Sendable (AVAssetTrackSegment?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await self.loadSegment(forTrackTime: trackTime), nil) } catch { completionHandler(nil, error) }
        }
    }

    open func loadSamplePresentationTime(forTrackTime trackTime: CMTime) async throws -> CMTime { _samplePresentationTime(trackTime) }

    open func loadSamplePresentationTime(forTrackTime trackTime: CMTime, completionHandler: @escaping @Sendable (CMTime, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await loadSamplePresentationTime(forTrackTime: trackTime), nil) } catch { completionHandler(.invalid, error) }
        }
    }

    /// The track's format: a `CMFormatDescription` of its codec (and, for video, its picture size).
    @available(*, deprecated, message: "Use load(.formatDescriptions) instead")
    open var formatDescriptions: [Any] { _formatDescriptions() }

    /// The track's samples in its file, when AndroidKit reads the file itself.
    func _sampleTable() -> _SampleTable? {
        guard !(self is _EditedTrack), let url = asset?._source, url.isFileURL else { return nil }
        return _SampleTables.table(for: url, trackID: trackID)
    }

    func _formatDescriptions() -> [CMFormatDescription] {
        if let table = _sampleTable(), let first = table.formats.first,
           first.audioStreamBasicDescription?.mFormatID == kAudioFormatLinearPCM
            || _info.codec.map({ CMFormatDescription.MediaSubType(string: $0) == first.mediaSubType }) ?? false {
            return table.formats
        }
        guard let codec = _info.codec else { return [] }
        let subType = CMFormatDescription.MediaSubType(string: codec)
        if mediaType == .video {
            let size = _info.naturalSize
            return (try? CMFormatDescription(videoCodecType: subType, width: Int(size.width), height: Int(size.height))).map { [$0] } ?? []
        }
        let type = CMFormatDescription.MediaType(string: mediaType.rawValue)
        return (try? CMFormatDescription(mediaType: type, mediaSubType: subType)).map { [$0] } ?? []
    }

    open override var description: String {
        "<AVAssetTrack id=\(trackID) mediaType=\(mediaType.rawValue) codec=\(_info.codec ?? "?")>"
    }
}

/// Tracks of which a player plays one at a time (alternatives, such as languages).
open class AVAssetTrackGroup: NSObject, NSCopying, @unchecked Sendable {
    let _trackIDs: [NSNumber]
    init(trackIDs: [NSNumber]) {
        _trackIDs = trackIDs
        super.init()
    }
    open var trackIDs: [NSNumber] { _trackIDs }
    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// An asset at a URL: `http(s)`, `file`, or an Android `content` URI.
open class AVURLAsset: AVAsset, @unchecked Sendable {
    public let url: URL
    let options: [String: Any]
    /// Identifies the asset's HTTP requests.
    public let httpSessionIdentifier = UUID()

    public init(url URL: URL, options: [String: Any]? = nil) {
        url = URL
        self.options = options ?? [:]
        super.init(_source: URL, options: options)
    }

    @available(*, deprecated, renamed: "init(url:options:)")
    public convenience init(URL: URL, options: [String: Any]? = nil) {
        self.init(url: URL, options: options)
    }

    public convenience init(url: URL) {
        self.init(url: url, options: nil)
    }

    /// False: there's no FairPlay on Android.
    open var mayRequireContentKeysForMediaDataProcessing: Bool { false }

    @available(*, deprecated, message: "Use audiovisualContentTypes instead")
    open class func audiovisualTypes() -> [AVFileType] {
        [.mp4, .mov, .m4v, .m4a, .mp3, .caf, .wav, .aiff, .ac3, .eac3, .mobile3GPP, .mobile3GPP2, .amr]
    }

    /// The types Android's media framework plays.
    open class var audiovisualContentTypes: [UTType] {
        ["public.mpeg-4", "com.apple.quicktime-movie", "com.apple.m4v-video", "com.apple.m4a-audio", "public.mp3", "public.aac-audio",
         "com.microsoft.waveform-audio", "public.3gpp", "public.3gpp2", "org.webmproject.webm", "org.xiph.flac", "org.xiph.ogg"]
            .compactMap { UTType($0) }
    }

    open class func audiovisualMIMETypes() -> [String] {
        ["video/mp4", "video/quicktime", "video/x-m4v", "video/3gpp", "video/3gpp2", "video/webm", "video/x-matroska", "audio/mp4",
         "audio/x-m4a", "audio/mpeg", "audio/aac", "audio/wav", "audio/x-wav", "audio/flac", "audio/ogg", "audio/opus", "audio/3gpp",
         "audio/amr", "application/vnd.apple.mpegurl", "application/x-mpegurl", "application/dash+xml"]
    }

    open class func isPlayableExtendedMIMEType(_ extendedMIMEType: String) -> Bool {
        let base = extendedMIMEType.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        return base.hasPrefix("video/") || base.hasPrefix("audio/") || base == "application/vnd.apple.mpegurl" || base == "application/x-mpegurl"
    }

    /// Nothing to set up ahead: Android's media classes connect when they load. Succeeds right away.
    open class func setUpConnection(for url: URL, options: [String: Any]? = nil) async throws {}

    open class func setUpConnection(for url: URL, options: [String: Any]? = nil, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        guard let completionHandler else { return }
        DispatchQueue.global().async { completionHandler(nil) }
    }

    open override var description: String { "<AVURLAsset \(url.absoluteString)>" }
}

/// Audio mixing parameters: each track's volumes and ramps. Android's player plays the asset's own mix.
open class AVAudioMix: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _inputParameters: [AVAudioMixInputParameters] = []
    /// The volume settings of each track (see AVAudioMixing.swift).
    open var inputParameters: [AVAudioMixInputParameters] { _inputParameters }
    open func copy(with zone: NSZone? = nil) -> Any { _copy(as: AVAudioMix.self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { _copy(as: AVMutableAudioMix.self) }
}
