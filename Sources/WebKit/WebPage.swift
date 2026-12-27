import Foundation
import FoundationNetworking
import Observation
@_spi(AndroidKit) import UIKit
import UIKitPlatform

// The Swift web page API: a `WebPage` is an observable model over a `WKWebView` it owns, whose loads are async
// sequences of navigation events, with value types for what the delegates are told.

/// A web page: it loads, runs scripts and reports its state, which SwiftUI views that read it observe. SwiftUI's
/// `WebView` shows it. On Android it drives a `WKWebView`, so what docs/frameworks/webkit.md says of web views holds
/// for it too.
@preconcurrency @MainActor public final class WebPage: Observable, @unchecked Sendable {
    /// The web view the page drives, made with the page's configuration.
    let _webView: WKWebView
    private let _registrar = ObservationRegistrar()
    private let _delegate = _WebPageDelegate()
    var _navigationDecider: (any NavigationDeciding)?
    var _dialogPresenter: (any DialogPresenting)?
    let _deviceSensorAuthorization: DeviceSensorAuthorization
    /// The event sequences of the loads in flight, by navigation.
    private var _loads: [ObjectIdentifier: (navigation: WKNavigation, continuation: AsyncThrowingStream<NavigationEvent, any Error>.Continuation)] = [:]
    /// The `navigations` sequences handed out, by a number of their own.
    private var _watchers: [Int: AsyncThrowingStream<NavigationEvent, any Error>.Continuation] = [:]
    private var _nextWatcher = 0
    /// Whether `webViewTextSelection(.disabled)` styles the page's text as not selectable.
    private var _selectionDisabled = false

    @preconcurrency @MainActor public convenience init(configuration: Configuration = Configuration()) {
        self.init(configuration, decider: nil, presenter: nil)
    }

    @preconcurrency @MainActor public convenience init(configuration: Configuration = Configuration(), dialogPresenter: some DialogPresenting) {
        self.init(configuration, decider: nil, presenter: dialogPresenter)
    }

    @preconcurrency @MainActor public convenience init(configuration: Configuration = Configuration(), navigationDecider: some NavigationDeciding) {
        self.init(configuration, decider: navigationDecider, presenter: nil)
    }

    @preconcurrency @MainActor public convenience init(configuration: Configuration = Configuration(), navigationDecider: some NavigationDeciding,
                                                       dialogPresenter: some DialogPresenting) {
        self.init(configuration, decider: navigationDecider, presenter: dialogPresenter)
    }

    init(_ configuration: Configuration, decider: (any NavigationDeciding)?, presenter: (any DialogPresenting)?) {
        _webView = WKWebView(frame: .zero, configuration: configuration._webViewConfiguration())
        _navigationDecider = decider
        _dialogPresenter = presenter
        _deviceSensorAuthorization = configuration.deviceSensorAuthorization
        _delegate.page = self
        _webView.navigationDelegate = _delegate
        _webView.uiDelegate = _delegate
    }

    isolated deinit {
        for (_, load) in _loads { load.continuation.finish(throwing: NavigationError.pageClosed) }
        for (_, watcher) in _watchers { watcher.finish() }
    }

    // MARK: State

    private func _observed<T>(_ keyPath: KeyPath<WebPage, T>, _ value: T) -> T {
        _registrar.access(self, keyPath: keyPath)
        return value
    }

    /// Tells observers the page's state changed: what a navigation event or a setter can change.
    func _stateChanged() {
        _registrar.withMutation(of: self, keyPath: \.url) {}
        _registrar.withMutation(of: self, keyPath: \.title) {}
        _registrar.withMutation(of: self, keyPath: \.isLoading) {}
        _registrar.withMutation(of: self, keyPath: \.estimatedProgress) {}
        _registrar.withMutation(of: self, keyPath: \.hasOnlySecureContent) {}
        _registrar.withMutation(of: self, keyPath: \.backForwardList) {}
    }

    /// The pages behind and ahead of this one.
    @preconcurrency @MainActor public final var backForwardList: BackForwardList {
        _observed(\.backForwardList, BackForwardList(_webView.backForwardList))
    }

