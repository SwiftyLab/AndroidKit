import Foundation
import FoundationNetworking
import UIKit
import UIKitPlatform

// What a web view is made with: preferences, the app's scripts and the handlers pages post messages to.

/// Media types, for which kinds of media need the user to start playing them.
public struct WKAudiovisualMediaTypes: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let audio = WKAudiovisualMediaTypes(rawValue: 1 << 0)
    public static let video = WKAudiovisualMediaTypes(rawValue: 1 << 1)
    public static let all: WKAudiovisualMediaTypes = [.audio, .video]
}

/// Page settings for every page of a web view.
@preconcurrency @MainActor open class WKPreferences: NSObject {
    /// The smallest font size pages are drawn with, in points (CSS pixels); 0 keeps the web view's own minimum.
    open var minimumFontSize: CGFloat = 0
    /// Kept for the API: Android doesn't open windows, so `window.open` loads in the same view.
    open var javaScriptCanOpenWindowsAutomatically = false
    /// Whether Android's Safe Browsing warns before deceptive and harmful sites.
    open var isFraudulentWebsiteWarningEnabled = true
    /// Whether pages run JavaScript. Off, Android's web view runs none at all: the app's scripts and message handlers
    /// stop too.
    @available(*, deprecated, message: "Use WKWebpagePreferences.allowsContentJavaScript")
    open var javaScriptEnabled: Bool {
        get { _javaScriptEnabled }
        set { _javaScriptEnabled = newValue }
    }
    var _javaScriptEnabled = true
    open var isElementFullscreenEnabled = false
    open var isTextInteractionEnabled = true
    /// Kept for the API: Android's web view decides how much a page in the background runs.
    open var inactiveSchedulingPolicy: WKPreferences.InactiveSchedulingPolicy = .suspend
    /// Kept for the API: Android's web view has no site-specific fixes to turn off.
    open var isSiteSpecificQuirksModeEnabled = true
    /// Kept for the API: printing isn't done through the web view on Android.
    open var shouldPrintBackgrounds = false

    public override init() { super.init() }

    /// How much a web view that isn't shown keeps running its pages.
    public enum InactiveSchedulingPolicy: Int, Sendable {
        case suspend = 0
        case throttle = 1
        case none = 2
    }
}

/// Settings for the pages a navigation loads.
@preconcurrency @MainActor open class WKWebpagePreferences: NSObject {
    public enum ContentMode: Int, Sendable {
        case recommended = 0, mobile, desktop
    }

    /// Whether the pages a navigation loads run their JavaScript. Off, Android's web view runs none at all: the app's
    /// scripts and message handlers stop too.
    open var allowsContentJavaScript = true
    /// Kept for the API: Android always asks for the mobile page.
    open var preferredContentMode: ContentMode = .recommended
    /// Kept for the API: Android's web view loads http URLs as they are.
    open var preferredHTTPSNavigationPolicy: UpgradeToHTTPSPolicy = .keepAsRequested
    /// Kept for the API: Android's web view doesn't send the Global Privacy Control signal.
    open var globalPrivacyControlEnabled = false
    /// Kept for the API: pages can't make handles to their objects on Android.
    open var allowsJSHandleCreationInPageWorld = false
    /// Kept for the API: Android's web view has one restriction mode, `.none`.
    open var securityRestrictionMode: WKSecurityRestrictionMode = .none
    /// A request a navigation that fails is loaded with instead. Kept for the API: Android loads the original.
    open var alternateRequest: URLRequest?
    /// The `Referer` sent with the app's own loads (`load(_:)`), nil for the usual one.
    open var overrideReferrer: String?
    @available(Android, unavailable, message: "Not available on Android: Lockdown Mode is an Apple system setting")
    open var isLockdownModeEnabled: Bool {
        get { false }
        set {}
    }

    public override init() { super.init() }

    /// What a navigation to an http URL does about https.
    public enum UpgradeToHTTPSPolicy: Int, Sendable {
        case keepAsRequested = 0
        case automaticFallbackToHTTP = 1
        case userMediatedFallbackToHTTP = 2
        case errorOnFailure = 3
    }
}

/// A namespace for scripts and message handlers. Android has no separate script worlds, so every world is the
/// page's own.
@preconcurrency @MainActor open class WKContentWorld: NSObject {
    open private(set) var name: String?

    init(name: String?) {
        self.name = name
        super.init()
    }

    /// Makes a world of its own with these settings, which Android's web view doesn't separate from the page's.
    public convenience init(configuration: WKContentWorld.Configuration) {
        self.init(name: nil)
    }

