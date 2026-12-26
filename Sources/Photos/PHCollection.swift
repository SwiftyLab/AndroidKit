import Foundation
import CoreLocation
import UIKitPlatform

/// What an asset collection holds, so fetching its assets can run again against a changed library.
enum _PHCollectionContent {
    /// A folder of the shared storage (MediaStore's bucket).
    case album(String)
    case smart(PHAssetCollectionSubtype)
    /// Assets put together by the app.
    case transient([String])

    /// How long an asset counts as recently added.
    static let recentDays: Double = 30

    func assets(_ library: _PHLibrarySnapshot) -> [PHAsset] {
        switch self {
        case .transient(let ids):
            let found = library.assets(identifiers: ids)
            return ids.compactMap { found[$0].map(PHAsset.init) }
        case .album(let id):
            return library.listing(images: true, videos: true).reversed().filter { $0.albumIdentifier == id }.map(PHAsset.init)
        case .smart(let subtype):
            let all = library.listing(images: true, videos: true).reversed().map(PHAsset.init)
            switch subtype {
            case .smartAlbumUserLibrary: return all
            case .smartAlbumFavorites: return all.filter(\.isFavorite)
            case .smartAlbumVideos: return all.filter { $0.mediaType == .video }
            case .smartAlbumScreenshots: return all.filter { $0.mediaSubtypes.contains(.photoScreenshot) }
            case .smartAlbumScreenRecordings: return all.filter { $0.mediaSubtypes.contains(.videoScreenRecording) }
            case .smartAlbumAnimated: return all.filter { $0.playbackStyle == .imageAnimated }
            case .smartAlbumRecentlyAdded:
                let since = Date().addingTimeInterval(-Self.recentDays * 86_400)
                return all.filter { ($0.addedDate ?? .distantPast) >= since }
            default: return []
            }
        }
    }
}

/// An album or a folder of albums.
open class PHCollection: PHObject, @unchecked Sendable {
    let title: String?

    init(localIdentifier: String, title: String?) {
        self.title = title
        super.init(localIdentifier: localIdentifier)
    }

    open var canContainAssets: Bool { false }
    open var canContainCollections: Bool { false }
    open var localizedTitle: String? { title }
    open var modificationDate: Date? { nil }

    /// Android lets an app change only what it added itself, through a request the user confirms, which Photos
    /// doesn't make: every operation is false.
    open func canPerform(_ anOperation: PHCollectionEditOperation) -> Bool { false }

    /// Android has no folders of albums: an empty result.
    open class func fetchCollections(in collectionList: PHCollectionList, options: PHFetchOptions?) -> PHFetchResult<PHCollection> {
        PHFetchResult(objects: collectionList.children, query: nil)
    }

    /// The albums (the folders photos are in), newest first.
    open class func fetchTopLevelUserCollections(with options: PHFetchOptions?) -> PHFetchResult<PHCollection> {
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options)._retyped()
    }
}

/// The kinds of asset collection.
public enum PHAssetCollectionType: Int, Sendable {
    case album = 1
    case smartAlbum = 2
    @available(*, deprecated, message: "Moments are no longer available")
    case moment = 3
}

/// What an asset collection holds.
public enum PHAssetCollectionSubtype: Int, Sendable {
    case albumRegular = 2
    case albumSyncedEvent = 3
    case albumSyncedFaces = 4
    case albumSyncedAlbum = 5
    case albumImported = 6
    case albumMyPhotoStream = 100
    case albumCloudShared = 101
    case smartAlbumGeneric = 200
    case smartAlbumPanoramas = 201
    case smartAlbumVideos = 202
    case smartAlbumFavorites = 203
    case smartAlbumTimelapses = 204
    case smartAlbumAllHidden = 205
    case smartAlbumRecentlyAdded = 206
    case smartAlbumBursts = 207
    case smartAlbumSlomoVideos = 208
    case smartAlbumUserLibrary = 209
    case smartAlbumSelfPortraits = 210
    case smartAlbumScreenshots = 211
    case smartAlbumDepthEffect = 212
    case smartAlbumLivePhotos = 213
    case smartAlbumAnimated = 214
    case smartAlbumLongExposures = 215
    case smartAlbumUnableToUpload = 216
    case smartAlbumRAW = 217
    case smartAlbumCinematic = 218
    case smartAlbumSpatial = 219
    case smartAlbumScreenRecordings = 220
    case any = 9_223_372_036_854_775_807
}

