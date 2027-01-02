import Testing
import Foundation
import UIKitPlatform
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

// WebKit's WKWebView over a fake Android web view: navigation policy and events, script messages, user scripts,
// script results, dialogs and a renderer that ends.

/// An Android web view with scripting, recording what it's told.
@MainActor final class FakeScriptingWebView: ScriptingWebViewHandle, SettingsWebViewHandle {
    var settings: [WebPageSettings] = []
    var frames: [(Int, Int, Int, Int)] = []
    var visible: [Bool] = []
    var loaded: [String] = []
    var headers: [[String: String]] = []
    var html: [(String, String?)] = []
    var scripts: [String] = []
    var scriptResults: [String?] = []
    var userScripts: [(start: [String], end: [String])] = []
    var scriptingEnabled = false
    var userAgent: String?
    var fileAccess = false
    var back = 0
    var history = false
    var destroyed = false
    var pageTitle: String?
    var shouldStartLoad: ((String, WebNavigationType) -> Bool)?
    var didStartLoad: ((String) -> Void)?
    var didFinishLoad: ((String) -> Void)?
    var didFailLoad: ((String, Int, String) -> Void)?
    var goBackInApp: (() -> Bool)?
    var didReceiveMessage: ((String, String) -> Void)?
    var runDialog: ((WebDialogKind, String, String?, @escaping (Bool, String?) -> Void) -> Bool)?
    var didClose: (() -> Void)?
    var didCommitLoad: ((String) -> Void)?
    var renderProcessGone: (() -> Void)?

    func setFrame(x: Int, y: Int, width: Int, height: Int) { frames.append((x, y, width, height)) }
    func setVisible(_ visible: Bool) { self.visible.append(visible) }
    func loadURL(_ url: String, headers: [String: String]) {
        loaded.append(url)
        self.headers.append(headers)
    }
    func loadHTML(_ html: String, baseURL: String?, mimeType: String, encoding: String) { self.html.append((html, baseURL)) }
    func goBack() { back += 1 }
    func goForward() {}
    func reload() {}
    func stopLoading() {}
    func evaluateJavaScript(_ script: String, completion: @escaping (String?) -> Void) {
        scripts.append(script)
        let result = scriptResults.isEmpty ? "null" : scriptResults.removeFirst()
        DispatchQueue.main.async { completion(result) }
    }
    func setScalesPageToFit(_ scales: Bool) {}
    func setMediaPlaybackRequiresUserGesture(_ requires: Bool) {}
    var canGoBack: Bool { history }
    var canGoForward: Bool { false }
    var currentURL: String? { loaded.last }
    func destroy() { destroyed = true }
    func enableScripting() { scriptingEnabled = true }
    func setUserScripts(atStart: [String], atEnd: [String]) { userScripts.append((atStart, atEnd)) }
    var title: String? { pageTitle }
    func setUserAgent(_ userAgent: String?) { self.userAgent = userAgent }
    func setAllowsFileAccess(_ allows: Bool) { fileAccess = allows }
    func setInspectable(_ inspectable: Bool) {}
    func applySettings(_ settings: WebPageSettings) { self.settings.append(settings) }
}

@MainActor final class FakeScriptingWebViews: WebViewService {
    var made: [FakeScriptingWebView] = []
    func makeWebView() -> (any WebViewHandle)? {
        let v = FakeScriptingWebView()
        made.append(v)
        return v
    }
}

// The call shapes apps use, written as an app would: conformances in extensions, a navigation delegate method in
// the UI delegate's extension, implicitly unwrapped navigations, and handlers registered on the configuration.
final class PageController: UIViewController {
    var webView: WKWebView?
    var events: [String] = []
    var policy: WKNavigationActionPolicy = .allow
    var messages: [WKScriptMessage] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        let webView = WKWebView(frame: view.frame, configuration: WKWebViewConfiguration())
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.alpha = 0.0
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.configuration.userContentController.add(self, name: "observer")
        #if DEBUG
        webView.isInspectable = true
        #endif
        self.webView = webView
        view.addSubview(webView)
        view.sendSubviewToBack(webView)
    }
}

extension PageController: WKUIDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        events.append("finish")
        webView.alpha = 1.0
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        events.append("confirm \(message)")
        completionHandler(true)
    }
}

extension PageController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        events.append("decide \(navigationAction.request.url?.absoluteString ?? "") \(navigationAction.navigationType.rawValue)")
        decisionHandler(policy)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { events.append("start") }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { events.append("commit") }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        events.append("fail \((error as NSError).code)")
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        events.append("provisional \((error as NSError).code)")
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { events.append("terminated") }
}

