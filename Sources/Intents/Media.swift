// SiriKit's media domain: playing, adding, searching and rating media items, and photo search and playback.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// Asks the app to add media.
open class INAddMediaIntent: INIntent, @unchecked Sendable {
    open internal(set) var mediaItems: [INMediaItem]?
    open internal(set) var mediaSearch: INMediaSearch?
    open internal(set) var mediaDestination: INMediaDestination?

    public override init() {
        super.init()
    }

    public init(mediaItems: [INMediaItem]?, mediaSearch: INMediaSearch?, mediaDestination: INMediaDestination?) {
        super.init()
        self.mediaItems = mediaItems
        self.mediaSearch = mediaSearch
        self.mediaDestination = mediaDestination
    }
}

/// Handles `INAddMediaIntent`.
public protocol INAddMediaIntentHandling: NSObjectProtocol {
    func handle(intent: INAddMediaIntent, completion: @escaping @Sendable (INAddMediaIntentResponse) -> Void)
    func handle(intent: INAddMediaIntent) async -> INAddMediaIntentResponse
    func confirm(intent: INAddMediaIntent, completion: @escaping @Sendable (INAddMediaIntentResponse) -> Void)
    func confirm(intent: INAddMediaIntent) async -> INAddMediaIntentResponse
    func resolveMediaItems(
        for intent: INAddMediaIntent,
        with completion: @escaping @Sendable ([INAddMediaMediaItemResolutionResult]) -> Void
    )
    func resolveMediaItems(for intent: INAddMediaIntent) async -> [INAddMediaMediaItemResolutionResult]
    func resolveMediaDestination(
        for intent: INAddMediaIntent,
        with completion: @escaping @Sendable (INAddMediaMediaDestinationResolutionResult) -> Void
    )
    func resolveMediaDestination(for intent: INAddMediaIntent) async -> INAddMediaMediaDestinationResolutionResult
}

