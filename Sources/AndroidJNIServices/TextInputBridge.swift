#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The Swift half of `com.soumyamahunt.androidkit.TextInputBridge` (Android/java): a 1-pixel view that
/// takes focus while a UIKit text responder is first responder and gives the input method an
/// `InputConnection`. The Java class only forwards; each connection call comes here (on the main thread,
/// the view's handler) and goes to UIKit's `InputConnectionClient`, which answers at once.
///
/// The class is in the APK only when the app packages AndroidKit's Java code (`hasCode="true"`). Without
/// it, `make` returns nil and text input falls back to key events (see TextInput.swift).
final class JNITextInputBridge {
    static let className = "com.soumyamahunt.androidkit.TextInputBridge"

    nonisolated(unsafe) static weak var current: JNITextInputBridge?
    nonisolated(unsafe) private static var loadedClass: JavaClass?
    /// `adb shell setprop debug.uikit.ime 1` logs every call the input method makes, and its thread.
    let verbose = JNIAccessibilityBridge.systemProperty("debug.uikit.ime") == "1"

    weak var client: (any InputConnectionClient)?
    /// Reads what keys type, for the keys the input method sends.
    weak var keys: JNITextInput?
    private let bridgeClass: JavaClass
    /// The Java view, a global reference.
    let view: jobject

    /// Loads the Java class, registers its native methods and adds the view to the activity.
    static func make(activity: jobject) -> JNITextInputBridge? {
        guard let jni = JNI.current() else { return nil }
        if loadedClass == nil {
            guard let javaClass = jni.loadAppClass(className, activity: activity) else {
                log(.info, "No \(className) in the APK (hasCode=\"false\"?): the input method sends key events only")
                return nil
            }
            guard registerNatives(jni, javaClass) else { return nil }
            loadedClass = javaClass
        }
        guard let javaClass = loadedClass else { return nil }
        let view: jobject? = jni.withLocalFrame {
            guard let object = jni.callStatic(javaClass, "install", "(Landroid/app/Activity;)L\(javaClass.name);",
                                              [jvalue(object: activity)], returning: .object)?.l else { return nil }
            return jni.newGlobalRef(object)
        }
        guard let view else { return nil }
        let bridge = JNITextInputBridge(class: javaClass, view: view)
        current = bridge
        log(.info, "Text input bridge installed: the input method edits through an input connection")
        return bridge
    }

    private init(class bridgeClass: JavaClass, view: jobject) {
        self.bridgeClass = bridgeClass
        self.view = view
    }

    deinit {
        guard let jni = JNI.current() else { return }
        jni.call(view, bridgeClass, "detach", "()V", returning: .void)
        jni.fns.DeleteGlobalRef(jni.env, view)
    }

    // MARK: From UIKit

    func restart(editing: Bool) {
        guard let jni = JNI.current() else { return }
        if verbose { log(.info, "IME: restart (editing: \(editing))") }
        jni.call(view, bridgeClass, "restart", "(Z)V", [jvalue(bool: editing)], returning: .void)
    }

    /// Focuses the view and asks for the keyboard; false until the input method manager serves the view.
    func show(_ jni: JNI) -> Bool {
        jni.call(view, bridgeClass, "show", "()Z", returning: .boolean)?.z == 1
    }

    func hide(_ jni: JNI) {
        jni.call(view, bridgeClass, "hide", "()V", returning: .void)
    }

    func updateSelection(_ s: TextInputSelection) {
        guard let jni = JNI.current() else { return }
        if verbose { log(.info, "IME: updateSelection \(s.selectionStart)-\(s.selectionEnd), composing \(s.composingStart)-\(s.composingEnd)") }
        jni.call(view, bridgeClass, "updateSelection", "(IIII)V",
                 [jvalue(int: Int32(s.selectionStart)), jvalue(int: Int32(s.selectionEnd)),
                  jvalue(int: Int32(s.composingStart)), jvalue(int: Int32(s.composingEnd))], returning: .void)
    }

    // MARK: Keys