    @preconcurrency @MainActor public final var url: URL? { _observed(\.url, _webView.url) }
    /// The page's title, empty when it has none.
    @preconcurrency @MainActor public final var title: String { _observed(\.title, _webView.title ?? "") }
    /// 0.1 once a load starts and 1 when it ends, as the web view's.
    @preconcurrency @MainActor public final var estimatedProgress: Double { _observed(\.estimatedProgress, _webView.estimatedProgress) }
    @preconcurrency @MainActor public final var isLoading: Bool { _observed(\.isLoading, _webView.isLoading) }
    @preconcurrency @MainActor public final var hasOnlySecureContent: Bool { _observed(\.hasOnlySecureContent, _webView.hasOnlySecureContent) }
    /// Always `.notInFullscreen`, as the web view's.
    @preconcurrency @MainActor public final var fullscreenState: FullscreenState {
        switch _webView.fullscreenState {
        case .enteringFullscreen: return .enteringFullscreen
        case .inFullscreen: return .inFullscreen
        case .exitingFullscreen: return .exitingFullscreen
        case .notInFullscreen: return .notInFullscreen
        }
    }
    /// Always `.none`: Android's web view gives pages no camera.
    @preconcurrency @MainActor public final var cameraCaptureState: WKMediaCaptureState { _webView.cameraCaptureState }
    /// Always `.none`: Android's web view gives pages no microphone.
    @preconcurrency @MainActor public final var microphoneCaptureState: WKMediaCaptureState { _webView.microphoneCaptureState }

    /// Kept for the API, as the web view's `mediaType`.
    @preconcurrency @MainActor public final var mediaType: CSSMediaType? {
        get { _observed(\.mediaType, _webView.mediaType.map(CSSMediaType.init(rawValue:))) }
        set { _registrar.withMutation(of: self, keyPath: \.mediaType) { _webView.mediaType = newValue?.rawValue } }
    }

    /// The user agent of the page's requests; nil for Android's own.
    @preconcurrency @MainActor public final var customUserAgent: String? {
        get { _observed(\.customUserAgent, _webView.customUserAgent) }
        set { _registrar.withMutation(of: self, keyPath: \.customUserAgent) { _webView.customUserAgent = newValue } }
    }

    /// Whether Chrome's remote debugger may inspect the page; Android has one switch for all of an app's web views.
    @preconcurrency @MainActor public final var isInspectable: Bool {
        get { _observed(\.isInspectable, _webView.isInspectable) }
        set { _registrar.withMutation(of: self, keyPath: \.isInspectable) { _webView.isInspectable = newValue } }
    }

    // MARK: Navigation events

