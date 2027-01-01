#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// AVAudioSession's routes: `AudioManager`'s devices, the speaker override and communication mode, through
/// AndroidKit's AudioRouteBridge Java helper (Android/java). Without the class in the APK (`hasCode="false"`),
/// `forActivity` returns nil and AVAudioSession reports the built-in speaker and microphone.
public final class JNIAudioRoutes: AudioRouteService {
    private let activity: jobject
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIAudioRoutes?>()
    nonisolated(unsafe) private static var loaded: JavaClass?
    /// The service the bridge's device changes go to: the last one made.
    nonisolated(unsafe) private static weak var current: JNIAudioRoutes?

    public var onDevicesChanged: ((Bool) -> Void)?

    /// The service for an activity, made once per activity; nil without AudioRouteBridge.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIAudioRoutes? {
        cache.service(for: activity) { JNIAudioRoutes(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.AudioRouteBridge", activity: object),
                  jni.registerNatives(cls, [("nativeDevicesChanged", "(Z)V", unsafeBitCast(Self.devicesChanged, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No AudioRouteBridge in the APK (hasCode=\"false\"?): no audio routes")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        self.activity = object
        bridge = loaded
        Self.current = self
        jni.callStatic(bridge, "observe", "(Landroid/content/Context;)V", [jvalue(object: object)], returning: .void)
    }

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let devicesChanged: @convention(c) (Env, jclass?, jboolean) -> Void = { _, _, added in
        JNIAudioRoutes.current?.onDevicesChanged?(added != 0)
    }

    public var currentRoute: AudioRoute {
        AudioRoute(inputs: devices("currentInputs", "(Landroid/content/Context;)Ljava/lang/String;", []),
                   outputs: devices("currentOutputs", "(Landroid/content/Context;)Ljava/lang/String;", []))
    }

    public var availableInputs: [AudioDevice] {
        devices("devices", "(Landroid/content/Context;Z)Ljava/lang/String;", [jvalue(bool: false)])
    }

    public func setSpeakerOverride(_ speaker: Bool) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, "setSpeaker", "(Landroid/content/Context;Z)Z", [jvalue(object: activity), jvalue(bool: speaker)],
                              returning: .boolean)?.z == 1
    }

    public var isInCommunicationMode: Bool {
        guard let jni = JNI.current() else { return true }
        return jni.callStatic(bridge, "isInCommunicationMode", "(Landroid/content/Context;)Z", [jvalue(object: activity)],
                              returning: .boolean)?.z == 1
    }

    public func setCommunicationMode(_ on: Bool) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, "setCommunicationMode", "(Landroid/content/Context;Z)Z", [jvalue(object: activity), jvalue(bool: on)],
                              returning: .boolean)?.z == 1
    }

    private func devices(_ method: String, _ signature: String, _ extra: [jvalue]) -> [AudioDevice] {
        guard let jni = JNI.current() else { return [] }
        let text = jni.withLocalFrame(capacity: 4) { () -> String? in
            guard let result = jni.callStatic(bridge, method, signature, [jvalue(object: activity)] + extra, returning: .object)?.l
            else { return nil }
            return jni.string(result)
        }
        return Self.devices(json: text ?? "[]")
    }

    /// The bridge's JSON devices, with iOS's kinds; ones iOS has no port for (telephony, FM radio) are left out.
    static func devices(json: String) -> [AudioDevice] {
        guard let list = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] else { return [] }
        return list.compactMap { entry in
            guard let id = (entry["id"] as? NSNumber)?.int32Value, let type = (entry["type"] as? NSNumber)?.int32Value else { return nil }
            let output = (entry["out"] as? Bool) ?? ((entry["out"] as? NSNumber)?.boolValue ?? false)
            guard let kind = kind(type: type, output: output) else { return nil }
            let name = (entry["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? Self.defaultName(kind)
            // No count means the device takes any; iOS always lists a port's channels, so the kind's usual count.
            let reported = (entry["channels"] as? NSNumber)?.intValue ?? 0
            let channels = reported > 0 ? reported : kind.defaultChannelCount(isOutput: output)
            let spatial = (entry["spatial"] as? Bool) ?? ((entry["spatial"] as? NSNumber)?.boolValue ?? false)
            return AudioDevice(id: id, kind: kind, name: name, isOutput: output, channelCount: channels,
                               isSpatialized: spatial)
        }
    }

    /// `AudioDeviceInfo.TYPE_*` as iOS's port kinds.
    static func kind(type: Int32, output: Bool) -> AudioDeviceKind? {
        switch type {
        case 1: return .builtInReceiver                              // BUILTIN_EARPIECE
        case 2: return .builtInSpeaker                               // BUILTIN_SPEAKER
        case 3: return output ? .headphones : .headsetMic            // WIRED_HEADSET
        case 4: return .headphones                                   // WIRED_HEADPHONES
        case 5, 6, 19, 31: return output ? .lineOut : .lineIn        // LINE_ANALOG, LINE_DIGITAL, AUX_LINE, DOCK_ANALOG
        case 7: return .bluetoothHFP                                 // BLUETOOTH_SCO
        case 8: return .bluetoothA2DP                                // BLUETOOTH_A2DP
        case 9, 10, 29: return .hdmi                                 // HDMI, HDMI_ARC, HDMI_EARC
        case 11, 12, 13, 22: return .usbAudio                        // USB_DEVICE, USB_ACCESSORY, DOCK, USB_HEADSET
        case 15: return .builtInMic                                  // BUILTIN_MIC
        case 21: return .carAudio                                    // BUS
        case 23, 26, 27, 30: return .bluetoothLE                     // HEARING_AID, BLE_HEADSET, BLE_SPEAKER, BLE_BROADCAST
        default: return nil
        }
    }

    private static func defaultName(_ kind: AudioDeviceKind) -> String {
        switch kind {
        case .builtInSpeaker: return "Speaker"
        case .builtInReceiver: return "Receiver"
        case .builtInMic: return "Microphone"
        default: return kind.rawValue
        }
    }
}
#endif
