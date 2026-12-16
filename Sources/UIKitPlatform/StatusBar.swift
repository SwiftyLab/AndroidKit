// The status bar's content color, for presentations that put a dark backdrop under it (a page sheet's).
// Additive: a platform that can change it conforms to `StatusBarServiceProviding` (NDKPlatform does, through
// AndroidJNIServices' `JNIStatusBar`).

public protocol StatusBarService: AnyObject {
    /// Shows the status bar's clock and icons light (over dark content) or dark (over light content).
    func setStatusBarContent(light: Bool)
}

/// A platform whose status bar content can change color.
public protocol StatusBarServiceProviding: AnyObject {
    var statusBar: (any StatusBarService)? { get }
}

/// A status bar service that takes precedence over the platform's, e.g. a fake in tests.
public enum StatusBarServices {
    nonisolated(unsafe) public static var override: (any StatusBarService)?
}
