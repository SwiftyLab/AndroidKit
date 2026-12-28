#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The system pickers, MediaStore, file viewing and sharing, printing, local notifications and web views,
/// through AndroidKit's Java helpers (Android/java: DocumentsBridge, NotificationBridge, WebViewBridge,
/// UIKitFileProvider, UIKitNotificationReceiver). The helpers are in the APK unless it's built with
/// `hasCode="false"`; the provider and receiver also need declaring in the manifest (see docs/uikit/services.md).
/// Without the classes, `forActivity` returns nil and UIKit treats these features as unavailable.
public final class JNIDocuments: DocumentServices, LocalNotificationService, WebViewService {
    private let context: ActivityContext
    private let documents: JavaClass
    private let notifications: JavaClass?
    private let webViewClass: JavaClass?
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIDocuments?>()
    nonisolated(unsafe) private static var loaded: (documents: JavaClass, notifications: JavaClass?, webViews: JavaClass?)?

    /// Completions waiting for `DocumentsBridge.nativeResult`, by token.
    nonisolated(unsafe) static var pending: [Int64: (Int32, String) -> Void] = [:]
    nonisolated(unsafe) static var nextToken: Int64 = 1
    nonisolated(unsafe) static weak var notificationsInstance: JNIDocuments?

    /// The services for an activity, made once per activity; nil without the Java helpers.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIDocuments? {
        cache.service(for: activity) { JNIDocuments(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let documents = jni.loadAppClass("com.soumyamahunt.androidkit.DocumentsBridge", activity: object),
                  jni.registerNatives(documents, [("nativeResult", "(JILjava/lang/String;)V", unsafeBitCast(Self.result, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No DocumentsBridge in the APK (hasCode=\"false\"?): no pickers, photos, printing or file sharing")
                return nil
            }
            var notifications = jni.loadAppClass("com.soumyamahunt.androidkit.NotificationBridge", activity: object)
            if let n = notifications,
               !jni.registerNatives(n, [("nativeDeliver", "(Ljava/lang/String;)V", unsafeBitCast(Self.deliver, to: UnsafeMutableRawPointer.self))]) {
                notifications = nil
            }
            var webViews = jni.loadAppClass("com.soumyamahunt.androidkit.WebViewBridge", activity: object)
            if let w = webViews, !jni.registerNatives(w, [
                ("nativeShouldStart", "(JLjava/lang/String;I)Z", unsafeBitCast(JNIWebView.shouldStart, to: UnsafeMutableRawPointer.self)),
                ("nativeEvent", "(JILjava/lang/String;ILjava/lang/String;)V", unsafeBitCast(JNIWebView.event, to: UnsafeMutableRawPointer.self)),
                ("nativeScriptResult", "(JLjava/lang/String;)V", unsafeBitCast(JNIWebView.scriptResult, to: UnsafeMutableRawPointer.self)),
                ("nativeBack", "(J)Z", unsafeBitCast(JNIWebView.back, to: UnsafeMutableRawPointer.self)),
                ("nativeMessage", "(JLjava/lang/String;Ljava/lang/String;)V", unsafeBitCast(JNIWebView.message, to: UnsafeMutableRawPointer.self)),
                ("nativeDialog", "(JILjava/lang/String;Ljava/lang/String;J)Z", unsafeBitCast(JNIWebView.dialog, to: UnsafeMutableRawPointer.self)),
                ("nativeSchemeRequest", "(JJLjava/lang/String;Ljava/lang/String;Ljava/lang/String;)V",
                 unsafeBitCast(JNIWebView.schemeRequest, to: UnsafeMutableRawPointer.self)),
            ]) {
                webViews = nil
            }
            Self.loaded = (documents, notifications, webViews)
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        documents = loaded.documents
        notifications = loaded.notifications
        webViewClass = loaded.webViews
        if notifications != nil { Self.notificationsInstance = self }
    }

    // MARK: Native methods

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let result: @convention(c) (Env, jclass?, jlong, jint, jstring?) -> Void = { env, _, token, status, payload in
        guard let env else { return }
        let text = JNI(env: env).string(payload) ?? ""
        guard let completion = JNIDocuments.pending.removeValue(forKey: token) else { return }
        completion(status, text)
    }

    private static let deliver: @convention(c) (Env, jclass?, jstring?) -> Void = { env, _, payload in
        guard let env, let text = JNI(env: env).string(payload) else { return }
        JNIDocuments.notificationsInstance?.onDeliverWhileActive?(text)
    }

    static func token(_ completion: @escaping (Int32, String) -> Void) -> Int64 {
        let token = nextToken
        nextToken += 1
        pending[token] = completion
        return token
    }

    static func json(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The files a result's JSON lists.
    static func files(_ payload: String) -> [PickedFile] {
        guard let array = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [[String: Any]] else { return [] }
        return array.compactMap { o in
            guard let path = o["path"] as? String else { return nil }
            return PickedFile(path: path, name: (o["name"] as? String) ?? (path as NSString).lastPathComponent,
                              mimeType: o["mime"] as? String, sourceURI: o["uri"] as? String, isDirectory: (o["dir"] as? Bool) ?? false)
        }
    }

    static func pickerResult(_ status: Int32, _ payload: String) -> PickerResult {
        switch status {
        case 0: return .picked(files(payload))
        case 1: return .cancelled
        default: return .failed(payload)
        }
    }

    /// Calls a static `(Activity, long, String) -> boolean` helper with a request's JSON.
    private func start(_ method: String, _ request: [String: Any], completion: @escaping (Int32, String) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = Self.token(completion)
        let started = jni.withLocalFrame { () -> Bool? in
            guard let text = jni.string(Self.json(request)) else { return false }
            return jni.callStatic(documents, method, "(Landroid/app/Activity;JLjava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(object: text)], returning: .boolean)?.z == 1
        } ?? false
        if !started { Self.pending[token] = nil }
        return started
    }

    // MARK: DocumentServices

    public func openDocuments(mimeTypes: [String], allowsMultiple: Bool, folders: Bool, initialDirectoryURI: String?, copyTo directory: String,
                              completion: @escaping (PickerResult) -> Void) -> Bool {
        start("openDocuments", ["mimeTypes": mimeTypes, "multiple": allowsMultiple, "folders": folders,
                                "initialURI": initialDirectoryURI ?? "", "directory": directory]) { completion(Self.pickerResult($0, $1)) }
    }

    public func exportDocuments(paths: [String], mimeTypes: [String], completion: @escaping (PickerResult) -> Void) -> Bool {
        start("exportDocuments", ["paths": paths, "mimeTypes": mimeTypes]) { completion(Self.pickerResult($0, $1)) }
    }

    public func pickMedia(images: Bool, videos: Bool, limit: Int, copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool {
        start("pickMedia", ["images": images, "videos": videos, "limit": limit, "directory": directory]) { completion(Self.pickerResult($0, $1)) }
    }

    public func capture(video: Bool, front: Bool, maximumDuration: Double, outputPath: String, completion: @escaping (PickerResult) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = Self.token { completion(Self.pickerResult($0, $1)) }
        let started = jni.withLocalFrame { () -> Bool? in
            guard let path = jni.string(outputPath) else { return false }
            return jni.callStatic(documents, "capture", "(Landroid/app/Activity;JZZDLjava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(bool: video), jvalue(bool: front),
                                   jvalue(double: maximumDuration), jvalue(object: path)], returning: .boolean)?.z == 1
        } ?? false
        if !started { Self.pending[token] = nil }
        return started
    }

    public func cameraAvailability() -> CameraAvailability {
        guard let jni = JNI.current(),
              let bits = jni.callStatic(documents, "cameraFeatures", "(Landroid/app/Activity;)I", [jvalue(object: context.activity)], returning: .int)?.i
        else { return CameraAvailability(hasCamera: false, hasFrontCamera: false, hasRearCamera: false, hasFlash: false) }
        return CameraAvailability(hasCamera: bits & 1 != 0, hasFrontCamera: bits & 2 != 0, hasRearCamera: bits & 4 != 0, hasFlash: bits & 8 != 0)
    }

    public func saveToPhotos(path: String, mimeType: String, isVideo: Bool, completion: @escaping (String?) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = Self.token { status, payload in completion(status == 0 ? nil : payload) }
        let started = jni.withLocalFrame { () -> Bool? in
            guard let p = jni.string(path), let m = jni.string(mimeType) else { return false }
            return jni.callStatic(documents, "saveToPhotos", "(Landroid/app/Activity;JLjava/lang/String;Ljava/lang/String;Z)Z",
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(object: p), jvalue(object: m), jvalue(bool: isVideo)],
                                  returning: .boolean)?.z == 1
        } ?? false
        if !started { Self.pending[token] = nil }
        return started
    }

    public func viewFile(path: String, mimeType: String, chooserTitle: String?) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame { () -> Bool? in
            guard let p = jni.string(path), let m = jni.string(mimeType) else { return false }
            let title = chooserTitle.flatMap { jni.string($0) }
            return jni.callStatic(documents, "viewFile", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(object: p), jvalue(object: m), jvalue(object: title)],
                                  returning: .boolean)?.z == 1
        } ?? false
    }

    public func shareFiles(paths: [String], mimeTypes: [String], text: String?, subject: String?, title: String?) -> Bool {
        guard let jni = JNI.current() else { return false }
        let request: [String: Any] = ["paths": paths, "mimeTypes": mimeTypes, "text": text ?? "", "subject": subject ?? "", "title": title ?? ""]
        return jni.withLocalFrame { () -> Bool? in
            guard let json = jni.string(Self.json(request)) else { return false }
            return jni.callStatic(documents, "shareFiles", "(Landroid/app/Activity;Ljava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(object: json)], returning: .boolean)?.z == 1
        } ?? false
    }

    public func printPDF(path: String, jobName: String, completion: @escaping (PrintOutcome) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = Self.token { status, payload in
            completion(status == 0 ? .completed : status == 1 ? .cancelled : .failed(payload))
        }
        let started = jni.withLocalFrame { () -> Bool? in
            guard let p = jni.string(path), let name = jni.string(jobName) else { return false }
            return jni.callStatic(documents, "printPDF", "(Landroid/app/Activity;JLjava/lang/String;Ljava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(object: p), jvalue(object: name)],
                                  returning: .boolean)?.z == 1
        } ?? false
        if !started { Self.pending[token] = nil }
        return started
    }

    public var cacheDirectory: String? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let dir = jni.call(context.activity, .context, "getCacheDir", "()Ljava/io/File;", returning: .object)?.l else { return nil }
            return jni.text(dir)
        }
    }

    // MARK: LocalNotificationService

    public var onDeliverWhileActive: ((String) -> Void)?

    public func schedule(_ request: LocalNotificationRequest) -> Bool {
        guard let notifications, let jni = JNI.current() else { return false }
        return jni.withLocalFrame { () -> Bool? in
            guard let id = jni.string(request.identifier), let payload = jni.string(request.payload) else { return false }
            let title = request.title.flatMap { jni.string($0) }, body = request.body.flatMap { jni.string($0) }
            return jni.callStatic(notifications, "schedule",
                                  "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;JIZLjava/lang/String;)Z",
                                  [jvalue(object: context.activity), jvalue(object: id), jvalue(object: title), jvalue(object: body),
                                   jvalue(long: Int64((request.fireDate * 1000).rounded())), jvalue(int: Int32(truncatingIfNeeded: request.repeatInterval)),
                                   jvalue(bool: request.playsSound), jvalue(object: payload)], returning: .boolean)?.z == 1
        } ?? false
    }

    public func cancel(identifier: String) {
        guard let notifications, let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            guard let id = jni.string(identifier) else { return nil }
            jni.callStatic(notifications, "cancel", "(Landroid/app/Activity;Ljava/lang/String;)V",
                           [jvalue(object: context.activity), jvalue(object: id)], returning: .void)
            return true
        }
    }

    public var areNotificationsEnabled: Bool {
        guard let notifications, let jni = JNI.current() else { return false }
        return jni.callStatic(notifications, "areEnabled", "(Landroid/app/Activity;)Z", [jvalue(object: context.activity)], returning: .boolean)?.z == 1
    }

    public func requestAuthorization(completion: @escaping (Bool) -> Void) {
        guard let notifications, let jni = JNI.current() else { completion(false); return }
        let token = Self.token { _, payload in completion(payload == "true") }
        let started = jni.callStatic(notifications, "requestPermission", "(Landroid/app/Activity;J)Z",
                                     [jvalue(object: context.activity), jvalue(long: token)], returning: .boolean)?.z == 1
        if !started {
            Self.pending[token] = nil
            completion(areNotificationsEnabled)
        }
    }

    public func setAppActive(_ active: Bool) {
        guard let notifications, let jni = JNI.current() else { return }
        jni.callStatic(notifications, "setActive", "(Z)V", [jvalue(bool: active)], returning: .void)
    }

    public func takeOpenedNotification() -> String? {
        guard let notifications, let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            jni.string(jni.callStatic(notifications, "takeOpened", "(Landroid/app/Activity;)Ljava/lang/String;",
                                      [jvalue(object: context.activity)], returning: .object)?.l)
        }
    }

