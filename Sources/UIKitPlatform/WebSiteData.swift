import Foundation

// What WebKit needs from the platform beyond `ScriptingWebViewHandle` (WebScripting.swift): a web view's history,
// pictures of its page, pages the app serves for its own URL schemes, and the cookies and site data all of the
// app's web views share. NDKPlatform provides them through AndroidJNIServices (JNIWebView, JNIDocuments).

/// One page in a web view's history (`WebHistoryItem`).
public struct WebHistoryEntry: Equatable, Sendable {
    public var url: String
    /// The URL first asked for, before any redirect.
    public var originalURL: String
    public var title: String?

    public init(url: String, originalURL: String, title: String?) {
        self.url = url
        self.originalURL = originalURL
        self.title = title
    }
}

/// A web view's history (`WebBackForwardList`): its pages, oldest first, and which one is shown.
public struct WebHistory: Equatable, Sendable {
    public var entries: [WebHistoryEntry]
    /// The index of the page shown in `entries`, -1 when there's none.
    public var currentIndex: Int

    public init(entries: [WebHistoryEntry] = [], currentIndex: Int = -1) {
        self.entries = entries
        self.currentIndex = currentIndex
    }
}

/// A request a page made for a URL with one of the app's schemes.
public struct WebSchemeRequest: Equatable, Sendable {
    public var url: String
    public var method: String
    public var headers: [String: String]

    public init(url: String, method: String, headers: [String: String]) {
        self.url = url
        self.method = method
        self.headers = headers
    }
}

/// The page settings of WKPreferences and WKWebpagePreferences a web view applies (Android's `WebSettings`).
public struct WebPageSettings: Equatable, Sendable {
    /// Whether pages run JavaScript. Off, the app's own scripts and message handlers don't run either.
    public var javaScriptEnabled: Bool
    /// The smallest font size, in CSS pixels; 0 keeps the web view's own minimum.
    public var minimumFontSize: Int
    /// Whether Safe Browsing warns about deceptive and harmful sites.
    public var safeBrowsingEnabled: Bool

    public init(javaScriptEnabled: Bool = true, minimumFontSize: Int = 0, safeBrowsingEnabled: Bool = true) {
        self.javaScriptEnabled = javaScriptEnabled
        self.minimumFontSize = minimumFontSize
        self.safeBrowsingEnabled = safeBrowsingEnabled
    }
}

/// A web view that applies page settings.
public protocol SettingsWebViewHandle: AnyObject {
    func applySettings(_ settings: WebPageSettings)
}

/// A scripting web view that also reports its history, draws its page, and hands the requests for some URL
/// schemes to the app. Every callback runs on the main thread.
public protocol ExtendedWebViewHandle: ScriptingWebViewHandle {
    var history: WebHistory { get }
    /// Goes `steps` pages back (negative) or forward in the history.
    func goBackOrForward(_ steps: Int)
    /// The page as it's shown, as PNG data or a one-page PDF; nil when the web view has no size.
    func capture(pdf: Bool) -> Data?
    /// The (lowercased) schemes whose requests go to `startSchemeTask` rather than the network.
    func setInterceptedSchemes(_ schemes: [String])
    /// A page asked for a URL of an intercepted scheme. Answer once, with `respond` or `failSchemeTask`; the page
    /// waits (up to a minute) until then.
    var startSchemeTask: ((Int64, WebSchemeRequest) -> Void)? { get set }
    func respondToSchemeTask(_ task: Int64, status: Int, mimeType: String, encoding: String?, headers: [String: String], body: Data)
    func failSchemeTask(_ task: Int64)
}

/// The cookies and site data that all of an app's web views share (`CookieManager`, `WebStorage`).
public protocol WebSiteDataService: AnyObject {
    /// The cookies the web views would send to a URL, as a `Cookie` header's value ("a=1; b=2"); nil for none.
    func cookies(for url: String) -> String?
    /// Stores a cookie, given as a `Set-Cookie` header's value, as if `url` had set it.
    func setCookie(_ setCookieHeader: String, for url: String)
    func removeAllCookies()
    /// Whether the web views keep the cookies sites set.
    var acceptsCookies: Bool { get set }
    /// Removes local storage, IndexedDB and the other storage of one origin ("https://example.com"), or of every
    /// origin for nil.
    func removeWebStorage(origin: String?)
    /// Empties the web views' HTTP cache.
    func clearCache()
}

/// A site data service that takes precedence over the platform's, e.g. a fake in tests.
public enum WebSiteDataServiceOverride {
    nonisolated(unsafe) public static var service: (any WebSiteDataService)?
}
