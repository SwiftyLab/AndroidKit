import Foundation
import FoundationNetworking
import UIKit
import UIKitPlatform

// Pages and resources the app serves itself for its own URL schemes: the Android web view hands the requests for
// them to the app and waits for the answer (WebViewClient.shouldInterceptRequest).

/// One request for a URL of an app's scheme. Answer it with a response, its data and `didFinish()`, or with
/// `didFailWithError(_:)`.
public protocol WKURLSchemeTask: NSObjectProtocol {
    var request: URLRequest { get }
    func didReceive(_ response: URLResponse)
    func didReceive(_ data: Data)
    func didFinish()
    func didFailWithError(_ error: any Error)
}

/// Serves the requests for a URL scheme set with `WKWebViewConfiguration.setURLSchemeHandler(_:forURLScheme:)`.
///
/// Android hands the whole answer to the page at `didFinish()` (data isn't streamed), and waits at most a minute
/// for it. The page doesn't say when it stops waiting, so `webView(_:stop:)` is only called for the tasks still
/// open when the web view's renderer ends.
@MainActor public protocol WKURLSchemeHandler: NSObjectProtocol {
    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask)
    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask)
}

/// A request the Android web view is waiting on.
final class _URLSchemeTask: NSObject, WKURLSchemeTask, @unchecked Sendable {
    let request: URLRequest
    let token: Int64
    weak var handle: (any ExtendedWebViewHandle)?
    let handler: any WKURLSchemeHandler
    private var response: URLResponse?
    private var body = Data()
    private(set) var isDone = false
    var onDone: ((Int64) -> Void)?

    init(request: URLRequest, token: Int64, handle: any ExtendedWebViewHandle, handler: any WKURLSchemeHandler) {
        self.request = request
        self.token = token
        self.handle = handle
        self.handler = handler
        super.init()
    }

    func didReceive(_ response: URLResponse) {
        guard !isDone else { return }
        self.response = response
    }

    func didReceive(_ data: Data) {
        guard !isDone else { return }
        body.append(data)
    }

    func didFinish() {
        guard !isDone else { return }
        isDone = true
        let http = response as? HTTPURLResponse
        var headers: [String: String] = [:]
        for (key, value) in http?.allHeaderFields ?? [:] {
            if let key = key as? String { headers[key] = "\(value)" }
        }
        handle?.respondToSchemeTask(token, status: http?.statusCode ?? 200, mimeType: response?.mimeType ?? "application/octet-stream",
                                    encoding: response?.textEncodingName, headers: headers, body: body)
        body = Data()
        onDone?(token)
    }

    func didFailWithError(_ error: any Error) {
        guard !isDone else { return }
        isDone = true
        handle?.failSchemeTask(token)
        onDone?(token)
    }
}

extension WKWebView {
    /// A page asked for a URL of one of the app's schemes.
    func _startSchemeTask(_ token: Int64, _ request: WebSchemeRequest) {
        guard let handle = _handle as? any ExtendedWebViewHandle else { return }
        guard let url = URL(string: request.url), let scheme = url.scheme,
              let handler = configuration.urlSchemeHandler(forURLScheme: scheme) else {
            handle.failSchemeTask(token)
            return
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        for (field, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: field) }
        let task = _URLSchemeTask(request: urlRequest, token: token, handle: handle, handler: handler)
        task.onDone = { [weak self] token in
            MainActor.assumeIsolated { _ = self?._schemeTasks.removeValue(forKey: token) }
        }
        _schemeTasks[token] = task
        handler.webView(self, start: task)
    }

    /// The renderer ended: the handlers hear that their open tasks stopped.
    func _endSchemeTasks() {
        let tasks = _schemeTasks.values
        _schemeTasks = [:]
        for task in tasks where !task.isDone {
            task.handler.webView(self, stop: task)
        }
    }
}

// MARK: The Swift scheme types

/// A URL scheme an app serves itself. Making one fails for schemes web views load themselves (such as `https`)
/// and for text that isn't a scheme.
public struct URLScheme: Hashable, Sendable {
    public let rawValue: String

    @MainActor public init?(_ rawValue: String) {
        let scheme = rawValue.lowercased()
        guard let first = scheme.unicodeScalars.first, ("a"..."z").contains(first),
              scheme.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || "+-.".unicodeScalars.contains($0) }),
              !WKWebView.handlesURLScheme(scheme)
        else { return nil }
        self.rawValue = scheme
    }

    public static func == (a: URLScheme, b: URLScheme) -> Bool { a.rawValue == b.rawValue }

    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
}

/// Part of the answer to a request for an app's scheme: the response, then its data.
public enum URLSchemeTaskResult: Sendable {
    case response(URLResponse)
    case data(Data)
}

/// Answers the requests for an app's scheme with an asynchronous sequence: a response, then data.
public protocol URLSchemeHandler {
    associatedtype TaskSequence: AsyncSequence where Self.TaskSequence.Element == URLSchemeTaskResult, Self.TaskSequence.Failure == any Error
    func reply(for request: URLRequest) -> Self.TaskSequence
}
