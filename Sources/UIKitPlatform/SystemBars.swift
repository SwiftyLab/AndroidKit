// The system bars a view controller's preferences reach: hiding the status bar (`prefersStatusBarHidden`),
// hiding the navigation bar until a swipe brings it back (`prefersHomeIndicatorAutoHidden`), keeping the back
// gesture off the screen's side edges (`preferredScreenEdgesDeferringSystemGestures`), and the keyboard click
// (`UIDevice.playInputClick()`). Additive: a platform that can do these conforms to `SystemBarsServiceProviding`
// (NDKPlatform does, through AndroidJNIServices' `JNISystemBars`).

public protocol SystemBarsService: AnyObject {
    /// Hides or shows the status bar.
    func setStatusBarHidden(_ hidden: Bool)
    /// Hides the navigation bar (or gesture handle) so that a swipe from the edge shows it for a moment, or
    /// shows it again.
    func setNavigationBarHidden(_ hidden: Bool)
    /// Excludes the left and right screen edges, as asked, from the system's back gesture.
    func setSystemGestureExclusion(left: Bool, right: Bool)
    /// Plays the keyboard click, if the user has touch sounds on.
    func playInputClick()
}

/// A platform whose system bars UIKit can change.
public protocol SystemBarsServiceProviding: AnyObject {
    var systemBars: (any SystemBarsService)? { get }
}

/// A system bars service that takes precedence over the platform's, e.g. a fake in tests.
public enum SystemBarsServices {
    nonisolated(unsafe) public static var override: (any SystemBarsService)?
}