/// An album: a folder photos are in (MediaStore's `BUCKET_ID`), one of the smart albums Android's library can
/// answer (all photos, favorites, videos, screenshots, screen recordings, animated, recently added), or a
/// transient collection.
open class PHAssetCollection: PHCollection, @unchecked Sendable {
    let _content: _PHCollectionContent
    private let type: PHAssetCollectionType
    private let subtype: PHAssetCollectionSubtype
    private let count: Int
    private let start: Date?
    private let end: Date?

    init(localIdentifier: String, title: String?, content: _PHCollectionContent, type: PHAssetCollectionType,
         subtype: PHAssetCollectionSubtype, assets: [PHAsset]) {
        _content = content
        self.type = type
        self.subtype = subtype
        count = assets.count
        let dates = assets.compactMap(\.creationDate)
        start = dates.min()
        end = dates.max()
        super.init(localIdentifier: localIdentifier, title: title)
    }

    open var assetCollectionType: PHAssetCollectionType { type }
    open var assetCollectionSubtype: PHAssetCollectionSubtype { subtype }
    /// The number of assets when it was fetched.
    open var estimatedAssetCount: Int { count }
    open var startDate: Date? { start }
    open var endDate: Date? { end }
    open var approximateLocation: CLLocation? { nil }
    open var localizedLocationNames: [String] { [] }
    open override var canContainAssets: Bool { true }
    open override var modificationDate: Date? { end }

    static let smartAlbums: [(PHAssetCollectionSubtype, String)] = [
        (.smartAlbumUserLibrary, "Recents"), (.smartAlbumFavorites, "Favorites"), (.smartAlbumRecentlyAdded, "Recently Added"),
        (.smartAlbumVideos, "Videos"), (.smartAlbumScreenshots, "Screenshots"), (.smartAlbumScreenRecordings, "Screen Recordings"),
        (.smartAlbumAnimated, "Animated"),
    ]

    /// Every album and smart album, read from the library now.
    static func all(_ library: _PHLibrarySnapshot) -> [PHAssetCollection] {
        var albums: [String: (name: String?, assets: [PHAsset])] = [:]
        var order: [String] = []
        // The listing is newest first: albums come in the order of their newest asset.
        for record in library.listing(images: true, videos: true) {
            guard let id = record.albumIdentifier else { continue }
            if albums[id] == nil {
                albums[id] = (record.albumName, [])
                order.append(id)
            }
            albums[id]!.assets.append(PHAsset(record))
        }
        let regular = order.map { id in
            PHAssetCollection(localIdentifier: "album/\(id)", title: albums[id]!.name, content: .album(id), type: .album,
                              subtype: .albumRegular, assets: albums[id]!.assets)
        }
        let smart = smartAlbums.map { subtype, title in
            PHAssetCollection(localIdentifier: "smart/\(subtype.rawValue)", title: title, content: .smart(subtype), type: .smartAlbum,
                              subtype: subtype, assets: _PHCollectionContent.smart(subtype).assets(library))
        }
        return regular + smart
    }

    private static func result(_ collections: [PHAssetCollection], _ options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        var collections = collections
        if let predicate = options?.predicate { collections = collections.filter { predicate.evaluate(with: $0) } }
        if let limit = options?.fetchLimit, limit > 0, collections.count > limit { collections = Array(collections.prefix(limit)) }
        return PHFetchResult(objects: collections, query: nil)
    }

    /// The albums or smart albums of the subtype (`.any` for all).
    open class func fetchAssetCollections(with type: PHAssetCollectionType, subtype: PHAssetCollectionSubtype,
                                          options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        result(all(_PHLibrarySnapshot()).filter { $0.type == type && (subtype == .any || $0.subtype == subtype) }, options)
    }

    open class func fetchAssetCollections(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        let all = all(_PHLibrarySnapshot())
        return result(identifiers.compactMap { id in all.first { $0.localIdentifier == id } }, options)
    }

