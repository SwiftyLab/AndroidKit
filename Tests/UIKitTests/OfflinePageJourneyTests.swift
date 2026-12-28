import Foundation
import FoundationNetworking
import SwiftUI
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

private struct DefaultBrowserPolicy: WebPage.DialogPresenting, WebPage.NavigationDeciding {}

extension SharedStateTests {
@MainActor @Suite struct OfflinePageJourneyTests {
    private let base = URL(string: "https://example.org/orders")!

    private func withPage(_ operation: (WebPage, FakeExtendedWebView) async throws -> Void) async throws {
        let saved = DocumentServicesOverride.webViews
        let service = FakeExtendedWebViews()
        DocumentServicesOverride.webViews = service
        defer { DocumentServicesOverride.webViews = saved }
        let page = WebPage()
        page.load(base)
        let engine = try #require(service.made.first)
        finish(engine)
        try await operation(page, engine)
    }

    private func finish(_ engine: FakeExtendedWebView) {
        engine.didStartLoad?(base.absoluteString)
        engine.didCommitLoad?(base.absoluteString)
        engine.didFinishLoad?(base.absoluteString)
    }

    @Test func offlineResponsesAndHistoryKeepThePageOrigin() async throws {
        try await withPage { page, engine in
            let web = page._webView
            let request = URLRequest(url: base)
            let data = Data("<p>Receipt</p>".utf8)
            let response = URLResponse(url: base, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8")
            page.customUserAgent = "Catalog/1.0"
            page.isInspectable = true
            #expect(page.customUserAgent == "Catalog/1.0" && page.isInspectable)
            page.load(data, mimeType: "text/html", characterEncoding: .utf8, baseURL: base)
            finish(engine)
            page.load(simulatedRequest: request, response: response, responseData: data)
            finish(engine)
            page.load(simulatedRequest: request, responseHTML: "Ready")
            finish(engine)
            web.loadSimulatedRequest(request, with: response, responseData: data)
            finish(engine)
            web.loadSimulatedRequest(request, withResponseHTML: "Paid")
            finish(engine)
            #expect(engine.html.map(\.0) == ["<p>Receipt</p>", "<p>Receipt</p>", "Ready", "<p>Receipt</p>", "Paid"])
            #expect(engine.html.allSatisfy { $0.1 == base.absoluteString })
            #expect(web.goForward() == nil && !web.canGoBack && !web.canGoForward)
            let entries = ["First", "Middle", "Last"].map {
                WebHistoryEntry(url: base.appendingPathComponent($0).absoluteString, originalURL: base.absoluteString, title: $0)
            }
            engine.history = WebHistory(entries: entries, currentIndex: 1)
            #expect(web.canGoBack && web.canGoForward)
            #expect(web.goForward() != nil)
            finish(engine)
            page.reload(fromOrigin: true)
            finish(engine)
            page.stopLoading()
            #expect(!page.isLoading)
            #expect(web.load(base) != nil)
            finish(engine)
            #expect(web.url == base && engine.loaded.last == base.absoluteString)
        }
    }

    @Test func hostingForwardsDisplaySettingsAndViewportInsets() async throws {
        try await withPage { page, _ in
            let web = page._webView
            let content = WebView(page).webViewBackForwardNavigationGestures(.disabled)
                .webViewMagnificationGestures(.disabled).webViewElementFullscreenBehavior(.enabled)
                .webViewContentBackground(.hidden)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let host = UIHostingController(rootView: content)
            window.rootViewController = host
            window.isHidden = false
            defer { window.isHidden = true }
            host.view.layoutIfNeeded()
            #expect(web.window === window && !web.isOpaque)
            #expect(web.configuration.preferences.isElementFullscreenEnabled && !web.allowsBackForwardNavigationGestures)
            let min = UIEdgeInsets(top: 10, left: 0, bottom: 4, right: 0)
            let max = UIEdgeInsets(top: 48, left: 12, bottom: 36, right: 12)
            web.setMinimumViewportInset(min, maximumViewportInset: max)
            #expect(web.minimumViewportInset == min && web.maximumViewportInset == max)
            #expect(web.scrollView === web.scrollView)
            let decoded = try #require(WKWebView(coder: NSCoder()))
            #expect(!decoded.canGoForward && decoded.minimumViewportInset == .zero)
        }
    }

    @Test func mediaCommandsAndFrameScriptsReachTheBrowserEngine() async throws {
        try await withPage { page, engine in
            let web = page._webView
            engine.scriptResults = ["42", "true"]
            let answer = try await web.evaluateJavaScript("6 * 7", in: nil, contentWorld: .page)
            #expect(answer as? Int == 42)
            let success: Bool = await withCheckedContinuation { done in
                web.evaluateJavaScript("true", in: nil, in: .defaultClient) { result in
                    done.resume(returning: (try? result.get() as? Bool) == true)
                }
            }
            #expect(success)
            await page.pauseAllMediaPlayback()
            await page.setAllMediaPlaybackSuspended(true)
            engine.scriptResults = ["3"]
            let state = await page.mediaPlaybackState()
            #expect(state == .suspended)
            await page.setAllMediaPlaybackSuspended(false)
            await page.closeAllMediaPresentations()
            #expect(engine.scripts.contains { $0.contains("addEventListener('play'") })
            #expect(engine.scripts.contains { $0.contains("removeEventListener('play'") })
            #expect(engine.scripts.contains { $0.contains("exitPictureInPicture") })
            await page.setCameraCaptureState(.muted)
            await page.setMicrophoneCaptureState(.active)
            #expect(page.cameraCaptureState == .none && page.microphoneCaptureState == .none)
        }
    }

    @Test func snapshotsReportMissingImagesAndCropDecodedPictures() async throws {
        try await withPage { page, engine in
            let failed: Bool = await withCheckedContinuation { done in
                page._webView.takeSnapshot(with: nil) { image, error in
                    done.resume(returning: image == nil && error != nil)
                }
            }
            #expect(failed)
            let rect = CGRect(x: 1, y: 1, width: 4, height: 2)
            let configuration = WebPage.ExportedContentConfiguration.image(
                region: .rect(rect), allowTransparentBackground: true, snapshotWidth: 12, afterScreenUpdates: false)
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 6)).pngData { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 10, height: 6))
            }
            engine.picture = picture
            if UIImage(data: picture) != nil {
                let encoded = try await page.exported(as: configuration)
                let image = try #require(UIImage(data: encoded))
                #expect(image.size.width > 0 && image.size.width == 2 * image.size.height)
            } else {
                await #expect(throws: WKError.self) { try await page.exported(as: configuration) }
            }
        }
    }

    @Test func formSubmissionPassesFrameMetadataToDefaultPolicies() async throws {
        let web = WKWebView(frame: .zero)
        let request = URLRequest(url: base)
        let action = WebPage.NavigationAction(WKNavigationAction(request: request, navigationType: .formSubmitted,
                                                                webView: web, source: request, navigation: nil))
        let target = try #require(action.target)
        #expect(action.navigationType == .formSubmitted && action.source.isMainFrame)
        #expect(action.modifierFlags.isEmpty && action.buttonNumber.isEmpty)
        #expect(!action.shouldPerformDownload && !action.isContentRuleListRedirect)
        let form = WebPage.FormInfo(_info: WKFormInfo(targetFrame: target._info, sourceFrame: action.source._info,
                                                      submissionURL: base, httpMethod: "POST", formValues: ["count": "2"]))
        #expect(form.submissionURL == base && form.httpMethod == "POST" && form.formValues["count"] == "2")
        #expect(form.sourceFrame.request.url == base && form.targetFrame.securityOrigin.host == "example.org")
        let raw = URLResponse(url: base, mimeType: "text/html", expectedContentLength: 0, textEncodingName: "utf-8")
        let response = WebPage.NavigationResponse(_response: WKNavigationResponse(response: raw, isForMainFrame: true,
                                                                                 canShowMIMEType: true))
        #expect(response.canShowMimeType && response.response.url == base)
        let defaults = DefaultBrowserPolicy()
        var preferences = WebPage.NavigationPreferences()
        let begin = await defaults.decidePolicy(for: action, preferences: &preferences)
        await defaults.willSubmit(formInfo: form)
        let complete = await defaults.decidePolicy(for: response)
        #expect(begin == .allow && complete == .allow)
        await defaults.handleJavaScriptAlert(message: "Finish", initiatedBy: target)
        let confirm = await defaults.handleJavaScriptConfirm(message: "Finish", initiatedBy: target)
        let prompt = await defaults.handleJavaScriptPrompt(message: "Finish", defaultText: "No", initiatedBy: target)
        let panel = WKOpenPanelParameters(allowsMultipleSelection: true, allowsDirectories: false)
        let files = await defaults.handleFileInputPrompt(parameters: panel, initiatedBy: target)
        #expect(confirm == .cancel && prompt == .cancel && files == .cancel)
        let policy = WebPage.DeviceSensorAuthorization { _, _, _ in .deny }
        let sensor = try #require(policy.decisionHandler)
        let decision = await sensor(.deviceOrientationAndMotion, target, target.securityOrigin)
        #expect(decision == .deny)
        #expect(URLScheme("Stock+Data") == URLScheme("stock+data"))
    }
}
}
