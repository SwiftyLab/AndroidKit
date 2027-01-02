import UIKit

// The iOS side of Tests/UIKitTests/Parity: runs every scenario in a window and prints its lines, between markers
// Scripts/record-ios-parity.sh looks for.

final class HostController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let window = view.window else { return }
        print("PARITY-BEGIN \(UIDevice.current.systemVersion)")
        for scenario in ParityScenarios.all {
            for line in scenario.run(window) { print("PARITY \(scenario.name) \(line)") }
        }
        print("PARITY-END")
        fflush(stdout)
        exit(0)
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = HostController()
        window.makeKeyAndVisible()
        self.window = window
    }
}

final class AppDelegate: UIResponder, UIApplicationDelegate {}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
