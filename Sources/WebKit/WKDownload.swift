import Foundation
import FoundationNetworking
import UIKit

// Downloads: a request a web view saves to a file rather than shows. Android's web view doesn't download, so
// WebKit fetches the file with URLSession, and the delegate picks where it goes.

/// A file a web view is downloading, with `startDownload(using:)`, or because the navigation delegate decided
/// `.download` for a navigation.
///
/// The file is fetched with `URLSession`, so it doesn't carry the web view's cookies. The delegate is asked for the
/// destination once the response is in, the file is written there as it arrives, and the delegate is told when it's
/// complete or when the download failed.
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

    /// The session configuration downloads load with. Tests serve files from a URL protocol through it.
    nonisolated(unsafe) static var _configuration: URLSessionConfiguration = .default

    private var loader: _DownloadLoader?
    /// The request being loaded, which resume data continues.
    private var loading: URLRequest?
    /// The file the response goes to: the delegate's choice, or the partial file of resumed data.
    private var destination: URL?
    private var entityTag: String?
    private var lastModified: String?
    private var finished = false

    init(request: URLRequest?, webView: WKWebView?, userInitiated: Bool) {
        originalRequest = request
        self.webView = webView
        isUserInitiated = userInitiated
        originatingFrame = WKFrameInfo(webView: webView, request: request ?? URLRequest(url: URL(string: "about:blank")!))
        super.init()
    }

    /// Starts fetching, after the caller had a chance to set the delegate. Resumed data continues its partial file
    /// without asking the delegate for a destination, as on iOS.
    func _start(resuming resume: _DownloadResumeInfo? = nil) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard !finished else { return }
                if let resume {
                    let partial = URL(fileURLWithPath: resume.path)
                    destination = partial
                    entityTag = resume.entityTag
                    lastModified = resume.lastModified
                    var request = URLRequest(url: resume.url)
                    for (field, value) in resume.headers { request.setValue(value, forHTTPHeaderField: field) }
                    // Without the partial file, start over. If-Range makes the server send the whole file when it
                    // changed since.
                    let size = Self._size(of: partial)
                    if size > 0 {
                        request.setValue("bytes=\(size)-", forHTTPHeaderField: "Range")
                        if let validator = resume.entityTag ?? resume.lastModified {
                            request.setValue(validator, forHTTPHeaderField: "If-Range")
                        }
                    }
                    _load(request)
                } else if let originalRequest {
                    if let url = originalRequest.url, url.isFileURL {
                        _copy(url)
                    } else {
                        _load(originalRequest)
                    }
                }
            }
        }
    }

    // URLSession doesn't fetch files: copy it where the delegate says.
    private func _copy(_ source: URL) {
        let size = Self._size(of: source)
        let response = URLResponse(url: source, mimeType: nil, expectedContentLength: Int(size), textEncodingName: nil)
        _decideDestination(response) { [self] target in
            guard !self.finished else { return }
            self.finished = true
            guard let target, !FileManager.default.fileExists(atPath: target.path) else {
                self.delegate?.download(self, didFailWithError: Self._cancelled(source), resumeData: nil)
                return
            }
            do {
                try FileManager.default.copyItem(at: source, to: target)
                self.delegate?.downloadDidFinish(self)
            } catch {
                self.delegate?.download(self, didFailWithError: error, resumeData: nil)
            }
        }
    }

    private func _load(_ request: URLRequest) {
        loading = request
        let loader = _DownloadLoader(configuration: Self._configuration)
        self.loader = loader
        // A running download keeps itself alive, as on iOS: the loader drops these when it ends.
        loader.onResponse = { [self] response, decide in
            nonisolated(unsafe) let response = response
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard !self.finished else { return decide(nil, false) }
                    self._received(response, decide)
                }
            }
        }
        loader.onComplete = { [self] error in
            nonisolated(unsafe) let error = error
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self._completed(error) }
            }
        }
        loader.start(request)
    }

    private func _received(_ response: URLResponse, _ decide: @escaping @Sendable (URL?, Bool) -> Void) {
        if let http = response as? HTTPURLResponse {
            entityTag = http.value(forHTTPHeaderField: "ETag") ?? entityTag
            lastModified = http.value(forHTTPHeaderField: "Last-Modified") ?? lastModified
        }
        if let destination {
            // Resumed: a partial response continues the file, anything else replaces it.
            decide(destination, (response as? HTTPURLResponse)?.statusCode == 206)
            return
        }
        guard delegate != nil else {
            finished = true
            decide(nil, false)
            return
        }
        _decideDestination(response) { [self] target in
            guard !self.finished else { return decide(nil, false) }
            // Like iOS, an existing file isn't replaced: the download is cancelled, which the delegate hears.
            guard let target, !FileManager.default.fileExists(atPath: target.path) else { return decide(nil, false) }
            self.destination = target
            decide(target, false)
        }
    }

    private func _decideDestination(_ response: URLResponse, _ body: @escaping @MainActor (URL?) -> Void) {
        guard let delegate else {
            finished = true
            return
        }
        let name = response.suggestedFilename ?? originalRequest?.url?.lastPathComponent ?? "download"
        delegate.download(self, decideDestinationUsing: response, suggestedFilename: name) { target in
            MainActor.assumeIsolated { body(target) }
        }
    }

    private func _completed(_ error: (any Error)?) {
        loader = nil
        guard !finished else { return }
        finished = true
        if let error {
            // A connection lost after some of the file arrived can be resumed, as on iOS.
            delegate?.download(self, didFailWithError: error, resumeData: _resumeData())
        } else {
            delegate?.downloadDidFinish(self)
        }
    }

    /// Data to continue from: there's none until some of the file arrived.
    private func _resumeData() -> Data? {
        guard let destination, let loading, let url = loading.url, Self._size(of: destination) > 0 else {
            if let destination, Self._size(of: destination) == 0 { try? FileManager.default.removeItem(at: destination) }
            return nil
        }
        var headers = loading.allHTTPHeaderFields ?? [:]
        headers["Range"] = nil
        headers["If-Range"] = nil
        return _DownloadResumeInfo(url: url, headers: headers, path: destination.path, entityTag: entityTag,
                                   lastModified: lastModified).archived()
    }

    private static func _size(of file: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.int64Value ?? -1
    }

    private static func _cancelled(_ url: URL) -> URLError {
        URLError(.cancelled, userInfo: [NSURLErrorFailingURLErrorKey: url, NSLocalizedDescriptionKey: "cancelled"])
    }

    /// Stops the download. The completion gets data to resume it with once some of the file arrived; the partial file
    /// stays where the delegate put it.
    open func cancel(_ completionHandler: (@MainActor @Sendable (Data?) -> Void)? = nil) {
        guard !finished, let loader else {
            finished = true
            DispatchQueue.main.async { completionHandler?(nil) }
            return
        }
        finished = true
        self.loader = nil
        loader.cancel { [self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { completionHandler?(self._resumeData()) }
            }
        }
    }

    open func cancel() async -> Data? {
        await withCheckedContinuation { continuation in
            cancel { continuation.resume(returning: $0) }
        }
    }
}

