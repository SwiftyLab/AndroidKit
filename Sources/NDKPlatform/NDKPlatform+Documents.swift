#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// Pickers, photos, printing, file sharing, local notifications and web views, through JNI and AndroidKit's
/// Java helpers, while the platform has its Java services (`servicesFactory` not nil).
extension NDKPlatform: DocumentServicesProviding {
    private var jniDocuments: JNIDocuments? {
        guard services != nil, let activity else { return nil }
        return JNIDocuments.forActivity(activity)
    }

    public var documentServices: (any DocumentServices)? { jniDocuments }
    public var localNotifications: (any LocalNotificationService)? { jniDocuments?.notificationService }
    public var webViews: (any WebViewService)? { jniDocuments?.webViewService }
}
#endif

#if os(Android)
import Android
import CAndroidNDK

extension NDKPlatform {
    /// Points `HOME` (and `CFFIXED_USER_HOME`, which Foundation reads before the password database's `/data`) at
    /// the app's files folder and `TMPDIR` at its cache, so Foundation's home, Documents and
    /// temporary directories are the app's own, writable folders (they aren't by default on Android).
    static func setUpFileEnvironment(_ activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let raw = activity.pointee.internalDataPath else { return }
        let files = String(cString: raw)
        let base = files.hasSuffix("/files") ? String(files.dropLast("/files".count)) : files
        let cache = base + "/cache"
        mkdir(files, 0o700)
        mkdir(cache, 0o700)
        if let home = getenv("HOME").map({ String(cString: $0) }), !home.isEmpty, home != "/", access(home, W_OK) == 0 {
            // Keep a writable HOME someone set.
        } else {
            setenv("HOME", files, 1)
        }
        if getenv("CFFIXED_USER_HOME") == nil, let home = getenv("HOME") { setenv("CFFIXED_USER_HOME", home, 1) }
        if let tmp = getenv("TMPDIR"), access(tmp, W_OK) == 0 {
            // Keep a writable TMPDIR.
        } else {
            setenv("TMPDIR", cache + "/", 1)
        }
    }
}
#endif
