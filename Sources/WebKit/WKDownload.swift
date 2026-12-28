import Foundation
import FoundationNetworking
import UIKit

// Downloads: a request a web view saves to a file rather than shows. Android's web view doesn't download, so
// WebKit fetches the file with URLSession, and the delegate picks where it goes.

/// A file a web view is downloading, with `startDownload(using:)`, or because the navigation delegate decided
/// `.download` for a navigation.
///
/// The file is fetched with `URLSession.shared`, so it doesn't carry the web view's cookies. The delegate is asked
/// for the destination once the response is in, then told when the file is there or when the download failed.
@preconcurrency @MainActor open class WKDownload: NSObject {
    /// Whether a download follows a redirect.
    public enum RedirectPolicy: Int, Sendable {
        case cancel = 0
        case allow = 1
    }

    /// Whether a download shows a placeholder file while it runs. Android has none: kept for the API.
    public enum PlaceholderPolicy: Int, Sendable {
        case disable = 0
        case enable = 1
    }

    open private(set) var originalRequest: URLRequest?
    open private(set) weak var webView: WKWebView?
    open weak var delegate: (any WKDownloadDelegate)?
    open private(set) var isUserInitiated: Bool
    open private(set) var originatingFrame: WKFrameInfo

    private var task: URLSessionDownloadTask?
    private var finished = false

    init(request: URLRequest?, webView: WKWebView?, userInitiated: Bool) {
        originalRequest = request
        self.webView = webView
        isUserInitiated = userInitiated
        originatingFrame = WKFrameInfo(webView: webView, request: request ?? URLRequest(url: URL(string: "about:blank")!))
        super.init()
    }

    /// Starts fetching, after the caller had a chance to set the delegate.
    func _start(resumeData: Data? = nil) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard !finished else { return }
                let completion: @Sendable (URL?, URLResponse?, (any Error)?) -> Void = { [weak self] location, response, error in
                    // The temporary file goes away when this returns: move it somewhere the main thread can pick it up.
                    var kept: URL?
                    if let location {
                        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("WKDownload-" + UUID().uuidString)
                        if (try? FileManager.default.moveItem(at: location, to: copy)) != nil { kept = copy }
                    }
                    nonisolated(unsafe) let response = response
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { self?._done(kept, response, error) }
                    }
                }
                if resumeData == nil, let url = originalRequest?.url, url.isFileURL {
                    // URLSession doesn't fetch files: copy it.
                    let copy = FileManager.default.temporaryDirectory.appendingPathComponent("WKDownload-" + UUID().uuidString)
                    do {
                        try FileManager.default.copyItem(at: url, to: copy)
                        let size = (try? FileManager.default.attributesOfItem(atPath: copy.path)[.size] as? Int) ?? -1
                        _done(copy, URLResponse(url: url, mimeType: nil, expectedContentLength: size ?? -1, textEncodingName: nil), nil)
                    } catch {
                        _done(nil, nil, error)
                    }
                    return
                }
                if let resumeData {
                    let download = URLSession.shared.downloadTask(withResumeData: resumeData, completionHandler: completion)
                    // With invalid resume data FoundationNetworking can return a task with no
                    // request. Resuming it can trap when the session looks up its completion.
                    guard download.currentRequest != nil || download.originalRequest != nil else {
                        _done(nil, nil, URLError(.cannotDecodeContentData))
                        return
                    }
                    task = download
                } else if let originalRequest {
                    task = URLSession.shared.downloadTask(with: originalRequest, completionHandler: completion)
                }
                task?.resume()
            }
        }
    }

    private func _done(_ file: URL?, _ response: URLResponse?, _ error: (any Error)?) {
        guard !finished else {
            if let file { try? FileManager.default.removeItem(at: file) }
            return
        }
        guard let file, let response, error == nil else {
            finished = true
            delegate?.download(self, didFailWithError: error ?? URLError(.unknown), resumeData: nil)
            return
        }
        let name = response.suggestedFilename ?? originalRequest?.url?.lastPathComponent ?? "download"
        guard let delegate else {
            finished = true
            try? FileManager.default.removeItem(at: file)
            return
        }
        delegate.download(self, decideDestinationUsing: response, suggestedFilename: name) { [weak self] destination in
            MainActor.assumeIsolated { self?._move(file, to: destination) }
        }
    }

    private func _move(_ file: URL, to destination: URL?) {
        guard !finished else { return }
        finished = true
        guard let destination else {
            try? FileManager.default.removeItem(at: file)
            delegate?.download(self, didFailWithError: URLError(.cancelled), resumeData: nil)
            return
        }
        do {
            // Like iOS, an existing file isn't replaced.
            try FileManager.default.moveItem(at: file, to: destination)
            delegate?.download(self, didReceiveFinalURL: destination)
            delegate?.downloadDidFinish(self)
        } catch {
            try? FileManager.default.removeItem(at: file)
            delegate?.download(self, didFailWithError: error, resumeData: nil)
        }
    }

    /// Stops the download; the completion gets data to resume it with, when the server allows that.
    open func cancel(_ completionHandler: (@MainActor @Sendable (Data?) -> Void)? = nil) {
        guard !finished else {
            DispatchQueue.main.async { completionHandler?(nil) }
            return
        }
        finished = true
        guard let task else {
            DispatchQueue.main.async { completionHandler?(nil) }
            return
        }
        task.cancel { data in
            DispatchQueue.main.async { completionHandler?(data) }
        }
    }

    open func cancel() async -> Data? {
        await withCheckedContinuation { continuation in
            cancel { continuation.resume(returning: $0) }
        }
    }
}

