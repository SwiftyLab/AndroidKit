// URLSession.dataTaskPublisher(for:): a publisher that runs a data task and sends its data and response.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android.
#if !canImport(Darwin)
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension URLSession {
    /// Makes a publisher that loads `url` with a data task of this session.
    public func dataTaskPublisher(for url: URL) -> DataTaskPublisher {
        DataTaskPublisher(request: URLRequest(url: url), session: self)
    }

    /// Makes a publisher that loads `request` with a data task of this session.
    public func dataTaskPublisher(for request: URLRequest) -> DataTaskPublisher {
        DataTaskPublisher(request: request, session: self)
    }

    /// A publisher that starts a data task at the subscriber's first request, then sends the data and response
    /// and finishes, or fails with the task's `URLError`. Each subscriber starts its own task; cancelling the
    /// subscription cancels the task.
    public struct DataTaskPublisher: Publisher {
        public typealias Output = (data: Data, response: URLResponse)
        public typealias Failure = URLError

        public let request: URLRequest
        public let session: URLSession

        public init(request: URLRequest, session: URLSession) {
            self.request = request
            self.session = session
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            subscriber.receive(subscription: DataTaskSubscription(request: request, session: session, downstream: subscriber))
        }
    }
}

/// Runs one data task for one subscriber.
private final class DataTaskSubscription<Downstream: Subscriber>: Subscription, CustomStringConvertible,
    @unchecked Sendable
where Downstream.Input == URLSession.DataTaskPublisher.Output, Downstream.Failure == URLError {
    private let lock = CombineLock()
    private var downstream: Downstream?
    private var request: URLRequest?
    private let session: URLSession
    private var task: URLSessionDataTask?

    init(request: URLRequest, session: URLSession, downstream: Downstream) {
        self.request = request
        self.session = session
        self.downstream = downstream
    }

    var description: String { "DataTaskPublisher" }

    func request(_ demand: Subscribers.Demand) {
        guard demand > 0 else { return }
        let request: URLRequest? = lock.withLock {
            guard downstream != nil else { return nil }
            defer { self.request = nil }
            return self.request
        }
        guard let request else { return }
        let task = session.dataTask(with: request) { [weak self] data, response, error in
            self?.finish(data: data, response: response, error: error)
        }
        let started: Bool = lock.withLock {
            guard downstream != nil else { return false }
            self.task = task
            return true
        }
        if started { task.resume() }
    }

    private func finish(data: Data?, response: URLResponse?, error: Error?) {
        let downstream: Downstream? = lock.withLock {
            defer {
                self.downstream = nil
                task = nil
            }
            return self.downstream
        }
        guard let downstream else { return }
        if let error {
            downstream.receive(completion: .failure(Self.urlError(from: error)))
            return
        }
        guard let response else {
            downstream.receive(completion: .failure(URLError(.badServerResponse)))
            return
        }
        _ = downstream.receive((data: data ?? Data(), response: response))
        downstream.receive(completion: .finished)
    }

    /// The task's error as a `URLError`. Foundation on Linux and Android may report it as an `NSError` in the URL
    /// error domain; any other error becomes `.unknown`.
    private static func urlError(from error: Error) -> URLError {
        if let error = error as? URLError { return error }
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return URLError(.unknown) }
        return URLError(URLError.Code(rawValue: nsError.code) ?? .unknown, userInfo: nsError.userInfo)
    }

    func cancel() {
        let task: URLSessionDataTask? = lock.withLock {
            downstream = nil
            request = nil
            defer { self.task = nil }
            return self.task
        }
        task?.cancel()
    }
}
#endif
