#if os(Android)
import Android
import CAndroidNDK
import Dispatch
import UIKitPlatform

/// The soft keyboard, the input method's connection, and what keys type.
///
/// The keyboard: `InputMethodManager.showSoftInput` only serves the focused view, and NativeActivity's
/// content view never takes focus in touch mode, so from Android 13 `ANativeActivity_showSoftInput` is
/// ignored ("view is not served"). When the APK has AndroidKit's Java code, the text input bridge's view
/// (TextInputBridge.swift) takes focus and gives the input method an `InputConnection` that edits UIKit's
/// text directly. Without it, this makes the content view focusable in touch mode and focuses it first;
/// that view has no input connection, so the input method sends key events, which NativeActivity passes to
/// native code.
///
/// What keys type: `android.view.KeyEvent.getUnicodeChar(metaState)`, which reads the key character map
/// of the device that sent the key (so non-US layouts and the soft keyboard's virtual device work). Dead
/// keys (accents) combine with the next key through `KeyEvent.getDeadChar`.
final class JNITextInput: TextInputService, InputConnectionService {
    private static let combiningAccent: Int32 = Int32(bitPattern: 0x8000_0000) // KeyCharacterMap.COMBINING_ACCENT
    private static let shiftAndCaps: Int32 = 0xC1 | 0x10_0000                 // META_SHIFT_MASK | META_CAPS_LOCK_ON
    private static let contentID: Int32 = 0x0102_0002                         // android.R.id.content
    private let context: ActivityContext
    private var pendingAccent: Int32 = 0
    private var contentView: jobject?
    /// The latest request, which a retry checks is still wanted.
    private var wantsKeyboard = false

    /// The input connection, when the APK has its Java class.
    private var bridge: JNITextInputBridge?

    init(_ context: ActivityContext) {
        self.context = context
        bridge = JNITextInputBridge.make(activity: context.activity)
        bridge?.keys = self
    }

    // MARK: Input connection

    var hasInputConnection: Bool { bridge != nil }

    var inputConnectionClient: (any InputConnectionClient)? {
        get { bridge?.client }
        set { bridge?.client = newValue }
    }

    func restartInput(editing: Bool) { bridge?.restart(editing: editing) }
    func updateSelection(_ selection: TextInputSelection) { bridge?.updateSelection(selection) }

    deinit {
        if let contentView, let jni = JNI.current() { jni.fns.DeleteGlobalRef(jni.env, contentView) }
    }

    // MARK: Keyboard

    func setKeyboardVisible(_ visible: Bool) -> Bool {
        wantsKeyboard = visible
        guard let jni = JNI.current(), let view = focusableView(jni),
              let manager = context.systemService(jni, "input_method") else { return false }
        if visible {
            _ = jni.call(view, .view, "requestFocus", "()Z", returning: .boolean)
            show(jni, view, manager, attempts: 10)
        } else {
            _ = jni.withLocalFrame { () -> Void? in
                guard let token = jni.call(view, .view, "getWindowToken", "()Landroid/os/IBinder;", returning: .object)?.l else { return nil }
                jni.call(manager, .inputMethodManager, "hideSoftInputFromWindow", "(Landroid/os/IBinder;I)Z",
                         [jvalue(object: token), jvalue(int: 0)], returning: .boolean)
                return nil
            }
        }
        return true
    }

    /// `showSoftInput` fails until the input method manager has taken the newly focused view as its served
    /// view, which happens on a later turn of the main looper: retry a few times.
    private func show(_ jni: JNI, _ view: jobject, _ manager: jobject, attempts: Int) {
        guard wantsKeyboard else { return }
        let shown = bridge.map { $0.show(jni) }
            ?? (jni.call(manager, .inputMethodManager, "showSoftInput", "(Landroid/view/View;I)Z",
                         [jvalue(object: view), jvalue(int: 0)], returning: .boolean)?.z == 1)
        guard !shown, attempts > 1 else {
            if !shown { log(.warning, "The input method manager didn't show the soft keyboard") }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, let jni = JNI.current() else { return }
            self.show(jni, view, manager, attempts: attempts - 1)
        }
    }

    /// The bridge's view, or NativeActivity's content view (the child of `android.R.id.content`) made
    /// focusable in touch mode.
    private func focusableView(_ jni: JNI) -> jobject? {
        if let bridge { return bridge.view }
        if let contentView { return contentView }
        return jni.withLocalFrame {
            guard let parent = jni.call(context.activity, .activity, "findViewById", "(I)Landroid/view/View;",
                                        [jvalue(int: Self.contentID)], returning: .object)?.l else { return nil }
            var view = parent
            if let count = jni.call(parent, .viewGroup, "getChildCount", "()I", returning: .int)?.i, count > 0,
               let child = jni.call(parent, .viewGroup, "getChildAt", "(I)Landroid/view/View;", [jvalue(int: 0)], returning: .object)?.l {
                view = child
            }
            var yes = jvalue()
            yes.z = 1
            jni.call(view, .view, "setFocusable", "(Z)V", [yes], returning: .void)
            jni.call(view, .view, "setFocusableInTouchMode", "(Z)V", [yes], returning: .void)
            contentView = jni.newGlobalRef(view)
            return contentView
        }
    }