extension PageController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        messages.append(message)
    }
}

/// A non-view object that keeps a hidden web view and listens to what its pages post.
final class HiddenListener: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var bodies: [Any] = []
    var failures: [Int] = []

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        bodies.append(message.body)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failures.append((error as NSError).code)
    }
}

/// A navigation delegate that answers later and records each step with its navigation.
final class LateAnswers: NSObject, WKNavigationDelegate {
    var pending: [(String, @MainActor @Sendable (WKNavigationActionPolicy) -> Void)] = []
    var events: [String] = []
    var navigations: [ObjectIdentifier] = []

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        pending.append((navigationAction.request.url?.absoluteString ?? "", decisionHandler))
    }

    func answer(_ url: String, _ policy: WKNavigationActionPolicy) {
        pending.first { $0.0 == url }?.1(policy)
    }

    private func note(_ event: String, _ navigation: WKNavigation?) {
        events.append(event)
        if let navigation { navigations.append(ObjectIdentifier(navigation)) }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { note("start", navigation) }
    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        note("redirect", navigation)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { note("finish", navigation) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        note("fail \((error as NSError).code)", navigation)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        note("provisional \((error as NSError).code)", navigation)
    }
}

/// Delegates written against older SDKs, whose completions are plain closures.
final class OlderSDKDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    var asked = 0
    var confirms = 0

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        asked += 1
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        confirms += 1
        completionHandler(true)
    }
}