    /// The events of every navigation of the page, from now on. It throws a navigation's failure and then ends.
    @preconcurrency @MainActor public final var navigations: some AsyncSequence<NavigationEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<NavigationEvent, any Error>.makeStream()
        _nextWatcher += 1
        let id = _nextWatcher
        _watchers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?._watchers[id] = nil }
        }
        return stream
    }

    /// The event sequence of a navigation the web view started; it throws at once when there's none.
    private func _events(of navigation: WKNavigation?) -> AsyncThrowingStream<NavigationEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<NavigationEvent, any Error>.makeStream()
        guard let navigation else {
            continuation.finish(throwing: NavigationError.invalidURL)
            return stream
        }
        _loads[ObjectIdentifier(navigation)] = (navigation, continuation)
        return stream
    }

    func _event(_ event: NavigationEvent, of navigation: WKNavigation?) {
        _stateChanged()
        if _selectionDisabled, event == .committed || event == .finished { _applySelectionStyle() }
        for (_, watcher) in _watchers { watcher.yield(event) }
        guard let navigation, let load = _loads[ObjectIdentifier(navigation)] else { return }
        load.continuation.yield(event)
        if event == .finished {
            _loads[ObjectIdentifier(navigation)] = nil
            load.continuation.finish()
        }
    }

    func _failure(_ error: any Error, of navigation: WKNavigation?) {
        _stateChanged()
        for (_, watcher) in _watchers { watcher.finish(throwing: error) }
        _watchers = [:]
        guard let navigation, let load = _loads.removeValue(forKey: ObjectIdentifier(navigation)) else { return }
        load.continuation.finish(throwing: error)
    }

    func _terminated() {
        _stateChanged()
        for (_, watcher) in _watchers { watcher.finish(throwing: NavigationError.webContentProcessTerminated) }
        _watchers = [:]
        let loads = _loads
        _loads = [:]
        for (_, load) in loads { load.continuation.finish(throwing: NavigationError.webContentProcessTerminated) }
    }

    /// Sets whether the page's text can be selected, for SwiftUI's `webViewTextSelection`.
    func _setTextSelection(_ enabled: Bool) {
        guard enabled == _selectionDisabled else { return }
        _selectionDisabled = !enabled
        if _webView.url != nil { _applySelectionStyle() }
    }

    /// Adds or removes the style sheet that makes the page's text unselectable.
    private func _applySelectionStyle() {
        let script = "(function(){var s=document.getElementById('__androidKitNoSelect');if(\(_selectionDisabled)){if(!s){"
            + "s=document.createElement('style');s.id='__androidKitNoSelect';"
            + "s.textContent='*{-webkit-user-select:none!important;user-select:none!important}';"
            + "(document.head||document.documentElement).appendChild(s);}}else if(s){s.remove();}return 0;})()"
        _webView.evaluateJavaScript(script) { _, _ in }
    }

    // MARK: Loading

    /// Loads a URL; the sequence throws `NavigationError.invalidURL` for nil.
    @discardableResult @preconcurrency @MainActor
    public final func load(_ url: URL?) -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: url.flatMap { _webView.load(URLRequest(url: $0)) })
    }

    @discardableResult @preconcurrency @MainActor
    public final func load(_ request: URLRequest) -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: _webView.load(request))
    }

    @discardableResult @preconcurrency @MainActor
    public final func load(_ data: Data, mimeType: String, characterEncoding: String.Encoding, baseURL: URL)
        -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: _webView.load(data, mimeType: mimeType, characterEncodingName: Self._ianaName(characterEncoding), baseURL: baseURL))
    }

    @discardableResult @preconcurrency @MainActor
    public final func load(html: String, baseURL: URL = URL(string: "about:blank")!) -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: _webView.loadHTMLString(html, baseURL: baseURL))
    }

    @discardableResult @preconcurrency @MainActor
    public final func load(simulatedRequest request: URLRequest, response: URLResponse, responseData: Data)
        -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: _webView.loadSimulatedRequest(request, response: response, responseData: responseData))
    }

    @discardableResult @preconcurrency @MainActor
    public final func load(simulatedRequest request: URLRequest, responseHTML htmlString: String) -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: _webView.loadSimulatedRequest(request, responseHTML: htmlString))
    }

    /// Goes to a page of the history; the sequence throws `NavigationError.invalidURL` when it's no longer there.
    @discardableResult @preconcurrency @MainActor
    public final func load(_ item: BackForwardList.Item) -> some AsyncSequence<NavigationEvent, any Error> {
        let list = _webView.backForwardList
        let all = list.backList + (list.currentItem.map { [$0] } ?? []) + list.forwardList
        let target = all.first { ObjectIdentifier($0) == item.id.raw }
        return _events(of: target.flatMap { _webView.go(to: $0) })
    }

    @discardableResult @preconcurrency @MainActor
    public final func reload(fromOrigin: Bool = false) -> some AsyncSequence<NavigationEvent, any Error> {
        _events(of: fromOrigin ? _webView.reloadFromOrigin() : _webView.reload())
    }

    @preconcurrency @MainActor public final func stopLoading() {
        _webView.stopLoading()
        _stateChanged()
    }

    /// The IANA name of an encoding, for the web view.
    static func _ianaName(_ encoding: String.Encoding) -> String {
        switch encoding {
        case .ascii: return "us-ascii"
        case .isoLatin1: return "iso-8859-1"
        case .isoLatin2: return "iso-8859-2"
        case .utf16: return "utf-16"
        case .utf16BigEndian: return "utf-16be"
        case .utf16LittleEndian: return "utf-16le"
        case .utf32: return "utf-32"
        case .utf32BigEndian: return "utf-32be"
        case .utf32LittleEndian: return "utf-32le"
        case .windowsCP1250: return "windows-1250"
        case .windowsCP1251: return "windows-1251"
        case .windowsCP1252: return "windows-1252"
        case .windowsCP1253: return "windows-1253"
        case .windowsCP1254: return "windows-1254"
        case .japaneseEUC: return "euc-jp"
        case .shiftJIS: return "shift_jis"
        case .iso2022JP: return "iso-2022-jp"
        case .macOSRoman: return "macintosh"
        default: return "utf-8"
        }
    }

    // MARK: Scripts and media

    /// Runs `functionBody` as an async function with `arguments` as its parameters and returns what it returns,
    /// as the web view's `callAsyncJavaScript` does; nil for `null` and `undefined`.
    @discardableResult @preconcurrency @MainActor
    public final func callJavaScript(_ functionBody: String, arguments: [String: Any] = [:], in frame: FrameInfo? = nil,
                                     contentWorld: WKContentWorld? = nil) async throws -> sending Any? {
        let value = try await _webView.callAsyncJavaScript(functionBody, arguments: arguments, in: frame?._info,
                                                           contentWorld: contentWorld ?? .page)
        nonisolated(unsafe) let result = value
        return result
    }

    @preconcurrency @MainActor public final func pauseAllMediaPlayback() async { await _webView.pauseAllMediaPlayback() }

    @preconcurrency @MainActor public final func mediaPlaybackState() async -> WKMediaPlaybackState {
        await _webView.requestMediaPlaybackState()
    }

    @preconcurrency @MainActor public final func setAllMediaPlaybackSuspended(_ suspended: Bool) async {
        await _webView.setAllMediaPlaybackSuspended(suspended)
    }

    @preconcurrency @MainActor public final func closeAllMediaPresentations() async { await _webView.closeAllMediaPresentations() }

    /// Nothing to change: no page records from the camera on Android.
    @preconcurrency @MainActor public final func setCameraCaptureState(_ state: WKMediaCaptureState) async {
        await _webView.setCameraCaptureState(state)
    }

    /// Nothing to change: no page records from the microphone on Android.
    @preconcurrency @MainActor public final func setMicrophoneCaptureState(_ state: WKMediaCaptureState) async {
        await _webView.setMicrophoneCaptureState(state)
    }

    // MARK: Pictures of the page

    /// The page as PNG data or as a PDF, drawn as the web view's `takeSnapshot` and `pdf(configuration:)` do: the
    /// visible part of the page.
    nonisolated public final func exported(as representation: ExportedContentConfiguration) async throws -> Data {
        try await _export(representation)
    }

    private func _export(_ representation: ExportedContentConfiguration) async throws -> Data {
        switch representation.kind {
        case .image(let snapshotWidth, let afterScreenUpdates):
            let configuration = WKSnapshotConfiguration()
            if case .rect(let rect) = representation.region.kind { configuration.rect = rect }
            configuration.snapshotWidth = snapshotWidth.map { NSNumber(value: Double($0)) }
            configuration.afterScreenUpdates = afterScreenUpdates
            let image = try await _webView.takeSnapshot(configuration: configuration)
            guard let data = image.pngData() else {
                throw WKError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The page's picture can't be encoded"])
            }
            return data
        case .pdf:
            let configuration = WKPDFConfiguration()
            if case .rect(let rect) = representation.region.kind { configuration.rect = rect }
            configuration.allowTransparentBackground = representation.allowTransparentBackground
            return try await _webView.pdf(configuration: configuration)
        }
    }
}

