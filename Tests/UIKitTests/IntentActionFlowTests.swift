import Foundation
import Testing
import QuartzCore
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct IntentActionFlowTests {
        private final class Receiver: UIResponder, UIApplicationDelegate {
            var events: [String] = []

            func application(_ application: UIApplication,
                             didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
                if let item = options?[.shortcutItem] as? UIApplicationShortcutItem {
                    events.append("launch " + item.type)
                }
                return true
            }

            func application(_ application: UIApplication, open url: URL,
                             options: [UIApplication.OpenURLOptionsKey: Any]) -> Bool {
                events.append("open " + url.path)
                return true
            }

            func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem,
                             completionHandler: @escaping (Bool) -> Void) {
                events.append("shortcut " + shortcutItem.localizedTitle)
                completionHandler(true)
            }

            func applicationDidReceiveMemoryWarning(_ application: UIApplication) { events.append("warning") }
        }

        private final class SceneReceiver: UIResponder, UIWindowSceneDelegate {
            var shortcuts: [String] = []
            func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                             completionHandler: @escaping (Bool) -> Void) {
                shortcuts.append(shortcutItem.type)
                completionHandler(true)
            }
        }

        private final class SceneApp: UIResponder, UIApplicationDelegate {
            func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                             options: UIScene.ConnectionOptions) -> UISceneConfiguration {
                let configuration = UISceneConfiguration(name: "Editor", sessionRole: session.role)
                configuration.delegateClass = SceneReceiver.self
                return configuration
            }
        }

        private func launch(_ type: Any.Type, intent: LaunchIntent?,
                            run: (HeadlessSystem, _AppHost) async throws -> Void) async throws {
            let platform = Platforms.current
            let previous = SystemPlatforms.override
            let app = UIApplication._shared
            let previousHost = _AppHost.current
            let previousDirty = CALayer.onDirty
            let system = HeadlessSystem()
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            system.filesDirectory = directory.path
            system.launchIntent = intent
            SystemPlatforms.override = system
            Platforms.current = HeadlessPlatform()
            defer {
                UIApplication._shared?._scenes = []
                _AppHost.current = previousHost
                CALayer.onDirty = previousDirty
                UIApplication._shared = app
                SystemPlatforms.override = previous
                Platforms.current = platform
                try? FileManager.default.removeItem(at: directory)
            }
            _UIApplicationRun(delegateType: type)
            let host = try #require(_AppHost.current)
            try await run(system, host)
        }

        @Test func coldAndWarmIntentsDeliverEachActionOnce() async throws {
            let intent = LaunchIntent(url: "draft://editor/new", shortcutType: "new", sourceApplication: "local.sender")
            try await launch(Receiver.self, intent: intent) { system, host in
                let delegate = try #require(UIApplication.shared.delegate as? Receiver)
                await withCheckedContinuation { ready in DispatchQueue.main.async { ready.resume() } }
                #expect(delegate.events == ["launch new", "open /new", "shortcut new"])
                UIApplication.shared.shortcutItems = [UIApplicationShortcutItem(type: "edit", localizedTitle: "Edit")]
                system.launchIntent = LaunchIntent(shortcutType: "edit")
                host.platformSettingsDidChange()
                host.platformSettingsDidChange()
                host.platformMemoryWarning()
                #expect(delegate.events.suffix(2) == ["shortcut Edit", "warning"] && delegate.events.count == 5)
            }
        }

        @Test func connectedSceneReceivesLaterShortcut() async throws {
            try await launch(SceneApp.self, intent: nil) { system, host in
                let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
                let delegate = try #require(scene.delegate as? SceneReceiver)
                system.launchIntent = LaunchIntent(shortcutType: "drafts")
                host.platformSettingsDidChange()
                #expect(delegate.shortcuts == ["drafts"])
            }
        }

        @Test func activityItemsResolveInRegistrationOrderAcrossDifferentRepresentations() async throws {
            let link = try #require(URL(string: "draft://editor/open"))
            let bytes = Data("record".utf8)
            let providers = [
                NSItemProvider(item: link, typeIdentifier: "public.url"),
                NSItemProvider(),
                NSItemProvider(item: bytes, typeIdentifier: "com.adobe.pdf"),
                NSItemProvider(item: "memo", typeIdentifier: "public.plain-text")
            ]
            let result = await withCheckedContinuation { ready in
                UIActivityViewController._load(providers) { ready.resume(returning: $0) }
            }
            try #require(result.count == 3)
            #expect(result.first as? URL == link && result.last as? String == "memo")
            let copy = try #require(result[1] as? URL)
            try #require(copy.isFileURL && UUID(uuidString: copy.deletingLastPathComponent().lastPathComponent) != nil)
            defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
            #expect(copy.lastPathComponent == "Item.pdf")
            #expect(try Data(contentsOf: copy) == bytes)
        }
    }
}
