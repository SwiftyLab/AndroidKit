import Foundation
import UIKit
@_spi(AndroidKit) import WebKit
import UIKitPlatform
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif

/// Shows a web page in the browser's in-app tab: Android's Custom Tabs, which Chrome and most other browsers
/// provide (a browser without them opens the page as usual). Present it as on iOS; while the tab is open the
/// controller stays presented, see-through, over its presenter, and when the user comes back from the tab it
/// dismisses itself and tells its delegate `safariViewControllerDidFinish(_:)`.
///
/// When no browser takes the page (none is installed, or the platform can't start activities), the controller
/// shows it itself instead: a bar with the dismiss button and the page's host over a `WKWebView`.
@preconcurrency @MainActor open class SFSafariViewController: UIViewController {
    /// How the controller looks and behaves, fixed when it's made.
    @preconcurrency @MainActor open class Configuration: NSObject {
        /// Kept for the API: Custom Tabs have no reader mode.
        open var entersReaderIfAvailable = false
        /// Whether the browser's toolbar hides as the page scrolls.
        open var barCollapsingEnabled = true

        public override init() { super.init() }

        func _copy() -> Configuration {
            let copy = Configuration()
            copy.entersReaderIfAvailable = entersReaderIfAvailable
            copy.barCollapsingEnabled = barCollapsingEnabled
            return copy
        }
    }

    /// The title of the button that closes the page. Custom Tabs always show a close (×) button.
    public enum DismissButtonStyle: Int, Sendable {
        case done = 0, close, cancel
    }

    open weak var delegate: (any SFSafariViewControllerDelegate)?
    /// The browser toolbar's color (Custom Tabs' toolbar color), and the in-app bar's.
    open var preferredBarTintColor: UIColor? {
        didSet { _styleBar() }
    }
    /// The in-app bar's button color. Custom Tabs pick their icons' color to contrast with the toolbar.
    open var preferredControlTintColor: UIColor? {
        didSet { _styleBar() }
    }
    open var dismissButtonStyle: DismissButtonStyle = .done {
        didSet { _styleBar() }
    }
    /// A copy of the configuration the controller was made with.
    open var configuration: Configuration { _configuration._copy() }

    private let _url: URL
    private let _configuration: Configuration
    private var _started = false
    private var _finished = false
    /// The browser's tab is open: the app went to the background for it, or will.
    private var _inBrowser = false
    private var _leftApp = false
    private var _observers: [NSObjectProtocol] = []
    private var _bar: UIView?
    private var _doneButton: UIButton?
    private var _titleLabel: UILabel?
    private var _webView: WKWebView?
    private var _navigator: _InAppNavigator?

    /// Opens an http or https URL. Like iOS, stops the app for any other scheme.
    public init(url URL: URL, configuration: Configuration) {
        let scheme = URL.scheme?.lowercased()
        precondition(scheme == "http" || scheme == "https",
                     "SafariServices: SFSafariViewController only opens http and https URLs, not \(URL.absoluteString)")
        _url = URL
        _configuration = configuration._copy()
        super.init(nibName: nil, bundle: nil)
        if BrowserServiceOverride.current != nil {
            // Over the presenter, so coming back from the browser shows the app as it was.
            modalPresentationStyle = .overFullScreen
            modalTransitionStyle = .crossDissolve
        } else {
            modalPresentationStyle = .fullScreen
        }
    }

    public convenience init(url URL: URL) {
        self.init(url: URL, configuration: Configuration())
    }

    @available(*, deprecated, message: "Use init(url:configuration:)")
    public convenience init(url URL: URL, entersReaderIfAvailable: Bool) {
        let configuration = Configuration()
        configuration.entersReaderIfAvailable = entersReaderIfAvailable
        self.init(url: URL, configuration: configuration)
    }

    /// Can't be decoded, as on iOS: returns nil.
    public required init?(coder: NSCoder) {
        return nil
    }