    /// The notification service, when NotificationBridge is in the APK.
    public var notificationService: (any LocalNotificationService)? { notifications != nil ? self : nil }

    // MARK: WebViewService

    public var webViewService: (any WebViewService)? { webViewClass != nil ? self : nil }

    public func makeWebView() -> (any WebViewHandle)? {
        guard let webViewClass else { return nil }
        return JNIWebView(context: context, cls: webViewClass)
    }
}

// The cookies and site data every web view of the app shares: CookieManager and WebStorage, through WebViewBridge.
extension JNIDocuments: WebSiteDataService {
    private func staticVoid(_ name: String, _ signature: String, _ strings: [String?], _ extra: [jvalue] = []) {
        guard let webViewClass, let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            let args = strings.map { jvalue(object: $0.flatMap { jni.string($0) }) } + extra
            jni.callStatic(webViewClass, name, signature, args, returning: .void)
            return true
        }
    }

    public func cookies(for url: String) -> String? {
        guard let webViewClass, let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            guard let text = jni.string(url) else { return nil }
            return jni.string(jni.callStatic(webViewClass, "cookies", "(Ljava/lang/String;)Ljava/lang/String;", [jvalue(object: text)],
                                             returning: .object)?.l)
        }
    }

    public func setCookie(_ setCookieHeader: String, for url: String) {
        staticVoid("setCookie", "(Ljava/lang/String;Ljava/lang/String;)V", [url, setCookieHeader])
    }

    public func removeAllCookies() { staticVoid("removeAllCookies", "()V", []) }

    public var acceptsCookies: Bool {
        get {
            guard let webViewClass, let jni = JNI.current() else { return true }
            return jni.callStatic(webViewClass, "acceptsCookies", "()Z", returning: .boolean)?.z != 0
        }
        set { staticVoid("setAcceptsCookies", "(Z)V", [], [jvalue(bool: newValue)]) }
    }

    public func removeWebStorage(origin: String?) {
        staticVoid("deleteWebStorage", "(Ljava/lang/String;)V", [origin])
    }

    public func clearCache() {
        guard let webViewClass, let jni = JNI.current() else { return }
        jni.callStatic(webViewClass, "clearCache", "(Landroid/app/Activity;)V", [jvalue(object: context.activity)], returning: .void)
    }
}

