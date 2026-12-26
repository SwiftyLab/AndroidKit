import Testing
import Foundation
import UIKitPlatform
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

// WebKit beyond loading, over a fake Android web view with history, pictures and the app's URL schemes: async
// delegates, history, scripts with arguments and replies, search, media, snapshots, scheme handlers, cookies,
// site data and downloads.

/// An Android web view with everything WebKit uses, recording what it's told.
@MainActor final class FakeExtendedWebView: ExtendedWebViewHandle {
    var loaded: [String] = []
    var html: [(String, String?)] = []
    var scripts: [String] = []
    var scriptResults: [String?] = []
    var steps: [Int] = []
    var schemes: [[String]] = []
    var responses: [(Int64, Int, String, Data)] = []
    var failedTasks: [Int64] = []
    var picture: Data?
    var history = WebHistory()
    var fileAccess = false
    var shouldStartLoad: ((String, WebNavigationType) -> Bool)?
    var didStartLoad: ((String) -> Void)?
    var didFinishLoad: ((String) -> Void)?
    var didFailLoad: ((String, Int, String) -> Void)?
    var goBackInApp: (() -> Bool)?
    var didReceiveMessage: ((String, String) -> Void)?
    var runDialog: ((WebDialogKind, String, String?, @escaping (Bool, String?) -> Void) -> Bool)?
    var didClose: (() -> Void)?
    var didCommitLoad: ((String) -> Void)?
    var renderProcessGone: (() -> Void)?
    var startSchemeTask: ((Int64, WebSchemeRequest) -> Void)?

    func setFrame(x: Int, y: Int, width: Int, height: Int) {}
    func setVisible(_ visible: Bool) {}
    func loadURL(_ url: String, headers: [String: String]) { loaded.append(url) }
    func loadHTML(_ html: String, baseURL: String?, mimeType: String, encoding: String) { self.html.append((html, baseURL)) }
    func goBack() {}
    func goForward() {}
    func reload() {}
    func stopLoading() {}
    func evaluateJavaScript(_ script: String, completion: @escaping (String?) -> Void) {
        scripts.append(script)
        let result = scriptResults.isEmpty ? "null" : scriptResults.removeFirst()
        DispatchQueue.main.async { completion(result) }
    }
    func setScalesPageToFit(_ scales: Bool) {}
    func setMediaPlaybackRequiresUserGesture(_ requires: Bool) {}
    var canGoBack: Bool { history.currentIndex > 0 }
    var canGoForward: Bool { history.currentIndex + 1 < history.entries.count }
    var currentURL: String? { loaded.last }
    func destroy() {}
    func enableScripting() {}
    func setUserScripts(atStart: [String], atEnd: [String]) {}
    var title: String? { nil }
    func setUserAgent(_ userAgent: String?) {}
    func setAllowsFileAccess(_ allows: Bool) { fileAccess = allows }
    func setInspectable(_ inspectable: Bool) {}
    func goBackOrForward(_ steps: Int) { self.steps.append(steps) }
    func capture(pdf: Bool) -> Data? { pdf ? Data("%PDF-1.4".utf8) : picture }
    func setInterceptedSchemes(_ schemes: [String]) { self.schemes.append(schemes) }
    func respondToSchemeTask(_ task: Int64, status: Int, mimeType: String, encoding: String?, headers: [String: String], body: Data) {
        responses.append((task, status, mimeType, body))
    }
    func failSchemeTask(_ task: Int64) { failedTasks.append(task) }
}

@MainActor final class FakeExtendedWebViews: WebViewService {
    var made: [FakeExtendedWebView] = []
    func makeWebView() -> (any WebViewHandle)? {
        let v = FakeExtendedWebView()
        made.append(v)
        return v
    }
}

/// A delegate written with the async shapes.
final class AsyncDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    var policy: WKNavigationActionPolicy = .allow
    var waits = false
    var confirmed: [String] = []

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if waits { try? await Task.sleep(for: .milliseconds(20)) }
        return policy
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        confirmed.append(message)
        return true
    }
}

final class Doubler: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let number = message.body as? Int else { return (nil, "not a number") }
        return (number * 2, nil)
    }
}

