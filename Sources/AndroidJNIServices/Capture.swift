#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The cameras, the torch and camera sessions, through AndroidKit's `CaptureBridge` Java helper (Camera2). Without
/// the class, `forActivity` returns nil and AVFoundation finds no cameras.
public final class JNICapture: CaptureServices, @unchecked Sendable {
    private let lock = NSLock()
    private let context: ActivityContext
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNICapture?>()
    nonisolated(unsafe) private static var loaded: JavaClass?

    /// The services for an activity, made once per activity; nil without the Java helper.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNICapture? {
        cache.service(for: activity) { JNICapture(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let object = activity.pointee.clazz, let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.CaptureBridge", activity: object),
                  jni.registerNatives(cls, [("nativeEvent", "(JIIILjava/lang/String;)V",
                                             unsafeBitCast(JNICameraSession.event, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No CaptureBridge in the APK: no cameras")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        bridge = loaded
    }

    public func cameras() -> [CameraInfo] {
        guard let jni = JNI.current() else { return [] }
        let json: String? = lock.withLock { jni.withLocalFrame {
            jni.string(jni.callStatic(bridge, "cameras", "(Landroid/app/Activity;)Ljava/lang/String;",
                                      [jvalue(object: context.activity)], returning: .object)?.l)
        } }
        return Self.cameras(json)
    }

    static func cameras(_ json: String?) -> [CameraInfo] {
        guard let json, let array = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] else { return [] }
        func doubles(_ value: Any?) -> [Double] { ((value as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.doubleValue } }
        func sizes(_ value: Any?) -> [CameraSize] {
            let n = doubles(value).map { Int($0) }
            return stride(from: 0, to: n.count - 1, by: 2).map { CameraSize(width: n[$0], height: n[$0 + 1]) }
        }
        return array.compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            func number(_ key: String) -> Double? { (o[key] as? NSNumber)?.doubleValue }
            let fps = doubles(o["fps"])
            let ranges = stride(from: 0, to: fps.count - 1, by: 2).compactMap { i -> ClosedRange<Double>? in
                fps[i] <= fps[i + 1] ? fps[i]...fps[i + 1] : nil
            }
            return CameraInfo(identifier: id, facing: CameraFacing(rawValue: Int(number("facing") ?? 2)) ?? .external,
                              sensorOrientation: Int(number("orientation") ?? 0), hasFlash: (o["flash"] as? Bool) ?? false,
                              focalLengths: doubles(o["focal"]), apertures: doubles(o["apertures"]),
                              sensorWidth: number("sensorWidth") ?? 0, sensorHeight: number("sensorHeight") ?? 0,
                              maxZoom: number("maxZoom") ?? 1, minimumFocusDistance: number("minFocus") ?? 0,
                              hasAutoFocus: (o["autoFocus"] as? Bool) ?? false,
                              minExposureBias: number("minBias") ?? 0, maxExposureBias: number("maxBias") ?? 0,
                              minISO: Int(number("minISO") ?? 0), maxISO: Int(number("maxISO") ?? 0),
                              minExposureDuration: number("minExposure") ?? 0, maxExposureDuration: number("maxExposure") ?? 0,
                              photoSizes: sizes(o["photo"]), videoSizes: sizes(o["video"]), frameRateRanges: ranges,
                              torchStrengthLevels: Int(number("torchLevels") ?? 0), hasStabilization: (o["stabilization"] as? Bool) ?? false,
                              physicalCameras: ((o["physical"] as? [Any]) ?? []).compactMap { $0 as? String },
                              hasManualSensor: (o["manualSensor"] as? Bool) ?? false,
                              hasManualPostProcessing: (o["manualPostProcessing"] as? Bool) ?? false,
                              poseTranslation: doubles(o["poseTranslation"]), poseRotation: doubles(o["poseRotation"]))
        }
    }

    public var hasMicrophone: Bool {
        guard let jni = JNI.current() else { return false }
        return lock.withLock {
            jni.callStatic(bridge, "hasMicrophone", "(Landroid/app/Activity;)Z", [jvalue(object: context.activity)], returning: .boolean)?.z == 1
        }
    }

    public func setTorch(camera: String, on: Bool, level: Float) -> Bool {
        guard let jni = JNI.current() else { return false }
        return lock.withLock { jni.withLocalFrame { () -> Bool? in
            guard let id = jni.string(camera) else { return false }
            return jni.callStatic(bridge, "setTorchMode", "(Landroid/app/Activity;Ljava/lang/String;ZF)Z",
                                  [jvalue(object: context.activity), jvalue(object: id), jvalue(bool: on), jvalue(float: level)],
                                  returning: .boolean)?.z == 1
        } ?? false }
    }

    public func storageVolumes() -> [StorageVolumeInfo] {
        guard let jni = JNI.current() else { return [] }
        let json: String? = lock.withLock { jni.withLocalFrame {
            jni.string(jni.callStatic(bridge, "storageVolumes", "(Landroid/app/Activity;)Ljava/lang/String;",
                                      [jvalue(object: context.activity)], returning: .object)?.l)
        } }
        return Self.storageVolumes(json)
    }

    static func storageVolumes(_ json: String?) -> [StorageVolumeInfo] {
        guard let json, let array = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] else { return [] }
        return array.compactMap { o in
            guard let path = o["path"] as? String else { return nil }
            return StorageVolumeInfo(identifier: (o["uuid"] as? String) ?? "", name: (o["name"] as? String) ?? "",
                                     path: path, freeBytes: (o["free"] as? NSNumber)?.int64Value ?? 0,
                                     totalBytes: (o["total"] as? NSNumber)?.int64Value ?? 0,
                                     isMounted: (o["state"] as? String) == "mounted")
        }
    }

    public func makeCameraSession() -> (any CameraSessionHandle)? {
        JNICameraSession(context: context, cls: bridge)
    }
}

/// One `CaptureBridge` instance.
final class JNICameraSession: CameraSessionHandle {
    private let cls: JavaClass
    private let object: jobject
    private let id: Int64
    nonisolated(unsafe) private static var nextID: Int64 = 1
    nonisolated(unsafe) private static var live: [Int64: JNICameraSession] = [:]

    var onEvent: ((CameraSessionEvent) -> Void)?

    init?(context: ActivityContext, cls: JavaClass) {
        guard let jni = JNI.current() else { return nil }
        let id = Self.nextID
        Self.nextID += 1
        let made: jobject? = jni.withLocalFrame {
            guard let o = jni.callStatic(cls, "create", "(Landroid/app/Activity;J)Lcom/soumyamahunt/androidkit/CaptureBridge;",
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

    /// Calls a method whose first argument is a string.
    private func void(_ name: String, _ signature: String, string: String, _ rest: [jvalue]) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            guard let s = jni.string(string) else { return false }
            jni.call(object, cls, name, signature, [jvalue(object: s)] + rest, returning: .void)
            return true
        }
    }

    func setFrame(x: Int, y: Int, width: Int, height: Int) {
        void("setFrame", "(IIII)V", [jvalue(int: Int32(clamping: x)), jvalue(int: Int32(clamping: y)),
                                     jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func setVisible(_ visible: Bool) { void("setVisible", "(Z)V", [jvalue(bool: visible)]) }
    func setScaling(_ scaling: VideoScaling) { void("setScaling", "(I)V", [jvalue(int: scaling.rawValue)]) }

    func start(camera: String, width: Int, height: Int) {
        void("start", "(Ljava/lang/String;II)V", string: camera,
             [jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func stop() { void("stop") }
    func setTorch(_ on: Bool, level: Float) { void("setTorch", "(ZF)V", [jvalue(bool: on), jvalue(float: level)]) }
    func setZoom(_ factor: Double) { void("setZoom", "(F)V", [jvalue(float: Float(factor))]) }

    func setFocus(_ mode: CameraControlMode, x: Double, y: Double) {
        void("setFocus", "(IFF)V", [jvalue(int: mode.rawValue), jvalue(float: Float(x)), jvalue(float: Float(y))])
    }

    func setExposure(_ mode: CameraControlMode, x: Double, y: Double, bias: Float) {
        void("setExposure", "(IFFF)V", [jvalue(int: mode.rawValue), jvalue(float: Float(x)), jvalue(float: Float(y)), jvalue(float: bias)])
    }

    func capturePhoto(to path: String, flash: Int, token: Int) {
        void("capturePhoto", "(Ljava/lang/String;II)V", string: path,
             [jvalue(int: Int32(clamping: flash)), jvalue(int: Int32(truncatingIfNeeded: token))])
    }

    func startRecording(to path: String, audio: Bool, maxSeconds: Double, maxBytes: Int64) {
        void("startRecording", "(Ljava/lang/String;ZDJ)V", string: path,
             [jvalue(bool: audio), jvalue(double: maxSeconds), jvalue(long: maxBytes)])
    }

    func setManualExposure(duration: Double, iso: Int) {
        void("setManualExposure", "(JI)V", [jvalue(long: Int64((duration * 1e9).rounded())), jvalue(int: Int32(clamping: iso))])
    }

    func setRecordingLocation(latitude: Double, longitude: Double, set: Bool) {
        void("setRecordingLocation", "(FFZ)V", [jvalue(float: Float(latitude)), jvalue(float: Float(longitude)), jvalue(bool: set)])
    }

    func setLensFocusDistance(_ dioptres: Double?) { void("setLensFocusDistance", "(F)V", [jvalue(float: Float(dioptres ?? -1))]) }

    func setWhiteBalance(_ whiteBalance: CameraWhiteBalance) {
        let args: (Int32, Float, Float, Float)
        switch whiteBalance {
        case .locked: args = (0, 1, 1, 1)
        case let .gains(r, g, b): args = (1, r, g, b)
        case .auto: args = (2, 1, 1, 1)
        case .once: args = (3, 1, 1, 1)
        }
        void("setWhiteBalance", "(IFFF)V", [jvalue(int: args.0), jvalue(float: args.1), jvalue(float: args.2), jvalue(float: args.3)])
    }

    func setFrameRateRange(min: Double, max: Double) {
        void("setFrameRateRange", "(II)V", [jvalue(int: Int32(min.rounded())), jvalue(int: Int32(max.rounded()))])
    }

    func setLensAperture(_ fNumber: Double?) { void("setLensAperture", "(F)V", [jvalue(float: Float(fNumber ?? 0))]) }

    func setPhotoSize(width: Int, height: Int) {
        void("setPhotoSize", "(II)V", [jvalue(int: Int32(clamping: width)), jvalue(int: Int32(clamping: height))])
    }

    func stopRecording() { void("stopRecording") }
    func pauseRecording() { void("pauseRecording") }
    func resumeRecording() { void("resumeRecording") }

    func destroy() {
        void("destroy")
        Self.live[id] = nil
    }

    static let event: @convention(c) (JNIDocuments.Env, jclass?, jlong, jint, jint, jint, jstring?) -> Void = { env, _, id, kind, a, b, text in
        guard let session = JNICameraSession.live[id] else { return }
        let message = text.flatMap { JNI.current()?.string($0) }
        let event = sessionEvent(kind: kind, a: a, b: b, message: message)
        session.onEvent?(event)
    }

    static func sessionEvent(kind: Int32, a: Int32, b: Int32, message: String?) -> CameraSessionEvent {
        switch kind {
        case 0: .started(previewWidth: Int(a), previewHeight: Int(b))
        case 1: .failed(code: Int(a), message: message ?? "")
        case 2: .disconnected
        case 3: .shutter(token: Int(a))
        case 4: .photoFinished(token: Int(a), error: b == 1 ? nil : (message ?? "Couldn't take the photo"))
        case 5: .recordingStarted
        case 7: .frameState(frameState(flags: Int(a), iso: Int(b), message ?? ""))
        case 8: .controlsSettled(focus: a & 1 != 0, exposure: a & 2 != 0, whiteBalance: a & 4 != 0)
        default: .recordingFinished(error: a == 1 ? nil : (message ?? "The recording failed"))
        }
    }

    /// The frame state from its flags, sensitivity and text (exposure in nanoseconds, focus distance, aperture, the
    /// three gains, the timestamp in seconds, and the grey world red and blue gains, 0 when not known).
    static func frameState(flags: Int, iso: Int, _ text: String) -> CameraFrameState {
        let n = text.split(separator: " ").map { Double($0) ?? 0 }
        func at(_ i: Int, _ fallback: Double = 0) -> Double { i < n.count ? n[i] : fallback }
        return CameraFrameState(exposureDuration: at(0) / 1e9, iso: iso, focusDistance: at(1), aperture: at(2),
                                redGain: Float(at(3, 1)), greenGain: Float(at(4, 1)), blueGain: Float(at(5, 1)),
                                isFocusing: flags & 1 != 0, isExposing: flags & 2 != 0, isBalancingWhite: flags & 4 != 0,
                                timestamp: at(6), grayWorldRedGain: Float(at(7)), grayWorldBlueGain: Float(at(8)))
    }
}
#endif
