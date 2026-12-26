import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport
import UIKitPlatform

/// The deprecated web view, as an Android `WebView` in a panel window kept over this view's frame (AndroidKit
/// draws into one surface, so the web view can't be part of the view tree). It's shown while the view is in a
/// window, not hidden or transparent, and not covered by a presented view controller; it's always above UIKit's
/// drawing, so views and alerts over it are hidden behind it. JavaScript runs asynchronously on Android, so
/// `stringByEvaluatingJavaScript(from:)` runs the script but returns nil. `scrollView` is a stand-in the web view
/// doesn't scroll. Without AndroidKit's WebViewBridge every load fails with `NSURLErrorUnsupportedURL`.
@preconcurrency @MainActor open class UIWebView: UIView, UIScrollViewDelegate {
    private var _handle: (any WebViewHandle)?
    private lazy var _placement = _WebViewPlacement(view: self)
    private var _request: URLRequest?
    private var _loading = 0
    private lazy var _scrollView = UIScrollView(frame: bounds)

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _withoutAppearanceTracking { backgroundColor = .white }
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    deinit {
        _WebViewPlacement.tearDown(_handle)
    }

    open weak var delegate: (any UIWebViewDelegate)?
    open var scrollView: UIScrollView { _scrollView }
    open var request: URLRequest? { _request }
    open var isLoading: Bool { _loading > 0 }
    open var canGoBack: Bool { _handle?.canGoBack ?? false }
    open var canGoForward: Bool { _handle?.canGoForward ?? false }

    open var scalesPageToFit = false { didSet { _handle?.setScalesPageToFit(scalesPageToFit) } }
    open var mediaPlaybackRequiresUserAction = true { didSet { _handle?.setMediaPlaybackRequiresUserGesture(mediaPlaybackRequiresUserAction) } }
    /// Kept for the API; Android's WebView decides these.
    open var dataDetectorTypes: UIDataDetectorTypes = .phoneNumber
    open var allowsInlineMediaPlayback = false
    open var mediaPlaybackAllowsAirPlay = true
    open var suppressesIncrementalRendering = false
    open var keyboardDisplayRequiresUserAction = true
    open var allowsLinkPreview = false
    open var allowsPictureInPictureMediaPlayback = true
    open var paginationMode: PaginationMode = .unpaginated
    open var paginationBreakingMode: PaginationBreakingMode = .page
    open var pageLength: CGFloat = 0
    open var gapBetweenPages: CGFloat = 0
    /// The page isn't paginated on Android: one page.
    open var pageCount: Int { 1 }

    // MARK: The Android web view

    /// The web view, made on first use; nil without the Java helper.
    private func _webView() -> (any WebViewHandle)? {
        if let _handle { return _handle }
        guard let made = _WebViewPlacement.service?.makeWebView() else { return nil }
        _handle = made
        _placement.handle = made
        made.setScalesPageToFit(scalesPageToFit)
        made.setMediaPlaybackRequiresUserGesture(mediaPlaybackRequiresUserAction)
        made.shouldStartLoad = { [weak self] url, type in
            MainActor.assumeIsolated { self?._shouldStart(url, type) ?? true }
        }
        made.didStartLoad = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self._loading += 1
                self.delegate?.webViewDidStartLoad(self)
            }
        }
        made.didFinishLoad = { [weak self] url in
            MainActor.assumeIsolated {
                guard let self else { return }
                self._loading = max(0, self._loading - 1)
                if let u = URL(string: url) { self._request = URLRequest(url: u) }
                self.delegate?.webViewDidFinishLoad(self)
            }
        }
        made.didFailLoad = { [weak self] url, code, message in
            MainActor.assumeIsolated {
                guard let self else { return }
                self._loading = max(0, self._loading - 1)
                self.delegate?.webView(self, didFailLoadWithError: _WebViewPlacement.urlError(androidCode: code, message: message, url: url))
            }
        }
        made.goBackInApp = { _WebViewPlacement.goBackInApp() }
        _sync()
        return made
    }

    private func _shouldStart(_ url: String, _ type: WebNavigationType) -> Bool {
        guard let delegate, let u = URL(string: url) else { return true }
        let navigation = NavigationType(rawValue: type.rawValue) ?? .other
        return _OptionalRequirement.probe({ delegate.webView(self, shouldStartLoadWith: URLRequest(url: u), navigationType: navigation) }) ?? true
    }

    /// Reports that there's no web view on this platform, as a failed load.
    private func _unavailable(_ url: String?) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.delegate?.webView(self, didFailLoadWithError: _WebViewPlacement.unavailableError(url: url))
            }
        }
    }

    // MARK: Placement

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _placement.viewDidMoveToWindow()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _scrollView.frame = bounds
        _sync()
    }

    /// Whether the view can be seen: in a window, not hidden or transparent up the tree, and not under a
    /// presented view controller.
    var _isShown: Bool { _placement.isShown }

    /// Moves the Android web view to the view's frame in the window's pixels.
    func _sync() { _placement.sync() }

    // MARK: Loading

    open func loadRequest(_ request: URLRequest) {
        guard let url = request.url else { return }
        if let delegate, _OptionalRequirement.probe({ delegate.webView(self, shouldStartLoadWith: request, navigationType: .other) }) == false {
            return
        }
        _request = request
        guard let handle = _webView() else { _unavailable(url.absoluteString); return }
        handle.loadURL(url.absoluteString, headers: request.allHTTPHeaderFields ?? [:])
    }

    open func loadHTMLString(_ string: String, baseURL: URL?) {
        guard let handle = _webView() else { _unavailable(baseURL?.absoluteString); return }
        _request = baseURL.map { URLRequest(url: $0) }
        handle.loadHTML(string, baseURL: baseURL?.absoluteString, mimeType: "text/html", encoding: "utf-8")
    }

    open func load(_ data: Data, mimeType MIMEType: String, textEncodingName: String, baseURL: URL) {
        guard let handle = _webView() else { _unavailable(baseURL.absoluteString); return }
        _request = URLRequest(url: baseURL)
        let encoding = String.Encoding(ianaName: textEncodingName) ?? .utf8
        if MIMEType.hasPrefix("text/") || MIMEType.contains("xml") || MIMEType.contains("json"), let text = String(data: data, encoding: encoding) {
            handle.loadHTML(text, baseURL: baseURL.absoluteString, mimeType: MIMEType, encoding: "utf-8")
        } else {
            handle.loadURL("data:\(MIMEType);base64,\(data.base64EncodedString())", headers: [:])
        }
    }

    open func reload() { _handle?.reload() }
    open func stopLoading() { _handle?.stopLoading() }
    open func goBack() { _handle?.goBack() }
    open func goForward() { _handle?.goForward() }

    /// Runs the script; Android's WebView returns results asynchronously, so this returns nil.
    @discardableResult open func stringByEvaluatingJavaScript(from script: String) -> String? {
        _handle?.evaluateJavaScript(script) { _ in }
        return nil
    }

    // MARK: @generated stubs begin UIWebView
    // MARK: @generated stubs end
}

/// A photo search suggestion for the keyboard's suggestion bar: who, what, where and when values.
open class UIPhotoSearchSuggestion: UIInputSuggestion {
    open var whoValues: [String] = []
    open var whatValues: [String] = []
    open var whereValues: [String] = []
    open var whenValues: [String] = []

    // MARK: @generated stubs begin UIPhotoSearchSuggestion
    // MARK: @generated stubs end
}
