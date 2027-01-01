import UIKit
import UIKitPlatform

/// What asking for a review does. iOS shows its rating prompt, at most a few times a year and never on request
/// alone; Android's equivalent is Google Play's In-App Review API, which the default, `PlayReviewProvider`, calls
/// when the app's Gradle dependencies have `com.google.android.play:review`. Set `ReviewProviders.current` to have
/// `AppStore.requestReview(in:)` and `SKStoreReviewController` do something else.
@preconcurrency @MainActor public protocol ReviewProvider: AnyObject {
    /// Asks for a review while `scene` (nil for the app's active one) is in front. Like iOS, it may show nothing.
    func requestReview(in scene: UIWindowScene?)
}

/// The review provider in use.
@preconcurrency @MainActor public enum ReviewProviders {
    /// `PlayReviewProvider` by default.
    public static var current: any ReviewProvider = PlayReviewProvider()
}

/// Google Play's In-App Review flow, through AndroidKit's Review bridge. As on iOS, Play decides whether a rating
/// card shows, and limits how often. Without the bridge (the app doesn't depend on `com.google.android.play:review`)
/// it shows nothing and logs, as `NoReviewProvider` does.
@preconcurrency @MainActor public final class PlayReviewProvider: ReviewProvider {
    private let libraries: @Sendable () -> (any PlayLibraryService)?
    private let fallback = NoReviewProvider()
    /// How many flows Play finished, and how many it couldn't start.
    public private(set) var completedCount = 0
    public private(set) var failedCount = 0

    public convenience init() {
        self.init(libraries: { PlayLibraries.current })
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?) {
        self.libraries = libraries
    }

    public func requestReview(in scene: UIWindowScene?) {
        guard let service = libraries(), service.isAvailable("Review") else {
            fallback.requestReview(in: scene)
            return
        }
        service.call("Review", "request", arguments: [:]) { [weak self] outcome in
            Task { @MainActor in
                guard let self else { return }
                if case .succeeded = outcome {
                    self.completedCount += 1
                } else {
                    self.failedCount += 1
                    Platforms.current?.log(.info, "StoreKit: Play's review flow didn't start: \(outcome)")
                }
            }
        }
    }
}

/// Shows nothing, as iOS does when it decides not to prompt; logs the request.
@preconcurrency @MainActor public final class NoReviewProvider: ReviewProvider {
    /// How many reviews were asked for.
    public private(set) var requestCount = 0

    public init() {}

    public func requestReview(in scene: UIWindowScene?) {
        requestCount += 1
        Platforms.current?.log(.info, "StoreKit: a review was requested; set ReviewProviders.current to show a prompt on Android")
    }
}

/// Opens the app's Play Store page (`market://details?id=`, else the web page) instead of a prompt, at most once
/// in `minimumInterval`, which it remembers in `UserDefaults.standard`.
@preconcurrency @MainActor public final class StoreListingReviewProvider: ReviewProvider {
    /// The app's package name, e.g. "com.example.app".
    public let packageName: String
    /// The shortest time between two openings; 120 days by default.
    public let minimumInterval: TimeInterval
    private let defaults: UserDefaults
    private let open: (URL) -> Bool
    static let lastOpenedKey = "AndroidKit.StoreKit.lastReviewRequest"

    public convenience init(packageName: String, minimumInterval: TimeInterval = 120 * 24 * 60 * 60) {
        self.init(packageName: packageName, minimumInterval: minimumInterval, defaults: .standard) { url in
            guard UIApplication.shared.canOpenURL(url) else { return false }
            UIApplication.shared.open(url)
            return true
        }
    }

    /// `open` opens a URL, returning false when nothing handles it.
    public init(packageName: String, minimumInterval: TimeInterval, defaults: UserDefaults, open: @escaping (URL) -> Bool) {
        self.packageName = packageName
        self.minimumInterval = minimumInterval
        self.defaults = defaults
        self.open = open
    }

    public func requestReview(in scene: UIWindowScene?) {
        let now = Date().timeIntervalSince1970
        let last = defaults.double(forKey: Self.lastOpenedKey)
        guard last == 0 || now - last >= minimumInterval else { return }
        let encoded = packageName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? packageName
        let urls = ["market://details?id=\(encoded)", "https://play.google.com/store/apps/details?id=\(encoded)"].compactMap(URL.init(string:))
        for url in urls where open(url) {
            defaults.set(now, forKey: Self.lastOpenedKey)
            return
        }
    }
}

/// The store's API for the app: review requests here, the rest in AppStore.swift.
public enum AppStore: Sendable {
    /// Asks for a review through `ReviewProviders.current`.
    @MainActor public static func requestReview(in scene: UIWindowScene) {
        ReviewProviders.current.requestReview(in: scene)
    }
}

/// The older API for asking for a review; it goes through `ReviewProviders.current` too.
@preconcurrency @MainActor open class SKStoreReviewController: NSObject {
    @available(*, deprecated, renamed: "requestReview(in:)")
    open class func requestReview() {
        ReviewProviders.current.requestReview(in: nil)
    }

    open class func requestReview(in windowScene: UIWindowScene) {
        ReviewProviders.current.requestReview(in: windowScene)
    }
}
