import Foundation
import CoreGraphics
import CoreMedia

/// Gives composition and movie assets (and their tracks) `tracks` and `segments` of their own track and segment
/// types, as on iOS. Swift can't override an array property with an array of a subclass, so these are in
/// extensions of this protocol, which the subclasses adopt; don't adopt it yourself.
public protocol _AVTypedTracks: AnyObject {}

// MARK: - Segments

/// A segment of a composition track: a range of a track of a media file, or an empty stretch.
open class AVCompositionTrackSegment: AVAssetTrackSegment, @unchecked Sendable {
    let _url: URL?
    let _trackID: CMPersistentTrackID
    var _sourceInfo: _TrackInfo?

    /// A segment that plays `sourceTimeRange` of the file's track over `targetTimeRange`.
    public init(url URL: URL, trackID: CMPersistentTrackID, sourceTimeRange: CMTimeRange, targetTimeRange: CMTimeRange) {
        _url = URL
        _trackID = trackID
        super.init(_timeMapping: CMTimeMapping(source: sourceTimeRange, target: targetTimeRange), isEmpty: false)
    }

    @available(*, deprecated, renamed: "init(url:trackID:sourceTimeRange:targetTimeRange:)")
    public convenience init(URL: URL, trackID: CMPersistentTrackID, sourceTimeRange: CMTimeRange, targetTimeRange: CMTimeRange) {
        self.init(url: URL, trackID: trackID, sourceTimeRange: sourceTimeRange, targetTimeRange: targetTimeRange)
    }

    /// An empty segment over the range.
    public init(timeRange: CMTimeRange) {
        _url = nil
        _trackID = kCMPersistentTrackID_Invalid
        super.init(_timeMapping: CMTimeMapping(source: .invalid, target: timeRange), isEmpty: true)
    }

    init(_ edit: _Edit) {
        _url = edit.url
        _trackID = edit.trackID
        _sourceInfo = edit.sourceInfo
        super.init(_timeMapping: edit.mapping, isEmpty: edit.isEmpty)
    }

    open override var isEmpty: Bool { super.isEmpty }
    /// The file whose media the segment plays; nil for an empty segment.
    open var sourceURL: URL? { _url }
    open var sourceTrackID: CMPersistentTrackID { _trackID }

    var _edit: _Edit {
        let m = timeMapping
        return _Edit(source: isEmpty ? nil : m.source, target: m.target, url: _url, trackID: _trackID, sourceInfo: _sourceInfo)
    }
}

// MARK: - Tracks

/// A track of a composition: segments of other tracks' media, one after another.
open class AVCompositionTrack: AVAssetTrack, _EditedTrack, _AVTypedTracks, @unchecked Sendable {
    var _editList = _EditList()

    init(composition: AVComposition?, trackID: CMPersistentTrackID, mediaType: AVMediaType) {
        var info = _TrackInfo()
        info.trackID = trackID
        info.mediaType = mediaType
        info.volume = mediaType == .audio ? 1 : 0
        info.timeRange = CMTimeRange(start: .zero, duration: .zero)
        super.init(asset: composition, info: info)
    }

    /// A copy of the track for another composition.
    init(copying track: AVCompositionTrack, into composition: AVComposition?) {
        _editList = track._editList
        super.init(asset: composition, info: track._info)
    }

    func _edited() {
        _info.adopt(_editList)
        asset?._invalidateInfo()
    }

    override func _segmentList() -> [AVAssetTrackSegment] { _compositionSegments() }

    func _compositionSegments() -> [AVCompositionTrackSegment] { _editList.edits.map { AVCompositionTrackSegment($0) } }

    open override func segment(forTrackTime trackTime: CMTime) -> AVCompositionTrackSegment? {
        _closestSegment(_compositionSegments(), to: trackTime)
    }

    open override func samplePresentationTime(forTrackTime trackTime: CMTime) -> CMTime { _samplePresentationTime(trackTime) }

    /// The formats of the tracks the segments play, once each.
    open override var formatDescriptions: [Any] { _formatDescriptions() }

