import Foundation
import FoundationNetworking
import Testing
@testable import UIKit
import UIKitPlatform
@testable import WebKit

extension SharedStateTests {
    @MainActor @Suite struct WebPageEventTests {
        @Test func webViewCallbacksReachThePageAndItsObservers() async throws {
            useTestFonts()
            DocumentServicesOverride.webViews = FakeExtendedWebViews()
            defer { DocumentServicesOverride.webViews = nil }
            let page = WebPage(navigationDecider: Decider(), dialogPresenter: Presenter())
            let web = page._webView
            let delegate = try #require(web.navigationDelegate as? _WebPageDelegate)
            let url = URL(string: "https://example.org/form")!
            let frame = WKFrameInfo(webView: web, request: URLRequest(url: url))
            let response = URLResponse(url: url, mimeType: "text/html", expectedContentLength: 1, textEncodingName: nil)
            let navigation = WKNavigationResponse(response: response, isForMainFrame: true, canShowMIMEType: true)
            let decision = await delegate.webView(web, decidePolicyFor: navigation)
            #expect(decision == .allow)
            let form = WKFormInfo(targetFrame: frame, sourceFrame: frame, submissionURL: url,
                                  httpMethod: "POST", formValues: ["title": "Field"])
            await delegate.webView(web, willSubmitForm: form)
            let space = URLProtectionSpace(host: "example.org", port: 443, protocol: "https", realm: "Forms",
                                           authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
            let challenge = URLAuthenticationChallenge(protectionSpace: space, proposedCredential: nil, previousFailureCount: 0,
                                                       failureResponse: nil, error: nil, sender: ChallengeSender())
            let answer = await delegate.webView(web, respondTo: challenge)
            #expect(answer.0 == .performDefaultHandling && answer.1 == nil)
            await delegate.webView(web, runJavaScriptAlertPanelWithMessage: "Done", initiatedByFrame: frame)
            let panel = WKOpenPanelParameters(allowsMultipleSelection: false, allowsDirectories: false)
            let files = await delegate.webView(web, runOpenPanelWith: panel, initiatedByFrame: frame)
            #expect(files == nil)

            let events = page.navigations
            delegate.webView(web, didReceiveServerRedirectForProvisionalNavigation: nil)
            delegate.webView(web, didFail: nil, withError: URLError(.badServerResponse))
            var seen: [WebPage.NavigationEvent] = []
            do {
                for try await event in events { seen.append(event) }
                Issue.record("Expected the navigation error")
            } catch let error as URLError {
                #expect(error.code == .badServerResponse)
            }
            #expect(seen == [.receivedServerRedirect])

            let next = page.navigations
            delegate.webViewWebContentProcessDidTerminate(web)
            do {
                for try await _ in next { Issue.record("Unexpected navigation") }
                Issue.record("Expected process termination")
            } catch WebPage.NavigationError.webContentProcessTerminated {}
        }
    }
}