    /// The settings of a world made with `init(configuration:)`. Android runs every script in the page's own
    /// world, so they're kept for the API.
    @preconcurrency @MainActor open class Configuration: NSObject, NSSecureCoding {
        open var allowAccessingClosedShadowRoots = false
        open var autofillScriptingEnabled = false
        open var elementUserInfoEnabled = false
        open var isInspectable = false
        open var jsHandleCreationEnabled = false
        open var legacyBuiltinOverridesEnabled = false
        open var nodeSnapshotCreationEnabled = false

        public override init() { super.init() }

        public nonisolated static var supportsSecureCoding: Bool { true }

        public required init?(coder: NSCoder) {
            super.init()
        }

        nonisolated public func encode(with coder: NSCoder) {}
    }

    private static let _page = WKContentWorld(name: nil)
    private static let _defaultClient = WKContentWorld(name: "")
    private static var _named: [String: WKContentWorld] = [:]

    open class var page: WKContentWorld { _page }
    open class var defaultClient: WKContentWorld { _defaultClient }

    open class func world(name: String) -> WKContentWorld {
        if let world = _named[name] { return world }
        let world = WKContentWorld(name: name)
        _named[name] = world
        return world
    }
}

/// When a script runs in a page.
public enum WKUserScriptInjectionTime: Int, Sendable {
    /// As early as Android allows: when the page starts loading or, failing that, when its content first shows.
    case atDocumentStart = 0
    /// When the page has finished loading.
    case atDocumentEnd = 1
}

/// A script the app runs in each page a web view loads.
@preconcurrency @MainActor open class WKUserScript: NSObject {
    open private(set) var source: String
    open private(set) var injectionTime: WKUserScriptInjectionTime
    /// Scripts run in the main frame only on Android, whatever this says.
    open private(set) var isForMainFrameOnly: Bool

    public init(source: String, injectionTime: WKUserScriptInjectionTime, forMainFrameOnly: Bool) {
        self.source = source
        self.injectionTime = injectionTime
        isForMainFrameOnly = forMainFrameOnly
        super.init()
    }

    public convenience init(source: String, injectionTime: WKUserScriptInjectionTime, forMainFrameOnly: Bool, in contentWorld: WKContentWorld) {
        self.init(source: source, injectionTime: injectionTime, forMainFrameOnly: forMainFrameOnly)
    }
}

/// A message a page posted with `window.webkit.messageHandlers.<name>.postMessage(body)`.
@preconcurrency @MainActor open class WKScriptMessage: NSObject {
    /// The posted value, converted through JSON: a `String`, `NSNumber`, `Bool`, `[String: Any]`, `[Any]` or
    /// `NSNull`.
    open private(set) var body: Any
    open private(set) weak var webView: WKWebView?
    open private(set) var frameInfo: WKFrameInfo
    open private(set) var name: String
    open private(set) var world: WKContentWorld

    init(body: Any, webView: WKWebView?, frameInfo: WKFrameInfo, name: String, world: WKContentWorld) {
        self.body = body
        self.webView = webView
        self.frameInfo = frameInfo
        self.name = name
        self.world = world
        super.init()
    }
}

/// Takes the messages pages post to one name.
@preconcurrency @MainActor public protocol WKScriptMessageHandler: NSObjectProtocol {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage)
}

/// Takes the messages pages post to one name and answers them: the page's `postMessage` returns a promise that
/// the reply resolves, or rejects with the error text. A conformer implements either method.
@MainActor public protocol WKScriptMessageHandlerWithReply: NSObjectProtocol {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void)
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?)
}

extension WKScriptMessageHandlerWithReply {
    /// Without its own, answers with the async method's result.
    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        Task.immediate { @MainActor in
            let (reply, error) = await self.userContentController(userContentController, didReceive: message)
            nonisolated(unsafe) let value = reply
            replyHandler(value, error)
        }
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        (nil, "The message handler doesn't reply")
    }
}

/// The app's scripts and message handlers for the web views made with it. Changes apply to the pages the web
/// views load next; message handlers also reach the page that's open.
@preconcurrency @MainActor open class WKUserContentController: NSObject {
    open private(set) var userScripts: [WKUserScript] = []
    /// Kept strongly, as on iOS: remove a handler that keeps its web view to break the cycle.
    private(set) var _handlers: [(name: String, world: WKContentWorld, handler: any WKScriptMessageHandler)] = []
    /// The handlers that reply, kept strongly too.
    private(set) var _replyHandlers: [(name: String, world: WKContentWorld, handler: any WKScriptMessageHandlerWithReply)] = []
    private var _webViews: [_WeakWebView] = []

