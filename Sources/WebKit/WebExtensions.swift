import Foundation
import UIKit

// Web extensions: an extension's manifest and resources, its match patterns and permissions, and its content
// scripts and style sheets, which the web views of a configuration with a `webExtensionController` run in the
// pages they match. Android's web view has no WebExtension runtime, so the rest of an extension (its background
// content, popups, options pages, the `browser.*` APIs, tabs and windows) is unavailable.

/// A web extension: its manifest and the files next to it.
@preconcurrency @MainActor open class WKWebExtension: NSObject, @unchecked Sendable {
    /// What an extension asks to use, by the manifest's permission names.
    public struct Permission: RawRepresentable, Hashable, Equatable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }

        nonisolated public static let activeTab = Permission("activeTab")
        nonisolated public static let alarms = Permission("alarms")
        nonisolated public static let clipboardWrite = Permission("clipboardWrite")
        nonisolated public static let contextMenus = Permission("contextMenus")
        nonisolated public static let cookies = Permission("cookies")
        nonisolated public static let declarativeNetRequest = Permission("declarativeNetRequest")
        nonisolated public static let declarativeNetRequestFeedback = Permission("declarativeNetRequestFeedback")
        nonisolated public static let declarativeNetRequestWithHostAccess = Permission("declarativeNetRequestWithHostAccess")
        nonisolated public static let menus = Permission("menus")
        nonisolated public static let nativeMessaging = Permission("nativeMessaging")
        nonisolated public static let scripting = Permission("scripting")
        nonisolated public static let storage = Permission("storage")
        nonisolated public static let tabs = Permission("tabs")
        nonisolated public static let unlimitedStorage = Permission("unlimitedStorage")
        nonisolated public static let webNavigation = Permission("webNavigation")
        nonisolated public static let webRequest = Permission("webRequest")

        static let known: Set<Permission> = [.activeTab, .alarms, .clipboardWrite, .contextMenus, .cookies, .declarativeNetRequest,
                                             .declarativeNetRequestFeedback, .declarativeNetRequestWithHostAccess, .menus,
                                             .nativeMessaging, .scripting, .storage, .tabs, .unlimitedStorage, .webNavigation,
                                             .webRequest]
    }

    /// The kinds of data an extension stores.
    public struct DataType: RawRepresentable, Hashable, Equatable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        nonisolated public static let local = DataType(rawValue: "local")
        nonisolated public static let session = DataType(rawValue: "session")
        nonisolated public static let synchronized = DataType(rawValue: "synchronized")
    }

    /// Why an extension couldn't be read, or what's wrong in its manifest.
    public struct Error: Swift.Error, Hashable, Sendable, CustomNSError {
        public enum Code: Int, Sendable, Hashable {
            case unknown = 1
            case resourceNotFound = 2
            case invalidResourceCodeSignature = 3
            case invalidManifest = 4
            case unsupportedManifestVersion = 5
            case invalidManifestEntry = 6
            case invalidDeclarativeNetRequestEntry = 7
            case invalidBackgroundPersistence = 8
            case invalidArchive = 9
        }

        public let code: Code
        private let _message: String?

        public init(_ code: Code, userInfo: [String: Any] = [:]) {
            self.code = code
            _message = userInfo[NSLocalizedDescriptionKey] as? String
        }

        public static var errorDomain: String { "WKWebExtensionErrorDomain" }
        public var errorCode: Int { code.rawValue }
        public var errorUserInfo: [String: Any] { _message.map { [NSLocalizedDescriptionKey: $0] } ?? [:] }
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
        public func hash(into hasher: inout Hasher) { hasher.combine(code) }

        public static var unknown: Code { .unknown }
        public static var resourceNotFound: Code { .resourceNotFound }
        public static var invalidResourceCodeSignature: Code { .invalidResourceCodeSignature }
        public static var invalidManifest: Code { .invalidManifest }
        public static var unsupportedManifestVersion: Code { .unsupportedManifestVersion }
        public static var invalidManifestEntry: Code { .invalidManifestEntry }
        public static var invalidDeclarativeNetRequestEntry: Code { .invalidDeclarativeNetRequestEntry }
        public static var invalidBackgroundPersistence: Code { .invalidBackgroundPersistence }
        public static var invalidArchive: Code { .invalidArchive }
    }

    nonisolated open class var errorDomain: String { Error.errorDomain }

    /// The parsed `manifest.json`.
    open private(set) var manifest: [String: Any]
    open private(set) var errors: [any Swift.Error] = []
    /// The folder the manifest is in.
    let _resourceBaseURL: URL
    private var _messages: [String: String] = [:]
    /// The manifest's content scripts and style sheets, in order.
    private(set) var _contentScripts: [_ContentScript] = []

    /// Reads the extension in `resourceBaseURL`, a folder with a `manifest.json`. Throws when there's no manifest
    /// or it isn't a JSON object; problems with its entries are in `errors`.
    public init(resourceBaseURL: URL) async throws {
        let base = resourceBaseURL.hasDirectoryPath ? resourceBaseURL : resourceBaseURL.appendingPathComponent("", isDirectory: true)
        _resourceBaseURL = base
        let data: Data
        do {
            data = try Data(contentsOf: base.appendingPathComponent("manifest.json"))
        } catch {
            throw Error(.resourceNotFound, userInfo: [NSLocalizedDescriptionKey: "The extension has no manifest.json in its resources."])
        }
        guard let object = try? JSONSerialization.jsonObject(with: data), let manifest = object as? [String: Any] else {
            throw Error(.invalidManifest, userInfo: [NSLocalizedDescriptionKey: "The manifest isn't a JSON object."])
        }
        self.manifest = manifest
        super.init()
        _messages = _loadMessages()
        _readEntries()
    }

    // MARK: Manifest values

    open var manifestVersion: Double { (manifest["manifest_version"] as? NSNumber)?.doubleValue ?? 0 }

    /// Whether the extension's manifest version is `manifestVersion` or newer.
    open func supportsManifestVersion(_ manifestVersion: Double) -> Bool {
        self.manifestVersion >= manifestVersion && self.manifestVersion >= 2 && self.manifestVersion <= 3
    }

    open var defaultLocale: Locale? { (manifest["default_locale"] as? String).map { Locale(identifier: $0) } }
    open var displayName: String? { _localizedString("name") }
    open var displayShortName: String? { _localizedString("short_name") ?? displayName }
    open var version: String? { _nonEmptyString(manifest["version"]) }
    open var displayVersion: String? { _nonEmptyString(manifest["version_name"]) ?? version }
    open var displayDescription: String? { _localizedString("description") }
    open var displayActionLabel: String? {
        _localize(_nonEmptyString(_actionEntry?["default_title"]))
    }

    open var hasBackgroundContent: Bool {
        guard let background = manifest["background"] as? [String: Any] else { return false }
        return background["page"] != nil || background["scripts"] != nil || background["service_worker"] != nil
    }

    open var hasPersistentBackgroundContent: Bool {
        hasBackgroundContent && ((manifest["background"] as? [String: Any])?["persistent"] as? Bool ?? false)
    }

    open var hasInjectedContent: Bool { !_contentScripts.isEmpty }
    open var hasOptionsPage: Bool { _optionsPagePath != nil }
    open var hasOverrideNewTabPage: Bool { _newTabPagePath != nil }
    /// Like iOS, an action counts as a command, the one that performs it.
    open var hasCommands: Bool { !((manifest["commands"] as? [String: Any]) ?? [:]).isEmpty || _actionEntry != nil }
    open var hasContentModificationRules: Bool {
        let rules = (manifest["declarative_net_request"] as? [String: Any])?["rule_resources"] as? [Any]
        return !(rules ?? []).isEmpty
    }

    open private(set) var requestedPermissions: Set<Permission> = []
    open private(set) var optionalPermissions: Set<Permission> = []
    open private(set) var requestedPermissionMatchPatterns: Set<MatchPattern> = []
    open private(set) var optionalPermissionMatchPatterns: Set<MatchPattern> = []
    /// The requested match patterns and those of the content scripts.
    open var allRequestedMatchPatterns: Set<MatchPattern> {
        requestedPermissionMatchPatterns.union(_contentScripts.flatMap(\.matches))
    }

    /// The manifest's icon closest to `size` (in points, at the screen's scale), nil when it has none or the file
    /// isn't an image.
    open func icon(for size: CGSize) -> UIImage? { _image(manifest["icons"], for: size) }

    /// The action's icon closest to `size`, else the extension's.
    open func actionIcon(for size: CGSize) -> UIImage? { _image(_actionEntry?["default_icon"], for: size) ?? icon(for: size) }

    var _optionsPagePath: String? {
        _nonEmptyString(manifest["options_page"]) ?? _nonEmptyString((manifest["options_ui"] as? [String: Any])?["page"])
    }

    var _newTabPagePath: String? {
        let overrides = (manifest["chrome_url_overrides"] ?? manifest["browser_url_overrides"]) as? [String: Any]
        return _nonEmptyString(overrides?["newtab"])
    }

    private var _actionEntry: [String: Any]? {
        (manifest["action"] ?? manifest["browser_action"] ?? manifest["page_action"]) as? [String: Any]
    }

    private func _nonEmptyString(_ value: Any?) -> String? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return string
    }

    private func _image(_ entry: Any?, for size: CGSize) -> UIImage? {
        if let path = entry as? String { return UIImage(contentsOfFile: _resourceBaseURL.appendingPathComponent(path).path) }
        guard let icons = entry as? [String: Any] else { return nil }
        let wanted = Int((max(size.width, size.height) * UIScreen.main.scale).rounded(.up))
        let sized = icons.compactMap { key, value -> (Int, String)? in
            guard let pixels = Int(key), let path = value as? String else { return nil }
            return (pixels, path)
        }.sorted { $0.0 < $1.0 }
        guard let best = sized.first(where: { $0.0 >= wanted }) ?? sized.last else { return nil }
        return UIImage(contentsOfFile: _resourceBaseURL.appendingPathComponent(best.1).path)
    }

    // MARK: Localization

    /// The messages of the user's language, over those of the default locale.
    private func _loadMessages() -> [String: String] {
        guard let fallback = manifest["default_locale"] as? String else { return [:] }
        var candidates: [String] = []
        for language in Locale.preferredLanguages {
            let identifier = language.replacingOccurrences(of: "-", with: "_")
            candidates.append(identifier)
            if let base = identifier.split(separator: "_").first { candidates.append(String(base)) }
        }
        candidates.append(fallback)
        var messages: [String: String] = [:]
        for locale in candidates.reversed() {
            let url = _resourceBaseURL.appendingPathComponent("_locales/\(locale)/messages.json")
            guard let data = try? Data(contentsOf: url),
                  let entries = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            for (key, value) in entries {
                guard let entry = value as? [String: Any], let message = entry["message"] as? String else { continue }
                messages[key.lowercased()] = _resolvePlaceholders(message, entry["placeholders"] as? [String: Any])
            }
        }
        return messages
    }

    /// Fills in a message's `$name$` placeholders; numbered ones (`$1`), filled by `getMessage`'s arguments, are
    /// left empty, as there are none here.
    private func _resolvePlaceholders(_ message: String, _ placeholders: [String: Any]?) -> String {
        var result = ""
        var index = message.startIndex
        while index < message.endIndex {
            let character = message[index]
            guard character == "$" else {
                result.append(character)
                index = message.index(after: index)
                continue
            }
            let next = message.index(after: index)
            if next < message.endIndex, message[next] == "$" {
                result.append("$")
                index = message.index(after: next)
            } else if next < message.endIndex, message[next].isNumber {
                index = message[next...].firstIndex { !$0.isNumber } ?? message.endIndex
            } else if let close = message[next...].firstIndex(of: "$") {
                let name = message[next..<close].lowercased()
                let entry = placeholders?.first { $0.key.lowercased() == name }?.value as? [String: Any]
                let content = (entry?["content"] as? String).map { _resolvePlaceholders($0, nil) } ?? ""
                result += content
                index = message.index(after: close)
            } else {
                result.append(character)
                index = next
            }
        }
        return result
    }

    private func _localizedString(_ key: String) -> String? { _localize(_nonEmptyString(manifest[key])) }

    /// Replaces the `__MSG_name__` references in `text` with the messages.
    func _localize(_ text: String?) -> String? {
        guard var text, text.contains("__MSG_") else { return text }
        while let start = text.range(of: "__MSG_"),
              let end = text.range(of: "__", range: start.upperBound..<text.endIndex) {
            let key = text[start.upperBound..<end.lowerBound].lowercased()
            text.replaceSubrange(start.lowerBound..<end.upperBound, with: _messages[key] ?? "")
        }
        return text
    }

    // MARK: Entries

    private func _entryError(_ message: String) -> Error {
        Error(.invalidManifestEntry, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func _readEntries() {
        for key in ["name", "version", "description"] where _nonEmptyString(manifest[key]) == nil {
            errors.append(_entryError("The manifest's `\(key)` entry is missing or empty."))
        }
        let modern = manifestVersion >= 3
        func split(_ values: Any?, patterns allowed: Bool) -> (Set<Permission>, Set<MatchPattern>) {
            var permissions: Set<Permission> = []
            var patterns: Set<MatchPattern> = []
            for case let name as String in (values as? [Any]) ?? [] {
                if Permission.known.contains(Permission(name)) {
                    permissions.insert(Permission(name))
                } else if allowed, let pattern = try? MatchPattern(string: name) {
                    patterns.insert(pattern)
                }
            }
            return (permissions, patterns)
        }
        func patterns(_ values: Any?, entry: String) -> Set<MatchPattern> {
            var result: Set<MatchPattern> = []
            for case let string as String in (values as? [Any]) ?? [] {
                if let pattern = try? MatchPattern(string: string) {
                    result.insert(pattern)
                } else {
                    errors.append(_entryError("The manifest's `\(entry)` entry has an invalid match pattern, \"\(string)\"."))
                }
            }
            return result
        }
        let requested = split(manifest["permissions"], patterns: !modern)
        let optional = split(manifest["optional_permissions"], patterns: !modern)
        requestedPermissions = requested.0
        optionalPermissions = optional.0
        requestedPermissionMatchPatterns = modern ? patterns(manifest["host_permissions"], entry: "host_permissions") : requested.1
        optionalPermissionMatchPatterns = modern ? patterns(manifest["optional_host_permissions"], entry: "optional_host_permissions") : optional.1

        for case let entry as [String: Any] in (manifest["content_scripts"] as? [Any]) ?? [] {
            let matches = patterns(entry["matches"], entry: "content_scripts")
            let js = ((entry["js"] as? [Any]) ?? []).compactMap { $0 as? String }
            let css = ((entry["css"] as? [Any]) ?? []).compactMap { $0 as? String }
            guard !matches.isEmpty, !js.isEmpty || !css.isEmpty else {
                errors.append(_entryError("A `content_scripts` entry needs match patterns and scripts or style sheets."))
                continue
            }
            let strings = { (key: String) in ((entry[key] as? [Any]) ?? []).compactMap { $0 as? String } }
            _contentScripts.append(_ContentScript(
                matches: Array(matches), excludeMatches: Array(patterns(entry["exclude_matches"], entry: "content_scripts")),
                includeGlobs: strings("include_globs"), excludeGlobs: strings("exclude_globs"), js: js, css: css,
                atStart: (entry["run_at"] as? String) == "document_start"))
        }
    }
}

/// A `content_scripts` entry of a manifest.
struct _ContentScript {
    var matches: [WKWebExtension.MatchPattern]
    var excludeMatches: [WKWebExtension.MatchPattern]
    var includeGlobs: [String]
    var excludeGlobs: [String]
    var js: [String]
    var css: [String]
    var atStart: Bool

    @MainActor func applies(to url: URL) -> Bool {
        let string = url.absoluteString
        return matches.contains { $0.matches(url) } && !excludeMatches.contains { $0.matches(url) }
            && (includeGlobs.isEmpty || includeGlobs.contains { _globMatches($0, string) })
            && !excludeGlobs.contains { _globMatches($0, string) }
    }
}

/// Whether `text` is `pattern`, where `*` stands for any run of characters and, when `question` is true, `?` for one.
func _globMatches(_ pattern: String, _ text: String, question: Bool = true) -> Bool {
    let p = Array(pattern.unicodeScalars), t = Array(text.unicodeScalars)
    var pi = 0, ti = 0, star = -1, mark = 0
    while ti < t.count {
        if pi < p.count, p[pi] == t[ti] || (question && p[pi] == "?") {
            pi += 1
            ti += 1
        } else if pi < p.count, p[pi] == "*" {
            star = pi
            mark = ti
            pi += 1
        } else if star >= 0 {
            pi = star + 1
            mark += 1
            ti = mark
        } else {
            return false
        }
    }
    while pi < p.count, p[pi] == "*" { pi += 1 }
    return pi == p.count
}

// MARK: - Match patterns

extension WKWebExtension {
    /// A web extension match pattern, like `https://*.example.com/*` or `<all_urls>`.
    @preconcurrency @MainActor open class MatchPattern: NSObject, NSSecureCoding, NSCopying, @unchecked Sendable {
        /// Why a string isn't a match pattern.
        public struct Error: Swift.Error, Hashable, Sendable, CustomNSError {
            public enum Code: Int, Sendable, Hashable {
                case unknown = 1
                case invalidScheme = 2
                case invalidHost = 3
                case invalidPath = 4
            }

            public let code: Code
            private let _message: String?

            public init(_ code: Code, userInfo: [String: Any] = [:]) {
                self.code = code
                _message = userInfo[NSLocalizedDescriptionKey] as? String
            }

            public static var errorDomain: String { "WKWebExtensionMatchPatternErrorDomain" }
            public var errorCode: Int { code.rawValue }
            public var errorUserInfo: [String: Any] { _message.map { [NSLocalizedDescriptionKey: $0] } ?? [:] }
            public static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
            public func hash(into hasher: inout Hasher) { hasher.combine(code) }

            public static var unknown: Code { .unknown }
            public static var invalidScheme: Code { .invalidScheme }
            public static var invalidHost: Code { .invalidHost }
            public static var invalidPath: Code { .invalidPath }
        }

        /// How `matches` compares.
        public struct Options: OptionSet, Sendable, Hashable {
            public var rawValue: UInt
            public init(rawValue: UInt) { self.rawValue = rawValue }
            public static let ignoreSchemes = Options(rawValue: 1 << 0)
            public static let ignorePaths = Options(rawValue: 1 << 1)
            public static let matchBidirectionally = Options(rawValue: 1 << 2)
        }

        nonisolated open class var errorDomain: String { Error.errorDomain }
        nonisolated open class var supportsSecureCoding: Bool { true }

        /// The pattern as written.
        nonisolated public let string: String
        /// Nil for `<all_urls>`.
        nonisolated public let scheme: String?
        nonisolated public let host: String?
        nonisolated public let path: String?

        nonisolated(unsafe) private static let _lock = NSLock()
        nonisolated(unsafe) private static var _customSchemes: Set<String> = []

        /// Lets patterns use `urlScheme`, and `<all_urls>` match it.
        open class func registerCustomURLScheme(_ urlScheme: String) {
            _lock.lock()
            _customSchemes.insert(urlScheme.lowercased())
            _lock.unlock()
        }

        nonisolated static var _registeredSchemes: Set<String> {
            _lock.lock()
            defer { _lock.unlock() }
            return _customSchemes
        }

        open class func allURLs() -> Self { try! self.init(string: "<all_urls>") }
        open class func allHostsAndSchemes() -> Self { try! self.init(string: "*://*/*") }

        public required convenience init(string: String) throws {
            let parts = try Self._parse(string)
            self.init(_string: string, scheme: parts?.scheme, host: parts?.host, path: parts?.path)
        }

        public convenience init(scheme: String, host: String, path: String) throws {
            guard path.hasPrefix("/") else {
                throw Error(.invalidPath, userInfo: [NSLocalizedDescriptionKey: "The path \"\(path)\" doesn't start with a slash."])
            }
            try self.init(string: "\(scheme)://\(host)\(path)")
        }

        private init(_string: String, scheme: String?, host: String?, path: String?) {
            string = _string
            self.scheme = scheme
            self.host = host
            self.path = path
            super.init()
        }

        public required convenience init?(coder: NSCoder) {
            guard let string = coder.decodeObject(forKey: "string") as? String else { return nil }
            do { try self.init(string: string) } catch { return nil }
        }

        nonisolated open func encode(with coder: NSCoder) { coder.encode(string, forKey: "string") }
        /// Patterns don't change, so a copy is the pattern itself.
        nonisolated open func copy(with zone: NSZone? = nil) -> Any { self }

        nonisolated private static func _parse(_ string: String) throws -> (scheme: String, host: String, path: String)? {
            if string == "<all_urls>" { return nil }
            func fail(_ code: Error.Code, _ why: String) -> Error {
                Error(code, userInfo: [NSLocalizedDescriptionKey: "\"\(string)\" isn't a match pattern: \(why)."])
            }
            guard let separator = string.range(of: "://") else { throw fail(.invalidScheme, "it has no scheme") }
            let scheme = String(string[..<separator.lowerBound])
            guard scheme == "*" || ["http", "https", "file", "ftp"].contains(scheme) || _registeredSchemes.contains(scheme) else {
                throw fail(.invalidScheme, "\"\(scheme)\" isn't a scheme patterns can use")
            }
            let rest = string[separator.upperBound...]
            guard let slash = rest.firstIndex(of: "/") else { throw fail(.invalidPath, "it has no path") }
            let host = String(rest[..<slash])
            let path = String(rest[slash...])
            let name = host.hasPrefix("*.") ? String(host.dropFirst(2)) : host
            let valid = host == "*" || (!name.contains("*") && !name.contains("/") && (name.hasPrefix("[") ? name.hasSuffix("]") : !name.contains(":")))
            guard valid, !(host.hasPrefix("*.") && name.isEmpty) else { throw fail(.invalidHost, "\"\(host)\" isn't a host patterns can use") }
            return (scheme, host, path)
        }

        open var matchesAllURLs: Bool { scheme == nil }
        open var matchesAllHosts: Bool { scheme == nil || host == "*" }

        open func matches(_ url: URL?) -> Bool { matches(url, options: []) }
        open func matches(_ pattern: MatchPattern?) -> Bool { matches(pattern, options: []) }

        /// Whether `url` is one of the pattern's. Like iOS, `<all_urls>` and the `*` scheme stand for http and https
        /// (and `<all_urls>` for the registered custom schemes too), and the path compared leaves out the query.
        open func matches(_ url: URL?, options: Options = []) -> Bool {
            guard let url, let urlScheme = url.scheme?.lowercased() else { return false }
            let web = urlScheme == "http" || urlScheme == "https"
            guard let scheme, let host, let path else { return web || Self._registeredSchemes.contains(urlScheme) }
            if !options.contains(.ignoreSchemes), !(scheme == "*" ? web : scheme == urlScheme) { return false }
            guard Self._host(host, covers: Self._bareHost(url)) else { return false }
            if options.contains(.ignorePaths) { return true }
            var urlPath = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? url.path
            if urlPath.isEmpty { urlPath = "/" }
            return _globMatches(path, urlPath, question: false)
        }

        /// Whether every URL `pattern` matches is one of this pattern's (or, with `.matchBidirectionally`, either
        /// way round).
        open func matches(_ pattern: MatchPattern?, options: Options = []) -> Bool {
            guard let pattern else { return false }
            if options.contains(.matchBidirectionally) {
                let oneWay = options.subtracting(.matchBidirectionally)
                return matches(pattern, options: oneWay) || pattern.matches(self, options: oneWay)
            }
            guard let scheme, let host, let path else { return true }
            guard let otherScheme = pattern.scheme, let otherHost = pattern.host, let otherPath = pattern.path else { return false }
            if !options.contains(.ignoreSchemes) {
                let covers = scheme == otherScheme || (scheme == "*" && (otherScheme == "http" || otherScheme == "https"))
                guard covers else { return false }
            }
            if host != "*" {
                guard otherHost != "*" else { return false }
                if otherHost.hasPrefix("*.") {
                    guard host.hasPrefix("*."), Self._host(host, covers: String(otherHost.dropFirst(2))) else { return false }
                } else if !Self._host(host, covers: otherHost.lowercased()) {
                    return false
                }
            }
            return options.contains(.ignorePaths) || _globMatches(path, otherPath, question: false)
        }

        /// The URL's host, lowercased, with an IPv6 address in brackets as patterns write it.
        nonisolated private static func _bareHost(_ url: URL) -> String {
            let host = (url.host ?? "").lowercased()
            return host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        }

        nonisolated private static func _host(_ host: String, covers other: String) -> Bool {
            if host == "*" { return true }
            let host = host.lowercased()
            if host.hasPrefix("*.") {
                let domain = String(host.dropFirst(2))
                return other == domain || other.hasSuffix("." + domain)
            }
            return host == other
        }

        nonisolated open override var description: String { string }
        nonisolated open override var hash: Int { string.hashValue }
        nonisolated open override func isEqual(_ object: Any?) -> Bool { (object as? MatchPattern)?.string == string }
    }
}

// MARK: - Contexts

/// An extension as one controller runs it: its base URL and the permissions the app has granted it.
@preconcurrency @MainActor open class WKWebExtensionContext: NSObject, @unchecked Sendable {
    /// Why a context couldn't be loaded or unloaded.
    public struct Error: Swift.Error, Hashable, Sendable, CustomNSError {
        public enum Code: Int, Sendable, Hashable {
            case unknown = 1
            case alreadyLoaded = 2
            case notLoaded = 3
            case baseURLAlreadyInUse = 4
            case noBackgroundContent = 5
            case backgroundContentFailedToLoad = 6
        }

        public let code: Code
        private let _message: String?

        public init(_ code: Code, userInfo: [String: Any] = [:]) {
            self.code = code
            _message = userInfo[NSLocalizedDescriptionKey] as? String
        }

        public static var errorDomain: String { "WKWebExtensionContextErrorDomain" }
        public var errorCode: Int { code.rawValue }
        public var errorUserInfo: [String: Any] { _message.map { [NSLocalizedDescriptionKey: $0] } ?? [:] }
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
        public func hash(into hasher: inout Hasher) { hasher.combine(code) }

        public static var unknown: Code { .unknown }
        public static var alreadyLoaded: Code { .alreadyLoaded }
        public static var notLoaded: Code { .notLoaded }
        public static var baseURLAlreadyInUse: Code { .baseURLAlreadyInUse }
        public static var noBackgroundContent: Code { .noBackgroundContent }
        public static var backgroundContentFailedToLoad: Code { .backgroundContentFailedToLoad }
    }

    /// The keys of the permission notifications' user info.
    public struct NotificationUserInfoKey: RawRepresentable, Hashable, Equatable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        nonisolated public static let matchPatterns = NotificationUserInfoKey("matchPatterns")
        nonisolated public static let permissions = NotificationUserInfoKey("permissions")
    }

    /// Where a permission or match pattern stands.
    public enum PermissionStatus: Int, Sendable, Hashable {
        case deniedExplicitly = -3
        case deniedImplicitly = -2
        case requestedImplicitly = -1
        case unknown = 0
        case requestedExplicitly = 1
        case grantedImplicitly = 2
        case grantedExplicitly = 3
    }

    nonisolated open class var errorDomain: String { Error.errorDomain }
    nonisolated open class var permissionsWereGrantedNotification: NSNotification.Name { .init("WKWebExtensionContextPermissionsWereGranted") }
    nonisolated open class var permissionsWereDeniedNotification: NSNotification.Name { .init("WKWebExtensionContextPermissionsWereDenied") }
    nonisolated open class var grantedPermissionsWereRemovedNotification: NSNotification.Name { .init("WKWebExtensionContextGrantedPermissionsWereRemoved") }
    nonisolated open class var deniedPermissionsWereRemovedNotification: NSNotification.Name { .init("WKWebExtensionContextDeniedPermissionsWereRemoved") }
    nonisolated open class var permissionMatchPatternsWereGrantedNotification: NSNotification.Name {
        .init("WKWebExtensionContextPermissionMatchPatternsWereGranted")
    }
    nonisolated open class var permissionMatchPatternsWereDeniedNotification: NSNotification.Name {
        .init("WKWebExtensionContextPermissionMatchPatternsWereDenied")
    }
    nonisolated open class var grantedPermissionMatchPatternsWereRemovedNotification: NSNotification.Name {
        .init("WKWebExtensionContextGrantedPermissionMatchPatternsWereRemoved")
    }
    nonisolated open class var deniedPermissionMatchPatternsWereRemovedNotification: NSNotification.Name {
        .init("WKWebExtensionContextDeniedPermissionMatchPatternsWereRemoved")
    }
    nonisolated open class var errorsDidUpdateNotification: NSNotification.Name { .init("WKWebExtensionContextErrorsDidUpdate") }

    public let webExtension: WKWebExtension
    /// The controller the context is loaded in, nil when it isn't.
    open internal(set) weak var webExtensionController: WKWebExtensionController?
    open var isLoaded: Bool { webExtensionController != nil }
    open var errors: [any Swift.Error] { webExtension.errors }

    /// The extension's URL, `webkit-extension://` and the unique identifier by default. Set it before loading.
    open var baseURL: URL {
        willSet { precondition(!isLoaded, "WebKit: a web extension context's baseURL can't change while it's loaded") }
    }

    open var uniqueIdentifier: String {
        willSet { precondition(!isLoaded, "WebKit: a web extension context's uniqueIdentifier can't change while it's loaded") }
    }

    open var isInspectable = false
    open var inspectionName: String?
    open var unsupportedAPIs: Set<String>! = []
    open var hasAccessToPrivateData = false
    open var hasRequestedOptionalAccessToAllHosts = false

    private var _grantedPermissions: [WKWebExtension.Permission: Date] = [:]
    private var _deniedPermissions: [WKWebExtension.Permission: Date] = [:]
    private var _grantedPatterns: [WKWebExtension.MatchPattern: Date] = [:]
    private var _deniedPatterns: [WKWebExtension.MatchPattern: Date] = [:]

    public init(for `extension`: WKWebExtension) {
        webExtension = `extension`
        let identifier = UUID().uuidString.lowercased()
        uniqueIdentifier = identifier
        baseURL = URL(string: "webkit-extension://\(identifier)/")!
        super.init()
    }

    open var webViewConfiguration: WKWebViewConfiguration? { webExtensionController?.configuration.webViewConfiguration }
    open var optionsPageURL: URL? { webExtension._optionsPagePath.map { baseURL.appendingPathComponent($0) } }
    open var overrideNewTabPageURL: URL? { webExtension._newTabPagePath.map { baseURL.appendingPathComponent($0) } }
    open var hasInjectedContent: Bool { webExtension.hasInjectedContent }
    open var hasContentModificationRules: Bool { webExtension.hasContentModificationRules }

    /// Whether the extension has content scripts or style sheets for `url`, granted or not.
    open func hasInjectedContent(for url: URL) -> Bool { webExtension._contentScripts.contains { $0.applies(to: url) } }

    // MARK: Granted and denied

    /// What the app granted, and until when.
    open var grantedPermissions: [WKWebExtension.Permission: Date] {
        get { _prune(); return _grantedPermissions }
        set {
            let old = _grantedPermissions
            _grantedPermissions = newValue
            _post(old, newValue, added: Self.permissionsWereGrantedNotification, removed: Self.grantedPermissionsWereRemovedNotification, key: .permissions)
        }
    }

    open var deniedPermissions: [WKWebExtension.Permission: Date] {
        get { _prune(); return _deniedPermissions }
        set {
            let old = _deniedPermissions
            _deniedPermissions = newValue
            _post(old, newValue, added: Self.permissionsWereDeniedNotification, removed: Self.deniedPermissionsWereRemovedNotification, key: .permissions)
        }
    }

    open var grantedPermissionMatchPatterns: [WKWebExtension.MatchPattern: Date] {
        get { _prune(); return _grantedPatterns }
        set {
            let old = _grantedPatterns
            _grantedPatterns = newValue
            _post(old, newValue, added: Self.permissionMatchPatternsWereGrantedNotification, removed: Self.grantedPermissionMatchPatternsWereRemovedNotification, key: .matchPatterns)
        }
    }

    open var deniedPermissionMatchPatterns: [WKWebExtension.MatchPattern: Date] {
        get { _prune(); return _deniedPatterns }
        set {
            let old = _deniedPatterns
            _deniedPatterns = newValue
            _post(old, newValue, added: Self.permissionMatchPatternsWereDeniedNotification, removed: Self.deniedPermissionMatchPatternsWereRemovedNotification, key: .matchPatterns)
        }
    }

    open var currentPermissions: Set<WKWebExtension.Permission> { Set(grantedPermissions.keys) }
    open var currentPermissionMatchPatterns: Set<WKWebExtension.MatchPattern> { Set(grantedPermissionMatchPatterns.keys) }
    open var hasAccessToAllURLs: Bool { currentPermissionMatchPatterns.contains { $0.matchesAllURLs } }
    open var hasAccessToAllHosts: Bool { currentPermissionMatchPatterns.contains { $0.matchesAllHosts } }

    /// Posts what changed from `old` to `entries`, and gives the web views the scripts as they now apply.
    private func _post<Key: Hashable>(_ old: [Key: Date], _ entries: [Key: Date], added: NSNotification.Name,
                                      removed: NSNotification.Name, key: NotificationUserInfoKey) {
        let gone = Set(old.keys).subtracting(entries.keys)
        let new = entries.filter { old[$0.key] != $0.value }.map(\.key)
        if !gone.isEmpty { NotificationCenter.default.post(name: removed, object: self, userInfo: [key.rawValue: gone]) }
        if !new.isEmpty { NotificationCenter.default.post(name: added, object: self, userInfo: [key.rawValue: Set(new)]) }
        webExtensionController?._contentChanged()
    }

    /// Drops the grants and denials that have expired, posting their removal.
    private func _prune() {
        let now = Date()
        func expired<Key>(_ entries: [Key: Date]) -> Bool { entries.values.contains { $0 <= now } }
        if expired(_grantedPermissions) { grantedPermissions = _grantedPermissions.filter { $0.value > now } }
        if expired(_deniedPermissions) { deniedPermissions = _deniedPermissions.filter { $0.value > now } }
        if expired(_grantedPatterns) { grantedPermissionMatchPatterns = _grantedPatterns.filter { $0.value > now } }
        if expired(_deniedPatterns) { deniedPermissionMatchPatterns = _deniedPatterns.filter { $0.value > now } }
    }

    // MARK: Status

    open func hasPermission(_ permission: WKWebExtension.Permission) -> Bool { permissionStatus(for: permission).rawValue >= 2 }
    open func hasAccess(to url: URL) -> Bool { permissionStatus(for: url).rawValue >= 2 }

    open func permissionStatus(for permission: WKWebExtension.Permission) -> PermissionStatus {
        if deniedPermissions[permission] != nil { return .deniedExplicitly }
        if grantedPermissions[permission] != nil { return .grantedExplicitly }
        return webExtension.requestedPermissions.contains(permission) ? .requestedExplicitly : .unknown
    }

    open func permissionStatus(for url: URL) -> PermissionStatus {
        if deniedPermissionMatchPatterns.keys.contains(where: { $0.matches(url) }) { return .deniedExplicitly }
        if grantedPermissionMatchPatterns.keys.contains(where: { $0.matches(url) }) { return .grantedExplicitly }
        return webExtension.allRequestedMatchPatterns.contains { $0.matches(url) } ? .requestedExplicitly : .unknown
    }

    open func permissionStatus(for pattern: WKWebExtension.MatchPattern) -> PermissionStatus {
        if deniedPermissionMatchPatterns.keys.contains(where: { $0.matches(pattern, options: .matchBidirectionally) }) { return .deniedExplicitly }
        if grantedPermissionMatchPatterns.keys.contains(where: { $0.matches(pattern) }) { return .grantedExplicitly }
        return webExtension.allRequestedMatchPatterns.contains { $0.matches(pattern, options: .matchBidirectionally) } ? .requestedExplicitly : .unknown
    }

    /// Grants or denies `permission` until `expirationDate` (for good when nil), or with `.unknown` forgets both. Like
    /// iOS, stops the app for any other status.
    open func setPermissionStatus(_ status: PermissionStatus, for permission: WKWebExtension.Permission, expirationDate: Date?) {
        Self._checkSettable(status)
        let until = expirationDate ?? .distantFuture
        switch status {
        case .grantedExplicitly:
            if _deniedPermissions[permission] != nil { deniedPermissions[permission] = nil }
            grantedPermissions[permission] = until
        case .deniedExplicitly:
            if _grantedPermissions[permission] != nil { grantedPermissions[permission] = nil }
            deniedPermissions[permission] = until
        default:
            if _grantedPermissions[permission] != nil { grantedPermissions[permission] = nil }
            if _deniedPermissions[permission] != nil { deniedPermissions[permission] = nil }
        }
    }

    open func setPermissionStatus(_ status: PermissionStatus, for pattern: WKWebExtension.MatchPattern, expirationDate: Date?) {
        Self._checkSettable(status)
        let until = expirationDate ?? .distantFuture
        switch status {
        case .grantedExplicitly:
            if _deniedPatterns[pattern] != nil { deniedPermissionMatchPatterns[pattern] = nil }
            grantedPermissionMatchPatterns[pattern] = until
        case .deniedExplicitly:
            if _grantedPatterns[pattern] != nil { grantedPermissionMatchPatterns[pattern] = nil }
            deniedPermissionMatchPatterns[pattern] = until
        default:
            if _grantedPatterns[pattern] != nil { grantedPermissionMatchPatterns[pattern] = nil }
            if _deniedPatterns[pattern] != nil { deniedPermissionMatchPatterns[pattern] = nil }
        }
    }

    /// Like iOS, grants or denies the URL's host and its subdomains, on any scheme.
    open func setPermissionStatus(_ status: PermissionStatus, for url: URL, expirationDate: Date?) {
        Self._checkSettable(status)
        guard let pattern = Self._pattern(for: url) else { return }
        setPermissionStatus(status, for: pattern, expirationDate: expirationDate)
    }

    open func setPermissionStatus(_ status: PermissionStatus, for permission: WKWebExtension.Permission) {
        setPermissionStatus(status, for: permission, expirationDate: nil)
    }

    open func setPermissionStatus(_ status: PermissionStatus, for pattern: WKWebExtension.MatchPattern) {
        setPermissionStatus(status, for: pattern, expirationDate: nil)
    }

    open func setPermissionStatus(_ status: PermissionStatus, for url: URL) {
        setPermissionStatus(status, for: url, expirationDate: nil)
    }

    private static func _checkSettable(_ status: PermissionStatus) {
        precondition(status == .grantedExplicitly || status == .deniedExplicitly || status == .unknown,
                     "WebKit: a permission status can only be set to grantedExplicitly, deniedExplicitly or unknown")
    }

    private static func _pattern(for url: URL) -> WKWebExtension.MatchPattern? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        let web = scheme == "http" || scheme == "https"
        let name = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        return try? WKWebExtension.MatchPattern(string: "\(web ? "*" : scheme)://*.\(name)/*")
    }

    // MARK: Content scripts

    /// The extension's content scripts and style sheets, each run only where its patterns match and the context
    /// has access (checked in the page, so grants that expire stop applying), split by when they run.
    func _contentScripts() -> (start: [String], end: [String]) {
        var start: [String] = [], end: [String] = []
        let granted = grantedPermissionMatchPatterns.map { ($0.key, $0.value) }
        guard !granted.isEmpty else { return ([], []) }
        let denied = Array(deniedPermissionMatchPatterns.keys)
        for entry in webExtension._contentScripts {
            let condition = Self._condition(entry, granted: granted, denied: denied)
            if !entry.css.isEmpty {
                let css = entry.css.compactMap { _resource($0) }.joined(separator: "\n")
                start.append("if(\(condition)){(function(){var s=document.createElement('style');s.textContent=\(_jsString(css));"
                             + "var a=function(){(document.head||document.documentElement).appendChild(s);};"
                             + "if(document.documentElement)a();else document.addEventListener('DOMContentLoaded',a);})();}")
            }
            if !entry.js.isEmpty {
                let code = entry.js.compactMap { _resource($0) }.joined(separator: "\n;\n")
                let script = "if(\(condition)){\n\(code)\n}"
                if entry.atStart { start.append(script) } else { end.append(script) }
            }
        }
        return (start, end)
    }

    private func _resource(_ path: String) -> String? {
        try? String(contentsOf: webExtension._resourceBaseURL.appendingPathComponent(path), encoding: .utf8)
    }

    /// The JavaScript test of `location` for an entry.
    private static func _condition(_ entry: _ContentScript, granted: [(WKWebExtension.MatchPattern, Date)],
                                   denied: [WKWebExtension.MatchPattern]) -> String {
        let test = "(function(p){var l=location;return p[0].test(l.protocol)&&p[1].test(l.hostname)&&p[2].test(l.pathname);})"
        let any = { (patterns: [WKWebExtension.MatchPattern]) in
            patterns.isEmpty ? "false" : "[" + patterns.map(_jsPattern).joined(separator: ",") + "].some(\(test))"
        }
        let grants = granted.map { pattern, until -> String in
            let deadline = until == .distantFuture ? "" : "Date.now()<\(Int64(until.timeIntervalSince1970 * 1000))&&"
            return "(\(deadline)\(test)(\(_jsPattern(pattern))))"
        }.joined(separator: "||")
        var parts = [any(entry.matches), "!" + any(entry.excludeMatches), "(\(grants))", "!" + any(denied)]
        let globs = { (globs: [String]) in "[" + globs.map { "/^" + _jsRegex($0, glob: true) + "$/" }.joined(separator: ",") + "].some(function(g){return g.test(location.href);})" }
        if !entry.includeGlobs.isEmpty { parts.append(globs(entry.includeGlobs)) }
        if !entry.excludeGlobs.isEmpty { parts.append("!" + globs(entry.excludeGlobs)) }
        return parts.joined(separator: "&&")
    }

    /// A pattern as three regular expressions, for `location.protocol`, `hostname` and `pathname`.
    private static func _jsPattern(_ pattern: WKWebExtension.MatchPattern) -> String {
        guard let scheme = pattern.scheme, let host = pattern.host, let path = pattern.path else {
            let custom = WKWebExtension.MatchPattern._registeredSchemes.sorted().map { "|" + _jsRegex($0, glob: false) }.joined()
            return "[/^(https?\(custom)):$/,/(?:)/,/(?:)/]"
        }
        let schemeRegex = scheme == "*" ? "https?" : _jsRegex(scheme, glob: false)
        let hostRegex: String
        if host == "*" {
            hostRegex = ".*"
        } else if host.hasPrefix("*.") {
            hostRegex = "(?:.*\\.)?" + _jsRegex(String(host.dropFirst(2)), glob: false)
        } else {
            hostRegex = _jsRegex(host, glob: false)
        }
        let pathRegex = _jsRegex(path, glob: true, question: false)
        return "[/^\(schemeRegex):$/,/^\(hostRegex)$/i,/^\(pathRegex)$/]"
    }
}

