import Foundation
import FoundationNetworking
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

extension SharedStateTests {
    @MainActor @Suite struct BrowserWireEdgeTests {
        private final class RefusingBrowser: WKWebView {
            var attempted: [String] = []
            override func load(_ request: URLRequest) -> WKNavigation? {
                attempted.append("file")
                return nil
            }

            override func load(_ data: Data, mimeType: String, characterEncodingName: String, baseURL: URL) -> WKNavigation? {
                attempted.append([mimeType, characterEncodingName, baseURL.absoluteString].joined(separator: "|"))
                return nil
            }

            override func loadHTMLString(_ string: String, baseURL: URL?) -> WKNavigation? {
                attempted.append(string)
                return nil
            }
        }

        private final class CookieObserver: NSObject, WKHTTPCookieStoreObserver {
            var changes = 0
            func cookiesDidChange(in cookieStore: WKHTTPCookieStore) { changes += 1 }
        }

        @Test func simulatedResponsesHaveIndependentNavigationEvenWhenRendererRejectsInput() throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeScriptingWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            let browser = RefusingBrowser(frame: .zero, configuration: WKWebViewConfiguration())
            let url = URL(fileURLWithPath: "/offline.html")
            var request = URLRequest(url: url)
            let file = browser.loadFileRequest(request, allowingReadAccessTo: url)
            #expect(service.made.first?.fileAccess == true)
            request.url = nil
            let response = URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
            let bytes = browser.loadSimulatedRequest(request, response: response, responseData: Data())
            let html = browser.loadSimulatedRequest(request, responseHTML: "<p>Fallback</p>")
            #expect(file !== bytes && bytes !== html && file !== html)
            #expect(browser.attempted == ["file", "text/html|utf-8|about:blank", "<p>Fallback</p>"])
            #expect(service.made.first?.loaded.isEmpty == true)
        }

        @Test func detachedRendererCannotDispatchDialogsBackToReleasedPage() throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeScriptingWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            var browser: WKWebView? = WKWebView(frame: .zero)
            #expect(browser?.reload() == nil)
            let base = try #require(URL(string: "about:blank"))
            let html = "<p>Café</p>"
            browser?.load(Data(html.utf8), mimeType: "text/html", characterEncodingName: "invalid-charset", baseURL: base)
            let renderer = try #require(service.made.first)
            #expect(renderer.html.first?.0 == html)
            let decide = try #require(renderer.shouldStartLoad)
            let dialog = try #require(renderer.runDialog)
            weak var weakPage = browser
            browser = nil
            #expect(weakPage == nil)
            #expect(decide("about:blank", .linkClicked))
            let handled = dialog(.confirm, "Leave?", nil) { _, _ in Issue.record("Orphan dialog received a reply") }
            #expect(!handled)
        }

        @Test func malformedHistoryOriginFallsBackToCurrentURLAndListClearsOnClose() throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            var browser: WKWebView? = WKWebView(frame: .zero)
            browser?.loadHTMLString("Page", baseURL: nil)
            let renderer = try #require(service.made.first)
            renderer.history = WebHistory(entries: [
                WebHistoryEntry(url: "about:blank", originalURL: "https://[", title: "Page")
            ], currentIndex: 0)
            let list = try #require(browser?.backForwardList)
            let item = try #require(list.currentItem)
            #expect(item.initialURL == item.url)
            #expect(item.title == "Page")
            browser = nil
            #expect(list.currentItem == nil)
            #expect(list.backList.isEmpty && list.forwardList.isEmpty)
            let origin = WKSecurityOrigin(url: nil)
            #expect(origin.protocol.isEmpty && origin.host.isEmpty && origin.port == 0)
        }

        @Test func domainCookiesOutliveCacheClearsAndNotifyEachLiveObserverOnce() async throws {
            let previous = WebSiteDataServiceOverride.service
            let memory = _MemoryCookies()
            WebSiteDataServiceOverride.service = memory
            defer { WebSiteDataServiceOverride.service = previous }
            let store = WKHTTPCookieStore()
            let listener = CookieObserver()
            store.add(listener)
            store.add(listener)
            var temporary: CookieObserver? = CookieObserver()
            store.add(try #require(temporary))
            temporary = nil
            let second = CookieObserver()
            store.add(second)
            let cookie = try #require(HTTPCookie(properties: [
                .domain: ".example.org", .path: "/news", .name: "locale", .value: "en"
            ]))
            let page = try #require(URL(string: "https://m.example.org/news/latest"))
            await store.setCookie(cookie)
            #expect(listener.changes == 1 && second.changes == 1)
            store.remove(second)
            #expect(store._cookies(for: page).first?.domain == cookie.domain)
            memory.setCookie("edition=1; Max-Age=3600; Path=/news", for: page.absoluteString)
            memory.clearCache()
            memory.removeWebStorage(origin: page.absoluteString)
            #expect(Set(store._cookies(for: page).map { $0.name }) == ["locale", "edition"])
            #expect(memory.cookies(for: "https://notexample.org/news") == nil)
            #expect(memory.cookies(for: "https://m.example.org/blog") == nil)
            await store.deleteCookie(cookie)
            #expect(listener.changes == 2 && second.changes == 1)
            #expect(memory.cookies(for: page.absoluteString) == "edition=1")
        }
    }
}