    public override init() { super.init() }

    open func addUserScript(_ userScript: WKUserScript) {
        userScripts.append(userScript)
        _changed()
    }

    open func removeAllUserScripts() {
        userScripts.removeAll()
        _changed()
    }

    /// Adds a handler for messages posted to `name`. Like iOS, stops the app when the name has one already.
    open func add(_ scriptMessageHandler: any WKScriptMessageHandler, name: String) {
        add(scriptMessageHandler, contentWorld: .page, name: name)
    }

    open func add(_ scriptMessageHandler: any WKScriptMessageHandler, contentWorld world: WKContentWorld, name: String) {
        precondition(!_hasHandler(named: name),
                     "WebKit: a script message handler named '\(name)' was added when one already exists")
        _handlers.append((name, world, scriptMessageHandler))
        _changed()
    }

    /// Adds a handler that answers the messages posted to `name`. Like iOS, stops the app when the name has one
    /// already.
    open func addScriptMessageHandler(_ scriptMessageHandlerWithReply: any WKScriptMessageHandlerWithReply, contentWorld: WKContentWorld,
                                      name: String) {
        precondition(!_hasHandler(named: name),
                     "WebKit: a script message handler named '\(name)' was added when one already exists")
        _replyHandlers.append((name, contentWorld, scriptMessageHandlerWithReply))
        _changed()
    }

    private func _hasHandler(named name: String) -> Bool {
        _handlers.contains { $0.name == name } || _replyHandlers.contains { $0.name == name }
    }

    func _replyHandler(named name: String) -> (any WKScriptMessageHandlerWithReply, WKContentWorld)? {
        _replyHandlers.first { $0.name == name }.map { ($0.handler, $0.world) }
    }
    open func removeScriptMessageHandler(forName name: String) {
        _handlers.removeAll { $0.name == name }
        _replyHandlers.removeAll { $0.name == name }
        _changed()
    }

    open func removeScriptMessageHandler(forName name: String, contentWorld world: WKContentWorld) {
        removeScriptMessageHandler(forName: name)
    }

    open func removeAllScriptMessageHandlers(from world: WKContentWorld) {
        _handlers.removeAll { $0.world === world }
        _replyHandlers.removeAll { $0.world === world }
        _changed()
    }

    open func removeAllScriptMessageHandlers() {
        _handlers.removeAll()
        _replyHandlers.removeAll()
        _changed()
    }

    func _handler(named name: String) -> (any WKScriptMessageHandler, WKContentWorld)? {
        _handlers.first { $0.name == name }.map { ($0.handler, $0.world) }
    }

    func _attach(_ webView: WKWebView) {
        _webViews.removeAll { $0.webView == nil }
        _webViews.append(_WeakWebView(webView: webView))
    }

    func _changed() {
        _webViews.removeAll { $0.webView == nil }
        for entry in _webViews { entry.webView?._contentChanged() }
    }

