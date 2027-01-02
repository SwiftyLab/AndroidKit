import Foundation
import CoreGraphics
import CoreMedia

/// Where a movie's sample data is (or would be) written.
open class AVMediaDataStorage: NSObject, @unchecked Sendable {
    let _url: URL

    public init(url URL: URL, options: [String: Any]? = nil) {
        _url = URL
        super.init()
    }

    @available(*, deprecated, renamed: "init(url:options:)")
    public convenience init(URL: URL, options: [String: Any]? = nil) {
        self.init(url: URL, options: options)
    }

    open func url() -> URL? { _url }
}

// MARK: - Movies

/// A QuickTime or MPEG-4 movie read from a file or from data in memory. Its tracks are `AVMovieTrack`s.
open class AVMovie: AVAsset, NSMutableCopying, _AVTypedTracks, @unchecked Sendable {
    let _movieURL: URL?
    let _movieData: Data?

    public init(url URL: URL, options: [String: Any]? = nil) {
        _movieURL = URL
        _movieData = nil
        super.init(_source: URL, options: options)
    }

    public convenience init(url: URL) {
        self.init(url: url, options: nil)
    }

    @available(*, deprecated, renamed: "init(url:options:)")
    public convenience init(URL: URL, options: [String: Any]? = nil) {
        self.init(url: URL, options: options)
    }

    /// A movie of the data, which is a whole movie file. AndroidKit reads it from a temporary copy.
    public init(data: Data, options: [String: Any]? = nil) {
        _movieURL = nil
        _movieData = data
        super.init(_source: AVMovie._temporaryFile(data), options: options)
    }

    /// A movie of no file, for `AVMutableMovie(settingsFrom:options:)`.
    init(_empty: Void, options: [String: Any]?) {
        _movieURL = nil
        _movieData = nil
        super.init(_source: nil, options: options)
    }

    static func _temporaryFile(_ data: Data) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AVMovie-\(UUID().uuidString).mov")
        try? data.write(to: url)
        return url
    }

    /// The URL it was made from; nil for one made from data.
    open var url: URL? { _movieURL }
    /// The data it was made from; nil for one made from a URL.
    open var data: Data? { _movieData }
    /// Nil: a movie read from a file writes no samples.
    open var defaultMediaDataStorage: AVMediaDataStorage? { nil }
    open var canContainMovieFragments: Bool { _infoNow()?.canContainFragments ?? false }
    open var containsMovieFragments: Bool { _infoNow()?.canContainFragments ?? false }

    /// The movie file types: QuickTime, MPEG-4 (and its M4V and M4A forms) and 3GPP.
    open class func movieTypes() -> [AVFileType] { [.mov, .mp4, .m4v, .m4a, .mobile3GPP] }

    open func `is`(compatibleWithFileType fileType: AVFileType) -> Bool { Self.movieTypes().contains(fileType) }

    override func _makeTracks(_ info: _AssetInfo) -> [AVAssetTrack] { info.tracks.map { AVMovieTrack(asset: self, info: $0) } }

    var _movieTracks: [AVMovieTrack] { _tracks().compactMap { $0 as? AVMovieTrack } }

    /// A mutable movie with the movie's tracks and settings.
    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        AVMutableMovie(_copying: self)
    }

    @available(*, deprecated, message: "Use loadTrack(withTrackID:) instead")
    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVMovieTrack? { _movieTracks.first { $0.trackID == trackID } }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVMovieTrack? {
        _ = try await _loadInfo()
        return _movieTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID, completionHandler: @escaping @Sendable (AVMovieTrack?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await loadTrack(withTrackID: trackID), nil) } catch { completionHandler(nil, error) }
        }
    }
}

extension _AVTypedTracks where Self: AVMovie {
    public var tracks: [AVMovieTrack] { _movieTracks }

    @available(*, deprecated, message: "Use loadTracks(withMediaType:) instead")
    public func tracks(withMediaType mediaType: AVMediaType) -> [AVMovieTrack] { _movieTracks.filter { $0.mediaType == mediaType } }

    @available(*, deprecated, message: "Use loadTracks(withMediaCharacteristic:) instead")
    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVMovieTrack] {
        _movieTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVMovieTrack] {
        _ = try await _loadInfo()
        return _movieTracks.filter { $0.mediaType == mediaType }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType, completionHandler: @escaping @Sendable ([AVMovieTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaType: mediaType) as [AVMovieTrack] }, completionHandler)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVMovieTrack] {
        _ = try await _loadInfo()
        return _movieTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVMovieTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaCharacteristic: mediaCharacteristic) as [AVMovieTrack] }, completionHandler)
    }
}

/// A track of a movie.
open class AVMovieTrack: AVAssetTrack, @unchecked Sendable {
    var _alternateGroupID = 0
    var _mediaDataStorage: AVMediaDataStorage?

