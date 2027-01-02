import Foundation
import FoundationNetworking
@_spi(AndroidKit) import UIKit
import UIKitPlatform

/// A web view: an Android `WebView` kept over this view's frame, as UIWebView's is (AndroidKit draws into one
/// surface, so the web view lives in a panel window above it). It's shown while the view is in a window, not
/// hidden or transparent, and not covered by a presented view controller, and it's always above UIKit's drawing.
/// A hidden web view still loads pages and runs scripts.
///
/// The navigation delegate decides on the app's loads and on the navigations pages start, and follows each
/// load through start, commit, finish or failure. Pages post to the configuration's message handlers through
/// `window.webkit.messageHandlers`, and the configuration's user scripts run in each page. Without AndroidKit's
/// WebViewBridge in the APK every load fails with `NSURLErrorUnsupportedURL`.
@preconcurrency @MainActor open class WKWebView: UIView {
    /// The configuration the web view was made with (not a copy, unlike iOS).
    open private(set) var configuration: WKWebViewConfiguration
    open weak var navigationDelegate: (any WKNavigationDelegate)?
    open weak var uiDelegate: (any WKUIDelegate)?

    var _handle: (any WebViewHandle)?
    private lazy var _placement = _WebViewPlacement(view: self)
    private lazy var _scrollView = UIScrollView(frame: bounds)
    /// The app's navigation that hasn't started loading yet.
    private var _pending: WKNavigation?
    /// The navigation loading now, and whether its content has been committed.
    private var _current: WKNavigation?
    private var _committed = false
    /// The app's last load, request or history step: a decision asked for before it is dropped.
    private var _loadID = 0
    /// The headers of the app's load in progress, which its redirects keep.
    private var _headers: [String: String] = [:]
    /// The provisional navigation a redirect the delegate allowed late loads again: its start is the redirect.
    private var _redirecting: WKNavigation?
    private var _url: URL?
    private var _title: String?
    private var _isLoading = false
    private var _progress = 0.0
    private lazy var _backForwardList = WKBackForwardList(webView: self)
    /// The app's scheme tasks the page is waiting for, by the Android web view's token.
    var _schemeTasks: [Int64: _URLSchemeTask] = [:]
    /// `callAsyncJavaScript` calls waiting for their page's answer, by id.
    var _asyncScripts: [Int: @MainActor (Result<Any, any Error>) -> Void] = [:]
    var _nextAsyncScript = 0
    var _minimumViewportInset: UIEdgeInsets = .zero
    var _maximumViewportInset: UIEdgeInsets = .zero

    public init(frame: CGRect, configuration: WKWebViewConfiguration) {
        self.configuration = configuration
        super.init(frame: frame)
        configuration.userContentController._attach(self)
    }

    public override convenience init(frame: CGRect) {
        self.init(frame: frame, configuration: WKWebViewConfiguration())
    }

    public required init?(coder: NSCoder) {
        configuration = WKWebViewConfiguration()
        super.init(coder: coder)
        configuration.userContentController._attach(self)
    }

    deinit {
        _WebViewPlacement.tearDown(_handle)
    }

    // MARK: State

    /// A stand-in: the page scrolls inside the Android web view, not through this scroll view.
    open var scrollView: UIScrollView { _scrollView }
    open var title: String? { (_handle as? any ScriptingWebViewHandle)?.title ?? _title }
    open var url: URL? { _handle?.currentURL.flatMap { URL(string: $0) } ?? _url }
    open var isLoading: Bool { _isLoading }
    /// 0.1 once a load starts and 1 when it ends: Android's progress isn't reported.
    open var estimatedProgress: Double { _progress }
    open var hasOnlySecureContent: Bool { url?.scheme?.lowercased() == "https" }
    /// The pages the web view can go back and forward to.
    open var backForwardList: WKBackForwardList { _backForwardList }
    open var canGoBack: Bool { _handle?.canGoBack ?? false }
    open var canGoForward: Bool { _handle?.canGoForward ?? false }
    /// Kept for the API: Android's web view has no swipe navigation; the system's Back goes back in the app.
    open var allowsBackForwardNavigationGestures = false
    /// Kept for the API: Android has no link previews.
    open var allowsLinkPreview = true
    /// The user agent for the web view's requests; nil for Android's own.
    open var customUserAgent: String? {
        didSet { (_handle as? any ScriptingWebViewHandle)?.setUserAgent(customUserAgent) }
    }
    /// Whether Chrome's remote debugger (`chrome://inspect`) may inspect it. Android has one switch for all of
    /// an app's web views, so the last web view set decides.
    open var isInspectable = false {
        didSet { (_handle as? any ScriptingWebViewHandle)?.setInspectable(isInspectable) }
    }
    /// Kept for the API; Android's web view zooms by itself.
    open var pageZoom: CGFloat = 1
    open var underPageBackgroundColor: UIColor! = .systemBackground
    /// Nil: Android doesn't report the page's theme color.
    open var themeColor: UIColor? { nil }
    open var mediaType: String?
    /// Kept for the API: the Android web view's page always fills its frame, whatever overlaps it.
    open var obscuredContentInsets: UIEdgeInsets = .zero
    /// Whether the system's Back, pressed while the web view has the key focus, goes back in its history before
    /// going back in the app (SafariServices' in-app browser does).
    @_spi(AndroidKit) public var _backGoesBackInHistory = false

    /// Whether web views load URLs with this scheme themselves.
    open class func handlesURLScheme(_ urlScheme: String) -> Bool {
        ["http", "https", "file", "about", "data", "blob", "javascript", "ftp", "ws", "wss"].contains(urlScheme.lowercased())
    }

    // MARK: The Android web view

