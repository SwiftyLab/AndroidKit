import UIKit
import StoreKit
import LanternKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }

    func askForReview(in scene: UIWindowScene) {
        AppStore.requestReview(in: scene)
    }
}
