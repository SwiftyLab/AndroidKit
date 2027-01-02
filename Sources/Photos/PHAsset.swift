import Foundation
import CoreGraphics
import UIKitPlatform
import UniformTypeIdentifiers

/// Something in the photo library, identified by `localIdentifier`. Two objects for the same item are equal.
open class PHObject: NSObject, @unchecked Sendable {
    public let localIdentifier: String

    init(localIdentifier: String) {
        self.localIdentifier = localIdentifier
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? PHObject else { return false }
        return type(of: other) == type(of: self) && other.localIdentifier == localIdentifier
    }

    open override var hash: Int { localIdentifier.hashValue }
}

/// A placeholder for an object a change request creates.
open class PHObjectPlaceholder: PHObject, @unchecked Sendable {}

/// A photo or video in the shared library (Android's MediaStore). `localIdentifier` is its `content://` URI.
/// Motion photos are Live Photos; bursts and hidden photos don't exist on Android; albums are the folders photos
/// are in. `location` is read from the photo's Exif data, which Android keeps from apps without
/// `ACCESS_MEDIA_LOCATION`.
open class PHAsset: PHObject, @unchecked Sendable {
    let record: LibraryAsset

    init(_ record: LibraryAsset) {
        self.record = record
        super.init(localIdentifier: record.identifier)
    }

    /// How an asset plays.
    public enum PlaybackStyle: Int, Sendable {
        case unsupported = 0, image = 1, imageAnimated = 2, livePhoto = 3, video = 4, videoLooping = 5
    }

    /// The loop or effect a Live Photo plays with.
    public enum PlaybackVariation: Int, Sendable {
        case none = 0, autoloop = 1, mirror = 2, longExposure = 3
    }

    /// Which original a photo shot as both RAW and compressed shows.
    public enum OriginalResourceChoice: Int, Sendable {
        case compressed = 0, raw = 1
    }

    /// Whether the asset was edited.
    public enum AdjustmentsState: Int, Sendable {
        case none = 0, userAdjusted = 1, cameraAutoAdjusted = 2
    }

    /// The user's star rating.
    public enum Rating: Int, Sendable {
        case unset = 0, one = 1, two = 2, three = 3, four = 4, five = 5
    }

    open var mediaType: PHAssetMediaType { record.isVideo ? .video : .image }
    /// Screenshots and screen recordings (by their name or folder), and Live Photos: motion photos, which this
    /// finds by reading the start of the photo's file the first time it's asked, on the calling thread.
    open var mediaSubtypes: PHAssetMediaSubtype {
        if record.name.map({ $0.lowercased().contains("screenshot") }) == true
            || record.albumName.map({ $0.lowercased().contains("screenshot") }) == true {
            return record.isVideo ? .videoScreenRecording : .photoScreenshot
        }
        return _motionPhoto != nil ? .photoLive : []
    }
    open var pixelWidth: Int { record.pixelWidth }
    open var pixelHeight: Int { record.pixelHeight }
    open var creationDate: Date? { record.creationDate.map { Date(timeIntervalSince1970: $0) } }
    open var modificationDate: Date? { record.modificationDate.map { Date(timeIntervalSince1970: $0) } }
    /// When it was added to the library (`DATE_ADDED`).
    open var addedDate: Date? { (record.addedDate ?? record.creationDate).map { Date(timeIntervalSince1970: $0) } }
    open var duration: TimeInterval { record.duration }
    open var isFavorite: Bool { record.isFavorite }
    open var isHidden: Bool { false }
    open var rating: PHAsset.Rating { .unset }
    open var sourceType: PHAssetSourceType { .typeUserLibrary }
    open var playbackStyle: PHAsset.PlaybackStyle {
        if record.isVideo { return .video }
        if record.mimeType?.lowercased() == "image/gif" { return .imageAnimated }
        return _motionPhoto != nil ? .livePhoto : .image
    }
    open var playbackVariation: PHAsset.PlaybackVariation { .none }
    open var representsBurst: Bool { false }
    open var burstIdentifier: String? { nil }
    open var burstSelectionTypes: PHAssetBurstSelectionType { [] }
    open var hasAdjustments: Bool { false }
    open var adjustmentFormatIdentifier: String? { nil }
    open var adjustmentsState: PHAsset.AdjustmentsState { .none }
    open var adjustmentTimestamp: Date? { nil }
    open var originalResourceChoice: PHAsset.OriginalResourceChoice { .compressed }
    /// The file's type, from its MIME type.
    open var contentType: UTType {
        record.mimeType.flatMap { UTType(mimeType: $0) } ?? (record.isVideo ? .movie : .image)
    }
    /// The item's MIME type, which iOS doesn't have; for code that needs to know the file's format.
    open var _mimeType: String? { record.mimeType }

