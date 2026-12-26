import Foundation
import FoundationNetworking
import UIKit

// Navigations, what the navigation and UI delegates are told, and the errors web views report.

/// One page load a web view started: `load(_:)` and the other loading methods return it, and the navigation
/// delegate gets it for each step of that load.
@preconcurrency @MainActor open class WKNavigation: NSObject {
    /// The content mode the page loaded with; always `.mobile` on Android.
    open var effectiveContentMode: WKWebpagePreferences.ContentMode { .mobile }

    override init() { super.init() }
}

/// What started a navigation.
public enum WKNavigationType: Int, Sendable {
    case linkActivated = 0
    case formSubmitted = 1
    case backForward = 2
    case reload = 3
    case formResubmitted = 4
    case other = -1
}

/// Whether a navigation goes ahead.
public enum WKNavigationActionPolicy: Int, Sendable {
    case cancel = 0
    case allow = 1
    /// Treated as `.cancel`: Android's web view doesn't download.
    case download = 2
}

/// Whether a response is shown. Android doesn't ask, so web views never use it.
public enum WKNavigationResponsePolicy: Int, Sendable {
    case cancel = 0
    case allow = 1
    case download = 2
}

/// Where a page's content comes from: scheme, host and port.
@preconcurrency @MainActor open class WKSecurityOrigin: NSObject {
    open private(set) var `protocol`: String
    open private(set) var host: String
    /// 0 for the scheme's default port.
    open private(set) var port: Int

    init(url: URL?) {
        `protocol` = url?.scheme ?? ""
        host = url?.host ?? ""
        port = url?.port ?? 0
        super.init()
    }
}

/// A frame of a page. Android reports only the main frame's navigations, so every frame info a web view
/// hands out describes its main frame.
@preconcurrency @MainActor open class WKFrameInfo: NSObject {
    open private(set) var isMainFrame: Bool
    open private(set) var request: URLRequest
    open private(set) var securityOrigin: WKSecurityOrigin
    open private(set) weak var webView: WKWebView?

    init(webView: WKWebView?, request: URLRequest, isMainFrame: Bool = true) {
        self.isMainFrame = isMainFrame
        self.request = request
        securityOrigin = WKSecurityOrigin(url: request.url)
        self.webView = webView
        super.init()
    }
}

/// A navigation the navigation delegate decides on: its request, what started it, and its frames.
@preconcurrency @MainActor open class WKNavigationAction: NSObject {
    open private(set) var request: URLRequest
    open private(set) var navigationType: WKNavigationType
    open private(set) var sourceFrame: WKFrameInfo
    /// The frame to load in; Android loads every navigation it reports in the main frame.
    open private(set) var targetFrame: WKFrameInfo?
    /// Never true: Android's web view doesn't say.
    open var shouldPerformDownload: Bool { false }
    open var modifierFlags: UIKeyModifierFlags { [] }
    /// Empty: navigations on Android come from touches, not mouse buttons.
    open var buttonNumber: UIEvent.ButtonMask { [] }
    /// Never true: Android's web view has no content rule lists.
    open var isContentRuleListRedirect: Bool { false }
    /// The navigation of the app's own load this action is for; nil for the navigations pages start.
    open private(set) weak var mainFrameNavigation: WKNavigation?

    init(request: URLRequest, navigationType: WKNavigationType, webView: WKWebView, source: URLRequest?, navigation: WKNavigation? = nil) {
        self.request = request
        self.navigationType = navigationType
        mainFrameNavigation = navigation
        sourceFrame = WKFrameInfo(webView: webView, request: source ?? request)
        targetFrame = WKFrameInfo(webView: webView, request: request)
        super.init()
    }
}

/// A response the navigation delegate could decide on. Android's web view doesn't report responses, so the
/// delegate is never asked.
@preconcurrency @MainActor open class WKNavigationResponse: NSObject {
    open private(set) var response: URLResponse
    open private(set) var isForMainFrame: Bool
    open private(set) var canShowMIMEType: Bool
    open private(set) weak var mainFrameNavigation: WKNavigation?

    init(response: URLResponse, isForMainFrame: Bool, canShowMIMEType: Bool) {
        self.response = response
        self.isForMainFrame = isForMainFrame
        self.canShowMIMEType = canShowMIMEType
        super.init()
    }
}