/// Decides where a download goes and hears how it ends. Only the destination is required; a conformer implements
/// either shape of it.
@MainActor public protocol WKDownloadDelegate: NSObjectProtocol {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                  completionHandler: @escaping @MainActor @Sendable (URL?) -> Void)
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL?
    func download(_ download: WKDownload, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                  decisionHandler: @escaping @MainActor @Sendable (WKDownload.RedirectPolicy) -> Void)
    func download(_ download: WKDownload, decidedPolicyForHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async
        -> WKDownload.RedirectPolicy
    func download(_ download: WKDownload, didReceive challenge: URLAuthenticationChallenge,
                  completionHandler: @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void)
    func download(_ download: WKDownload, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?)
    func downloadDidFinish(_ download: WKDownload)
    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?)
    func download(_ download: WKDownload, decidePlaceholderPolicy completionHandler: @escaping @MainActor @Sendable (WKDownload.PlaceholderPolicy, URL?) -> Void)
    func placeholderPolicy(forDownload download: WKDownload) async -> (WKDownload.PlaceholderPolicy, URL?)
    func download(_ download: WKDownload, didReceivePlaceholderURL url: URL, completionHandler: @escaping @MainActor @Sendable () -> Void)
    func download(_ download: WKDownload, didReceivePlaceholderURL url: URL) async
    func download(_ download: WKDownload, didReceiveFinalURL url: URL)
}

// URLSession follows redirects and answers challenges itself, and Android has no placeholders, so only the
// destination, the end and the final URL are asked about.
extension WKDownloadDelegate {
    /// Without its own, asks the async shape.
    public func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                         completionHandler: @escaping @MainActor @Sendable (URL?) -> Void) {
        nonisolated(unsafe) let response = response
        Task.immediate { @MainActor in
            completionHandler(await self.download(download, decideDestinationUsing: response, suggestedFilename: suggestedFilename))
        }
    }

    public func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        nil
    }

    public func download(_ download: WKDownload, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                         decisionHandler: @escaping @MainActor @Sendable (WKDownload.RedirectPolicy) -> Void) {
        decisionHandler(.allow)
    }

    public func download(_ download: WKDownload, decidedPolicyForHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async
        -> WKDownload.RedirectPolicy {
        .allow
    }

    public func download(_ download: WKDownload, didReceive challenge: URLAuthenticationChallenge,
                         completionHandler: @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        completionHandler(.performDefaultHandling, nil)
    }

    public func download(_ download: WKDownload, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        (.performDefaultHandling, nil)
    }

    public func downloadDidFinish(_ download: WKDownload) {}
    public func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {}

    public func download(_ download: WKDownload, decidePlaceholderPolicy completionHandler: @escaping @MainActor @Sendable (WKDownload.PlaceholderPolicy, URL?) -> Void) {
        completionHandler(.disable, nil)
    }

    public func placeholderPolicy(forDownload download: WKDownload) async -> (WKDownload.PlaceholderPolicy, URL?) { (.disable, nil) }

    public func download(_ download: WKDownload, didReceivePlaceholderURL url: URL, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        completionHandler()
    }

    public func download(_ download: WKDownload, didReceivePlaceholderURL url: URL) async {}
    public func download(_ download: WKDownload, didReceiveFinalURL url: URL) {}
}
