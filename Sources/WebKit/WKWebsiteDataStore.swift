import Foundation
import FoundationNetworking
@_spi(AndroidKit) import UIKit
import UIKitPlatform
import Network

// Site data: cookies, storage and the cache, which every web view of an Android app shares (CookieManager,
// WebStorage and WebView's cache, through WebViewBridge).

/// Where a web view keeps cookies and other site data. Android's web views share one store per app, so the
/// default data store is that one.
@preconcurrency @MainActor open class WKWebsiteDataStore: NSObject {
    open private(set) var isPersistent: Bool

    init(persistent: Bool) {
        isPersistent = persistent
        super.init()
    }

    private static let _default = WKWebsiteDataStore(persistent: true)

    open class func `default`() -> WKWebsiteDataStore { _default }

    @available(Android, unavailable, message: "Not available on Android: an app's web views share one persistent data store")
    open class func nonPersistent() -> WKWebsiteDataStore { WKWebsiteDataStore(persistent: false) }

    // MARK: Stores by identifier

    /// The identifier of a store made with `init(forIdentifier:)`: nil, as the default store has none and Android
    /// makes no other.
    public var identifier: UUID? { nil }

    /// The identifiers of the stores made with `init(forIdentifier:)`: none, as `android.webkit` keeps one data
    /// directory per process. Calls back on the main queue.
    public class func fetchAllDataStoreIdentifiers(_ completionHandler: @escaping @MainActor @Sendable ([UUID]) -> Void) {
        DispatchQueue.main.async { completionHandler([]) }
    }

    /// None (see `fetchAllDataStoreIdentifiers`).
    public class var allDataStoreIdentifiers: [UUID] {
        get async { [] }
    }

    /// Removes the store with this identifier. There's never one on Android, so there's nothing to remove and the
    /// completion gets nil, on the main queue, as on iOS for an identifier no store has.
    public class func remove(forIdentifier identifier: UUID, completionHandler: @escaping @MainActor @Sendable ((any Error)?) -> Void) {
        DispatchQueue.main.async { completionHandler(nil) }
    }

    public class func remove(forIdentifier identifier: UUID) async throws {}

    /// The proxies the store's web views connect through. `android.webkit` has no proxy setting for an app's web
    /// views (`ProxyController` is in the AndroidX WebKit library), so this can't be honored.
    @available(Android, unavailable, message: "Not available on Android: android.webkit has no proxy setting for an app's web views (ProxyController is in the AndroidX WebKit library)")
    public var proxyConfigurations: [ProxyConfiguration] {
        get { _proxyConfigurations }
        set { _proxyConfigurations = newValue }
    }

    private var _proxyConfigurations: [ProxyConfiguration] = []

    /// The store's cookies: the cookies of every web view of the app.
    open var httpCookieStore: WKHTTPCookieStore { WKHTTPCookieStore.shared }

    /// Every site data type there is.
    open class func allWebsiteDataTypes() -> Set<String> {
        [WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeCookies,
         WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeWebSQLDatabases,
         WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeServiceWorkerRegistrations, WKWebsiteDataTypeFileSystem,
         WKWebsiteDataTypeSearchFieldRecentSearches, WKWebsiteDataTypeMediaKeys, WKWebsiteDataTypeHashSalt,
         WKWebsiteDataTypeScreenTime]
    }