/// `text` escaped for a JavaScript regular expression literal; with `glob`, `*` (and `?` when `question`) as
/// wildcards.
private func _jsRegex(_ text: String, glob: Bool, question: Bool = true) -> String {
    var result = ""
    for character in text {
        switch character {
        case "*" where glob: result += ".*"
        case "?" where glob && question: result += "."
        case "\\", "^", "$", ".", "|", "?", "*", "+", "(", ")", "[", "]", "{", "}", "/": result += "\\\(character)"
        case "\n": result += "\\n"
        case "\r": result += "\\r"
        default: result.append(character)
        }
    }
    return result
}

/// `text` as a JavaScript string literal.
func _jsString(_ text: String) -> String {
    var result = "\""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\"": result += "\\\""
        case "\\": result += "\\\\"
        case "\n": result += "\\n"
        case "\r": result += "\\r"
        case "\u{2028}": result += "\\u2028"
        case "\u{2029}": result += "\\u2029"
        case "<": result += "\\u003c"
        default:
            if scalar.value < 0x20 { result += String(format: "\\u%04x", scalar.value) } else { result.unicodeScalars.append(scalar) }
        }
    }
    return result + "\""
}

// MARK: - Controllers

/// Runs extension contexts for the web views whose configuration has it as `webExtensionController`.
@preconcurrency @MainActor open class WKWebExtensionController: NSObject, @unchecked Sendable {
    /// What a controller is made with.
    @preconcurrency @MainActor open class Configuration: NSObject, NSSecureCoding, NSCopying, @unchecked Sendable {
        nonisolated public let identifier: UUID?
        nonisolated public let isPersistent: Bool
        /// The configuration of the web views for the extensions' own pages, which Android can't show.
        open var webViewConfiguration: WKWebViewConfiguration! = WKWebViewConfiguration()
        open var defaultWebsiteDataStore: WKWebsiteDataStore! = .default()

