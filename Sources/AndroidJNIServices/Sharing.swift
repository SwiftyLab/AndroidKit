#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The system share sheet: `Intent.createChooser` over an `ACTION_SEND` intent of type `text/plain`, its
/// `EXTRA_TEXT` the items' text and URLs (one per line) and `EXTRA_SUBJECT` the subject. Images and files
/// would need a content provider to hand out `content://` URIs, which an app without Java code has none of.
public final class JNISharing: SharingService {
    private let context: ActivityContext
    nonisolated(unsafe) private static let cache = PerActivityCache<JNISharing?>()

    /// The share service for an activity, made once per activity.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNISharing? {
        cache.service(for: activity) { JNISharing(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        context = ActivityContext(activity: object)
    }

    public func share(_ items: [ShareItem], subject: String?, title: String?) -> Bool {
        guard let jni = JNI.current() else { return false }
        let text = items.map { item -> String in
            switch item {
            case .text(let s): return s
            case .url(let s): return s
            }
        }.joined(separator: "\n")
        return jni.withLocalFrame(capacity: 32) { () -> Bool in
            guard let action = jni.string("android.intent.action.SEND"),
                  let intent = jni.new(.intent, "(Ljava/lang/String;)V", [jvalue(object: action)]),
                  let type = jni.string("text/plain"),
                  jni.call(intent, .intent, "setType", "(Ljava/lang/String;)Landroid/content/Intent;", [jvalue(object: type)],
                           returning: .object) != nil
            else { return false }
            func put(_ key: String, _ value: String) {
                guard let k = jni.string(key), let v = jni.string(value) else { return }
                jni.call(intent, .intent, "putExtra", "(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;",
                         [jvalue(object: k), jvalue(object: v)], returning: .object)
            }
            put("android.intent.extra.TEXT", text)
            if let subject, !subject.isEmpty { put("android.intent.extra.SUBJECT", subject) }
            // The sharesheet shows the title over the shared text, as iOS's sheet shows a preview's.
            if let title, !title.isEmpty { put("android.intent.extra.TITLE", title) }
            let chooserTitle = title.flatMap { jni.string($0) }
            guard let chooser = jni.callStatic(.intent, "createChooser", "(Landroid/content/Intent;Ljava/lang/CharSequence;)Landroid/content/Intent;",
                                               [jvalue(object: intent), jvalue(object: chooserTitle)], returning: .object)?.l
            else { return false }
            return jni.call(context.activity, .activity, "startActivity", "(Landroid/content/Intent;)V", [jvalue(object: chooser)],
                            returning: .void) != nil
        } ?? false
    }
}

#endif