    /// A `KeyEvent` the input method sent, as the presses UIKit gets for soft keyboard keys.
    func keys(from event: jobject, _ jni: JNI) -> [PlatformKey] {
        func int(_ name: String) -> Int32 { jni.call(event, .keyEvent, name, "()I", returning: .int)?.i ?? 0 }
        func long(_ name: String) -> Int64 { jni.call(event, .keyEvent, name, "()J", returning: .long)?.j ?? 0 }
        // KeyEvent times are uptimeMillis (CLOCK_MONOTONIC); KeyEventDetails counts nanoseconds.
        var details = KeyEventDetails(
            downTime: long("getDownTime") * 1_000_000, eventTime: long("getEventTime") * 1_000_000, action: int("getAction"),
            keyCode: int("getKeyCode"), repeatCount: int("getRepeatCount"), metaState: int("getMetaState"),
            deviceId: int("getDeviceId"), scanCode: int("getScanCode"), flags: int("getFlags"), source: int("getSource"))
        let modifiers = UInt32(bitPattern: details.metaState)
        let time = Double(details.eventTime) / 1e9
        let down: Int32 = 0, up: Int32 = 1
        func press(_ text: KeyCharacters, isDown: Bool) -> PlatformKey {
            PlatformKey(code: details.keyCode, isDown: isDown, characters: text.characters, modifiers: modifiers, timestamp: time,
                        charactersIgnoringModifiers: text.charactersIgnoringModifiers, isFromSoftKeyboard: true)
        }
        let none = KeyCharacters(characters: "", charactersIgnoringModifiers: "")
        switch details.action {
        case down:
            return [press(keys?.characters(for: details) ?? none, isDown: true)]
        case up:
            return [press(none, isDown: false)]
        default: // ACTION_MULTIPLE
            if details.keyCode == 0 { // KEYCODE_UNKNOWN: text no key types, which KeyEvent carries
                let characters: String? = jni.withLocalFrame {
                    jni.string(jni.call(event, .keyEvent, "getCharacters", "()Ljava/lang/String;", returning: .object)?.l)
                }
                guard let characters, !characters.isEmpty else { return [] }
                let text = KeyCharacters(characters: characters, charactersIgnoringModifiers: characters)
                return [press(text, isDown: true), press(text, isDown: false)]
            }
            details.action = down
            let text = keys?.characters(for: details) ?? none
            return Array(repeating: [press(text, isDown: true), press(text, isDown: false)], count: max(1, Int(details.repeatCount))).flatMap { $0 }
        }
    }

    // MARK: Native methods

    /// The bridge and its client for a call from Java, logging the call when verbose.
    private static func target(_ name: @autoclosure () -> String) -> (JNITextInputBridge, any InputConnectionClient)? {
        guard let bridge = current, let client = bridge.client else { return nil }
        if bridge.verbose { log(.info, "IME: \(name()) (\(gettid() == getpid() ? "main thread" : "thread \(gettid())"))") }
        return (bridge, client)
    }

    private static func setInts(_ env: UnsafeMutablePointer<JNIEnv?>, _ array: jintArray, _ values: [Int]) {
        var ints = values.map { jint(truncatingIfNeeded: $0) }
        env.pointee!.pointee.SetIntArrayRegion(env, array, 0, jsize(ints.count), &ints)
    }

