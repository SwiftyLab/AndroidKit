// Haptic feedback: the platform side of UIFeedbackGenerator. A separate protocol rather than a member of
// `PlatformServices`, so platforms without haptics needn't mention it.

/// A haptic effect, in UIKit's terms.
public enum HapticFeedback: Equatable, Sendable {
    /// `UIImpactFeedbackGenerator`: a physical collision. `style` is `FeedbackStyle`'s raw value
    /// (light 0, medium 1, heavy 2, soft 3, rigid 4); `intensity` is 0...1.
    case impact(style: Int, intensity: Float)
    /// `UISelectionFeedbackGenerator`: a selection changed (a picker's tick).
    case selection
    /// `UINotificationFeedbackGenerator`: a task's outcome; `type` is `FeedbackType`'s raw value
    /// (success 0, warning 1, error 2).
    case notification(type: Int)
}

public protocol HapticsService: AnyObject {
    /// Plays an effect. Returns whether the device played it (it may have no vibrator, or the user may have
    /// turned touch feedback off).
    @discardableResult func perform(_ feedback: HapticFeedback) -> Bool
}

/// A platform (or its services) that can play haptics.
public protocol HapticsProviding: AnyObject {
    var haptics: (any HapticsService)? { get }
}

/// Records effects instead of playing them, for tests.
public final class RecordingHaptics: HapticsService {
    public private(set) var performed: [HapticFeedback] = []
    public init() {}
    @discardableResult public func perform(_ feedback: HapticFeedback) -> Bool {
        performed.append(feedback)
        return true
    }
}

extension HeadlessPlatform: HapticsProviding {}
