import UIKit
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Set before launch ends, as on iOS, so the response to a notification that launched the app reaches it.
        UNUserNotificationCenter.current().delegate = NotificationsCheck.shared
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UINavigationController(rootViewController: HomeViewController())
        window.makeKeyAndVisible()
        self.window = window
        Smoke.log("launch", .info, "launched")
        LinkedFrameworks.check()
        return true
    }

    /// Posted with the UILocalNotification that fired while the app was active, or that the user tapped.
    static let localNotificationReceived = Notification.Name("HelloUIKit.localNotificationReceived")

    func application(_ application: UIApplication, didReceive notification: UILocalNotification) {
        NotificationCenter.default.post(name: Self.localNotificationReceived, object: notification)
    }

    /// hellouikit://run/<check> opens the Checks screen and runs that check, so a script can drive the app with
    /// `adb shell am start`. Other hellouikit:// URLs just open the app.
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.scheme == "hellouikit", url.host == "run", let navigation = window?.rootViewController as? UINavigationController
        else { return url.scheme == "hellouikit" }
        Smoke.log("launch", .info, "opened \(url.absoluteString)")
        let checks = navigation.viewControllers.compactMap { $0 as? ChecksViewController }.first ?? {
            navigation.dismiss(animated: false)
            let checks = ChecksViewController()
            navigation.pushViewController(checks, animated: false)
            return checks
        }()
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return checks.run(named: url.lastPathComponent, parameters: Dictionary(query.compactMap { item in item.value.map { (item.name, $0) } }) { $1 })
    }
}
