import Testing
import Foundation
import Observation
import UIKitPlatform
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@_spi(AndroidKit) @testable import UIKit
import SwiftUI
@_spi(AndroidKit) @testable import WebKit

// WebKit's Swift page API over the fake Android web view: navigation event sequences, deciders, dialog
// presenters, history, scripts, observation, exports, scheme handlers and SwiftUI's WebView.

struct Decider: WebPage.NavigationDeciding {
    var blockedHost: String?
    var asked: [URL] = []

    mutating func decidePolicy(for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences) async
        -> WKNavigationActionPolicy {
        if let url = action.request.url { asked.append(url) }
        preferences.overrideReferrer = "https://referrer.example/"
        return action.request.url?.host == blockedHost ? .cancel : .allow
    }
}

struct Presenter: WebPage.DialogPresenting {
    func handleJavaScriptConfirm(message: String, initiatedBy frame: WebPage.FrameInfo) async -> WebPage.JavaScriptConfirmResult {
        message == "Yes?" ? .ok : .cancel
    }

    func handleJavaScriptPrompt(message: String, defaultText: String?, initiatedBy frame: WebPage.FrameInfo) async -> WebPage.JavaScriptPromptResult {
        .ok((defaultText ?? "") + "!")
    }
}

struct Greeter: URLSchemeHandler {
    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, any Error> {
        AsyncThrowingStream { continuation in
            let url = request.url!
            continuation.yield(.response(URLResponse(url: url, mimeType: "text/plain", expectedContentLength: 2, textEncodingName: "utf-8")))
            continuation.yield(.data(Data("hi".utf8)))
            continuation.finish()
        }
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct WebPageTests {
    init() { useTestFonts() }

    private func withFakes<T>(_ body: (FakeExtendedWebViews) async throws -> T) async rethrows -> T {
        let fake = FakeExtendedWebViews()
        DocumentServicesOverride.webViews = fake
        defer { DocumentServicesOverride.webViews = nil }
        return try await body(fake)
    }

    /// Drives the fake web view through a whole load of `url`.
    private func finishLoad(_ handle: FakeExtendedWebView, _ url: String) {
        handle.didStartLoad?(url)
        handle.didCommitLoad?(url)
        handle.didFinishLoad?(url)
    }

    @Test func loadYieldsItsNavigationEvents() async throws {
        try await withFakes { fake in
            let page = WebPage()
            let events = page.load(URLRequest(url: URL(string: "https://example.com/")!))
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/"])
            finishLoad(handle, "https://example.com/")
            var seen: [WebPage.NavigationEvent] = []
            for try await event in events { seen.append(event) }
            #expect(seen == [.startedProvisionalNavigation, .committed, .finished])
            #expect(page.url == URL(string: "https://example.com/"))
            #expect(!page.isLoading)
            #expect(page.estimatedProgress == 1)
            #expect(page.hasOnlySecureContent)
        }
    }

    @Test func navigationsSeeEveryLoadAndFailuresThrow() async throws {
        try await withFakes { fake in
            let page = WebPage()
            let all = page.navigations
            page.load(html: "<p>hi</p>", baseURL: URL(string: "https://example.com/")!)
            let handle = try #require(fake.made.first)
            #expect(handle.html.first?.1 == "https://example.com/")
            finishLoad(handle, "https://example.com/")
            let failing = page.load(URL(string: "https://example.com/missing"))
            handle.didStartLoad?("https://example.com/missing")
            handle.didFailLoad?("https://example.com/missing", -2, "host lookup")
            var seen: [WebPage.NavigationEvent] = []
            await #expect(throws: (any Error).self) {
                for try await event in all { seen.append(event) }
            }
            #expect(seen == [.startedProvisionalNavigation, .committed, .finished, .startedProvisionalNavigation])
            do {
                for try await _ in failing {}
                Issue.record("the failed load's sequence should throw")
            } catch WebPage.NavigationError.failedProvisionalNavigation(let error) {
                #expect((error as NSError).domain == NSURLErrorDomain)
            }
        }
    }

    @Test func aNilURLThrowsInvalidURL() async throws {
        let page = WebPage()
        do {
            for try await _ in page.load(nil as URL?) {}
            Issue.record("should throw")
        } catch WebPage.NavigationError.invalidURL {
        }
    }

    @Test func theDeciderDecidesAndSetsPreferences() async throws {
        try await withFakes { fake in
            let page = WebPage(navigationDecider: Decider(blockedHost: "blocked.example"))
            page.load(URL(string: "https://blocked.example/"))
            page.load(URL(string: "https://example.com/a"))
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/a"])
            let decider = try #require(page._navigationDecider as? Decider)
            #expect(decider.asked.map(\.absoluteString) == ["https://blocked.example/", "https://example.com/a"])
        }
    }

    @Test func thePresenterAnswersDialogs() async throws {
        try await withFakes { fake in
            let page = WebPage(dialogPresenter: Presenter())
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            var confirmed: Bool?
            _ = handle.runDialog?(.confirm, "Yes?", nil) { accepted, _ in confirmed = accepted }
            var prompted: String?
            _ = handle.runDialog?(.prompt, "Name?", "Ann") { _, text in prompted = text }
            for _ in 0..<5 { await Task.yield() }
            #expect(confirmed == true)
            #expect(prompted == "Ann!")
        }
    }

    @Test func withoutAPresenterConfirmsCancel() async throws {
        try await withFakes { fake in
            let page = WebPage()
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            var confirmed: Bool?
            _ = handle.runDialog?(.confirm, "Yes?", nil) { accepted, _ in confirmed = accepted }
            for _ in 0..<5 { await Task.yield() }
            #expect(confirmed == false)
        }
    }

    @Test func historyAndLoadingAnItem() async throws {
        try await withFakes { fake in
            let page = WebPage()
            page.load(URL(string: "https://example.com/c"))
            let handle = try #require(fake.made.first)
            handle.history = WebHistory(entries: [
                WebHistoryEntry(url: "https://example.com/a", originalURL: "https://example.com/a", title: "A"),
                WebHistoryEntry(url: "https://example.com/b", originalURL: "https://example.com/b", title: "B"),
                WebHistoryEntry(url: "https://example.com/c", originalURL: "https://example.com/c", title: "C"),
            ], currentIndex: 2)
            let list = page.backForwardList
            #expect(list.backList.map(\.title) == ["A", "B"])
            #expect(list.currentItem?.url.absoluteString == "https://example.com/c")
            #expect(list.forwardList.isEmpty)
            #expect(list[-2]?.title == "A")
            #expect(list[1] == nil)
            #expect(page.backForwardList == list, "the same history compares equal")
            page.load(try #require(list[-2]))
            #expect(handle.steps == [-2])
        }
    }

    @Test func callJavaScriptPassesItsArguments() async throws {
        try await withFakes { fake in
            let page = WebPage()
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            let call = Task { try await page.callJavaScript("return a + b;", arguments: ["a": 1, "b": 2]) }
            for _ in 0..<5 { await Task.yield() }
            let script = try #require(handle.scripts.last)
            #expect(script.contains("return a + b;"))
            #expect(script.contains(",1,2)"))
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":1,"ok":true,"value":3}"#)
            #expect(try await call.value as? Int == 3)
        }
    }

    @Test func observersHearNavigation() async throws {
        try await withFakes { fake in
            let page = WebPage()
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            final class Flag: @unchecked Sendable { var changed = false }
            let flag = Flag()
            withObservationTracking { _ = page.isLoading } onChange: { flag.changed = true }
            handle.didStartLoad?("https://example.com/")
            #expect(flag.changed)
            #expect(page.isLoading)
        }
    }

    @Test func settersReachTheWebView() async throws {
        let page = WebPage()
        page.customUserAgent = "Agent/1"
        page.isInspectable = true
        page.mediaType = .print
        #expect(page._webView.customUserAgent == "Agent/1")
        #expect(page._webView.isInspectable)
        #expect(page.mediaType == .print)
        #expect(page.title == "")
        #expect(page.themeColor == nil)
        #expect(page.fullscreenState == .notInFullscreen)
    }

    @Test func configurationMakesTheWebViewConfiguration() throws {
        var configuration = WebPage.Configuration()
        configuration.applicationNameForUserAgent = "App/2"
        configuration.mediaPlaybackBehavior = .alwaysFullscreen
        configuration.defaultNavigationPreferences.overrideReferrer = "https://ref.example/"
        configuration.urlSchemeHandlers[try #require(URLScheme("greet"))] = Greeter()
        let page = WebPage(configuration: configuration)
        let made = page._webView.configuration
        #expect(made.applicationNameForUserAgent == "App/2")
        #expect(!made.allowsInlineMediaPlayback)
        #expect(made.defaultWebpagePreferences.overrideReferrer == "https://ref.example/")
        #expect(made.urlSchemeHandler(forURLScheme: "greet") != nil)
    }

    @Test func schemeHandlersAnswerFromTheirSequence() async throws {
        try await withFakes { fake in
            var configuration = WebPage.Configuration()
            configuration.urlSchemeHandlers[try #require(URLScheme("greet"))] = Greeter()
            let page = WebPage(configuration: configuration)
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            #expect(handle.schemes.last == ["greet"])
            handle.startSchemeTask?(7, WebSchemeRequest(url: "greet://x/y", method: "GET", headers: [:]))
            for _ in 0..<20 where handle.responses.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            let response = try #require(handle.responses.first)
            #expect(response.0 == 7)
            #expect(response.2 == "text/plain")
            #expect(response.3 == Data("hi".utf8))
        }
    }

    @Test func exportsAPDFAndAPicture() async throws {
        try await withFakes { fake in
            let page = WebPage()
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            let pdf = try await page.exported(as: .pdf())
            #expect(String(decoding: pdf.prefix(5), as: UTF8.self) == "%PDF-")
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
            }
            // Pictures need an image decoder, which only Android has.
            guard UIImage(data: picture) != nil else { return }
            handle.picture = picture
            let png = try await page.exported(as: .image(region: .rect(CGRect(x: 0, y: 0, width: 2, height: 2))))
            #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        }
    }

    @Test func aWebViewShowsItsPage() async throws {
        try await withFakes { fake in
            let page = WebPage()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 500))
            let controller = UIHostingController(rootView: WebView(page).webViewTextSelection(.disabled).webViewLinkPreviews(.disabled))
            window.rootViewController = controller
            window.isHidden = false
            controller.view.layoutIfNeeded()
            #expect(page._webView.window === window)
            #expect(page._webView.bounds.size == CGSize(width: 300, height: 500), "it takes the space it's offered")
            #expect(!page._webView.allowsLinkPreview)
            page.load(URL(string: "https://example.com/"))
            let handle = try #require(fake.made.first)
            handle.didStartLoad?("https://example.com/")
            handle.didCommitLoad?("https://example.com/")
            #expect(handle.scripts.contains { $0.contains("__androidKitNoSelect") && $0.contains("if(true)") })
            window.isHidden = true
        }
    }

    @Test func aWebViewForAURLLoadsIt() async throws {
        try await withFakes { fake in
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 500))
            let controller = UIHostingController(rootView: WebView(url: URL(string: "https://example.com/page")))
            window.rootViewController = controller
            window.isHidden = false
            controller.view.layoutIfNeeded()
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/page"])
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            #expect(handle.loaded == ["https://example.com/page"], "not loaded again while the URL stays the same")
            window.isHidden = true
        }
    }
}
}
