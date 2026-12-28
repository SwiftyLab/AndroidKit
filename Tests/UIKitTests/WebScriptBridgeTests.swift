import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Rasterizer
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

@MainActor private final class BridgeObserver: NSObject, WKUIDelegate, WKScriptMessageHandler {
    var messages: [WKScriptMessage] = []
    var alerts: [String] = []
    var closed = false

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        messages.append(message)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable () -> Void) {
        alerts.append(message)
        completionHandler()
    }

    func webViewDidClose(_ webView: WKWebView) { closed = true }
}

@MainActor private final class EmptyResponse: NSObject, WKScriptMessageHandlerWithReply {
    var received: WKScriptMessage?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        received = message
        return (nil, nil)
    }
}

extension SharedStateTests {
@MainActor @Suite struct WebScriptBridgeTests {
    private func withBrowser(_ body: (WKWebView, FakeExtendedWebView) async throws -> Void) async throws {
        let saved = DocumentServicesOverride.webViews
        let service = FakeExtendedWebViews()
        DocumentServicesOverride.webViews = service
        defer { DocumentServicesOverride.webViews = saved }
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 160, height: 80), configuration: WKWebViewConfiguration())
        #expect(web.backForwardList.currentItem == nil)
        web.loadHTMLString("<p>Garden</p>", baseURL: nil)
        try await body(web, try #require(service.made.first))
    }

    @Test func blankFrameRoutesDialogsAndNullMessagesUntilHandlersAreRemoved() async throws {
        try await withBrowser { web, handle in
            let observer = BridgeObserver()
            let response = EmptyResponse()
            web.uiDelegate = observer
            let controller = web.configuration.userContentController
            controller.add(observer, name: "audit")
            controller.addScriptMessageHandler(response, contentWorld: .page, name: "record")
            handle.didReceiveMessage?("audit", "broken")
            let message = try #require(observer.messages.first)
            #expect(message.body is NSNull)
            #expect(message.frameInfo.request.url?.absoluteString == "about:blank")
            #expect(message.webView === web)
            let payload = #"{"name":"record","id":5}"#
            handle.didReceiveMessage?(WKUserContentController._replyRequestName, payload)
            #expect(response.received?.body is NSNull)
            #expect(handle.scripts.last?.contains("e.ok(undefined)") == true)
            controller.removeAllScriptMessageHandlers(from: .page)
            response.received = nil
            handle.didReceiveMessage?("audit", "42")
            handle.didReceiveMessage?(WKUserContentController._replyRequestName, payload)
            #expect(observer.messages.count == 1)
            #expect(response.received == nil)
            var accepted: Bool?
            #expect(handle.runDialog?(.alert, "Saved", nil) { ok, _ in accepted = ok } == true)
            #expect(accepted == true)
            #expect(observer.alerts == ["Saved"])
            handle.didClose?()
            #expect(observer.closed)
        }
    }

    @Test func pendingScriptsIgnoreDuplicateRepliesAndReportMissingValues() async throws {
        try await withBrowser { web, handle in
            var results: [Result<Any, any Error>] = []
            web.callAsyncJavaScript("return null", in: nil, in: .page) { results.append($0) }
            web.callAsyncJavaScript("throw null", in: nil, in: .page) { results.append($0) }
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":1,"ok":true}"#)
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":1,"ok":false}"#)
            handle.didReceiveMessage?(WKWebView._asyncReplyName, #"{"id":2,"ok":false}"#)
            try #require(results.count == 2)
            #expect(try results[0].get() is NSNull)
            guard case .failure(let error) = results[1] else {
                Issue.record("Expected a script exception")
                return
            }
            #expect((error as? WKError)?.code == .javaScriptExceptionOccurred)
            #expect((error as NSError).localizedDescription == "A JavaScript exception occurred")
            let previous = handle.scripts
            var invalidArgument: WKError?
            web.callAsyncJavaScript("return x", arguments: ["x": Double.infinity], in: nil, in: .page) {
                if case .failure(let error) = $0 { invalidArgument = error as? WKError }
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(invalidArgument?.code == .javaScriptExceptionOccurred)
            #expect(handle.scripts == previous)
            handle.scriptResults = ["null", "99", "null"]
            let match = try await web.find("needle", configuration: WKFindConfiguration())
            #expect(!match.matchFound)
            #expect(await web.requestMediaPlaybackState() == .none)
            #expect(await web.requestMediaPlaybackState() == .none)
        }
    }

    @Test func croppedSnapshotPreservesTheRequestedAspectRatio() async throws {
        let oldPlatform = Platforms.current
        let platform = HeadlessPlatform()
        platform.imageDecoder = { _ in Bitmap(width: 16, height: 8) }
        Platforms.current = platform
        defer { Platforms.current = oldPlatform }
        try await withBrowser { web, handle in
            handle.picture = Data([1])
            let full = try await web.takeSnapshot(configuration: nil)
            #expect(full.size.width * full.scale == 16)
            #expect(full.size.height * full.scale == 8)
            let crop = WKSnapshotConfiguration()
            crop.rect = CGRect(x: 1, y: 0, width: 2, height: 1)
            crop.snapshotWidth = 6
            let preview = try await web.takeSnapshot(configuration: crop)
            // The renderer rounds each dimension up to a whole pixel at fractional display scales.
            let pixels = try #require(preview.cgImage)
            #expect(preview.scale == UIScreen.main.scale)
            #expect(pixels.width == Int((6 * preview.scale).rounded(.up)))
            #expect(pixels.height == Int((3 * preview.scale).rounded(.up)))
        }
    }
}
}