    override func _formatDescriptions() -> [CMFormatDescription] {
        var seen: [CMFormatDescription] = []
        var codecs: Set<String> = []
        for source in _editList.sources where codecs.insert((source.codec ?? "") + "\(source.naturalSize)").inserted {
            let track = AVAssetTrack(asset: nil, info: source)
            for description in track._formatDescriptions() where !seen.contains(description) { seen.append(description) }
        }
        return seen
    }

    /// False: AndroidKit has no sample cursors.
    open var canProvideSampleCursors: Bool { false }
    open override var isPlayable: Bool { _editList.sources.allSatisfy(\.isDecodable) }
    open override var isDecodable: Bool { _editList.sources.allSatisfy(\.isDecodable) }
    open override var isEnabled: Bool { _info.isEnabled }
    /// False: a composition track's media is in other files.
    open override var isSelfContained: Bool { false }
    open override var totalSampleDataLength: Int64 { _info.totalSampleDataLength }
    open override var timeRange: CMTimeRange { _editList.timeRange }
    open override var naturalTimeScale: CMTimeScale { _info.timescale }
    open override var estimatedDataRate: Float { _info.estimatedDataRate }
    open override var languageCode: String? { _info.languageCode }
    open override var extendedLanguageTag: String? { _info.extendedLanguageTag }
    open override var naturalSize: CGSize { _info.naturalSize }
    open override var preferredTransform: CGAffineTransform { _info.preferredTransform }
    open override var preferredVolume: Float { _info.volume }
    open override var hasAudioSampleDependencies: Bool { false }
    open override var nominalFrameRate: Float { _info.nominalFrameRate }
    open override var minFrameDuration: CMTime { _info.minFrameDuration }
    open override var requiresFrameReordering: Bool { _info.requiresFrameReordering }
    /// None: composition tracks carry no metadata.
    open override var metadata: [AVMetadataItem] { _info.metadata }
    open override var commonMetadata: [AVMetadataItem] { _info.metadata.compactMap { $0._asCommon() } }
    open override var availableMetadataFormats: [AVMetadataFormat] { _AssetInfo.formats(of: _info.metadata) }
    open override var availableTrackAssociationTypes: [AVAssetTrack.AssociationType] {
        _info.associations.keys.sorted { $0.rawValue < $1.rawValue }
    }
    open override func hasMediaCharacteristic(_ mediaCharacteristic: AVMediaCharacteristic) -> Bool {
        _info.characteristics.contains(mediaCharacteristic)
    }
    open override func metadata(forFormat format: AVMetadataFormat) -> [AVMetadataItem] { _info.metadata.filter { $0._format == format } }
    open override func associatedTracks(ofType trackAssociationType: AVAssetTrack.AssociationType) -> [AVAssetTrack] {
        _associated(trackAssociationType)
    }

    open override var description: String { "<\(type(of: self)) id=\(trackID) mediaType=\(mediaType.rawValue) segments=\(_editList.edits.count)>" }
}

extension _AVTypedTracks where Self: AVCompositionTrack {
    /// The track's segments, in order.
    public var segments: [AVCompositionTrackSegment] { _compositionSegments() }
}

extension _AVTypedTracks where Self: AVMutableCompositionTrack {
    /// The track's segments, in order. Setting them checks them as `validateSegments(_:)` does and does nothing if
    /// they aren't valid.
    public var segments: [AVCompositionTrackSegment]! {
        get { _compositionSegments() }
        set {
            let edits = (newValue ?? []).map(\._edit)
            guard _EditList.problem(edits) == nil else { return }
            _editList.edits = edits
            _edited()
        }
    }
}

/// A composition track that can be edited: insert other tracks' media, empty stretches, remove and scale ranges.
open class AVMutableCompositionTrack: AVCompositionTrack, @unchecked Sendable {
    open override var isEnabled: Bool {
        get { _info.isEnabled }
        set { _info.isEnabled = newValue; asset?._invalidateInfo() }
    }

    open override var naturalTimeScale: CMTimeScale {
        get { _info.timescale }
        set { if newValue > 0 { _info.timescale = newValue } }
    }