/// One `WebViewBridge`.
final class JNIWebView: ExtendedWebViewHandle, SettingsWebViewHandle {
    private let cls: JavaClass
    private let object: jobject
    private let id: Int64
    nonisolated(unsafe) private static var nextID: Int64 = 1
    nonisolated(unsafe) private static var live: [Int64: JNIWebView] = [:]
    nonisolated(unsafe) private static var scripts: [Int64: (String?) -> Void] = [:]

    var shouldStartLoad: ((String, WebNavigationType) -> Bool)?
    var didStartLoad: ((String) -> Void)?
    var didFinishLoad: ((String) -> Void)?
    var didFailLoad: ((String, Int, String) -> Void)?
    var goBackInApp: (() -> Bool)?
    var didReceiveMessage: ((String, String) -> Void)?
    var runDialog: ((WebDialogKind, String, String?, @escaping (Bool, String?) -> Void) -> Bool)?
    var didClose: (() -> Void)?
    var didCommitLoad: ((String) -> Void)?
    var renderProcessGone: (() -> Void)?
    var startSchemeTask: ((Int64, WebSchemeRequest) -> Void)?

    init?(context: ActivityContext, cls: JavaClass) {
        guard let jni = JNI.current() else { return nil }
        let id = Self.nextID
        Self.nextID += 1
        let made: jobject? = jni.withLocalFrame {
            guard let o = jni.callStatic(cls, "create", "(Landroid/app/Activity;J)L\(cls.name);",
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

    private func withStrings(_ values: [String?], _ body: (JNI, [jstring?]) -> Void) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            body(jni, values.map { $0.flatMap { jni.string($0) } })
            return true
        }
    }

    func setFrame(x: Int, y: Int, width: Int, height: Int) {
        void("setFrame", "(IIII)V", [jvalue(int: Int32(clamping: x)), jvalue(int: Int32(clamping: y)),
                                     jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func setVisible(_ visible: Bool) { void("setVisible", "(Z)V", [jvalue(bool: visible)]) }

    func loadURL(_ url: String, headers: [String: String]) {
        withStrings([url, JNIDocuments.json(headers)]) { jni, s in
            jni.call(object, cls, "loadURL", "(Ljava/lang/String;Ljava/lang/String;)V", [jvalue(object: s[0]), jvalue(object: s[1])], returning: .void)
        }
    }

    func loadHTML(_ html: String, baseURL: String?, mimeType: String, encoding: String) {
        withStrings([html, baseURL, mimeType, encoding]) { jni, s in
            jni.call(object, cls, "loadHTML", "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V",
                     s.map { jvalue(object: $0) }, returning: .void)
        }
    }

    func goBack() { void("goBack") }
    func goForward() { void("goForward") }
    func reload() { void("reload") }
    func stopLoading() { void("stopLoading") }

    func evaluateJavaScript(_ script: String, completion: @escaping (String?) -> Void) {
        let token = JNIDocuments.nextToken
        JNIDocuments.nextToken += 1
        Self.scripts[token] = completion
        withStrings([script]) { jni, s in
            jni.call(object, cls, "evaluate", "(Ljava/lang/String;J)V", [jvalue(object: s[0]), jvalue(long: token)], returning: .void)
        }
    }

    func setScalesPageToFit(_ scales: Bool) { void("setScalesPageToFit", "(Z)V", [jvalue(bool: scales)]) }
    func setMediaPlaybackRequiresUserGesture(_ requires: Bool) { void("setMediaPlaybackRequiresUserGesture", "(Z)V", [jvalue(bool: requires)]) }
    func applySettings(_ settings: WebPageSettings) {
        void("applySettings", "(ZIZ)V", [jvalue(bool: settings.javaScriptEnabled), jvalue(int: Int32(clamping: settings.minimumFontSize)),
                                          jvalue(bool: settings.safeBrowsingEnabled)])
    }

    var canGoBack: Bool { JNI.current().flatMap { $0.call(object, cls, "canGoBack", "()Z", returning: .boolean)?.z } == 1 }
    var canGoForward: Bool { JNI.current().flatMap { $0.call(object, cls, "canGoForward", "()Z", returning: .boolean)?.z } == 1 }

    var currentURL: String? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame { jni.string(jni.call(object, cls, "currentURL", "()Ljava/lang/String;", returning: .object)?.l) }
    }

    func destroy() {
        void("destroy")
        Self.live[id] = nil
    }

    // MARK: Scripting (WKWebView)

    func enableScripting() { void("enableScripting") }

    func setUserScripts(atStart: [String], atEnd: [String]) {
        withStrings([JNIDocuments.json(atStart), JNIDocuments.json(atEnd)]) { jni, s in
            jni.call(object, cls, "setUserScripts", "(Ljava/lang/String;Ljava/lang/String;)V", [jvalue(object: s[0]), jvalue(object: s[1])],
                     returning: .void)
        }
    }

    var title: String? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame { jni.string(jni.call(object, cls, "title", "()Ljava/lang/String;", returning: .object)?.l) }
    }

    func setUserAgent(_ userAgent: String?) {
        withStrings([userAgent]) { jni, s in
            jni.call(object, cls, "setUserAgent", "(Ljava/lang/String;)V", [jvalue(object: s[0])], returning: .void)
        }
    }

    func setAllowsFileAccess(_ allows: Bool) { void("setAllowsFileAccess", "(Z)V", [jvalue(bool: allows)]) }

    func setInspectable(_ inspectable: Bool) {
        JNI.current()?.callStatic(cls, "setInspectable", "(Z)V", [jvalue(bool: inspectable)], returning: .void)
    }

    // MARK: History, pictures and the app's schemes (WebKit)

    var history: WebHistory {
        guard let jni = JNI.current(),
              let json = jni.withLocalFrame({ jni.string(jni.call(object, cls, "history", "()Ljava/lang/String;", returning: .object)?.l) }) else { return WebHistory() }
        return Self.history(json)
    }

    static func history(_ json: String) -> WebHistory {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        else { return WebHistory() }
        let entries = ((o["items"] as? [[String: Any]]) ?? []).map { item -> WebHistoryEntry in
            let url = (item["url"] as? String) ?? ""
            return WebHistoryEntry(url: url, originalURL: (item["original"] as? String) ?? url, title: item["title"] as? String)
        }
        return WebHistory(entries: entries, currentIndex: (o["index"] as? Int) ?? -1)
    }

    func goBackOrForward(_ steps: Int) { void("goBackOrForward", "(I)V", [jvalue(int: Int32(clamping: steps))]) }

    func capture(pdf: Bool) -> Data? {
        guard let jni = JNI.current() else { return nil }
        let text = jni.withLocalFrame { jni.string(jni.call(object, cls, "capture", "(Z)Ljava/lang/String;", [jvalue(bool: pdf)], returning: .object)?.l) }
        return text.flatMap { Data(base64Encoded: $0) }
    }

    func setInterceptedSchemes(_ schemes: [String]) {
        withStrings([JNIDocuments.json(schemes)]) { jni, s in
            jni.call(object, cls, "setInterceptedSchemes", "(Ljava/lang/String;)V", [jvalue(object: s[0])], returning: .void)
        }
    }

    func respondToSchemeTask(_ task: Int64, status: Int, mimeType: String, encoding: String?, headers: [String: String], body: Data) {
        withStrings([mimeType, encoding, JNIDocuments.json(headers), body.base64EncodedString()]) { jni, s in
            jni.call(object, cls, "respondToSchemeTask", "(JILjava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V",
                     [jvalue(long: task), jvalue(int: Int32(clamping: status))] + s.map { jvalue(object: $0) }, returning: .void)
        }
    }

    func failSchemeTask(_ task: Int64) { void("failSchemeTask", "(J)V", [jvalue(long: task)]) }

    private func resolveDialog(_ token: Int64, accepted: Bool, text: String?) {
        withStrings([text]) { jni, s in
            jni.call(object, cls, "resolveDialog", "(JZLjava/lang/String;)V", [jvalue(long: token), jvalue(bool: accepted), jvalue(object: s[0])],
                     returning: .void)
        }
    }

    // MARK: From Java

    static let shouldStart: @convention(c) (JNIDocuments.Env, jclass?, jlong, jstring?, jint) -> jboolean = { env, _, id, url, type in
        guard let env, let view = JNIWebView.live[id], let text = JNI(env: env).string(url) else { return 1 }
        let navigation = WebNavigationType(rawValue: Int(type)) ?? .other
        return (view.shouldStartLoad?(text, navigation) ?? true) ? 1 : 0
    }

    static let event: @convention(c) (JNIDocuments.Env, jclass?, jlong, jint, jstring?, jint, jstring?) -> Void = { env, _, id, kind, url, code, message in
        guard let env, let view = JNIWebView.live[id] else { return }
        let jni = JNI(env: env)
        let link = jni.string(url) ?? ""
        switch kind {
        case 0: view.didStartLoad?(link)
        case 1: view.didFinishLoad?(link)
        case 2: view.didFailLoad?(link, Int(code), jni.string(message) ?? "")
        case 3: view.didCommitLoad?(link)
        case 4: view.renderProcessGone?()
        case 5: view.didClose?()
        default: break
        }
    }

    static let back: @convention(c) (JNIDocuments.Env, jclass?, jlong) -> jboolean = { _, _, id in
        JNIWebView.live[id]?.goBackInApp?() == true ? 1 : 0
    }

    static let message: @convention(c) (JNIDocuments.Env, jclass?, jlong, jstring?, jstring?) -> Void = { env, _, id, name, json in
        guard let env, let view = JNIWebView.live[id] else { return }
        let jni = JNI(env: env)
        guard let name = jni.string(name) else { return }
        view.didReceiveMessage?(name, jni.string(json) ?? "null")
    }

    static let dialog: @convention(c) (JNIDocuments.Env, jclass?, jlong, jint, jstring?, jstring?, jlong) -> jboolean = {
        env, _, id, kind, message, defaultText, token in
        guard let env, let view = JNIWebView.live[id], let run = view.runDialog else { return 0 }
        let jni = JNI(env: env)
        let kind = WebDialogKind(rawValue: Int(kind)) ?? .alert
        var answered = false
        let handled = run(kind, jni.string(message) ?? "", jni.string(defaultText)) { [weak view] accepted, text in
            guard !answered else { return }
            answered = true
            view?.resolveDialog(token, accepted: accepted, text: text)
        }
        return handled ? 1 : 0
    }

    static let schemeRequest: @convention(c) (JNIDocuments.Env, jclass?, jlong, jlong, jstring?, jstring?, jstring?) -> Void = {
        env, _, id, task, url, method, headers in
        guard let env else { return }
        let jni = JNI(env: env)
        guard let view = JNIWebView.live[id], let start = view.startSchemeTask, let link = jni.string(url) else {
            JNIWebView.live[id]?.failSchemeTask(task)
            return
        }
        let fields = (try? JSONSerialization.jsonObject(with: Data((jni.string(headers) ?? "{}").utf8))) as? [String: String] ?? [:]
        start(task, WebSchemeRequest(url: link, method: jni.string(method) ?? "GET", headers: fields))
    }

    static let scriptResult: @convention(c) (JNIDocuments.Env, jclass?, jlong, jstring?) -> Void = { env, _, token, json in
        guard let env, let completion = JNIWebView.scripts.removeValue(forKey: token) else { return }
        completion(JNI(env: env).string(json))
    }
}

extension jvalue {
    init(double value: Double) { self.init(); d = value }
}
#endif
