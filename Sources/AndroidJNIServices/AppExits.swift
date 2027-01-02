#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The app's ended processes, from `ActivityManager.getHistoricalProcessExitReasons` (Android 11 and later). It
/// needs no permission and lists only the app's own processes. Before Android 11 there are none.
public final class JNIAppExits: AppExitService {
    private let context: ActivityContext
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIAppExits?>()

    /// The service for an activity, made once per activity. Main thread only.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIAppExits? {
        cache.service(for: activity) { JNIAppExits(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        context = ActivityContext(activity: object)
    }

    public func exitRecords() -> [AppExitRecord] {
        guard context.sdkLevel >= 30, let jni = JNI.current() else { return [] }
        return jni.withLocalFrame(capacity: 16) { () -> [AppExitRecord]? in
            guard let manager = context.systemService(jni, "activity"),
                  let list = jni.call(manager, .exitActivityManager, "getHistoricalProcessExitReasons",
                                      "(Ljava/lang/String;II)Ljava/util/List;",
                                      [jvalue(object: nil), jvalue(int: 0), jvalue(int: 0)], returning: .object)?.l,
                  let count = jni.call(list, .javaList, "size", "()I", returning: .int)?.i
            else { return nil }
            var records: [AppExitRecord] = []
            for index in 0..<count {
                let record = jni.withLocalFrame(capacity: 8) { () -> AppExitRecord? in
                    guard let info = jni.call(list, .javaList, "get", "(I)Ljava/lang/Object;", [jvalue(int: index)],
                                              returning: .object)?.l else { return nil }
                    return Self.record(jni, info)
                }
                if let record { records.append(record) }
            }
            return records
        } ?? []
    }

    private static func record(_ jni: JNI, _ info: jobject) -> AppExitRecord? {
        func int(_ name: String) -> Int32 { jni.call(info, .applicationExitInfo, name, "()I", returning: .int)?.i ?? 0 }
        func long(_ name: String) -> Int64 { jni.call(info, .applicationExitInfo, name, "()J", returning: .long)?.j ?? 0 }
        func string(_ name: String) -> String? {
            let value = jni.call(info, .applicationExitInfo, name, "()Ljava/lang/String;", returning: .object)?.l
            defer { jni.deleteLocalRef(value) }
            return jni.string(value)
        }
        let milliseconds = long("getTimestamp")
        return AppExitRecord(timestamp: Date(timeIntervalSince1970: Double(milliseconds) / 1000),
                             reason: AppExitRecord.Reason(rawValue: int("getReason")) ?? .unknown,
                             status: int("getStatus"), importance: int("getImportance"),
                             description: string("getDescription"), pid: int("getPid"), rssKilobytes: long("getRss"),
                             processName: string("getProcessName"))
    }
}

extension JavaClass {
    nonisolated(unsafe) static let exitActivityManager = JavaClass("android/app/ActivityManager")
    nonisolated(unsafe) static let applicationExitInfo = JavaClass("android/app/ApplicationExitInfo")
    nonisolated(unsafe) static let javaList = JavaClass("java/util/List")
}
#endif
