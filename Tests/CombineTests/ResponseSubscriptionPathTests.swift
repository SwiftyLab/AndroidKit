import Combine
import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

#if !canImport(Darwin)
private final class LocalResponseTask: URLSessionDataTask, @unchecked Sendable {
    private let deliver: () -> Void

    init(deliver: @escaping () -> Void) {
        self.deliver = deliver
        super.init()
    }

    override func resume() { deliver() }
}

private final class LocalResponseSession: URLSession, @unchecked Sendable {
    override func dataTask(
        with request: URLRequest,
        completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void
    ) -> URLSessionDataTask {
        LocalResponseTask {
            guard let url = request.url else {
                completionHandler(nil, nil, URLError(.badURL))
                return
            }
            switch url.path {
            case "/empty":
                let response = HTTPURLResponse(url: url, statusCode: 204, httpVersion: "HTTP/1.1", headerFields: nil)
                completionHandler(nil, response, nil)
            case "/transport":
                let failure = NSError(domain: NSURLErrorDomain, code: -98765,
                                      userInfo: [NSLocalizedDescriptionKey: "Local transport failure"])
                completionHandler(nil, nil, failure)
            default:
                completionHandler(nil, nil, nil)
            }
        }
    }
}

@Suite struct ResponseSubscriptionPathTests {
    @Test func emptyResponseKeepsItsStatusAndPublishesAnEmptyBodyOnDemand() throws {
        let session = LocalResponseSession(configuration: .ephemeral, delegate: nil, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://example.invalid/empty"))
        let receiver = RecordingSubscriber<URLSession.DataTaskPublisher.Output, URLError>(initialDemand: .none)
        session.dataTaskPublisher(for: url).subscribe(receiver)
        #expect(receiver.values.isEmpty && receiver.completions.isEmpty)
        receiver.request(.max(1))
        receiver.request(.max(1))
        try #require(receiver.values.count == 1)
        let value = receiver.values[0]
        #expect(value.data.isEmpty)
        #expect((value.response as? HTTPURLResponse)?.statusCode == 204)
        #expect(value.response.url == url)
        #expect(receiver.completions == [.finished])
    }

    @Test func absentResponsesAndUnknownTransportErrorsProduceOneFailureAndNoBody() throws {
        let session = LocalResponseSession(configuration: .ephemeral, delegate: nil, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let cases: [(String, URLError.Code)] = [("missing", .badServerResponse), ("transport", .unknown)]
        for (path, code) in cases {
            let url = try #require(URL(string: "https://example.invalid/\(path)"))
            let receiver = RecordingSubscriber<URLSession.DataTaskPublisher.Output, URLError>()
            session.dataTaskPublisher(for: URLRequest(url: url)).subscribe(receiver)
            #expect(receiver.values.isEmpty && receiver.completions.count == 1)
            guard case .failure(let error)? = receiver.completions.first else {
                Issue.record("Expected a URL loading failure")
                continue
            }
            let failure = error as NSError
            #expect(failure.domain == NSURLErrorDomain)
            #expect(failure.code == code.rawValue)
        }
    }
}
#endif