    private let locationLock = NSLock()
    private var readLocation: CLLocation??
    /// Read from the photo's Exif data the first time it's asked for, on the calling thread.
    open var location: CLLocation? {
        locationLock.withLock {
            if let readLocation { return readLocation }
            let found = MediaPlatform.current?.location(identifier: localIdentifier).map {
                CLLocation(latitude: $0.latitude, longitude: $0.longitude)
            }
            readLocation = .some(found)
            return found
        }
    }

    /// The file name and when it was taken.
    open var extendedMetadata: PHAssetExtendedMetadata { PHAssetExtendedMetadata(originalFilename: record.name) }

    /// Android lets an app change only the photos it added itself, through a request the user confirms, which Photos
    /// doesn't make: every operation is false.
    open func canPerform(_ editOperation: PHAssetEditOperation) -> Bool { false }

    open override var description: String {
        "<PHAsset \(localIdentifier) \(mediaType == .video ? "video" : "image") \(pixelWidth)x\(pixelHeight)>"
    }

    // MARK: Fetching

    /// The library's assets of the media type, in creation order unless the options sort them.
    open class func fetchAssets(with mediaType: PHAssetMediaType, options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult(query: _PHQuery(mediaTypes: [mediaType], identifiers: nil, options: options))
    }

    /// Every image and video.
    open class func fetchAssets(with options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult(query: _PHQuery(mediaTypes: [.image, .video], identifiers: nil, options: options))
    }

    /// The assets with these identifiers that still exist, in the order given.
    open class func fetchAssets(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult(query: _PHQuery(mediaTypes: nil, identifiers: identifiers, options: options))
    }

    /// The assets in an album, a smart album or a transient collection.
    open class func fetchAssets(in assetCollection: PHAssetCollection, options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult(query: _PHQuery(mediaTypes: nil, identifiers: nil, options: options, collection: assetCollection._content))
    }

    /// There are no bursts on Android: an empty result.
    open class func fetchAssets(withBurstIdentifier burstIdentifier: String, options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult()
    }

    /// The collection's newest asset, which Photos shows as its cover.
    open class func fetchKeyAssets(in assetCollection: PHAssetCollection, options: PHFetchOptions?) -> PHFetchResult<PHAsset>? {
        let all = fetchAssets(in: assetCollection, options: options)
        guard let last = all.lastObject else { return nil }
        return PHFetchResult(objects: [last], query: nil)
    }
}

/// More of an asset's metadata.
open class PHAssetExtendedMetadata: NSObject, @unchecked Sendable {
    /// Android's media have no captions or keywords.
    open private(set) var caption: String?
    open private(set) var originalFilename: String?
    open private(set) var keywords: [String] = []
    /// The time zone it was taken in; Android doesn't record it.
    open private(set) var timeZone: TimeZone?

    init(originalFilename: String?) {
        self.originalFilename = originalFilename
        super.init()
    }
}

