import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

extension SharedStateTests {
    @MainActor @Suite struct WebNavigationControllerPathTests {
        private final class Stream: NSObject, WKURLSchemeHandler {
            func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
                urlSchemeTask.didReceive(Data([0, 127]))
                urlSchemeTask.didReceive(Data([128, 255]))
                urlSchemeTask.didFinish()
                urlSchemeTask.didReceive(Data([1]))
                urlSchemeTask.didFinish()
            }
            func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
        }

        private final class Failures: NSObject, WKNavigationDelegate {
            var received: [WKNavigation] = []
            var errors: [NSError] = []
            func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
                if let navigation { received.append(navigation) }
                errors.append(error as NSError)
            }
        }

        @Test func headerlessStreamCompletesOnceAndSubsequentFailuresGetIndependentNavigationTokens() throws {
            useTestFonts()
            let fake = FakeExtendedWebViews()
            let original = DocumentServicesOverride.webViews
            DocumentServicesOverride.webViews = fake
            defer { DocumentServicesOverride.webViews = original }
            let config = WKWebViewConfiguration()
            config.setURLSchemeHandler(Stream(), forURLScheme: "asset")
            let web = WKWebView(frame: .zero, configuration: config)
            let page = "https://example.org/"
            let first = web.loadHTMLString("<p>Index</p>", baseURL: URL(string: page))
            let handle = try #require(fake.made.first)
            handle.didStartLoad?(page)
            handle.didFinishLoad?(page)
            handle.startSchemeTask?(83, WebSchemeRequest(url: "asset://local/file", method: "GET", headers: [:]))
            let reply = try #require(handle.responses.first)
            #expect(handle.responses.count == 1 && handle.failedTasks.isEmpty)
            #expect(reply.0 == 83 && reply.1 == 200)
            #expect(reply.2 == "application/octet-stream")
            #expect(reply.3 == Data([0, 127, 128, 255]))

            let delegate = Failures()
            web.navigationDelegate = delegate
            handle.didFailLoad?("https://missing.example.org/", -2, "unknown host")
            handle.didFailLoad?("https://slow.example.org/", -8, "timed out")
            try #require(delegate.received.count == 2)
            #expect(delegate.received[0] !== first)
            #expect(delegate.received[0] !== delegate.received[1])
            #expect(delegate.errors.map(\.code) == [NSURLErrorCannotFindHost, NSURLErrorTimedOut])
            #expect(!web.isLoading && web.estimatedProgress == 1)
        }
    }
}
