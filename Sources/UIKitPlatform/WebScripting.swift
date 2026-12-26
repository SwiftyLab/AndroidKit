// What WebKit's WKWebView and SafariServices' SFSafariViewController need from the platform beyond UIWebView's
// `WebViewHandle` (DocumentServices.swift): page scripts, messages from pages, JavaScript dialogs, and opening a
// URL in the browser's in-app tab. NDKPlatform provides both through AndroidJNIServices (JNIWebView, JNIBrowser).

/// A JavaScript dialog a page opens (`WebChromeClient`'s `onJsAlert`, `onJsConfirm` and `onJsPrompt`).
public enum WebDialogKind: Int, Sendable {
    case alert = 0, confirm, prompt
}

/// The name of the Java object `enableScripting()` gives pages. Its `post(name, json)` sends a message to the
/// handler with that name; WebKit's script defines `window.webkit.messageHandlers` over it.
public let webMessageInterfaceName = "__androidKitMessages"

/// A web view that also runs the app's scripts in each page, takes messages from pages, and lets the app answer
/// JavaScript dialogs. Every callback runs on the main thread.
public protocol ScriptingWebViewHandle: WebViewHandle {
    /// Gives pages the message interface (`webMessageInterfaceName`) and hands dialogs and `window.close()` to the
    /// callbacks below. The interface reaches pages loaded after this call.
    func enableScripting()
    /// Scripts to run, in order, in every main-frame document: `atStart` as early as Android allows (when the
    /// load starts, and again when its content is committed and when it finishes, unless they ran in that
    /// document already), then `atEnd` when it finishes loading, once per document and before `didFinishLoad`.
    func setUserScripts(atStart: [String], atEnd: [String])
    /// The page's title, nil before one loads.
    var title: String? { get }
    /// Replaces the user agent; nil goes back to the default.
    func setUserAgent(_ userAgent: String?)
    /// Whether pages may load `file:` URLs (off by default on Android 11 and later).
    func setAllowsFileAccess(_ allows: Bool)
    /// Whether Chrome's remote debugger may inspect the app's web views (one setting for all of them).
    func setInspectable(_ inspectable: Bool)
    /// A page posted a message: the handler's name and the message as JSON text.
    var didReceiveMessage: ((String, String) -> Void)? { get set }
    /// A page opened a dialog: its kind, message and default text (prompts). Return false to let Android show
    /// its own dialog; otherwise call the completion once, with whether the user accepted and the text entered.
    var runDialog: ((WebDialogKind, String, String?, @escaping (Bool, String?) -> Void) -> Bool)? { get set }
    /// The page called `window.close()`.
    var didClose: (() -> Void)? { get set }
    /// The main frame's new content is about to be drawn (`onPageCommitVisible`).
    var didCommitLoad: ((String) -> Void)? { get set }
    /// The page's renderer process ended. The web view can't be used again: destroy it and make a new one.
    var renderProcessGone: (() -> Void)? { get set }
}

/// How the browser's in-app tab should look: a Custom Tab (`ACTION_VIEW` with the Custom Tabs extras), which
/// browsers without Custom Tabs open as an ordinary page.
public struct BrowserTabRequest: Equatable, Sendable {
    public var url: String
    /// The toolbar's color as ARGB, nil for the browser's own.
    public var toolbarColor: UInt32?
    /// Whether the toolbar shows the page's title above its URL.
    public var showsTitle: Bool
    /// Whether the toolbar hides as the page scrolls.
    public var hidesToolbarOnScroll: Bool

    public init(url: String, toolbarColor: UInt32? = nil, showsTitle: Bool = true, hidesToolbarOnScroll: Bool = true) {
        self.url = url
        self.toolbarColor = toolbarColor
        self.showsTitle = showsTitle
        self.hidesToolbarOnScroll = hidesToolbarOnScroll
    }
}

/// Opens web pages in the browser, over the app.
public protocol BrowserService: AnyObject {
    /// Starts the browser's in-app tab for an http or https URL. Returns false when no app could take it.
    func openTab(_ request: BrowserTabRequest) -> Bool
}

/// A platform with a browser service.
public protocol BrowserServicesProviding: AnyObject {
    var browser: (any BrowserService)? { get }
}

/// A browser service that takes precedence over the platform's, e.g. a fake in tests.
public enum BrowserServiceOverride {
    nonisolated(unsafe) public static var browser: (any BrowserService)?

    /// The override, else the current platform's service.
    public static var current: (any BrowserService)? {
        browser ?? (Platforms.current as? any BrowserServicesProviding)?.browser
    }
}
