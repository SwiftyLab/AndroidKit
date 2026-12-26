#if os(Android) && canImport(AndroidJNIServices)
import Android
import CAndroidNDK
import UIKitPlatform
import AndroidJNIServices

/// AVSpeechSynthesizer's engine, Android's TextToSpeech through JNI and AndroidKit's SpeechBridge, while the platform
/// has its Java services (`servicesFactory` not nil).
extension NDKPlatform: SpeechSynthesisProviding {
    public var speechSynthesis: (any SpeechSynthesisService)? {
        guard services != nil, let activity else { return nil }
        return JNISpeech.forActivity(activity)
    }
}
#endif
