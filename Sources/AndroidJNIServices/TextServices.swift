#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The system spell checker and the input method's languages, through the APK's
/// `com.soumyamahunt.androidkit.TextServicesBridge` (Android's spell checker answers asynchronously, which
/// only Java can wait for). Without the class (no dex in the APK) there's no service.
public final class JNITextServices: TextServicesService {
    private let bridge: jobject
    private let bridgeClass: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNITextServices?>()
    /// How long a check waits for the spell checker. The first one also waits for the session to connect.
    static let timeoutMillis: Int32 = 1500

    /// The text services for an activity, made once per activity. Nil without the bridge class.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNITextServices? {
        cache.service(for: activity) { JNITextServices(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current(),
              let cls = jni.loadAppClass("com.soumyamahunt.androidkit.TextServicesBridge", activity: object)
        else {
            log(.info, "Text services: no TextServicesBridge class in the APK, so no spell checker")
            return nil
        }
        let made: jobject? = jni.withLocalFrame {
            guard let local = jni.new(cls, "(Landroid/content/Context;)V", [jvalue(object: object)]) else { return nil }
            return jni.newGlobalRef(local)
        }
        guard let made else { return nil }
        bridge = made
        bridgeClass = cls
        // Spell checks and the language lists are also read on background threads, and JavaClass's ID cache
        // isn't locked: look their IDs up now, on this thread, so the other threads only read the cache.
        _ = cls.method(jni, "spellCheckerLanguages", "()[Ljava/lang/String;")
        _ = cls.method(jni, "check", "(Ljava/lang/String;[Ljava/lang/String;II)[Ljava/lang/String;")
        _ = cls.method(jni, "inputLanguages", "()[Ljava/lang/String;")
        _ = JavaClass.string.ref(jni)
    }

    deinit {
        // The bridge holds the activity, and the spell checker's session the bridge: neither would be freed.
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { jni.call(bridge, bridgeClass, "close", "()V", returning: .void) }
        jni.fns.DeleteGlobalRef(jni.env, bridge)
    }

    public var spellCheckerLanguages: [String] {
        guard let jni = JNI.current() else { return [] }
        return jni.withLocalFrame {
            let array = jni.call(bridge, bridgeClass, "spellCheckerLanguages", "()[Ljava/lang/String;", returning: .object)?.l
            return jni.strings(array)
        } ?? []
    }

    public func checkSpelling(_ words: [String], language: String, suggestionLimit: Int) -> [SpellCheckResult]? {
        guard !words.isEmpty else { return [] }
        guard let jni = JNI.current() else { return nil }
        let entries: [String]? = jni.withLocalFrame(capacity: Int32(words.count + 16)) {
            guard let tag = jni.string(language), let array = jni.stringArray(words) else { return nil }
            let result = jni.call(bridge, bridgeClass, "check", "(Ljava/lang/String;[Ljava/lang/String;II)[Ljava/lang/String;",
                                  [jvalue(object: tag), jvalue(object: array), jvalue(int: Int32(clamping: suggestionLimit)), jvalue(int: Self.timeoutMillis)],
                                  returning: .object)?.l
            guard let result else { return nil }
            return jni.strings(result)
        }
        guard let entries, entries.count == words.count else { return nil }
        return entries.map(Self.result)
    }

    /// One word's entry: its `SuggestionsInfo` attributes, then its suggestions, tab-separated.
    static func result(_ entry: String) -> SpellCheckResult {
        let parts = entry.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        let attributes = Int32(parts.first ?? "0") ?? 0
        // SuggestionsInfo.RESULT_ATTR_IN_THE_DICTIONARY 1, RESULT_ATTR_LOOKS_LIKE_TYPO 2.
        let misspelled = attributes & 2 != 0 && attributes & 1 == 0
        return SpellCheckResult(isMisspelled: misspelled, suggestions: Array(parts.dropFirst()).filter { !$0.isEmpty })
    }

    public func inputLanguages() -> [String] {
        guard let jni = JNI.current() else { return [] }
        return jni.withLocalFrame {
            let array = jni.call(bridge, bridgeClass, "inputLanguages", "()[Ljava/lang/String;", returning: .object)?.l
            return jni.strings(array)
        } ?? []
    }
}

extension JNI {
    /// A `String[]` holding `values`, as a local reference.
    func stringArray(_ values: [String]) -> jobjectArray? {
        guard let stringClass = JavaClass.string.ref(self),
              let array = fns.NewObjectArray(env, jsize(values.count), stringClass, nil) else { _ = check("NewObjectArray"); return nil }
        for (i, value) in values.enumerated() {
            guard let s = string(value) else { return nil }
            fns.SetObjectArrayElement(env, array, jsize(i), s)
            deleteLocalRef(s)
        }
        return check("SetObjectArrayElement") ? nil : array
    }

    /// The strings in a `String[]` (null elements become empty strings).
    func strings(_ array: jobject?) -> [String] {
        guard let array else { return [] }
        let count = fns.GetArrayLength(env, array)
        var out: [String] = []
        out.reserveCapacity(Int(count))
        for i in 0..<count {
            let element = fns.GetObjectArrayElement(env, array, i)
            out.append(string(element) ?? "")
            deleteLocalRef(element)
        }
        return out
    }
}

extension JavaClass {
    nonisolated(unsafe) static let string = JavaClass("java/lang/String")
}
#endif
