#if os(Android)
import Android
import CAndroidNDK
import Dispatch
import UIKitPlatform

/// The Swift half of `com.soumyamahunt.androidkit.AccessibilityBridge` (Android/java), the
/// `AccessibilityNodeProvider` that shows UIKit's elements to TalkBack as virtual views of NativeActivity's
/// content view. The Java class only forwards; this answers it from the latest `AccessibilityTree`:
/// node descriptions, hit testing for touch exploration, the screen reader's focus, and actions (which go to
/// UIKit on a later turn of the main queue).
///
/// The class is in the APK only when the app packages AndroidKit's Java code (`hasCode="true"`). It's
/// loaded through the activity's class loader (`FindClass` on the main thread only sees the framework's
/// classes); when it's missing, `make` returns nil and the app runs without it, as before.
final class JNIAccessibilityBridge {
    static let className = "com.soumyamahunt.androidkit.AccessibilityBridge"
    /// Android's `View.NO_ID`-like "none" for the Java side.
    static let none = Int32.min
    /// IDs of custom actions: `customActionBase + index`, clear of the framework's action IDs.
    static let customActionBase: Int32 = 0x7F_FF_00_00

    nonisolated(unsafe) static weak var current: JNIAccessibilityBridge?
    /// The Java class, once loaded, with its native methods registered.
    nonisolated(unsafe) private static var loadedClass: JavaClass?
    /// `adb shell setprop debug.uikit.accessibility 1` logs trees, focus moves and actions.
    let verbose = JNIAccessibilityBridge.systemProperty("debug.uikit.accessibility") == "1"

    let store = AccessibilityTreeStore()
    weak var client: (any AccessibilityTreeClient)?
    /// `AccessibilityManager.isEnabled()`: a service reads the screen.
    private(set) var isEnabled = false
    private let bridgeClass: JavaClass
    private let bridge: jobject
    private let host: jobject
    /// The title last given to the host view as its accessibility pane title.
    private var paneTitle: String?

    /// Loads the Java class, registers its native methods and installs it on the activity's content view.
    static func make(activity: jobject) -> JNIAccessibilityBridge? {
        guard let jni = JNI.current() else { return nil }
        // Loaded and registered once per process: a recreated activity has the same class loader.
        if loadedClass == nil {
            guard let javaClass = load(jni, activity: activity) else { return nil }
            loadedClass = javaClass
        }
        guard let javaClass = loadedClass else { return nil }
        let made: (jobject, jobject)? = jni.withLocalFrame {
            guard let object = jni.callStatic(javaClass, "install", "(Landroid/app/Activity;)L\(javaClass.name);",
                                              [jvalue(object: activity)], returning: .object)?.l,
                  let view = jni.call(object, javaClass, "host", "()Landroid/view/View;", returning: .object)?.l,
                  let bridge = jni.newGlobalRef(object), let host = jni.newGlobalRef(view)
            else { return nil }
            return (bridge, host)
        }
        guard let made else { return nil }
        let result = JNIAccessibilityBridge(class: javaClass, bridge: made.0, host: made.1)
        result.isEnabled = jni.call(made.0, javaClass, "isEnabled", "()Z", returning: .boolean)?.z == 1
        current = result
        log(.info, "Accessibility bridge installed (an accessibility service is \(result.isEnabled ? "on" : "off"))")
        return result
    }

