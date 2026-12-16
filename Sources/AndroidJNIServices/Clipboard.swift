#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The system clipboard through `ClipboardManager` (`getSystemService("clipboard")`). Text items are
/// `ClipData.newPlainText` items and URLs `newRawUri` items. Android lets only the focused app (or the
/// input method) read the clipboard, and from Android 12 shows a toast when an app reads what another
/// app copied.
final class JNIClipboard: PasteboardService {
    private let context: ActivityContext

    init(_ context: ActivityContext) { self.context = context }

    private func manager(_ jni: JNI) -> jobject? { context.systemService(jni, "clipboard") }

    func items() -> [PasteboardItem] {
        guard let jni = JNI.current(), let manager = manager(jni) else { return [] }
        return jni.withLocalFrame(capacity: 64) {
            guard let clip = jni.call(manager, .clipboardManager, "getPrimaryClip", "()Landroid/content/ClipData;", returning: .object)?.l,
                  let count = jni.call(clip, .clipData, "getItemCount", "()I", returning: .int)?.i else { return [] }
            var result: [PasteboardItem] = []
            for i in 0..<count {
                guard let item = jni.call(clip, .clipData, "getItemAt", "(I)Landroid/content/ClipData$Item;", [jvalue(int: i)],
                                          returning: .object)?.l else { continue }
                if let text = jni.call(item, .clipDataItem, "getText", "()Ljava/lang/CharSequence;", returning: .object)?.l,
                   let string = jni.text(text) {
                    result.append(.text(string))
                } else if let uri = jni.call(item, .clipDataItem, "getUri", "()Landroid/net/Uri;", returning: .object)?.l,
                          let string = jni.text(uri) {
                    result.append(.url(string))
                } else if let coerced = jni.call(item, .clipDataItem, "coerceToText", "(Landroid/content/Context;)Ljava/lang/CharSequence;",
                                                 [jvalue(object: context.activity)], returning: .object)?.l,
                          let string = jni.text(coerced), !string.isEmpty {
                    // Intents and HTML-only items.
                    result.append(.text(string))
                }
                jni.deleteLocalRef(item)
            }
            return result
        } ?? []
    }

    func setItems(_ items: [PasteboardItem]) {
        guard let jni = JNI.current(), let manager = manager(jni) else { return }
        _ = jni.withLocalFrame(capacity: 64) { () -> Void? in
            guard let first = items.first else {
                jni.call(manager, .clipboardManager, "clearPrimaryClip", "()V", returning: .void)
                return nil
            }
            guard let label = jni.string(""), let clip = makeClip(jni, label: label, first) else { return nil }
            for item in items.dropFirst() {
                guard let made = makeItem(jni, item) else { continue }
                jni.call(clip, .clipData, "addItem", "(Landroid/content/ClipData$Item;)V", [jvalue(object: made)], returning: .void)
            }
            jni.call(manager, .clipboardManager, "setPrimaryClip", "(Landroid/content/ClipData;)V", [jvalue(object: clip)], returning: .void)
            return nil
        }
    }

    var hasText: Bool {
        guard let jni = JNI.current(), let manager = manager(jni) else { return false }
        return jni.withLocalFrame {
            guard let description = primaryDescription(jni, manager), let mime = jni.string("text/*") else { return false }
            return jni.call(description, .clipDescription, "hasMimeType", "(Ljava/lang/String;)Z", [jvalue(object: mime)],
                            returning: .boolean)?.z == 1
        } ?? false
    }

    var contentsVersion: Int64? {
        guard let jni = JNI.current(), let manager = manager(jni) else { return nil }
        return jni.withLocalFrame {
            guard let description = primaryDescription(jni, manager) else { return nil }
            return jni.call(description, .clipDescription, "getTimestamp", "()J", returning: .long)?.j
        }
    }

    private func primaryDescription(_ jni: JNI, _ manager: jobject) -> jobject? {
        jni.call(manager, .clipboardManager, "getPrimaryClipDescription", "()Landroid/content/ClipDescription;", returning: .object)?.l
    }

    private func makeClip(_ jni: JNI, label: jobject, _ item: PasteboardItem) -> jobject? {
        switch item {
        case .text(let text):
            guard let string = jni.string(text) else { return nil }
            return jni.callStatic(.clipData, "newPlainText", "(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Landroid/content/ClipData;",
                                  [jvalue(object: label), jvalue(object: string)], returning: .object)?.l
        case .url(let url):
            guard let uri = parseURI(jni, url) else { return nil }
            return jni.callStatic(.clipData, "newRawUri", "(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;",
                                  [jvalue(object: label), jvalue(object: uri)], returning: .object)?.l
        }
    }

    private func makeItem(_ jni: JNI, _ item: PasteboardItem) -> jobject? {
        switch item {
        case .text(let text):
            guard let string = jni.string(text) else { return nil }
            return jni.new(.clipDataItem, "(Ljava/lang/CharSequence;)V", [jvalue(object: string)])
        case .url(let url):
            guard let uri = parseURI(jni, url) else { return nil }
            return jni.new(.clipDataItem, "(Landroid/net/Uri;)V", [jvalue(object: uri)])
        }
    }

    private func parseURI(_ jni: JNI, _ url: String) -> jobject? {
        guard let string = jni.string(url) else { return nil }
        return jni.callStatic(.uri, "parse", "(Ljava/lang/String;)Landroid/net/Uri;", [jvalue(object: string)], returning: .object)?.l
    }
}
#endif