    open override var languageCode: String? {
        get { _info.languageCode }
        set { _info.languageCode = newValue }
    }

    open override var extendedLanguageTag: String? {
        get { _info.extendedLanguageTag }
        set { _info.extendedLanguageTag = newValue }
    }

    open override var preferredTransform: CGAffineTransform {
        get { _info.preferredTransform }
        set { _info.preferredTransform = newValue }
    }

    open override var preferredVolume: Float {
        get { _info.volume }
        set { _info.volume = newValue }
    }

    /// Inserts `timeRange` of the track's media at `startTime`, moving what's there later. The track's own edits
    /// are copied for a composition or movie track.
    open func insertTimeRange(_ timeRange: CMTimeRange, of track: AVAssetTrack, at startTime: CMTime) throws {
        guard track.mediaType == mediaType else {
            throw AVError(.incompatibleAsset, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed",
                                                         NSLocalizedFailureReasonErrorKey: "A \(track.mediaType.rawValue) track can't go in a \(mediaType.rawValue) track"])
        }
        guard startTime.isNumeric, startTime >= .zero else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "The insertion time isn't valid"])
        }
        let edits = try _edits(of: track, in: timeRange)
        let duration = edits.last?.target.end ?? .zero
        if _editList.edits.isEmpty, _info.timescale == 600, track._info.timescale > 0 { _info.timescale = track._info.timescale }
        if _editList.edits.isEmpty, _info.languageCode == nil {
            _info.languageCode = track._info.languageCode
            _info.extendedLanguageTag = track._info.extendedLanguageTag
        }
        _editList.insert(edits, at: startTime, duration: duration)
        _edited()
    }

    /// Inserts the ranges of the tracks one after another from `startTime`.
    open func insertTimeRanges(_ timeRanges: [NSValue], of tracks: [AVAssetTrack], at startTime: CMTime) throws {
        guard timeRanges.count == tracks.count else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "There must be a track for each time range"])
        }
        var time = startTime
        for (value, track) in zip(timeRanges, tracks) {
            let before = _editList.end
            try insertTimeRange(value.timeRangeValue, of: track, at: time)
            time = time + (_editList.end - before)
        }
    }

    open func insertEmptyTimeRange(_ timeRange: CMTimeRange) {
        guard timeRange.isValid, timeRange.start.isNumeric, timeRange.duration.isNumeric, timeRange.duration > .zero else { return }
        _editList.insertEmpty(timeRange)
        _edited()
    }

    open func removeTimeRange(_ timeRange: CMTimeRange) {
        _editList.remove(timeRange)
        _edited()
    }

    open func scaleTimeRange(_ timeRange: CMTimeRange, toDuration duration: CMTime) {
        _editList.scale(timeRange, to: duration)
        _edited()
    }

    /// Throws when the segments aren't in order, contiguous, and of positive durations.
    open func validateSegments(_ trackSegments: [AVCompositionTrackSegment]) throws {
        if let problem = _EditList.problem(trackSegments.map(\._edit)) { throw problem }
    }

    open func addTrackAssociation(to compositionTrack: AVCompositionTrack, type trackAssociationType: AVAssetTrack.AssociationType) {
        var ids = _info.associations[trackAssociationType] ?? []
        if !ids.contains(compositionTrack.trackID) { ids.append(compositionTrack.trackID) }
        _info.associations[trackAssociationType] = ids
    }

    open func removeTrackAssociation(to compositionTrack: AVCompositionTrack, type trackAssociationType: AVAssetTrack.AssociationType) {
        _info.associations[trackAssociationType]?.removeAll { $0 == compositionTrack.trackID }
        if _info.associations[trackAssociationType]?.isEmpty == true { _info.associations[trackAssociationType] = nil }
    }
}

// MARK: - Compositions

/// An asset made of segments of other assets' tracks.
///
/// On Android a composition is a timeline model: it answers for its tracks, segments, duration and formats, and
/// `AVAssetExportSession` writes a composition whose tracks play one stretch of one file (a trim). Players and
/// exports of compositions that join or scale media aren't supported.
open class AVComposition: AVAsset, NSMutableCopying, _AVTypedTracks, @unchecked Sendable {
    var _compositionTracks: [AVCompositionTrack] = []
    var _naturalSize: CGSize = .zero
    var _urlAssetOptions: [String: Any] = [:]