    override init(asset: AVAsset?, info: _TrackInfo) {
        super.init(asset: asset, info: info)
        _alternateGroupID = Int(info.alternateGroup)
        if let movie = asset as? AVMovie, let url = movie._movieURL { _mediaDataStorage = AVMediaDataStorage(url: url) }
    }

    /// The group of alternative tracks it's in (the track header's alternate group); 0 for none.
    open var alternateGroupID: Int { _alternateGroupID }
    /// The file holding the track's samples.
    open var mediaDataStorage: AVMediaDataStorage? { _mediaDataStorage }
    /// The range of the track's media in presentation order: the track's time range, as the edits aren't read.
    open var mediaPresentationTimeRange: CMTimeRange { _info.timeRange }
    open var mediaDecodeTimeRange: CMTimeRange { _info.timeRange }
}

// MARK: - Mutable movies

/// A movie that can be edited: tracks of segments of other tracks' media, like a composition, with the movie's own
/// settings. AndroidKit keeps the segments as references to the source files: it doesn't copy sample data
/// (`copySampleData` is ignored) or write movie headers.
open class AVMutableMovie: AVMovie, @unchecked Sendable {
    var _mutableTracks: [AVMutableMovieTrack] = []
    var _timescale: CMTimeScale = 600
    var _preferredRate: Float = 1
    var _preferredVolume: Float = 1
    var _preferredTransform: CGAffineTransform = .identity
    var _metadata: [AVMetadataItem] = []
    var _storage: AVMediaDataStorage?
    var _interleavingPeriod = CMTime(value: 1, timescale: 2)
    var _isModified = false

    /// The movie in the file at the URL, to edit.
    public init(url URL: URL, options: [String: Any]? = nil, error: ()) throws {
        super.init(url: URL, options: options)
        try _load(URL)
    }

    @available(*, deprecated, renamed: "init(url:options:error:)")
    public convenience init(URL: URL, options: [String: Any]? = nil, error: ()) throws {
        try self.init(url: URL, options: options, error: ())
    }

    /// The movie in the data (a whole movie file), to edit.
    public init(data: Data, options: [String: Any]? = nil, error: ()) throws {
        super.init(data: data, options: options)
        if let source = _source { try _load(source) }
    }

    /// An empty movie with the settings (time scale, rate, volume, transform and metadata) of `movie`.
    public init(settingsFrom movie: AVMovie?, options: [String: Any]? = nil) throws {
        super.init(_empty: (), options: options)
        if let movie { _adoptSettings(of: movie) }
    }

    @available(*, deprecated, renamed: "init(settingsFrom:options:)")
    public convenience init(settingsFromMovie movie: AVMovie?, options: [String: Any]? = nil) throws {
        try self.init(settingsFrom: movie, options: options)
    }

    init(_copying movie: AVMovie) {
        super.init(_empty: (), options: movie._options)
        _adoptSettings(of: movie)
        if let mutable = movie as? AVMutableMovie {
            _mutableTracks = mutable._mutableTracks.map { AVMutableMovieTrack(copying: $0, into: self) }
            _storage = mutable._storage
        } else {
            _mutableTracks = movie._movieTracks.map { AVMutableMovieTrack(source: $0, into: self) }
        }
    }

    private func _adoptSettings(of movie: AVMovie) {
        if let mutable = movie as? AVMutableMovie {
            _timescale = mutable._timescale
            _preferredRate = mutable._preferredRate
            _preferredVolume = mutable._preferredVolume
            _preferredTransform = mutable._preferredTransform
            _metadata = mutable._metadata
        } else if let info = movie._infoNow() {
            if info.duration.isNumeric, info.duration.timescale > 0 { _timescale = info.duration.timescale }
            _preferredRate = info.preferredRate
            _preferredVolume = info.preferredVolume
            _preferredTransform = info.preferredTransform
            _metadata = info.metadata
        }
    }

    private func _load(_ url: URL) throws {
        let info: _AssetInfo
        switch _AssetLoader.describe(url: url, headers: _headers) {
        case .success(let value): info = value
        case .failure(let error): throw error
        }
        _preferredRate = info.preferredRate
        _preferredVolume = info.preferredVolume
        _preferredTransform = info.preferredTransform
        _metadata = info.metadata
        _mutableTracks = info.tracks.map { track in
            let movieTrack = AVMutableMovieTrack(asset: self, info: track)
            movieTrack._media = (url, track)
            if track.timeRange.isValid, track.timeRange.duration > .zero {
                movieTrack._editList.edits = [_Edit(source: track.timeRange, target: track.timeRange, url: url, trackID: track.trackID,
                                                    sourceInfo: track)]
            }
            return movieTrack
        }
    }

    override func _tracks() -> [AVAssetTrack] { _mutableTracks }