/// What a page asks for when it opens a window (`window.open`).
@preconcurrency @MainActor open class WKWindowFeatures: NSObject {
    open private(set) var menuBarVisibility: NSNumber?
    open private(set) var statusBarVisibility: NSNumber?
    open private(set) var toolbarsVisibility: NSNumber?
    open private(set) var allowsResizing: NSNumber?
    open private(set) var x: NSNumber?
    open private(set) var y: NSNumber?
    open private(set) var width: NSNumber?
    open private(set) var height: NSNumber?

    override init() { super.init() }
}

/// Follows a web view's page loads and decides which navigations go ahead. Every method is optional.
///
/// Each method with a completion comes in two shapes: the current SDKs' (`@MainActor @Sendable` completion) and
/// the older SDKs' (plain completion). Swift matches a delegate's method to a requirement by its exact type, where
/// iOS matches Objective-C selectors, so both are requirements here, and a delegate may implement either one.
///
/// Unlike the rest of WebKit it isn't `@preconcurrency`: that would erase the completions' `@MainActor @Sendable`
/// from the two shapes' types, so the default implementations of both would get the same symbol.
@MainActor public protocol WKNavigationDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void)
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void)
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy, WKWebpagePreferences) -> Void)
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void)
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void)
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void)
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!)
    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!)
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error)
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!)
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!)
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error)
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView)
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences) async
        -> (WKNavigationActionPolicy, WKWebpagePreferences)
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void)
    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?)
    func webView(_ webView: WKWebView, authenticationChallenge challenge: URLAuthenticationChallenge,
                 shouldAllowDeprecatedTLS decisionHandler: @escaping @MainActor @Sendable (Bool) -> Void)
    func webView(_ webView: WKWebView, shouldAllowDeprecatedTLSFor challenge: URLAuthenticationChallenge) async -> Bool
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload)
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload)
    func webView(_ webView: WKWebView, shouldGoTo backForwardListItem: WKBackForwardListItem, willUseInstantBack: Bool,
                 completionHandler: @escaping (Bool) -> Void)
    func webView(_ webView: WKWebView, shouldGoTo backForwardListItem: WKBackForwardListItem, willUseInstantBack: Bool) async -> Bool
    func webView(_ webView: WKWebView, willSubmitForm formInfo: WKFormInfo, submissionHandler: @escaping @MainActor @Sendable () -> Void)
    func webView(_ webView: WKWebView, willSubmitForm formInfo: WKFormInfo) async
}

/// What the default async decision with preferences returns, so the default before it knows to go on down the
/// chain (a delegate's own never returns it).
@MainActor private let _undecidedPreferences = WKWebpagePreferences()