/// What a stopped download continues from. The archive has the shape iOS gives it, a dictionary of the partial file's
/// path and opaque data. Here the data is a property list of the request and the response's validators, so resume
/// data can't move between iOS and Android.
struct _DownloadResumeInfo: Equatable {
    var url: URL
    var headers: [String: String]
    var path: String
    var entityTag: String?
    var lastModified: String?

    static let pathKey = "NSURLSessionResumeInfoLocalPath"
    static let dataKey = "data"

    func archived() -> Data {
        var details: [String: Any] = ["url": url.absoluteString, "headers": headers]
        if let entityTag { details["entityTag"] = entityTag }
        if let lastModified { details["lastModified"] = lastModified }
        let data = (try? PropertyListSerialization.data(fromPropertyList: details, format: .binary, options: 0)) ?? Data()
        let root = NSDictionary(dictionary: [Self.dataKey: NSData(data: data), Self.pathKey: NSString(string: path)])
        return (try? NSKeyedArchiver.archivedData(withRootObject: root, requiringSecureCoding: true)) ?? Data()
    }

    init(url: URL, headers: [String: String], path: String, entityTag: String?, lastModified: String?) {
        self.url = url
        self.headers = headers
        self.path = path
        self.entityTag = entityTag
        self.lastModified = lastModified
    }