// MARK: The web view's delegate

/// Turns the web view's delegate calls into the page's events, decisions and dialogs.
final class _WebPageDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    weak var page: WebPage?

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences) async
        -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let page, var decider = page._navigationDecider else { return (.allow, preferences) }
        var chosen = WebPage.NavigationPreferences(preferences)
        let policy = await decider.decidePolicy(for: WebPage.NavigationAction(navigationAction), preferences: &chosen)
        page._navigationDecider = decider
        return (policy, chosen._apply(to: preferences))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard let page, var decider = page._navigationDecider else { return .allow }
        let policy = await decider.decidePolicy(for: WebPage.NavigationResponse(_response: navigationResponse))
        page._navigationDecider = decider
        return policy
    }

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard let page, var decider = page._navigationDecider else { return (.performDefaultHandling, nil) }
        let answer = await decider.decideAuthenticationChallengeDisposition(for: challenge)
        page._navigationDecider = decider
        return answer
    }

    func webView(_ webView: WKWebView, willSubmitForm formInfo: WKFormInfo) async {
        guard let page, var decider = page._navigationDecider else { return }
        await decider.willSubmit(formInfo: WebPage.FormInfo(_info: formInfo))
        page._navigationDecider = decider
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        page?._event(.startedProvisionalNavigation, of: navigation)
    }

    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        page?._event(.receivedServerRedirect, of: navigation)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        page?._event(.committed, of: navigation)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        page?._event(.finished, of: navigation)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        page?._failure(WebPage.NavigationError.failedProvisionalNavigation(error), of: navigation)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        page?._failure(error, of: navigation)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        page?._terminated()
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await page?._dialogPresenter?.handleJavaScriptAlert(message: message, initiatedBy: WebPage.FrameInfo(_info: frame))
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        guard let presenter = page?._dialogPresenter else { return false }
        return await presenter.handleJavaScriptConfirm(message: message, initiatedBy: WebPage.FrameInfo(_info: frame)) == .ok
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo) async -> String? {
        guard let presenter = page?._dialogPresenter else { return nil }
        switch await presenter.handleJavaScriptPrompt(message: prompt, defaultText: defaultText, initiatedBy: WebPage.FrameInfo(_info: frame)) {
        case .ok(let text): return text
        case .cancel: return nil
        }
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        guard let presenter = page?._dialogPresenter else { return nil }
        switch await presenter.handleFileInputPrompt(parameters: parameters, initiatedBy: WebPage.FrameInfo(_info: frame)) {
        case .selected(let urls): return urls
        case .cancel: return nil
        }
    }
}

// MARK: Values

extension WebPage {
    /// The page's history when it was read.
    @preconcurrency @MainActor public struct BackForwardList: Equatable, Sendable {
        @preconcurrency @MainActor public let backList: [Item]
        @preconcurrency @MainActor public let currentItem: Item?
        @preconcurrency @MainActor public let forwardList: [Item]

        init(_ list: WKBackForwardList) {
            backList = list.backList.map(Item.init)
            currentItem = list.currentItem.map(Item.init)
            forwardList = list.forwardList.map(Item.init)
        }

        /// The item `index` places from the current one: negative back, positive forward, 0 the current one.
        @preconcurrency @MainActor public subscript(index: Int) -> Item? {
            if index == 0 { return currentItem }
            if index < 0 { return backList.indices.contains(backList.count + index) ? backList[backList.count + index] : nil }
            return forwardList.indices.contains(index - 1) ? forwardList[index - 1] : nil
        }

