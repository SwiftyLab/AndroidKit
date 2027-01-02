#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// AVKit's Picture in Picture: the activity's (`enterPictureInPictureMode`), through AndroidKit's
/// PictureInPictureBridge Java helper (Android/java), which also reports entering and leaving it. Without the class in
/// the APK (`hasCode="false"`), `forActivity` returns nil and AVKit reports Picture in Picture as unsupported.
public final class JNIPictureInPicture: PictureInPictureService {
    private let activity: jobject
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIPictureInPicture?>()
    nonisolated(unsafe) private static var loaded: JavaClass?
    nonisolated(unsafe) private static weak var current: JNIPictureInPicture?

    public var onEvent: ((PictureInPictureEvent) -> Void)?

    /// The service for an activity, made once per activity; nil without PictureInPictureBridge.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIPictureInPicture? {
        cache.service(for: activity) { JNIPictureInPicture(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.PictureInPictureBridge", activity: object),
                  jni.registerNatives(cls, [("nativeEvent", "(I)V", unsafeBitCast(Self.event, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No PictureInPictureBridge in the APK (hasCode=\"false\"?): no Picture in Picture")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        self.activity = object
        bridge = loaded
        Self.current = self
        jni.callStatic(bridge, "observe", "(Landroid/app/Activity;)V", [jvalue(object: object)], returning: .void)
    }

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let event: @convention(c) (Env, jclass?, jint) -> Void = { _, _, kind in
        let event: PictureInPictureEvent
        switch kind {
        case 0: event = .entered
        case 1: event = .expanded
        default: event = .closed
        }
        JNIPictureInPicture.current?.onEvent?(event)
    }

    private func flag(_ method: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, method, "(Landroid/app/Activity;)Z", [jvalue(object: activity)], returning: .boolean)?.z == 1
    }

    public var isSupported: Bool { flag("isSupported") }
    public var isAllowed: Bool { flag("isAllowed") }
    public var isActive: Bool { flag("isActive") }

    public func enter(width: Int, height: Int) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, "enter", "(Landroid/app/Activity;II)Z",
                              [jvalue(object: activity), jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))],
                              returning: .boolean)?.z == 1
    }

    public func setAutoEnter(_ enabled: Bool, width: Int, height: Int) {
        guard let jni = JNI.current() else { return }
        jni.callStatic(bridge, "setAutoEnter", "(Landroid/app/Activity;ZII)V",
                       [jvalue(object: activity), jvalue(bool: enabled), jvalue(int: Int32(clamping: width)),
                        jvalue(int: Int32(clamping: height))], returning: .void)
    }

    public func expand() {
        guard let jni = JNI.current() else { return }
        jni.callStatic(bridge, "expand", "(Landroid/app/Activity;)V", [jvalue(object: activity)], returning: .void)
    }
}
#endif