    override func _describe() -> Result<_AssetInfo, NSError> {
        var info = _AssetInfo()
        info.tracks = _mutableTracks.map(\._info)
        info.duration = _movieDuration
        info.preferredRate = _preferredRate
        info.preferredVolume = _preferredVolume
        info.preferredTransform = _preferredTransform
        info.metadata = _metadata
        info.isLocal = _mutableTracks.allSatisfy { $0._editList.edits.allSatisfy { $0.url?.isFileURL ?? true } }
        return .success(info)
    }

    var _movieDuration: CMTime { _mutableTracks.map(\._editList.end).max() ?? .zero }

    func _changed() {
        _isModified = true
        _invalidateInfo()
    }

    // MARK: Settings

    /// The time scale of the movie's timeline; 600 by default.
    open var timescale: CMTimeScale {
        get { _timescale }
        set { if newValue > 0 { _timescale = newValue; _changed() } }
    }

    /// How much of each track's media a writer would put together; half a second by default.
    open var interleavingPeriod: CMTime {
        get { _interleavingPeriod }
        set { _interleavingPeriod = newValue }
    }

    /// Whether the movie was edited since it was made or last marked unmodified.
    open var isModified: Bool {
        get { _isModified || _mutableTracks.contains(where: \._isModified) }
        set {
            _isModified = newValue
            if !newValue { for track in _mutableTracks { track._isModified = false } }
        }
    }

    open override var defaultMediaDataStorage: AVMediaDataStorage? {
        get { _storage }
        set { _storage = newValue }
    }

    open override var preferredRate: Float {
        get { _preferredRate }
        set { _preferredRate = newValue; _changed() }
    }

    open override var preferredVolume: Float {
        get { _preferredVolume }
        set { _preferredVolume = newValue; _changed() }
    }

    open override var preferredTransform: CGAffineTransform {
        get { _preferredTransform }
        set { _preferredTransform = newValue; _changed() }
    }

    open override var metadata: [AVMetadataItem] {
        get { _metadata }
        set { _metadata = newValue; _changed() }
    }

    // MARK: Tracks

    /// Adds an empty track with the settings (size, transform, language, volume, time scale) of `track`.
    @discardableResult
    open func addMutableTrack(withMediaType mediaType: AVMediaType, copySettingsFrom track: AVAssetTrack?,
                              options: [String: Any]? = nil) -> AVMutableMovieTrack? {
        var info = _TrackInfo()
        info.trackID = unusedTrackID()
        info.mediaType = mediaType
        info.volume = mediaType == .audio ? 1 : 0
        info.timescale = _timescale
        if let track {
            info.naturalSize = track._info.naturalSize
            info.preferredTransform = track._info.preferredTransform
            info.languageCode = track._info.languageCode
            info.extendedLanguageTag = track._info.extendedLanguageTag
            info.volume = track._info.volume
            info.timescale = track._info.timescale
        }
        info.timeRange = CMTimeRange(start: .zero, duration: .zero)
        let movieTrack = AVMutableMovieTrack(asset: self, info: info)
        movieTrack._mediaDataStorage = _storage
        _mutableTracks.append(movieTrack)
        _changed()
        return movieTrack
    }

    @discardableResult
    open func addMutableTracksCopyingSettings(from existingTracks: [AVAssetTrack], options: [String: Any]? = nil) -> [AVMutableMovieTrack] {
        existingTracks.compactMap { addMutableTrack(withMediaType: $0.mediaType, copySettingsFrom: $0, options: options) }
    }

    /// The first track of the same media type.
    @discardableResult
    open func mutableTrack(compatibleWith track: AVAssetTrack) -> AVMutableMovieTrack? {
        _mutableTracks.first { $0.mediaType == track.mediaType }
    }

    open func removeTrack(_ track: AVMovieTrack) {
        _mutableTracks.removeAll { $0 === track }
        _changed()
    }

    // MARK: Editing

