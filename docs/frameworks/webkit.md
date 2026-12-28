[AndroidKit](../../README.md) / [Other frameworks](README.md)

# WebKit and SafariServices

`WKWebView` on Android's web view, and `SFSafariViewController` on the browser's Custom Tab.

On this page:

- [WebKit](#webkit)
- [SafariServices](#safariservices)

## WebKit

`WKWebView` with `WKWebViewConfiguration`, `WKPreferences`, `WKWebpagePreferences`, `WKUserContentController`,
`WKUserScript`, `WKScriptMessage`, `WKScriptMessageHandler` and `WKScriptMessageHandlerWithReply`, `WKNavigation`,
`WKNavigationAction` and the policies, `WKFrameInfo`, `WKNavigationDelegate`, `WKUIDelegate`, `WKError`,
`WKBackForwardList`, `WKHTTPCookieStore`, `WKWebsiteDataStore`'s records, `WKURLSchemeHandler`, `WKDownload`, and
the settings and results of finding, snapshots and PDFs, and SwiftUI's `WebPage` and `WebView`. `import WebKit`
brings in UIKit (and FoundationNetworking, for `URLRequest`), as on iOS; it depends on SwiftUI for `WebView` and
its modifiers without re-exporting it.

<details>
<summary>More about WebKit</summary>

The web view is the Android `WebView` UIWebView uses (see
[Documents, printing and notifications](../uikit/services.md#documents-printing-and-notifications)), in a panel window kept over the
view's frame and hidden while the view can't be seen. A hidden or zero-sized web view still loads pages, runs
scripts and delivers its pages' messages.

- **Loading.** `load(_:)`, `loadHTMLString(_:baseURL:)`, `load(_:mimeType:characterEncodingName:baseURL:)` and
  `loadFileURL(_:allowingReadAccessTo:)` ask the navigation delegate's `decidePolicyFor` first, and load once it
  allows. Then the delegate hears `didStartProvisionalNavigation`, `didCommit` and `didFinish` with the navigation
  `load` returned, or `didFailProvisionalNavigation` (before the commit) or `didFail` (after) with `NSURLError` codes.
  A server certificate the device doesn't trust cancels the load and fails it with
  `NSURLErrorServerCertificateUntrusted` (or `HasBadDate`, `NotYetValid`), as on iOS; there's no challenge to answer.
  Navigations the page starts (links, redirects, script) are asked about too. A redirect keeps the load's
  navigation and headers, is reported with `didReceiveServerRedirectForProvisionalNavigation`, and fails the load
  (WebKit's frame load interrupted, code 102) if the delegate cancels it. A new load, `goBack()`, `goForward()` or
  `reload()` drops the decisions still pending and ends the load in progress with `NSURLErrorCancelled`, as on iOS.
  `title`, `url`, `isLoading`, `canGoBack`, `goBack()`, `goForward()`, `reload()` and `stopLoading()` work.
- **Older SDKs' delegate methods.** Each delegate method with a completion is a requirement in both the current
  shape (`@escaping @MainActor @Sendable`) and the older one (a plain `@escaping` closure), so delegates written
  for either are called. Swift matches methods to requirements by type, where iOS matches selectors: a method with
  another closure type (say `@escaping @MainActor` without `@Sendable`) matches neither, and the default runs.
- **Messages.** Pages post to the configuration's handlers with
  `window.webkit.messageHandlers.<name>.postMessage(value)`, as on iOS, through an object AndroidKit gives the page
  (`addJavascriptInterface`). The handler gets the value converted through JSON. Handlers added or removed while a
  page is open apply to it at once.
- **User scripts** run once in each page, `atDocumentStart` ones before `atDocumentEnd` ones, in the order they were
  added. `atDocumentEnd` ones run before the delegate hears `didFinish`.
- **Scripts.** `evaluateJavaScript(_:completionHandler:)`, the forms with a frame and content world and the `async`
  forms give the result converted from JSON. `callAsyncJavaScript` runs the body as an async function with the
  arguments as its parameters, awaits what it returns and sends the value back through AndroidKit's message object;
  a thrown error fails with `WKError.javaScriptExceptionOccurred` and its message.
- **Replying handlers.** `addScriptMessageHandler(_:contentWorld:name:)`: the page's `postMessage` returns a promise
  that the handler's reply resolves, or its error text rejects. A handler may implement the `replyHandler` method or
  the `async` one.
- **Async delegate methods.** The `async` shapes of the navigation and UI delegates' decisions and dialogs are
  requirements too; the other shapes' defaults call them through `Task.immediate`, so one that returns without
  waiting answers at once, and one that waits answers later (for a page's navigation, as a late answer).
- **History.** `backForwardList` reads the Android web view's history (`copyBackForwardList`) each time, with the
  same item for a page in the same place; `go(to:)` steps through it (`goBackOrForward`).
- **Finding and media.** `find(_:configuration:)` uses the page's `window.find`. `pauseAllMediaPlayback`,
  `setAllMediaPlaybackSuspended`, `requestMediaPlaybackState` and `closeAllMediaPresentations` act on the page's
  `audio` and `video` elements, full screen and picture in picture through scripts.
- **Snapshots and PDFs.** `takeSnapshot` draws the Android web view into a bitmap, cropped to the configuration's
  rect and scaled to its width; `createPDF` and `pdf(configuration:)` draw it into a one-page PDF (`PdfDocument`).
- **The app's own loads.** `loadSimulatedRequest` shows the data or HTML as the request URL's page;
  `loadFileRequest` loads a file. `overrideReferrer` is sent as the `Referer` of the app's loads.
- **URL scheme handlers.** `setURLSchemeHandler(_:forURLScheme:)`: the Android web view hands the requests for the
  scheme's URLs to the handler (`shouldInterceptRequest`) and waits for its answer, which becomes the page or
  resource.
- **Cookies and site data.** `WKHTTPCookieStore` reads, sets and deletes cookies in Android's `CookieManager`, and
  its cookie policy is `setAcceptCookie`. `fetchDataRecords` lists a record for each site with cookies;
  `removeData` deletes a site's cookies and storage (`WebStorage.deleteOrigin`) or all of a type's data, and a cache
  type empties the cache.
- **Downloads.** `startDownload(using:)`, `resumeDownload(fromResumeData:)` and a `.download` navigation policy
  (which calls `navigationAction:didBecome:`) fetch the file with `URLSession`; the delegate picks the destination,
  the file is written there as it arrives, and the delegate hears `downloadDidFinish` or `didFailWithError`. An
  existing destination cancels the download. File URLs are copied. As on iOS, `cancel(_:)` and a lost connection
  give resume data once some of the file arrived, and the partial file stays put. Resuming continues that file with
  a range request (`If-Range` on the response's ETag or Last-Modified) without asking for a destination again, and
  starts over when the partial file is gone or the server sends the whole file. Data that isn't resume data stops
  the app, as iOS's exception does. Resume data from iOS can't be resumed here, or the other way round.
- **Dialogs.** `alert`, `confirm` and `prompt` go to the UI delegate; without one, alerts are dismissed and confirms
  and prompts cancelled, as on iOS. `window.close()` calls `webViewDidClose(_:)`.
- **The renderer ending** calls `webViewWebContentProcessDidTerminate(_:)`. The dead Android web view is dropped, and
  `reload()` or the next load makes a new one.
- **Back.** The system's Back, pressed while the web view has the key focus, goes back in the app, as with UIWebView.
- **`WebPage`** is an `Observable` page over a `WKWebView` of its own: its `url`, `title`, `isLoading`,
  `estimatedProgress`, `backForwardList` and the other properties are observed, `load` returns the load's
  `NavigationEvent`s as an async sequence that throws its `NavigationError`, and `navigations` sees every load. The
  `NavigationDeciding` and `DialogPresenting` values answer the page's navigation decisions and dialogs (with no
  presenter, confirms are cancelled and prompts dismissed), `Configuration` makes the web view's configuration,
  with its URL scheme handlers answering from their async sequences. `callJavaScript` runs as `callAsyncJavaScript`,
  and `exported(as:)` gives a PDF or a PNG snapshot.
- **`WebView`** shows a `WebPage` (or a page it makes for a URL, loading it again when the URL changes) through
  `UIViewRepresentable`, filling the space it's offered. `webViewBackForwardNavigationGestures`,
  `webViewLinkPreviews`, `webViewElementFullscreenBehavior`, `webViewContentBackground` and
  `webViewTextSelection` reach the web view, which shows only text selection (by a style in the page).
- **Web extensions' content scripts.** `WKWebExtension(resourceBaseURL:)` reads an extension's folder: its
  manifest.json (manifest version 2 or 3, with `__MSG_...__` names from `_locales` in the user's language or the
  default locale), its requested and optional permissions and host patterns, its icons, and the problems in its
  entries (`errors`). `WKWebExtension.MatchPattern` parses and matches match patterns, URLs and other patterns as
  iOS does. A `WKWebExtensionContext` keeps what the app grants or denies (with expiry dates and the permission
  notifications), and a `WKWebExtensionController` loads contexts. Web views whose configuration (or `WebPage`'s)
  has the controller as `webExtensionController` run each loaded extension's `content_scripts` (and their style
  sheets) in the pages its patterns and globs match, where the context has been granted the host.
- **HTML into attributed strings.** `NSAttributedString.fromHTML` (data, string, file URL or request, `async`) and
  `loadFromHTML` (with a completion on the main queue) read HTML with UIKit's HTML reader (see
  [Text](../uikit/text.md#text)), and `readAccessURL` is accepted.

</details>

<details>
<summary>Limits (21 items)</summary>

- **The two delegates are strictly main-actor isolated.** `WKNavigationDelegate` and `WKUIDelegate` aren't
  `@preconcurrency` like the rest of WebKit and UIKit: in a Swift module that would erase the `@MainActor @Sendable`
  that tells their two shapes of each method apart. A class that isn't a UIKit subclass and conforms to one in its own
  declaration becomes strictly main-actor isolated, so Swift 5 code that uses it from nonisolated code gets an error
  where iOS gives none. (A view controller that conforms keeps its superclass's lenient isolation.)
- **Above UIKit's drawing.** As with UIWebView, the web view is always on top of UIKit's views: views and alerts over
  it are hidden behind it. `scrollView` is a stand-in that the page doesn't scroll, and `isOpaque`, the background
  colors, `pageZoom`, `allowsBackForwardNavigationGestures` and `allowsLinkPreview` have no effect.
- **Document-start scripts run late in pages from the network.** Android's framework `WebView` can't run a script
  before the page's own. In HTML the app loads itself (`loadHTMLString` and `load(_:mimeType:...)` with `text/html`),
  the `atDocumentStart` scripts and the `messageHandlers` object are written into the page as `<script>` elements
  ahead of its own (after any byte order mark, leading comments and doctype), so its inline scripts can post
  messages. XHTML (`application/xhtml+xml`) is loaded as it is, as XML allows nothing outside the root element. For
  other loads they're added when the load starts, again when the page's content is first committed and again when it
  finishes, once per document, so a page's early scripts may run before them. `atDocumentEnd` scripts run when the page has finished loading (`onPageFinished`, after its images
  and frames), not at `DOMContentLoaded`. Scripts are evaluated in the main frame only, whatever `forMainFrameOnly` says, and every content
  world is the page's own.
- **Message bodies go through JSON.** Dates arrive as strings, and values JSON can't hold (functions, DOM nodes)
  become `null` or are left out. `frameInfo` describes the main frame. The message object is visible to every frame
  and origin the web view loads; check `message.frameInfo` or the body before trusting a message, as on iOS.
- **Script results.** Android reports `null`, `undefined` and an exception alike, so all give a nil result with no
  error. The `async` form returns `Any?`.
- **Policy.** Android needs a page's navigation decision at once. When `decisionHandler` is called later, the
  navigation is cancelled and, if allowed, loaded again then, as a GET without the page's form data or headers
  (a redirect of the app's own load keeps the load's headers). `navigationType` is `.linkActivated` for a link the
  user clicked and `.formSubmitted` for a form the user submitted (AndroidKit's script in the page reports clicks
  and submissions); a navigation a script starts, even from a tap handler, and a redirect are `.other`. Until that
  script has reached the page (early in a load), and in a page where it can't run, every navigation from a user
  gesture is `.linkActivated`. A form submitted with a POST isn't asked about: Android doesn't report it. AndroidKit
  treats any page start while a load is still provisional (before its content is drawn, which a hidden web view
  may never report) as a redirect of that load. `targetFrame` is always the main frame. `.download` downloads the
  request instead (as a GET, with `URLSession`). `goBack()`, `goForward()`, `go(to:)` and `reload()` aren't asked about.
  `decidePolicyFor navigationResponse` and `createWebViewWith` are never called: Android doesn't report responses, and `target="_blank"` links and
  `window.open` load in the same web view.
- **Settings Android decides.** `WKPreferences.javaScriptEnabled` and `allowsContentJavaScript` (the
  configuration's default, or what the navigation delegate answers for a navigation) turn off all of the web view's
  JavaScript, as Android can't keep the app's own: user scripts, message handlers and `evaluateJavaScript` stop working
  too, and navigations the page starts are no longer told apart as link or form ones. `minimumFontSize` is in CSS
  pixels, and 0 keeps Android's minimum of 8; `isFraudulentWebsiteWarningEnabled` turns Safe Browsing on or off. The
  media playback settings except `mediaTypesRequiringUserActionForPlayback`, `applicationNameForUserAgent`, the
  content mode and the data store are kept but have no effect (use `customUserAgent`), as are `dataDetectorTypes`
  (Android detects no data in pages), the inline prediction, adaptive glyph and selection settings, the other newer
  `WKPreferences` and `WKWebpagePreferences` settings, `WKContentWorld.Configuration`, the viewport insets and
  `obscuredContentInsets`. The default data store is the app's one persistent store.
  `isInspectable` turns on remote debugging for all of the app's web views. `estimatedProgress` is 0.1 while loading
  and 1 after. `loadFileURL` lets the page read any file the app can, not just `readAccessURL`.
- **The configuration isn't copied.** `configuration` is the object the web view was made with (iOS keeps a copy),
  so changing it later can affect the web view.
- **Asked of no delegate.** Android's web view doesn't hand WebKit authentication challenges, form submissions,
  context menus, edit menus, file inputs or permission requests, so those delegate methods are never called. Pages
  get no camera, microphone or location (Android's web view denies them when not asked), so `cameraCaptureState`
  and `microphoneCaptureState` are always `.none` and `fullscreenState` `.notInFullscreen`.
- **Content worlds and frames.** Every script runs in the main frame's page world, whatever frame or world is given.
- **`callAsyncJavaScript` and replies** need AndroidKit's message object, so they work in pages loaded after the web
  view was made (every page but one already open in a reused Android web view). Arguments and results go through
  JSON; a result JSON can't hold fails with `WKError.javaScriptResultTypeIsUnsupported`.
- **`find`** selects the next match only; it doesn't count matches or show a find bar.
- **Snapshots and PDFs** show the visible part of the page, not the whole document; `afterScreenUpdates` and
  `allowTransparentBackground` are ignored. A web view that was never laid out has nothing to draw.
- **URL scheme handlers.** The answer is handed over whole at `didFinish()`, not streamed, and the page waits at most
  a minute. Status codes from 300 to 399 become 200 (Android takes no redirects there). Android doesn't say when the
  page stops waiting, so `webView(_:stop:)` is called only for the tasks still open when the renderer ends.
- **Cookies.** Android reports a URL's cookies as names and values: a cookie read back has the URL's host as its
  domain and "/" as its path, unless it was set through the store. `allCookies()` lists the cookies of the sites the
  app's web views loaded and those set through the store. Observers hear of the store's own changes only.
  `removeData(ofTypes:modifiedSince:)` removes everything of the types whatever the date, and site data records
  only list cookies.
- **Downloads** don't carry the web view's cookies, follow redirects and answer challenges as `URLSession` does
  (the delegate isn't asked), and have no placeholders.
- **Web extensions run only content scripts.** Android's web view has no WebExtension runtime, so the rest of an
  extension is unavailable on Android: background content (`loadBackgroundContent`), actions and popups, commands,
  message ports, extension storage (`DataRecord` and the controller's data calls), the controller's delegate, and
  tabs and windows (`WKWebExtensionTab`, `WKWebExtensionWindow` and the calls that take them), as is
  `init(appExtensionBundle:)`, as Android has no app extension bundles. Content scripts run in the page's own world
  (Android has no isolated worlds) and in the main frame only (`all_frames` is ignored), with no `browser.*` or
  `chrome.*` APIs. Each entry's files run together in one block that tests the page's URL and the grants, so their
  top-level `let`, `const` and `class` names don't reach other entries. `document_end` and `document_idle` run as
  user scripts at document end. Changes to grants apply to the pages loaded next, and a grant that expires stops
  applying when a page loads. Pages can't load the extension's own `webkit-extension://` URLs.
- **Unavailable on Android** (a compile error there): peek and pop previews, Writing Tools (`conversationContext`, `writingToolsBehavior`,
  `isWritingToolsActive`), Screen Time (`isBlockedByScreenTime`, `showsSystemScreenTimeBlockingView`), Lockdown Mode
  (`isLockdownModeEnabled`), separate data stores (`nonPersistent()` and `init(forIdentifier:)`), as `android.webkit`
  keeps one persistent store per process (`WebView.setDataDirectorySuffix` picks it once, before the first web view,
  and profiles need the AndroidX WebKit library), and `proxyConfigurations`, as `android.webkit` has no proxy setting
  (`ProxyController` is in the AndroidX WebKit library).
- **Stores by identifier.** As no store has an identifier, `identifier` is nil, `fetchAllDataStoreIdentifiers` and
  `allDataStoreIdentifiers` list none, and `remove(forIdentifier:)` has nothing to remove and succeeds.
- **`WebPage` and `WebView`.** `themeColor` is always nil and `modifierFlags` empty. `isLockdownModeEnabled` is
  unavailable, as on the web view. The back-forward, magnification, link preview and content background settings
  have no effect, as on the web view. The context menu, scroll position and geometry modifiers, `serverTrust` and
  `transferRepresentation` aren't provided yet.
- **Not provided yet:** content rule lists, `interactionState`,
  `createWebArchiveData`, `fetchData`/`restoreData`, `serverTrust`, find interactions, and JavaScript handles and
  buffers. HTML read into attributed strings has the styles UIKit's HTML reader knows, not a web view's layout.
  Without AndroidKit's `WebViewBridge` in the APK, every load
  fails with `NSURLErrorUnsupportedURL` and scripts with `WKError.webViewInvalidated`.

</details>

## SafariServices

`SFSafariViewController` with its `Configuration`, `DismissButtonStyle`, `preferredBarTintColor`,
`preferredControlTintColor`, `prewarmConnections(to:)` and `SFSafariViewControllerDelegate`, and the error values:
`SFError`, `SSReadingListError` and the deprecated `SFAuthenticationError` (an `NSError` in their domain casts to
them, and `catch SFError.loadingInterrupted` matches), `SFContentBlockerErrorCode` and the extension keys
`SFExtensionMessageKey` and `SFExtensionProfileKey`. `import SafariServices` brings in UIKit, as on iOS.

<details>
<summary>More about SafariServices</summary>

Presented, the controller opens its URL in the browser's in-app tab: an `ACTION_VIEW` intent with the
[Custom Tabs](https://developer.chrome.com/docs/android/custom-tabs) extras, which Chrome, Firefox, Edge and Samsung
Internet show over the app with the toolbar color `preferredBarTintColor` gives (no AndroidX library is needed; a
browser without Custom Tabs opens the page as usual). While the tab is open, the controller stays presented, see
through, over its presenter, so `presentedViewController` is the `SFSafariViewController`. When the user comes back
from the tab, it dismisses itself and the delegate gets `safariViewControllerDidFinish(_:)`.

When no browser takes the URL, or the platform can't start activities, the controller shows the page itself: a bar
with the dismiss button (`Done`, `Close` or `Cancel`, in `preferredControlTintColor`) and the page's host, over a
`WKWebView`. Back goes back in the page's history first; links with other schemes (`tel:`, `mailto:`, other apps')
go to the system. The delegate then also gets `didCompleteInitialLoad` and `initialLoadDidRedirectTo`.

</details>

<details>
<summary>Limits (8 items)</summary>

- **The browser's tab is another app's activity.** The app can't close it: dismissing the controller while the tab is
  open leaves the tab up. The delegate isn't told when the first load completes or redirects, and the toolbar's
  icons take the color Custom Tabs pick for the toolbar, not `preferredControlTintColor`. The close button is always
  ×, whatever `dismissButtonStyle` says.
- **Coming back is any return to the app.** The controller closes the next time the app becomes active after leaving
  it, whether the user closed the tab or switched back to the app another way.
- **Presentation.** Where a browser service exists, the controller is made with `.overFullScreen` and a cross
  dissolve, otherwise `.fullScreen`. An app that sets `modalPresentationStyle` keeps its own.
- **Back.** Dismissing the in-app page with the system's Back (once its history is used up) doesn't call
  `safariViewControllerDidFinish(_:)`; only its dismiss button does.
- **Never asked:** `activityItemsFor`, `excludedActivityTypesFor` and `safariViewControllerWillOpenInBrowser`
  (Custom Tabs have the browser's own share menu). `entersReaderIfAvailable` has no effect. URLs that aren't http
  or https stop the app, as on iOS.
- **Prewarming looks up addresses only.** `prewarmConnections(to:)` resolves each URL's host on a background queue
  (`getaddrinfo`), which fills the system's DNS cache that the browser and the in-app page use. The browser's own
  connections aren't opened early: that takes a Custom Tabs service connection. `invalidate()` stops lookups that
  haven't started.
- **Unavailable on Android** (a use doesn't compile): `SFContentBlockerManager` and `SFContentBlockerState`,
  `SFSafariExtensionManager` and `SFSafariExtensionState`, `SFSafariSettings` (Android has no Safari, its
  extensions or its settings), `SSReadingList` (no Reading List), `SFSafariViewController.ActivityButton` and
  `Configuration.activityButton` (Custom Tabs can't run Safari extensions), `Configuration.eventAttribution` (no
  Private Click Measurement) and `SFSafariViewController.DataStore` (the browser keeps the Custom Tab's website data,
  which apps can't clear).
- **Not provided yet:** `SFAuthenticationSession` and the Add to Home Screen activity item
  (`SFAddToHomeScreenActivityItem`, `SFAddToHomeScreenInfo`). `ASWebAuthenticationSession` (AuthenticationServices)
  isn't here.

</details>
