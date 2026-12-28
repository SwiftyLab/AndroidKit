import Foundation
import FoundationNetworking
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

@MainActor private final class BrowserDelegate: NSObject, WKNavigationDelegate, WKUIDelegate,
    WKDownloadDelegate, WKScriptMessageHandlerWithReply {}

final class ChallengeSender: NSObject, URLAuthenticationChallengeSender, @unchecked Sendable {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected credential") }
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected response") }
    func cancel(_ challenge: URLAuthenticationChallenge) { Issue.record("Unexpected cancellation") }
    func performDefaultHandling(for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected handling") }
    func rejectProtectionSpaceAndContinue(with challenge: URLAuthenticationChallenge) { Issue.record("Unexpected rejection") }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct WebNavigationJourneyTests {
        private let url = URL(string: "https://example.org/report")!

        private func answer<T: Sendable>(
            _ ask: (@escaping @MainActor @Sendable (T) -> Void) -> Void
        ) async -> T {
            await withCheckedContinuation { continuation in ask { continuation.resume(returning: $0) } }
        }

        @Test func defaultPoliciesPreservePageAndFormNavigation() async throws {
            let service = FakeScriptingWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = nil }
            let delegate = BrowserDelegate()
            let page = PageController()
            let window = UIWindow(frame: UIScreen.main.bounds)
            window.rootViewController = page
            window.isHidden = false
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            let web = try #require(page.webView)
            defer { web.configuration.userContentController.removeAllScriptMessageHandlers() }
            web.navigationDelegate = delegate
            web.uiDelegate = delegate
            let request = URLRequest(url: url)
            let navigation = try #require(web.load(request))
            let engine = try #require(service.made.first)
            #expect(navigation.effectiveContentMode == .mobile)
            #expect(engine.loaded == [url.absoluteString])
            engine.didStartLoad?(url.absoluteString)
            let destination = url.appendingPathComponent("today")
            // The platform reports the redirected URL as current before delivering the callback.
            engine.loaded.append(destination.absoluteString)
            engine.didStartLoad?(destination.absoluteString)
            engine.didFinishLoad?(destination.absoluteString)
            #expect(web.url == destination && !web.isLoading)

            let action = WKNavigationAction(request: request, navigationType: .formSubmitted, webView: web,
                                            source: URLRequest(url: destination), navigation: navigation)
            #expect(!action.shouldPerformDownload && !action.isContentRuleListRedirect)
            #expect(action.modifierFlags.isEmpty && action.buttonNumber.isEmpty)
            let frame = try #require(action.targetFrame)
            let form = WKFormInfo(targetFrame: frame, sourceFrame: action.sourceFrame, submissionURL: url,
                                  httpMethod: "POST", formValues: ["day": "today"])
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                delegate.webView(web, willSubmitForm: form) { continuation.resume() }
            }
            let response = URLResponse(url: form.submissionURL, mimeType: "text/html", expectedContentLength: 10, textEncodingName: "utf-8")
            let result = WKNavigationResponse(response: response, isForMainFrame: true, canShowMIMEType: true)
            let policy: WKNavigationResponsePolicy = await answer {
                delegate.webView(web, decidePolicyFor: result, decisionHandler: $0)
            }
            #expect(policy == .allow)
            let previous = WKBackForwardListItem(url: destination, initialURL: url, title: "Today")
            let back: Bool = await answer { delegate.webView(web, shouldGoTo: previous, willUseInstantBack: true, completionHandler: $0) }
            #expect(back)
            let popup = delegate.webView(web, createWebViewWith: web.configuration, for: action, windowFeatures: WKWindowFeatures())
            #expect(popup == nil)
            let download = WKDownload(request: request, webView: web, userInitiated: true)
            delegate.webView(web, navigationAction: action, didBecome: download)
            delegate.webView(web, navigationResponse: result, didBecome: download)
            #expect(download.originalRequest == request && download.webView === web)
            delegate.webView(web, didFailProvisionalNavigation: navigation, withError: URLError(.cancelled))
            delegate.webView(web, didFail: navigation, withError: URLError(.timedOut))
            engine.renderProcessGone?()
            #expect(!web.isLoading)
            delegate.webViewDidClose(web)
        }