    /// Inserts `timeRange` of all the asset's tracks at `startTime`, as `AVMutableComposition` does. The segments
    /// refer to the asset's media; `copySampleData` is ignored, as AndroidKit doesn't write sample data.
    open func insertTimeRange(_ timeRange: CMTimeRange, of asset: AVAsset, at startTime: CMTime, copySampleData: Bool) throws {
        let sources = asset._tracks().filter { $0._info.isEnabled }
        guard !sources.isEmpty else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed",
                                                          NSLocalizedFailureReasonErrorKey: "The asset has no tracks"])
        }
        var used: [AVMutableMovieTrack] = []
        var duration = CMTime.zero
        for source in sources {
            let target = _mutableTracks.first { $0.mediaType == source.mediaType && !used.contains($0) }
                ?? addMutableTrack(withMediaType: source.mediaType, copySettingsFrom: source)!
            let before = target._editList.end
            try target.insertTimeRange(timeRange, of: source, at: startTime, copySampleData: copySampleData)
            duration = max(duration, target._editList.end - max(before, startTime))
            used.append(target)
        }
        for track in _mutableTracks where !used.contains(track) && startTime < track._editList.end {
            track.insertEmptyTimeRange(CMTimeRange(start: startTime, duration: duration))
        }
        _changed()
    }

    open func insertEmptyTimeRange(_ timeRange: CMTimeRange) {
        for track in _mutableTracks { track.insertEmptyTimeRange(timeRange) }
        _changed()
    }

    open func removeTimeRange(_ timeRange: CMTimeRange) {
        for track in _mutableTracks { track.removeTimeRange(timeRange) }
        _changed()
    }

    open func scale(_ timeRange: CMTimeRange, toDuration duration: CMTime) {
        for track in _mutableTracks { track.scaleTimeRange(timeRange, toDuration: duration) }
        _changed()
    }

    // MARK: Asset

    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVMutableMovieTrack? { _mutableTracks.first { $0.trackID == trackID } }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVMutableMovieTrack? {
        _mutableTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID,
                                 completionHandler: @escaping @Sendable (AVMutableMovieTrack?, (any Error)?) -> Void) {
        let found = _mutableTracks.first { $0.trackID == trackID }
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    public func tracks(withMediaType mediaType: AVMediaType) -> [AVMutableMovieTrack] { _mutableTracks.filter { $0.mediaType == mediaType } }

    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVMutableMovieTrack] {
        _mutableTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVMutableMovieTrack] { tracks(withMediaType: mediaType) }

    public func loadTracks(withMediaType mediaType: AVMediaType, completionHandler: @escaping @Sendable ([AVMutableMovieTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaType: mediaType)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVMutableMovieTrack] {
        tracks(withMediaCharacteristic: mediaCharacteristic)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVMutableMovieTrack]?, (any Error)?) -> Void) {
        let found = tracks(withMediaCharacteristic: mediaCharacteristic)
        DispatchQueue.global().async { completionHandler(found, nil) }
    }

    open override func unusedTrackID() -> CMPersistentTrackID { (_mutableTracks.map(\.trackID).max() ?? 0) + 1 }

    open override var duration: CMTime { _movieDuration }
    open override var overallDurationHint: CMTime { _movieDuration }
    open override var minimumTimeOffsetFromLive: CMTime { .invalid }
    open override var providesPreciseDurationAndTiming: Bool { true }
    open override var trackGroups: [AVAssetTrackGroup] { [] }
    open override var creationDate: AVMetadataItem? { _metadata.first { $0.commonKey == .commonKeyCreationDate }?._asCommon() }
    open override var lyrics: String? { _metadata.first { $0.identifier == .iTunesMetadataLyrics }?.stringValue }
    open override var commonMetadata: [AVMetadataItem] { _metadata.compactMap { $0._asCommon() } }
    open override var availableMetadataFormats: [AVMetadataFormat] { _AssetInfo.formats(of: _metadata) }
    open override var availableChapterLocales: [Locale] { [] }
    open override var availableMediaCharacteristicsWithMediaSelectionOptions: [AVMediaCharacteristic] { [] }
    open override var hasProtectedContent: Bool { false }
    open override var canContainFragments: Bool { false }
    open override var containsFragments: Bool { false }
    open override var isPlayable: Bool { _mutableTracks.allSatisfy(\.isPlayable) }
    open override var isExportable: Bool { _exportSource != nil }
    open override var isReadable: Bool { !_mutableTracks.isEmpty && (try? _describe().get().isLocal) == true }
    open override var isComposable: Bool { true }
    open override var isCompatibleWithSavedPhotosAlbum: Bool { _mutableTracks.contains { $0.mediaType == .video } }
    open override var isCompatibleWithAirPlayVideo: Bool { false }
    open override func metadata(forFormat format: AVMetadataFormat) -> [AVMetadataItem] { _metadata.filter { $0._format == format } }
    open override func chapterMetadataGroups(withTitleLocale locale: Locale, containingItemsWithCommonKeys commonKeys: [AVMetadataKey]?) -> [AVTimedMetadataGroup] { [] }
    open override func chapterMetadataGroups(bestMatchingPreferredLanguages preferredLanguages: [String]) -> [AVTimedMetadataGroup] { [] }

    /// The file and range an export copies, when every track plays one unscaled stretch of the same local file.
    var _exportSource: (url: URL, range: CMTimeRange)? { _singleSource(_mutableTracks.filter { $0._info.isEnabled }.map(\._editList)) }
    @available(*, deprecated, message: "Use loadMediaSelectionGroup(for:) instead")
    open override func mediaSelectionGroup(forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> AVMediaSelectionGroup? {
        _group(for: mediaCharacteristic)
    }
    @available(*, deprecated, message: "Use load(.preferredMediaSelection) instead")
    open override var preferredMediaSelection: AVMediaSelection { _preferredSelection() }
    @available(*, deprecated, message: "Use load(.allMediaSelections) instead")
    open override var allMediaSelections: [AVMediaSelection] { _allSelections() }
}