        nonisolated open class var supportsSecureCoding: Bool { true }

        private init(identifier: UUID?, isPersistent: Bool) {
            self.identifier = identifier
            self.isPersistent = isPersistent
            super.init()
        }

        open class func `default`() -> Configuration { Configuration(identifier: nil, isPersistent: true) }
        open class func nonPersistent() -> Configuration { Configuration(identifier: nil, isPersistent: false) }

        public convenience init(identifier: UUID) { self.init(identifier: identifier, isPersistent: true) }

        public required convenience init?(coder: NSCoder) {
            let identifier = (coder.decodeObject(forKey: "identifier") as? String).flatMap(UUID.init(uuidString:))
            self.init(identifier: identifier, isPersistent: coder.decodeBool(forKey: "persistent"))
        }

        nonisolated open func encode(with coder: NSCoder) {
            if let identifier { coder.encode(identifier.uuidString, forKey: "identifier") }
            coder.encode(isPersistent, forKey: "persistent")
        }

        nonisolated open func copy(with zone: NSZone? = nil) -> Any {
            MainActor.assumeIsolated {
                let copy = Configuration(identifier: identifier, isPersistent: isPersistent)
                copy.webViewConfiguration = webViewConfiguration
                copy.defaultWebsiteDataStore = defaultWebsiteDataStore
                return copy
            }
        }
    }

