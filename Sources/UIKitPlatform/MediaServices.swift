// The media services AVFoundation, AVKit, Photos and PhotosUI use: runtime permissions for the camera, the
// microphone and the shared photos, the photo library (MediaStore), and a video player shown over UIKit's
// window. On Android, AndroidKit's `MediaBridge` and `PlayerBridge` Java helpers provide them (AndroidJNIServices'
// `JNIMedia`); without them, or in tests, each API behaves as on an iOS device that lacks the feature.

import Foundation

/// A permission the media frameworks ask for.
public enum MediaPermission: String, Sendable, CaseIterable {
    /// `android.permission.CAMERA`.
    case camera
    /// `android.permission.RECORD_AUDIO`.
    case microphone
    /// The shared photos and videos: `READ_MEDIA_IMAGES` and `READ_MEDIA_VIDEO` (Android 13 and later), else
    /// `READ_EXTERNAL_STORAGE`.
    case photoLibrary
}

/// What the system says about a permission now.
public enum MediaPermissionGrant: Sendable, Equatable {
    case granted
    /// Some photos only (Android 14's `READ_MEDIA_VISUAL_USER_SELECTED`).
    case limited
    /// Not granted: never asked, or refused. Android doesn't say which.
    case notGranted
}

/// A permission's state as iOS reports it.
public enum MediaPermissionStatus: Sendable, Equatable {
    case notDetermined, denied, authorized, limited
}

/// An item in the shared photo library.
public struct LibraryAsset: Equatable, Sendable {
    /// Its `content://` URI, which stays the same while the item exists.
    public var identifier: String
    public var isVideo: Bool
    public var mimeType: String?
    public var pixelWidth: Int
    public var pixelHeight: Int
    /// When it was taken (`DATE_TAKEN`, else `DATE_ADDED`), in seconds since 1970.
    public var creationDate: Double?
    public var modificationDate: Double?
    /// Seconds, for a video.
    public var duration: Double
    public var isFavorite: Bool
    /// Its file name (`DISPLAY_NAME`).
    public var name: String?
    /// The folder it's in (`BUCKET_ID`), which Photos shows as an album.
    public var albumIdentifier: String?
    /// The folder's name (`BUCKET_DISPLAY_NAME`).
    public var albumName: String?
    /// When it was added to the library (`DATE_ADDED`), in seconds since 1970.
    public var addedDate: Double?
    /// Its size in bytes (`SIZE`).
    public var fileSize: Int?

    public init(identifier: String, isVideo: Bool = false, mimeType: String? = nil, pixelWidth: Int = 0, pixelHeight: Int = 0,
                creationDate: Double? = nil, modificationDate: Double? = nil, duration: Double = 0, isFavorite: Bool = false,
                name: String? = nil, albumIdentifier: String? = nil, albumName: String? = nil, addedDate: Double? = nil,
                fileSize: Int? = nil) {
        self.identifier = identifier
        self.isVideo = isVideo
        self.mimeType = mimeType
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.duration = duration
        self.isFavorite = isFavorite
        self.name = name
        self.albumIdentifier = albumIdentifier
        self.albumName = albumName
        self.addedDate = addedDate
        self.fileSize = fileSize
    }
}

/// How a video fills its frame.
public enum VideoScaling: Int32, Sendable {
    /// The whole video, letterboxed.
    case aspectFit = 0
    /// The frame filled, the video cropped.
    case aspectFill = 1
    /// Stretched to the frame.
    case fill = 2
}

/// What a player reports, on the main thread.
public enum MediaPlayerEvent: Equatable, Sendable {
    /// Ready to play: its duration in seconds (NaN for a live stream or when unknown) and video size in pixels.
    case prepared(duration: Double, width: Int, height: Int)
    case videoSizeChanged(width: Int, height: Int)
    /// Waiting for data (true) or playing again (false).
    case buffering(Bool)
    /// The seek with this id finished. A seek made while another is under way replaces it: only the latest
    /// one's completion is reported.
    case seekCompleted(id: Int)
    /// Played to the end.
    case completed
    /// Couldn't load or play; Android's `what` and `extra` codes.
    case failed(what: Int, extra: Int)
}