    public override init() {
        super.init()
    }

    /// The options of the URL assets the composition's segments open.
    open var urlAssetInitializationOptions: [String: Any] { _urlAssetOptions }

    /// The size to show the video at; zero when it isn't set.
    open var naturalSize: CGSize { _naturalSize }

    override func _tracks() -> [AVAssetTrack] { _compositionTracks }

    override func _describe() -> Result<_AssetInfo, NSError> {
        var info = _AssetInfo()
        info.tracks = _compositionTracks.map(\._info)
        info.duration = _compositionDuration
        info.isLocal = _compositionTracks.allSatisfy { $0._editList.edits.allSatisfy { $0.url?.isFileURL ?? true } }
        return .success(info)
    }

    var _compositionDuration: CMTime { _compositionTracks.map(\._editList.end).max() ?? .zero }

    func _copyTracks(into composition: AVComposition) {
        let mutable = composition is AVMutableComposition
        composition._compositionTracks = _compositionTracks.map { track in
            mutable ? AVMutableCompositionTrack(copying: track, into: composition) : AVCompositionTrack(copying: track, into: composition)
        }
        composition._naturalSize = _naturalSize
        composition._urlAssetOptions = _urlAssetOptions
    }

    /// An unchanging copy.
    open override func copy(with zone: NSZone? = nil) -> Any {
        if type(of: self) == AVComposition.self { return self }
        let copy = AVComposition()
        _copyTracks(into: copy)
        return copy
    }

