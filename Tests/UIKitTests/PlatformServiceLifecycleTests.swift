import Dispatch
import Foundation
import Testing
import UIKitPlatform
import UserNotifications
@testable import UIKit

private final class FailedRegistration: RemotePushProvider {
    let failure = NSError(domain: "example.provider", code: 17)
    var attempts = 0
    func register(completion: @escaping (Result<Data, any Error>) -> Void) {
        attempts += 1
        completion(.failure(failure))
    }
    func unregister() {}
}

@MainActor private final class RegistrationObserver: UIResponder, UIApplicationDelegate {
    var failures: [NSError] = []
    var tokens: [Data] = []
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        failures.append(error as NSError)
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        tokens.append(deviceToken)
    }
}

extension SharedStateTests {
    @MainActor @Suite struct PlatformServiceLifecycleTests {
        @Test func providerFailureIsForwardedOnceWithoutIssuingAToken() async {
            let provider = FailedRegistration()
            let oldProvider = RemotePush.provider
            let savedHandler = RemotePush._remoteNotificationHandler
            let savedBadge = UNUserNotificationCenter._badgeCountChanged
            let app = UIApplication()
            let observer = RegistrationObserver()
            app.delegate = observer
            let priorRegistration = app.isRegisteredForRemoteNotifications
            RemotePush.provider = provider
            app.registerForRemoteNotifications()
            RemotePush.provider = oldProvider
            RemotePush._remoteNotificationHandler = savedHandler
            UNUserNotificationCenter._badgeCountChanged = savedBadge
            #expect(provider.attempts == 1)
            #expect(observer.failures.isEmpty)
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(observer.failures.count == 1)
            #expect(observer.failures.first?.domain == provider.failure.domain)
            #expect(observer.failures.first?.code == provider.failure.code)
            #expect(observer.tokens.isEmpty)
            #expect(app.isRegisteredForRemoteNotifications == priorRegistration)
        }

        @Test func launcherUsesDynamicTitlesUntilClearedThenResolvesTheManifestAndUnknownTypes() throws {
            let previousPlatform = Platforms.current
            let previousSystem = SystemPlatforms.override
            let previousInfo = _InfoPlist.cached
            defer {
                _InfoPlist.cached = previousInfo
                SystemPlatforms.override = previousSystem
                Platforms.current = previousPlatform
            }
            Platforms.current = HeadlessPlatform()
            SystemPlatforms.override = nil
            let app = UIApplication()
            let url = try #require(URL(string: "https://example.org/calendar"))
            #expect(!app.canOpenURL(url))
            let system = HeadlessSystem()
            SystemPlatforms.override = system
            #expect(app.canOpenURL(url))
            _InfoPlist.cached = ["UIApplicationShortcutItems": [
                ["UIApplicationShortcutItemType": "saved", "UIApplicationShortcutItemTitle": "Favorites"],
                ["UIApplicationShortcutItemType": "agenda", "UIApplicationShortcutItemSubtitle": "Tomorrow"]
            ]]
            app.shortcutItems = [UIApplicationShortcutItem(type: "saved", localizedTitle: "Recent")]
            #expect(system.shortcuts.map(\.title) == ["Recent"])
            #expect(app._shortcutItem(type: "saved").localizedTitle == "Recent")
            app.shortcutItems = nil
            #expect(system.shortcuts.isEmpty)
            #expect(app._shortcutItem(type: "saved").localizedTitle == "Favorites")
            let item = app._shortcutItem(type: "agenda")
            #expect(item.localizedTitle == "agenda" && item.localizedSubtitle == "Tomorrow")
            #expect(app._shortcutItem(type: "unlisted").localizedTitle == "unlisted")
        }

