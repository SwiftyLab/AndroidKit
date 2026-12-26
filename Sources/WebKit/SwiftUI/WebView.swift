// SwiftUI's `WebView`: a `WebPage`'s web view in SwiftUI, with the modifiers that set how it behaves. On iOS they
// come from WebKit's SwiftUI overlay, when a file imports both; here WebKit brings them itself.
import SwiftUI

/// A web page in SwiftUI: a page the app owns and observes, or one the view makes for a URL.
///
///     @State private var page = WebPage()
///     var body: some View {
///         WebView(page)
///             .navigationTitle(page.title)
///             .onAppear { page.load(URLRequest(url: start)) }
///     }
@preconcurrency @MainActor public struct WebView: View {
    let page: WebPage?
    let url: URL?
    @State private var owned = _OwnedPage()

    /// Shows `page`, which the app loads.
    @preconcurrency @MainActor public init(_ page: WebPage) {
        self.page = page
        url = nil
    }

    /// Shows `url` in a page of the view's own, loading it again whenever it changes.
    @preconcurrency @MainActor public init(url: URL?) {
        page = nil
        self.url = url
    }

    @preconcurrency @MainActor public var body: some View {
        _WebViewRepresentable(page: page ?? owned.page, url: page == nil ? url : nil, ownsPage: page == nil, owned: owned)
    }

    /// How the system's swipe gestures go back and forward in the page's history.
    public struct BackForwardNavigationGesturesBehavior: Hashable, Sendable {
        let raw: Int
        public static let automatic = BackForwardNavigationGesturesBehavior(raw: 0)
        public static let enabled = BackForwardNavigationGesturesBehavior(raw: 1)
        public static let disabled = BackForwardNavigationGesturesBehavior(raw: 2)
    }

    /// Whether pinching zooms the page.
    public struct MagnificationGesturesBehavior: Hashable, Sendable {
        let raw: Int
        public static let automatic = MagnificationGesturesBehavior(raw: 0)
        public static let enabled = MagnificationGesturesBehavior(raw: 1)
        public static let disabled = MagnificationGesturesBehavior(raw: 2)
    }

    /// Whether pressing a link shows a preview of it.
    public struct LinkPreviewBehavior: Hashable, Sendable {
        let raw: Int
        public static let automatic = LinkPreviewBehavior(raw: 0)
        public static let enabled = LinkPreviewBehavior(raw: 1)
        public static let disabled = LinkPreviewBehavior(raw: 2)
    }

    /// Whether a page's element may fill the screen.
    public struct ElementFullscreenBehavior: Hashable, Sendable {
        let raw: Int
        public static let automatic = ElementFullscreenBehavior(raw: 0)
        public static let enabled = ElementFullscreenBehavior(raw: 1)
        public static let disabled = ElementFullscreenBehavior(raw: 2)
    }

    /// The element a context menu is for.
    public struct ActivatedElementInfo: Hashable, Sendable {
        public let linkURL: URL?
    }
}

/// The page a `WebView(url:)` makes, once.
@MainActor final class _OwnedPage {
    lazy var page = WebPage()
    /// The URL last loaded into it.
    var loaded: URL?
}

/// The settings the `webView…` modifiers put in the environment.
struct _WebViewSettings: Equatable {
    var backForwardGestures = WebView.BackForwardNavigationGesturesBehavior.automatic
    var magnification = WebView.MagnificationGesturesBehavior.automatic
    var linkPreviews = WebView.LinkPreviewBehavior.automatic
    var textSelection = true
    var elementFullscreen = WebView.ElementFullscreenBehavior.automatic
    var contentBackground = Visibility.automatic
}

struct _WebViewSettingsKey: EnvironmentKey {
    static let defaultValue = _WebViewSettings()
}

extension EnvironmentValues {
    var _webViewSettings: _WebViewSettings {
        get { self[_WebViewSettingsKey.self] }
        set { self[_WebViewSettingsKey.self] = newValue }
    }
}

struct _WebViewRepresentable: UIViewRepresentable {
    let page: WebPage
    let url: URL?
    let ownsPage: Bool
    let owned: _OwnedPage

    func makeUIView(context: Context) -> WKWebView { page._webView }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let settings = context.environment._webViewSettings
        webView.allowsBackForwardNavigationGestures = settings.backForwardGestures != .disabled
        webView.allowsLinkPreview = settings.linkPreviews != .disabled
        webView.configuration.preferences.isElementFullscreenEnabled = settings.elementFullscreen == .enabled
        webView.isOpaque = settings.contentBackground != .hidden
        page._setTextSelection(settings.textSelection)
        if ownsPage, url != owned.loaded {
            owned.loaded = url
            if let url { page.load(URLRequest(url: url)) }
        }
    }

    /// The web view takes the space it's offered, as on iOS.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: WKWebView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

extension WebPage {
    /// The page's theme color: nil, as Android doesn't report it.
    @preconcurrency @MainActor public final var themeColor: Color? { _webView.themeColor.map(Color.init(uiColor:)) }
}

extension WebPage.NavigationAction {
    /// Empty: navigations on Android come from touches, without modifier keys.
    @preconcurrency @MainActor public var modifierFlags: EventModifiers { [] }
}

nonisolated extension View {
    /// Whether swipes go back and forward in a web view's history. Android's web view has no such swipes: the
    /// system's Back goes back in the app.
    public func webViewBackForwardNavigationGestures(_ value: WebView.BackForwardNavigationGesturesBehavior) -> some View {
        transformEnvironment(\._webViewSettings) { $0.backForwardGestures = value }
    }

    /// Whether pinching zooms a web view's page. Android's web view zooms as the page's viewport allows.
    public func webViewMagnificationGestures(_ value: WebView.MagnificationGesturesBehavior) -> some View {
        transformEnvironment(\._webViewSettings) { $0.magnification = value }
    }

    /// Whether pressing a link previews it. Android has no link previews.
    public func webViewLinkPreviews(_ value: WebView.LinkPreviewBehavior) -> some View {
        transformEnvironment(\._webViewSettings) { $0.linkPreviews = value }
    }

    /// Whether a web view's text can be selected: `.disabled` styles its pages with `user-select: none`.
    public func webViewTextSelection<S: TextSelectability>(_ selectability: S) -> some View {
        transformEnvironment(\._webViewSettings) { $0.textSelection = S.allowsSelection }
    }

    /// Whether a page's element may fill the screen.
    public func webViewElementFullscreenBehavior(_ value: WebView.ElementFullscreenBehavior) -> some View {
        transformEnvironment(\._webViewSettings) { $0.elementFullscreen = value }
    }

    /// Whether a web view draws its background behind the page. Android's web view draws the page's own.
    public func webViewContentBackground(_ visibility: Visibility) -> some View {
        transformEnvironment(\._webViewSettings) { $0.contentBackground = visibility }
    }
}
