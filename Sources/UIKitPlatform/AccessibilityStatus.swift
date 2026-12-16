import Foundation

// Accessibility settings beyond `AccessibilitySettings` (Services.swift): which assistive services run,
// the display's color filters, audio and captions, and screen pinning, which stands in for Guided Access.
// An `AccessibilityService` adopts `AccessibilityStatusService` when it can read them; UIKit otherwise
// reports iOS's defaults.

/// What `UIAccessibility`'s status properties read.
public struct AccessibilityStatus: Equatable, Sendable {
    /// Switch Access is on.
    public var isSwitchControlRunning: Bool
    /// The Accessibility Menu (Android's floating shortcut menu, like AssistiveTouch) is on.
    public var isAssistiveTouchRunning: Bool
    /// Select to Speak is on: it reads the screen or a selection aloud.
    public var isSpeakScreenEnabled: Bool
    /// Color correction set to grayscale.
    public var isGrayscaleEnabled: Bool
    /// Color correction set to a color-blindness mode: the app should not rely on color alone.
    public var isDifferentiateWithoutColorEnabled: Bool
    /// Color inversion.
    public var isInvertColorsEnabled: Bool
    /// High contrast text.
    public var isHighContrastTextEnabled: Bool
    /// Captions are on (`CaptioningManager.isEnabled`).
    public var isClosedCaptioningEnabled: Bool
    /// Mono audio.
    public var isMonoAudioEnabled: Bool
    /// The app's task is pinned (lock task mode), which is what Guided Access is on iOS.
    public var isScreenPinned: Bool

    public init(isSwitchControlRunning: Bool = false, isAssistiveTouchRunning: Bool = false, isSpeakScreenEnabled: Bool = false,
                isGrayscaleEnabled: Bool = false, isDifferentiateWithoutColorEnabled: Bool = false, isInvertColorsEnabled: Bool = false,
                isHighContrastTextEnabled: Bool = false, isClosedCaptioningEnabled: Bool = false, isMonoAudioEnabled: Bool = false,
                isScreenPinned: Bool = false) {
        self.isSwitchControlRunning = isSwitchControlRunning
        self.isAssistiveTouchRunning = isAssistiveTouchRunning
        self.isSpeakScreenEnabled = isSpeakScreenEnabled
        self.isGrayscaleEnabled = isGrayscaleEnabled
        self.isDifferentiateWithoutColorEnabled = isDifferentiateWithoutColorEnabled
        self.isInvertColorsEnabled = isInvertColorsEnabled
        self.isHighContrastTextEnabled = isHighContrastTextEnabled
        self.isClosedCaptioningEnabled = isClosedCaptioningEnabled
        self.isMonoAudioEnabled = isMonoAudioEnabled
        self.isScreenPinned = isScreenPinned
    }
}

public protocol AccessibilityStatusService: AnyObject {
    /// The status now.
    func currentStatus() -> AccessibilityStatus
    /// Pins (or unpins) the app's task, when the device lets the app do so without asking the user (a
    /// device owner allowed it). Returns whether it did.
    func setScreenPinned(_ pinned: Bool) -> Bool
}
