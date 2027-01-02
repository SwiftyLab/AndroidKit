#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The media permissions, the photo library and video players, through AndroidKit's `MediaBridge` and
/// `PlayerBridge` Java helpers (and `DocumentsBridge`, whose results they share). Without the classes,
/// `forActivity` returns nil and AVFoundation and Photos treat these features as unavailable.
///
/// The permission checks, the library queries and saving only use the ContentResolver, so they run on the calling
/// thread; `lock` serializes every use of `MediaBridge`'s cached method IDs.
public final class JNIMedia: MediaServices, @unchecked Sendable {
    private let lock = NSLock()
    private let context: ActivityContext
    private let media: JavaClass
    private let playerClass: JavaClass?
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIMedia?>()
    nonisolated(unsafe) private static var loaded: (media: JavaClass, player: JavaClass?)?
    nonisolated(unsafe) static weak var libraryInstance: JNIMedia?

    public var onLibraryChange: (() -> Void)? {
        didSet { if onLibraryChange != nil { startObserving() } }
    }
    private var observing = false

    /// The services for an activity, made once per activity; nil without the Java helpers.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIMedia? {
        cache.service(for: activity) { JNIMedia(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        // Results come back through DocumentsBridge's, so it must be there and registered.
        guard JNIDocuments.forActivity(activity) != nil, let object = activity.pointee.clazz, let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let media = jni.loadAppClass("com.soumyamahunt.androidkit.MediaBridge", activity: object),
                  Self.register(jni, media, [("nativeLibraryChanged", "()V", unsafeBitCast(Self.libraryChanged, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No MediaBridge in the APK: no media permissions, photo library or video playback")
                return nil
            }
            var player = jni.loadAppClass("com.soumyamahunt.androidkit.PlayerBridge", activity: object)
            if let p = player, !Self.register(jni, p, [("nativeEvent", "(JIIID)V", unsafeBitCast(JNIPlayer.event, to: UnsafeMutableRawPointer.self))]) {
                player = nil
            }
            Self.loaded = (media, player)
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        media = loaded.media
        playerClass = loaded.player
    }

    private static func register(_ jni: JNI, _ cls: JavaClass, _ methods: [(String, String, UnsafeMutableRawPointer)]) -> Bool {
        guard let ref = cls.ref(jni) else { return false }
        let table = methods.map { name, signature, fn in
            JNINativeMethod(name: UnsafePointer(strdup(name)), signature: UnsafePointer(strdup(signature)), fnPtr: fn)
        }
        let status = table.withUnsafeBufferPointer { jni.fns.RegisterNatives(jni.env, ref, $0.baseAddress, jint($0.count)) }
        if status != JNI_OK || jni.check("RegisterNatives(\(cls.name))") {
            log(.error, "Couldn't register \(cls.name)'s native methods")
            return false
        }
        return true
    }

    private static let libraryChanged: @convention(c) (JNIDocuments.Env, jclass?) -> Void = { _, _ in
        JNIMedia.libraryInstance?.onLibraryChange?()
    }

    private func startObserving() {
        guard !observing, let jni = JNI.current() else { return }
        observing = true
        Self.libraryInstance = self
        lock.lock(); defer { lock.unlock() }
        jni.callStatic(media, "observe", "(Landroid/app/Activity;)V", [jvalue(object: context.activity)], returning: .void)
    }

    private static func code(_ permission: MediaPermission) -> Int32 {
        switch permission {
        case .camera: return 0
        case .microphone: return 1
        case .photoLibrary: return 2
        }
    }

    private static func grant(_ value: Int32) -> MediaPermissionGrant {
        switch value {
        case 1: return .granted
        case 2: return .limited
        default: return .notGranted
        }
    }

    // MARK: Permissions

    public func permission(_ permission: MediaPermission) -> MediaPermissionGrant {
        lock.lock(); defer { lock.unlock() }
        guard let jni = JNI.current(),
              let value = jni.callStatic(media, "permission", "(Landroid/app/Activity;I)I",
                                         [jvalue(object: context.activity), jvalue(int: Self.code(permission))], returning: .int)?.i
        else { return .notGranted }
        return Self.grant(value)
    }

    public func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = JNIDocuments.token { _, payload in completion(Self.grant(Int32(payload) ?? 0)) }
        lock.lock(); defer { lock.unlock() }
        let started = jni.callStatic(media, "requestPermission", "(Landroid/app/Activity;JI)Z",
                                     [jvalue(object: context.activity), jvalue(long: token), jvalue(int: Self.code(permission))],
                                     returning: .boolean)?.z == 1
        if !started { JNIDocuments.pending[token] = nil }
        return started
    }

    // MARK: The library

    static func assets(_ json: String?) -> [LibraryAsset] {
        guard let json, let array = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] else { return [] }
        return array.compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            func number(_ key: String) -> Double? { (o[key] as? NSNumber)?.doubleValue }
            return LibraryAsset(identifier: id, isVideo: (o["video"] as? Bool) ?? false, mimeType: o["mime"] as? String,
                                pixelWidth: Int(number("width") ?? 0), pixelHeight: Int(number("height") ?? 0),
                                creationDate: number("created"), modificationDate: number("modified"), duration: number("duration") ?? 0,
                                isFavorite: (o["favorite"] as? Bool) ?? false, name: o["name"] as? String,
                                albumIdentifier: o["album"] as? String, albumName: o["albumName"] as? String, addedDate: number("added"),
                                fileSize: number("size").map { Int($0) })
        }
    }

    public func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset] {
        guard let jni = JNI.current() else { return [] }
        let json: String? = lock.withLock { jni.withLocalFrame {
            jni.string(jni.callStatic(media, "assets", "(Landroid/app/Activity;ZZ)Ljava/lang/String;",
                                      [jvalue(object: context.activity), jvalue(bool: images), jvalue(bool: videos)], returning: .object)?.l)
        } }
        return Self.assets(json)
    }