    static let _cacheTypes: Set<String> = [WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
    static let _storageTypes: Set<String> = [
        WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeWebSQLDatabases,
        WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeServiceWorkerRegistrations, WKWebsiteDataTypeFileSystem,
    ]

    /// A record per site with cookies, when `dataTypes` has cookies. Android lists no other site data by site.
    open func fetchDataRecords(ofTypes dataTypes: Set<String>, completionHandler: @escaping @MainActor @Sendable ([WKWebsiteDataRecord]) -> Void) {
        var records: [WKWebsiteDataRecord] = []
        if dataTypes.contains(WKWebsiteDataTypeCookies) {
            var hosts: [String] = []
            for cookie in WKHTTPCookieStore.shared._allCookies() {
                let host = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
                if !hosts.contains(host) { hosts.append(host) }
            }
            records = hosts.map { WKWebsiteDataRecord(displayName: $0, dataTypes: [WKWebsiteDataTypeCookies]) }
        }
        DispatchQueue.main.async { completionHandler(records) }
    }

    open func dataRecords(ofTypes dataTypes: Set<String>) async -> [WKWebsiteDataRecord] {
        await withCheckedContinuation { continuation in
            fetchDataRecords(ofTypes: dataTypes) { records in
                nonisolated(unsafe) let records = records
                continuation.resume(returning: records)
            }
        }
    }

    /// Removes the data of these types of the records' sites. The cache isn't kept by site on Android, so asking
    /// for a cache type empties all of it.
    open func removeData(ofTypes dataTypes: Set<String>, for dataRecords: [WKWebsiteDataRecord],
                         completionHandler: @escaping @MainActor @Sendable () -> Void) {
        let service = WKHTTPCookieStore.shared._service
        for record in dataRecords {
            if dataTypes.contains(WKWebsiteDataTypeCookies) {
                WKHTTPCookieStore.shared._deleteCookies(ofHost: record.displayName)
            }
            if !dataTypes.isDisjoint(with: Self._storageTypes) {
                service.removeWebStorage(origin: "https://" + record.displayName)
                service.removeWebStorage(origin: "http://" + record.displayName)
            }
        }
        if !dataTypes.isDisjoint(with: Self._cacheTypes), !dataRecords.isEmpty { service.clearCache() }
        DispatchQueue.main.async { completionHandler() }
    }

    open func removeData(ofTypes dataTypes: Set<String>, for dataRecords: [WKWebsiteDataRecord]) async {
        await withCheckedContinuation { continuation in
            removeData(ofTypes: dataTypes, for: dataRecords) { continuation.resume() }
        }
    }

    /// Removes the data of these types. Android doesn't date site data, so everything of these types goes,
    /// whatever `date` is.
    open func removeData(ofTypes dataTypes: Set<String>, modifiedSince date: Date, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        let service = WKHTTPCookieStore.shared._service
        if dataTypes.contains(WKWebsiteDataTypeCookies) { WKHTTPCookieStore.shared._removeAll() }
        if !dataTypes.isDisjoint(with: Self._storageTypes) { service.removeWebStorage(origin: nil) }
        if !dataTypes.isDisjoint(with: Self._cacheTypes) { service.clearCache() }
        DispatchQueue.main.async { completionHandler() }
    }

    open func removeData(ofTypes dataTypes: Set<String>, modifiedSince date: Date) async {
        await withCheckedContinuation { continuation in
            removeData(ofTypes: dataTypes, modifiedSince: date) { continuation.resume() }
        }
    }
}

/// The site data of one site.
@preconcurrency @MainActor open class WKWebsiteDataRecord: NSObject {
    /// The site's host.
    open private(set) var displayName: String
    open private(set) var dataTypes: Set<String>

    init(displayName: String, dataTypes: Set<String>) {
        self.displayName = displayName
        self.dataTypes = dataTypes
        super.init()
    }
}

/// Hears of changes to a cookie store.
@MainActor public protocol WKHTTPCookieStoreObserver: NSObjectProtocol {
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore)
}

extension WKHTTPCookieStoreObserver {
    public func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {}
}

/// The cookies of the app's web views (Android's `CookieManager`).
///
/// Android reports a URL's cookies as names and values only, so a cookie read back has the URL's host as its
/// domain and "/" as its path, unless the app set it through this store (then it's the cookie the app set, while
/// the web views still send it). `allCookies()` lists the cookies of the sites the app's web views have loaded
/// and of the cookies set here. Observers hear of the changes made through the store, not of cookies pages set.
@preconcurrency @MainActor open class WKHTTPCookieStore: NSObject {
    /// Whether the web views keep the cookies sites set.
    public enum CookiePolicy: Int, Sendable {
        case allow = 0
        case disallow = 1
    }

    static let shared = WKHTTPCookieStore()

    private var observers: [_WeakObserver] = []
    /// The cookies set through the store, by domain, path and name.
    private var set: [String: HTTPCookie] = [:]
    /// The sites ("https://host") the app's web views loaded, or the app set cookies for.
    private var sites: [String] = []
    /// Without the platform's (no Java helper, or not on Android): cookies kept in memory.
    private lazy var memory = _MemoryCookies()

    override init() { super.init() }

    var _service: any WebSiteDataService {
        WebSiteDataServiceOverride.service ?? (_WebViewPlacement.service as? any WebSiteDataService) ?? memory
    }

    // MARK: Reading

    open func getAllCookies(_ completionHandler: @escaping @MainActor @Sendable ([HTTPCookie]) -> Void) {
        let cookies = _allCookies()
        DispatchQueue.main.async { completionHandler(cookies) }
    }

    open func allCookies() async -> [HTTPCookie] {
        let cookies = _allCookies()
        await Task.yield()
        return cookies
    }