extension _AVTypedTracks where Self: AVMutableMovie {
    public var tracks: [AVMutableMovieTrack] { _mutableTracks }
}

/// The file and range that all the edit lists play, when each plays one unscaled stretch of it from the start.
func _singleSource(_ lists: [_EditList]) -> (url: URL, range: CMTimeRange)? {
    var found: (url: URL, range: CMTimeRange)?
    for list in lists {
        let edits = list.edits.filter { !$0.isEmpty }
        guard edits.count == 1, let edit = edits.first, let source = edit.source, let url = edit.url, url.isFileURL,
              edit.target.start == .zero, source.duration == edit.target.duration else { return nil }
        if let found, found.url != url || found.range != source { return nil }
        found = (url, source)
    }
    return found
}

/// A track of a mutable movie: segments of other tracks' media, with the track's own settings.
open class AVMutableMovieTrack: AVMovieTrack, _EditedTrack, @unchecked Sendable {
    var _editList = _EditList()
    /// The track's own media, for a track read from a file.
    var _media: (url: URL, info: _TrackInfo)?
    var _isModified = false
    var _layer = 0
    var _cleanAperture: CGSize = .zero
    var _productionAperture: CGSize = .zero
    var _encodedPixels: CGSize = .zero
    var _chunkSize = 1024 * 1024
    var _chunkDuration = CMTime(value: 1, timescale: 1)
    var _chunkAlignment = 0
    var _sampleReferenceBaseURL: URL?

    override init(asset: AVAsset?, info: _TrackInfo) {
        super.init(asset: asset, info: info)
    }

    init(copying track: AVMutableMovieTrack, into movie: AVMutableMovie) {
        super.init(asset: movie, info: track._info)
        _editList = track._editList
        _media = track._media
        _alternateGroupID = track._alternateGroupID
        _mediaDataStorage = track._mediaDataStorage
        _layer = track._layer
        _cleanAperture = track._cleanAperture
        _productionAperture = track._productionAperture
        _encodedPixels = track._encodedPixels
    }

    /// A track playing all of `source`'s media.
    init(source: AVMovieTrack, into movie: AVMutableMovie) {
        super.init(asset: movie, info: source._info)
        let range = source._info.timeRange
        if let url = source.asset?._source {
            _media = (url, source._info)
            if range.isValid, range.duration > .zero {
                _editList.edits = [_Edit(source: range, target: range, url: url, trackID: source.trackID, sourceInfo: source._info)]
            }
        }
        _mediaDataStorage = source._mediaDataStorage
    }

    func _edited() {
        _isModified = true
        _info.adopt(_editList)
        (asset as? AVMutableMovie)?._changed()
    }

    override func _segmentList() -> [AVAssetTrackSegment] {
        _editList.edits.map { AVAssetTrackSegment(_timeMapping: $0.mapping, isEmpty: $0.isEmpty) }
    }

    // MARK: Settings

    open override var alternateGroupID: Int {
        get { _alternateGroupID }
        set { _alternateGroupID = newValue; _isModified = true }
    }

    open override var mediaDataStorage: AVMediaDataStorage? {
        get { _mediaDataStorage }
        set { _mediaDataStorage = newValue }
    }

    open override var isEnabled: Bool {
        get { _info.isEnabled }
        set { _info.isEnabled = newValue; _isModified = true }
    }

    open override var languageCode: String? {
        get { _info.languageCode }
        set { _info.languageCode = newValue; _isModified = true }
    }

    open override var extendedLanguageTag: String? {
        get { _info.extendedLanguageTag }
        set { _info.extendedLanguageTag = newValue; _isModified = true }
    }

    open override var naturalSize: CGSize {
        get { _info.naturalSize }
        set { _info.naturalSize = newValue; _isModified = true }
    }

    open override var preferredTransform: CGAffineTransform {
        get { _info.preferredTransform }
        set { _info.preferredTransform = newValue; _isModified = true }
    }

    open override var preferredVolume: Float {
        get { _info.volume }
        set { _info.volume = newValue; _isModified = true }
    }

    open override var metadata: [AVMetadataItem] {
        get { _info.metadata }
        set { _info.metadata = newValue; _isModified = true }
    }

    /// The time scale of the track's media.
    open var timescale: CMTimeScale {
        get { _info.timescale }
        set { if newValue > 0 { _info.timescale = newValue; _isModified = true } }
    }

    open var isModified: Bool {
        get { _isModified }
        set { _isModified = newValue }
    }