    /// A mutable copy.
    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableComposition()
        _copyTracks(into: copy)
        return copy
    }

    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVCompositionTrack? {
        _compositionTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVCompositionTrack? {
        _compositionTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID, completionHandler: @escaping @Sendable (AVCompositionTrack?, (any Error)?) -> Void) {
        let found = _compositionTracks.first { $0.trackID == trackID }
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    open override func unusedTrackID() -> CMPersistentTrackID { (_compositionTracks.map(\.trackID).max() ?? 0) + 1 }

    open override var duration: CMTime { _compositionDuration }
    open override var preferredRate: Float { 1 }
    open override var preferredVolume: Float { 1 }
    open override var preferredTransform: CGAffineTransform { .identity }
    open override var minimumTimeOffsetFromLive: CMTime { .invalid }
    open override var providesPreciseDurationAndTiming: Bool { true }
    open override var overallDurationHint: CMTime { _compositionDuration }
    open override var trackGroups: [AVAssetTrackGroup] { [] }
    open override var creationDate: AVMetadataItem? { nil }
    open override var lyrics: String? { nil }
    open override var metadata: [AVMetadataItem] { [] }
    open override var commonMetadata: [AVMetadataItem] { [] }
    open override var availableMetadataFormats: [AVMetadataFormat] { [] }
    open override var availableChapterLocales: [Locale] { [] }
    open override var availableMediaCharacteristicsWithMediaSelectionOptions: [AVMediaCharacteristic] { [] }
    open override var hasProtectedContent: Bool { false }
    open override var canContainFragments: Bool { false }
    open override var containsFragments: Bool { false }
    open override var isPlayable: Bool { _compositionTracks.allSatisfy(\.isPlayable) }
    /// Whether `AVAssetExportSession` can write it on Android: its tracks play one stretch of one local file.
    open override var isExportable: Bool { _exportSource != nil }
    open override var isReadable: Bool { !_compositionTracks.isEmpty && (try? _describe().get().isLocal) == true }
    open override var isComposable: Bool { true }
    open override var isCompatibleWithSavedPhotosAlbum: Bool { _compositionTracks.contains { $0.mediaType == .video } }
    open override var isCompatibleWithAirPlayVideo: Bool { false }
    open override func metadata(forFormat format: AVMetadataFormat) -> [AVMetadataItem] { [] }
    open override func chapterMetadataGroups(withTitleLocale locale: Locale, containingItemsWithCommonKeys commonKeys: [AVMetadataKey]?) -> [AVTimedMetadataGroup] { [] }
    open override func chapterMetadataGroups(bestMatchingPreferredLanguages preferredLanguages: [String]) -> [AVTimedMetadataGroup] { [] }

    /// The file and range an export copies, when every track plays one unscaled stretch of the same local file.
    var _exportSource: (url: URL, range: CMTimeRange)? { _singleSource(_compositionTracks.filter { $0._info.isEnabled }.map(\._editList)) }

    open override var description: String { "<\(type(of: self)) tracks=\(_compositionTracks.count) duration=\(_compositionDuration.seconds)s>" }
    @available(*, deprecated, message: "Use loadMediaSelectionGroup(for:) instead")
    open override func mediaSelectionGroup(forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> AVMediaSelectionGroup? {
        _group(for: mediaCharacteristic)
    }
    @available(*, deprecated, message: "Use load(.preferredMediaSelection) instead")
    open override var preferredMediaSelection: AVMediaSelection { _preferredSelection() }
    @available(*, deprecated, message: "Use load(.allMediaSelections) instead")
    open override var allMediaSelections: [AVMediaSelection] { _allSelections() }
}

extension _AVTypedTracks where Self: AVComposition {
    public var tracks: [AVCompositionTrack] { _compositionTracks }

    public func tracks(withMediaType mediaType: AVMediaType) -> [AVCompositionTrack] { _compositionTracks.filter { $0.mediaType == mediaType } }

    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVCompositionTrack] {
        _compositionTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVCompositionTrack] { tracks(withMediaType: mediaType) }

    public func loadTracks(withMediaType mediaType: AVMediaType, completionHandler: @escaping @Sendable ([AVCompositionTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaType: mediaType)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVCompositionTrack] {
        tracks(withMediaCharacteristic: mediaCharacteristic)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVCompositionTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaCharacteristic: mediaCharacteristic)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }
}

extension _AVTypedTracks where Self: AVMutableComposition {
    public var tracks: [AVMutableCompositionTrack] { _mutableTracks }
}

/// A composition that can be edited: add and remove tracks, and insert, remove and scale time ranges of all of them.
open class AVMutableComposition: AVComposition, @unchecked Sendable {
    public override init() {
        super.init()
    }

    public convenience init(urlAssetInitializationOptions URLAssetInitializationOptions: [String: Any]? = nil) {
        self.init()
        _urlAssetOptions = URLAssetInitializationOptions ?? [:]
    }

    @available(*, deprecated, renamed: "init(urlAssetInitializationOptions:)")
    public convenience init(URLAssetInitializationOptions: [String: Any]? = nil) {
        self.init(urlAssetInitializationOptions: URLAssetInitializationOptions)
    }

    open override var naturalSize: CGSize {
        get { _naturalSize }
        set { _naturalSize = newValue }
    }

    var _mutableTracks: [AVMutableCompositionTrack] { _compositionTracks.compactMap { $0 as? AVMutableCompositionTrack } }

    /// Adds an empty track. A `preferredTrackID` of `kCMPersistentTrackID_Invalid`, or one in use, gets an unused ID.
    @discardableResult
    open func addMutableTrack(withMediaType mediaType: AVMediaType, preferredTrackID: CMPersistentTrackID) -> AVMutableCompositionTrack? {
        let inUse = _compositionTracks.contains { $0.trackID == preferredTrackID }
        let id = preferredTrackID == kCMPersistentTrackID_Invalid || inUse ? unusedTrackID() : preferredTrackID
        let track = AVMutableCompositionTrack(composition: self, trackID: id, mediaType: mediaType)
        _compositionTracks.append(track)
        _invalidateInfo()
        return track
    }

    open func removeTrack(_ track: AVCompositionTrack) {
        _compositionTracks.removeAll { $0 === track }
        _invalidateInfo()
    }

    /// A track of the composition the track's media can go in: the first of the same media type.
    open func mutableTrack(compatibleWith track: AVAssetTrack) -> AVMutableCompositionTrack? {
        _mutableTracks.first { $0.mediaType == track.mediaType }
    }

    /// Inserts `timeRange` of all the asset's tracks at `startTime`: each into a track of the same media type that
    /// this insertion hasn't used yet, or a new one. The other tracks get an empty range, so they stay in step.
    @available(*, deprecated, message: "Use insertTimeRange(_:of:at:isolation:) instead")
    open func insertTimeRange(_ timeRange: CMTimeRange, of asset: AVAsset, at startTime: CMTime) throws {
        try _insert(timeRange, of: asset, at: startTime)
    }

    func _insert(_ timeRange: CMTimeRange, of asset: AVAsset, at startTime: CMTime) throws {
        let sources = asset._tracks().filter { $0._info.isEnabled }
        guard !sources.isEmpty else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed",
                                                          NSLocalizedFailureReasonErrorKey: "The asset has no tracks"])
        }
        var used: [AVMutableCompositionTrack] = []
        var duration = CMTime.zero
        for source in sources {
            let target = _mutableTracks.first { $0.mediaType == source.mediaType && !used.contains($0) }
                ?? _addTrack(like: source)
            let before = target._editList.end
            try target.insertTimeRange(timeRange, of: source, at: startTime)
            duration = max(duration, target._editList.end - max(before, startTime))
            used.append(target)
        }
        for track in _mutableTracks where !used.contains(track) && startTime < track._editList.end {
            track.insertEmptyTimeRange(CMTimeRange(start: startTime, duration: duration))
        }
        _invalidateInfo()
    }

    private func _addTrack(like source: AVAssetTrack) -> AVMutableCompositionTrack {
        let track = addMutableTrack(withMediaType: source.mediaType, preferredTrackID: kCMPersistentTrackID_Invalid)!
        track._info.preferredTransform = source._info.preferredTransform
        track._info.volume = source._info.volume
        return track
    }

    @available(*, deprecated, message: "Use insertTimeRange(_:of:at:isolation:) instead")
    open func insertTimeRange(_ timeRange: CMTimeRange, of asset: AVAsset, at startTime: CMTime,
                              completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        Task {
            do {
                try await insertTimeRange(timeRange, of: asset, at: startTime)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    /// Loads the asset's tracks, then inserts as `insertTimeRange(_:of:at:)` does.
    public final func insertTimeRange(_ timeRange: CMTimeRange, of asset: AVAsset, at time: CMTime,
                                      isolation: isolated (any Actor)? = #isolation) async throws {
        _ = try await asset._loadInfo()
        try _insert(timeRange, of: asset, at: time)
    }

    open func insertEmptyTimeRange(_ timeRange: CMTimeRange) {
        for track in _mutableTracks { track.insertEmptyTimeRange(timeRange) }
        _invalidateInfo()
    }

    open func removeTimeRange(_ timeRange: CMTimeRange) {
        for track in _mutableTracks { track.removeTimeRange(timeRange) }
        _invalidateInfo()
    }

    open func scaleTimeRange(_ timeRange: CMTimeRange, toDuration duration: CMTime) {
        for track in _mutableTracks { track.scaleTimeRange(timeRange, toDuration: duration) }
        _invalidateInfo()
    }

    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVMutableCompositionTrack? {
        _mutableTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVMutableCompositionTrack? {
        _mutableTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID,
                                 completionHandler: @escaping @Sendable (AVMutableCompositionTrack?, (any Error)?) -> Void) {
        let found = _mutableTracks.first { $0.trackID == trackID }
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    public func tracks(withMediaType mediaType: AVMediaType) -> [AVMutableCompositionTrack] { _mutableTracks.filter { $0.mediaType == mediaType } }

    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVMutableCompositionTrack] {
        _mutableTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVMutableCompositionTrack] { tracks(withMediaType: mediaType) }

    public func loadTracks(withMediaType mediaType: AVMediaType,
                           completionHandler: @escaping @Sendable ([AVMutableCompositionTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaType: mediaType)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVMutableCompositionTrack] {
        tracks(withMediaCharacteristic: mediaCharacteristic)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVMutableCompositionTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaCharacteristic: mediaCharacteristic)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }
}