final class PagesHandler: NSObject, WKURLSchemeHandler {
    var stopped = 0
    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard urlSchemeTask.request.url?.path == "/index.html" else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let url = urlSchemeTask.request.url!
        urlSchemeTask.didReceive(URLResponse(url: url, mimeType: "text/html", expectedContentLength: 5, textEncodingName: "utf-8"))
        urlSchemeTask.didReceive(Data("<p>".utf8))
        urlSchemeTask.didReceive(Data("hi".utf8))
        urlSchemeTask.didFinish()
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) { stopped += 1 }
}

final class CookieWatcher: NSObject, WKHTTPCookieStoreObserver {
    var changes = 0
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) { changes += 1 }
}

final class SaveTo: NSObject, WKDownloadDelegate {
    let folder: URL
    var finished = false
    var failed: (any Error)?
    var suggested: String?
    init(folder: URL) { self.folder = folder }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        suggested = suggestedFilename
        return folder.appendingPathComponent("saved.txt")
    }

    func downloadDidFinish(_ download: WKDownload) { finished = true }
    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) { failed = error }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct WebKitPageTests {
    init() { useTestFonts() }

    private func wait(_ milliseconds: Int = 50) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds))
    }

    private func withFakes<T>(_ body: (FakeExtendedWebViews) async throws -> T) async rethrows -> T {
        let fake = FakeExtendedWebViews()
        DocumentServicesOverride.webViews = fake
        defer { DocumentServicesOverride.webViews = nil }
        return try await body(fake)
    }

    /// A web view that has its Android web view.
    private func made(_ fake: FakeExtendedWebViews, configuration: WKWebViewConfiguration = WKWebViewConfiguration()) throws
        -> (WKWebView, FakeExtendedWebView) {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100), configuration: configuration)
        web.loadHTMLString("<p>", baseURL: URL(string: "https://example.com/"))
        return (web, try #require(fake.made.first))
    }

    @Test func asyncDecisionsAnswerAtOnceOrLater() async throws {
        try await withFakes { fake in
            let delegate = AsyncDelegate()
            let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
            web.navigationDelegate = delegate
            delegate.policy = .cancel
            web.load(URLRequest(url: URL(string: "https://example.com/a")!))
            #expect(fake.made.first?.loaded ?? [] == [], "cancelled by the async method")
            delegate.policy = .allow
            web.load(URLRequest(url: URL(string: "https://example.com/b")!))
            let handle = try #require(fake.made.first)
            #expect(handle.loaded == ["https://example.com/b"], "an async method that doesn't wait answers at once")
            #expect(handle.shouldStartLoad?("https://example.com/c", .linkClicked) == true)
            delegate.waits = true
            #expect(handle.shouldStartLoad?("https://example.com/d", .linkClicked) == false, "held back until it answers")
            try await wait(100)
            #expect(handle.loaded.last == "https://example.com/d")
        }
    }

    @Test func asyncDialogsAnswerThePage() async throws {
        try await withFakes { fake in
            let delegate = AsyncDelegate()
            let (web, handle) = try made(fake)
            web.uiDelegate = delegate
            var answer: Bool?
            #expect(handle.runDialog?(.confirm, "Sure?", nil) { accepted, _ in answer = accepted } == true)
            #expect(answer == true)
            #expect(delegate.confirmed == ["Sure?"])
        }
    }

    @Test func historyItemsAndSteps() async throws {
        try await withFakes { fake in
            let (web, handle) = try made(fake)
            handle.history = WebHistory(entries: [
                WebHistoryEntry(url: "https://example.com/1", originalURL: "https://example.com/one", title: "One"),
                WebHistoryEntry(url: "https://example.com/2", originalURL: "https://example.com/2", title: "Two"),
                WebHistoryEntry(url: "https://example.com/3", originalURL: "https://example.com/3", title: nil),
            ], currentIndex: 1)
            let list = web.backForwardList
            #expect(list.currentItem?.title == "Two")
            #expect(list.backItem?.initialURL.absoluteString == "https://example.com/one")
            #expect(list.backList.map(\.url.absoluteString) == ["https://example.com/1"])
            #expect(list.forwardList.map(\.url.absoluteString) == ["https://example.com/3"])
            #expect(list.item(at: 1) === list.forwardItem, "the same page gives the same item")
            let back = try #require(list.backItem)
            #expect(web.go(to: back) != nil)
            #expect(handle.steps == [-1])
            handle.history.entries[0] = WebHistoryEntry(url: "https://example.com/other", originalURL: "https://example.com/other", title: nil)
            #expect(web.go(to: back) == nil, "an item no longer in the history")
        }
    }

    @Test func asyncScriptsGetTheirArgumentsAndAnswers() async throws {
        try await withFakes { fake in
            let (web, handle) = try made(fake)
            var result: Result<Any, any Error>?
            web.callAsyncJavaScript("return a + b;", arguments: ["a": 40, "b": 2], in: nil, in: .page) { result = $0 }
            let script = try #require(handle.scripts.last)
            #expect(script.contains("async function(a,b)"))
            #expect(script.contains("return a + b;"))
            #expect(script.contains(",40,2)"))
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":1,"ok":true,"value":42}"#)
            #expect((try? result?.get()) as? Int == 42)

            var failure: (any Error)?
            web.callAsyncJavaScript("throw new Error('no')", in: nil, in: .page) { if case .failure(let e) = $0 { failure = e } }
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":2,"ok":false,"message":"no"}"#)
            #expect((failure as? WKError)?.code == .javaScriptExceptionOccurred)
            #expect((failure as NSError?)?.localizedDescription == "no")
        }
    }

    @Test func replyingHandlersSettleThePagesPromise() async throws {
        try await withFakes { fake in
            let configuration = WKWebViewConfiguration()
            configuration.userContentController.addScriptMessageHandler(Doubler(), contentWorld: .page, name: "double")
            let (web, handle) = try made(fake, configuration: configuration)
            defer { withExtendedLifetime(web) {} }
            #expect(configuration.userContentController._handlerScript?.contains("__androidKitReplyRequest") == true)
            handle.didReceiveMessage?(WKUserContentController._replyRequestName, #"{"id":3,"name":"double","body":21}"#)
            #expect(handle.scripts.last?.contains("e.ok(42)") == true)
            handle.didReceiveMessage?(WKUserContentController._replyRequestName, #"{"id":4,"name":"double","body":"x"}"#)
            #expect(handle.scripts.last?.contains(#"e.no(new Error("not a number"))"#) == true)
        }
    }

    @Test func findAndMediaGoThroughPageScripts() async throws {
        try await withFakes { fake in
            let (web, handle) = try made(fake)
            handle.scriptResults = ["true", "1", "0"]
            let found = try await web.find("Hello", configuration: WKFindConfiguration())
            #expect(found.matchFound)
            #expect(handle.scripts.last?.contains("window.find(\"Hello\",false,false,true") == true)
            #expect(await web.requestMediaPlaybackState() == .playing)
            await web.pauseAllMediaPlayback()
            #expect(handle.scripts.last?.contains("m.pause()") == true)
            #expect(web.cameraCaptureState == .none)
            #expect(web.fullscreenState == .notInFullscreen)
        }
    }

    @Test func snapshotsAndPDFs() async throws {
        try await withFakes { fake in
            let (web, handle) = try made(fake)
            await #expect(throws: WKError.self) { try await web.takeSnapshot(configuration: nil) }
            let drawn = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 2)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
            }
            #expect(try await web.pdf() == Data("%PDF-1.4".utf8))
            // Pictures need an image decoder, which only Android has.
            guard let png = drawn.pngData(), UIImage(data: png) != nil else { return }
            handle.picture = png
            let image = try await web.takeSnapshot(configuration: nil)
            #expect(image.size.width * image.scale == 4 * drawn.scale)
            let narrow = WKSnapshotConfiguration()
            narrow.rect = CGRect(x: 0, y: 0, width: 2, height: 2)
            narrow.snapshotWidth = 1
            #expect(try await web.takeSnapshot(configuration: narrow).size == CGSize(width: 1, height: 1))
        }
    }

    @Test func schemeHandlersServeTheAppsPages() async throws {
        try await withFakes { fake in
            let pages = PagesHandler()
            let configuration = WKWebViewConfiguration()
            configuration.setURLSchemeHandler(pages, forURLScheme: "App")
            #expect(configuration.urlSchemeHandler(forURLScheme: "app") === pages)
            let (web, handle) = try made(fake, configuration: configuration)
            defer { withExtendedLifetime(web) {} }
            #expect(handle.schemes == [["app"]])
            handle.startSchemeTask?(7, WebSchemeRequest(url: "app://host/index.html", method: "GET", headers: [:]))
            #expect(handle.responses.count == 1, "answered once")
            #expect(handle.responses.first?.0 == 7)
            #expect(handle.responses.first?.2 == "text/html")
            #expect(handle.responses.first?.3 == Data("<p>hi".utf8))
            handle.startSchemeTask?(8, WebSchemeRequest(url: "app://host/missing", method: "GET", headers: [:]))
            #expect(handle.failedTasks == [8])
            #expect(URLScheme("app") != nil)
            #expect(URLScheme("https") == nil)
            #expect(URLScheme("1bad") == nil)
        }
    }

    @Test func simulatedAndFileLoads() async throws {
        try await withFakes { fake in
            let (web, handle) = try made(fake)
            let request = URLRequest(url: URL(string: "https://example.com/fake")!)
            web.loadSimulatedRequest(request, responseHTML: "<b>x</b>")
            #expect(handle.html.last?.1 == "https://example.com/fake")
            let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page.html")
            web.loadFileRequest(URLRequest(url: file), allowingReadAccessTo: file.deletingLastPathComponent())
            #expect(handle.fileAccess)
            #expect(handle.loaded.last == file.absoluteString)
        }
    }

    @Test func cookiesSetReadAndDelete() async throws {
        let store = WKWebsiteDataStore.default().httpCookieStore
        await WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeCookies], modifiedSince: .distantPast)
        let watcher = CookieWatcher()
        store.add(watcher)
        defer { store.remove(watcher) }
        let cookie = try #require(HTTPCookie(properties: [.name: "session", .value: "abc", .domain: "example.com", .path: "/"]))
        await store.setCookie(cookie)
        let read = await store.cookies(for: URL(string: "http://example.com/page")!)
        #expect(read.map(\.name) == ["session"])
        #expect(read.first?.value == "abc")
        #expect(await store.allCookies().contains { $0.name == "session" })
        let records = await WKWebsiteDataStore.default().dataRecords(ofTypes: [WKWebsiteDataTypeCookies])
        #expect(records.map(\.displayName).contains("example.com"))
        await store.deleteCookie(cookie)
        #expect(await store.cookies(for: URL(string: "http://example.com/")!).isEmpty)
        try await wait()
        #expect(watcher.changes >= 2)

        await store.setCookiePolicy(.disallow)
        #expect(await store.cookiePolicy == .disallow)
        await store.setCookie(cookie)
        #expect(await store.cookies(for: URL(string: "http://example.com/")!).isEmpty, "not kept while cookies are refused")
        await store.setCookiePolicy(.allow)
        #expect(WKWebsiteDataStore.allWebsiteDataTypes().contains(WKWebsiteDataTypeLocalStorage))
    }

    @Test func thereAreNoStoresByIdentifier() async throws {
        // android.webkit keeps one store per process: the default one has no identifier, and none other exists.
        #expect(WKWebsiteDataStore.default().identifier == nil)
        #expect(await WKWebsiteDataStore.allDataStoreIdentifiers.isEmpty)
        var listed: [UUID]?
        WKWebsiteDataStore.fetchAllDataStoreIdentifiers { listed = $0 }
        try await wait()
        #expect(listed == [])
        var called = false, failure: (any Error)?
        WKWebsiteDataStore.remove(forIdentifier: UUID()) { called = true; failure = $0 }
        try await wait()
        #expect(called && failure == nil)
        try await WKWebsiteDataStore.remove(forIdentifier: UUID())
    }

    @Test func downloadsSaveWhereTheDelegateSays() async throws {
        try await withFakes { _ in
            let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("wkdownload-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let source = folder.appendingPathComponent("source.txt")
            try Data("downloaded".utf8).write(to: source)
            let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
            let delegate = SaveTo(folder: folder)
            let download = await web.startDownload(using: URLRequest(url: source))
            download.delegate = delegate
            for _ in 0..<40 where !delegate.finished && delegate.failed == nil { try await wait() }
            #expect(delegate.failed == nil)
            #expect(delegate.finished)
            #expect(delegate.suggested == "source.txt")
            #expect(try Data(contentsOf: folder.appendingPathComponent("saved.txt")) == Data("downloaded".utf8))
        }
    }

    @Test func errorCodesMatchWebKits() {
        #expect(WKError.Code.contentRuleListStoreCompileFailed.rawValue == 6)
        #expect(WKError.Code.attributedStringContentLoadTimedOut.rawValue == 11)
        #expect(WKError.Code.credentialNotFound.rawValue == 17)
        #expect(WKError.navigationAppBoundDomain == .navigationAppBoundDomain)
    }
}
}