        @Test func scriptsAndReplyHandlersAreRemovedByWorldOrByName() async throws {
            let settings = WKContentWorld.Configuration()
            #expect(WKContentWorld.Configuration.supportsSecureCoding)
            let encoder = NSKeyedArchiver(requiringSecureCoding: true)
            settings.encode(with: encoder)
            encoder.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
            defer { decoder.finishDecoding() }
            let decoded = try #require(WKContentWorld.Configuration(coder: decoder))
            let isolated = WKContentWorld(configuration: decoded)
            let reports = WKContentWorld.world(name: "reports")
            #expect(isolated !== WKContentWorld.defaultClient && reports === WKContentWorld.world(name: "reports"))
            let controller = WKWebViewConfiguration().userContentController
            let script = WKUserScript(source: "document.title", injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: reports)
            controller.addUserScript(script)
            #expect(controller.userScripts.first === script)
            let delegate = BrowserDelegate()
            controller.addScriptMessageHandler(delegate, contentWorld: reports, name: "summary")
            controller.addScriptMessageHandler(delegate, contentWorld: reports, name: "detail")
            controller.addScriptMessageHandler(delegate, contentWorld: isolated, name: "status")
            let frame = WKFrameInfo(webView: nil, request: URLRequest(url: url))
            let message = WKScriptMessage(body: "today", webView: nil, frameInfo: frame, name: "summary", world: reports)
            let handler = try #require(controller._replyHandler(named: message.name))
            let (reply, error) = await handler.0.userContentController(controller, didReceive: message)
            #expect(reply == nil && error != nil && handler.1 === reports)
            controller.removeScriptMessageHandler(forName: "summary", contentWorld: reports)
            #expect(controller._replyHandler(named: "summary") == nil && controller._replyHandler(named: "detail") != nil)
            controller.removeAllScriptMessageHandlers(from: reports)
            #expect(controller._replyHandler(named: "detail") == nil && controller._replyHandler(named: "status") != nil)
            controller.removeAllScriptMessageHandlers()
            controller.removeAllUserScripts()
            #expect(controller._replyHandler(named: "status") == nil && controller.userScripts.isEmpty)
        }

        @Test func playbackAndDetectionOptionsRemainConsistentAcrossAPIs() {
            let config = WKWebViewConfiguration()
            config.preferences.javaScriptEnabled = false
            #expect(!config.preferences.javaScriptEnabled)
            config.mediaPlaybackRequiresUserAction = true
            #expect(config.requiresUserActionForMediaPlayback && config.mediaTypesRequiringUserActionForPlayback == .all)
            config.requiresUserActionForMediaPlayback = false
            #expect(!config.mediaPlaybackRequiresUserAction && config.mediaTypesRequiringUserActionForPlayback.isEmpty)
            config.mediaPlaybackAllowsAirPlay = false
            #expect(!config.mediaPlaybackAllowsAirPlay && !config.allowsAirPlayForMediaPlayback)
            config.dataDetectorTypes = [.phoneNumber, .link, .address, .calendarEvent, .trackingNumber, .flightNumber, .lookupSuggestion]
            #expect(config.dataDetectorTypes.rawValue == 127 && config.dataDetectorTypes.contains(.spotlightSuggestion))
            #expect(WKDataDetectorTypes.all.isSuperset(of: config.dataDetectorTypes))
            #expect(WKWebViewDataType.sessionStorage == WKWebViewDataType(rawValue: 1))
        }

        @Test func copyingFindAndExportOptionsFreezesTheRequestedArea() throws {
            let region = CGRect(x: 3, y: 4, width: 220, height: 100)
            let find = WKFindConfiguration()
            find.backwards = true
            find.wraps = false
            find.caseSensitive = true
            let search = try #require(find.copy(with: nil) as? WKFindConfiguration)
            find.caseSensitive = false
            #expect(search.backwards && !search.wraps && search.caseSensitive)
            let snapshot = WKSnapshotConfiguration()
            snapshot.rect = region
            snapshot.snapshotWidth = 110
            snapshot.afterScreenUpdates = false
            let image = try #require(snapshot.copy(with: nil) as? WKSnapshotConfiguration)
            snapshot.rect = .null
            #expect(image.rect == region && image.snapshotWidth == 110 && !image.afterScreenUpdates)
            let pdf = WKPDFConfiguration()
            pdf.rect = image.rect
            pdf.allowTransparentBackground = true
            let export = try #require(pdf.copy(with: nil) as? WKPDFConfiguration)
            pdf.rect = nil
            #expect(export.rect == region && export.allowTransparentBackground)
        }

        @Test func webErrorsBridgeAndDeduplicateByCode() {
            let codes = [WKError.unknown, WKError.webContentProcessTerminated, WKError.webViewInvalidated,
                         WKError.javaScriptExceptionOccurred, WKError.javaScriptResultTypeIsUnsupported,
                         WKError.contentRuleListStoreCompileFailed, WKError.contentRuleListStoreLookUpFailed,
                         WKError.contentRuleListStoreRemoveFailed, WKError.contentRuleListStoreVersionMismatch,
                         WKError.attributedStringContentFailedToLoad, WKError.attributedStringContentLoadTimedOut,
                         WKError.javaScriptInvalidFrameTarget, WKError.navigationAppBoundDomain, WKError.javaScriptAppBoundDomain,
                         WKError.duplicateCredential, WKError.malformedCredential, WKError.credentialNotFound]
            for (index, code) in codes.enumerated() {
                let error = WKError(code, userInfo: [NSLocalizedDescriptionKey: "Page unavailable"])
                let bridged = error as NSError
                #expect(bridged.domain == WKErrorDomain && bridged.code == index + 1)
                #expect(error.userInfo[NSLocalizedDescriptionKey] as? String == bridged.localizedDescription)
                #expect(Set([error, WKError(code)]).count == 1)
            }
        }
    }
}