    deinit {
        for observer in _observers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: Appearance

    open override func loadView() {
        let v = UIView(frame: UIScreen.main.bounds)
        v.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        view = v
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        if _openInBrowser() { return }
        _showInApp()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        _layoutInApp()
    }

    // MARK: The browser's tab

    private func _openInBrowser() -> Bool {
        guard let browser = BrowserServiceOverride.current else { return false }
        let request = BrowserTabRequest(url: _url.absoluteString, toolbarColor: preferredBarTintColor.map { Self._argb($0, traitCollection) },
                                        showsTitle: true, hidesToolbarOnScroll: _configuration.barCollapsingEnabled)
        guard browser.openTab(request) else { return false }
        _inBrowser = true
        let center = NotificationCenter.default
        _observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?._leftApp = true }
        })
        _observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self._inBrowser, self._leftApp else { return }
                self._finish(animated: false)
            }
        })
        return true
    }

    /// A color as ARGB, resolved for the traits.
    static func _argb(_ color: UIColor, _ traits: UITraitCollection) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(a) << 24 | byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    // MARK: In the app

    private func _showInApp() {
        view.backgroundColor = .systemBackground
        let bar = UIView()
        let done = UIButton(type: .system)
        done.addAction(UIAction { [weak self] _ in self?._finish(animated: true) }, for: .touchUpInside)
        let title = UILabel()
        title.textAlignment = .center
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.text = _url.host
        bar.addSubview(done)
        bar.addSubview(title)
        let separator = UIView()
        separator.backgroundColor = .separator
        separator.tag = 1
        bar.addSubview(separator)

        let web = WKWebView(frame: view.bounds, configuration: WKWebViewConfiguration())
        web._backGoesBackInHistory = true
        let navigator = _InAppNavigator(controller: self)
        web.navigationDelegate = navigator
        view.addSubview(web)
        view.addSubview(bar)
        _bar = bar
        _doneButton = done
        _titleLabel = title
        _webView = web
        _navigator = navigator
        _styleBar()
        _layoutInApp()
        web.load(URLRequest(url: _url))
    }

    private func _styleBar() {
        guard let bar = _bar, let done = _doneButton else { return }
        bar.backgroundColor = preferredBarTintColor ?? .secondarySystemBackground
        done.tintColor = preferredControlTintColor
        let titles: [DismissButtonStyle: String] = [.done: "Done", .close: "Close", .cancel: "Cancel"]
        done.setTitle(titles[dismissButtonStyle], for: .normal)
        done.titleLabel?.font = .systemFont(ofSize: 17, weight: dismissButtonStyle == .done ? .semibold : .regular)
    }

    private func _layoutInApp() {
        guard let bar = _bar, let done = _doneButton, let title = _titleLabel, let web = _webView else { return }
        let bounds = view.bounds
        let top = view.safeAreaInsets.top
        let height: CGFloat = 44
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: top + height)
        let doneWidth = max(done.sizeThatFits(CGSize(width: 200, height: height)).width, 44)
        done.frame = CGRect(x: 8 + view.safeAreaInsets.left, y: top, width: doneWidth, height: height)
        let inset = done.frame.maxX + 8
        title.frame = CGRect(x: inset, y: top, width: max(0, bounds.width - 2 * inset), height: height)
        bar.viewWithTag(1)?.frame = CGRect(x: 0, y: bar.bounds.height - 0.5, width: bounds.width, height: 0.5)
        web.frame = CGRect(x: 0, y: bar.frame.maxY, width: bounds.width, height: max(0, bounds.height - bar.frame.maxY))
    }

    fileprivate func _pageChanged(_ url: URL?) {
        _titleLabel?.text = url?.host ?? _url.host
    }

    fileprivate func _initialLoadEnded(_ success: Bool) {
        delegate?.safariViewController(self, didCompleteInitialLoad: success)
    }

    fileprivate func _initialLoadRedirected(to url: URL) {
        delegate?.safariViewController(self, initialLoadDidRedirectTo: url)
    }

    /// The user closed the page: dismisses the controller, then tells the delegate.
    private func _finish(animated: Bool) {
        guard !_finished else { return }
        _finished = true
        _inBrowser = false
        for observer in _observers { NotificationCenter.default.removeObserver(observer) }
        _observers = []
        let done = { [weak self] in
            guard let self else { return }
            self.delegate?.safariViewControllerDidFinish(self)
        }
        if presentingViewController != nil {
            dismiss(animated: animated, completion: done)
        } else {
            done()
        }
    }
}

// MARK: Prewarming

extension SFSafariViewController {
    /// Looks up the servers' addresses ahead of time, so the first page loads sooner. On Android the lookups fill
    /// the system's DNS cache, which the browser's tab and the in-app page both use; the browser's own
    /// connections aren't opened early (that takes a Custom Tabs service connection). Keep the token while the
    /// pages may still open.
    open class func prewarmConnections(to URLs: [URL]) -> SFSafariViewController.PrewarmingToken {
        let hosts = URLs.compactMap { url -> (String, String)? in
            guard let host = url.host, !host.isEmpty else { return nil }
            let port = url.port.map(String.init) ?? (url.scheme?.lowercased() == "http" ? "80" : "443")
            return (host, port)
        }
        let token = PrewarmingToken(hosts: hosts.map(\.0))
        DispatchQueue.global(qos: .utility).async {
            for (host, port) in hosts where token.isValid {
                PrewarmingToken.resolve(host: host, port: port)
            }
        }
        return token
    }