    open var layer: Int {
        get { _layer }
        set { _layer = newValue; _isModified = true }
    }

    open var cleanApertureDimensions: CGSize {
        get { _cleanAperture }
        set { _cleanAperture = newValue; _isModified = true }
    }

    open var productionApertureDimensions: CGSize {
        get { _productionAperture }
        set { _productionAperture = newValue; _isModified = true }
    }

    open var encodedPixelsDimensions: CGSize {
        get { _encodedPixels }
        set { _encodedPixels = newValue; _isModified = true }
    }

    open var preferredMediaChunkSize: Int {
        get { _chunkSize }
        set { _chunkSize = newValue }
    }

    open var preferredMediaChunkDuration: CMTime {
        get { _chunkDuration }
        set { _chunkDuration = newValue }
    }

    open var preferredMediaChunkAlignment: Int {
        get { _chunkAlignment }
        set { _chunkAlignment = newValue }
    }

    open var sampleReferenceBaseURL: URL? {
        get { _sampleReferenceBaseURL }
        set { _sampleReferenceBaseURL = newValue }
    }

    /// False: Android has no FairPlay.
    open var hasProtectedContent: Bool { false }
    /// False: AndroidKit has no sample cursors.
    open var canProvideSampleCursors: Bool { false }

    // MARK: Editing

    /// Inserts `timeRange` of the track's media at `startTime`, moving what's there later. The segment refers to
    /// the track's media; `copySampleData` is ignored.
    open func insertTimeRange(_ timeRange: CMTimeRange, of track: AVAssetTrack, at startTime: CMTime, copySampleData: Bool) throws {
        guard track.mediaType == mediaType else {
            throw AVError(.incompatibleAsset, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed",
                                                         NSLocalizedFailureReasonErrorKey: "A \(track.mediaType.rawValue) track can't go in a \(mediaType.rawValue) track"])
        }
        guard startTime.isNumeric, startTime >= .zero else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "The insertion time isn't valid"])
        }
        let edits = try _edits(of: track, in: timeRange)
        _editList.insert(edits, at: startTime, duration: edits.last?.target.end ?? .zero)
        _edited()
    }

    /// Plays `mediaTimeRange` of the track's own media over `trackTimeRange`; false when the track has no media of
    /// its own (one added with `addMutableTrack`, as AndroidKit doesn't append samples).
    @discardableResult
    open func insertMediaTimeRange(_ mediaTimeRange: CMTimeRange, into trackTimeRange: CMTimeRange) -> Bool {
        guard let media = _media, mediaTimeRange.isValid, mediaTimeRange.duration.isNumeric, mediaTimeRange.duration > .zero,
              trackTimeRange.isValid, trackTimeRange.start.isNumeric, trackTimeRange.duration.isNumeric, trackTimeRange.duration > .zero,
              media.info.timeRange.containsTimeRange(mediaTimeRange) else { return false }
        let edit = _Edit(source: mediaTimeRange, target: CMTimeRange(start: .zero, duration: trackTimeRange.duration), url: media.url,
                         trackID: media.info.trackID, sourceInfo: media.info)
        _editList.insert([edit], at: trackTimeRange.start, duration: trackTimeRange.duration)
        _edited()
        return true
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

    open func addTrackAssociation(to movieTrack: AVMovieTrack, type trackAssociationType: AVAssetTrack.AssociationType) {
        var ids = _info.associations[trackAssociationType] ?? []
        if !ids.contains(movieTrack.trackID) { ids.append(movieTrack.trackID) }
        _info.associations[trackAssociationType] = ids
        _isModified = true
    }

    open func removeTrackAssociation(to movieTrack: AVMovieTrack, type trackAssociationType: AVAssetTrack.AssociationType) {
        _info.associations[trackAssociationType]?.removeAll { $0 == movieTrack.trackID }
        if _info.associations[trackAssociationType]?.isEmpty == true { _info.associations[trackAssociationType] = nil }
        _isModified = true
    }

    // MARK: Track

    open override var segments: [AVAssetTrackSegment] { _segmentList() }
    open override func segment(forTrackTime trackTime: CMTime) -> AVAssetTrackSegment? { _closestSegment(_segmentList(), to: trackTime) }
    open override func samplePresentationTime(forTrackTime trackTime: CMTime) -> CMTime { _samplePresentationTime(trackTime) }
    open override var formatDescriptions: [Any] { _formatDescriptions() }
    open override var mediaPresentationTimeRange: CMTimeRange { _media?.info.timeRange ?? CMTimeRange(start: .zero, duration: .zero) }
    open override var mediaDecodeTimeRange: CMTimeRange { mediaPresentationTimeRange }
    open override var isPlayable: Bool { _editList.sources.allSatisfy(\.isDecodable) }
    open override var isDecodable: Bool { _editList.sources.allSatisfy(\.isDecodable) }
    /// Whether all its segments play the track's own media.
    open override var isSelfContained: Bool { _editList.edits.allSatisfy { $0.isEmpty || $0.url == _media?.url } }
    open override var totalSampleDataLength: Int64 { _info.totalSampleDataLength }
    open override var timeRange: CMTimeRange { _editList.timeRange }
    open override var naturalTimeScale: CMTimeScale { _info.timescale }
    open override var estimatedDataRate: Float { _info.estimatedDataRate }
    open override var hasAudioSampleDependencies: Bool { false }
    open override var nominalFrameRate: Float { _info.nominalFrameRate }
    open override var minFrameDuration: CMTime { _info.minFrameDuration }
    open override var requiresFrameReordering: Bool { _info.requiresFrameReordering }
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
}