        nonisolated public static func == (a: BackForwardList, b: BackForwardList) -> Bool {
            a.backList == b.backList && a.currentItem == b.currentItem && a.forwardList == b.forwardList
        }

        /// A page in the history.
        public struct Item: Equatable, Identifiable, Sendable {
            public let id: ID
            public let title: String?
            public let url: URL
            public let initialURL: URL

            @MainActor init(_ item: WKBackForwardListItem) {
                id = ID(raw: ObjectIdentifier(item))
                title = item.title
                url = item.url
                initialURL = item.initialURL
            }

            /// The same page, while it's in the history.
            public struct ID: Hashable, Sendable {
                let raw: ObjectIdentifier
            }
        }
    }

    /// The CSS media type the page is styled for.
    public struct CSSMediaType: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public typealias RawValue = String
        public static let all = CSSMediaType(rawValue: "all")
        public static let print = CSSMediaType(rawValue: "print")
        public static let screen = CSSMediaType(rawValue: "screen")
    }

    /// The settings a page is made with.
    @preconcurrency @MainActor public struct Configuration: Sendable {
        @preconcurrency @MainActor public var websiteDataStore: WKWebsiteDataStore = .default()
        @preconcurrency @MainActor public var userContentController = WKUserContentController()
        /// The controller whose extensions' content scripts and style sheets the page runs.
        @preconcurrency @MainActor public var webExtensionController: WKWebExtensionController?
        @preconcurrency @MainActor public var defaultNavigationPreferences = NavigationPreferences()
        /// The app's own URL schemes, each answered by its handler's sequence.
        @preconcurrency @MainActor public var urlSchemeHandlers: [URLScheme: any URLSchemeHandler] = [:]
        /// Kept for the API: Android's web view gives pages no sensors or capture devices to ask for.
        @preconcurrency @MainActor public var deviceSensorAuthorization = DeviceSensorAuthorization(decision: .prompt)
        @preconcurrency @MainActor public var applicationNameForUserAgent: String?
        @preconcurrency @MainActor public var limitsNavigationsToAppBoundDomains = false
        @preconcurrency @MainActor public var upgradeKnownHostsToHTTPS = true
        @preconcurrency @MainActor public var suppressesIncrementalRendering = false
        @preconcurrency @MainActor public var allowsAirPlayForMediaPlayback = true
        /// Kept for the API: Android's web view always loads a page's images, styles and scripts.
        @preconcurrency @MainActor public var loadsSubresources = true
        @preconcurrency @MainActor public var allowsInlinePredictions = false
        @preconcurrency @MainActor public var supportsAdaptiveImageGlyph = false
        @preconcurrency @MainActor public var dataDetectorTypes: WKDataDetectorTypes = []
        @preconcurrency @MainActor public var ignoresViewportScaleLimits = false
        @preconcurrency @MainActor public var mediaPlaybackBehavior: MediaPlaybackBehavior = .automatic

        @preconcurrency @MainActor public init() {}

        /// How media plays: in the page, or full screen.
        public enum MediaPlaybackBehavior: Sendable, Hashable {
            case automatic
            case allowsInlinePlayback
            case alwaysFullscreen
        }

        /// The web view configuration the page's web view is made with.
        func _webViewConfiguration() -> WKWebViewConfiguration {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = websiteDataStore
            configuration.userContentController = userContentController
            configuration.webExtensionController = webExtensionController
            configuration.defaultWebpagePreferences = defaultNavigationPreferences._apply(to: WKWebpagePreferences())
            configuration.applicationNameForUserAgent = applicationNameForUserAgent
            configuration.limitsNavigationsToAppBoundDomains = limitsNavigationsToAppBoundDomains
            configuration.upgradeKnownHostsToHTTPS = upgradeKnownHostsToHTTPS
            configuration.suppressesIncrementalRendering = suppressesIncrementalRendering
            configuration.allowsAirPlayForMediaPlayback = allowsAirPlayForMediaPlayback
            configuration.allowsInlinePredictions = allowsInlinePredictions
            configuration.supportsAdaptiveImageGlyph = supportsAdaptiveImageGlyph
            configuration.dataDetectorTypes = dataDetectorTypes
            configuration.ignoresViewportScaleLimits = ignoresViewportScaleLimits
            configuration.allowsInlineMediaPlayback = mediaPlaybackBehavior != .alwaysFullscreen
            for (scheme, handler) in urlSchemeHandlers {
                configuration.setURLSchemeHandler(_SchemeHandlerAdapter(handler), forURLScheme: scheme.rawValue)
            }
            return configuration
        }
    }

    /// Whether pages may use the device's sensors and capture devices.
    public struct DeviceSensorAuthorization {
        let decision: WKPermissionDecision?
        let decisionHandler: ((Permission, FrameInfo, WKSecurityOrigin) async -> WKPermissionDecision)?

        public init(decision: WKPermissionDecision) {
            self.decision = decision
            decisionHandler = nil
        }

        public init(decisionHandler: @escaping (Permission, FrameInfo, WKSecurityOrigin) async -> WKPermissionDecision) {
            decision = nil
            self.decisionHandler = decisionHandler
        }

        /// What a page asks for.
        public enum Permission: Hashable, @unchecked Sendable {
            case deviceOrientationAndMotion
            case mediaCapture(WKMediaCaptureType)
        }
    }

    /// Shows a page's dialogs. Each has a default: alerts are dismissed, and confirms, prompts and file inputs cancelled.
    public protocol DialogPresenting {
        @preconcurrency @MainActor func handleJavaScriptAlert(message: String, initiatedBy frame: FrameInfo) async
        @preconcurrency @MainActor func handleJavaScriptConfirm(message: String, initiatedBy frame: FrameInfo) async -> JavaScriptConfirmResult
        @preconcurrency @MainActor func handleJavaScriptPrompt(message: String, defaultText: String?, initiatedBy frame: FrameInfo) async
            -> JavaScriptPromptResult
        @preconcurrency @MainActor func handleFileInputPrompt(parameters: WKOpenPanelParameters, initiatedBy frame: FrameInfo) async
            -> FileInputPromptResult
    }

    /// Decides on a page's navigations. Each method has a default that lets it go ahead.
    public protocol NavigationDeciding {
        @preconcurrency @MainActor mutating func decidePolicy(for action: NavigationAction, preferences: inout NavigationPreferences) async
            -> WKNavigationActionPolicy
        @preconcurrency @MainActor mutating func decidePolicy(for response: NavigationResponse) async -> WKNavigationResponsePolicy
        @preconcurrency @MainActor mutating func decideAuthenticationChallengeDisposition(for challenge: URLAuthenticationChallenge) async
            -> (URLSession.AuthChallengeDisposition, URLCredential?)
        @preconcurrency @MainActor mutating func willSubmit(formInfo: FormInfo) async
    }

    /// What `exported(as:)` makes: a picture or a PDF, of a part of the page.
    nonisolated public struct ExportedContentConfiguration: Sendable {
        enum Kind: Sendable {
            case image(snapshotWidth: CGFloat?, afterScreenUpdates: Bool)
            case pdf
        }

        let kind: Kind
        let region: Region
        let allowTransparentBackground: Bool

        public static func image(region: Region = .contents, allowTransparentBackground: Bool = false, snapshotWidth: CGFloat? = nil,
                                 afterScreenUpdates: Bool = true) -> ExportedContentConfiguration {
            ExportedContentConfiguration(kind: .image(snapshotWidth: snapshotWidth, afterScreenUpdates: afterScreenUpdates), region: region,
                                         allowTransparentBackground: allowTransparentBackground)
        }

        public static func pdf(region: Region = .contents, allowTransparentBackground: Bool = false) -> ExportedContentConfiguration {
            ExportedContentConfiguration(kind: .pdf, region: region, allowTransparentBackground: allowTransparentBackground)
        }

        /// The part of the page: all of what's shown, or a rect of the web view.
        public struct Region: Sendable {
            enum Kind: Sendable {
                case contents
                case rect(CGRect)
            }

            let kind: Kind

            public static var contents: Region { Region(kind: .contents) }
            public static func rect(_ rect: CGRect) -> Region { Region(kind: .rect(rect)) }
        }
    }

    /// The answer to a page's file input.
    public enum FileInputPromptResult: Hashable, @unchecked Sendable {
        case selected([URL])
        case cancel
    }

    /// A form a page is about to submit.
    @preconcurrency @MainActor public struct FormInfo: Sendable {
        let _info: WKFormInfo
        @preconcurrency @MainActor public var targetFrame: FrameInfo { FrameInfo(_info: _info.targetFrame) }
        @preconcurrency @MainActor public var sourceFrame: FrameInfo { FrameInfo(_info: _info.sourceFrame) }
        @preconcurrency @MainActor public var submissionURL: URL { _info.submissionURL }
        @preconcurrency @MainActor public var httpMethod: String { _info.httpMethod }
        @preconcurrency @MainActor public var formValues: [String: String] { _info.formValues }
    }

    /// A frame of the page: on Android, always its main frame.
    @preconcurrency @MainActor public struct FrameInfo: Sendable {
        let _info: WKFrameInfo
        @preconcurrency @MainActor public var isMainFrame: Bool { _info.isMainFrame }
        @preconcurrency @MainActor public var request: URLRequest { _info.request }
        @preconcurrency @MainActor public var securityOrigin: WKSecurityOrigin { _info.securityOrigin }
    }

    /// Whether a page's element fills the screen.
    public enum FullscreenState: Hashable, Sendable {
        case enteringFullscreen
        case inFullscreen
        case exitingFullscreen
        case notInFullscreen
    }

    /// The answer to a page's `confirm`.
    public enum JavaScriptConfirmResult: Hashable, Sendable {
        case ok
        case cancel
    }

    /// The answer to a page's `prompt`: the text entered, or cancel.
    public enum JavaScriptPromptResult: Hashable, @unchecked Sendable {
        case ok(String)
        case cancel
    }

    /// A navigation a navigation decider decides on.
    @preconcurrency @MainActor public struct NavigationAction: Sendable {
        let _action: WKNavigationAction

        init(_ action: WKNavigationAction) { _action = action }

        @preconcurrency @MainActor public var source: FrameInfo { FrameInfo(_info: _action.sourceFrame) }
        @preconcurrency @MainActor public var target: FrameInfo? { _action.targetFrame.map { FrameInfo(_info: $0) } }
        @preconcurrency @MainActor public var navigationType: WKNavigationType { _action.navigationType }
        @preconcurrency @MainActor public var request: URLRequest { _action.request }
        /// Never true, as the web view's.
        @preconcurrency @MainActor public var shouldPerformDownload: Bool { _action.shouldPerformDownload }
        /// Empty: navigations on Android come from touches.
        @preconcurrency @MainActor public var buttonNumber: UIEvent.ButtonMask { _action.buttonNumber }
        /// Never true: Android's web view has no content rule lists.
        @preconcurrency @MainActor public var isContentRuleListRedirect: Bool { _action.isContentRuleListRedirect }
    }

    /// Why a navigation's sequence threw.
    public enum NavigationError: Error, @unchecked Sendable {
        /// The load failed before the page's content came; with the web view's error.
        case failedProvisionalNavigation(any Error)
        /// The page went away before the navigation ended.
        case pageClosed
        /// The page's renderer ended.
        case webContentProcessTerminated
        /// There was nothing to load: a nil URL, or a history item no longer in the history.
        case invalidURL
    }

    /// A step of a navigation.
    public enum NavigationEvent: Hashable, Sendable {
        case startedProvisionalNavigation
        case receivedServerRedirect
        case committed
        case finished
    }

    /// The settings for the pages a navigation loads, as `WKWebpagePreferences`'s.
    public struct NavigationPreferences: Sendable {
        public var preferredContentMode: ContentMode = .recommended
        public var allowsContentJavaScript = true
        public var preferredHTTPSNavigationPolicy: UpgradeToHTTPSPolicy = .keepAsRequested
        public var securityRestrictionMode: SecurityRestrictionMode = .none
        public var alternateRequest: URLRequest?
        public var overrideReferrer: String?
        public var isGlobalPrivacyControlEnabled = false
        public var allowsJSHandleCreationInPageWorld = false

        public init() {}

        @available(Android, unavailable, message: "Not available on Android: Lockdown Mode is an Apple system setting")
        public var isLockdownModeEnabled: Bool {
            get { false }
            set {}
        }

        @MainActor init(_ preferences: WKWebpagePreferences) {
            switch preferences.preferredContentMode {
            case .recommended: preferredContentMode = .recommended
            case .mobile: preferredContentMode = .mobile
            case .desktop: preferredContentMode = .desktop
            }
            allowsContentJavaScript = preferences.allowsContentJavaScript
            switch preferences.preferredHTTPSNavigationPolicy {
            case .keepAsRequested: preferredHTTPSNavigationPolicy = .keepAsRequested
            case .automaticFallbackToHTTP: preferredHTTPSNavigationPolicy = .automaticFallbackToHTTP
            case .userMediatedFallbackToHTTP: preferredHTTPSNavigationPolicy = .userMediatedFallbackToHTTP
            case .errorOnFailure: preferredHTTPSNavigationPolicy = .errorOnFailure
            }
            switch preferences.securityRestrictionMode {
            case .none: securityRestrictionMode = .none
            case .maximizeCompatibility: securityRestrictionMode = .maximizeCompatibility
            case .lockdown: securityRestrictionMode = .lockdown
            }
            alternateRequest = preferences.alternateRequest
            overrideReferrer = preferences.overrideReferrer
            isGlobalPrivacyControlEnabled = preferences.globalPrivacyControlEnabled
            allowsJSHandleCreationInPageWorld = preferences.allowsJSHandleCreationInPageWorld
        }

        /// Sets these settings on web page preferences, and returns them.
        @MainActor func _apply(to preferences: WKWebpagePreferences) -> WKWebpagePreferences {
            switch preferredContentMode {
            case .recommended: preferences.preferredContentMode = .recommended
            case .mobile: preferences.preferredContentMode = .mobile
            case .desktop: preferences.preferredContentMode = .desktop
            }
            preferences.allowsContentJavaScript = allowsContentJavaScript
            switch preferredHTTPSNavigationPolicy {
            case .keepAsRequested: preferences.preferredHTTPSNavigationPolicy = .keepAsRequested
            case .automaticFallbackToHTTP: preferences.preferredHTTPSNavigationPolicy = .automaticFallbackToHTTP
            case .userMediatedFallbackToHTTP: preferences.preferredHTTPSNavigationPolicy = .userMediatedFallbackToHTTP
            case .errorOnFailure: preferences.preferredHTTPSNavigationPolicy = .errorOnFailure
            }
            switch securityRestrictionMode {
            case .none: preferences.securityRestrictionMode = .none
            case .maximizeCompatibility: preferences.securityRestrictionMode = .maximizeCompatibility
            case .lockdown: preferences.securityRestrictionMode = .lockdown
            }
            preferences.alternateRequest = alternateRequest
            preferences.overrideReferrer = overrideReferrer
            preferences.globalPrivacyControlEnabled = isGlobalPrivacyControlEnabled
            preferences.allowsJSHandleCreationInPageWorld = allowsJSHandleCreationInPageWorld
            return preferences
        }

        public enum ContentMode: Sendable, Hashable {
            case recommended
            case mobile
            case desktop
        }

        public enum UpgradeToHTTPSPolicy: Sendable, Hashable {
            case keepAsRequested
            case automaticFallbackToHTTP
            case userMediatedFallbackToHTTP
            case errorOnFailure
        }

        public enum SecurityRestrictionMode: Sendable, Hashable {
            case none
            case maximizeCompatibility
            case lockdown
        }
    }

    /// A response a navigation decider could decide on. Android's web view doesn't report responses, so it's never asked.
    @preconcurrency @MainActor public struct NavigationResponse: Sendable {
        let _response: WKNavigationResponse
        @preconcurrency @MainActor public var response: URLResponse { _response.response }
        @preconcurrency @MainActor public var canShowMimeType: Bool { _response.canShowMIMEType }
    }
}