        @Test func detachedScenesReadDisplayDefaultsAndRetainTabletSizeLimits() throws {
            let previous = UIApplication._shared
            UIApplication._shared = nil
            defer { UIApplication._shared = previous }
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            var overrides = scene.traitOverrides
            overrides.userInterfaceIdiom = .phone
            scene.traitOverrides = overrides
            #expect(scene.sizeRestrictions == nil)
            scene.traitOverrides.userInterfaceIdiom = .pad
            let limits = try #require(scene.sizeRestrictions)
            limits.minimumSize = CGSize(width: 512, height: 340)
            #expect(scene.sizeRestrictions?.minimumSize == limits.minimumSize)
            let manager = try #require(scene.statusBarManager)
            #expect(manager.statusBarFrame == .zero)
            #expect(manager.isStatusBarHidden)
            let expected: UIStatusBarStyle = UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .lightContent : .darkContent
            #expect(UIStatusBarManager._style(in: nil) == expected)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 256, height: 340))
            window.overrideUserInterfaceStyle = .dark
            #expect(UIStatusBarManager._style(in: window) == .lightContent)
            window.overrideUserInterfaceStyle = .light
            #expect(UIStatusBarManager._style(in: window) == .darkContent)
            #expect(UIDeviceOrientation.faceDown.isFlat && !UIDeviceOrientation.portrait.isFlat)
            #expect(UIInterfaceOrientation.portraitUpsideDown.isPortrait)
            #expect(!UIInterfaceOrientation.landscapeLeft.isPortrait)
            let idiom = UI_USER_INTERFACE_IDIOM()
            #expect(idiom == (Thread.isMainThread ? UIDevice.current.userInterfaceIdiom : .phone))
        }

        @Test func privatePasteboardDistinguishesMalformedLinksFromClearedURLs() throws {
            let board = UIPasteboard.withUniqueName()
            defer { UIPasteboard.remove(withName: board.name) }
            let link = try #require(URL(string: "https://example.org/reading"))
            board.urls = [link]
            #expect(board.url == link)
            board.url = nil
            #expect(board.items.isEmpty)
            board.url = link
            #expect(board.urls == [link])
            board.urls = nil
            #expect(board.numberOfItems == 0)
            board._setItems([.url("http://[")])
            #expect(board.url == nil)
            #expect(board.string == "http://[")
            let values = try #require(board.items.first)
            #expect(values.values.first as? String == "http://[")
            board.string = "///"
            let detected = UIPasteboard._detected(board.items.first)
            #expect(detected.probableWebSearch == "///")
        }
    }
}

private final class EmptyScreenReader: AccessibilityService {
    var exposesElements = true
    weak var treeClient: (any AccessibilityTreeClient)?
    var events: [AccessibilityEvent] = []
    func currentSettings() -> AccessibilitySettings { AccessibilitySettings() }
    func announce(_ text: String) {}
    func update(_ tree: AccessibilityTree) {}
    func send(_ event: AccessibilityEvent) { events.append(event) }
}

extension SharedStateTests {
    @MainActor @Suite struct AccessibilityLifecycleTests {
        @Test func emptyScreenProducesNoFocusRequestAndDiscardedMenusCannotBeActivated() throws {
            let previous = UIApplication._shared
            let previousPlatform = Platforms.current
            let platform = HeadlessPlatform()
            let reader = EmptyScreenReader()
            platform.accessibility = reader
            Platforms.current = platform
            UIApplication._shared = UIApplication()
            let tree = _AccessibilityTree.shared
            defer {
                reader.exposesElements = false
                tree.update()
                UIApplication._shared = previous
                Platforms.current = previousPlatform
            }
            tree.update()
            reader.events.removeAll()
            UIAccessibility.post(notification: .screenChanged, argument: nil)
            tree.update()
            #expect(reader.events == [.screenChanged(title: nil)])
            let tile = UIView()
            var menu: UIContextMenuInteraction? = UIContextMenuInteraction()
            let released = { [weak menu] in menu == nil }
            tile.addInteraction(try #require(menu))
            let action = try #require(_AccessibilityActions.customActions(of: tile).last)
            #expect(action.name == "Show Menu")
            tile.removeInteraction(try #require(menu))
            menu = nil
            #expect(released())
            #expect(!action._perform())
            #expect(_AccessibilityActions.customActions(of: tile).isEmpty)
        }
    }
}