// Web views ask the current shape with preferences. Each default hands the question on, through the older shape
// with preferences and the two shapes without, to whichever the delegate implements; the last allows.
extension WKNavigationDelegate {
    /// Without its own, asks the older shape.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        let handler: (WKNavigationActionPolicy) -> Void = { policy in decisionHandler(policy) }
        self.webView(webView, decidePolicyFor: navigationAction, decisionHandler: handler)
    }

    /// Without its own, asks the async shape (which answers at once unless the delegate implements it).
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        nonisolated(unsafe) let decisionHandler = decisionHandler
        Task.immediate { @MainActor in decisionHandler(await self.webView(webView, decidePolicyFor: navigationAction)) }
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        .allow
    }

    /// Without its own, the shapes without preferences decide.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences) async
        -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        (.allow, _undecidedPreferences)
    }

    /// Without its own, asks the older shape with preferences.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        let handler: (WKNavigationActionPolicy, WKWebpagePreferences) -> Void = { policy, preferences in decisionHandler(policy, preferences) }
        self.webView(webView, decidePolicyFor: navigationAction, preferences: preferences, decisionHandler: handler)
    }

    /// Without its own, asks the async shape with preferences, then the methods without preferences, as iOS does.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        nonisolated(unsafe) let decisionHandler = decisionHandler
        Task.immediate { @MainActor in
            let (policy, chosen) = await self.webView(webView, decidePolicyFor: navigationAction, preferences: preferences)
            guard chosen === _undecidedPreferences else {
                decisionHandler(policy, chosen)
                return
            }
            let handler: @MainActor @Sendable (WKNavigationActionPolicy) -> Void = { policy in decisionHandler(policy, preferences) }
            self.webView(webView, decidePolicyFor: navigationAction, decisionHandler: handler)
        }
    }

    /// Without its own, asks the older shape.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        let handler: (WKNavigationResponsePolicy) -> Void = { policy in decisionHandler(policy) }
        self.webView(webView, decidePolicyFor: navigationResponse, decisionHandler: handler)
    }

    /// Without its own, asks the async shape.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        nonisolated(unsafe) let decisionHandler = decisionHandler
        Task.immediate { @MainActor in decisionHandler(await self.webView(webView, decidePolicyFor: navigationResponse)) }
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        .allow
    }

    // Android's web view doesn't hand challenges, form submissions or back-forward steps to WebKit, so web views
    // never ask these; they're here for delegates written for iOS.

    public func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        nonisolated(unsafe) let challenge = challenge
        Task.immediate { @MainActor in
            let (disposition, credential) = await self.webView(webView, respondTo: challenge)
            completionHandler(disposition, credential)
        }
    }

    public func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        (.performDefaultHandling, nil)
    }

    public func webView(_ webView: WKWebView, authenticationChallenge challenge: URLAuthenticationChallenge,
                        shouldAllowDeprecatedTLS decisionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        nonisolated(unsafe) let challenge = challenge
        Task.immediate { @MainActor in decisionHandler(await self.webView(webView, shouldAllowDeprecatedTLSFor: challenge)) }
    }

    public func webView(_ webView: WKWebView, shouldAllowDeprecatedTLSFor challenge: URLAuthenticationChallenge) async -> Bool { false }

    /// Called when the delegate decides `.download` for a navigation, before the download starts.
    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {}
    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {}

    public func webView(_ webView: WKWebView, shouldGoTo backForwardListItem: WKBackForwardListItem, willUseInstantBack: Bool,
                        completionHandler: @escaping (Bool) -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Task.immediate { @MainActor in
            completionHandler(await self.webView(webView, shouldGoTo: backForwardListItem, willUseInstantBack: willUseInstantBack))
        }
    }

    public func webView(_ webView: WKWebView, shouldGoTo backForwardListItem: WKBackForwardListItem, willUseInstantBack: Bool) async -> Bool {
        true
    }

    public func webView(_ webView: WKWebView, willSubmitForm formInfo: WKFormInfo, submissionHandler: @escaping @MainActor @Sendable () -> Void) {
        Task.immediate { @MainActor in
            await self.webView(webView, willSubmitForm: formInfo)
            submissionHandler()
        }
    }

    public func webView(_ webView: WKWebView, willSubmitForm formInfo: WKFormInfo) async {}

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {}
    public func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {}
    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {}
    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {}
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {}
    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {}
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {}
}

/// Shows the UI a page asks for: JavaScript's `alert`, `confirm` and `prompt`, new windows, and closing.
/// Every method is optional; without one, alerts are dismissed, confirms and prompts cancelled, as on iOS. Each
/// dialog method comes in the current and the older SDKs' shape, as `WKNavigationDelegate`'s decisions do, and
/// for the same reason it isn't `@preconcurrency`.
@MainActor public protocol WKUIDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView?
    func webViewDidClose(_ webView: WKWebView)
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable () -> Void)
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable (Bool) -> Void)
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (String?) -> Void)
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void)
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void)
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void)
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo) async -> String?
    func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                 completionHandler: @escaping @MainActor @Sendable (UIContextMenuConfiguration?) -> Void)
    func webView(_ webView: WKWebView, contextMenuConfigurationFor elementInfo: WKContextMenuElementInfo) async -> UIContextMenuConfiguration?
    func webView(_ webView: WKWebView, contextMenuWillPresentForElement elementInfo: WKContextMenuElementInfo)
    func webView(_ webView: WKWebView, contextMenuForElement elementInfo: WKContextMenuElementInfo,
                 willCommitWithAnimator animator: any UIContextMenuInteractionCommitAnimating)
    func webView(_ webView: WKWebView, contextMenuDidEndForElement elementInfo: WKContextMenuElementInfo)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType, decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void)
    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo,
                 type: WKMediaCaptureType) async -> WKPermissionDecision
    func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void)
    func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void)
    func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo) async
        -> WKPermissionDecision
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void)
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]?
    func webView(_ webView: WKWebView, showLockdownModeFirstUseMessage message: String,
                 completionHandler: @escaping @MainActor @Sendable (WKDialogResult) -> Void)
    func webView(_ webView: WKWebView, showLockdownModeFirstUseMessage message: String) async -> WKDialogResult
    func webView(_ webView: WKWebView, willPresentEditMenuWithAnimator animator: any UIEditMenuInteractionAnimating)
    func webView(_ webView: WKWebView, willDismissEditMenuWithAnimator animator: any UIEditMenuInteractionAnimating)
    func webView(_ webView: WKWebView, insertInputSuggestion inputSuggestion: UIInputSuggestion)
}