extension WebPage.DialogPresenting {
    /// Dismisses the alert.
    @preconcurrency @MainActor public func handleJavaScriptAlert(message: String, initiatedBy frame: WebPage.FrameInfo) async {}

    @preconcurrency @MainActor public func handleJavaScriptConfirm(message: String, initiatedBy frame: WebPage.FrameInfo) async
        -> WebPage.JavaScriptConfirmResult { .cancel }

    @preconcurrency @MainActor public func handleJavaScriptPrompt(message: String, defaultText: String?, initiatedBy frame: WebPage.FrameInfo) async
        -> WebPage.JavaScriptPromptResult { .cancel }

    @preconcurrency @MainActor public func handleFileInputPrompt(parameters: WKOpenPanelParameters, initiatedBy frame: WebPage.FrameInfo) async
        -> WebPage.FileInputPromptResult { .cancel }
}

extension WebPage.NavigationDeciding {
    @preconcurrency @MainActor public func decidePolicy(for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences) async
        -> WKNavigationActionPolicy { .allow }

    @preconcurrency @MainActor public func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy { .allow }

    @preconcurrency @MainActor public func decideAuthenticationChallengeDisposition(for challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) { (.performDefaultHandling, nil) }

    @preconcurrency @MainActor public func willSubmit(formInfo: WebPage.FormInfo) async {}
}