/// The older shape with preferences.
final class OlderSDKPreferencesDelegate: NSObject, WKNavigationDelegate {
    var asked = 0

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        asked += 1
        decisionHandler(.cancel, preferences)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct WebKitTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.1) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func withFakes<T>(_ body: (FakeScriptingWebViews) async throws -> T) async rethrows -> T {
        let fake = FakeScriptingWebViews()
        DocumentServicesOverride.webViews = fake
        defer { DocumentServicesOverride.webViews = nil }
        return try await body(fake)
    }

    @Test func loadsAfterThePolicyAndReportsEachStep() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            let web = try #require(page.webView)
            let navigation = web.load(URLRequest(url: URL(string: "https://example.com/a")!))
            #expect(navigation != nil)
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/a"])
            #expect(handle.scriptingEnabled)
            #expect(page.events == ["decide https://example.com/a -1"])
            handle.didStartLoad?("https://example.com/a")
            #expect(web.isLoading)
            #expect(web.estimatedProgress < 1)
            handle.pageTitle = "A page"
            handle.didFinishLoad?("https://example.com/a")
            #expect(page.events == ["decide https://example.com/a -1", "start", "commit", "finish"])
            #expect(!web.isLoading && web.estimatedProgress == 1)
            #expect(web.url?.absoluteString == "https://example.com/a")
            #expect(web.title == "A page")
            #expect(web.alpha == 1)
            #expect(web.hasOnlySecureContent)
            // A second finish without a start (a fragment change) isn't another navigation.
            handle.didFinishLoad?("https://example.com/a#b")
            #expect(page.events.filter { $0 == "finish" }.count == 1)
        }
    }

    @Test func aCancelledLoadNeverReachesTheWebView() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            page.policy = .cancel
            page.webView?.load(URLRequest(url: URL(string: "https://example.com/")!))
            #expect(fake.made.isEmpty || fake.made[0].loaded.isEmpty)
        }
    }

    @Test func pageNavigationsAskTheDelegateNowOrLater() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            let web = try #require(page.webView)
            web.loadHTMLString("<a href='https://example.com/next'>next</a>", baseURL: URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            #expect(handle.html.first?.1 == "https://example.com/")
            #expect(handle.shouldStartLoad?("https://example.com/next", .linkClicked) == true)
            #expect(page.events.last == "decide https://example.com/next 0")
            page.policy = .cancel
            #expect(handle.shouldStartLoad?("https://example.com/blocked", .other) == false)

            // A delegate that answers later: the navigation is held back, then loaded once allowed.
            final class Later: NSObject, WKNavigationDelegate {
                var pending: (@MainActor @Sendable (WKNavigationActionPolicy) -> Void)?
                func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                             decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
                    pending = decisionHandler
                }
            }
            let later = Later()
            web.navigationDelegate = later
            #expect(handle.shouldStartLoad?("https://example.com/slow", .linkClicked) == false)
            later.pending?(.allow)
            later.pending?(.allow)
            #expect(handle.loaded == ["https://example.com/slow"])
        }
    }

    @Test func failuresBeforeAndAfterCommit() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            let web = try #require(page.webView)
            web.load(URLRequest(url: URL(string: "https://nowhere.invalid/")!))
            let handle = try #require(fake.made.first)
            handle.didStartLoad?("https://nowhere.invalid/")
            handle.didFailLoad?("https://nowhere.invalid/", -2, "no host")
            #expect(page.events.last == "provisional \(NSURLErrorCannotFindHost)")
            #expect(!web.isLoading)
            web.load(URLRequest(url: URL(string: "https://example.com/")!))
            handle.didStartLoad?("https://example.com/")
            handle.didCommitLoad?("https://example.com/")
            handle.didFailLoad?("https://example.com/", -8, "timed out")
            #expect(page.events.suffix(2) == ["commit", "fail \(NSURLErrorTimedOut)"])

            // A certificate the device doesn't trust (WebViewBridge's -100 minus SslError.SSL_UNTRUSTED), as behind
            // a TLS-inspecting proxy, fails the load as on iOS.
            web.load(URLRequest(url: URL(string: "https://untrusted.example/")!))
            handle.didFailLoad?("https://untrusted.example/", -103, "untrusted")
            #expect(page.events.last == "provisional \(NSURLErrorServerCertificateUntrusted)")

            // Android reports the URL as its network stack spells it, which may differ from the app's spelling.
            page.events = []
            web.load(URLRequest(url: URL(string: "https://Untrusted.example:443")!))
            handle.didFailLoad?("https://untrusted.example/", -103, "untrusted")
            #expect(page.events.last == "provisional \(NSURLErrorServerCertificateUntrusted)")
            #expect(WKWebView._canonical(URL(string: "HTTP://A.example:80?q#f")!) == "http://a.example/?q")
            #expect(WKWebView._canonical(URL(string: "https://a.example:8443/P")!) == "https://a.example:8443/P")
            #expect(WKWebView._canonical(URL(string: "about:blank#x")!) == "about:blank")
            #expect(_WebViewPlacement.urlError(androidCode: -101, message: "", url: nil).code == NSURLErrorServerCertificateHasBadDate)
            #expect(_WebViewPlacement.urlError(androidCode: -100, message: "", url: nil).code == NSURLErrorServerCertificateNotYetValid)
            #expect(_WebViewPlacement.urlError(androidCode: -102, message: "", url: nil).code == NSURLErrorServerCertificateUntrusted)
        }
    }

    @MainActor @Test func settingNilPreferencesPutsBackDefaults() {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.defaultWebpagePreferences = nil
        let preferences: WKWebpagePreferences? = configuration.defaultWebpagePreferences
        #expect(preferences?.allowsContentJavaScript == true)
    }

    @Test func pagesPostToMessageHandlersAndGetTheAppsScripts() async throws {
        try await withFakes { fake in
            let listener = HiddenListener()
            let configuration = WKWebViewConfiguration()
            configuration.userContentController.add(listener, name: "events")
            configuration.userContentController.addUserScript(
                WKUserScript(source: "window.early = 1;", injectionTime: .atDocumentStart, forMainFrameOnly: false))
            configuration.userContentController.addUserScript(
                WKUserScript(source: "window.late = 1;", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            let web = WKWebView(frame: .zero, configuration: configuration)
            web.isHidden = true
            web.navigationDelegate = listener
            web.load(URLRequest(url: URL(string: "https://example.com/listen")!))
            let handle = try #require(fake.made.first)
            let scripts = try #require(handle.userScripts.last)
            #expect(scripts.start.count == 2)
            #expect(scripts.start[0].contains("\"events\"") && scripts.start[0].contains(webMessageInterfaceName))
            #expect(scripts.start[1] == "window.early = 1;")
            #expect(scripts.end == ["window.late = 1;"])

            handle.didReceiveMessage?("events", "\"{\\\"kind\\\":\\\"ready\\\"}\"")
            handle.didReceiveMessage?("events", "{\"n\":2,\"list\":[true,null]}")
            handle.didReceiveMessage?("other", "1")
            #expect(listener.bodies.count == 2)
            #expect(listener.bodies.first as? String == "{\"kind\":\"ready\"}")
            let object = try #require(listener.bodies.last as? [String: Any])
            #expect((object["n"] as? NSNumber)?.intValue == 2)

            // Removing the handler updates the page's handlers now, and the scripts for the next page.
            configuration.userContentController.removeScriptMessageHandler(forName: "events")
            #expect(handle.userScripts.last?.start == ["window.early = 1;"])
            #expect(handle.scripts.last?.contains("messageHandlers={}") == true)
            handle.didReceiveMessage?("events", "1")
            #expect(listener.bodies.count == 2)
            #expect(handle.visible.isEmpty || handle.visible.last == false)
        }
    }

    // Android's web view runs scripts only once a page has started, after the page's own early scripts: HTML the
    // app loads itself gets the document-start scripts written in first, so an inline script can post a message.
    @Test func htmlTheAppLoadsGetsTheStartScriptsAheadOfItsOwn() async throws {
        try await withFakes { fake in
            let listener = HiddenListener()
            let configuration = WKWebViewConfiguration()
            configuration.userContentController.add(listener, name: "events")
            configuration.userContentController.addUserScript(
                WKUserScript(source: "window.early = '</script>';", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            configuration.userContentController.addUserScript(
                WKUserScript(source: "window.late = 1;", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            let web = WKWebView(frame: .zero, configuration: configuration)
            web.loadHTMLString("<!-- c --><!DOCTYPE html><html><body><script>go()</script></body></html>", baseURL: nil)
            let handle = try #require(fake.made.first)
            let html = try #require(handle.html.last?.0)
            #expect(html.hasPrefix("<!-- c --><!DOCTYPE html><script>window.__androidKitStarted=true;</script><script>"))
            let handlers = try #require(html.range(of: "messageHandlers=h"))
            let early = try #require(html.range(of: "<script>window.early = '<\\/script>';</script>"))
            let page = try #require(html.range(of: "<html><body><script>go()</script>"))
            #expect(handlers.upperBound < early.lowerBound && early.upperBound <= page.lowerBound)
            #expect(!html.contains("window.late"))

            // A byte order mark stays first, ahead of the doctype, so the page stays in standards mode.
            web.loadHTMLString("\u{FEFF}<!DOCTYPE html><html></html>", baseURL: nil)
            #expect(handle.html.last?.0.hasPrefix("\u{FEFF}<!DOCTYPE html><script>") == true)

            // Other kinds of data, XHTML included (which allows nothing outside its root element), and HTML without
            // start scripts, load as they are.
            web.load(Data("{\"a\":1}".utf8), mimeType: "application/json", characterEncodingName: "utf-8", baseURL: URL(string: "https://example.com/")!)
            #expect(handle.html.last?.0 == "{\"a\":1}")
            let xhtml = "<?xml version=\"1.0\"?><!DOCTYPE html><html xmlns=\"http://www.w3.org/1999/xhtml\"><body/></html>"
            web.load(Data(xhtml.utf8), mimeType: "application/xhtml+xml", characterEncodingName: "utf-8", baseURL: URL(string: "https://example.com/")!)
            #expect(handle.html.last?.0 == xhtml)
            let plain = WKWebView(frame: .zero)
            plain.loadHTMLString("<p>x</p>", baseURL: nil)
            #expect(fake.made.last?.html.last?.0 == "<p>x</p>")
        }
    }

    @Test func scriptResultsConvertFromJSON() async throws {
        try await withFakes { fake in
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            web.loadHTMLString("<p>x</p>", baseURL: nil)
            let handle = try #require(fake.made.first)
            handle.scriptResults = ["{\"a\":[1,2]}", "\"text\"", "null"]
            var first: Any?
            web.evaluateJavaScript("({a: [1, 2]})") { value, _ in first = value }
            try await wait()
            #expect(((first as? [String: Any])?["a"] as? [Any])?.count == 2)
            let text = try await web.evaluateJavaScript("'text'")
            #expect(text as? String == "text")
            let none = try await web.evaluateJavaScript("void 0")
            #expect(none == nil)
            #expect(handle.scripts.suffix(3) == ["({a: [1, 2]})", "'text'", "void 0"])
        }
    }

    @Test func dialogsGoToTheUIDelegate() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            let web = try #require(page.webView)
            web.load(URLRequest(url: URL(string: "https://example.com/")!))
            let handle = try #require(fake.made.first)
            var answer: (Bool, String?)?
            #expect(handle.runDialog?(.confirm, "Sure?", nil) { answer = ($0, $1) } == true)
            #expect(page.events.last == "confirm Sure?")
            #expect(answer?.0 == true)
            // The page controller doesn't implement prompts: cancelled, as on iOS.
            #expect(handle.runDialog?(.prompt, "Name?", "x") { answer = ($0, $1) } == true)
            #expect(answer?.0 == false && answer?.1 == nil)
            web.uiDelegate = nil
            #expect(handle.runDialog?(.alert, "Hi", nil) { answer = ($0, $1) } == true)
            #expect(answer?.0 == true)
        }
    }

    @Test func anEndedRendererIsReplacedOnReload() async throws {
        try await withFakes { fake in
            let page = PageController()
            _ = window(page)
            let web = try #require(page.webView)
            web.load(URLRequest(url: URL(string: "https://example.com/r")!))
            let first = try #require(fake.made.first)
            first.didStartLoad?("https://example.com/r")
            first.renderProcessGone?()
            #expect(first.destroyed)
            #expect(page.events.last == "terminated")
            #expect(!web.isLoading)
            web.reload()
            #expect(fake.made.count == 2)
            #expect(fake.made[1].loaded == ["https://example.com/r"])
        }
    }

    @Test func withoutTheJavaHelperLoadsFail() async throws {
        let listener = HiddenListener()
        let web = WKWebView(frame: .zero)
        web.navigationDelegate = listener
        web.load(URLRequest(url: URL(string: "https://example.com/")!))
        var error: (any Error)?
        web.evaluateJavaScript("1") { _, e in error = e }
        try await wait()
        #expect(listener.failures == [NSURLErrorUnsupportedURL])
        #expect((error as? WKError)?.code == .webViewInvalidated)
    }

    @Test func placementFollowsTheViewAndBackGoesThroughTheApp() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            let w = window(root)
            let web = WKWebView(frame: CGRect(x: 10, y: 20, width: 100, height: 50), configuration: WKWebViewConfiguration())
            root.view.addSubview(web)
            web.customUserAgent = "Agent/1"
            web.load(URLRequest(url: URL(string: "https://example.com/")!))
            let handle = try #require(fake.made.first)
            #expect(handle.userAgent == "Agent/1")
            w.layoutIfNeeded()
            web.layoutIfNeeded()
            let scale = w.screen.scale
            let frame = try #require(handle.frames.last)
            #expect(frame.0 == Int((10 * scale).rounded()) && frame.2 == Int((100 * scale).rounded()))
            #expect(handle.visible.last == true)
            web.alpha = 0
            web.layoutSubviews()
            #expect(handle.visible.last == false)

            handle.history = true
            _ = handle.goBackInApp?()
            #expect(handle.back == 0)
            web._backGoesBackInHistory = true
            #expect(handle.goBackInApp?() == true)
            #expect(handle.back == 1)
            #expect(web.goBack() != nil)
            web.removeFromSuperview()
        }
    }

    @Test func fileLoadsAllowFileAccess() async throws {
        try await withFakes { fake in
            let web = WKWebView(frame: .zero)
            let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page.html")
            web.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
            let handle = try #require(fake.made.first)
            #expect(handle.fileAccess)
            #expect(handle.loaded == [file.absoluteString])
            #expect(WKWebView.handlesURLScheme("HTTPS") && !WKWebView.handlesURLScheme("tel"))
        }
    }

    @Test func preferencesBecomeTheWebViewsSettings() async throws {
        try await withFakes { fake in
            let configuration = WKWebViewConfiguration()
            configuration.preferences.minimumFontSize = 12
            configuration.preferences.isFraudulentWebsiteWarningEnabled = false
            let web = WKWebView(frame: .zero, configuration: configuration)
            web.load(URLRequest(url: URL(string: "https://example.com/")!))
            let handle = try #require(fake.made.first)
            #expect(handle.settings.last == WebPageSettings(javaScriptEnabled: true, minimumFontSize: 12, safeBrowsingEnabled: false))
            // A navigation's preferences, as the delegate answers, apply to it.
            web.configuration.defaultWebpagePreferences.allowsContentJavaScript = false
            web.load(URLRequest(url: URL(string: "https://example.com/b")!))
            #expect(handle.settings.last?.javaScriptEnabled == false)
        }
    }

    @Test func delegatesWithTheOlderSDKsShapesAreAsked() async throws {
        try await withFakes { fake in
            let delegate = OlderSDKDelegate()
            let web = WKWebView(frame: .zero)
            web.navigationDelegate = delegate
            web.uiDelegate = delegate
            web.load(URLRequest(url: URL(string: "https://example.com/blocked")!))
            #expect(delegate.asked == 1)
            #expect(fake.made.isEmpty || fake.made[0].loaded.isEmpty)
            let withPreferences = OlderSDKPreferencesDelegate()
            web.navigationDelegate = withPreferences
            web.load(URLRequest(url: URL(string: "https://example.com/blocked")!))
            #expect(withPreferences.asked == 1)
            #expect(fake.made.isEmpty || fake.made[0].loaded.isEmpty)

            web.navigationDelegate = nil
            web.load(URLRequest(url: URL(string: "https://example.com/")!))
            let handle = try #require(fake.made.first)
            var answer: Bool?
            #expect(handle.runDialog?(.confirm, "Sure?", nil) { accepted, _ in answer = accepted } == true)
            #expect(delegate.confirms == 1 && answer == true)
        }
    }

    @Test func aNewLoadReplacesOnesStillDecidingOrLoading() async throws {
        try await withFakes { fake in
            let delegate = LateAnswers()
            let web = WKWebView(frame: .zero)
            web.navigationDelegate = delegate
            let a = try #require(web.load(URLRequest(url: URL(string: "https://example.com/a")!)))
            let b = try #require(web.load(URLRequest(url: URL(string: "https://example.com/b")!)))
            delegate.answer("https://example.com/b", .allow)
            delegate.answer("https://example.com/a", .allow)
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/b"])
            handle.didStartLoad?("https://example.com/b")
            handle.didFinishLoad?("https://example.com/b")
            #expect(delegate.events == ["start", "finish"])
            #expect(delegate.navigations == [ObjectIdentifier(b), ObjectIdentifier(b)])
            _ = a

            // A load replacing one that started ends it as cancelled.
            let c = try #require(web.load(URLRequest(url: URL(string: "https://example.com/c")!)))
            delegate.answer("https://example.com/c", .allow)
            handle.didStartLoad?("https://example.com/c")
            let d = try #require(web.load(URLRequest(url: URL(string: "https://example.com/d")!)))
            delegate.answer("https://example.com/d", .allow)
            #expect(delegate.events.suffix(2) == ["start", "provisional \(NSURLErrorCancelled)"])
            #expect(delegate.navigations.last == ObjectIdentifier(c))
            // The replaced load's late failure isn't the new one's.
            handle.didFailLoad?("https://example.com/c", -6, "aborted")
            handle.didStartLoad?("https://example.com/d")
            #expect(delegate.events.last == "start")
            #expect(delegate.navigations.last == ObjectIdentifier(d))
        }
    }

    @Test func redirectsKeepTheNavigationAndHeaders() async throws {
        try await withFakes { fake in
            let delegate = LateAnswers()
            let web = WKWebView(frame: .zero)
            web.navigationDelegate = delegate
            var request = URLRequest(url: URL(string: "https://example.com/a")!)
            request.setValue("1", forHTTPHeaderField: "X-Test")
            let a = try #require(web.load(request))
            delegate.answer("https://example.com/a", .allow)
            let handle = try #require(fake.made.first)
            handle.didStartLoad?("https://example.com/a")
            // The delegate answers the redirect later: loaded again with the load's headers, as the same navigation.
            #expect(handle.shouldStartLoad?("https://example.com/c", .other) == false)
            handle.didFinishLoad?("https://example.com/a")
            delegate.answer("https://example.com/c", .allow)
            #expect(handle.loaded.last == "https://example.com/c")
            #expect(handle.headers.last == ["X-Test": "1"])
            handle.didStartLoad?("https://example.com/c")
            handle.didFinishLoad?("https://example.com/c")
            #expect(delegate.events == ["start", "redirect", "finish"])
            #expect(Set(delegate.navigations) == [ObjectIdentifier(a)])

            // A redirect the delegate cancels ends its load.
            let e = try #require(web.load(URLRequest(url: URL(string: "https://example.com/e")!)))
            delegate.answer("https://example.com/e", .allow)
            handle.didStartLoad?("https://example.com/e")
            #expect(handle.shouldStartLoad?("https://example.com/f", .other) == false)
            delegate.answer("https://example.com/f", .cancel)
            #expect(delegate.events.last == "provisional 102")
            #expect(delegate.navigations.last == ObjectIdentifier(e))
            #expect(!web.isLoading)
        }
    }

    @Test func errorCodesMatchInCatch() {
        let error: any Error = WKError(.javaScriptExceptionOccurred)
        var matched = false
        switch error {
        case WKError.javaScriptExceptionOccurred: matched = true
        default: break
        }
        #expect(matched)
        #expect((error as NSError).domain == WKErrorDomain)
        #expect((error as NSError).code == 4)
    }
}
}
