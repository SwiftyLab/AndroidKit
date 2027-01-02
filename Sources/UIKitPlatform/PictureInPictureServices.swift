// Picture in Picture: what AVKit's controller runs on. On Android it's the whole activity's, through AndroidKit's
// PictureInPictureBridge Java helper (AndroidJNIServices' `JNIPictureInPicture`); `PictureInPictureOverride.service`
// takes precedence, for fakes in tests.

/// A change to Picture in Picture.
public enum PictureInPictureEvent: Equatable, Sendable {
    /// The app is now in the small window.
    case entered
    /// The user brought the app back full screen.
    case expanded
    /// The user dismissed the small window.
    case closed
}

/// The system's Picture in Picture for the app's window. Called, and calling back, on the main thread.
public protocol PictureInPictureService: AnyObject {
    /// Whether the device has it and the app declares that it supports it.
    var isSupported: Bool { get }
    /// Whether the user allows it for the app.
    var isAllowed: Bool { get }
    var isActive: Bool { get }
    /// Asks to enter, with the content's size for the window's shape (0 when unknown). Whether the system agreed;
    /// `onEvent` then gets `.entered`.
    func enter(width: Int, height: Int) -> Bool
    /// Whether to enter on its own as the user leaves the app.
    func setAutoEnter(_ enabled: Bool, width: Int, height: Int)
    /// Brings the app back full screen; `onEvent` then gets `.expanded`.
    func expand()
    var onEvent: ((PictureInPictureEvent) -> Void)? { get set }
}

/// A platform with Picture in Picture.
public protocol PictureInPictureProviding: AnyObject {
    var pictureInPicture: (any PictureInPictureService)? { get }
}

/// A Picture in Picture service that takes precedence over the platform's, e.g. a fake in tests.
public enum PictureInPictureOverride {
    nonisolated(unsafe) public static var service: (any PictureInPictureService)?

    /// The override, else the current platform's.
    public static var current: (any PictureInPictureService)? {
        service ?? (Platforms.current as? any PictureInPictureProviding)?.pictureInPicture
    }
}
