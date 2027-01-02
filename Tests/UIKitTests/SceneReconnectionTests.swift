import Foundation
import QuartzCore
import Testing
import UIKitFoundationShims
import UIKitPlatform
@testable import UIKit

@MainActor private final class ReturnScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var events: [String] = []
    var invalidPayload = false
    var supported: UIInterfaceOrientationMask = .landscape

    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask { supported }

    func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? {
        let activity = NSUserActivity(activityType: "example.catalog")
        if invalidPayload {
            activity.userInfo = ["contents": UIView()]
        } else {
            activity.userInfo = ["page": 18]
        }
        return activity
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        events.append("connected")
    }

    func scene(_ scene: UIScene, restoreInteractionStateWith stateRestorationActivity: NSUserActivity) {
        events.append("restored \(stateRestorationActivity.userInfo?["page"] as? Int ?? -1)")
    }
}

@MainActor private final class ReturnApplication: UIResponder, UIApplicationDelegate {
    var decoded: [Int] = []
    var permitRestore = true

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Reader", sessionRole: .windowApplication)
        configuration.delegateClass = ReturnScene.self
        return configuration
    }

    func application(_ application: UIApplication, shouldSaveApplicationState coder: NSCoder) -> Bool { true }
    func application(_ application: UIApplication, shouldRestoreApplicationState coder: NSCoder) -> Bool { permitRestore }
    func application(_ application: UIApplication, willEncodeRestorableStateWith coder: NSCoder) {
        coder.encode(3, forKey: "revision")
    }
    func application(_ application: UIApplication, didDecodeRestorableStateWith coder: NSCoder) {
        decoded.append(coder.decodeInteger(forKey: "revision"))
    }
}

extension SharedStateTests {
    @MainActor @Suite struct SceneReconnectionTests {
        @Test func validActivityReachesTheNewSceneAfterConnectionAndBadPayloadsKeepOnlyTheSessionID() throws {
            let previous = UIApplication._shared
            let previousPlatform = Platforms.current
            let previousSystem = SystemPlatforms.override
            let previousHost = _AppHost.current
            let previousInfo = _InfoPlist.cached
            let previousDirty = CALayer.onDirty
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let system = HeadlessSystem()
            system.filesDirectory = folder.path
            let platform = HeadlessPlatform()
            platform.display = nil
            Platforms.current = platform
            SystemPlatforms.override = system
            let configurations = [
                ["UISceneConfigurationName": "Primary", "UISceneDelegateClassName": "Example.Main"],
                ["UISceneConfigurationName": "Reader", "UISceneDelegateClassName": "$(PRODUCT_MODULE_NAME).MissingScene"]
            ]
            _InfoPlist.cached = ["UIApplicationSceneManifest": [
                "UISceneConfigurations": ["UIWindowSceneSessionRoleApplication": configurations]
            ]]
            defer {
                UIApplication._shared = previous
                Platforms.current = previousPlatform
                SystemPlatforms.override = previousSystem
                _AppHost.current = previousHost
                _InfoPlist.cached = previousInfo
                CALayer.onDirty = previousDirty
                _AccessibilityState.refresh(posting: false)
                try? FileManager.default.removeItem(at: folder)
            }
            try #require(_StateRestoration.directory.path.hasPrefix(folder.path))
            #expect(_InfoPlist.sceneDelegateClassName(configuration: nil) == "Example.Main")
            #expect(_InfoPlist.sceneDelegateClassName(configuration: "Archived") == "Example.Main")
            #expect(_InfoPlist.sceneDelegateClassName(configuration: "Reader") == "$(PRODUCT_MODULE_NAME).MissingScene")
            let app = UIApplication()
            UIApplication._shared = app
            let delegate = ReturnApplication()
            app.delegate = delegate
            let savedScene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let writer = ReturnScene()
            savedScene.delegate = writer
            app._scenes = [savedScene]
            writer.invalidPayload = true
            _StateRestoration.saveScenes(app)
            let fresh = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            _StateRestoration.prepare(fresh.session, options: UIScene.ConnectionOptions())
            #expect(fresh.session.persistentIdentifier == savedScene.session.persistentIdentifier)
            #expect(fresh.session.stateRestorationActivity == nil)
            writer.invalidPayload = false
            _StateRestoration.save(app)
            delegate.permitRestore = false
            _StateRestoration.restoreApplication(app)
            #expect(delegate.decoded.isEmpty)

            delegate.permitRestore = true
            app._scenes = []
            let host = _AppHost(app: app, platform: platform)
            _AppHost.current = host
            host.launch()
            let restored = try #require(app.connectedScenes.first as? UIWindowScene)
            let receiver = try #require(restored.delegate as? ReturnScene)
            #expect(receiver.events == ["connected", "restored 18"])
            #expect(restored.session.persistentIdentifier == savedScene.session.persistentIdentifier)
            #expect(delegate.decoded == [3])
            #expect(_OrientationLock.supportedOrientations(for: restored) == .landscape)
            restored._requestedOrientations = .landscapeRight
            #expect(_OrientationLock.supportedOrientations(for: restored) == .landscapeRight)
            #expect(_OrientationLock.supportedOrientations(for: restored, ignoringRequest: true) == .landscape)
            _OrientationLock.update(restored, force: true)
            #expect(_OrientationLock.isLocked)
            restored._requestedOrientations = nil
            receiver.supported = .all
            _OrientationLock.update(restored, force: true)
            #expect(!_OrientationLock.isLocked)
            host.platformTouches([])
            #expect(receiver.events.count == 2)
        }
    }
}
