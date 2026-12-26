#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The browser's in-app tab for SafariServices' SFSafariViewController: an `ACTION_VIEW` intent with the Custom
/// Tabs extras, which browsers that support Custom Tabs (Chrome, Firefox, Edge, Samsung Internet...) show over
/// the app with the given toolbar, and others open as an ordinary page. It needs only framework classes (no
/// AndroidX), so it works with `hasCode="false"`. The tab runs in the app's task, so Back or its close button
/// returns to the app.
public final class JNIBrowser: BrowserService {
    private let context: ActivityContext
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIBrowser?>()

    /// The service for an activity, made once per activity; nil without JNI.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIBrowser? {
        cache.service(for: activity) {
            guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
            if JNI.vm == nil { JNI.vm = vm }
            return JNIBrowser(context: ActivityContext(activity: object))
        }
    }

    init(context: ActivityContext) { self.context = context }

    // The Custom Tabs protocol's extras (androidx.browser's CustomTabsIntent writes the same keys).
    static let sessionExtra = "android.support.customtabs.extra.SESSION"
    static let toolbarColorExtra = "android.support.customtabs.extra.TOOLBAR_COLOR"
    static let titleVisibilityExtra = "android.support.customtabs.extra.TITLE_VISIBILITY"
    static let urlBarHidingExtra = "android.support.customtabs.extra.ENABLE_URLBAR_HIDING"

    public func openTab(_ request: BrowserTabRequest) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.withLocalFrame {
            guard let string = jni.string(request.url),
                  let uri = jni.callStatic(.uri, "parse", "(Ljava/lang/String;)Landroid/net/Uri;", [jvalue(object: string)], returning: .object)?.l,
                  let action = jni.string("android.intent.action.VIEW"),
                  let intent = jni.new(.intent, "(Ljava/lang/String;Landroid/net/Uri;)V", [jvalue(object: action), jvalue(object: uri)]),
                  let extras = jni.new(.bundle, "()V", []),
                  let session = jni.string(Self.sessionExtra)
            else { return false }
            // A session extra, even a null binder, is what asks for a Custom Tab rather than a plain page.
            jni.call(extras, .bundle, "putBinder", "(Ljava/lang/String;Landroid/os/IBinder;)V", [jvalue(object: session), jvalue(object: nil)],
                     returning: .void)
            jni.call(intent, .intent, "putExtras", "(Landroid/os/Bundle;)Landroid/content/Intent;", [jvalue(object: extras)], returning: .object)
            if let color = request.toolbarColor, let key = jni.string(Self.toolbarColorExtra) {
                jni.call(intent, .intent, "putExtra", "(Ljava/lang/String;I)Landroid/content/Intent;",
                         [jvalue(object: key), jvalue(int: Int32(bitPattern: color))], returning: .object)
            }
            if let key = jni.string(Self.titleVisibilityExtra) {
                // CustomTabsIntent.SHOW_PAGE_TITLE is 1, NO_TITLE 0.
                jni.call(intent, .intent, "putExtra", "(Ljava/lang/String;I)Landroid/content/Intent;",
                         [jvalue(object: key), jvalue(int: request.showsTitle ? 1 : 0)], returning: .object)
            }
            if let key = jni.string(Self.urlBarHidingExtra) {
                jni.call(intent, .intent, "putExtra", "(Ljava/lang/String;Z)Landroid/content/Intent;",
                         [jvalue(object: key), jvalue(bool: request.hidesToolbarOnScroll)], returning: .object)
            }
            // ActivityNotFoundException (no browser) is logged and cleared, and the call reports nil.
            return jni.call(context.activity, .activity, "startActivity", "(Landroid/content/Intent;)V", [jvalue(object: intent)],
                            returning: .void) != nil
        } ?? false
    }
}
#endif