    nonisolated open class var allExtensionDataTypes: Set<WKWebExtension.DataType> { [.local, .session, .synchronized] }

    private let _configuration: Configuration
    /// A copy of the configuration the controller was made with.
    open var configuration: Configuration { _configuration.copy() as! Configuration }
    /// The loaded contexts, in the order they were loaded.
    private var _loaded: [WKWebExtensionContext] = []
    open var extensionContexts: Set<WKWebExtensionContext> { Set(_loaded) }
    open var extensions: Set<WKWebExtension> { Set(extensionContexts.map(\.webExtension)) }
    private var _webViewConfigurations: [_WeakConfiguration] = []

    public init(configuration: Configuration) {
        _configuration = configuration.copy() as! Configuration
        super.init()
    }

    public override convenience init() { self.init(configuration: .default()) }

    /// Starts running `extensionContext`: its content scripts and style sheets reach the pages the web views load
    /// next.
    open func load(_ extensionContext: WKWebExtensionContext) throws {
        guard !extensionContext.isLoaded else {
            throw WKWebExtensionContext.Error(.alreadyLoaded, userInfo: [NSLocalizedDescriptionKey: "The extension context is loaded already."])
        }
        guard !_loaded.contains(where: { $0.baseURL == extensionContext.baseURL }) else {
            throw WKWebExtensionContext.Error(.baseURLAlreadyInUse,
                                              userInfo: [NSLocalizedDescriptionKey: "Another loaded extension context has the same base URL."])
        }
        extensionContext.webExtensionController = self
        _loaded.append(extensionContext)
        _contentChanged()
    }

