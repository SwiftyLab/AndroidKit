import Testing
import Foundation
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

// Web extensions: manifests, match patterns, permissions, and content scripts reaching a fake Android web view.

extension SharedStateTests {
@MainActor @Suite(.serialized) struct WebExtensionTests {
    private func makeExtension(_ manifest: String, files: [String: String] = [:]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("extension-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        for (path, contents) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        return folder
    }

    private static let manifest = """
    {"manifest_version": 3, "name": "__MSG_title__", "version": "2.0", "version_name": "2.0 preview", "description": "Sample",
     "default_locale": "en", "permissions": ["storage", "unknownThing", "https://ignored.example/*"],
     "optional_permissions": ["cookies"], "host_permissions": ["https://*.sample.test/*"],
     "optional_host_permissions": ["https://optional.test/*"],
     "content_scripts": [
       {"matches": ["https://*.sample.test/*"], "exclude_matches": ["https://*.sample.test/skip/*"], "js": ["one.js", "two.js"],
        "css": ["look.css"], "run_at": "document_start"},
       {"matches": ["https://late.test/*"], "js": ["late.js"]}],
     "action": {"default_title": "__MSG_act__"}, "options_ui": {"page": "settings.html"}}
    """

    private static let files = [
        "_locales/en/messages.json": #"{"title": {"message": "Sample $who$", "placeholders": {"who": {"content": "Tool"}}}, "ACT": {"message": "Run $1"}}"#,
        "one.js": "window.one = 1;", "two.js": "window.two = 2;", "late.js": "window.late = 3;", "look.css": "body { color: red; }",
    ]

    @Test func readsTheManifest() async throws {
        let folder = try makeExtension(Self.manifest, files: Self.files)
        let ext = try await WKWebExtension(resourceBaseURL: folder)
        #expect(ext.displayName == "Sample Tool")
        #expect(ext.displayShortName == "Sample Tool")
        #expect(ext.displayActionLabel == "Run ")
        #expect(ext.version == "2.0")
        #expect(ext.displayVersion == "2.0 preview")
        #expect(ext.displayDescription == "Sample")
        #expect(ext.manifestVersion == 3)
        #expect(ext.supportsManifestVersion(2) && ext.supportsManifestVersion(3) && !ext.supportsManifestVersion(4))
        #expect(ext.requestedPermissions == [.storage])
        #expect(ext.optionalPermissions == [.cookies])
        #expect(ext.requestedPermissionMatchPatterns.map(\.string) == ["https://*.sample.test/*"])
        #expect(ext.optionalPermissionMatchPatterns.map(\.string) == ["https://optional.test/*"])
        #expect(Set(ext.allRequestedMatchPatterns.map(\.string)) == ["https://*.sample.test/*", "https://late.test/*"])
        #expect(ext.hasInjectedContent && ext.hasOptionsPage && ext.hasCommands)
        #expect(!ext.hasBackgroundContent && !ext.hasOverrideNewTabPage && !ext.hasContentModificationRules)
        #expect(ext.errors.isEmpty)
        #expect(WKWebExtension.errorDomain == "WKWebExtensionErrorDomain")

        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-extension-\(UUID().uuidString)")
        await #expect(throws: WKWebExtension.Error(.resourceNotFound)) { try await WKWebExtension(resourceBaseURL: missing) }
        let broken = try makeExtension("[1]")
        await #expect(throws: WKWebExtension.Error(.invalidManifest)) { try await WKWebExtension(resourceBaseURL: broken) }
        let sparse = try await WKWebExtension(resourceBaseURL: try makeExtension(#"{"manifest_version": 2, "permissions": ["https://old.test/*"]}"#))
        #expect(sparse.errors.count == 3)
        #expect(sparse.errors.first.map { ($0 as NSError).code } == WKWebExtension.Error.Code.invalidManifestEntry.rawValue)
        #expect(sparse.requestedPermissionMatchPatterns.map(\.string) == ["https://old.test/*"])
    }

    @Test func extensionGrantsKeepIPv6HostsSeparateFromHostlessDocuments() async throws {
        let folder = try makeExtension(#"{"name":"Lantern","version":"1"}"#)
        defer { try? FileManager.default.removeItem(at: folder) }
        let ext = try await WKWebExtension(resourceBaseURL: folder)
        #expect(ext.manifestVersion == 0 && !ext.supportsManifestVersion(2))
        let context = WKWebExtensionContext(for: ext)
        let local = try #require(URL(string: "https://[::1]/notes"))
        let file = try #require(URL(string: "file:/notes"))
        let match = try WKWebExtension.MatchPattern(string: "https://[::1]/*")
        #expect(match.matches(local))
        let files = try WKWebExtension.MatchPattern(string: "file:///*")
        #expect(files.matches(file))
        context.setPermissionStatus(.grantedExplicitly, for: local)
        #expect(context.hasAccess(to: local))
        #expect(!context.hasAccess(to: file))
        context.setPermissionStatus(.unknown, for: local)
        #expect(!context.hasAccess(to: local))
        #expect(WKWebExtension.MatchPattern.Error(.invalidPath).errorUserInfo.isEmpty)
        #expect(WKWebExtensionContext.Error(.notLoaded).errorUserInfo.isEmpty)
    }

    @Test func matchPatternsParseAndMatch() throws {
        typealias Pattern = WKWebExtension.MatchPattern
        let pattern = try Pattern(string: "https://*.sample.test/path*")
        #expect(pattern.scheme == "https" && pattern.host == "*.sample.test" && pattern.path == "/path*")
        #expect(pattern.matches(URL(string: "https://sample.test/path")))
        #expect(pattern.matches(URL(string: "https://a.b.Sample.test:8443/pathway?q=1#f")))
        #expect(!pattern.matches(URL(string: "https://notsample.test/path")))
        #expect(!pattern.matches(URL(string: "http://a.sample.test/path")))
        #expect(pattern.matches(URL(string: "http://a.sample.test/path"), options: .ignoreSchemes))
        #expect(!pattern.matches(URL(string: "https://a.sample.test/other")))
        #expect(pattern.matches(URL(string: "https://a.sample.test/other"), options: .ignorePaths))

        let all = Pattern.allURLs()
        #expect(all.string == "<all_urls>" && all.matchesAllURLs && all.matchesAllHosts && all.scheme == nil)
        #expect(all.matches(URL(string: "http://any.test/")) && !all.matches(URL(string: "file:///tmp/x")))
        let hosts = Pattern.allHostsAndSchemes()
        #expect(hosts.string == "*://*/*" && hosts.matchesAllHosts && !hosts.matchesAllURLs)
        #expect(hosts.matches(URL(string: "https://x.test/")) && !hosts.matches(URL(string: "ftp://x.test/")))

        #expect(hosts.matches(pattern) && !pattern.matches(hosts))
        #expect(pattern.matches(hosts, options: .matchBidirectionally))
        #expect(all.matches(hosts) && !hosts.matches(all))
        #expect(pattern.matches(try Pattern(string: "https://a.sample.test/path/x")))
        #expect(try Pattern(string: "https://a.test/*") == Pattern(string: "https://a.test/*"))
        #expect(try Pattern(scheme: "https", host: "a.test", path: "/x").string == "https://a.test/x")

        func code(_ string: String) -> Int? {
            do { _ = try Pattern(string: string); return nil } catch { return (error as NSError).code }
        }
        #expect(code("https://a.test") == 4)
        #expect(code("gopher://a.test/") == 2)
        #expect(code("HTTPS://a.test/") == 2)
        #expect(code("https://a.*.test/") == 3)
        #expect(code("https://a.test:80/") == 3)
        #expect(code("file:///x/*") == nil && code("https://[::1]/") == nil)
        Pattern.registerCustomURLScheme("sample-scheme")
        #expect(code("sample-scheme://a/") == nil)
        #expect(all.matches(URL(string: "sample-scheme://a/")))
    }

    @Test func tracksGrantsDenialsAndTheirNotifications() async throws {
        let ext = try await WKWebExtension(resourceBaseURL: try makeExtension(Self.manifest, files: Self.files))
        let context = WKWebExtensionContext(for: ext)
        #expect(context.baseURL.absoluteString == "webkit-extension://\(context.uniqueIdentifier)/")
        #expect(context.optionsPageURL == context.baseURL.appendingPathComponent("settings.html"))
        #expect(context.permissionStatus(for: .storage) == .requestedExplicitly)
        #expect(context.permissionStatus(for: .cookies) == .unknown)
        #expect(context.permissionStatus(for: URL(string: "https://a.sample.test/")!) == .requestedExplicitly)
        #expect(context.permissionStatus(for: URL(string: "https://elsewhere.test/")!) == .unknown)
        #expect(context.hasInjectedContent(for: URL(string: "https://a.sample.test/x")!))
        #expect(!context.hasInjectedContent(for: URL(string: "https://a.sample.test/skip/x")!))

        final class Posted: @unchecked Sendable { var names: [String] = [] }
        let box = Posted()
        let observer = NotificationCenter.default.addObserver(forName: nil, object: context, queue: nil) { note in
            let values = (note.userInfo?["permissions"] as? Set<WKWebExtension.Permission>)?.map(\.rawValue)
                ?? (note.userInfo?["matchPatterns"] as? Set<WKWebExtension.MatchPattern>)?.map(\.string) ?? []
            box.names.append(note.name.rawValue + " " + values.sorted().joined(separator: ","))
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        context.setPermissionStatus(.grantedExplicitly, for: .storage)
        #expect(context.hasPermission(.storage) && context.currentPermissions == [.storage])
        context.setPermissionStatus(.deniedExplicitly, for: .storage)
        #expect(context.permissionStatus(for: .storage) == .deniedExplicitly && context.grantedPermissions.isEmpty)
        context.setPermissionStatus(.unknown, for: .storage)
        #expect(context.permissionStatus(for: .storage) == .requestedExplicitly)
        #expect(box.names == ["WKWebExtensionContextPermissionsWereGranted storage",
                           "WKWebExtensionContextGrantedPermissionsWereRemoved storage",
                           "WKWebExtensionContextPermissionsWereDenied storage",
                           "WKWebExtensionContextDeniedPermissionsWereRemoved storage"])

        context.setPermissionStatus(.grantedExplicitly, for: URL(string: "https://a.sample.test/page")!)
        #expect(context.grantedPermissionMatchPatterns.keys.map(\.string) == ["*://*.a.sample.test/*"])
        #expect(context.hasAccess(to: URL(string: "http://b.a.sample.test/")!))
        #expect(!context.hasAccess(to: URL(string: "https://sample.test/")!))
        #expect(!context.hasAccessToAllHosts)

        context.setPermissionStatus(.grantedExplicitly, for: .alarms, expirationDate: Date(timeIntervalSinceNow: -1))
        #expect(context.permissionStatus(for: .alarms) == .unknown)
        #expect(box.names.last == "WKWebExtensionContextGrantedPermissionsWereRemoved alarms")
    }

    @Test func controllersLoadContextsAndInjectTheirContentScripts() async throws {
        let fake = FakeScriptingWebViews()
        DocumentServicesOverride.webViews = fake
        defer { DocumentServicesOverride.webViews = nil }

        let ext = try await WKWebExtension(resourceBaseURL: try makeExtension(Self.manifest, files: Self.files))
        let controller = WKWebExtensionController(configuration: .nonPersistent())
        #expect(!controller.configuration.isPersistent)
        #expect(WKWebExtensionController().configuration.isPersistent)
        let context = WKWebExtensionContext(for: ext)
        try controller.load(context)
        #expect(context.isLoaded && context.webExtensionController === controller)
        #expect(controller.extensions == [ext] && controller.extensionContext(for: ext) === context)
        #expect(controller.extensionContext(for: context.baseURL.appendingPathComponent("page.html")) === context)
        #expect(throws: WKWebExtensionContext.Error(.alreadyLoaded)) { try controller.load(context) }
        let twin = WKWebExtensionContext(for: ext)
        twin.baseURL = context.baseURL
        #expect(throws: WKWebExtensionContext.Error(.baseURLAlreadyInUse)) { try controller.load(twin) }

        let configuration = WKWebViewConfiguration()
        configuration.webExtensionController = controller
        configuration.userContentController.addUserScript(
            WKUserScript(source: "window.app = 1;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.isHidden = true
        web.load(URLRequest(url: URL(string: "https://a.sample.test/")!))
        let handle = try #require(fake.made.first)
        // Nothing is granted yet, so only the app's script runs.
        #expect(handle.userScripts.last?.start == ["window.app = 1;"])
        #expect(handle.userScripts.last?.end == [])

        context.setPermissionStatus(.grantedExplicitly, for: try WKWebExtension.MatchPattern(string: "https://*.sample.test/*"))
        let scripts = try #require(handle.userScripts.last)
        #expect(scripts.start.count == 3)
        #expect(scripts.start[0] == "window.app = 1;")
        #expect(scripts.start[1].contains("document.createElement('style')") && scripts.start[1].contains("body { color: red; }"))
        #expect(scripts.start[2].hasPrefix("if(") && scripts.start[2].contains("window.one = 1;\n;\nwindow.two = 2;"))
        #expect(scripts.start[2].contains(#"/^https:$/"#) && scripts.start[2].contains(#"/^(?:.*\.)?sample\.test$/i"#))
        #expect(scripts.start[2].contains(#"/^\/skip\/.*$/"#))
        // The late entry's host isn't granted, so it's there but its test fails in the page.
        #expect(scripts.end.count == 1 && scripts.end[0].contains("window.late = 3;"))

        try controller.unload(context)
        #expect(!context.isLoaded)
        #expect(handle.userScripts.last?.start == ["window.app = 1;"])
        #expect(throws: WKWebExtensionContext.Error(.notLoaded)) { try controller.unload(context) }
    }

    @Test func allURLsGrantInjectsScriptsOnRegisteredSchemes() async throws {
        let folder = try makeExtension(Self.manifest, files: Self.files)
        defer { try? FileManager.default.removeItem(at: folder) }
        let ext = try await WKWebExtension(resourceBaseURL: folder)
        let context = WKWebExtensionContext(for: ext)
        WKWebExtension.MatchPattern.registerCustomURLScheme("reader+test")
        context.setPermissionStatus(.grantedExplicitly, for: .allURLs())
        let script = try #require(context._contentScripts().start.first)
        #expect(script.contains(#"|reader\+test"#))
        context.setPermissionStatus(.unknown, for: WKWebExtension.MatchPattern.allURLs())
        #expect(context._contentScripts().start.isEmpty)
    }

    @Test func jsHelpersEscape() {
        #expect(_jsString("a\"b\\c\n</script>\u{2028}") == #""a\"b\\c\n\u003c/script>\u2028""#)
        #expect(_globMatches("/a*b", "/a/x/b") && !_globMatches("/a*b", "/a/x/c"))
        #expect(_globMatches("https://?.test/*", "https://x.test/y") && !_globMatches("/a?", "/a?b", question: false))
    }
}
}
