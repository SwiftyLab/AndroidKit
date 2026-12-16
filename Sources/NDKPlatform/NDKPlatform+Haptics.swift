#if os(Android)
import UIKitPlatform

/// Haptics come from the services (JNI's `View.performHapticFeedback` and `Vibrator`); without them there
/// are none, as the NDK has no vibration API.
extension NDKPlatform: HapticsProviding {
    public var haptics: (any HapticsService)? { (services as? any HapticsProviding)?.haptics }
}
#endif
