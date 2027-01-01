import UIKit
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Set before launch ends, as on iOS, so the response to a notification that launched the app reaches it.
        UNUserNotificationCenter.current().delegate = NotificationsCheck.shared
        let window = UIWindow(frame: UIScreen.main.bounds)
        let checks = ChecksViewController()
        window.rootViewController = UINavigationController(rootViewController: checks)
        window.makeKeyAndVisible()
        self.window = window
        Smoke.log("launch", .info, "launched; running the checks that need no prompt")
        LinkedFrameworks.check()
        checks.runAutomatic()
        return true
    }

    /// frameworksdemo://run/<check> runs that check, so a script can drive the app with `adb shell am start`.
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.scheme == "frameworksdemo", url.host == "run",
              let checks = (window?.rootViewController as? UINavigationController)?.viewControllers.first as? ChecksViewController
        else { return false }
        let name = url.lastPathComponent
        Smoke.log("launch", .info, "opened \(url.absoluteString)")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return checks.run(named: name, parameters: Dictionary(query.compactMap { item in item.value.map { (item.name, $0) } }) { $1 })
    }
}
