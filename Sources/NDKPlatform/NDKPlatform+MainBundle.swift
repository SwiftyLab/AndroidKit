#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// Called by `ANativeActivity_onCreate` before the app's `main()`, once a process: lays out the app's bundle from
/// the APK's assets and makes it `Bundle.main` (see `MainBundle`). An APK without `AndroidKit/Bundle.index` (packaged
/// before there was one, or by hand) keeps Foundation's own main bundle.
@_cdecl("auk_prepare_main_bundle")
public func auk_prepare_main_bundle(_ activity: UnsafeMutablePointer<ANativeActivity>) {
    NDKPlatform.setUpFileEnvironment(activity)
    guard let assets = activity.pointee.assetManager, let files = activity.pointee.internalDataPath.map({ String(cString: $0) }),
          let indexBytes = readAsset(assets, MainBundle.indexAsset) else { return }
    guard let index = MainBundle.Index(String(decoding: indexBytes, as: UTF8.self)) else {
        bundleLog(ANDROID_LOG_ERROR, "\(MainBundle.indexAsset) isn't a bundle index: Bundle.main has no resources")
        return
    }
    let preferred = preferredLanguages(activity)
    do {
        let path = try MainBundle.install(index: index, in: files + "/AndroidKit/Bundle", preferred: preferred,
                                          read: { readAsset(assets, $0) },
                                          missing: { bundleLog(ANDROID_LOG_WARN, "\(MainBundle.indexAsset) lists \($0), which isn't in the APK: Bundle.main doesn't have it") })
        if MainBundle.makeMain(path) {
            bundleLog(ANDROID_LOG_INFO, "Bundle.main: \(index.files.count) files, localization \(Bundle.main.preferredLocalizations.first ?? "none") for \(preferred.joined(separator: ","))")
        } else {
            bundleLog(ANDROID_LOG_ERROR, "Bundle.main was made before the app's bundle was laid out (it's \(Bundle.main.bundlePath)): it has no resources")
        }
    } catch {
        bundleLog(ANDROID_LOG_ERROR, "Couldn't lay out the app's bundle (\(error)): Bundle.main has no resources")
    }
}

private func bundleLog(_ priority: android_LogPriority, _ message: String) {
    auk_log(Int32(priority.rawValue), "UIKit", message)
}

private func readAsset(_ manager: OpaquePointer, _ path: String) -> [UInt8]? {
    guard let asset = AAssetManager_open(manager, path, Int32(AASSET_MODE_STREAMING)) else { return nil }
    defer { AAsset_close(asset) }
    let length = Int(AAsset_getLength64(asset))
    var bytes = [UInt8](repeating: 0, count: length)
    var done = 0
    while done < length {
        let read = bytes.withUnsafeMutableBytes { AAsset_read(asset, $0.baseAddress! + done, length - done) }
        if read <= 0 { return nil }
        done += Int(read)
    }
    return bytes
}

/// The user's languages, most preferred first, as BCP 47 tags: Android's `LocaleList.getDefault()` through JNI (on
/// the main thread, which the VM knows), else the configuration's one locale.
private func preferredLanguages(_ activity: UnsafeMutablePointer<ANativeActivity>) -> [String] {
    if let env = activity.pointee.env, let fns = env.pointee?.pointee {
        defer { if fns.ExceptionCheck(env) != 0 { fns.ExceptionClear(env) } }
        if let cls = fns.FindClass(env, "android/os/LocaleList") {
            defer { fns.DeleteLocalRef(env, cls) }
            if let getDefault = fns.GetStaticMethodID(env, cls, "getDefault", "()Landroid/os/LocaleList;"),
               let toTags = fns.GetMethodID(env, cls, "toLanguageTags", "()Ljava/lang/String;"),
               let list = fns.CallStaticObjectMethodA(env, cls, getDefault, nil) {
                defer { fns.DeleteLocalRef(env, list) }
                if let tags = fns.CallObjectMethodA(env, list, toTags, nil) {
                    defer { fns.DeleteLocalRef(env, tags) }
                    if let chars = fns.GetStringUTFChars(env, tags, nil) {
                        let text = String(cString: chars)
                        fns.ReleaseStringUTFChars(env, tags, chars)
                        let languages = text.split(separator: ",").map(String.init)
                        if !languages.isEmpty { return languages }
                    }
                }
            }
        }
    }
    guard let assets = activity.pointee.assetManager, let config = AConfiguration_new() else { return [] }
    defer { AConfiguration_delete(config) }
    AConfiguration_fromAssetManager(config, assets)
    var language = [CChar](repeating: 0, count: 3), country = [CChar](repeating: 0, count: 3)
    AConfiguration_getLanguage(config, &language)
    AConfiguration_getCountry(config, &country)
    let code = String(cString: language), region = String(cString: country)
    guard !code.isEmpty else { return [] }
    return [region.isEmpty ? code : "\(code)-\(region)"]
}
#endif