    /// The albums (or smart albums) the asset is in.
    open class func fetchAssetCollectionsContaining(_ asset: PHAsset, with type: PHAssetCollectionType,
                                                    options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        let library = _PHLibrarySnapshot()
        let containing = all(library).filter { collection in
            collection.type == type && collection._content.assets(library).contains { $0.localIdentifier == asset.localIdentifier }
        }
        return result(containing, options)
    }

    /// A collection of these assets, which the library doesn't keep.
    open class func transientAssetCollection(with assets: [PHAsset], title: String?) -> PHAssetCollection {
        PHAssetCollection(localIdentifier: "transient/\(UUID().uuidString)", title: title, content: .transient(assets.map(\.localIdentifier)),
                          type: .album, subtype: .albumRegular, assets: assets)
    }

    open class func transientAssetCollection(withAssetFetchResult fetchResult: PHFetchResult<PHAsset>, title: String?) -> PHAssetCollection {
        transientAssetCollection(with: fetchResult.objects(at: IndexSet(integersIn: 0..<fetchResult.count)), title: title)
    }

    /// Moments are no longer kept, as on iOS: an empty result.
    @available(*, deprecated, message: "Moments are no longer available")
    open class func fetchMoments(inMomentList momentList: PHCollectionList, options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        PHFetchResult()
    }

    /// Moments are no longer kept, as on iOS: an empty result.
    @available(*, deprecated, message: "Moments are no longer available")
    open class func fetchMoments(with options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> { PHFetchResult() }

    open override var description: String { "<PHAssetCollection \(localIdentifier) \"\(localizedTitle ?? "")\" count=\(count)>" }
}

/// The kinds of collection list.
public enum PHCollectionListType: Int, Sendable {
    @available(*, deprecated, message: "Moments are no longer available")
    case momentList = 1
    case folder = 2
    case smartFolder = 3
}

public enum PHCollectionListSubtype: Int, Sendable {
    @available(*, deprecated, message: "Moments are no longer available")
    case momentListCluster = 1
    @available(*, deprecated, message: "Moments are no longer available")
    case momentListYear = 2
    case regularFolder = 100
    case smartFolderEvents = 200
    case smartFolderFaces = 201
    case rootFolder = 202
    case any = 9_223_372_036_854_775_807
}

/// A folder of collections. Android's library has no folders, so the fetches find none; transient lists work.
open class PHCollectionList: PHCollection, @unchecked Sendable {
    let children: [AnyObject]

    init(localIdentifier: String, title: String?, children: [PHCollection]) {
        self.children = children
        super.init(localIdentifier: localIdentifier, title: title)
    }

    open var collectionListType: PHCollectionListType { .folder }
    open var collectionListSubtype: PHCollectionListSubtype { .regularFolder }
    open var startDate: Date? { nil }
    open var endDate: Date? { nil }
    open var localizedLocationNames: [String] { [] }
    open override var canContainCollections: Bool { true }

    open class func fetchCollectionListsContaining(_ collection: PHCollection, options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult()
    }

    open class func fetchCollectionLists(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult()
    }

    open class func fetchCollectionLists(with collectionListType: PHCollectionListType, subtype: PHCollectionListSubtype,
                                         options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult()
    }

    @available(*, deprecated, message: "Moments are no longer available")
    open class func fetchMomentLists(with momentListSubtype: PHCollectionListSubtype, containingMoment moment: PHAssetCollection,
                                     options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult()
    }

    @available(*, deprecated, message: "Moments are no longer available")
    open class func fetchMomentLists(with momentListSubtype: PHCollectionListSubtype, options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult()
    }

    /// A list of these collections, which the library doesn't keep.
    open class func transientCollectionList(with collections: [PHCollection], title: String?) -> PHCollectionList {
        PHCollectionList(localIdentifier: "transient/\(UUID().uuidString)", title: title, children: collections)
    }

    open class func transientCollectionList(withCollectionsFetchResult fetchResult: PHFetchResult<PHCollection>, title: String?) -> PHCollectionList {
        transientCollectionList(with: fetchResult.objects(at: IndexSet(integersIn: 0..<fetchResult.count)), title: title)
    }
}