/// How to filter, sort and limit a fetch. `predicate` takes block predicates (`NSPredicate { asset, _ in ... }`),
/// as Android's Foundation has no format predicates; `sortDescriptors` take key-path descriptors.
open class PHFetchOptions: NSObject, @unchecked Sendable {
    open var predicate: NSPredicate?
    open var sortDescriptors: [NSSortDescriptor]?
    open var includeHiddenAssets = false
    open var includeAllBurstAssets = false
    open var includeAssetSourceTypes: PHAssetSourceType = []
    /// 0 for no limit.
    open var fetchLimit = 0
    open var wantsIncrementalChangeDetails = true
    /// Kept for the API: the extended metadata is read with the asset.
    open var prefetchAssetExtendedMetadata = false

    public override init() { super.init() }
}

/// What a fetch asked for, so it can be run again against a changed library.
struct _PHQuery {
    var mediaTypes: Set<PHAssetMediaType>?
    var identifiers: [String]?
    var options: PHFetchOptions?
    /// The collection the assets are in, when the fetch is of one.
    var collection: _PHCollectionContent?

    func run(_ library: _PHLibrarySnapshot) -> [PHAsset] {
        var assets: [PHAsset]
        if let collection {
            assets = collection.assets(library)
        } else if let identifiers {
            // Looked up one by one, so items outside the listing (a picker's URIs) are found too.
            let found = library.assets(identifiers: identifiers)
            assets = identifiers.compactMap { found[$0].map(PHAsset.init) }
        } else {
            let images = mediaTypes?.contains(.image) ?? true, videos = mediaTypes?.contains(.video) ?? true
            // Oldest first, as iOS returns a fetch without sort descriptors.
            assets = images || videos ? library.listing(images: images, videos: videos).reversed().map(PHAsset.init) : []
        }
        if let mediaTypes { assets = assets.filter { mediaTypes.contains($0.mediaType) } }
        if let predicate = options?.predicate { assets = assets.filter { predicate.evaluate(with: $0) } }
        if let descriptors = options?.sortDescriptors, !descriptors.isEmpty {
            assets = assets.enumerated().sorted { a, b in
                for d in descriptors {
                    let order = d.compare(a.element, to: b.element)
                    if order != .orderedSame { return order == .orderedAscending }
                }
                return a.offset < b.offset
            }.map(\.element)
        }
        if let limit = options?.fetchLimit, limit > 0, assets.count > limit { assets = Array(assets.prefix(limit)) }
        return assets
    }
}

/// The library as one fetch or one change sees it, read from MediaStore on the calling thread only as far as the
/// queries run against it need, and at most once for each kind of item. The listing is everything when the app
/// has access, else nothing; items looked up by identifier are found whenever the app can read them.
final class _PHLibrarySnapshot: @unchecked Sendable {
    private let lock = NSLock()
    private var listings: [Int: [LibraryAsset]] = [:]
    private var lookedUp: [String: LibraryAsset?] = [:]

    func listing(images: Bool, videos: Bool) -> [LibraryAsset] {
        let key = (images ? 1 : 0) | (videos ? 2 : 0)
        return lock.withLock {
            if let made = listings[key] { return made }
            // Both kinds, listed already, hold either kind in the same order.
            if let both = listings[3] {
                let made = both.filter { $0.isVideo ? videos : images }
                listings[key] = made
                return made
            }
            var made: [LibraryAsset] = []
            if let services = MediaPlatform.current {
                let status = MediaPlatform.status(.photoLibrary)
                if status == .authorized || status == .limited { made = services.libraryAssets(images: images, videos: videos) }
            }
            listings[key] = made
            return made
        }
    }

    /// The items with these identifiers that exist, by identifier.
    func assets(identifiers: [String]) -> [String: LibraryAsset] {
        lock.withLock {
            let missing = Array(Set(identifiers.filter { lookedUp[$0] == nil }))
            if !missing.isEmpty, let services = MediaPlatform.current {
                for id in missing { lookedUp[id] = .some(nil) }
                for record in services.libraryAssets(identifiers: missing) { lookedUp[record.identifier] = record }
            }
            var found: [String: LibraryAsset] = [:]
            for id in identifiers { if let record = lookedUp[id] ?? nil { found[id] = record } }
            return found
        }
    }
}