    // MARK: Key characters

    func characters(for e: KeyEventDetails) -> KeyCharacters {
        let empty = KeyCharacters(characters: "", charactersIgnoringModifiers: "")
        guard let jni = JNI.current() else { return empty }
        let codes: (Int32, Int32)? = jni.withLocalFrame {
            // KeyEvent(downTime, eventTime, action, code, repeat, metaState, deviceId, scancode, flags, source); times in ms.
            let args = [jvalue(long: e.downTime / 1_000_000), jvalue(long: e.eventTime / 1_000_000), jvalue(int: e.action),
                        jvalue(int: e.keyCode), jvalue(int: e.repeatCount), jvalue(int: e.metaState), jvalue(int: e.deviceId),
                        jvalue(int: e.scanCode), jvalue(int: e.flags), jvalue(int: e.source)]
            guard let event = jni.new(.keyEvent, "(JJIIIIIIII)V", args),
                  let full = jni.call(event, .keyEvent, "getUnicodeChar", "(I)I", [jvalue(int: e.metaState)], returning: .int)?.i,
                  let plain = jni.call(event, .keyEvent, "getUnicodeChar", "(I)I", [jvalue(int: e.metaState & Self.shiftAndCaps)],
                                       returning: .int)?.i
            else { return nil }
            return (full, plain)
        }
        guard var (full, plain) = codes else { return empty }
        let isDown = e.action == 0 // AKEY_EVENT_ACTION_DOWN
        if full & Self.combiningAccent != 0 {
            if isDown { pendingAccent = full & ~Self.combiningAccent }
            return empty
        }
        if plain & Self.combiningAccent != 0 { plain = 0 }
        if isDown, pendingAccent != 0, full != 0 {
            let accent = pendingAccent
            pendingAccent = 0
            let composed = jni.callStatic(.keyEvent, "getDeadChar", "(II)I", [jvalue(int: accent), jvalue(int: full)], returning: .int)?.i ?? 0
            if composed != 0 {
                full = composed
            } else {
                // No combined form: type the accent, then the character, as Android's text listeners do.
                return KeyCharacters(characters: Self.text(accent) + Self.text(full), charactersIgnoringModifiers: Self.text(plain))
            }
        }
        return KeyCharacters(characters: Self.text(full), charactersIgnoringModifiers: Self.text(plain))
    }

    // MARK: Committed text

    private var warnedAboutCommittedText = false

    /// NativeActivity's native input queue copies a Java `KeyEvent` into a native one without its characters,
    /// so text an input method commits as one `ACTION_MULTIPLE` event is lost there. The Java event is still
    /// alive while native code handles it: `InputQueue` keeps it, keyed by the native event's address, until
    /// the event is finished. This finds it through private framework fields (`NativeActivity.mCurInputQueue`,
    /// `InputQueue.mActiveEventArray`, `ActiveInputEvent.mToken`, `ViewRootImpl.QueuedInputEvent.mEvent`)
    /// and reads `KeyEvent.getCharacters()`. If a step fails (a field missing on another Android version), it
    /// logs once; missing fields are remembered by `JavaClass`, so later events fail fast.
    func committedText(nativeEvent: UInt) -> String? {
        // With the bridge the input method commits text through the connection, and the keys it sends reach
        // UIKit from there (with their characters), so an event that still gets here isn't typed twice.
        guard bridge == nil, let jni = JNI.current() else { return nil }
        var step = "NativeActivity.mCurInputQueue"
        let text: String? = jni.withLocalFrame {
            guard let queue = jni.objectField(context.activity, .nativeActivity, "mCurInputQueue", "Landroid/view/InputQueue;") else { return nil }
            step = "InputQueue.mActiveEventArray"
            guard let active = jni.objectField(queue, .inputQueue, "mActiveEventArray", "Landroid/util/LongSparseArray;") else { return nil }
            step = "the queue's entry for the event"
            guard let entry = jni.call(active, .longSparseArray, "get", "(J)Ljava/lang/Object;",
                                       [jvalue(long: Int64(bitPattern: UInt64(nativeEvent)))], returning: .object)?.l else { return nil }
            step = "ActiveInputEvent.mToken"
            guard let token = jni.objectField(entry, .activeInputEvent, "mToken", "Ljava/lang/Object;") else { return nil }
            step = "QueuedInputEvent.mEvent"
            guard jni.isInstance(token, of: .queuedInputEvent),
                  let event = jni.objectField(token, .queuedInputEvent, "mEvent", "Landroid/view/InputEvent;"),
                  jni.isInstance(event, of: .keyEvent) else { return nil }
            step = "KeyEvent.getCharacters"
            let characters = jni.call(event, .keyEvent, "getCharacters", "()Ljava/lang/String;", returning: .object)?.l
            return jni.string(characters)
        }
        if text == nil, !warnedAboutCommittedText {
            warnedAboutCommittedText = true
            log(.warning, "Can't read the text an input method committed without key codes: no \(step)")
        }
        return text
    }

    private static func text(_ code: Int32) -> String {
        guard code > 0, let scalar = UnicodeScalar(UInt32(code)) else { return "" }
        return String(Character(scalar))
    }
}
#endif