// MARK: The app's URL schemes

/// Serves a scheme's tasks from a Swift `URLSchemeHandler`'s sequence.
final class _SchemeHandlerAdapter: NSObject, WKURLSchemeHandler {
    let handler: any URLSchemeHandler
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(_ handler: any URLSchemeHandler) { self.handler = handler }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        nonisolated(unsafe) let task = urlSchemeTask
        let replies = Self._replies(handler, for: urlSchemeTask.request)
        tasks[id] = Task { @MainActor [weak self] in
            do {
                for try await result in replies {
                    if Task.isCancelled { return }
                    switch result {
                    case .response(let response): task.didReceive(response)
                    case .data(let data): task.didReceive(data)
                    }
                }
                if !Task.isCancelled { task.didFinish() }
            } catch {
                if !Task.isCancelled { task.didFailWithError(error) }
            }
            self?.tasks[id] = nil
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        tasks.removeValue(forKey: ObjectIdentifier(urlSchemeTask))?.cancel()
    }

    /// The handler's replies, as a sequence of known type.
    private static func _replies<H: URLSchemeHandler>(_ handler: H, for request: URLRequest) -> _Replies {
        nonisolated(unsafe) let sequence = handler.reply(for: request)
        return _Replies { continuation in
            Task { @MainActor in
                do {
                    for try await result in sequence { continuation.yield(result) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    typealias _Replies = AsyncThrowingStream<URLSchemeTaskResult, any Error>
}