/// An Android `MediaPlayer` drawing into a view in a panel window over UIKit's window, at a frame UIKit keeps it at
/// (as `WebViewHandle` is placed). It starts hidden and without a source.
public protocol MediaPlayerHandle: AnyObject {
    /// The frame in the window's pixels.
    func setFrame(x: Int, y: Int, width: Int, height: Int)
    func setVisible(_ visible: Bool)
    /// Loads a URL (`http(s)`, `file` or `content`), asynchronously; nil unloads it.
    func setSource(_ url: String?, headers: [String: String])
    func play()
    func pause()
    /// Seeks to the time; `exact` seeks to the closest frame, otherwise to the nearest sync frame. `id` comes back
    /// in `seekCompleted`.
    func seek(to seconds: Double, exact: Bool, id: Int)
    /// 0...1.
    func setVolume(_ volume: Float)
    /// Playback speed (Android 6 and later); 0 pauses.
    func setRate(_ rate: Float)
    func setScaling(_ scaling: VideoScaling)
    /// Where playback is, in seconds.
    var currentTime: Double { get }
    /// Releases the player and removes its view.
    func destroy()
    var onEvent: ((MediaPlayerEvent) -> Void)? { get set }
    /// The loaded media's tracks, in the player's order (empty before it's prepared).
    func tracks() -> [MediaPlayerTrack]
    /// Selects or deselects the track at an index of `tracks()` (audio and text tracks); whether the player took it.
    func selectTrack(_ index: Int, selected: Bool) -> Bool
}

extension MediaPlayerHandle {
    public func tracks() -> [MediaPlayerTrack] { [] }
    public func selectTrack(_ index: Int, selected: Bool) -> Bool { false }
}

/// One of a player's tracks, as Android's `MediaPlayer.getTrackInfo()` describes it.
public struct MediaPlayerTrack: Equatable, Sendable {
    public enum Kind: Int32, Sendable {
        case unknown = 0, video = 1, audio = 2, timedText = 3, subtitle = 4, metadata = 5
    }

    public var kind: Kind
    /// ISO 639-2, or `und`.
    public var language: String
    public var isSelected: Bool

    public init(kind: Kind, language: String, isSelected: Bool = false) {
        self.kind = kind
        self.language = language
        self.isSelected = isSelected
    }
}

/// The system's camera and media permissions, photo library and video player. Methods that start something return
/// false when they couldn't, and then never call their completion; otherwise it runs once, on the main thread.
///
/// `permission`, both `libraryAssets`, `saveToLibrary` and `loadImageNow` may be called on any thread (they block
/// it while they work); everything else is called on the main thread.
public protocol MediaServices: AnyObject {
    func permission(_ permission: MediaPermission) -> MediaPermissionGrant
    /// Shows the system's permission dialog, unless the permission is granted already or Android won't ask again.
    func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool
    /// The library's images and videos, newest first; empty without the permission.
    func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset]
    /// The items with these identifiers that still exist and can be read, in the order given.
    func libraryAssets(identifiers: [String]) -> [LibraryAsset]
    /// Adds the file to the shared library, on the calling thread. Nil when it was added, else why it wasn't.
    func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String?
    /// Writes the item's image to `path`, decoded upright and re-encoded (JPEG, or PNG when it has transparency):
    /// at full size when `maxWidth` or `maxHeight` is 0, else no larger than that box. A video's is a frame. The
    /// completion gets whether it worked.
    func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String, completion: @escaping (Bool) -> Void) -> Bool
    /// `loadImage` on the calling thread, which may be any thread.
    func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool
    /// Called on the main thread when the library changes.
    var onLibraryChange: (() -> Void)? { get set }
    /// A new player, or nil without the Java helper.
    func makePlayer() -> (any MediaPlayerHandle)?
    /// Copies the item's file, as it is stored, to `path`, on the calling thread. Whether it worked.
    func copyOriginal(identifier: String, to path: String) -> Bool
    /// Copies the start of the item's file, as it is stored, at most `maxLength` bytes, to `path`, on the calling
    /// thread (for reading a photo's metadata without copying all of it). Whether it worked.
    func copyOriginalPrefix(identifier: String, maxLength: Int, to path: String) -> Bool
    /// Where the item was taken, from its metadata (needs `ACCESS_MEDIA_LOCATION`, which Android strips it without),
    /// on the calling thread; nil when it has none.
    func location(identifier: String) -> (latitude: Double, longitude: Double)?
}

