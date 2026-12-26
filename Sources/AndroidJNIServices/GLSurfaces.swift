#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The surfaces GLKit's views draw OpenGL ES into, through AndroidKit's `GLSurfaceBridge` Java helper (a
/// `TextureView` in a panel window). Without the class, `forActivity` returns nil and GLKViews show nothing.
public final class JNIGLSurfaces: GLSurfaceServices {
    private let context: ActivityContext
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIGLSurfaces?>()
    nonisolated(unsafe) private static var loaded: JavaClass?

    /// The services for an activity, made once per activity; nil without the Java helper.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIGLSurfaces? {
        cache.service(for: activity) { JNIGLSurfaces(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let object = activity.pointee.clazz, let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.GLSurfaceBridge", activity: object),
                  jni.registerNatives(cls, [
                      ("nativeSurface", "(JLandroid/view/Surface;)V", unsafeBitCast(JNIGLSurface.surface, to: UnsafeMutableRawPointer.self)),
                      ("nativeSize", "(JII)V", unsafeBitCast(JNIGLSurface.size, to: UnsafeMutableRawPointer.self)),
                  ])
            else {
                log(.info, "No GLSurfaceBridge in the APK: GLKit's views show nothing")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        bridge = loaded
    }

    public func makeSurface() -> (any GLSurfaceHandle)? {
        JNIGLSurface(context: context, cls: bridge)
    }
}

/// One `GLSurfaceBridge`, and the `ANativeWindow` of its surface while it has one.
final class JNIGLSurface: GLSurfaceHandle {
    private let cls: JavaClass
    private let object: jobject
    private let id: Int64
    private var window: OpaquePointer?
    nonisolated(unsafe) private static var nextID: Int64 = 1
    nonisolated(unsafe) private static var live: [Int64: JNIGLSurface] = [:]

    var onSurface: ((UnsafeMutableRawPointer?) -> Void)?
    var onResize: ((Int, Int) -> Void)?

    init?(context: ActivityContext, cls: JavaClass) {
        guard let jni = JNI.current() else { return nil }
        let id = Self.nextID
        Self.nextID += 1
        let made: jobject? = jni.withLocalFrame {
            guard let o = jni.callStatic(cls, "create", "(Landroid/app/Activity;J)Lcom/soumyamahunt/androidkit/GLSurfaceBridge;",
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

    func setFrame(x: Int, y: Int, width: Int, height: Int) {
        void("setFrame", "(IIII)V", [jvalue(int: Int32(clamping: x)), jvalue(int: Int32(clamping: y)),
                                     jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func setVisible(_ visible: Bool) { void("setVisible", "(Z)V", [jvalue(bool: visible)]) }

    private func releaseWindow() {
        guard let window else { return }
        onSurface?(nil)
        ANativeWindow_release(window)
        self.window = nil
    }

    func destroy() {
        releaseWindow()
        void("destroy")
        Self.live[id] = nil
    }

    static let surface: @convention(c) (JNIDocuments.Env, jclass?, jlong, jobject?) -> Void = { env, _, id, surface in
        guard let handle = JNIGLSurface.live[id] else { return }
        handle.releaseWindow()
        guard let env, let surface, let window = ANativeWindow_fromSurface(env, surface) else { return }
        handle.window = window
        handle.onSurface?(UnsafeMutableRawPointer(window))
    }

    static let size: @convention(c) (JNIDocuments.Env, jclass?, jlong, jint, jint) -> Void = { _, _, id, width, height in
        JNIGLSurface.live[id]?.onResize?(Int(width), Int(height))
    }
}
#endif