    /// Nil for data that isn't resume data.
    init?(archived data: Data) {
        guard let root = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self, NSString.self, NSData.self], from: data)
                as? NSDictionary,
              let path = root[Self.pathKey] as? String, let inner = root[Self.dataKey] as? Data,
              let details = (try? PropertyListSerialization.propertyList(from: inner, format: nil)) as? [String: Any],
              let string = details["url"] as? String, let url = URL(string: string)
        else { return nil }
        self.init(url: url, headers: details["headers"] as? [String: String] ?? [:], path: path,
                  entityTag: details["entityTag"] as? String, lastModified: details["lastModified"] as? String)
    }
}

/// Streams a response into the file the download picks, on a queue of its own.
///
/// FoundationNetworking ignores the response disposition: data can arrive, and the task can end, before the
/// destination is decided. Both are held until then.
final class _DownloadLoader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// Asks where the response goes and whether it continues the file there. Nil cancels.
    var onResponse: (@Sendable (URLResponse, @escaping @Sendable (URL?, Bool) -> Void) -> Void)?
    var onComplete: (@Sendable ((any Error)?) -> Void)?

    private let queue = OperationQueue()
    private var session: URLSession?
    private var task: URLSessionDataTask?
    // The rest is used on the queue only.
    private var file: FileHandle?
    private var decided = false
    private var pending = Data()
    private var ended: (any Error)??
    private var failure: (any Error)?
    private var completed = false
    private var stopped: (@Sendable () -> Void)?

    init(configuration: URLSessionConfiguration) {
        super.init()
        queue.maxConcurrentOperationCount = 1
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
    }

    func start(_ request: URLRequest) {
        task = session?.dataTask(with: request)
        task?.resume()
    }

    /// Stops loading. `done` runs once the file is closed.
    func cancel(_ done: @escaping @Sendable () -> Void) {
        queue.addOperation { [self] in
            onComplete = nil
            onResponse = nil
            guard !completed else { return done() }
            stopped = done
            if ended != nil { finish(nil) } else { task?.cancel() }
        }
    }

    private func finish(_ error: (any Error)?) {
        guard !completed else { return }
        completed = true
        try? file?.close()
        file = nil
        session?.finishTasksAndInvalidate()
        let report = onComplete
        onComplete = nil
        onResponse = nil
        if let stopped { return stopped() }
        report?(failure ?? error)
    }

    private func decide(_ target: URL?, append: Bool) {
        guard !completed, !decided else { return }
        decided = true
        guard let target, stopped == nil else {
            failure = failure ?? URLError(.cancelled, userInfo: task?.originalRequest?.url.map { [NSURLErrorFailingURLErrorKey: $0] } ?? [:])
            if ended != nil { finish(nil) } else { task?.cancel() }
            return
        }
        do {
            if !append || !FileManager.default.fileExists(atPath: target.path) {
                guard FileManager.default.createFile(atPath: target.path, contents: nil) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: target.path])
                }
            }
            let handle = try FileHandle(forWritingTo: target)
            try handle.seekToEnd()
            file = handle
            try handle.write(contentsOf: pending)
            pending = Data()
        } catch {
            failure = error
            if ended == nil { task?.cancel() }
        }
        if let ended { finish(ended) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        completionHandler(.allow)
        guard let onResponse, stopped == nil else { return decide(nil, append: false) }
        onResponse(response) { [self] target, append in
            queue.addOperation { [self] in decide(target, append: append) }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        guard let file else {
            if !decided { pending.append(data) }
            return
        }
        do {
            try file.write(contentsOf: data)
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        // A response that never came has nothing to decide.
        guard decided || task.response == nil || stopped != nil else {
            ended = .some(error)
            return
        }
        finish(error)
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