    /// The script that defines `window.webkit.messageHandlers` over AndroidKit's message interface, nil when
    /// there are no handlers.
    var _handlerScript: String? {
        guard !_handlers.isEmpty || !_replyHandlers.isEmpty else { return nil }
        func json(_ names: [String]) -> String {
            (try? JSONSerialization.data(withJSONObject: names)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }
        let list = json(_handlers.map(\.name))
        let replying = json(_replyHandlers.map(\.name))
        // A replying handler's postMessage returns a promise, settled by the app through `window.__androidKitReplies`.
        return """
        (function(){var b=window.\(webMessageInterfaceName);if(!b)return;\
        var w=window.webkit=window.webkit||{};var h={};\
        var r=window.__androidKitReplies=window.__androidKitReplies||{};\
        \(list).forEach(function(n){h[n]={postMessage:function(m){\
        if(m===undefined)throw new TypeError('postMessage needs a message');b.post(n,JSON.stringify(m));}};});\
        \(replying).forEach(function(n){h[n]={postMessage:function(m){\
        if(m===undefined)throw new TypeError('postMessage needs a message');\
        var id=(window.__androidKitReplySeq=(window.__androidKitReplySeq||0)+1);\
        return new Promise(function(ok,no){r[id]={ok:ok,no:no};\
        b.post('\(WKUserContentController._replyRequestName)',JSON.stringify({id:id,name:n,body:m}));});}};});\
        w.messageHandlers=h;})();
        """
    }
}

extension WKUserContentController {
    /// The message name replying handlers' messages are posted under.
    static let _replyRequestName = "__androidKitReplyRequest"
}

private struct _WeakWebView {
    weak var webView: WKWebView?
}

/// Kept for the API: Android's web views share one renderer.
@preconcurrency @MainActor open class WKProcessPool: NSObject {
    public override init() { super.init() }
}

/// What a web view is made with. The web view keeps the configuration it's given (iOS keeps a copy), so its
/// `configuration.userContentController` is the controller the app made.
@preconcurrency @MainActor open class WKWebViewConfiguration: NSObject {
    open var userContentController = WKUserContentController()
    open var preferences = WKPreferences()
    /// Setting nil puts back fresh preferences, as on iOS.
    open var defaultWebpagePreferences: WKWebpagePreferences! = WKWebpagePreferences() {
        didSet { if defaultWebpagePreferences == nil { defaultWebpagePreferences = WKWebpagePreferences() } }
    }
    open var websiteDataStore = WKWebsiteDataStore.default()
    open var processPool = WKProcessPool()
    /// Kept for the API; Android's user agent stays as it is unless the web view's `customUserAgent` is set.
    open var applicationNameForUserAgent: String?
    open var allowsInlineMediaPlayback = false
    open var allowsAirPlayForMediaPlayback = true
    open var allowsPictureInPictureMediaPlayback = true
    open var mediaTypesRequiringUserActionForPlayback: WKAudiovisualMediaTypes = .all
    open var suppressesIncrementalRendering = false
    open var ignoresViewportScaleLimits = false
    open var limitsNavigationsToAppBoundDomains = false
    open var upgradeKnownHostsToHTTPS = true
    /// Kept for the API: Android's web view doesn't detect data in pages.
    open var dataDetectorTypes: WKDataDetectorTypes = []
    /// Kept for the API: the keyboard's own predictions apply on Android.
    open var allowsInlinePredictions = false
    /// Kept for the API: Android has no adaptive image glyphs.
    open var supportsAdaptiveImageGlyph = false
    @available(*, deprecated, message: "Kept for the API: selection follows the text on Android")
    open var selectionGranularity: WKSelectionGranularity = .dynamic
    @available(*, deprecated, renamed: "mediaTypesRequiringUserActionForPlayback")
    open var mediaPlaybackRequiresUserAction: Bool {
        get { !mediaTypesRequiringUserActionForPlayback.isEmpty }
        set { mediaTypesRequiringUserActionForPlayback = newValue ? .all : [] }
    }
    @available(*, deprecated, renamed: "mediaTypesRequiringUserActionForPlayback")
    open var requiresUserActionForMediaPlayback: Bool {
        get { !mediaTypesRequiringUserActionForPlayback.isEmpty }
        set { mediaTypesRequiringUserActionForPlayback = newValue ? .all : [] }
    }
    @available(*, deprecated, renamed: "allowsAirPlayForMediaPlayback")
    open var mediaPlaybackAllowsAirPlay: Bool {
        get { allowsAirPlayForMediaPlayback }
        set { allowsAirPlayForMediaPlayback = newValue }
    }
    /// The controller whose extensions' content scripts and style sheets the web views run in the pages they match.
    open var webExtensionController: WKWebExtensionController? {
        didSet {
            guard oldValue !== webExtensionController else { return }
            oldValue?._detach(self)
            webExtensionController?._attach(self)
            userContentController._changed()
        }
    }
    /// The app's handlers of URL schemes, by lowercased scheme.
    private(set) var _schemeHandlers: [String: any WKURLSchemeHandler] = [:]

    public override init() { super.init() }

    /// Has the web views made with this configuration ask `urlSchemeHandler` for the pages and resources of
    /// `urlScheme`. Like iOS, stops the app for a scheme web views handle themselves or one with a handler already.
    open func setURLSchemeHandler(_ urlSchemeHandler: (any WKURLSchemeHandler)?, forURLScheme urlScheme: String) {
        let scheme = urlScheme.lowercased()
        precondition(!WKWebView.handlesURLScheme(scheme), "WebKit: '\(urlScheme)' is a URL scheme WKWebView handles natively")
        guard let urlSchemeHandler else {
            _schemeHandlers[scheme] = nil
            return
        }
        precondition(_schemeHandlers[scheme] == nil, "WebKit: '\(urlScheme)' already has a URL scheme handler")
        _schemeHandlers[scheme] = urlSchemeHandler
    }

    open func urlSchemeHandler(forURLScheme urlScheme: String) -> (any WKURLSchemeHandler)? {
        _schemeHandlers[urlScheme.lowercased()]
    }
}
