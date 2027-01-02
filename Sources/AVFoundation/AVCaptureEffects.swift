import Foundation

// The system camera effects and capture modes that only Apple's camera stack has. Android's camera has no
// equivalent, so every check here truthfully reports that the feature isn't there; the calls that would turn one
// on are unavailable on Android.

extension AVCaptureDevice.Format {
    /// Whether the format can replace the background behind a person: never on Android.
    public var isBackgroundReplacementSupported: Bool { false }
    /// Whether the format can keep people framed as they move: never on Android.
    public var isCenterStageSupported: Bool { false }
    /// Whether the format can record cinematic (refocusable) video: never on Android.
    public var isCinematicVideoCaptureSupported: Bool { false }
    /// Whether the format can record cinematic video metadata: never on Android.
    public var isCinematicVideoMetadataCaptureSupported: Bool { false }
    /// Whether the format can light a face from the screen edges: never on Android.
    public var isEdgeLightSupported: Bool { false }
    /// Whether the format can blur the background behind a person: never on Android.
    public var isPortraitEffectSupported: Bool { false }
    /// Whether photos in this format can carry a person matte: never on Android.
    public var isPortraitEffectsMatteStillImageDeliverySupported: Bool { false }
    /// Whether the format can recommend a framing for the scene: never on Android.
    public var isSmartFramingSupported: Bool { false }
    /// Whether the format can record stereo spatial video: never on Android.
    public var isSpatialVideoCaptureSupported: Bool { false }
    /// Whether the format can relight a face: never on Android.
    public var isStudioLightSupported: Bool { false }
    /// Whether the format can play gesture reactions over the video: never on Android.
    public var reactionEffectsSupported: Bool { false }
}

extension AVCaptureDevice {
    /// Whether the background replacement effect is running: never on Android.
    public var isBackgroundReplacementActive: Bool { false }
    /// Whether the framing effect is running: never on Android.
    public var isCenterStageActive: Bool { false }
    /// Whether the screen edge light is on: never on Android.
    public class var isEdgeLightActive: Bool { false }
    /// Whether the background blur effect is running: never on Android.
    public var isPortraitEffectActive: Bool { false }
    /// Whether the face relighting effect is running: never on Android.
    public var isStudioLightActive: Bool { false }
    /// Whether the device can play reaction effects now: never on Android.
    public var canPerformReactionEffects: Bool { false }
}

extension AVCaptureDeviceInput {
    /// Whether the input can feed cinematic video: never on Android.
    public var isCinematicVideoCaptureSupported: Bool { false }
}

extension AVCaptureMovieFileOutput {
    /// Whether the output can record cinematic video metadata: never on Android.
    public var isCinematicVideoMetadataCaptureSupported: Bool { false }
    /// Whether the output can record stereo spatial video: never on Android.
    public var isSpatialVideoCaptureSupported: Bool { false }
}

extension AVCaptureSession {
    /// Whether the session can show controls on the hardware camera button: never on Android, which has none.
    public var supportsControls: Bool { false }
}
