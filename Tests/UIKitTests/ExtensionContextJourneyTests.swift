import Foundation
import Rasterizer
import Testing
import UIKitPlatform
import UIKit
import WebKit

extension SharedStateTests {
@MainActor @Suite struct ExtensionContextJourneyTests {
    private typealias Pattern = WKWebExtension.MatchPattern
    private typealias Context = WKWebExtensionContext
    private typealias Configuration = WKWebExtensionController.Configuration

    private let manifest = """
    {
        "manifest_version": 3, "name": "Reader", "version": "1.0", "description": "Page headings",
        "default_locale": "en",
        "permissions": ["storage"],
        "host_permissions": ["https://*.reader.test/*"],
        "icons": {"16": "small.png", "128": "large.png"},
        "action": {"default_icon": "missing.png"},
        "background": {"scripts": ["background.js"], "persistent": true},
        "chrome_url_overrides": {"newtab": "start.html"},
        "content_scripts": [{"matches": ["https://*.reader.test/articles/*"], "css": ["heading.css"]}],
        "declarative_net_request": {"rule_resources": [{"id": "rules", "enabled": true, "path": "rules.json"}]}
    }
    """

    private func makeFolder(_ contents: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try contents.write(to: root.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return root
    }

    private func restore<T: NSSecureCoding>(_ value: T) throws -> T {
        let encoder = NSKeyedArchiver(requiringSecureCoding: true)
        value.encode(with: encoder)
        encoder.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
        defer { decoder.finishDecoding() }
        // Both types decode their own string fields through NSCoder.decodeObject(forKey:).
        decoder.requiresSecureCoding = false
        return try #require(T(coder: decoder))
    }

    @Test func restoredConfigurationDrivesTheLoadedContextsPagesAndIcons() async throws {
        let root = try makeFolder(manifest)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data([16]).write(to: root.appendingPathComponent("small.png"))
        try Data([128]).write(to: root.appendingPathComponent("large.png"))
        try "h1 { color: navy }".write(to: root.appendingPathComponent("heading.css"), atomically: true, encoding: .utf8)
        let saved = Platforms.current
        let platform = HeadlessPlatform()
        platform.imageDecoder = { bytes in
            guard bytes.count == 1, let side = bytes.first else { return nil }
            return Bitmap(width: Int(side), height: Int(side))
        }
        Platforms.current = platform
        defer { Platforms.current = saved }
        let reader = try await WKWebExtension(resourceBaseURL: root)
        #expect(reader.defaultLocale?.identifier == "en")
        #expect(reader.hasPersistentBackgroundContent)
        #expect(reader.icon(for: .zero)?.cgImage?.width == 16)
        #expect(reader.actionIcon(for: CGSize(width: 256, height: 256))?.cgImage?.width == 128)
        let context = Context(for: reader)
        #expect(context.webViewConfiguration == nil)
        #expect(context.errors.isEmpty)
        #expect(context.hasInjectedContent && context.hasContentModificationRules)
        #expect(context.permissionStatus(for: WKWebExtension.Permission(rawValue: "storage")) == .requestedExplicitly)
        #expect(Configuration.supportsSecureCoding)
        let id = UUID()
        let restored = try restore(Configuration(identifier: id))
        #expect(restored.identifier == id && restored.isPersistent)
        let controller = WKWebExtensionController(configuration: restored)
        try controller.load(context)
        #expect(controller.configuration.identifier == id)
        #expect(context.webViewConfiguration === restored.webViewConfiguration)
        let start = try #require(context.overrideNewTabPageURL)
        #expect(start == context.baseURL.appendingPathComponent("start.html"))
        #expect(controller.extensionContext(for: start) === context)
        let types = ["local", "session", "synchronized"].map { WKWebExtension.DataType(rawValue: $0) }
        #expect(WKWebExtensionController.allExtensionDataTypes == Set(types))
        try controller.unload(context)
        #expect(context.webViewConfiguration == nil)
        #expect(controller.extensionContext(for: start) == nil)
    }

    @Test func restoredPatternsControlAccessAndDenialsNotifyOnce() async throws {
        let root = try makeFolder(manifest)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = try await WKWebExtension(resourceBaseURL: root)
        let context = Context(for: reader)
        let path = "https://private.reader.test/articles/*"
        let original = try Pattern(string: path)
        #expect(Pattern.supportsSecureCoding)
        let restored = try restore(original)
        #expect(restored.string == path)
        #expect(restored.copy(with: nil) as? Pattern === restored)
        #expect(restored == original)
        let privateURL = try #require(URL(string: "https://private.reader.test/articles/2"))
        let publicURL = try #require(URL(string: "https://public.reader.test/articles/1"))
        #expect(restored.matches(privateURL) && !restored.matches(publicURL))
        #expect(context.permissionStatus(for: restored) == .requestedExplicitly)
        #expect(!context.hasAccessToAllURLs)
        context.grantedPermissionMatchPatterns = [Pattern.allURLs(): .distantFuture]
        #expect(context.hasAccessToAllURLs)
        #expect(context.permissionStatus(for: restored) == .grantedExplicitly)
        let denied = Context.permissionMatchPatternsWereDeniedNotification
        let removed = Context.deniedPermissionMatchPatternsWereRemovedNotification
        let key = Context.NotificationUserInfoKey(rawValue: "matchPatterns")
        #expect(key == .matchPatterns)
        let events = Box<[Notification.Name]>([])
        let token = NotificationCenter.default.addObserver(forName: nil, object: context, queue: nil) { notification in
            if notification.name == Context.errorsDidUpdateNotification {
                Issue.record("Permission changes must not change manifest errors")
            }
            if notification.name == denied || notification.name == removed {
                let patterns = notification.userInfo?[key.rawValue] as? Set<Pattern>
                #expect(patterns == [original])
                events.value.append(notification.name)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        context.deniedPermissionMatchPatterns = [restored: .distantFuture]
        context.deniedPermissionMatchPatterns = [restored: .distantFuture]
        #expect(context.permissionStatus(for: original) == .deniedExplicitly)
        #expect(!context.hasAccess(to: privateURL))
        #expect(context.hasAccess(to: publicURL))
        context.deniedPermissionMatchPatterns = [:]
        #expect(context.hasAccess(to: privateURL))
        #expect(events.value == [denied, removed])
    }

    @Test func loadFailuresKeepTheFirstContextRegisteredUntilUnload() async throws {
        let root = try makeFolder(manifest)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = try await WKWebExtension(resourceBaseURL: root)
        let first = Context(for: reader)
        let second = Context(for: reader)
        second.baseURL = first.baseURL
        let controller = WKWebExtensionController(configuration: .nonPersistent())
        try controller.load(first)
        let operations: [(Context.Error.Code, () throws -> Void)] = [
            (Context.Error.alreadyLoaded, { try controller.load(first) }),
            (Context.Error.baseURLAlreadyInUse, { try controller.load(second) }),
            (Context.Error.notLoaded, { try controller.unload(second) })
        ]
        var failures: Set<Context.Error> = []
        for (expected, perform) in operations {
            do {
                try perform()
                Issue.record("Expected a context lifecycle error")
            } catch let error as Context.Error {
                let bridged = error as NSError
                #expect(bridged.domain == Context.errorDomain)
                #expect(bridged.code == expected.rawValue)
                #expect(bridged.userInfo[NSLocalizedDescriptionKey] as? String != nil)
                failures.insert(error)
                #expect(failures.contains(Context.Error(expected)))
            }
            #expect(controller.extensionContext(for: reader) === first)
        }
        #expect(failures.count == 3)
        let remaining = [Context.Error.unknown, Context.Error.noBackgroundContent, Context.Error.backgroundContentFailedToLoad]
        #expect(remaining.allSatisfy { !failures.contains(Context.Error($0)) })
        try controller.unload(first)
        try controller.load(second)
        #expect(controller.extensionContext(for: reader) === second)
        try controller.unload(second)
    }

    @Test func malformedPatternsAreRejectedWithoutDroppingValidManifestEntries() async throws {
        let cases: [(String, Pattern.Error.Code)] = [
            ("unknown-scheme://site.test/*", Pattern.Error.invalidScheme),
            ("https://a.*.test/*", Pattern.Error.invalidHost),
            ("https://site.test", Pattern.Error.invalidPath)
        ]
        var errors: Set<Pattern.Error> = []
        for (input, expected) in cases {
            do {
                _ = try Pattern(string: input)
                Issue.record("Expected a pattern syntax error")
            } catch let error as Pattern.Error {
                #expect(error == Pattern.Error(expected))
                #expect((error as NSError).domain == Pattern.errorDomain)
                errors.insert(error)
            }
        }
        #expect(errors.count == 3 && !errors.contains(Pattern.Error(Pattern.Error.unknown)))
        let root = try makeFolder("""
        {"manifest_version": 3, "name": "Sample", "version": "1", "description": "Layout",
         "host_permissions": ["https://site.test", "https://site.test/news/*"]}
        """)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = try await WKWebExtension(resourceBaseURL: root)
        let context = Context(for: reader)
        #expect(context.errors.count == 1)
        let error = try #require(context.errors.first as? WKWebExtension.Error)
        #expect(error.code == WKWebExtension.Error.invalidManifestEntry)
        #expect(context.permissionStatus(for: try Pattern(string: "https://site.test/news/item")) == .requestedExplicitly)
        typealias Failure = WKWebExtension.Error
        let codes = [Failure.unknown, Failure.resourceNotFound, Failure.invalidResourceCodeSignature,
                     Failure.invalidManifest, Failure.unsupportedManifestVersion, Failure.invalidManifestEntry,
                     Failure.invalidDeclarativeNetRequestEntry, Failure.invalidBackgroundPersistence, Failure.invalidArchive]
        let catalog = Set(codes.map { Failure($0) })
        #expect(catalog.count == 9 && catalog.contains(error))
        #expect(catalog.allSatisfy { ($0 as NSError).domain == WKWebExtension.errorDomain })
    }
}
}
