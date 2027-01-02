import Foundation
import Testing
import UIKit
import UIKitPlatform
@testable import WebKit

extension SharedStateTests {
@MainActor @Suite struct WebExtensionLocalizationTests {
    @Test func localizedContentFollowsWildcardFiltersAndSurvivingPermissions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let locale = root.appendingPathComponent("_locales/en", isDirectory: true)
        try FileManager.default.createDirectory(at: locale, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = """
        {
          "manifest_version": 2, "name": "__MSG_title__", "version": "1.2",
          "default_locale": "en", "description": "Reader__MSG_absent__",
          "background":{"service_worker":"worker.js"}, "page_action":{"default_title":"Open"},
          "permissions":["storage"],
          "content_scripts":[{
             "matches":["https://sample.test/*"], "include_globs":["*/cards?/*"],
             "exclude_globs":["*private*"], "js":["inject.js"]
          }]
        }
        """
        let messages = """
        {"title":{"message":"Read $topic$$missing$","placeholders":{"topic":{"content":"Cards$1"}}}}
        """
        try manifest.write(to: root.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try messages.write(to: locale.appendingPathComponent("messages.json"), atomically: true, encoding: .utf8)
        try "window.showCards = true;".write(to: root.appendingPathComponent("inject.js"), atomically: true, encoding: .utf8)

        let reader = try await WKWebExtension(resourceBaseURL: root)
        #expect(reader.displayName == "Read Cards")
        #expect(reader.displayDescription == "Reader")
        #expect(reader.displayVersion == "1.2")
        #expect(reader.displayActionLabel == "Open")
        #expect(reader.hasBackgroundContent && !reader.hasPersistentBackgroundContent)
        let context = WKWebExtensionContext(for: reader)
        let allowed = try #require(URL(string: "https://sample.test/cards1/start"))
        #expect(context.hasInjectedContent(for: allowed))
        #expect(!context.hasInjectedContent(for: URL(string: "https://sample.test/cards11/start")!))
        #expect(!context.hasInjectedContent(for: URL(string: "https://sample.test/cards1/private")!))

        let grant = try WKWebExtension.MatchPattern(string: "https://sample.test/*")
        let expired = try WKWebExtension.MatchPattern(string: "https://expired.test/*")
        context.deniedPermissions = [.storage: .distantPast, .cookies: .distantFuture]
        context.grantedPermissionMatchPatterns = [grant: .distantFuture, expired: .distantPast]
        context.deniedPermissionMatchPatterns = [grant: .distantPast]
        #expect(context.permissionStatus(for: .storage) == .requestedExplicitly)
        #expect(context.permissionStatus(for: .cookies) == .deniedExplicitly)
        #expect(context.deniedPermissionMatchPatterns.isEmpty)
        #expect(context.currentPermissionMatchPatterns == [grant])
        #expect(context.hasAccess(to: allowed))

        let saved = DocumentServicesOverride.webViews
        let service = FakeScriptingWebViews()
        DocumentServicesOverride.webViews = service
        defer { DocumentServicesOverride.webViews = saved }
        let controller = WKWebExtensionController(configuration: .nonPersistent())
        try controller.load(context)
        let configuration = WKWebViewConfiguration()
        configuration.webExtensionController = controller
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.loadHTMLString("<p>Cards</p>", baseURL: allowed)
        let handle = try #require(service.made.first)
        let script = try #require(handle.userScripts.last?.end.first)
        #expect(script.contains("window.showCards = true;"))
        #expect(script.contains("cards.") && script.contains("private"))
        #expect(!script.contains("expired"))
        configuration.webExtensionController = nil
        #expect(handle.userScripts.last?.end == [])
        configuration.webExtensionController = controller
        #expect(handle.userScripts.last?.end == [script])
        try controller.unload(context)
        #expect(handle.userScripts.last?.end == [])
        withExtendedLifetime(web) {}
    }
}
}