    /// Stands for the lookups `prewarmConnections(to:)` started.
    open class PrewarmingToken: NSObject, @unchecked Sendable {
        private let lock = NSLock()
        private var valid = true
        /// The hosts it looked up.
        let hosts: [String]

        init(hosts: [String]) {
            self.hosts = hosts
            super.init()
        }

        var isValid: Bool { lock.withLock { valid } }

        /// Stops lookups that haven't started yet.
        open func invalidate() {
            lock.withLock { valid = false }
        }

        /// One `getaddrinfo` lookup; the answer only matters to the resolver's cache.
        static func resolve(host: String, port: String) {
            var hints = addrinfo()
            hints.ai_family = AF_UNSPEC
            #if canImport(Glibc)
            hints.ai_socktype = Int32(SOCK_STREAM.rawValue)
            #else
            hints.ai_socktype = SOCK_STREAM
            #endif
            var result: UnsafeMutablePointer<addrinfo>?
            if getaddrinfo(host, port, &hints, &result) == 0, let result { freeaddrinfo(result) }
        }
    }
}

/// The in-app page's navigation delegate: the initial load's outcome for the controller's delegate, the host in
/// the bar, and links with other schemes (tel:, mailto:, an app's own) handed to the system.
@MainActor private final class _InAppNavigator: NSObject, WKNavigationDelegate {
    weak var controller: SFSafariViewController?
    private var initialLoadEnded = false
    private var initialURL: URL?

    init(controller: SFSafariViewController) {
        self.controller = controller
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(),
              !WKWebView.handlesURLScheme(scheme) else {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        _ = (Platforms.current as? any SystemPlatform)?.system?.open(url: url.absoluteString, nonBrowserOnly: false)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard !initialLoadEnded else { return }
        if let initialURL, let url = webView.url, url != initialURL { controller?._initialLoadRedirected(to: url) }
        if initialURL == nil { initialURL = webView.url }
    }

    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        guard !initialLoadEnded, let initialURL, let url = webView.url, url != initialURL else { return }
        controller?._initialLoadRedirected(to: url)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        controller?._pageChanged(webView.url)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        controller?._pageChanged(webView.url)
        endInitialLoad(true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        endInitialLoad(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        endInitialLoad(false)
    }

    private func endInitialLoad(_ success: Bool) {
        guard !initialLoadEnded else { return }
        initialLoadEnded = true
        controller?._initialLoadEnded(success)
    }
}

/// Hears about the page an `SFSafariViewController` shows. Every method is optional.
@preconcurrency @MainActor public protocol SFSafariViewControllerDelegate: NSObjectProtocol {
    /// Never asked: Custom Tabs have the browser's own share menu.
    func safariViewController(_ controller: SFSafariViewController, activityItemsFor URL: URL, title: String?) -> [UIActivity]
    /// Never asked: Custom Tabs have the browser's own share menu.
    func safariViewController(_ controller: SFSafariViewController, excludedActivityTypesFor URL: URL, title: String?) -> [UIActivity.ActivityType]
    /// The user closed the page: came back from the browser's tab, or tapped the in-app page's dismiss button.
    func safariViewControllerDidFinish(_ controller: SFSafariViewController)
    /// Only for the in-app page: the browser's tab doesn't tell the app.
    func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool)
    /// Only for the in-app page.
    func safariViewController(_ controller: SFSafariViewController, initialLoadDidRedirectTo URL: URL)
    /// Never called: the page is already in the browser.
    func safariViewControllerWillOpenInBrowser(_ controller: SFSafariViewController)
}

extension SFSafariViewControllerDelegate {
    public func safariViewController(_ controller: SFSafariViewController, activityItemsFor URL: URL, title: String?) -> [UIActivity] { [] }
    public func safariViewController(_ controller: SFSafariViewController, excludedActivityTypesFor URL: URL,
                                     title: String?) -> [UIActivity.ActivityType] { [] }
    public func safariViewControllerDidFinish(_ controller: SFSafariViewController) {}
    public func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool) {}
    public func safariViewController(_ controller: SFSafariViewController, initialLoadDidRedirectTo URL: URL) {}
    public func safariViewControllerWillOpenInBrowser(_ controller: SFSafariViewController) {}
}