extension MediaServices {
    public func copyOriginal(identifier: String, to path: String) -> Bool { false }
    /// `copyOriginal`, cut to `maxLength` bytes.
    public func copyOriginalPrefix(identifier: String, maxLength: Int, to path: String) -> Bool {
        guard copyOriginal(identifier: identifier, to: path) else { return false }
        guard let file = FileHandle(forUpdatingAtPath: path) else { return false }
        defer { try? file.close() }
        let size = (try? file.seekToEnd()) ?? 0
        if size > UInt64(max(0, maxLength)) { try? file.truncate(atOffset: UInt64(max(0, maxLength))) }
        return true
    }
    public func location(identifier: String) -> (latitude: Double, longitude: Double)? { nil }
}

/// A platform with media services. `NDKPlatform` adopts it.
public protocol MediaServicesProviding: AnyObject {
    var mediaServices: (any MediaServices)? { get }
}

/// Media services that take precedence over the platform's, e.g. fakes in tests.
public enum MediaServicesOverride {
    nonisolated(unsafe) public static var media: (any MediaServices)?
}

/// Where the media frameworks find the services and keep what Android doesn't: whether a permission was asked for.
public enum MediaPlatform {
    nonisolated(unsafe) private static let mainKey: DispatchSpecificKey<Bool> = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()

    /// Whether the caller runs on the main queue, where the main actor and JNI calls run. That's not always the
    /// main thread: in tests a worker can drain it.
    public static var isMainQueue: Bool { Thread.isMainThread || DispatchQueue.getSpecific(key: mainKey) == true }

    public static var current: (any MediaServices)? {
        MediaServicesOverride.media ?? (Platforms.current as? any MediaServicesProviding)?.mediaServices
    }

    private static func askedKey(_ permission: MediaPermission) -> String { "AndroidKit.MediaPermissionAsked.\(permission.rawValue)" }

    /// The permission's state: not determined until the app has asked, denied after a refusal. Without the services
    /// (no Java helper, or a host without the feature) it's denied, as for a restricted device.
    /// Any thread may ask.
    public static func status(_ permission: MediaPermission) -> MediaPermissionStatus {
        guard let services = current else { return .denied }
        switch services.permission(permission) {
        case .granted: return .authorized
        case .limited: return .limited
        case .notGranted: return UserDefaults.standard.bool(forKey: askedKey(permission)) ? .denied : .notDetermined
        }
    }

    /// Asks for the permission, then calls the completion on the main thread with the new state. From another
    /// thread, it asks on the main thread.
    public static func request(_ permission: MediaPermission, completion: @escaping (MediaPermissionStatus) -> Void) {
        guard isMainQueue else {
            nonisolated(unsafe) let completion = completion
            DispatchQueue.main.async { request(permission, completion: completion) }
            return
        }
        let deliver: (MediaPermissionStatus) -> Void = { state in
            if MediaPlatform.isMainQueue { completion(state) } else { DispatchQueue.main.async { completion(state) } }
        }
        guard let services = current else { deliver(.denied); return }
        switch services.permission(permission) {
        case .granted: deliver(.authorized); return
        case .limited: deliver(.limited); return
        case .notGranted: break
        }
        let started = services.requestPermission(permission) { grant in
            UserDefaults.standard.set(true, forKey: askedKey(permission))
            switch grant {
            case .granted: deliver(.authorized)
            case .limited: deliver(.limited)
            case .notGranted: deliver(.denied)
            }
        }
        if !started {
            UserDefaults.standard.set(true, forKey: askedKey(permission))
            deliver(.denied)
        }
    }

    /// Forgets that the permission was asked for (tests).
    public static func resetAsked(_ permission: MediaPermission) {
        UserDefaults.standard.removeObject(forKey: askedKey(permission))
    }
}
