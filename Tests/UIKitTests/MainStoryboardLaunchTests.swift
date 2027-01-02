import Foundation
import Testing
import QuartzCore
@testable import UIKit
import UIKitPlatform

/// What the main storyboard's window holds at each launch step, for the tests below.
@MainActor private var launchSteps: [String] = []

private final class ShelfController: UIViewController {}

private final class StoryboardApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     willFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Where a ported app registers its compiled storyboards.
        UIStoryboard.register(name: "Main", initialViewControllerIdentifier: "shelf") { board in
            board.viewController("shelf") { ShelfController() }
        }
        launchSteps.append("will: \(window == nil ? "no window" : "window")")
        return true
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let root = window?.rootViewController.map { String(describing: type(of: $0)) } ?? "none"
        launchSteps.append("did: \(root), key \(window?.isKeyWindow == true)")
        return true
    }
}

/// An app delegate without a window property, which iOS can't give the main storyboard's window to.
private final class WindowlessApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     willFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UIStoryboard.register(name: "Main", initialViewControllerIdentifier: "shelf") { board in
            board.viewController("shelf") { ShelfController() }
        }
        return true
    }
}

private final class StoryboardSceneApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     willFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UIStoryboard.register(name: "Reader", initialViewControllerIdentifier: "shelf") { board in
            board.viewController("shelf") { ShelfController() }
        }
        return true
    }
}

final class StoryboardScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let root = window?.rootViewController.map { String(describing: type(of: $0)) } ?? "none"
        launchSteps.append("connect: \(root), same scene \(window?.windowScene === scene)")
    }
}

extension SharedStateTests {
    @MainActor @Suite struct MainStoryboardLaunchTests {
        private func launch(_ type: Any.Type, info: [String: Any], run: () throws -> Void) throws {
            let platform = Platforms.current
            let previous = SystemPlatforms.override
            let app = UIApplication._shared
            let previousHost = _AppHost.current
            let previousDirty = CALayer.onDirty
            let previousInfo = _InfoPlist.cached
            let previousBoards = UIStoryboard._registry
            let system = HeadlessSystem()
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            system.filesDirectory = directory.path
            SystemPlatforms.override = system
            Platforms.current = HeadlessPlatform()
            _InfoPlist.cached = .some(info)
            launchSteps = []
            defer {
                UIApplication._shared?._scenes = []
                _AppHost.current = previousHost
                CALayer.onDirty = previousDirty
                UIApplication._shared = app
                SystemPlatforms.override = previous
                Platforms.current = platform
                _InfoPlist.cached = previousInfo
                UIStoryboard._registry = previousBoards
                launchSteps = []
                try? FileManager.default.removeItem(at: directory)
            }
            _UIApplicationRun(delegateType: type)
            try run()
        }

        @Test func theMainStoryboardBecomesTheDelegatesKeyWindowAfterLaunching() throws {
            try launch(StoryboardApp.self, info: ["UIMainStoryboardFile": "Main"]) {
                #expect(launchSteps == ["will: no window", "did: ShelfController, key false"])
                let delegate = try #require(UIApplication.shared.delegate as? StoryboardApp)
                let window = try #require(delegate.window)
                #expect(window.isKeyWindow)
                #expect(window.rootViewController is ShelfController)
                #expect(window.bounds == UIScreen.main.bounds)
            }
        }

        @Test func withoutAMainStoryboardTheDelegateMakesItsOwnWindow() throws {
            try launch(StoryboardApp.self, info: [:]) {
                #expect(launchSteps == ["will: no window", "did: none, key false"])
                #expect((UIApplication.shared.delegate as? StoryboardApp)?.window == nil)
            }
        }

        @Test func aDelegateWithoutAWindowPropertyGetsNoWindow() throws {
            try launch(WindowlessApp.self, info: ["UIMainStoryboardFile": "Main"]) {
                #expect(UIApplication.shared.windows.allSatisfy { !($0.rootViewController is ShelfController) })
            }
        }

        @Test func theMainBundlesInfoPlistNamesTheStoryboardWhenTheAPKHasNoneOfItsOwn() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let plist = try PropertyListSerialization.data(fromPropertyList: ["UIMainStoryboardFile": "Main"], format: .xml, options: 0)
            try plist.write(to: folder.appendingPathComponent("Info.plist"))
            let bundle = try #require(Bundle(path: folder.path))
            let previousBundle = _InfoPlist.bundle
            defer {
                _InfoPlist.bundle = previousBundle
                try? FileManager.default.removeItem(at: folder)
            }
            _InfoPlist.bundle = bundle
            try launch(StoryboardApp.self, info: [:]) {
                _InfoPlist.cached = nil
                #expect(_InfoPlist.mainStoryboardName == "Main")
            }
        }

        @Test func aScenesStoryboardFillsItsDelegatesWindowBeforeConnecting() throws {
            let scenes: [String: Any] = ["UIApplicationSceneManifest": ["UISceneConfigurations": ["UIWindowSceneSessionRoleApplication": [
                ["UISceneConfigurationName": "Default Configuration", "UISceneDelegateClassName": "UIKitTests.StoryboardScene",
                 "UISceneStoryboardFile": "Reader"],
            ]]], "UIMainStoryboardFile": "Unused"]
            try launch(StoryboardSceneApp.self, info: scenes) {
                #expect(launchSteps == ["connect: ShelfController, same scene true"])
                let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
                let window = try #require((scene.delegate as? StoryboardScene)?.window)
                #expect(window.isKeyWindow)
            }
        }
    }
}