extension WKUIDelegate {
    /// Never called: Android opens `target="_blank"` links and `window.open` in the same web view.
    public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction,
                        windowFeatures: WKWindowFeatures) -> WKWebView? {
        nil
    }

    public func webViewDidClose(_ webView: WKWebView) {}

    /// Without its own, asks the older shape.
    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                        completionHandler: @escaping @MainActor @Sendable () -> Void) {
        let handler: () -> Void = { completionHandler() }
        self.webView(webView, runJavaScriptAlertPanelWithMessage: message, initiatedByFrame: frame, completionHandler: handler)
    }

    /// Without its own, asks the older shape.
    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        let handler: (Bool) -> Void = { completionHandler($0) }
        self.webView(webView, runJavaScriptConfirmPanelWithMessage: message, initiatedByFrame: frame, completionHandler: handler)
    }

    /// Without its own, asks the older shape.
    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (String?) -> Void) {
        let handler: (String?) -> Void = { completionHandler($0) }
        self.webView(webView, runJavaScriptTextInputPanelWithPrompt: prompt, defaultText: defaultText, initiatedByFrame: frame,
                     completionHandler: handler)
    }

    /// Without its own, asks the async shape.
    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                        completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Task.immediate { @MainActor in
            await self.webView(webView, runJavaScriptAlertPanelWithMessage: message, initiatedByFrame: frame)
            completionHandler()
        }
    }

    /// Without its own, asks the async shape.
    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                        completionHandler: @escaping (Bool) -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Task.immediate { @MainActor in
            completionHandler(await self.webView(webView, runJavaScriptConfirmPanelWithMessage: message, initiatedByFrame: frame))
        }
    }

    /// Without its own, asks the async shape.
    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Task.immediate { @MainActor in
            completionHandler(await self.webView(webView, runJavaScriptTextInputPanelWithPrompt: prompt, defaultText: defaultText,
                                                 initiatedByFrame: frame))
        }
    }

    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {}

    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        false
    }

    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                        initiatedByFrame frame: WKFrameInfo) async -> String? {
        nil
    }

    // Android's web view doesn't hand context menus, permission requests, file inputs or edit menus to WebKit, so
    // web views never ask these; they're here for delegates written for iOS. (Without being asked, Android's web
    // view denies pages the camera, microphone and location.)

    public func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                        completionHandler: @escaping @MainActor @Sendable (UIContextMenuConfiguration?) -> Void) {
        Task.immediate { @MainActor in
            let configuration = await self.webView(webView, contextMenuConfigurationFor: elementInfo)
            nonisolated(unsafe) let value = configuration
            completionHandler(value)
        }
    }

    public func webView(_ webView: WKWebView, contextMenuConfigurationFor elementInfo: WKContextMenuElementInfo) async -> UIContextMenuConfiguration? {
        nil
    }

    public func webView(_ webView: WKWebView, contextMenuWillPresentForElement elementInfo: WKContextMenuElementInfo) {}
    public func webView(_ webView: WKWebView, contextMenuForElement elementInfo: WKContextMenuElementInfo,
                        willCommitWithAnimator animator: any UIContextMenuInteractionCommitAnimating) {}
    public func webView(_ webView: WKWebView, contextMenuDidEndForElement elementInfo: WKContextMenuElementInfo) {}

    public func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                        type: WKMediaCaptureType, decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        Task.immediate { @MainActor in
            decisionHandler(await self.webView(webView, decideMediaCapturePermissionsFor: origin, initiatedBy: frame, type: type))
        }
    }

    public func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo,
                        type: WKMediaCaptureType) async -> WKPermissionDecision {
        .prompt
    }

    public func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.prompt)
    }

    public func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        Task.immediate { @MainActor in
            decisionHandler(await self.webView(webView, requestGeolocationPermissionFor: origin, initiatedBy: frame))
        }
    }

    public func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo) async
        -> WKPermissionDecision {
        .prompt
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo,
                        completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void) {
        Task.immediate { @MainActor in
            completionHandler(await self.webView(webView, runOpenPanelWith: parameters, initiatedByFrame: frame))
        }
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        nil
    }

    public func webView(_ webView: WKWebView, showLockdownModeFirstUseMessage message: String,
                        completionHandler: @escaping @MainActor @Sendable (WKDialogResult) -> Void) {
        Task.immediate { @MainActor in
            completionHandler(await self.webView(webView, showLockdownModeFirstUseMessage: message))
        }
    }

    public func webView(_ webView: WKWebView, showLockdownModeFirstUseMessage message: String) async -> WKDialogResult { .showDefault }

    public func webView(_ webView: WKWebView, willPresentEditMenuWithAnimator animator: any UIEditMenuInteractionAnimating) {}
    public func webView(_ webView: WKWebView, willDismissEditMenuWithAnimator animator: any UIEditMenuInteractionAnimating) {}
    public func webView(_ webView: WKWebView, insertInputSuggestion inputSuggestion: UIInputSuggestion) {}
}