    private static func registerNatives(_ jni: JNI, _ cls: JavaClass) -> Bool {
        typealias Env = UnsafeMutablePointer<JNIEnv?>?
        let startInput: @convention(c) (Env, jclass?, jintArray?) -> jstring? = { env, _, out in
            guard let env, let out, let (_, client) = JNITextInputBridge.target("startInput"), let c = client.inputConfiguration() else { return nil }
            JNITextInputBridge.setInts(env, out, [Int(c.inputType), Int(c.imeOptions), c.selectionStart, c.selectionEnd, Int(c.capsMode), c.surroundingTextOffset])
            return JNI(env: env).string(c.surroundingText)
        }
        let batchEdit: @convention(c) (Env, jclass?, jboolean) -> jboolean = { _, _, begin in
            guard let (_, client) = JNITextInputBridge.target(begin != 0 ? "beginBatchEdit" : "endBatchEdit") else { return 0 }
            return (begin != 0 ? client.beginBatchEdit() : client.endBatchEdit()) ? 1 : 0
        }
        let commitText: @convention(c) (Env, jclass?, jstring?, jint) -> jboolean = { env, _, text, cursor in
            guard let env, let (_, client) = JNITextInputBridge.target("commitText"), let text = JNI(env: env).string(text) else { return 0 }
            return client.commitText(text, newCursorPosition: Int(cursor)) ? 1 : 0
        }
        let setComposingText: @convention(c) (Env, jclass?, jstring?, jint) -> jboolean = { env, _, text, cursor in
            guard let env, let (_, client) = JNITextInputBridge.target("setComposingText"), let text = JNI(env: env).string(text) else { return 0 }
            return client.setComposingText(text, newCursorPosition: Int(cursor)) ? 1 : 0
        }
        let setComposingRegion: @convention(c) (Env, jclass?, jint, jint) -> jboolean = { _, _, start, end in
            guard let (_, client) = JNITextInputBridge.target("setComposingRegion(\(start), \(end))") else { return 0 }
            return client.setComposingRegion(start: Int(start), end: Int(end)) ? 1 : 0
        }
        let finishComposing: @convention(c) (Env, jclass?) -> jboolean = { _, _ in
            guard let (_, client) = JNITextInputBridge.target("finishComposingText") else { return 0 }
            return client.finishComposingText() ? 1 : 0
        }
        let deleteSurrounding: @convention(c) (Env, jclass?, jint, jint, jboolean) -> jboolean = { _, _, before, after, codePoints in
            guard let (_, client) = JNITextInputBridge.target("deleteSurroundingText(\(before), \(after)\(codePoints != 0 ? ", code points" : ""))") else { return 0 }
            return client.deleteSurroundingText(before: Int(before), after: Int(after), inCodePoints: codePoints != 0) ? 1 : 0
        }
        let replaceText: @convention(c) (Env, jclass?, jint, jint, jstring?, jint) -> jboolean = { env, _, start, end, text, cursor in
            guard let env, let (_, client) = JNITextInputBridge.target("replaceText(\(start), \(end))"), let text = JNI(env: env).string(text) else { return 0 }
            return client.replaceText(start: Int(start), end: Int(end), with: text, newCursorPosition: Int(cursor)) ? 1 : 0
        }
        let getText: @convention(c) (Env, jclass?, jint, jint) -> jstring? = { env, _, which, length in
            guard let env, let (_, client) = JNITextInputBridge.target(["getTextBeforeCursor", "getTextAfterCursor", "getSelectedText"][Int(min(2, max(0, which)))]) else { return nil }
            let text: String? = switch which {
            case 0: client.textBeforeCursor(Int(length))
            case 1: client.textAfterCursor(Int(length))
            default: client.selectedText()
            }
            return text.flatMap { JNI(env: env).string($0) }
        }
        let surrounding: @convention(c) (Env, jclass?, jint, jint, jintArray?) -> jstring? = { env, _, before, after, out in
            guard let env, let out, let (_, client) = JNITextInputBridge.target("getSurroundingText"),
                  let s = client.surroundingText(before: Int(before), after: Int(after)) else { return nil }
            JNITextInputBridge.setInts(env, out, [s.selectionStart, s.selectionEnd, s.offset])
            return JNI(env: env).string(s.text)
        }
        let capsMode: @convention(c) (Env, jclass?, jint) -> jint = { _, _, modes in
            JNITextInputBridge.target("getCursorCapsMode")?.1.cursorCapsMode(modes) ?? 0
        }
        let extracted: @convention(c) (Env, jclass?, jintArray?) -> jstring? = { env, _, out in
            guard let env, let out, let (_, client) = JNITextInputBridge.target("getExtractedText"), let s = client.extractedText() else { return nil }
            JNITextInputBridge.setInts(env, out, [s.selectionStart, s.selectionEnd, s.isSingleLine ? 1 : 0]) // ExtractedText.FLAG_SINGLE_LINE
            return JNI(env: env).string(s.text)
        }
        let setSelection: @convention(c) (Env, jclass?, jint, jint) -> jboolean = { _, _, start, end in
            guard let (_, client) = JNITextInputBridge.target("setSelection(\(start), \(end))") else { return 0 }
            return client.setSelection(start: Int(start), end: Int(end)) ? 1 : 0
        }
        let editorAction: @convention(c) (Env, jclass?, jint) -> jboolean = { _, _, action in
            guard let (_, client) = JNITextInputBridge.target("performEditorAction(\(action))") else { return 0 }
            return client.performEditorAction(action) ? 1 : 0
        }
        let menuAction: @convention(c) (Env, jclass?, jint) -> jboolean = { _, _, id in
            guard let (_, client) = JNITextInputBridge.target("performContextMenuAction(\(id))") else { return 0 }
            return client.performContextMenuAction(id) ? 1 : 0
        }
        let sendKey: @convention(c) (Env, jclass?, jobject?) -> jboolean = { env, _, event in
            guard let env, let event, let (bridge, client) = JNITextInputBridge.target("sendKeyEvent") else { return 0 }
            let presses = bridge.keys(from: event, JNI(env: env))
            if bridge.verbose { log(.info, "IME: keys \(presses.map { "\($0.code)\($0.isDown ? "↓" : "↑") \($0.characters.debugDescription)" })") }
            var handled = false
            for press in presses { handled = client.sendKey(press) || handled }
            return handled ? 1 : 0
        }
        func fn<T>(_ f: T) -> UnsafeMutableRawPointer { unsafeBitCast(f, to: UnsafeMutableRawPointer.self) }
        let methods: [(String, String, UnsafeMutableRawPointer)] = [
            ("nativeStartInput", "([I)Ljava/lang/String;", fn(startInput)),
            ("nativeBatchEdit", "(Z)Z", fn(batchEdit)),
            ("nativeCommitText", "(Ljava/lang/String;I)Z", fn(commitText)),
            ("nativeSetComposingText", "(Ljava/lang/String;I)Z", fn(setComposingText)),
            ("nativeSetComposingRegion", "(II)Z", fn(setComposingRegion)),
            ("nativeFinishComposingText", "()Z", fn(finishComposing)),
            ("nativeDeleteSurroundingText", "(IIZ)Z", fn(deleteSurrounding)),
            ("nativeReplaceText", "(IILjava/lang/String;I)Z", fn(replaceText)),
            ("nativeGetText", "(II)Ljava/lang/String;", fn(getText)),
            ("nativeSurroundingText", "(II[I)Ljava/lang/String;", fn(surrounding)),
            ("nativeCursorCapsMode", "(I)I", fn(capsMode)),
            ("nativeExtractedText", "([I)Ljava/lang/String;", fn(extracted)),
            ("nativeSetSelection", "(II)Z", fn(setSelection)),
            ("nativePerformEditorAction", "(I)Z", fn(editorAction)),
            ("nativeContextMenuAction", "(I)Z", fn(menuAction)),
            ("nativeSendKeyEvent", "(Landroid/view/KeyEvent;)Z", fn(sendKey)),
        ]
        guard let ref = cls.ref(jni) else { return false }
        // The names stay allocated: the VM may keep pointing at them.
        let table = methods.map { name, signature, f in
            JNINativeMethod(name: UnsafePointer(strdup(name)), signature: UnsafePointer(strdup(signature)), fnPtr: f)
        }
        let status = table.withUnsafeBufferPointer { jni.fns.RegisterNatives(jni.env, ref, $0.baseAddress, jint($0.count)) }
        if status != JNI_OK || jni.check("RegisterNatives(\(className))") {
            log(.error, "Couldn't register the text input bridge's native methods")
            return false
        }
        return true
    }
}

extension JNI {
    /// A class from the app's APK, through the activity's class loader (`FindClass` on the main thread only
    /// sees the framework's classes). Nil, without logging, when the APK doesn't have it.
    func loadAppClass(_ name: String, activity: jobject) -> JavaClass? {
        let loaded: jclass? = withLocalFrame {
            guard let loader = call(activity, .context, "getClassLoader", "()Ljava/lang/ClassLoader;", returning: .object)?.l,
                  let jname = string(name),
                  let loadClass = JavaClass.classLoader.method(self, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;")
            else { return nil }
            var args = [jvalue(object: jname)]
            let cls = fns.CallObjectMethodA(env, loader, loadClass, &args)
            if fns.ExceptionCheck(env) != 0 || cls == nil {
                fns.ExceptionClear(env)
                return nil
            }
            return newGlobalRef(cls!)
        }
        return loaded.map { JavaClass(name.replacingOccurrences(of: ".", with: "/"), global: $0) }
    }
}
#endif