    /// The web view, made on first use; nil without the Java helper.
    func _webView() -> (any WebViewHandle)? {
        if let _handle { return _handle }
        guard let made = _WebViewPlacement.service?.makeWebView() else { return nil }
        _handle = made
        _placement.handle = made
        // WKWebView honors the page's viewport, and lays out pages without one wider and zoomed out.
        made.setScalesPageToFit(true)
        made.setMediaPlaybackRequiresUserGesture(!configuration.mediaTypesRequiringUserActionForPlayback.isEmpty)
        _applySettings(configuration.defaultWebpagePreferences, to: made)
        made.shouldStartLoad = { [weak self] url, type in
            MainActor.assumeIsolated { self?._shouldStart(url, type) ?? true }
        }
        made.didStartLoad = { [weak self] url in MainActor.assumeIsolated { self?._started(url) } }
        made.didFinishLoad = { [weak self] url in MainActor.assumeIsolated { self?._finished(url) } }
        made.didFailLoad = { [weak self] url, code, message in
            MainActor.assumeIsolated { self?._failed(url, _WebViewPlacement.urlError(androidCode: code, message: message, url: url)) }
        }
        made.goBackInApp = { [weak self] in
            MainActor.assumeIsolated {
                if let self, self._backGoesBackInHistory, let handle = self._handle, handle.canGoBack {
                    handle.goBack()
                    return true
                }
                return _WebViewPlacement.goBackInApp()
            }
        }
        if let scripting = made as? any ScriptingWebViewHandle {
            scripting.enableScripting()
            scripting.didCommitLoad = { [weak self] _ in MainActor.assumeIsolated { self?._commit() } }
            scripting.didReceiveMessage = { [weak self] name, json in MainActor.assumeIsolated { self?._receive(name, json) } }
            scripting.runDialog = { [weak self] kind, message, text, done in
                MainActor.assumeIsolated { self?._dialog(kind, message, text, done) ?? false }
            }
            scripting.didClose = { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.uiDelegate?.webViewDidClose(self)
                }
            }
            scripting.renderProcessGone = { [weak self] in MainActor.assumeIsolated { self?._renderProcessGone() } }
            if customUserAgent != nil { scripting.setUserAgent(customUserAgent) }
            if isInspectable { scripting.setInspectable(true) }
            _applyContent(to: scripting)
        }
        if var extended = made as? any ExtendedWebViewHandle {
            extended.startSchemeTask = { [weak self] token, request in
                MainActor.assumeIsolated { self?._startSchemeTask(token, request) }
            }
            extended.setInterceptedSchemes(configuration._schemeHandlers.keys.sorted())
        }
        _placement.sync()
        return made
    }

    /// The configuration's scripts, the message handlers' script first and the web extensions' content scripts last.
    private var _userScripts: (start: [String], end: [String]) {
        let content = configuration.userContentController
        var start = content._handlerScript.map { [$0] } ?? []
        var end: [String] = []
        for script in content.userScripts {
            if script.injectionTime == .atDocumentStart { start.append(script.source) } else { end.append(script.source) }
        }
        if let extensions = configuration.webExtensionController?._contentScripts() {
            start += extensions.start
            end += extensions.end
        }
        return (start, end)
    }

    /// Gives the Android web view the configuration's scripts.
    private func _applyContent(to handle: any ScriptingWebViewHandle) {
        let scripts = _userScripts
        handle.setUserScripts(atStart: scripts.start, atEnd: scripts.end)
    }

    /// HTML the app loads itself, with the document-start scripts (and the message handlers) written in ahead of
    /// the page's own, as Android's web view can only run them once the page has started. Each is a `<script>`
    /// element of its own, so they share the page's globals and one that throws doesn't stop the rest, after a
    /// first one that marks them as run in this document, so the web view doesn't run them again.
    func _withStartScripts(_ html: String) -> String {
        guard _handle is any ScriptingWebViewHandle else { return html }
        let start = _userScripts.start
        guard !start.isEmpty else { return html }
        let elements = (["window.__androidKitStarted=true;"] + start).map { source in
            "<script>" + source.replacingOccurrences(of: "</script", with: "<\\/script", options: .caseInsensitive) + "</script>"
        }
        // After any byte order mark, leading space, comments and doctype, which must come first to keep the page in
        // standards mode.
        let prefix = html.range(of: #"^\uFEFF?(?:\s+|<!--[\s\S]*?-->|<!doctype[^>]*>)*"#, options: [.regularExpression, .caseInsensitive])
        let at = prefix?.upperBound ?? html.startIndex
        return String(html[..<at]) + elements.joined() + String(html[at...])
    }

    /// The user content controller changed: scripts apply from the next page, handlers to this one too.
    func _contentChanged() {
        guard let scripting = _handle as? any ScriptingWebViewHandle else { return }
        _applyContent(to: scripting)
        let handlers = configuration.userContentController._handlerScript
            ?? "(function(){if(window.webkit&&window.\(webMessageInterfaceName))window.webkit.messageHandlers={};})();"
        scripting.evaluateJavaScript(handlers) { _ in }
    }

    // MARK: Placement

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _placement.viewDidMoveToWindow()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _scrollView.frame = bounds
        _placement.sync()
    }

    // MARK: Loading

    /// Loads the URL, as a request with the default cache policy and timeout.
    @discardableResult open func load(_ url: URL) -> WKNavigation? { load(URLRequest(url: url)) }

    /// Loads a request once the navigation delegate allows it.
    @discardableResult open func load(_ request: URLRequest) -> WKNavigation? {
        guard let url = request.url else { return nil }
        let navigation = WKNavigation()
        let id = _supersede()
        var headers = request.allHTTPHeaderFields ?? [:]
        if let referrer = configuration.defaultWebpagePreferences.overrideReferrer { headers["Referer"] = referrer }
        _decide(WKNavigationAction(request: request, navigationType: .other, webView: self, source: nil, navigation: navigation)) { [weak self] allowed in
            guard let self, allowed, self._loadID == id else { return }
            self._begin(navigation, url: url, headers: headers)
            if url.isFileURL { (self._handle as? any ScriptingWebViewHandle)?.setAllowsFileAccess(true) }
            self._handle?.loadURL(url.absoluteString, headers: headers)
        }
        return navigation
    }

    @discardableResult open func loadHTMLString(_ string: String, baseURL: URL?) -> WKNavigation? {
        let navigation = WKNavigation()
        let request = URLRequest(url: baseURL ?? URL(string: "about:blank")!)
        let id = _supersede()
        _decide(WKNavigationAction(request: request, navigationType: .other, webView: self, source: nil)) { [weak self] allowed in
            guard let self, allowed, self._loadID == id else { return }
            self._begin(navigation, url: baseURL)
            self._handle?.loadHTML(self._withStartScripts(string), baseURL: baseURL?.absoluteString, mimeType: "text/html", encoding: "utf-8")
        }
        return navigation
    }

    @discardableResult open func load(_ data: Data, mimeType MIMEType: String, characterEncodingName: String, baseURL: URL) -> WKNavigation? {
        let navigation = WKNavigation()
        let id = _supersede()
        _decide(WKNavigationAction(request: URLRequest(url: baseURL), navigationType: .other, webView: self, source: nil)) { [weak self] allowed in
            guard let self, allowed, self._loadID == id else { return }
            self._begin(navigation, url: baseURL)
            let encoding = String.Encoding(ianaName: characterEncodingName) ?? .utf8
            if MIMEType.hasPrefix("text/") || MIMEType.contains("xml") || MIMEType.contains("json"), let text = String(data: data, encoding: encoding) {
                // Only HTML: XHTML allows nothing outside its root element (nor ahead of an XML declaration), and its
                // scripts would need escaping as XML, so it gets its start scripts as a page from the network does.
                let html = MIMEType.lowercased() == "text/html" ? self._withStartScripts(text) : text
                self._handle?.loadHTML(html, baseURL: baseURL.absoluteString, mimeType: MIMEType, encoding: "utf-8")
            } else {
                self._handle?.loadURL("data:\(MIMEType);base64,\(data.base64EncodedString())", headers: [:])
            }
        }
        return navigation
    }

    /// Loads a file. Android's web view may then read any file the app can (it has no per-folder access).
    @discardableResult open func loadFileURL(_ URL: URL, allowingReadAccessTo readAccessURL: URL) -> WKNavigation? {
        load(URLRequest(url: URL))
    }

    @discardableResult open func goBack() -> WKNavigation? {
        guard let handle = _handle, handle.canGoBack else { return nil }
        let navigation = WKNavigation()
        _supersede()
        _cancelInFlight()
        _pending = navigation
        handle.goBack()
        return navigation
    }

    /// Starts a step through the history, which replaces the navigations in flight.
    func _historyStep() -> WKNavigation {
        let navigation = WKNavigation()
        _supersede()
        _cancelInFlight()
        _pending = navigation
        return navigation
    }

    @discardableResult open func goForward() -> WKNavigation? {
        guard let handle = _handle, handle.canGoForward else { return nil }
        let navigation = WKNavigation()
        _supersede()
        _cancelInFlight()
        _pending = navigation
        handle.goForward()
        return navigation
    }

    /// Reloads the page; after the renderer ended, loads the last URL again in a new web view.
    @discardableResult open func reload() -> WKNavigation? {
        guard let handle = _handle else {
            return _url.map { load(URLRequest(url: $0)) } ?? nil
        }
        let navigation = WKNavigation()
        _supersede()
        _cancelInFlight()
        _pending = navigation
        handle.reload()
        return navigation
    }

    @discardableResult open func reloadFromOrigin() -> WKNavigation? { reload() }

    /// Stops the load in progress; decisions the navigation delegate hasn't made yet no longer start one.
    open func stopLoading() {
        _supersede()
        _handle?.stopLoading()
    }

    /// Drops the decisions asked for so far: a load the app starts replaces them, as on iOS.
    @discardableResult private func _supersede() -> Int {
        _loadID &+= 1
        return _loadID
    }

    /// Ends the navigations a new one replaces, with `NSURLErrorCancelled`, as iOS does.
    private func _cancelInFlight() {
        let pending = _pending
        let current = _current
        let committed = _committed
        _pending = nil
        _current = nil
        _redirecting = nil
        _committed = false
        guard pending != nil || current != nil else { return }
        _isLoading = false
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled,
                            userInfo: [NSLocalizedDescriptionKey: "cancelled"])
        if let pending, pending !== current {
            navigationDelegate?.webView(self, didFailProvisionalNavigation: pending, withError: error)
        }
        if let current {
            if committed {
                navigationDelegate?.webView(self, didFail: current, withError: error)
            } else {
                navigationDelegate?.webView(self, didFailProvisionalNavigation: current, withError: error)
            }
        }
    }

    /// Gives the Android web view the preferences' page settings: the configuration's, with a navigation's own.
    func _applySettings(_ page: WKWebpagePreferences, to handle: any WebViewHandle) {
        guard let settable = handle as? any SettingsWebViewHandle else { return }
        let preferences = configuration.preferences
        let javaScript = page.allowsContentJavaScript && preferences._javaScriptEnabled
        settable.applySettings(WebPageSettings(javaScriptEnabled: javaScript, minimumFontSize: Int(preferences.minimumFontSize.rounded()),
                                               safeBrowsingEnabled: preferences.isFraudulentWebsiteWarningEnabled))
    }

    /// Asks the navigation delegate about an action, then calls `body` once with whether it may go ahead.
    private func _decide(_ action: WKNavigationAction, _ body: @escaping @MainActor (Bool) -> Void) {
        guard let delegate = navigationDelegate else { body(true); return }
        let once = _Once()
        let handler: @MainActor @Sendable (WKNavigationActionPolicy, WKWebpagePreferences) -> Void = { [weak self] policy, preferences in
            guard !once.done else { return }
            once.done = true
            if policy == .download, let self { self._download(action) }
            if policy == .allow, let self, let handle = self._handle { self._applySettings(preferences, to: handle) }
            body(policy == .allow)
        }
        delegate.webView(self, decidePolicyFor: action, preferences: configuration.defaultWebpagePreferences, decisionHandler: handler)
    }

    /// Makes the web view if needed and remembers the navigation for when its load starts; reports a failed
    /// load when there's no web view on this platform.
    private func _begin(_ navigation: WKNavigation, url: URL?, headers: [String: String] = [:]) {
        if url != nil { _url = url }
        _cancelInFlight()
        _headers = headers
        guard let handle = _webView() else {
            let error = _WebViewPlacement.unavailableError(url: url?.absoluteString)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.navigationDelegate?.webView(self, didFailProvisionalNavigation: navigation, withError: error)
                }
            }
            return
        }
        _applySettings(configuration.defaultWebpagePreferences, to: handle)
        _pending = navigation
    }

    /// A navigation the page started: Android needs the answer now, so when the delegate answers later, the
    /// navigation is cancelled and, if allowed, loaded again then (as a GET without the page's form data). One
    /// that comes while the app's load is still provisional is its redirect: it keeps that load's navigation and
    /// headers, and the navigation fails if the delegate cancels it.
    private func _shouldStart(_ url: String, _ type: WebNavigationType) -> Bool {
        guard navigationDelegate != nil, let u = URL(string: url) else { return true }
        let redirected = _committed ? nil : _current
        let headers = redirected != nil ? _headers : [:]
        var request = URLRequest(url: u)
        for (field, value) in headers { request.setValue(value, forHTTPHeaderField: field) }
        let navigationType: WKNavigationType
        switch type {
        case .linkClicked: navigationType = .linkActivated
        case .formSubmitted: navigationType = .formSubmitted
        default: navigationType = .other
        }
        let action = WKNavigationAction(request: request, navigationType: navigationType, webView: self,
                                        source: self.url.map { URLRequest(url: $0) })
        let id = _loadID
        var answer: Bool?
        var waiting = true
        _decide(action) { [weak self] allowed in
            guard let self else { return }
            if waiting {
                answer = allowed
                if !allowed { self._interrupted(redirected) }
                return
            }
            guard self._loadID == id else { return }
            if allowed {
                if let redirected, self._pending === redirected { self._redirecting = redirected }
                self._handle?.loadURL(url, headers: headers)
            } else {
                self._interrupted(redirected)
            }
        }
        waiting = false
        if answer == nil, let redirected {
            // Android ends the provisional load now: keep its navigation for the redirect's load.
            _current = nil
            _pending = redirected
        }
        return answer ?? false
    }

    /// The delegate cancelled a redirect: its navigation fails, as WebKit's frame load interrupted by a policy change.
    private func _interrupted(_ navigation: WKNavigation?) {
        guard let navigation, _current === navigation || _pending === navigation else { return }
        if _current === navigation { _current = nil }
        if _pending === navigation { _pending = nil }
        _redirecting = nil
        _isLoading = false
        _progress = 1
        let error = NSError(domain: "WebKitErrorDomain", code: 102,
                            userInfo: [NSLocalizedDescriptionKey: "Frame load interrupted"])
        navigationDelegate?.webView(self, didFailProvisionalNavigation: navigation, withError: error)
    }

    private func _started(_ url: String) {
        // A redirect of a provisional load (Android starts each step of the chain again).
        let redirect = _pending.map { $0 === _redirecting } ?? (_current != nil && !_committed)
        if redirect, let navigation = _pending ?? _current {
            if let u = URL(string: url) { _url = u }
            _pending = nil
            _redirecting = nil
            _current = navigation
            navigationDelegate?.webView(self, didReceiveServerRedirectForProvisionalNavigation: navigation)
            return
        }
        let navigation = _pending ?? WKNavigation()
        _pending = nil
        _current = navigation
        _committed = false
        _isLoading = true
        _progress = 0.1
        if let u = URL(string: url) {
            _url = u
            if let host = u.host { WKHTTPCookieStore.shared._visited(host: host, secure: u.scheme?.lowercased() == "https") }
        }
        navigationDelegate?.webView(self, didStartProvisionalNavigation: navigation)
    }

    private func _commit() {
        guard let navigation = _current, !_committed else { return }
        _committed = true
        navigationDelegate?.webView(self, didCommit: navigation)
    }

    private func _finished(_ url: String) {
        if let u = URL(string: url) { _url = u }
        _title = (_handle as? any ScriptingWebViewHandle)?.title ?? _title
        guard let navigation = _current else { return }
        // A hidden web view may never report its content as drawn: commit before finishing.
        _commit()
        _current = nil
        _isLoading = false
        _progress = 1
        navigationDelegate?.webView(self, didFinish: navigation)
    }

    private func _failed(_ url: String, _ error: NSError) {
        // A load the app replaced may still report its failure before the new one starts.
        // Android spells the URL as its network stack does, which may not be how the app did.
        if _current == nil, _pending != nil, let failed = URL(string: url),
           Self._canonical(failed) != _url.map(Self._canonical) { return }
        let navigation = _current ?? _pending ?? WKNavigation()
        let committed = _committed && _current != nil
        _current = nil
        _pending = nil
        _isLoading = false
        _progress = 1
        if committed {
            navigationDelegate?.webView(self, didFail: navigation, withError: error)
        } else {
            navigationDelegate?.webView(self, didFailProvisionalNavigation: navigation, withError: error)
        }
    }

    /// The URL as Android's network stack spells it: without its fragment, the scheme and host lowercased, a
    /// default port left out and an empty path made "/".
    static func _canonical(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let scheme = parts.scheme?.lowercased(),
              parts.host != nil else { return url.absoluteString.components(separatedBy: "#")[0] }
        parts.fragment = nil
        parts.scheme = scheme
        parts.host = parts.host?.lowercased()
        if (scheme == "https" && parts.port == 443) || (scheme == "http" && parts.port == 80) { parts.port = nil }
        if parts.percentEncodedPath.isEmpty { parts.percentEncodedPath = "/" }
        return parts.string ?? url.absoluteString
    }

    /// The renderer ended: the Android web view is dead, so it's dropped; the next load or `reload()` makes another.
    private func _renderProcessGone() {
        let handle = _handle
        _handle = nil
        _placement.handle = nil
        _current = nil
        _pending = nil
        _redirecting = nil
        _isLoading = false
        handle?.destroy()
        _endSchemeTasks()
        _failAsyncScripts()
        navigationDelegate?.webViewWebContentProcessDidTerminate(self)
    }

    // MARK: Scripts

    // `@preconcurrency` on the member too, not only from the class: otherwise, in a build that isn't whole-module,
    // subclasses in this module's other files refer to it by a symbol that keeps the closure's `@MainActor @Sendable`,
    // which the definition's symbol drops. (Subclasses in other modules aren't affected.)
    /// Runs a script in the page; the completion gets its result converted through JSON (`String`, `NSNumber`,
    /// `Bool`, arrays and dictionaries), nil for `null` or `undefined`, or an error when there's no web view.
    @preconcurrency open func evaluateJavaScript(_ javaScriptString: String, completionHandler: (@MainActor @Sendable (Any?, (any Error)?) -> Void)? = nil) {
        guard let handle = _webView() else {
            let error = WKError(.webViewInvalidated, userInfo: [NSLocalizedDescriptionKey: "Web views need AndroidKit's WebViewBridge"])
            DispatchQueue.main.async { MainActor.assumeIsolated { completionHandler?(nil, error) } }
            return
        }
        handle.evaluateJavaScript(javaScriptString) { json in
            MainActor.assumeIsolated { completionHandler?(Self._value(json), nil) }
        }
    }

    /// Runs a script in the page and returns its result, as `evaluateJavaScript(_:completionHandler:)` does.
    open func evaluateJavaScript(_ javaScriptString: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Any?, any Error>) in
            evaluateJavaScript(javaScriptString) { value, error in
                if let error { continuation.resume(throwing: error) } else { nonisolated(unsafe) let v = value; continuation.resume(returning: v) }
            }
        }
    }

    /// A script result's JSON text as a value; nil for `null` (Android reports `undefined` as `null` too).
    static func _value(_ json: String?) -> Any? {
        guard let json, json != "null", let value = try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)
        else { return nil }
        return value is NSNull ? nil : value
    }

    private func _receive(_ name: String, _ json: String) {
        if _receiveInternal(name, json) { return }
        let content = configuration.userContentController
        guard let (handler, world) = content._handler(named: name) else { return }
        let body = (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)) ?? NSNull()
        let frame = WKFrameInfo(webView: self, request: URLRequest(url: url ?? URL(string: "about:blank")!))
        handler.userContentController(content, didReceive: WKScriptMessage(body: body, webView: self, frameInfo: frame, name: name, world: world))
    }

    private func _dialog(_ kind: WebDialogKind, _ message: String, _ text: String?, _ done: @escaping (Bool, String?) -> Void) -> Bool {
        let frame = WKFrameInfo(webView: self, request: URLRequest(url: url ?? URL(string: "about:blank")!))
        nonisolated(unsafe) let done = done
        guard let delegate = uiDelegate else {
            // No delegate: dismissed and cancelled without showing anything, as on iOS.
            done(kind == .alert, nil)
            return true
        }
        switch kind {
        case .alert:
            let handler: @MainActor @Sendable () -> Void = { done(true, nil) }
            delegate.webView(self, runJavaScriptAlertPanelWithMessage: message, initiatedByFrame: frame, completionHandler: handler)
        case .confirm:
            let handler: @MainActor @Sendable (Bool) -> Void = { done($0, nil) }
            delegate.webView(self, runJavaScriptConfirmPanelWithMessage: message, initiatedByFrame: frame, completionHandler: handler)
        case .prompt:
            let handler: @MainActor @Sendable (String?) -> Void = { done($0 != nil, $0) }
            delegate.webView(self, runJavaScriptTextInputPanelWithPrompt: message, defaultText: text, initiatedByFrame: frame,
                             completionHandler: handler)
        }
        return true
    }

    // MARK: Downloads

    /// Downloads a request to a file; the completion gets the download to set a delegate on.
    open func startDownload(using request: URLRequest, completionHandler: @escaping @MainActor @Sendable (WKDownload) -> Void) {
        let download = WKDownload(request: request, webView: self, userInitiated: false)
        download._start()
        completionHandler(download)
    }

    open func startDownload(using request: URLRequest) async -> WKDownload {
        await withCheckedContinuation { continuation in
            startDownload(using: request) { download in
                nonisolated(unsafe) let download = download
                continuation.resume(returning: download)
            }
        }
    }

    /// Goes on with a download `cancel(_:)` stopped, from the data it gave.
    open func resumeDownload(fromResumeData resumeData: Data, completionHandler: @escaping @MainActor @Sendable (WKDownload) -> Void) {
        guard let resume = _DownloadResumeInfo(archived: resumeData) else {
            // iOS raises an invalid-argument exception here: data that isn't resume data is a programming error.
            preconditionFailure("WebKit: Invalid resume data")
        }
        let download = WKDownload(request: nil, webView: self, userInitiated: false)
        download._start(resuming: resume)
        completionHandler(download)
    }

    open func resumeDownload(fromResumeData resumeData: Data) async -> WKDownload {
        await withCheckedContinuation { continuation in
            resumeDownload(fromResumeData: resumeData) { download in
                nonisolated(unsafe) let download = download
                continuation.resume(returning: download)
            }
        }
    }

    /// The navigation delegate decided `.download`: the navigation becomes a download it's told of.
    func _download(_ action: WKNavigationAction) {
        let download = WKDownload(request: action.request, webView: self, userInitiated: action.navigationType == .linkActivated)
        navigationDelegate?.webView(self, navigationAction: action, didBecome: download)
        download._start()
    }

    // MARK: History

    var _history: WebHistory { (_handle as? any ExtendedWebViewHandle)?.history ?? WebHistory() }

    /// Goes to a page of the history; nil when it's no longer in it.
    @discardableResult open func go(to item: WKBackForwardListItem) -> WKNavigation? {
        guard let handle = _handle as? any ExtendedWebViewHandle, let steps = backForwardList._steps(to: item) else { return nil }
        guard steps != 0 else { return reload() }
        let navigation = _historyStep()
        handle.goBackOrForward(steps)
        return navigation
    }

    // MARK: Scripts

    /// Runs a script, as `evaluateJavaScript(_:completionHandler:)` does. Android has one frame and one world for
    /// scripts: the main frame's page.
    @preconcurrency open func evaluateJavaScript(_ javaScript: String, in frame: WKFrameInfo? = nil, in contentWorld: WKContentWorld,
                                                 completionHandler: (@MainActor @Sendable (Result<Any, any Error>) -> Void)? = nil) {
        evaluateJavaScript(javaScript) { value, error in
            if let error {
                completionHandler?(.failure(error))
            } else {
                nonisolated(unsafe) let value = value
                completionHandler?(Self._result(value))
            }
        }
    }

    @preconcurrency open func evaluateJavaScript(_ javaScript: String, in frame: WKFrameInfo? = nil, contentWorld: WKContentWorld) async throws -> Any? {
        try await evaluateJavaScript(javaScript)
    }

    /// A script's value for a completion that takes `Any`: `NSNull` for nil, which iOS reports as an unsupported
    /// result type.
    static func _result(_ value: Any?) -> Result<Any, any Error> {
        guard let value else { return .failure(WKError(.javaScriptResultTypeIsUnsupported)) }
        return .success(value)
    }

    /// Runs `functionBody` as the body of an async function whose parameters are `arguments`' keys, and gets the
    /// value it returns (or the promise it returns resolves to). The arguments go to the page through JSON, as
    /// strings, numbers, booleans, arrays, dictionaries, dates and null.
    @preconcurrency open func callAsyncJavaScript(_ functionBody: String, arguments: [String: Any] = [:], in frame: WKFrameInfo? = nil,
                                                  in contentWorld: WKContentWorld,
                                                  completionHandler: (@MainActor @Sendable (Result<Any, any Error>) -> Void)? = nil) {
        guard let handle = _webView(), handle is any ScriptingWebViewHandle else {
            let error = WKError(.webViewInvalidated, userInfo: [NSLocalizedDescriptionKey: "Web views need AndroidKit's WebViewBridge"])
            DispatchQueue.main.async { MainActor.assumeIsolated { completionHandler?(.failure(error)) } }
            return
        }
        var names: [String] = []
        var values: [String] = []
        for (name, value) in arguments.sorted(by: { $0.key < $1.key }) {
            guard let literal = Self._literal(value) else {
                let error = WKError(.javaScriptExceptionOccurred,
                                    userInfo: [NSLocalizedDescriptionKey: "The argument '\(name)' can't be sent to the page"])
                DispatchQueue.main.async { MainActor.assumeIsolated { completionHandler?(.failure(error)) } }
                return
            }
            names.append(name)
            values.append(literal)
        }
        _nextAsyncScript += 1
        let id = _nextAsyncScript
        _asyncScripts[id] = { result in completionHandler?(result) }
        let reply = Self._asyncReplyName
        let script = """
        (function(){var m=window.\(webMessageInterfaceName);\
        function done(o){try{m.post('\(reply)',JSON.stringify(o));}catch(e){m.post('\(reply)','{"id":\(id),"ok":false,"unsupported":true}');}}\
        var p;try{p=(async function(\(names.joined(separator: ","))){
        \(functionBody)
        }).call(window\(values.map { "," + $0 }.joined()));}catch(e){p=Promise.reject(e);}\
        p.then(function(v){done({id:\(id),ok:true,value:v===undefined?null:v});},\
        function(e){done({id:\(id),ok:false,message:String(e&&e.message||e)});});return 0;})()
        """
        handle.evaluateJavaScript(script) { _ in }
    }

    @preconcurrency open func callAsyncJavaScript(_ functionBody: String, arguments: [String: Any] = [:], in frame: WKFrameInfo? = nil,
                                                  contentWorld: WKContentWorld) async throws -> Any? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Any?, any Error>) in
            callAsyncJavaScript(functionBody, arguments: arguments, in: frame, in: contentWorld) { result in
                switch result {
                case .success(let value):
                    nonisolated(unsafe) let value = value
                    continuation.resume(returning: value is NSNull ? nil : value)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// The message name `callAsyncJavaScript` answers come back under.
    static let _asyncReplyName = "__androidKitAsyncReply"

    /// A value as a JavaScript literal; nil for one JSON can't carry.
    static func _literal(_ value: Any) -> String? {
        if value is NSNull { return "null" }
        if let date = value as? Date { return "new Date(\(date.timeIntervalSince1970 * 1000))" }
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// Messages WebKit itself posts: answers of `callAsyncJavaScript` and requests of replying handlers. Returns
    /// whether the message was one.
    func _receiveInternal(_ name: String, _ json: String) -> Bool {
        switch name {
        case Self._asyncReplyName:
            guard let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any], let id = o["id"] as? Int,
                  let completion = _asyncScripts.removeValue(forKey: id) else { return true }
            if o["ok"] as? Bool == true {
                completion(.success(o["value"] ?? NSNull()))
            } else if o["unsupported"] as? Bool == true {
                completion(.failure(WKError(.javaScriptResultTypeIsUnsupported)))
            } else {
                let message = (o["message"] as? String) ?? "A JavaScript exception occurred"
                completion(.failure(WKError(.javaScriptExceptionOccurred, userInfo: [NSLocalizedDescriptionKey: message])))
            }
            return true
        case WKUserContentController._replyRequestName:
            _replyRequest(json)
            return true
        default:
            return false
        }
    }

    /// A page posted to a replying handler: the handler's answer settles the page's promise.
    private func _replyRequest(_ json: String) {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any], let id = o["id"] as? Int,
              let name = o["name"] as? String else { return }
        let content = configuration.userContentController
        guard let (handler, world) = content._replyHandler(named: name) else { return }
        let frame = WKFrameInfo(webView: self, request: URLRequest(url: url ?? URL(string: "about:blank")!))
        let message = WKScriptMessage(body: o["body"] ?? NSNull(), webView: self, frameInfo: frame, name: name, world: world)
        let once = _ReplyOnce()
        handler.userContentController(content, didReceive: message) { [weak self] reply, error in
            guard !once.done, let self else { return }
            once.done = true
            let settle: String
            if let error {
                let text = Self._literal(error) ?? "\"\""
                settle = "e.no(new Error(\(text)))"
            } else {
                settle = "e.ok(\(reply.flatMap { Self._literal($0) } ?? "undefined"))"
            }
            let script = "(function(){var r=window.__androidKitReplies;var e=r&&r[\(id)];if(!e)return;delete r[\(id)];\(settle);})()"
            self._handle?.evaluateJavaScript(script) { _ in }
        }
    }

    /// The renderer ended: `callAsyncJavaScript` calls waiting for it fail.
    func _failAsyncScripts() {
        let waiting = _asyncScripts.values
        _asyncScripts = [:]
        for completion in waiting { completion(.failure(WKError(.webContentProcessTerminated))) }
    }

    // MARK: Search

    /// Finds the next match of `string` in the page and selects it (`window.find`).
    @preconcurrency open func find(_ string: String, configuration: WKFindConfiguration = .init(),
                                   completionHandler: @escaping @MainActor @Sendable (WKFindResult) -> Void) {
        guard let text = Self._literal(string) else {
            DispatchQueue.main.async { MainActor.assumeIsolated { completionHandler(WKFindResult(matchFound: false)) } }
            return
        }
        let script = "(function(){try{return window.find(\(text),\(configuration.caseSensitive),\(configuration.backwards),"
            + "\(configuration.wraps),false,false)===true;}catch(e){return false;}})()"
        evaluateJavaScript(script) { value, _ in
            completionHandler(WKFindResult(matchFound: (value as? Bool) ?? ((value as? NSNumber)?.boolValue ?? false)))
        }
    }

    @preconcurrency open func find(_ string: String, configuration: WKFindConfiguration = .init()) async throws -> WKFindResult {
        await withCheckedContinuation { continuation in
            find(string, configuration: configuration) { result in
                nonisolated(unsafe) let result = result
                continuation.resume(returning: result)
            }
        }
    }

    // MARK: Media

    /// The page's audio and video elements, for the media scripts.
    private static let _media = "Array.prototype.slice.call(document.querySelectorAll('audio,video'))"

    private func _mediaScript(_ body: String, _ completion: (@MainActor @Sendable () -> Void)?) {
        evaluateJavaScript("(function(){var all=\(Self._media);\(body)return 0;})()") { _, _ in completion?() }
    }

    /// Pauses every audio and video element of the page.
    open func pauseAllMediaPlayback(completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        _mediaScript("all.forEach(function(m){m.pause();});", completionHandler)
    }

    open func pauseAllMediaPlayback() async {
        await withCheckedContinuation { continuation in pauseAllMediaPlayback { continuation.resume() } }
    }

    /// Pauses the page's playing media and keeps it from playing until it's resumed with `false`, which plays again
    /// what was playing.
    open func setAllMediaPlaybackSuspended(_ suspended: Bool, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        if suspended {
            _mediaScript("""
            if(window.__androidKitSuspended)return 0;window.__androidKitSuspended=all.filter(function(m){return !m.paused;});\
            all.forEach(function(m){m.pause();});\
            window.__androidKitHold=function(e){if(window.__androidKitSuspended)e.target.pause();};\
            document.addEventListener('play',window.__androidKitHold,true);
            """, completionHandler)
        } else {
            _mediaScript("""
            var s=window.__androidKitSuspended;if(!s)return 0;window.__androidKitSuspended=null;\
            document.removeEventListener('play',window.__androidKitHold,true);s.forEach(function(m){m.play();});
            """, completionHandler)
        }
    }

    open func setAllMediaPlaybackSuspended(_ suspended: Bool) async {
        await withCheckedContinuation { continuation in setAllMediaPlaybackSuspended(suspended) { continuation.resume() } }
    }

    /// Whether the page's media plays: playing if any element plays, paused if there are elements and none plays.
    open func requestMediaPlaybackState(completionHandler: @escaping @MainActor @Sendable (WKMediaPlaybackState) -> Void) {
        let script = "(function(){if(window.__androidKitSuspended)return 3;var all=\(Self._media);if(!all.length)return 0;"
            + "return all.some(function(m){return !m.paused&&!m.ended;})?1:2;})()"
        evaluateJavaScript(script) { value, _ in
            let raw = (value as? Int) ?? (value as? NSNumber)?.intValue ?? 0
            completionHandler(WKMediaPlaybackState(rawValue: raw) ?? .none)
        }
    }

    open func requestMediaPlaybackState() async -> WKMediaPlaybackState {
        await withCheckedContinuation { continuation in requestMediaPlaybackState { continuation.resume(returning: $0) } }
    }

    /// Leaves full screen and picture in picture, where the page's media is shown.
    open func closeAllMediaPresentations(completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        _mediaScript("""
        if(document.fullscreenElement&&document.exitFullscreen)document.exitFullscreen();\
        if(document.pictureInPictureElement&&document.exitPictureInPicture)document.exitPictureInPicture();
        """, completionHandler)
    }

    open func closeAllMediaPresentations() async {
        await withCheckedContinuation { continuation in closeAllMediaPresentations { continuation.resume() } }
    }

    @available(*, deprecated, renamed: "closeAllMediaPresentations(completionHandler:)")
    open func closeAllMediaPresentations() {
        closeAllMediaPresentations(completionHandler: nil)
    }

    /// Always `.none`: Android's web view doesn't give pages the camera (WebKit grants no capture permission).
    open var cameraCaptureState: WKMediaCaptureState { .none }
    /// Always `.none`: Android's web view doesn't give pages the microphone.
    open var microphoneCaptureState: WKMediaCaptureState { .none }

    /// Nothing to change, as no page records from the camera.
    open func setCameraCaptureState(_ state: WKMediaCaptureState, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        DispatchQueue.main.async { completionHandler?() }
    }

    open func setCameraCaptureState(_ state: WKMediaCaptureState) async {
        await withCheckedContinuation { continuation in setCameraCaptureState(state) { continuation.resume() } }
    }

    /// Nothing to change, as no page records from the microphone.
    open func setMicrophoneCaptureState(_ state: WKMediaCaptureState, completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        DispatchQueue.main.async { completionHandler?() }
    }

    open func setMicrophoneCaptureState(_ state: WKMediaCaptureState) async {
        await withCheckedContinuation { continuation in setMicrophoneCaptureState(state) { continuation.resume() } }
    }

    /// Always `.notInFullscreen`: WebKit doesn't take pages full screen on Android.
    open var fullscreenState: WKWebView.FullscreenState { .notInFullscreen }

    /// Whether a page's element fills the screen.
    public enum FullscreenState: Int, Sendable {
        case notInFullscreen = 0
        case enteringFullscreen = 1
        case inFullscreen = 2
        case exitingFullscreen = 3
    }

    // MARK: Pictures of the page

    /// The visible page as an image: all of it, or the configuration's rect, at its width.
    open func takeSnapshot(with snapshotConfiguration: WKSnapshotConfiguration?,
                           completionHandler: @escaping @MainActor @Sendable (UIImage?, (any Error)?) -> Void) {
        let result = _snapshot(snapshotConfiguration)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                switch result {
                case .success(let image): completionHandler(image, nil)
                case .failure(let error): completionHandler(nil, error)
                }
            }
        }
    }

    open func takeSnapshot(configuration snapshotConfiguration: WKSnapshotConfiguration?) async throws -> UIImage {
        try _snapshot(snapshotConfiguration).get()
    }

    private func _snapshot(_ configuration: WKSnapshotConfiguration?) -> Result<UIImage, any Error> {
        let scale = window?.screen.scale ?? UIScreen.main.scale
        guard let handle = _handle as? any ExtendedWebViewHandle, let data = handle.capture(pdf: false),
              let page = UIImage(data: data, scale: scale) else {
            return .failure(WKError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The web view has no page to draw"]))
        }
        let rect = configuration?.rect ?? .null
        let area = rect.isNull || rect.isEmpty ? CGRect(origin: .zero, size: page.size) : rect
        let width = configuration?.snapshotWidth.map { CGFloat($0.doubleValue) } ?? area.width
        guard area != CGRect(origin: .zero, size: page.size) || width != area.width else { return .success(page) }
        let factor = area.width > 0 ? width / area.width : 1
        let size = CGSize(width: width, height: area.height * factor)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            page.draw(in: CGRect(x: -area.minX * factor, y: -area.minY * factor, width: page.size.width * factor,
                                 height: page.size.height * factor))
        }
        return .success(image)
    }

    /// The visible page as a one-page PDF. Android draws the part of the page that's shown, not the whole document.
    @preconcurrency open func createPDF(configuration: WKPDFConfiguration = .init(),
                                        completionHandler: @escaping @MainActor @Sendable (Result<Data, any Error>) -> Void) {
        let data = (_handle as? any ExtendedWebViewHandle)?.capture(pdf: true)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let data {
                    completionHandler(.success(data))
                } else {
                    completionHandler(.failure(WKError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The web view has no page to draw"])))
                }
            }
        }
    }

    @preconcurrency open func pdf(configuration: WKPDFConfiguration = .init()) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            createPDF(configuration: configuration) { continuation.resume(with: $0) }
        }
    }

    // MARK: The app's own responses

    /// Loads a file, letting the web view read files (Android has no per-folder access).
    @discardableResult open func loadFileRequest(_ request: URLRequest, allowingReadAccessTo readAccessURL: URL) -> WKNavigation {
        (_webView() as? any ScriptingWebViewHandle)?.setAllowsFileAccess(true)
        return load(request) ?? WKNavigation()
    }

    /// Shows `data` as the response to `request`, as if it had been loaded from the request's URL.
    @discardableResult open func loadSimulatedRequest(_ request: URLRequest, response: URLResponse, responseData data: Data) -> WKNavigation {
        let base = request.url ?? URL(string: "about:blank")!
        return load(data, mimeType: response.mimeType ?? "text/html", characterEncodingName: response.textEncodingName ?? "utf-8", baseURL: base)
            ?? WKNavigation()
    }

    @available(*, deprecated, renamed: "loadSimulatedRequest(_:response:responseData:)")
    @discardableResult open func loadSimulatedRequest(_ request: URLRequest, with response: URLResponse, responseData data: Data) -> WKNavigation {
        loadSimulatedRequest(request, response: response, responseData: data)
    }

    /// Shows HTML as the response to `request`, as if it had been loaded from the request's URL.
    @discardableResult open func loadSimulatedRequest(_ request: URLRequest, responseHTML string: String) -> WKNavigation {
        loadHTMLString(string, baseURL: request.url) ?? WKNavigation()
    }

    @available(*, deprecated, renamed: "loadSimulatedRequest(_:responseHTML:)")
    @discardableResult open func loadSimulatedRequest(_ request: URLRequest, withResponseHTML string: String) -> WKNavigation {
        loadSimulatedRequest(request, responseHTML: string)
    }

    // MARK: Viewport

    /// Kept for the API: the Android web view's page always fills its frame.
    open var minimumViewportInset: UIEdgeInsets { _minimumViewportInset }
    open var maximumViewportInset: UIEdgeInsets { _maximumViewportInset }

    open func setMinimumViewportInset(_ minimumViewportInset: UIEdgeInsets, maximumViewportInset: UIEdgeInsets) {
        _minimumViewportInset = minimumViewportInset
        _maximumViewportInset = maximumViewportInset
    }
}

/// Whether a handler that must run once has run.
private final class _Once: @unchecked Sendable {
    var done = false
}

/// Whether a reply has been sent.
private final class _ReplyOnce: @unchecked Sendable {
    var done = false
}
