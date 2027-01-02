import Foundation
import SwiftUI
import WebKit

// MARK: - WebPage and WebView

/// Serves two small pages for the `demo-page` scheme, so the demo needs no network.
struct DemoPageScheme: URLSchemeHandler {
    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, any Error> {
        AsyncThrowingStream { continuation in
            let url = request.url ?? URL(string: "demo-page://app/first")!
            let second = url.path.hasSuffix("second")
            let html = """
                <html><head><title>\(second ? "Second page" : "First page")</title>
                <meta name="viewport" content="width=device-width"></head>
                <body style="font-family: sans-serif; padding: 16px">
                <h2>\(second ? "Second page" : "First page")</h2>
                <p>Served by a URL scheme handler's async sequence.</p>
                <p><a href="demo-page://app/\(second ? "first" : "second")">Go to the \(second ? "first" : "second") page</a></p>
                </body></html>
                """
            let data = Data(html.utf8)
            continuation.yield(.response(URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count,
                                                     textEncodingName: "utf-8")))
            continuation.yield(.data(data))
            continuation.finish()
        }
    }
}

/// The demo's screen.
@MainActor func makeWebPageDemo() -> UIViewController { UIHostingController(rootView: WebPageDemo()) }

/// A `WebPage` shown in a `WebView`: its title, progress and history are observed, and its events listed.
struct WebPageDemo: View {
    @State private var page: WebPage = {
        var configuration = WebPage.Configuration()
        if let scheme = URLScheme("demo-page") { configuration.urlSchemeHandlers[scheme] = DemoPageScheme() }
        return WebPage(configuration: configuration)
    }()
    @State private var events: [String] = []
    @State private var sum = ""

    var body: some View {
        VStack(spacing: 8) {
            Text(page.title.isEmpty ? "No title yet" : page.title).font(.headline)
            ProgressView(value: page.estimatedProgress)
            HStack {
                Button("Back") { if let item = page.backForwardList.backList.last { load(page.load(item)) } }
                    .disabled(page.backForwardList.backList.isEmpty)
                Button("Reload") { load(page.reload()) }
                Button("Sum in page") {
                    Task {
                        let value = try? await page.callJavaScript("return a + b", arguments: ["a": 2, "b": 3])
                        sum = "2 + 3 = \(value.map { "\($0)" } ?? "?")"
                    }
                }
            }
            if !sum.isEmpty { Text(sum) }
            WebView(page)
                .webViewTextSelection(.enabled)
                .frame(minHeight: 240)
            Text(events.suffix(4).joined(separator: " · ")).font(.footnote).lineLimit(2)
        }
        .padding()
        .task { load(page.load(URL(string: "demo-page://app/first"))) }
    }

    private func load(_ events: some AsyncSequence<WebPage.NavigationEvent, any Error>) {
        Task {
            do {
                for try await event in events { self.events.append("\(event)") }
            } catch {
                self.events.append("failed")
            }
        }
    }
}