extension INAddMediaIntentHandling {
    public func handle(intent: INAddMediaIntent) async -> INAddMediaIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(intent: INAddMediaIntent, completion: @escaping @Sendable (INAddMediaIntentResponse) -> Void) {
        completion(INAddMediaIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INAddMediaIntent) async -> INAddMediaIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveMediaItems(
        for intent: INAddMediaIntent,
        with completion: @escaping @Sendable ([INAddMediaMediaItemResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveMediaItems(for intent: INAddMediaIntent) async -> [INAddMediaMediaItemResolutionResult] {
        await awaitCompletion { resolveMediaItems(for: intent, with: $0) }
    }

    public func resolveMediaDestination(
        for intent: INAddMediaIntent,
        with completion: @escaping @Sendable (INAddMediaMediaDestinationResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveMediaDestination(
        for intent: INAddMediaIntent
    ) async -> INAddMediaMediaDestinationResolutionResult
    {
        await awaitCompletion { resolveMediaDestination(for: intent, with: $0) }
    }
}

/// The reply to `INAddMediaIntent`, with its result code.
open class INAddMediaIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INAddMediaIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INAddMediaIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INAddMediaIntentResponse`.
public enum INAddMediaIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case handleInApp = 4
    case failure = 5
    case failureRequiringAppLaunch = 6
}

/// What a handler decided about an add media media destination parameter.
open class INAddMediaMediaDestinationResolutionResult: INMediaDestinationResolutionResult, @unchecked Sendable {
    public convenience init(mediaDestinationResolutionResult: INMediaDestinationResolutionResult) {
        self.init()
        outcome = mediaDestinationResolutionResult.outcome
        values = mediaDestinationResolutionResult.values
        reason = mediaDestinationResolutionResult.reason
    }

    open class func unsupported(forReason reason: INAddMediaMediaDestinationUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take an add media media destination value.
public enum INAddMediaMediaDestinationUnsupportedReason: Int, @unchecked Sendable {
    case playlistNameNotFound = 1
    case playlistNotEditable = 2
}

/// What a handler decided about an add media media item parameter.
open class INAddMediaMediaItemResolutionResult: INMediaItemResolutionResult, @unchecked Sendable {
    public convenience init(mediaItemResolutionResult: INMediaItemResolutionResult) {
        self.init()
        outcome = mediaItemResolutionResult.outcome
        values = mediaItemResolutionResult.values
        reason = mediaItemResolutionResult.reason
    }

    open class func successes(with resolvedMediaItems: [INMediaItem]) -> [INAddMediaMediaItemResolutionResult] {
        resolvedMediaItems.map { make(.success, [$0]) }
    }

    open class func unsupported(forReason reason: INAddMediaMediaItemUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take an add media media item value.
public enum INAddMediaMediaItemUnsupportedReason: Int, @unchecked Sendable {
    case loginRequired = 1
    case subscriptionRequired = 2
    case unsupportedMediaType = 3
    case explicitContentSettings = 4
    case cellularDataSettings = 5
    case restrictedContent = 6
    case serviceUnavailable = 7
    case regionRestriction = 8
}

/// The possible media affinity type values.
public enum INMediaAffinityType: Int, @unchecked Sendable {
    case unknown = 0
    case like = 1
    case dislike = 2
}

/// What a handler decided about a media affinity type parameter.
open class INMediaAffinityTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMediaAffinityType: INMediaAffinityType) -> Self {
        make(.success, [resolvedMediaAffinityType])
    }

    open class func confirmationRequired(with mediaAffinityTypeToConfirm: INMediaAffinityType) -> Self {
        make(.confirmationRequired, [mediaAffinityTypeToConfirm])
    }
}

/// What a handler decided about a media destination parameter.
open class INMediaDestinationResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMediaDestination: INMediaDestination) -> Self {
        make(.success, [resolvedMediaDestination])
    }

    open class func disambiguation(with mediaDestinationsToDisambiguate: [INMediaDestination]) -> Self {
        make(.disambiguation, mediaDestinationsToDisambiguate)
    }

    open class func confirmationRequired(with mediaDestinationToConfirm: INMediaDestination?) -> Self {
        make(.confirmationRequired, mediaDestinationToConfirm.map { [$0] } ?? [])
    }
}

/// The possible media destination type values.
public enum INMediaDestinationType: Int, @unchecked Sendable {
    case unknown = 0
    case library = 1
    case playlist = 2
}

/// A media item, as intents carry it.
open class INMediaItem: NSObject, @unchecked Sendable {
    open internal(set) var identifier: String?
    open internal(set) var title: String?
    open internal(set) var type: INMediaItemType = .unknown
    open internal(set) var artwork: INImage?
    open internal(set) var artist: String?

    override init() {
        super.init()
    }

    public init(identifier: String?, title: String?, type: INMediaItemType, artwork: INImage?, artist: String?) {
        super.init()
        self.identifier = identifier
        self.title = title
        self.type = type
        self.artwork = artwork
        self.artist = artist
    }

    public init(identifier: String?, title: String?, type: INMediaItemType, artwork: INImage?) {
        super.init()
        self.identifier = identifier
        self.title = title
        self.type = type
        self.artwork = artwork
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INMediaItem else { return false }
        return identifier == other.identifier
            && title == other.title
            && type == other.type
            && artwork == other.artwork
            && artist == other.artist
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(identifier)
        hasher.combine(title)
        hasher.combine(type)
        hasher.combine(artist)
        return hasher.finalize()
    }
}

/// What a handler decided about a media item parameter.
open class INMediaItemResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMediaItem: INMediaItem) -> Self {
        make(.success, [resolvedMediaItem])
    }

    open class func successes(with resolvedMediaItems: [INMediaItem]) -> [INMediaItemResolutionResult] {
        resolvedMediaItems.map { make(.success, [$0]) }
    }

    open class func disambiguation(with mediaItemsToDisambiguate: [INMediaItem]) -> Self {
        make(.disambiguation, mediaItemsToDisambiguate)
    }

    open class func confirmationRequired(with mediaItemToConfirm: INMediaItem?) -> Self {
        make(.confirmationRequired, mediaItemToConfirm.map { [$0] } ?? [])
    }
}

/// The possible media item type values.
public enum INMediaItemType: Int, @unchecked Sendable {
    case unknown = 0
    case song = 1
    case album = 2
    case artist = 3
    case genre = 4
    case playlist = 5
    case podcastShow = 6
    case podcastEpisode = 7
    case podcastPlaylist = 8
    case musicStation = 9
    case audioBook = 10
    case movie = 11
    case tvShow = 12
    case tvShowEpisode = 13
    case musicVideo = 14
    case podcastStation = 15
    case radioStation = 16
    case station = 17
    case music = 18
    case algorithmicRadioStation = 19
    case news = 20
}

/// The possible media reference values.
public enum INMediaReference: Int, @unchecked Sendable {
    case unknown = 0
    case currentlyPlaying = 1
    case my = 2
}

/// A media search, as intents carry it.
open class INMediaSearch: NSObject, @unchecked Sendable {
    var _activityNames: [String]?
    @available(*, deprecated)
    open var activityNames: [String]? { _activityNames }
    open internal(set) var mediaType: INMediaItemType = .unknown
    open internal(set) var sortOrder: INMediaSortOrder = .unknown
    open internal(set) var mediaName: String?
    open internal(set) var artistName: String?
    open internal(set) var albumName: String?
    open internal(set) var genreNames: [String]?
    open internal(set) var moodNames: [String]?
    open internal(set) var releaseDate: INDateComponentsRange?
    open internal(set) var reference: INMediaReference = .unknown
    open internal(set) var mediaIdentifier: String?

    override init() {
        super.init()
    }

    public init(
        mediaType: INMediaItemType = .unknown, sortOrder: INMediaSortOrder = .unknown, mediaName: String? = nil,
        artistName: String? = nil, albumName: String? = nil, genreNames: [String]? = nil, moodNames: [String]? = nil,
        releaseDate: INDateComponentsRange? = nil, reference: INMediaReference = .unknown,
        mediaIdentifier: String? = nil
    ) {
        super.init()
        self.mediaType = mediaType
        self.sortOrder = sortOrder
        self.mediaName = mediaName
        self.artistName = artistName
        self.albumName = albumName
        self.genreNames = genreNames
        self.moodNames = moodNames
        self.releaseDate = releaseDate
        self.reference = reference
        self.mediaIdentifier = mediaIdentifier
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INMediaSearch else { return false }
        return _activityNames == other._activityNames
            && mediaType == other.mediaType
            && sortOrder == other.sortOrder
            && mediaName == other.mediaName
            && artistName == other.artistName
            && albumName == other.albumName
            && genreNames == other.genreNames
            && moodNames == other.moodNames
            && releaseDate == other.releaseDate
            && reference == other.reference
            && mediaIdentifier == other.mediaIdentifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(mediaType)
        hasher.combine(sortOrder)
        hasher.combine(mediaName)
        hasher.combine(artistName)
        return hasher.finalize()
    }
}

/// The possible media sort order values.
public enum INMediaSortOrder: Int, @unchecked Sendable {
    case unknown = 0
    case newest = 1
    case oldest = 2
    case best = 3
    case worst = 4
    case popular = 5
    case unpopular = 6
    case trending = 7
    case recommended = 8
}

/// A set of photo attribute options.
@available(*, deprecated)
public struct INPhotoAttributeOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var photo: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 1) }
    public static var video: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 2) }
    public static var GIF: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 4) }
    public static var flash: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 8) }
    public static var landscapeOrientation: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 16) }
    public static var portraitOrientation: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 32) }
    public static var favorite: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 64) }
    public static var selfie: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 128) }
    public static var frontFacingCamera: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 256) }
    public static var screenshot: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 512) }
    public static var burstPhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 1024) }
    public static var hdrPhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 2048) }
    public static var squarePhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 4096) }
    public static var panoramaPhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 8192) }
    public static var timeLapseVideo: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 16384) }
    public static var slowMotionVideo: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 32768) }
    public static var noirFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 65536) }
    public static var chromeFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 131072) }
    public static var instantFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 262144) }
    public static var tonalFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 524288) }
    public static var transferFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 1048576) }
    public static var monoFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 2097152) }
    public static var fadeFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 4194304) }
    public static var processFilter: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 8388608) }
    public static var portraitPhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 16777216) }
    public static var livePhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 33554432) }
    public static var loopPhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 67108864) }
    public static var bouncePhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 134217728) }
    public static var longExposurePhoto: INPhotoAttributeOptions { INPhotoAttributeOptions(rawValue: 268435456) }
}

/// A photos domain handling, as intents carry it.
@available(*, deprecated)
public protocol INPhotosDomainHandling: INSearchForPhotosIntentHandling, INStartPhotoPlaybackIntentHandling {
}

/// Asks the app to play media.
open class INPlayMediaIntent: INIntent, @unchecked Sendable {
    public final internal(set) var playShuffled: Bool?
    public final internal(set) var resumePlayback: Bool?
    public final internal(set) var playbackSpeed: Double?
    open internal(set) var mediaItems: [INMediaItem]?
    open internal(set) var mediaContainer: INMediaItem?
    open internal(set) var playbackRepeatMode: INPlaybackRepeatMode = .unknown
    open internal(set) var playbackQueueLocation: INPlaybackQueueLocation = .unknown
    open internal(set) var mediaSearch: INMediaSearch?

    public override init() {
        super.init()
    }

    public init(
        mediaItems: [INMediaItem]? = nil, mediaContainer: INMediaItem? = nil, playShuffled: Bool? = nil,
        playbackRepeatMode: INPlaybackRepeatMode = .unknown, resumePlayback: Bool? = nil,
        playbackQueueLocation: INPlaybackQueueLocation = .unknown, playbackSpeed: Double? = nil,
        mediaSearch: INMediaSearch? = nil
    ) {
        super.init()
        self.mediaItems = mediaItems
        self.mediaContainer = mediaContainer
        self.playShuffled = playShuffled
        self.playbackRepeatMode = playbackRepeatMode
        self.resumePlayback = resumePlayback
        self.playbackQueueLocation = playbackQueueLocation
        self.playbackSpeed = playbackSpeed
        self.mediaSearch = mediaSearch
    }
}

/// Handles `INPlayMediaIntent`.
public protocol INPlayMediaIntentHandling: NSObjectProtocol {
    func handle(intent: INPlayMediaIntent, completion: @escaping @Sendable (INPlayMediaIntentResponse) -> Void)
    func handle(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse
    func confirm(intent: INPlayMediaIntent, completion: @escaping @Sendable (INPlayMediaIntentResponse) -> Void)
    func confirm(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse
    func resolveMediaItems(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable ([INPlayMediaMediaItemResolutionResult]) -> Void
    )
    func resolveMediaItems(for intent: INPlayMediaIntent) async -> [INPlayMediaMediaItemResolutionResult]
    func resolvePlayShuffled(
        for intent: INPlayMediaIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolvePlayShuffled(for intent: INPlayMediaIntent) async -> INBooleanResolutionResult
    func resolvePlaybackRepeatMode(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlaybackRepeatModeResolutionResult) -> Void
    )
    func resolvePlaybackRepeatMode(for intent: INPlayMediaIntent) async -> INPlaybackRepeatModeResolutionResult
    func resolveResumePlayback(
        for intent: INPlayMediaIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveResumePlayback(for intent: INPlayMediaIntent) async -> INBooleanResolutionResult
    func resolvePlaybackQueueLocation(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlaybackQueueLocationResolutionResult) -> Void
    )
    func resolvePlaybackQueueLocation(for intent: INPlayMediaIntent) async -> INPlaybackQueueLocationResolutionResult
    func resolvePlaybackSpeed(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlayMediaPlaybackSpeedResolutionResult) -> Void
    )
    func resolvePlaybackSpeed(for intent: INPlayMediaIntent) async -> INPlayMediaPlaybackSpeedResolutionResult
}

extension INPlayMediaIntentHandling {
    public func handle(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INPlayMediaIntent, completion: @escaping @Sendable (INPlayMediaIntentResponse) -> Void
    ) {
        completion(INPlayMediaIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveMediaItems(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable ([INPlayMediaMediaItemResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveMediaItems(for intent: INPlayMediaIntent) async -> [INPlayMediaMediaItemResolutionResult] {
        await awaitCompletion { resolveMediaItems(for: intent, with: $0) }
    }

    public func resolvePlayShuffled(
        for intent: INPlayMediaIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePlayShuffled(for intent: INPlayMediaIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolvePlayShuffled(for: intent, with: $0) }
    }

    public func resolvePlaybackRepeatMode(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlaybackRepeatModeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePlaybackRepeatMode(for intent: INPlayMediaIntent) async -> INPlaybackRepeatModeResolutionResult {
        await awaitCompletion { resolvePlaybackRepeatMode(for: intent, with: $0) }
    }

    public func resolveResumePlayback(
        for intent: INPlayMediaIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveResumePlayback(for intent: INPlayMediaIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveResumePlayback(for: intent, with: $0) }
    }

    public func resolvePlaybackQueueLocation(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlaybackQueueLocationResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePlaybackQueueLocation(
        for intent: INPlayMediaIntent
    ) async -> INPlaybackQueueLocationResolutionResult
    {
        await awaitCompletion { resolvePlaybackQueueLocation(for: intent, with: $0) }
    }

    public func resolvePlaybackSpeed(
        for intent: INPlayMediaIntent,
        with completion: @escaping @Sendable (INPlayMediaPlaybackSpeedResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePlaybackSpeed(for intent: INPlayMediaIntent) async -> INPlayMediaPlaybackSpeedResolutionResult {
        await awaitCompletion { resolvePlaybackSpeed(for: intent, with: $0) }
    }
}

/// The reply to `INPlayMediaIntent`, with its result code.
open class INPlayMediaIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INPlayMediaIntentResponseCode = .unspecified
    open var nowPlayingInfo: [String : Any]?

    override init() {
        super.init()
    }

    public init(code: INPlayMediaIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INPlayMediaIntentResponse`.
public enum INPlayMediaIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case inProgress = 3
    case success = 4
    case handleInApp = 5
    case failure = 6
    case failureRequiringAppLaunch = 7
    case failureUnknownMediaType = 8
    case failureNoUnplayedContent = 9
    case failureRestrictedContent = 10
    case failureMaxStreamLimitReached = 11
}

/// What a handler decided about a play media media item parameter.
open class INPlayMediaMediaItemResolutionResult: INMediaItemResolutionResult, @unchecked Sendable {
    public convenience init(mediaItemResolutionResult: INMediaItemResolutionResult) {
        self.init()
        outcome = mediaItemResolutionResult.outcome
        values = mediaItemResolutionResult.values
        reason = mediaItemResolutionResult.reason
    }

    open class func successes(with resolvedMediaItems: [INMediaItem]) -> [INPlayMediaMediaItemResolutionResult] {
        resolvedMediaItems.map { make(.success, [$0]) }
    }

    open class func unsupported(forReason reason: INPlayMediaMediaItemUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a play media media item value.
public enum INPlayMediaMediaItemUnsupportedReason: Int, @unchecked Sendable {
    case loginRequired = 1
    case subscriptionRequired = 2
    case unsupportedMediaType = 3
    case explicitContentSettings = 4
    case cellularDataSettings = 5
    case restrictedContent = 6
    case serviceUnavailable = 7
    case regionRestriction = 8
}

/// What a handler decided about a play media playback speed parameter.
open class INPlayMediaPlaybackSpeedResolutionResult: INDoubleResolutionResult, @unchecked Sendable {
    public convenience init(doubleResolutionResult: INDoubleResolutionResult) {
        self.init()
        outcome = doubleResolutionResult.outcome
        values = doubleResolutionResult.values
        reason = doubleResolutionResult.reason
    }

    open class func unsupported(forReason reason: INPlayMediaPlaybackSpeedUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a play media playback speed value.
public enum INPlayMediaPlaybackSpeedUnsupportedReason: Int, @unchecked Sendable {
    case belowMinimum = 1
    case aboveMaximum = 2
}

/// The possible playback queue location values.
public enum INPlaybackQueueLocation: Int, @unchecked Sendable {
    case unknown = 0
    case now = 1
    case next = 2
    case later = 3
}

/// What a handler decided about a playback queue location parameter.
open class INPlaybackQueueLocationResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPlaybackQueueLocation: INPlaybackQueueLocation) -> Self {
        make(.success, [resolvedPlaybackQueueLocation])
    }

    open class func confirmationRequired(with playbackQueueLocationToConfirm: INPlaybackQueueLocation) -> Self {
        make(.confirmationRequired, [playbackQueueLocationToConfirm])
    }
}

/// The possible playback repeat mode values.
public enum INPlaybackRepeatMode: Int, @unchecked Sendable {
    case unknown = 0
    case none = 1
    case all = 2
    case one = 3
}

/// What a handler decided about a playback repeat mode parameter.
open class INPlaybackRepeatModeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPlaybackRepeatMode: INPlaybackRepeatMode) -> Self {
        make(.success, [resolvedPlaybackRepeatMode])
    }

    open class func confirmationRequired(with playbackRepeatModeToConfirm: INPlaybackRepeatMode) -> Self {
        make(.confirmationRequired, [playbackRepeatModeToConfirm])
    }
}

/// Asks the app to search for media.
open class INSearchForMediaIntent: INIntent, @unchecked Sendable {
    open internal(set) var mediaItems: [INMediaItem]?
    open internal(set) var mediaSearch: INMediaSearch?

    public override init() {
        super.init()
    }

    public init(mediaItems: [INMediaItem]?, mediaSearch: INMediaSearch?) {
        super.init()
        self.mediaItems = mediaItems
        self.mediaSearch = mediaSearch
    }
}

/// Handles `INSearchForMediaIntent`.
public protocol INSearchForMediaIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForMediaIntent, completion: @escaping @Sendable (INSearchForMediaIntentResponse) -> Void
    )
    func handle(intent: INSearchForMediaIntent) async -> INSearchForMediaIntentResponse
    func confirm(
        intent: INSearchForMediaIntent, completion: @escaping @Sendable (INSearchForMediaIntentResponse) -> Void
    )
    func confirm(intent: INSearchForMediaIntent) async -> INSearchForMediaIntentResponse
    func resolveMediaItems(
        for intent: INSearchForMediaIntent,
        with completion: @escaping @Sendable ([INSearchForMediaMediaItemResolutionResult]) -> Void
    )
    func resolveMediaItems(for intent: INSearchForMediaIntent) async -> [INSearchForMediaMediaItemResolutionResult]
}

extension INSearchForMediaIntentHandling {
    public func handle(intent: INSearchForMediaIntent) async -> INSearchForMediaIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForMediaIntent, completion: @escaping @Sendable (INSearchForMediaIntentResponse) -> Void
    ) {
        completion(INSearchForMediaIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForMediaIntent) async -> INSearchForMediaIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveMediaItems(
        for intent: INSearchForMediaIntent,
        with completion: @escaping @Sendable ([INSearchForMediaMediaItemResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveMediaItems(
        for intent: INSearchForMediaIntent
    ) async -> [INSearchForMediaMediaItemResolutionResult]
    {
        await awaitCompletion { resolveMediaItems(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForMediaIntent`, with its result code.
open class INSearchForMediaIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSearchForMediaIntentResponseCode = .unspecified
    open var mediaItems: [INMediaItem]?

    override init() {
        super.init()
    }

    public init(code: INSearchForMediaIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForMediaIntentResponse`.
public enum INSearchForMediaIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case inProgress = 3
    case success = 4
    case failure = 5
    case failureRequiringAppLaunch = 6
}

/// What a handler decided about a search for media media item parameter.
open class INSearchForMediaMediaItemResolutionResult: INMediaItemResolutionResult, @unchecked Sendable {
    public convenience init(mediaItemResolutionResult: INMediaItemResolutionResult) {
        self.init()
        outcome = mediaItemResolutionResult.outcome
        values = mediaItemResolutionResult.values
        reason = mediaItemResolutionResult.reason
    }

    open class func successes(with resolvedMediaItems: [INMediaItem]) -> [INSearchForMediaMediaItemResolutionResult] {
        resolvedMediaItems.map { make(.success, [$0]) }
    }

    open class func unsupported(forReason reason: INSearchForMediaMediaItemUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a search for media media item value.
public enum INSearchForMediaMediaItemUnsupportedReason: Int, @unchecked Sendable {
    case loginRequired = 1
    case subscriptionRequired = 2
    case unsupportedMediaType = 3
    case explicitContentSettings = 4
    case cellularDataSettings = 5
    case restrictedContent = 6
    case serviceUnavailable = 7
    case regionRestriction = 8
}

/// Asks the app to search for photos.
@available(*, deprecated)
open class INSearchForPhotosIntent: INIntent, @unchecked Sendable {
    var _dateCreated: INDateComponentsRange?
    open var dateCreated: INDateComponentsRange? { _dateCreated }
    var _locationCreated: CLPlacemark?
    open var locationCreated: CLPlacemark? { _locationCreated }
    var _albumName: String?
    open var albumName: String? { _albumName }
    var _searchTerms: [String]?
    open var searchTerms: [String]? { _searchTerms }
    var _searchTermsOperator: INConditionalOperator = .all
    open var searchTermsOperator: INConditionalOperator { _searchTermsOperator }
    var _includedAttributes: INPhotoAttributeOptions = []
    open var includedAttributes: INPhotoAttributeOptions { _includedAttributes }
    var _excludedAttributes: INPhotoAttributeOptions = []
    open var excludedAttributes: INPhotoAttributeOptions { _excludedAttributes }
    var _peopleInPhoto: [INPerson]?
    open var peopleInPhoto: [INPerson]? { _peopleInPhoto }
    var _peopleInPhotoOperator: INConditionalOperator = .all
    open var peopleInPhotoOperator: INConditionalOperator { _peopleInPhotoOperator }

    public override init() {
        super.init()
    }

    public init(
        dateCreated: INDateComponentsRange?, locationCreated: CLPlacemark?, albumName: String?, searchTerms: [String]?,
        includedAttributes: INPhotoAttributeOptions = [], excludedAttributes: INPhotoAttributeOptions = [],
        peopleInPhoto: [INPerson]?
    ) {
        super.init()
        self._dateCreated = dateCreated
        self._locationCreated = locationCreated
        self._albumName = albumName
        self._searchTerms = searchTerms
        self._includedAttributes = includedAttributes
        self._excludedAttributes = excludedAttributes
        self._peopleInPhoto = peopleInPhoto
    }
}

/// Handles `INSearchForPhotosIntent`.
@available(*, deprecated)
public protocol INSearchForPhotosIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForPhotosIntent, completion: @escaping @Sendable (INSearchForPhotosIntentResponse) -> Void
    )
    func handle(intent: INSearchForPhotosIntent) async -> INSearchForPhotosIntentResponse
    func confirm(
        intent: INSearchForPhotosIntent, completion: @escaping @Sendable (INSearchForPhotosIntentResponse) -> Void
    )
    func confirm(intent: INSearchForPhotosIntent) async -> INSearchForPhotosIntentResponse
    func resolveDateCreated(
        for intent: INSearchForPhotosIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDateCreated(for intent: INSearchForPhotosIntent) async -> INDateComponentsRangeResolutionResult
    func resolveLocationCreated(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolveLocationCreated(for intent: INSearchForPhotosIntent) async -> INPlacemarkResolutionResult
    func resolveAlbumName(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveAlbumName(for intent: INSearchForPhotosIntent) async -> INStringResolutionResult
    func resolveSearchTerms(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable ([INStringResolutionResult]) -> Void
    )
    func resolveSearchTerms(for intent: INSearchForPhotosIntent) async -> [INStringResolutionResult]
    func resolvePeopleInPhoto(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolvePeopleInPhoto(for intent: INSearchForPhotosIntent) async -> [INPersonResolutionResult]
}

@available(*, deprecated)
extension INSearchForPhotosIntentHandling {
    public func handle(intent: INSearchForPhotosIntent) async -> INSearchForPhotosIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForPhotosIntent, completion: @escaping @Sendable (INSearchForPhotosIntentResponse) -> Void
    ) {
        completion(INSearchForPhotosIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForPhotosIntent) async -> INSearchForPhotosIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveDateCreated(
        for intent: INSearchForPhotosIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateCreated(for intent: INSearchForPhotosIntent) async -> INDateComponentsRangeResolutionResult {
        await awaitCompletion { resolveDateCreated(for: intent, with: $0) }
    }

    public func resolveLocationCreated(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLocationCreated(for intent: INSearchForPhotosIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolveLocationCreated(for: intent, with: $0) }
    }

    public func resolveAlbumName(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAlbumName(for intent: INSearchForPhotosIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveAlbumName(for: intent, with: $0) }
    }

    public func resolveSearchTerms(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable ([INStringResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveSearchTerms(for intent: INSearchForPhotosIntent) async -> [INStringResolutionResult] {
        await awaitCompletion { resolveSearchTerms(for: intent, with: $0) }
    }

    public func resolvePeopleInPhoto(
        for intent: INSearchForPhotosIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolvePeopleInPhoto(for intent: INSearchForPhotosIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolvePeopleInPhoto(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForPhotosIntent`, with its result code.
@available(*, deprecated)
open class INSearchForPhotosIntentResponse: INIntentResponse, @unchecked Sendable {
    var _searchResultsCount: Int?
    public final var searchResultsCount: Int? {
        get { _searchResultsCount }
        set { _searchResultsCount = newValue }
    }
    var _code: INSearchForPhotosIntentResponseCode = .unspecified
    open var code: INSearchForPhotosIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSearchForPhotosIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForPhotosIntentResponse`.
@available(*, deprecated)
public enum INSearchForPhotosIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureAppConfigurationRequired = 5
}

/// Asks the app to start photo playback.
@available(*, deprecated)
open class INStartPhotoPlaybackIntent: INIntent, @unchecked Sendable {
    var _dateCreated: INDateComponentsRange?
    open var dateCreated: INDateComponentsRange? { _dateCreated }
    var _locationCreated: CLPlacemark?
    open var locationCreated: CLPlacemark? { _locationCreated }
    var _albumName: String?
    open var albumName: String? { _albumName }
    var _searchTerms: [String]?
    open var searchTerms: [String]? { _searchTerms }
    var _searchTermsOperator: INConditionalOperator = .all
    open var searchTermsOperator: INConditionalOperator { _searchTermsOperator }
    var _includedAttributes: INPhotoAttributeOptions = []
    open var includedAttributes: INPhotoAttributeOptions { _includedAttributes }
    var _excludedAttributes: INPhotoAttributeOptions = []
    open var excludedAttributes: INPhotoAttributeOptions { _excludedAttributes }
    var _peopleInPhoto: [INPerson]?
    open var peopleInPhoto: [INPerson]? { _peopleInPhoto }
    var _peopleInPhotoOperator: INConditionalOperator = .all
    open var peopleInPhotoOperator: INConditionalOperator { _peopleInPhotoOperator }

    public override init() {
        super.init()
    }

    public init(
        dateCreated: INDateComponentsRange?, locationCreated: CLPlacemark?, albumName: String?, searchTerms: [String]?,
        includedAttributes: INPhotoAttributeOptions = [], excludedAttributes: INPhotoAttributeOptions = [],
        peopleInPhoto: [INPerson]?
    ) {
        super.init()
        self._dateCreated = dateCreated
        self._locationCreated = locationCreated
        self._albumName = albumName
        self._searchTerms = searchTerms
        self._includedAttributes = includedAttributes
        self._excludedAttributes = excludedAttributes
        self._peopleInPhoto = peopleInPhoto
    }
}

/// Handles `INStartPhotoPlaybackIntent`.
@available(*, deprecated)
public protocol INStartPhotoPlaybackIntentHandling: NSObjectProtocol {
    func handle(
        intent: INStartPhotoPlaybackIntent, completion: @escaping @Sendable (INStartPhotoPlaybackIntentResponse) -> Void
    )
    func handle(intent: INStartPhotoPlaybackIntent) async -> INStartPhotoPlaybackIntentResponse
    func confirm(
        intent: INStartPhotoPlaybackIntent, completion: @escaping @Sendable (INStartPhotoPlaybackIntentResponse) -> Void
    )
    func confirm(intent: INStartPhotoPlaybackIntent) async -> INStartPhotoPlaybackIntentResponse
    func resolveDateCreated(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDateCreated(for intent: INStartPhotoPlaybackIntent) async -> INDateComponentsRangeResolutionResult
    func resolveLocationCreated(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolveLocationCreated(for intent: INStartPhotoPlaybackIntent) async -> INPlacemarkResolutionResult
    func resolveAlbumName(
        for intent: INStartPhotoPlaybackIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveAlbumName(for intent: INStartPhotoPlaybackIntent) async -> INStringResolutionResult
    func resolvePeopleInPhoto(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolvePeopleInPhoto(for intent: INStartPhotoPlaybackIntent) async -> [INPersonResolutionResult]
}

@available(*, deprecated)
extension INStartPhotoPlaybackIntentHandling {
    public func handle(intent: INStartPhotoPlaybackIntent) async -> INStartPhotoPlaybackIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INStartPhotoPlaybackIntent, completion: @escaping @Sendable (INStartPhotoPlaybackIntentResponse) -> Void
    ) {
        completion(INStartPhotoPlaybackIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INStartPhotoPlaybackIntent) async -> INStartPhotoPlaybackIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveDateCreated(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateCreated(
        for intent: INStartPhotoPlaybackIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveDateCreated(for: intent, with: $0) }
    }

    public func resolveLocationCreated(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLocationCreated(for intent: INStartPhotoPlaybackIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolveLocationCreated(for: intent, with: $0) }
    }

    public func resolveAlbumName(
        for intent: INStartPhotoPlaybackIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAlbumName(for intent: INStartPhotoPlaybackIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveAlbumName(for: intent, with: $0) }
    }

    public func resolvePeopleInPhoto(
        for intent: INStartPhotoPlaybackIntent,
        with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolvePeopleInPhoto(for intent: INStartPhotoPlaybackIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolvePeopleInPhoto(for: intent, with: $0) }
    }
}

/// The reply to `INStartPhotoPlaybackIntent`, with its result code.
@available(*, deprecated)
open class INStartPhotoPlaybackIntentResponse: INIntentResponse, @unchecked Sendable {
    var _searchResultsCount: Int?
    public final var searchResultsCount: Int? {
        get { _searchResultsCount }
        set { _searchResultsCount = newValue }
    }
    var _code: INStartPhotoPlaybackIntentResponseCode = .unspecified
    open var code: INStartPhotoPlaybackIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INStartPhotoPlaybackIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INStartPhotoPlaybackIntentResponse`.
@available(*, deprecated)
public enum INStartPhotoPlaybackIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureAppConfigurationRequired = 5
}

/// The possible upcoming media prediction mode values.
public enum INUpcomingMediaPredictionMode: Int, @unchecked Sendable {
    case `default` = 0
    case onlyPredictSuggestedIntents = 1
}

/// Asks the app to update media affinity.
open class INUpdateMediaAffinityIntent: INIntent, @unchecked Sendable {
    open internal(set) var mediaItems: [INMediaItem]?
    open internal(set) var mediaSearch: INMediaSearch?
    open internal(set) var affinityType: INMediaAffinityType = .unknown

    public override init() {
        super.init()
    }

    public init(mediaItems: [INMediaItem]?, mediaSearch: INMediaSearch?, affinityType: INMediaAffinityType) {
        super.init()
        self.mediaItems = mediaItems
        self.mediaSearch = mediaSearch
        self.affinityType = affinityType
    }
}

/// Handles `INUpdateMediaAffinityIntent`.
public protocol INUpdateMediaAffinityIntentHandling: NSObjectProtocol {
    func handle(
        intent: INUpdateMediaAffinityIntent,
        completion: @escaping @Sendable (INUpdateMediaAffinityIntentResponse) -> Void
    )
    func handle(intent: INUpdateMediaAffinityIntent) async -> INUpdateMediaAffinityIntentResponse
    func confirm(
        intent: INUpdateMediaAffinityIntent,
        completion: @escaping @Sendable (INUpdateMediaAffinityIntentResponse) -> Void
    )
    func confirm(intent: INUpdateMediaAffinityIntent) async -> INUpdateMediaAffinityIntentResponse
    func resolveMediaItems(
        for intent: INUpdateMediaAffinityIntent,
        with completion: @escaping @Sendable ([INUpdateMediaAffinityMediaItemResolutionResult]) -> Void
    )
    func resolveMediaItems(
        for intent: INUpdateMediaAffinityIntent
    ) async -> [INUpdateMediaAffinityMediaItemResolutionResult]
    func resolveAffinityType(
        for intent: INUpdateMediaAffinityIntent,
        with completion: @escaping @Sendable (INMediaAffinityTypeResolutionResult) -> Void
    )
    func resolveAffinityType(for intent: INUpdateMediaAffinityIntent) async -> INMediaAffinityTypeResolutionResult
}

extension INUpdateMediaAffinityIntentHandling {
    public func handle(intent: INUpdateMediaAffinityIntent) async -> INUpdateMediaAffinityIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INUpdateMediaAffinityIntent,
        completion: @escaping @Sendable (INUpdateMediaAffinityIntentResponse) -> Void
    ) {
        completion(INUpdateMediaAffinityIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INUpdateMediaAffinityIntent) async -> INUpdateMediaAffinityIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveMediaItems(
        for intent: INUpdateMediaAffinityIntent,
        with completion: @escaping @Sendable ([INUpdateMediaAffinityMediaItemResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveMediaItems(
        for intent: INUpdateMediaAffinityIntent
    ) async -> [INUpdateMediaAffinityMediaItemResolutionResult]
    {
        await awaitCompletion { resolveMediaItems(for: intent, with: $0) }
    }

    public func resolveAffinityType(
        for intent: INUpdateMediaAffinityIntent,
        with completion: @escaping @Sendable (INMediaAffinityTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAffinityType(
        for intent: INUpdateMediaAffinityIntent
    ) async -> INMediaAffinityTypeResolutionResult
    {
        await awaitCompletion { resolveAffinityType(for: intent, with: $0) }
    }
}

/// The reply to `INUpdateMediaAffinityIntent`, with its result code.
open class INUpdateMediaAffinityIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INUpdateMediaAffinityIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INUpdateMediaAffinityIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INUpdateMediaAffinityIntentResponse`.
public enum INUpdateMediaAffinityIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// What a handler decided about an update media affinity media item parameter.
open class INUpdateMediaAffinityMediaItemResolutionResult: INMediaItemResolutionResult, @unchecked Sendable {
    public convenience init(mediaItemResolutionResult: INMediaItemResolutionResult) {
        self.init()
        outcome = mediaItemResolutionResult.outcome
        values = mediaItemResolutionResult.values
        reason = mediaItemResolutionResult.reason
    }

    open class func successes(
        with resolvedMediaItems: [INMediaItem]
    ) -> [INUpdateMediaAffinityMediaItemResolutionResult]
    {
        resolvedMediaItems.map { make(.success, [$0]) }
    }

    open class func unsupported(forReason reason: INUpdateMediaAffinityMediaItemUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take an update media affinity media item value.
public enum INUpdateMediaAffinityMediaItemUnsupportedReason: Int, @unchecked Sendable {
    case loginRequired = 1
    case subscriptionRequired = 2
    case unsupportedMediaType = 3
    case explicitContentSettings = 4
    case cellularDataSettings = 5
    case restrictedContent = 6
    case serviceUnavailable = 7
    case regionRestriction = 8
}