    open func unload(_ extensionContext: WKWebExtensionContext) throws {
        guard _loaded.contains(where: { $0 === extensionContext }) else {
            throw WKWebExtensionContext.Error(.notLoaded, userInfo: [NSLocalizedDescriptionKey: "The extension context isn't loaded."])
        }
        _loaded.removeAll { $0 === extensionContext }
        extensionContext.webExtensionController = nil
        _contentChanged()
    }

    open func extensionContext(for `extension`: WKWebExtension) -> WKWebExtensionContext? {
        _loaded.first { $0.webExtension === `extension` }
    }

    /// The context whose base URL `URL` is under.
    open func extensionContext(for URL: URL) -> WKWebExtensionContext? {
        _loaded.first { $0.baseURL.scheme == URL.scheme && $0.baseURL.host?.lowercased() == URL.host?.lowercased() }
    }

    /// The content scripts of the loaded contexts, in the order they were loaded.
    func _contentScripts() -> (start: [String], end: [String]) {
        var start: [String] = [], end: [String] = []
        for context in _loaded {
            let scripts = context._contentScripts()
            start += scripts.start
            end += scripts.end
        }
        return (start, end)
    }

    func _attach(_ configuration: WKWebViewConfiguration) {
        _webViewConfigurations.removeAll { $0.configuration == nil || $0.configuration === configuration }
        _webViewConfigurations.append(_WeakConfiguration(configuration: configuration))
    }

    func _detach(_ configuration: WKWebViewConfiguration) {
        _webViewConfigurations.removeAll { $0.configuration == nil || $0.configuration === configuration }
    }

    /// Gives the web views the scripts as they now are.
    func _contentChanged() {
        _webViewConfigurations.removeAll { $0.configuration == nil }
        for entry in _webViewConfigurations { entry.configuration?.userContentController._changed() }
    }
}

private struct _WeakConfiguration {
    weak var configuration: WKWebViewConfiguration?
}
