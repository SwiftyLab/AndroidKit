#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// AVSpeechSynthesizer's engine: `android.speech.tts.TextToSpeech`, through AndroidKit's SpeechBridge Java helper
/// (Android/java). Without the class in the APK (`hasCode="false"`), `forActivity` returns nil and speech does nothing.
///
/// Everything runs on the main thread; SpeechBridge calls back there.
public final class JNISpeech: SpeechSynthesisService {
    private let bridge: JavaClass
    nonisolated(unsafe) private static var shared: JNISpeech?
    nonisolated(unsafe) private static var handlers: [Int64: (SpeechEvent) -> Void] = [:]
    nonisolated(unsafe) private static var nextToken: Int64 = 1
    private var cachedVoices: [SpeechVoiceInfo]?
    public var onVoicesChanged: (() -> Void)?

    private enum Kind {
        static let started: Int32 = 0, range: Int32 = 1, done: Int32 = 2, stopped: Int32 = 3, error: Int32 = 4, ready: Int32 = 5
    }

    /// The engine, started once for the app (TextToSpeech binds to the application context); nil without SpeechBridge.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNISpeech? {
        if let shared { return shared }
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current(),
              let cls = jni.loadAppClass("com.soumyamahunt.androidkit.SpeechBridge", activity: object),
              jni.registerNatives(cls, [("nativeEvent", "(JIII)V", unsafeBitCast(event, to: UnsafeMutableRawPointer.self))])
        else {
            log(.info, "No SpeechBridge in the APK (hasCode=\"false\"?): no speech synthesis")
            return nil
        }
        jni.callStatic(cls, "start", "(Landroid/content/Context;)V", [jvalue(object: object)], returning: .void)
        let speech = JNISpeech(bridge: cls)
        shared = speech
        return speech
    }

    private init(bridge: JavaClass) { self.bridge = bridge }

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let event: @convention(c) (Env, jclass?, jlong, jint, jint, jint) -> Void = { _, _, token, kind, start, end in
        if token == 0 {
            if kind == Kind.ready, let shared {
                shared.cachedVoices = nil
                shared.onVoicesChanged?()
            }
            return
        }
        switch kind {
        case Kind.started: handlers[token]?(.started)
        case Kind.range: handlers[token]?(.range(start: Int(start), end: Int(end)))
        case Kind.done: handlers.removeValue(forKey: token)?(.finished)
        case Kind.stopped: handlers.removeValue(forKey: token)?(.stopped)
        default: handlers.removeValue(forKey: token)?(.failed(code: Int(start)))
        }
    }

    public var voices: [SpeechVoiceInfo] {
        if let cachedVoices { return cachedVoices }
        guard let jni = JNI.current(),
              let json = jni.withLocalFrame({ () -> String? in
                  jni.string(jni.callStatic(bridge, "voices", "()Ljava/lang/String;", returning: .object)?.l)
              }) else { return [] }
        let voices = Self.voices(json)
        if !voices.isEmpty { cachedVoices = voices }
        return voices
    }

    static func voices(_ json: String) -> [SpeechVoiceInfo] {
        guard let array = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] else { return [] }
        return array.compactMap { o -> SpeechVoiceInfo? in
            guard let name = o["name"] as? String, let language = o["language"] as? String else { return nil }
            return SpeechVoiceInfo(identifier: name, language: language, quality: o["quality"] as? Int ?? 300,
                                   requiresNetwork: o["network"] as? Bool ?? false)
        }.sorted { ($0.language, $0.identifier) < ($1.language, $1.identifier) }
    }

    public var defaultLanguage: String? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame {
            jni.string(jni.callStatic(bridge, "defaultLanguage", "()Ljava/lang/String;", returning: .object)?.l)
        }
    }

    private func register(_ onEvent: @escaping (SpeechEvent) -> Void) -> Int64 {
        let token = Self.nextToken
        Self.nextToken += 1
        Self.handlers[token] = onEvent
        return token
    }

    public func speak(text: String, voice: String?, language: String?, rate: Float, pitch: Float, volume: Float,
                      onEvent: @escaping (SpeechEvent) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = register(onEvent)
        let ok = jni.withLocalFrame { () -> Bool? in
            jni.callStatic(bridge, "speak", "(JLjava/lang/String;Ljava/lang/String;Ljava/lang/String;FFF)Z",
                           [jvalue(long: token), jvalue(object: jni.string(text)), jvalue(object: voice.flatMap { jni.string($0) }),
                            jvalue(object: language.flatMap { jni.string($0) }), jvalue(float: rate), jvalue(float: pitch),
                            jvalue(float: volume)], returning: .boolean)?.z == 1
        } ?? false
        if !ok { Self.handlers[token] = nil }
        return ok
    }

    public func synthesize(text: String, voice: String?, language: String?, rate: Float, pitch: Float, to path: String,
                           onEvent: @escaping (SpeechEvent) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = register(onEvent)
        let ok = jni.withLocalFrame { () -> Bool? in
            jni.callStatic(bridge, "synthesize", "(JLjava/lang/String;Ljava/lang/String;Ljava/lang/String;FFLjava/lang/String;)Z",
                           [jvalue(long: token), jvalue(object: jni.string(text)), jvalue(object: voice.flatMap { jni.string($0) }),
                            jvalue(object: language.flatMap { jni.string($0) }), jvalue(float: rate), jvalue(float: pitch),
                            jvalue(object: jni.string(path))], returning: .boolean)?.z == 1
        } ?? false
        if !ok { Self.handlers[token] = nil }
        return ok
    }

    public func stop() {
        guard let jni = JNI.current() else { return }
        jni.callStatic(bridge, "stop", "()V", returning: .void)
    }
}
#endif