// MARK: - Fragmented movies

/// A movie that may grow in fragments while it's read. A fragment minder re-reads it every `mindingInterval`.
open class AVFragmentedMovie: AVMovie, AVFragmentMinding, @unchecked Sendable {
    var _minderCount = 0

    public var isAssociatedWithFragmentMinder: Bool { _minderCount > 0 }

    override func _makeTracks(_ info: _AssetInfo) -> [AVAssetTrack] { info.tracks.map { AVFragmentedMovieTrack(asset: self, info: $0) } }

    var _fragmentedTracks: [AVFragmentedMovieTrack] { _tracks().compactMap { $0 as? AVFragmentedMovieTrack } }

    @available(*, deprecated, message: "Use loadTrack(withTrackID:) instead")
    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVFragmentedMovieTrack? {
        _fragmentedTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVFragmentedMovieTrack? {
        _ = try await _loadInfo()
        return _fragmentedTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID,
                                 completionHandler: @escaping @Sendable (AVFragmentedMovieTrack?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await loadTrack(withTrackID: trackID), nil) } catch { completionHandler(nil, error) }
        }
    }

    @available(*, deprecated, message: "Use loadTracks(withMediaType:) instead")
    public func tracks(withMediaType mediaType: AVMediaType) -> [AVFragmentedMovieTrack] { _fragmentedTracks.filter { $0.mediaType == mediaType } }

    @available(*, deprecated, message: "Use loadTracks(withMediaCharacteristic:) instead")
    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVFragmentedMovieTrack] {
        _fragmentedTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVFragmentedMovieTrack] {
        _ = try await _loadInfo()
        return _fragmentedTracks.filter { $0.mediaType == mediaType }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType,
                           completionHandler: @escaping @Sendable ([AVFragmentedMovieTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaType: mediaType) as [AVFragmentedMovieTrack] }, completionHandler)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVFragmentedMovieTrack] {
        _ = try await _loadInfo()
        return _fragmentedTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVFragmentedMovieTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaCharacteristic: mediaCharacteristic) as [AVFragmentedMovieTrack] },
                          completionHandler)
    }
}

extension _AVTypedTracks where Self: AVFragmentedMovie {
    public var tracks: [AVFragmentedMovieTrack] { _fragmentedTracks }
}

/// A track of a fragmented movie.
open class AVFragmentedMovieTrack: AVMovieTrack, @unchecked Sendable {}

/// An asset that may grow in fragments while it's read. A fragment minder re-reads it every `mindingInterval`.
open class AVFragmentedAsset: AVURLAsset, AVFragmentMinding, _AVTypedTracks, @unchecked Sendable {
    var _minderCount = 0

    public var isAssociatedWithFragmentMinder: Bool { _minderCount > 0 }

    override func _makeTracks(_ info: _AssetInfo) -> [AVAssetTrack] { info.tracks.map { AVFragmentedAssetTrack(asset: self, info: $0) } }

    var _fragmentedTracks: [AVFragmentedAssetTrack] { _tracks().compactMap { $0 as? AVFragmentedAssetTrack } }

