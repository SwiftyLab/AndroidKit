#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// Media files for AVFoundation's assets through AndroidKit's `AssetBridge` Java helper: `MediaExtractor` and
/// `MediaMetadataRetriever` describe a file, `getFrameAtTime` makes a frame and `MediaMuxer` copies samples. The
/// calls block the worker thread they're made on (JNI attaches it); without the class, `forActivity` returns nil
/// and assets only read MP4 and QuickTime files themselves.
public final class JNIMediaAssets: MediaAssetServices, @unchecked Sendable {
    private let context: ActivityContext
    private let cls: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIMediaAssets?>()

    /// The services for an activity, made once per activity; nil without the Java helper.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIMediaAssets? {
        cache.service(for: activity) { JNIMediaAssets(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current(), let cls = jni.loadAppClass("com.soumyamahunt.androidkit.AssetBridge", activity: object) else {
            log(.info, "No AssetBridge in the APK: assets read only MP4 and QuickTime files, without frames or export")
            return nil
        }
        context = ActivityContext(activity: object)
        self.cls = cls
    }

    private static func headers(_ headers: [String: String]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: headers)) ?? Data("{}".utf8), as: UTF8.self)
    }

    public func describe(url: String, headers: [String: String]) -> MediaDescription? {
        guard let jni = JNI.current() else { return nil }
        let json: String? = jni.withLocalFrame {
            guard let u = jni.string(url), let h = jni.string(Self.headers(headers)) else { return nil }
            return jni.string(jni.callStatic(cls, "describe", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;",
                                             [jvalue(object: context.activity), jvalue(object: u), jvalue(object: h)], returning: .object)?.l)
        }
        return Self.description(json)
    }

    static func description(_ json: String?) -> MediaDescription? {
        guard let json, let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return nil }
        func number(_ d: [String: Any], _ key: String) -> Double { (d[key] as? NSNumber)?.doubleValue ?? 0 }
        let tracks = (o["tracks"] as? [[String: Any]] ?? []).map { t in
            MediaDescription.Track(id: Int(number(t, "id")), mimeType: t["mime"] as? String ?? "", durationSeconds: number(t, "duration"),
                                   width: Int(number(t, "width")), height: Int(number(t, "height")), frameRate: number(t, "frameRate"),
                                   bitRate: Int(number(t, "bitRate")), language: t["language"] as? String,
                                   sampleRate: Int(number(t, "sampleRate")), channelCount: Int(number(t, "channels")))
        }
        let duration = number(o, "duration")
        return MediaDescription(durationSeconds: duration >= 0 ? duration : .nan, tracks: tracks, rotation: Int(number(o, "rotation")),
                                tags: o["tags"] as? [String: String] ?? [:],
                                artwork: (o["artwork"] as? String).flatMap { Data(base64Encoded: $0) })
    }

    public func frame(url: String, headers: [String: String], seconds: Double, option: MediaFrameOption, maxWidth: Int, maxHeight: Int,
                      to path: String) -> Double? {
        guard let jni = JNI.current() else { return nil }
        let micros: Int64? = jni.withLocalFrame {
            guard let u = jni.string(url), let h = jni.string(Self.headers(headers)), let p = jni.string(path) else { return nil }
            return jni.callStatic(cls, "frame", "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;DIIILjava/lang/String;)J",
                                  [jvalue(object: context.activity), jvalue(object: u), jvalue(object: h), jvalue(double: seconds),
                                   jvalue(int: option.rawValue), jvalue(int: Int32(clamping: maxWidth)), jvalue(int: Int32(clamping: maxHeight)),
                                   jvalue(object: p)], returning: .long)?.j
        }
        guard let micros, micros >= 0 else { return nil }
        return Double(micros) / 1_000_000
    }

    public func remux(source: String, headers: [String: String], destination: String, container: MediaContainer, start: Double, end: Double,
                      audio: Bool, video: Bool, token: Int64) -> String? {
        guard let jni = JNI.current() else { return "No Java environment" }
        let failure: String?? = jni.withLocalFrame { () -> String?? in
            guard let s = jni.string(source), let h = jni.string(Self.headers(headers)), let d = jni.string(destination) else {
                return .some("Couldn't pass the paths to Java")
            }
            guard let result = jni.callStatic(cls, "remux",
                                              "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;IDDZZJ)Ljava/lang/String;",
                                              [jvalue(object: context.activity), jvalue(object: s), jvalue(object: h), jvalue(object: d),
                                               jvalue(int: container.rawValue), jvalue(double: start), jvalue(double: end.isFinite ? end : -1),
                                               jvalue(bool: audio), jvalue(bool: video), jvalue(long: token)], returning: .object)
            else { return .some("AssetBridge.remux failed") }
            return .some(jni.string(result.l))
        }
        return failure ?? "Couldn't call AssetBridge.remux"
    }

    public func remuxProgress(token: Int64) -> Double {
        guard let jni = JNI.current(), let permille = jni.callStatic(cls, "remuxProgress", "(J)I", [jvalue(long: token)], returning: .int)?.i
        else { return 0 }
        return Double(permille) / 1000
    }

    public func cancelRemux(token: Int64) {
        guard let jni = JNI.current() else { return }
        jni.callStatic(cls, "cancelRemux", "(J)V", [jvalue(long: token)], returning: .void)
    }
}
#endif