    public func libraryAssets(identifiers: [String]) -> [LibraryAsset] {
        guard !identifiers.isEmpty, let jni = JNI.current() else { return [] }
        let json: String? = lock.withLock { jni.withLocalFrame {
            guard let ids = jni.string(JNIDocuments.json(identifiers)) else { return nil }
            return jni.string(jni.callStatic(media, "assetsWithIdentifiers", "(Landroid/app/Activity;Ljava/lang/String;)Ljava/lang/String;",
                                             [jvalue(object: context.activity), jvalue(object: ids)], returning: .object)?.l)
        } }
        return Self.assets(json)
    }

    public func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String, completion: @escaping (Bool) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = JNIDocuments.token { status, _ in completion(status == 0) }
        lock.lock()
        let started = jni.withLocalFrame { () -> Bool? in
            guard let uri = jni.string(identifier), let file = jni.string(path) else { return false }
            return jni.callStatic(media, "loadImage", "(Landroid/app/Activity;JLjava/lang/String;IILjava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(object: uri),
                                   jvalue(int: Int32(clamping: maxWidth)), jvalue(int: Int32(clamping: maxHeight)), jvalue(object: file)],
                                  returning: .boolean)?.z == 1
        } ?? false
        lock.unlock()
        if !started { JNIDocuments.pending[token] = nil }
        return started
    }

    public func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        lock.lock(); defer { lock.unlock() }
        return jni.withLocalFrame { () -> Bool? in
            guard let uri = jni.string(identifier), let file = jni.string(path) else { return false }
            return jni.callStatic(media, "loadImageNow", "(Landroid/app/Activity;Ljava/lang/String;IILjava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(object: uri), jvalue(int: Int32(clamping: maxWidth)),
                                   jvalue(int: Int32(clamping: maxHeight)), jvalue(object: file)], returning: .boolean)?.z == 1
        } ?? false
    }

    public func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String? {
        guard let jni = JNI.current() else { return "No Java environment" }
        lock.lock(); defer { lock.unlock() }
        let failure: String?? = jni.withLocalFrame { () -> String?? in
            guard let file = jni.string(path), let mime = jni.string(mimeType) else { return .some("Couldn't pass the file to Java") }
            let result = jni.callStatic(media, "saveNow", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Z)Ljava/lang/String;",
                                        [jvalue(object: context.activity), jvalue(object: file), jvalue(object: mime), jvalue(bool: isVideo)],
                                        returning: .object)
            guard let result else { return .some("MediaBridge.saveNow failed") }
            return .some(jni.string(result.l))
        }
        return failure ?? "Couldn't call MediaBridge.saveNow"
    }

    public func copyOriginal(identifier: String, to path: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        lock.lock(); defer { lock.unlock() }
        return jni.withLocalFrame { () -> Bool? in
            guard let uri = jni.string(identifier), let file = jni.string(path) else { return false }
            return jni.callStatic(media, "copyOriginal", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(object: uri), jvalue(object: file)], returning: .boolean)?.z == 1
        } ?? false
    }

    public func copyOriginalPrefix(identifier: String, maxLength: Int, to path: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        lock.lock(); defer { lock.unlock() }
        return jni.withLocalFrame { () -> Bool? in
            guard let uri = jni.string(identifier), let file = jni.string(path) else { return false }
            return jni.callStatic(media, "copyOriginalPrefix", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;I)Z",
                                  [jvalue(object: context.activity), jvalue(object: uri), jvalue(object: file),
                                   jvalue(int: Int32(clamping: maxLength))], returning: .boolean)?.z == 1
        } ?? false
    }

    public func location(identifier: String) -> (latitude: Double, longitude: Double)? {
        guard let jni = JNI.current() else { return nil }
        lock.lock(); defer { lock.unlock() }
        let text: String? = jni.withLocalFrame {
            guard let uri = jni.string(identifier) else { return nil }
            return jni.string(jni.callStatic(media, "location", "(Landroid/app/Activity;Ljava/lang/String;)Ljava/lang/String;",
                                             [jvalue(object: context.activity), jvalue(object: uri)], returning: .object)?.l)
        }
        return Self.coordinates(text)
    }

    static func coordinates(_ text: String?) -> (latitude: Double, longitude: Double)? {
        let parts = (text ?? "").split(separator: ",").compactMap { Double($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    // MARK: Players

    public func makePlayer() -> (any MediaPlayerHandle)? {
        guard let playerClass else { return nil }
        return JNIPlayer(context: context, cls: playerClass)
    }
}

/// One `PlayerBridge`.
final class JNIPlayer: MediaPlayerHandle {
    private let cls: JavaClass
    private let object: jobject
    private let id: Int64
    nonisolated(unsafe) private static var nextID: Int64 = 1
    nonisolated(unsafe) private static var live: [Int64: JNIPlayer] = [:]

    var onEvent: ((MediaPlayerEvent) -> Void)?

    init?(context: ActivityContext, cls: JavaClass) {
        guard let jni = JNI.current() else { return nil }
        let id = Self.nextID
        Self.nextID += 1
        let made: jobject? = jni.withLocalFrame {
            guard let o = jni.callStatic(cls, "create", "(Landroid/app/Activity;J)Lcom/soumyamahunt/androidkit/PlayerBridge;",
                                         [jvalue(object: context.activity), jvalue(long: id)], returning: .object)?.l else { return nil }
            return jni.newGlobalRef(o)
        }
        guard let made else { return nil }
        self.cls = cls
        object = made
        self.id = id
        Self.live[id] = self
    }

    deinit {
        guard let jni = JNI.current() else { return }
        jni.fns.DeleteGlobalRef(jni.env, object)
    }

    private func void(_ name: String, _ signature: String = "()V", _ args: [jvalue] = []) {
        guard let jni = JNI.current() else { return }
        jni.call(object, cls, name, signature, args, returning: .void)
    }

    func setFrame(x: Int, y: Int, width: Int, height: Int) {
        void("setFrame", "(IIII)V", [jvalue(int: Int32(clamping: x)), jvalue(int: Int32(clamping: y)),
                                     jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func setVisible(_ visible: Bool) { void("setVisible", "(Z)V", [jvalue(bool: visible)]) }

    func setSource(_ url: String?, headers: [String: String]) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            let u = url.flatMap { jni.string($0) }, h = jni.string(JNIDocuments.json(headers))
            jni.call(object, cls, "setSource", "(Ljava/lang/String;Ljava/lang/String;)V", [jvalue(object: u), jvalue(object: h)], returning: .void)
            return true
        }
    }

    func play() { void("play") }
    func pause() { void("pause") }
    func seek(to seconds: Double, exact: Bool, id: Int) {
        void("seek", "(DZI)V", [jvalue(double: seconds), jvalue(bool: exact), jvalue(int: Int32(truncatingIfNeeded: id))])
    }
    func setVolume(_ volume: Float) { void("setVolume", "(F)V", [jvalue(float: volume)]) }
    func setRate(_ rate: Float) { void("setRate", "(F)V", [jvalue(float: rate)]) }
    func setScaling(_ scaling: VideoScaling) { void("setScaling", "(I)V", [jvalue(int: scaling.rawValue)]) }

    var currentTime: Double {
        guard let jni = JNI.current(), let ms = jni.call(object, cls, "currentMillis", "()J", returning: .long)?.j else { return 0 }
        return Double(ms) / 1000
    }

    func tracks() -> [MediaPlayerTrack] {
        guard let jni = JNI.current() else { return [] }
        let json: String? = jni.withLocalFrame {
            jni.string(jni.call(object, cls, "trackInfo", "()Ljava/lang/String;", returning: .object)?.l)
        }
        return Self.tracks(json)
    }

    static func tracks(_ json: String?) -> [MediaPlayerTrack] {
        guard let data = json?.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return list.map { entry in
            MediaPlayerTrack(kind: MediaPlayerTrack.Kind(rawValue: Int32((entry["type"] as? NSNumber)?.intValue ?? 0)) ?? .unknown,
                             language: entry["language"] as? String ?? "und", isSelected: (entry["selected"] as? NSNumber)?.boolValue ?? false)
        }
    }

    func selectTrack(_ index: Int, selected: Bool) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.call(object, cls, "selectTrack", "(IZ)Z", [jvalue(int: Int32(clamping: index)), jvalue(bool: selected)], returning: .boolean)?.z == 1
    }

    func destroy() {
        void("destroy")
        Self.live[id] = nil
    }

    static let event: @convention(c) (JNIDocuments.Env, jclass?, jlong, jint, jint, jint, jdouble) -> Void = { _, _, id, kind, a, b, seconds in
        guard let player = JNIPlayer.live[id] else { return }
        let event: MediaPlayerEvent
        switch kind {
        case 0: event = .prepared(duration: seconds > 0 ? seconds : .nan, width: Int(a), height: Int(b))
        case 1: event = .videoSizeChanged(width: Int(a), height: Int(b))
        case 2: event = .buffering(true)
        case 3: event = .buffering(false)
        case 4: event = .seekCompleted(id: Int(a))
        case 5: event = .completed
        default: event = .failed(what: Int(a), extra: Int(b))
        }
        player.onEvent?(event)
    }
}
#endif