/// The error domain of web views' own errors (load errors use `NSURLErrorDomain`).
public let WKErrorDomain = "WKErrorDomain"

/// A web view's own error: its renderer ended, or a script failed or gave a result that can't be converted.
public struct WKError: Error, Hashable, Sendable, CustomNSError {
    public enum Code: Int, Sendable {
        case unknown = 1
        case webContentProcessTerminated = 2
        case webViewInvalidated = 3
        case javaScriptExceptionOccurred = 4
        case javaScriptResultTypeIsUnsupported = 5
        case contentRuleListStoreCompileFailed = 6
        case contentRuleListStoreLookUpFailed = 7
        case contentRuleListStoreRemoveFailed = 8
        case contentRuleListStoreVersionMismatch = 9
        case attributedStringContentFailedToLoad = 10
        case attributedStringContentLoadTimedOut = 11
        case javaScriptInvalidFrameTarget = 12
        case navigationAppBoundDomain = 13
        case javaScriptAppBoundDomain = 14
        case duplicateCredential = 15
        case malformedCredential = 16
        case credentialNotFound = 17
    }

    public let code: Code
    public var userInfo: [String: Any] { _userInfo }
    private let _message: String?

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        _message = userInfo[NSLocalizedDescriptionKey] as? String
    }

    private var _userInfo: [String: Any] { _message.map { [NSLocalizedDescriptionKey: $0] } ?? [:] }

    public static var errorDomain: String { WKErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { _userInfo }

    public static func == (lhs: WKError, rhs: WKError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var unknown: Code { .unknown }
    public static var webContentProcessTerminated: Code { .webContentProcessTerminated }
    public static var webViewInvalidated: Code { .webViewInvalidated }
    public static var javaScriptExceptionOccurred: Code { .javaScriptExceptionOccurred }
    public static var javaScriptResultTypeIsUnsupported: Code { .javaScriptResultTypeIsUnsupported }
    public static var contentRuleListStoreCompileFailed: Code { .contentRuleListStoreCompileFailed }
    public static var contentRuleListStoreLookUpFailed: Code { .contentRuleListStoreLookUpFailed }
    public static var contentRuleListStoreRemoveFailed: Code { .contentRuleListStoreRemoveFailed }
    public static var contentRuleListStoreVersionMismatch: Code { .contentRuleListStoreVersionMismatch }
    public static var attributedStringContentFailedToLoad: Code { .attributedStringContentFailedToLoad }
    public static var attributedStringContentLoadTimedOut: Code { .attributedStringContentLoadTimedOut }
    public static var javaScriptInvalidFrameTarget: Code { .javaScriptInvalidFrameTarget }
    public static var navigationAppBoundDomain: Code { .navigationAppBoundDomain }
    public static var javaScriptAppBoundDomain: Code { .javaScriptAppBoundDomain }
    public static var duplicateCredential: Code { .duplicateCredential }
    public static var malformedCredential: Code { .malformedCredential }
    public static var credentialNotFound: Code { .credentialNotFound }
}

/// Matches an error against a web view error code, as in `catch WKError.webViewInvalidated`.
public func ~= (code: WKError.Code, error: any Error) -> Bool {
    (error as? WKError)?.code == code
}