    @available(*, deprecated, message: "Use loadTrack(withTrackID:) instead")
    open override func track(withTrackID trackID: CMPersistentTrackID) -> AVFragmentedAssetTrack? {
        _fragmentedTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVFragmentedAssetTrack? {
        _ = try await _loadInfo()
        return _fragmentedTracks.first { $0.trackID == trackID }
    }

    open override func loadTrack(withTrackID trackID: CMPersistentTrackID,
                                 completionHandler: @escaping @Sendable (AVFragmentedAssetTrack?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await loadTrack(withTrackID: trackID), nil) } catch { completionHandler(nil, error) }
        }
    }

    @available(*, deprecated, message: "Use loadTracks(withMediaType:) instead")
    public func tracks(withMediaType mediaType: AVMediaType) -> [AVFragmentedAssetTrack] { _fragmentedTracks.filter { $0.mediaType == mediaType } }

    @available(*, deprecated, message: "Use loadTracks(withMediaCharacteristic:) instead")
    public func tracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> [AVFragmentedAssetTrack] {
        _fragmentedTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVFragmentedAssetTrack] {
        _ = try await _loadInfo()
        return _fragmentedTracks.filter { $0.mediaType == mediaType }
    }

    public func loadTracks(withMediaType mediaType: AVMediaType,
                           completionHandler: @escaping @Sendable ([AVFragmentedAssetTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaType: mediaType) as [AVFragmentedAssetTrack] }, completionHandler)
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVFragmentedAssetTrack] {
        _ = try await _loadInfo()
        return _fragmentedTracks.filter { $0._info.characteristics.contains(mediaCharacteristic) }
    }

    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic,
                           completionHandler: @escaping @Sendable ([AVFragmentedAssetTrack]?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.loadTracks(withMediaCharacteristic: mediaCharacteristic) as [AVFragmentedAssetTrack] },
                          completionHandler)
    }
}

extension _AVTypedTracks where Self: AVFragmentedAsset {
    @available(*, deprecated, message: "Use load(.tracks) instead")
    public var tracks: [AVFragmentedAssetTrack] { _fragmentedTracks }
}

/// A track of a fragmented asset.
open class AVFragmentedAssetTrack: AVAssetTrack, @unchecked Sendable {}

// MARK: - Minders

/// Re-reads fragmented assets every `mindingInterval` seconds, so that their duration and tracks follow a file
/// that's still being written. Posts `AVFragmentedMovieDurationDidChange` for a movie whose duration changed.
open class AVFragmentedAssetMinder: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var _assets: [any AVAsset & AVFragmentMinding] = []
    private var _interval: TimeInterval
    private var _timer: DispatchSourceTimer?

    public init(asset: any AVAsset & AVFragmentMinding, mindingInterval: TimeInterval) {
        _interval = mindingInterval
        super.init()
        addFragmentedAsset(asset)
    }

    public override init() {
        _interval = 10
        super.init()
    }

    deinit { _timer?.cancel() }

    open var mindingInterval: TimeInterval {
        get { lock.withLock { _interval } }
        set {
            lock.withLock { _interval = max(newValue, 0.1) }
            _reschedule()
        }
    }

    open var assets: [any AVAsset & AVFragmentMinding] { lock.withLock { _assets } }

    open func addFragmentedAsset(_ asset: any AVAsset & AVFragmentMinding) {
        let added = lock.withLock { () -> Bool in
            guard !_assets.contains(where: { $0 === asset }) else { return false }
            _assets.append(asset)
            return true
        }
        guard added else { return }
        Self._mind(asset, by: 1)
        _reschedule()
    }

    open func removeFragmentedAsset(_ asset: any AVAsset & AVFragmentMinding) {
        let removed = lock.withLock { () -> Bool in
            guard let i = _assets.firstIndex(where: { $0 === asset }) else { return false }
            _assets.remove(at: i)
            return true
        }
        if removed { Self._mind(asset, by: -1) }
        _reschedule()
    }

    private static func _mind(_ asset: any AVAsset & AVFragmentMinding, by change: Int) {
        if let movie = asset as? AVFragmentedMovie { movie._minderCount += change }
        if let fragmented = asset as? AVFragmentedAsset { fragmented._minderCount += change }
    }

    private func _reschedule() {
        let (interval, empty) = lock.withLock { (_interval, _assets.isEmpty) }
        _timer?.cancel()
        _timer = nil
        guard !empty else { return }
        let timer = DispatchSource.makeTimerSource(queue: _AssetLoader.queue)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self] in self?._tick() }
        timer.resume()
        _timer = timer
    }

    /// Reads each asset again, and says when a movie's duration changed.
    func _tick() {
        for asset in assets {
            let before = asset._infoNow()?.duration
            asset._invalidateInfo()
            let after = asset._infoNow()?.duration
            if before != after, asset is AVFragmentedMovie {
                NotificationCenter.default.post(name: .AVFragmentedMovieDurationDidChange, object: asset)
            }
        }
    }
}

/// A fragment minder of fragmented movies.
open class AVFragmentedMovieMinder: AVFragmentedAssetMinder, @unchecked Sendable {
    public init(movie: AVFragmentedMovie, mindingInterval: TimeInterval) {
        super.init(asset: movie, mindingInterval: mindingInterval)
    }

    open override var mindingInterval: TimeInterval {
        get { super.mindingInterval }
        set { super.mindingInterval = newValue }
    }

    open var movies: [AVFragmentedMovie] { assets.compactMap { $0 as? AVFragmentedMovie } }

    open func add(_ movie: AVFragmentedMovie) { addFragmentedAsset(movie) }

    open func remove(_ movie: AVFragmentedMovie) { removeFragmentedAsset(movie) }
}
