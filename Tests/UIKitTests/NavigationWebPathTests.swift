import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

extension SharedStateTests {
    @MainActor @Suite struct NavigationWebPathTests {
        private final class ExportDelegate: NSObject, WKNavigationDelegate {
            let sink: SaveTo
            var downloads: [WKDownload] = []
            init(folder: URL) { sink = SaveTo(folder: folder) }

            func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
                .download
            }
            func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
                download.delegate = sink
                downloads.append(download)
            }
        }

        private final class NoRenderer: WebViewService {
            func makeWebView() -> (any WebViewHandle)? { nil }
        }

        @Test func sharedScriptControllerUpdatesBothViewsUntilTheyDetach() throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeScriptingWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            let scripts = WKUserContentController()
            let extensions = WKWebExtensionController(configuration: .nonPersistent())
            let first = WKWebViewConfiguration()
            first.userContentController = scripts
            first.webExtensionController = extensions
            let second = WKWebViewConfiguration()
            second.userContentController = scripts
            second.webExtensionController = extensions
            var old: WKWebView? = WKWebView(frame: .zero, configuration: first)
            old?.loadHTMLString("<p>First</p>", baseURL: nil)
            let current = WKWebView(frame: .zero, configuration: second)
            current.loadHTMLString("<p>Second</p>", baseURL: nil)
            try #require(service.made.count == 2)
            scripts.addUserScript(WKUserScript(source: "window.day = 1", injectionTime: .atDocumentStart,
                                               forMainFrameOnly: true))
            #expect(service.made.allSatisfy { $0.userScripts.last?.start == ["window.day = 1"] })
            old = nil
            let count = service.made[0].userScripts.count
            first.webExtensionController = nil
            scripts.removeAllUserScripts()
            #expect(service.made[0].userScripts.count == count)
            #expect(service.made[1].userScripts.last?.start == [])
            #expect(current.configuration.webExtensionController === extensions)
        }

        @Test func aLinkConvertedIntoADownloadNeverNavigatesOrOverwritesAnExistingExport() async throws {
            let saved = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = saved }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let source = folder.appendingPathComponent("agenda.txt")
            let target = folder.appendingPathComponent("saved.txt")
            let original = Data("Monday".utf8)
            try original.write(to: source)
            let browser = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
            browser.loadHTMLString("<p>Schedule</p>", baseURL: nil)
            let handle = try #require(service.made.first)
            for attempt in 0..<2 {
                let observer = ExportDelegate(folder: folder)
                browser.navigationDelegate = observer
                let allowed = handle.shouldStartLoad?(source.absoluteString, .linkClicked)
                #expect(allowed == false)
                for _ in 0..<100 where !observer.sink.finished && observer.sink.failed == nil {
                    try await Task.sleep(for: .milliseconds(5))
                }
                let download = try #require(observer.downloads.first)
                #expect(download.isUserInitiated && download.webView === browser)
                #expect(download.originalRequest?.url == source && observer.sink.suggested == "agenda.txt")
                if attempt == 0 {
                    #expect(observer.sink.finished && observer.sink.failed == nil)
                    try Data("Tuesday".utf8).write(to: source)
                } else {
                    #expect(!observer.sink.finished && observer.sink.failed != nil)
                }
                #expect(try Data(contentsOf: target) == original)
                #expect(handle.loaded.isEmpty)
            }
        }

        @Test func locallyUnsupportedDownloadReportsFailureAndCancellationReturnsWithoutResumeData() async throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let delegate = SaveTo(folder: folder)
            let browser = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
            // A private application scheme cannot start an external connection.
            let url = try #require(URL(string: "example-export://archive/notes"))
            let request = URLRequest(url: url)
            let download = await browser.startDownload(using: request)
            download.delegate = delegate
            for _ in 0..<100 where delegate.failed == nil { try await Task.sleep(for: .milliseconds(5)) }
            #expect(delegate.failed != nil && !delegate.finished)
            #expect(!FileManager.default.fileExists(atPath: folder.path))
            let cancelled = SaveTo(folder: folder)
            var second: WKDownload?
            var cancellationCompleted = false
            browser.startDownload(using: request) { active in
                second = active
                active.delegate = cancelled
                // Start and cancellation both run on the main queue, in submission order.
                DispatchQueue.main.async {
                    active.cancel { data in
                        #expect(data == nil)
                        cancellationCompleted = true
                    }
                }
            }
            for _ in 0..<100 where !cancellationCompleted { try await Task.sleep(for: .milliseconds(5)) }
            #expect(second?.originalRequest?.url == url && cancellationCompleted)
            #expect(cancelled.failed == nil && !cancelled.finished)
        }

        @Test func rendererLossStopsPendingSchemeTasksAndIgnoresTheirLateResponses() async throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            var configuration = WebPage.Configuration()
            configuration.urlSchemeHandlers[try #require(URLScheme("greet"))] = Greeter()
            let page = WebPage(configuration: configuration)
            page.load(html: "<p>Local</p>")
            let handle = try #require(service.made.first)
            let resource = WebSchemeRequest(url: "greet://example/message", method: "GET", headers: [:])
            handle.startSchemeTask?(11, resource)
            handle.renderProcessGone?()
            page.load(html: "<p>Restored</p>")
            let replacement = try #require(service.made.last)
            #expect(replacement !== handle)
            replacement.startSchemeTask?(12, resource)
            for _ in 0..<100 where replacement.responses.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
            #expect(handle.responses.isEmpty)
            #expect(replacement.responses.first?.0 == 12 && replacement.responses.first?.3 == Data("hi".utf8))
        }

        @Test func staleForwardHistoryCannotNavigateAndClosingThePageEndsPendingEventStreams() async throws {
            let previous = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = previous }
            var page: WebPage? = WebPage()
            weak var observed = page
            let url = "https://example.org/"
            page?.load(URL(string: url))
            let handle = try #require(service.made.first)
            handle.history = WebHistory(entries: [
                WebHistoryEntry(url: url, originalURL: url, title: "Home"),
                WebHistoryEntry(url: url + "week", originalURL: url + "week", title: "Week")
            ], currentIndex: 0)
            let next = try #require(page?.backForwardList.forwardList.first)
            #expect(next.title == "Week")
            page?.load(next)
            #expect(handle.steps == [1])
            handle.history = WebHistory()
            let stale = try #require(page?.load(next))
            do {
                for try await _ in stale {}
                Issue.record("Expected the removed item to be rejected")
            } catch WebPage.NavigationError.invalidURL {}
            #expect(handle.steps == [1])
            let pending = try #require(page?.load(html: "<p>Waiting</p>"))
            let watcher = try #require(page?.navigations)
            page = nil
            try #require(observed == nil)
            do {
                for try await _ in pending {}
                Issue.record("The pending load should report that the page closed")
            } catch WebPage.NavigationError.pageClosed {}
            for try await _ in watcher { Issue.record("No new navigation should have started") }
        }

        @Test func scriptsFailAsynchronouslyWhenNoRendererIsAvailable() async {
            let previous = DocumentServicesOverride.webViews
            let unavailable = NoRenderer()
            DocumentServicesOverride.webViews = unavailable
            defer { DocumentServicesOverride.webViews = previous }
            let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
            #expect(!web.canGoBack)
            do {
                _ = try await web.callAsyncJavaScript("return 3", contentWorld: .page)
                Issue.record("A renderer is required for JavaScript")
            } catch {
                #expect((error as? WKError)?.code == .webViewInvalidated)
            }
        }
    }
}