    /// The Java class and its native methods: the class comes through the activity's class loader, as
    /// `FindClass` on the main thread only sees the framework's classes. Nil without the class.
    private static func load(_ jni: JNI, activity: jobject) -> JavaClass? {
        let fns = jni.fns, env = jni.env
        let loaded: jclass? = jni.withLocalFrame {
            guard let loader = jni.call(activity, .context, "getClassLoader", "()Ljava/lang/ClassLoader;", returning: .object)?.l,
                  let name = jni.string(className),
                  let loadClass = JavaClass.classLoader.method(jni, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;")
            else { return nil }
            var args = [jvalue(object: name)]
            let cls = fns.CallObjectMethodA(env, loader, loadClass, &args)
            if fns.ExceptionCheck(env) != 0 || cls == nil {
                fns.ExceptionClear(env)
                return nil
            }
            return jni.newGlobalRef(cls!)
        }
        guard let loaded else {
            log(.info, "No \(className) in the APK (hasCode=\"false\"?): TalkBack sees the window as one view")
            return nil
        }
        let javaClass = JavaClass(className.replacingOccurrences(of: ".", with: "/"), global: loaded)
        guard registerNatives(jni, loaded) else {
            fns.DeleteGlobalRef(env, loaded)
            return nil
        }
        return javaClass
    }

    private init(class bridgeClass: JavaClass, bridge: jobject, host: jobject) {
        self.bridgeClass = bridgeClass
        self.bridge = bridge
        self.host = host
    }

    deinit {
        guard let jni = JNI.current() else { return }
        jni.call(bridge, bridgeClass, "detach", "()V", returning: .void)
        jni.fns.DeleteGlobalRef(jni.env, bridge)
        jni.fns.DeleteGlobalRef(jni.env, host)
    }

    // MARK: From UIKit

    func update(_ tree: AccessibilityTree) {
        let old = store.tree
        guard store.replace(with: tree), let jni = JNI.current() else { return }
        if verbose {
            let described = tree.ordered.map { "\($0.id) \($0.role.rawValue) \($0.label ?? "-")\($0.isVisible ? "" : " (hidden)")" }
            log(.info, "Accessibility tree: " + described.joined(separator: "; "))
        }
        jni.call(bridge, bridgeClass, "notifyContentChanged", "()V", returning: .void)
        // What an Android view tells the services itself: typed text, a new state, keyboard focus.
        guard isEnabled else { return }
        for change in tree.changes(from: old) {
            switch change {
            case let .text(id, before, from, removed, added):
                _ = jni.withLocalFrame { () -> Void? in
                    let string = jni.string(before)
                    jni.call(bridge, bridgeClass, "sendTextChanged", "(ILjava/lang/String;III)V",
                             [jvalue(int: id), jvalue(object: string), jvalue(int: Int32(clamping: from)),
                              jvalue(int: Int32(clamping: removed)), jvalue(int: Int32(clamping: added))], returning: .void)
                    return nil
                }
            case .state(let id):
                sendEvent(id, type: Event.windowContentChanged, changes: Event.contentChangeStateDescription)
            case .inputFocus(let id):
                sendEvent(id, type: Event.viewFocused)
            }
        }
    }

    func send(_ event: AccessibilityEvent) {
        switch event {
        case .contentChanged:
            guard let jni = JNI.current() else { return }
            jni.call(bridge, bridgeClass, "notifyContentChanged", "()V", returning: .void)
        case .screenChanged(let title):
            // TalkBack drops a plain TYPE_WINDOW_STATE_CHANGED from a view, but announces a pane whose title
            // changes, the way it announces a new fragment: so the new screen's title becomes the pane title.
            if let title, title != paneTitle, let jni = JNI.current() {
                paneTitle = title
                _ = jni.withLocalFrame { () -> Void? in
                    let string = jni.string(title)
                    jni.call(host, .view, "setAccessibilityPaneTitle", "(Ljava/lang/CharSequence;)V",
                             [jvalue(object: string)], returning: .void)
                    return nil
                }
            } else {
                sendEvent(AccessibilityTree.rootID, type: Event.windowStateChanged)
            }
        case .focus(let id):
            moveFocus(to: id)
        case .scrolled(let id):
            sendEvent(id, type: Event.viewScrolled)
        case .clicked(let id):
            sendEvent(id, type: Event.viewClicked)
        }
    }

    private func sendEvent(_ id: Int32, type: Int32, changes: Int32 = 0, text: String? = nil) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Void? in
            let string = text.flatMap { jni.string($0) }
            jni.call(bridge, bridgeClass, "sendEvent", "(IIILjava/lang/String;)V",
                     [jvalue(int: id), jvalue(int: type), jvalue(int: changes), jvalue(object: string)], returning: .void)
            return nil
        }
    }

    /// Moves the screen reader's focus, tells the services, and tells UIKit on the next main queue turn.
    @discardableResult
    func moveFocus(to id: Int32?) -> Bool {
        if let id, store.node(id) == nil { return false }
        let (changed, old) = store.setFocus(id)
        guard changed else { return id != nil }
        if verbose { log(.info, "Accessibility focus: \(id.flatMap { store.node($0)?.label } ?? "none")") }
        if let old { sendEvent(old, type: Event.accessibilityFocusCleared) }
        if let id { sendEvent(id, type: Event.accessibilityFocused) }
        DispatchQueue.main.async { [weak self] in self?.client?.accessibilityFocusDidChange(to: id, from: old) }
        return true
    }

    // MARK: From Java

    /// Describes a node, or the host's children for `HOST_VIEW_ID` (-1). False for an unknown node.
    func fill(_ jni: JNI, _ info: jobject, _ id: Int32, screen: (x: Int32, y: Int32), host hostOrigin: (x: Int32, y: Int32)) -> Bool {
        let tree = store.tree
        let focused = store.focused
        let cls = JavaClass.nodeInfo
        if id == AccessibilityTree.rootID {
            for child in tree.roots {
                jni.call(info, cls, "addChild", "(Landroid/view/View;I)V", [jvalue(object: host), jvalue(int: child)], returning: .void)
            }
            return true
        }
        guard let node = tree[id] else { return false }
        _ = jni.withLocalFrame(capacity: 64) { () -> Void? in
            func set(_ name: String, _ value: Bool) {
                jni.call(info, cls, name, "(Z)V", [jvalue(bool: value)], returning: .void)
            }
            func text(_ name: String, _ value: String?) {
                guard let value, let string = jni.string(value) else { return }
                jni.call(info, cls, name, "(Ljava/lang/CharSequence;)V", [jvalue(object: string)], returning: .void)
                jni.deleteLocalRef(string)
            }
            func setRect(_ name: String, _ x: Int32, _ y: Int32, _ w: Int32, _ h: Int32) {
                guard let r = jni.new(.rect, "(IIII)V", [jvalue(int: x), jvalue(int: y), jvalue(int: x &+ w), jvalue(int: y &+ h)])
                else { return }
                jni.call(info, cls, name, "(Landroid/graphics/Rect;)V", [jvalue(object: r)], returning: .void)
                jni.deleteLocalRef(r)
            }

            if node.parent == AccessibilityTree.rootID {
                jni.call(info, cls, "setParent", "(Landroid/view/View;)V", [jvalue(object: host)], returning: .void)
            } else {
                jni.call(info, cls, "setParent", "(Landroid/view/View;I)V", [jvalue(object: host), jvalue(int: node.parent)], returning: .void)
            }
            for child in node.children {
                jni.call(info, cls, "addChild", "(Landroid/view/View;I)V", [jvalue(object: host), jvalue(int: child)], returning: .void)
            }

            text("setClassName", Self.className(node.role))
            switch node.role {
            case .staticText, .button, .link, .toggle:
                text("setText", node.label)
                text("setStateDescription", node.role == .toggle ? nil : node.value)
            case .textField:
                text("setText", node.value ?? "")
                // TalkBack reads the hint after the text, or in its place while the field is empty: the
                // label and placeholder (UIKit's hint, too).
                var hints: [String] = []
                for part in [node.label, node.placeholder, node.hint] {
                    if let part, !part.isEmpty, !hints.contains(part) { hints.append(part) }
                }
                text("setHintText", hints.isEmpty ? nil : hints.joined(separator: ", "))
                set("setPassword", node.isPassword)
                set("setFocusable", node.isEditable)
                set("setFocused", node.isInputFocused)
                if node.isEditable { addAction(jni, info, node.isInputFocused ? Action.clearFocus : Action.focus) }
            default:
                text("setContentDescription", node.label)
                text("setStateDescription", node.value)
            }
            if node.role != .textField { text("setHintText", node.hint) }
            if let identifier = node.identifier, let string = jni.string(identifier) {
                jni.call(info, cls, "setViewIdResourceName", "(Ljava/lang/String;)V", [jvalue(object: string)], returning: .void)
                jni.deleteLocalRef(string)
            }

            let f = node.frame
            setRect("setBoundsInScreen", f.x &+ screen.x, f.y &+ screen.y, f.z, f.w)
            let origin = tree[node.parent].map { (x: $0.frame.x, y: $0.frame.y) } ?? hostOrigin
            setRect("setBoundsInParent", f.x &- origin.x, f.y &- origin.y, f.z, f.w)

            set("setVisibleToUser", node.isVisible && f.z > 0 && f.w > 0)
            set("setImportantForAccessibility", true)
            set("setEnabled", node.isEnabled)
            set("setSelected", node.isSelected)
            set("setHeading", node.isHeader)
            set("setClickable", node.isClickable)
            if node.isFocusable {
                set("setScreenReaderFocusable", true)
                set("setAccessibilityFocused", focused == id)
                addAction(jni, info, focused == id ? Action.clearAccessibilityFocus : Action.accessibilityFocus)
            }
            if node.role == .toggle {
                set("setCheckable", true)
                set("setChecked", node.isChecked)
            }
            if node.isClickable { addAction(jni, info, Action.click) }
            if node.isScrollContainer {
                set("setScrollable", node.canScrollForward || node.canScrollBackward)
            }
            if let c = node.collectionInfo,
               let collection = jni.callStatic(.collectionInfo, "obtain", "(IIZ)L\(JavaClass.collectionInfo.name);",
                                               [jvalue(int: c.rowCount), jvalue(int: c.columnCount), jvalue(bool: false)], returning: .object)?.l {
                jni.call(info, cls, "setCollectionInfo", "(L\(JavaClass.collectionInfo.name);)V", [jvalue(object: collection)], returning: .void)
                jni.deleteLocalRef(collection)
            }
            if let c = node.collectionItemInfo,
               let item = jni.callStatic(.collectionItemInfo, "obtain", "(IIIIZZ)L\(JavaClass.collectionItemInfo.name);",
                                         [jvalue(int: c.row), jvalue(int: 1), jvalue(int: c.column), jvalue(int: 1),
                                          jvalue(bool: c.isHeading), jvalue(bool: node.isSelected)], returning: .object)?.l {
                jni.call(info, cls, "setCollectionItemInfo", "(L\(JavaClass.collectionItemInfo.name);)V", [jvalue(object: item)], returning: .void)
                jni.deleteLocalRef(item)
            }
            if node.canScrollForward { addAction(jni, info, Action.scrollForward) }
            if node.canScrollBackward { addAction(jni, info, Action.scrollBackward) }
            if node.isEditable {
                set("setEditable", true)
                addAction(jni, info, Action.setText)
            }
            for (i, name) in node.customActions.enumerated() {
                guard let label = jni.string(name),
                      let action = jni.new(.accessibilityAction, "(ILjava/lang/CharSequence;)V",
                                           [jvalue(int: Self.customActionBase + Int32(i)), jvalue(object: label)])
                else { continue }
                jni.call(info, cls, "addAction", "(Landroid/view/accessibility/AccessibilityNodeInfo$AccessibilityAction;)V",
                         [jvalue(object: action)], returning: .void)
                jni.deleteLocalRef(action)
                jni.deleteLocalRef(label)
            }
            return nil
        }
        return true
    }

    private func addAction(_ jni: JNI, _ info: jobject, _ action: Int32) {
        jni.call(info, .nodeInfo, "addAction", "(I)V", [jvalue(int: action)], returning: .void)
    }

    /// The focusable element under a point in window pixels, for touch exploration.
    func hitTest(x: Float, y: Float) -> Int32 {
        let tree = store.tree
        guard let id = tree.hitTest(x: x, y: y), tree[id]?.isFocusable == true else { return Self.none }
        return id
    }

    /// Runs an action. Focus changes happen now; the rest go to UIKit on the next main queue turn, and
    /// return true when the node supports them.
    func perform(_ jni: JNI, _ id: Int32, _ action: Int32, _ arguments: jobject?) -> Bool {
        guard let node = store.node(id) else { return false }
        let request: AccessibilityAction
        switch action {
        case Action.accessibilityFocus:
            return node.isFocusable && moveFocus(to: id)
        case Action.clearAccessibilityFocus:
            guard store.focused == id else { return false }
            return moveFocus(to: nil)
        case Action.click:
            guard node.isClickable else { return false }
            request = .activate
        case Action.scrollForward:
            guard node.canScrollForward else { return false }
            request = .scrollForward
        case Action.scrollBackward:
            guard node.canScrollBackward else { return false }
            request = .scrollBackward
        case Action.setText:
            guard node.isEditable else { return false }
            let text: String? = arguments.flatMap { args in
                jni.withLocalFrame {
                    guard let key = jni.string("ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE"),
                          let value = jni.call(args, .bundle, "getCharSequence", "(Ljava/lang/String;)Ljava/lang/CharSequence;",
                                               [jvalue(object: key)], returning: .object)?.l
                    else { return "" }
                    return jni.text(value)
                }
            }
            request = .setText(text ?? "")
        case Action.dismiss:
            request = .escape
        case Action.focus:
            guard node.isEditable else { return false }
            request = .focus
        case Action.clearFocus:
            guard node.isInputFocused else { return false }
            request = .clearFocus
        case Self.customActionBase...:
            let index = Int(action - Self.customActionBase)
            guard index < node.customActions.count else { return false }
            request = .custom(index)
        default:
            return false
        }
        if verbose { log(.info, "Accessibility action: \(request) on \(node.label ?? String(id))") }
        DispatchQueue.main.async { [weak self] in self?.client?.accessibilityPerform(request, on: id) }
        return true
    }

    func stateChanged(enabled: Bool) {
        isEnabled = enabled
        if !enabled { _ = store.setFocus(nil) }
        DispatchQueue.main.async { [weak self] in self?.client?.accessibilityStateDidChange() }
    }

    static func systemProperty(_ name: String) -> String? {
        typealias Get = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32
        guard let symbol = dlopen("libc.so", RTLD_NOW).flatMap({ dlsym($0, "__system_property_get") }) else { return nil }
        var value = [CChar](repeating: 0, count: 92) // PROP_VALUE_MAX
        let length = value.withUnsafeMutableBufferPointer { unsafeBitCast(symbol, to: Get.self)(name, $0.baseAddress!) }
        return length > 0 ? String(cString: value) : nil
    }

    // MARK: Android's constants

    static func className(_ role: AccessibilityNode.Role) -> String {
        switch role {
        case .view: "android.view.View"
        case .staticText, .link: "android.widget.TextView"
        case .button: "android.widget.Button"
        case .image: "android.widget.ImageView"
        case .textField: "android.widget.EditText"
        case .adjustable: "android.widget.SeekBar"
        case .toggle: "android.widget.Switch"
        case .scrollView: "android.widget.ScrollView"
        case .horizontalScrollView: "android.widget.HorizontalScrollView"
        case .list: "android.widget.ListView"
        case .grid: "android.widget.GridView"
        }
    }

    /// `AccessibilityNodeInfo.ACTION_*`.
    enum Action {
        static let focus: Int32 = 0x1
        static let clearFocus: Int32 = 0x2
        static let click: Int32 = 0x10
        static let accessibilityFocus: Int32 = 0x40
        static let clearAccessibilityFocus: Int32 = 0x80
        static let scrollForward: Int32 = 0x1000
        static let scrollBackward: Int32 = 0x2000
        static let dismiss: Int32 = 0x10_0000
        static let setText: Int32 = 0x20_0000
    }

    /// `AccessibilityEvent.TYPE_*`.
    enum Event {
        static let viewClicked: Int32 = 0x1
        static let viewFocused: Int32 = 0x8
        static let windowStateChanged: Int32 = 0x20
        static let windowContentChanged: Int32 = 0x800
        /// `CONTENT_CHANGE_TYPE_STATE_DESCRIPTION`.
        static let contentChangeStateDescription: Int32 = 0x40
        static let viewScrolled: Int32 = 0x1000
        static let accessibilityFocused: Int32 = 0x8000
        static let accessibilityFocusCleared: Int32 = 0x1_0000
    }

    // MARK: Native methods

    private static func registerNatives(_ jni: JNI, _ cls: jclass) -> Bool {
        typealias Env = UnsafeMutablePointer<JNIEnv?>?
        let fill: @convention(c) (Env, jclass?, jobject?, jint, jint, jint, jint, jint) -> jboolean = { env, _, info, id, sx, sy, hx, hy in
            guard let env, let info, let bridge = JNIAccessibilityBridge.current else { return 0 }
            return bridge.fill(JNI(env: env), info, id, screen: (sx, sy), host: (hx, hy)) ? 1 : 0
        }
        let hitTest: @convention(c) (Env, jclass?, jfloat, jfloat) -> jint = { _, _, x, y in
            JNIAccessibilityBridge.current?.hitTest(x: x, y: y) ?? JNIAccessibilityBridge.none
        }
        let perform: @convention(c) (Env, jclass?, jint, jint, jobject?) -> jboolean = { env, _, id, action, arguments in
            guard let env, let bridge = JNIAccessibilityBridge.current else { return 0 }
            return bridge.perform(JNI(env: env), id, action, arguments) ? 1 : 0
        }
        let focused: @convention(c) (Env, jclass?) -> jint = { _, _ in
            JNIAccessibilityBridge.current?.store.focused ?? JNIAccessibilityBridge.none
        }
        let inputFocused: @convention(c) (Env, jclass?) -> jint = { _, _ in
            JNIAccessibilityBridge.current?.store.tree.inputFocused ?? JNIAccessibilityBridge.none
        }
        let stateChanged: @convention(c) (Env, jclass?, jboolean) -> Void = { _, _, enabled in
            JNIAccessibilityBridge.current?.stateChanged(enabled: enabled != 0)
        }
        let methods: [(String, String, UnsafeMutableRawPointer)] = [
            ("nativeFill", "(Landroid/view/accessibility/AccessibilityNodeInfo;IIIII)Z", unsafeBitCast(fill, to: UnsafeMutableRawPointer.self)),
            ("nativeHitTest", "(FF)I", unsafeBitCast(hitTest, to: UnsafeMutableRawPointer.self)),
            ("nativePerform", "(IILandroid/os/Bundle;)Z", unsafeBitCast(perform, to: UnsafeMutableRawPointer.self)),
            ("nativeFocused", "()I", unsafeBitCast(focused, to: UnsafeMutableRawPointer.self)),
            ("nativeInputFocused", "()I", unsafeBitCast(inputFocused, to: UnsafeMutableRawPointer.self)),
            ("nativeStateChanged", "(Z)V", unsafeBitCast(stateChanged, to: UnsafeMutableRawPointer.self)),
        ]
        // The names stay allocated: the VM may keep pointing at them.
        let table = methods.map { name, signature, fn in
            JNINativeMethod(name: UnsafePointer(strdup(name)), signature: UnsafePointer(strdup(signature)), fnPtr: fn)
        }
        let status = table.withUnsafeBufferPointer { jni.fns.RegisterNatives(jni.env, cls, $0.baseAddress, jint($0.count)) }
        if status != JNI_OK || jni.check("RegisterNatives(\(className))") {
            log(.error, "Couldn't register the accessibility bridge's native methods")
            return false
        }
        return true
    }
}

extension JavaClass {
    nonisolated(unsafe) static let classLoader = JavaClass("java/lang/ClassLoader")
    nonisolated(unsafe) static let nodeInfo = JavaClass("android/view/accessibility/AccessibilityNodeInfo")
    nonisolated(unsafe) static let accessibilityAction = JavaClass("android/view/accessibility/AccessibilityNodeInfo$AccessibilityAction")
    nonisolated(unsafe) static let rect = JavaClass("android/graphics/Rect")
    nonisolated(unsafe) static let bundle = JavaClass("android/os/Bundle")
    nonisolated(unsafe) static let collectionInfo = JavaClass("android/view/accessibility/AccessibilityNodeInfo$CollectionInfo")
    nonisolated(unsafe) static let collectionItemInfo = JavaClass("android/view/accessibility/AccessibilityNodeInfo$CollectionItemInfo")
}

extension jvalue {
    init(bool value: Bool) { self.init(); z = value ? 1 : 0 }
}
#endif