    /// The cookies the web views would send to `url`.
    open func getCookies(for url: URL, completionHandler: @escaping @MainActor @Sendable ([HTTPCookie]) -> Void) {
        let cookies = _cookies(for: url)
        DispatchQueue.main.async { completionHandler(cookies) }
    }

    open func cookies(for url: URL) async -> [HTTPCookie] {
        let cookies = _cookies(for: url)
        await Task.yield()
        return cookies
    }

    func _cookies(for url: URL) -> [HTTPCookie] {
        guard let host = url.host?.lowercased() else { return [] }
        let header = _service.cookies(for: url.absoluteString) ?? ""
        return Self.pairs(header).map { name, value in
            if let known = set.values.first(where: { $0.name == name && $0.value == value && Self.matches($0, host: host, path: url.path) }) {
                return known
            }
            return HTTPCookie(properties: [.name: name, .value: value, .domain: host, .path: "/"])
        }.compactMap { $0 }
    }

    func _allCookies() -> [HTTPCookie] {
        var all: [HTTPCookie] = []
        var seen = Set<String>()
        for site in sites {
            guard let url = URL(string: site + "/") else { continue }
            for cookie in _cookies(for: url) where seen.insert(Self.key(cookie)).inserted {
                all.append(cookie)
            }
        }
        return all
    }

    // MARK: Writing

    open func setCookie(_ cookie: HTTPCookie, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        _set(cookie)
        _changed()
        DispatchQueue.main.async { completionHandler?() }
    }

    open func setCookie(_ cookie: HTTPCookie) async {
        await withCheckedContinuation { continuation in setCookie(cookie) { continuation.resume() } }
    }

    open func setCookies(_ cookies: [HTTPCookie], completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        for cookie in cookies { _set(cookie) }
        _changed()
        DispatchQueue.main.async { completionHandler?() }
    }

    open func setCookies(_ cookies: [HTTPCookie]) async {
        await withCheckedContinuation { continuation in setCookies(cookies) { continuation.resume() } }
    }

    open func delete(_ cookie: HTTPCookie, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        _service.setCookie(Self.header(cookie, expired: true), for: Self.url(cookie))
        set[Self.key(cookie)] = nil
        _changed()
        DispatchQueue.main.async { completionHandler?() }
    }

    open func deleteCookie(_ cookie: HTTPCookie) async {
        await withCheckedContinuation { continuation in delete(cookie) { continuation.resume() } }
    }

    private func _set(_ cookie: HTTPCookie) {
        _service.setCookie(Self.header(cookie, expired: false), for: Self.url(cookie))
        set[Self.key(cookie)] = cookie
        let host = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        _visited(host: host, secure: cookie.isSecure)
    }

    /// Expires the cookies Android sends to a host, on the host and its domain.
    func _deleteCookies(ofHost host: String) {
        guard let url = URL(string: "https://\(host)/") else { return }
        for cookie in _cookies(for: url) {
            for domain in [host, "." + host] {
                let expired = "\(cookie.name)=; Domain=\(domain); Path=\(cookie.path); Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT"
                _service.setCookie(expired, for: "https://\(host)\(cookie.path)")
                _service.setCookie(expired, for: "http://\(host)\(cookie.path)")
            }
            set[Self.key(cookie)] = nil
        }
        _changed()
    }

    func _removeAll() {
        _service.removeAllCookies()
        set = [:]
        _changed()
    }

    /// A site the app's web views loaded, whose cookies `allCookies()` then lists.
    func _visited(host: String, secure: Bool) {
        let site = (secure ? "https://" : "http://") + host.lowercased()
        if !sites.contains(site) { sites.append(site) }
    }

    // MARK: Policy and observers

    open func setCookiePolicy(_ policy: WKHTTPCookieStore.CookiePolicy, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        _service.acceptsCookies = policy == .allow
        DispatchQueue.main.async { completionHandler?() }
    }

    open func setCookiePolicy(_ policy: WKHTTPCookieStore.CookiePolicy) async {
        await withCheckedContinuation { continuation in setCookiePolicy(policy) { continuation.resume() } }
    }

    open func getCookiePolicy(_ completionHandler: @escaping @MainActor @Sendable (WKHTTPCookieStore.CookiePolicy) -> Void) {
        let policy: CookiePolicy = _service.acceptsCookies ? .allow : .disallow
        DispatchQueue.main.async { completionHandler(policy) }
    }

    open var cookiePolicy: WKHTTPCookieStore.CookiePolicy {
        get async { _service.acceptsCookies ? .allow : .disallow }
    }

    /// Adds an observer, held weakly.
    open func add(_ observer: any WKHTTPCookieStoreObserver) {
        observers.removeAll { $0.observer == nil || $0.observer === observer }
        observers.append(_WeakObserver(observer: observer))
    }

    open func remove(_ observer: any WKHTTPCookieStoreObserver) {
        observers.removeAll { $0.observer == nil || $0.observer === observer }
    }

    private func _changed() {
        let observers = observers.compactMap(\.observer)
        guard !observers.isEmpty else { return }
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                for observer in observers { observer.cookiesDidChange(in: self) }
            }
        }
    }

    // MARK: Cookie text

    static func key(_ cookie: HTTPCookie) -> String { "\(cookie.domain.lowercased())|\(cookie.path)|\(cookie.name)" }

    static func url(_ cookie: HTTPCookie) -> String {
        let host = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        return (cookie.isSecure ? "https://" : "http://") + host + (cookie.path.hasPrefix("/") ? cookie.path : "/" + cookie.path)
    }

    /// The cookie as a `Set-Cookie` header's value.
    static func header(_ cookie: HTTPCookie, expired: Bool) -> String {
        var parts = ["\(cookie.name)=\(expired ? "" : cookie.value)", "Domain=\(cookie.domain)", "Path=\(cookie.path)"]
        if expired {
            parts.append("Max-Age=0")
            parts.append("Expires=Thu, 01 Jan 1970 00:00:00 GMT")
        } else if let expires = cookie.expiresDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "GMT")
            formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
            parts.append("Expires=\(formatter.string(from: expires))")
        }
        if cookie.isSecure { parts.append("Secure") }
        if cookie.isHTTPOnly { parts.append("HttpOnly") }
        return parts.joined(separator: "; ")
    }

    /// The names and values of a `Cookie` header's value.
    static func pairs(_ header: String) -> [(String, String)] {
        header.split(separator: ";").compactMap { part in
            let text = part.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            guard let equals = text.firstIndex(of: "=") else { return (text, "") }
            return (String(text[..<equals]), String(text[text.index(after: equals)...]))
        }
    }

    static func matches(_ cookie: HTTPCookie, host: String, path: String) -> Bool {
        let domain = cookie.domain.lowercased()
        let bare = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
        let hostMatches = host == bare || host.hasSuffix("." + bare)
        let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
        return hostMatches && (path.isEmpty ? "/" : path).hasPrefix(cookiePath)
    }
}

private struct _WeakObserver {
    weak var observer: (any WKHTTPCookieStoreObserver)?
}

/// Cookies kept in memory, where there's no Android web view: values set with a `Set-Cookie` header and sent to
/// the URLs their domain and path match.
final class _MemoryCookies: WebSiteDataService {
    private struct Stored {
        var name: String
        var value: String
        var domain: String
        var hostOnly: Bool
        var path: String
        var expires: Date?
    }

    private var cookies: [Stored] = []
    var acceptsCookies = true

    func cookies(for url: String) -> String? {
        guard let parts = URL(string: url), let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.isEmpty ? "/" : parts.path
        let now = Date()
        let matching = cookies.filter { cookie in
            (cookie.expires.map { $0 > now } ?? true)
                && (cookie.hostOnly ? host == cookie.domain : (host == cookie.domain || host.hasSuffix("." + cookie.domain)))
                && path.hasPrefix(cookie.path)
        }
        guard !matching.isEmpty else { return nil }
        return matching.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    func setCookie(_ setCookieHeader: String, for url: String) {
        guard acceptsCookies, let host = URL(string: url)?.host?.lowercased() else { return }
        let fields = WKHTTPCookieStore.pairs(setCookieHeader)
        guard let (name, value) = fields.first else { return }
        var cookie = Stored(name: name, value: value, domain: host, hostOnly: true, path: "/", expires: nil)
        for (key, attribute) in fields.dropFirst() {
            switch key.lowercased() {
            case "domain":
                let domain = attribute.lowercased()
                cookie.domain = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
                cookie.hostOnly = false
            case "path":
                cookie.path = attribute.isEmpty ? "/" : attribute
            case "max-age":
                if let seconds = Double(attribute) { cookie.expires = Date(timeIntervalSinceNow: seconds) }
            case "expires" where cookie.expires == nil:
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(identifier: "GMT")
                formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
                cookie.expires = formatter.date(from: attribute)
            default:
                break
            }
        }
        cookies.removeAll { $0.name == cookie.name && $0.domain == cookie.domain && $0.path == cookie.path }
        if cookie.expires.map({ $0 > Date() }) ?? true { cookies.append(cookie) }
    }

    func removeAllCookies() { cookies = [] }
    func removeWebStorage(origin: String?) {}
    func clearCache() {}
}
