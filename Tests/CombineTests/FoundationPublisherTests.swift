// Tests for the Foundation publishers: Timer.publish, NotificationCenter.publisher and
// URLSession.dataTaskPublisher. They exist only where Foundation doesn't declare them itself (Linux, Android).
import Combine
import Foundation
import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

#if !canImport(Darwin)
final class FoundationPublisherTests: XCTestCase {
    // MARK: Timer

    private func spin(until condition: () -> Bool, timeout: TimeInterval = 5) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }

    func testTimerPublisherTicksOnceConnected() {
        let publisher = Timer.publish(every: 0.02, on: .current, in: .default)
        XCTAssertEqual(publisher.interval, 0.02)
        XCTAssertNil(publisher.tolerance)
        var dates: [Date] = []
        let subscription = publisher.sink { dates.append($0) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(dates, [], "nothing ticks before connect()")
        let connection = publisher.connect()
        spin { dates.count >= 3 }
        XCTAssertGreaterThanOrEqual(dates.count, 3)
        XCTAssertEqual(dates, dates.sorted())
        connection.cancel()
        let stopped = dates.count
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(dates.count, stopped)
        subscription.cancel()
    }

    func testTimerPublisherKeepsTickingAfterPublisherIsReleased() {
        var ticks = 0
        var subscription: AnyCancellable?
        var connection: Cancellable?
        do {
            let publisher = Timer.publish(every: 0.02, on: .current, in: .default)
            subscription = publisher.sink { _ in ticks += 1 }
            connection = publisher.connect()
        }
        spin { ticks >= 2 }
        XCTAssertGreaterThanOrEqual(ticks, 2, "the connection keeps delivering to the subscribers")
        connection?.cancel()
        subscription?.cancel()
    }

    func testTimerPublisherConnectTwiceSharesOneTimer() {
        let publisher = Timer.publish(every: 0.02, on: .current, in: .default)
        var ticks = 0
        let subscription = publisher.sink { _ in ticks += 1 }
        let first = publisher.connect()
        let second = publisher.connect()
        spin { ticks >= 2 }
        second.cancel()
        let stopped = ticks
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(ticks, stopped, "both handles stop the same timer")
        first.cancel()
        subscription.cancel()
    }

    func testTimerPublisherAutoconnectAndDemand() {
        let recorder = RecordingSubscriber<Date, Never>(initialDemand: .max(2))
        Timer.publish(every: 0.02, tolerance: 0.001, on: .current, in: .default).autoconnect().subscribe(recorder)
        spin { recorder.values.count >= 2 }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(recorder.values.count, 2, "ticks without demand are missed")
        recorder.cancel()
    }

    // MARK: NotificationCenter

    private let ping = Notification.Name("FoundationPublisherTests.ping")

    func testNotificationPublisherSendsPostedNotifications() {
        let center = NotificationCenter()
        let recorder = RecordingSubscriber<Notification, Never>()
        center.publisher(for: ping).subscribe(recorder)
        center.post(name: ping, object: nil, userInfo: ["n": 1])
        center.post(name: Notification.Name("other"), object: nil)
        center.post(name: ping, object: nil, userInfo: ["n": 2])
        XCTAssertEqual(recorder.values.map { $0.userInfo?["n"] as? Int }, [1, 2])
        XCTAssertEqual(recorder.completions.count, 0)
    }

    func testNotificationPublisherFiltersBySender() {
        let center = NotificationCenter()
        let sender = NSObject()
        let recorder = RecordingSubscriber<Notification, Never>()
        center.publisher(for: ping, object: sender).subscribe(recorder)
        center.post(name: ping, object: NSObject())
        center.post(name: ping, object: sender)
        XCTAssertEqual(recorder.values.count, 1)
        XCTAssertTrue(recorder.values.first?.object as AnyObject === sender)
    }

    func testNotificationPublisherHonoursDemand() {
        let center = NotificationCenter()
        let recorder = RecordingSubscriber<Notification, Never>(initialDemand: .max(1))
        center.publisher(for: ping).subscribe(recorder)
        center.post(name: ping, object: nil)
        center.post(name: ping, object: nil)
        XCTAssertEqual(recorder.values.count, 1)
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values.count, 1, "missed notifications aren't replayed")
        center.post(name: ping, object: nil)
        XCTAssertEqual(recorder.values.count, 2)
    }

    func testNotificationPublisherCancelRemovesTheObserver() {
        let center = NotificationCenter()
        let recorder = RecordingSubscriber<Notification, Never>()
        center.publisher(for: ping).subscribe(recorder)
        recorder.cancel()
        center.post(name: ping, object: nil)
        XCTAssertEqual(recorder.values.count, 0)
    }

    func testNotificationPublisherEquality() {
        let center = NotificationCenter()
        let object = NSObject()
        XCTAssertEqual(center.publisher(for: ping, object: object), NotificationCenter.Publisher(center: center, name: ping, object: object))
        XCTAssertNotEqual(center.publisher(for: ping), center.publisher(for: ping, object: object))
        XCTAssertNotEqual(center.publisher(for: ping), NotificationCenter().publisher(for: ping))
    }

    // MARK: URLSession

    func testDataTaskPublisherSendsDataAndResponse() {
        let session = StubURLProtocol.session(path: "/a", .success(Data("hello".utf8)))
        let done = expectation(description: "finished")
        var output: (data: Data, response: URLResponse)?
        let cancellable = session.dataTaskPublisher(for: URL(string: "https://example.invalid/a")!).sink(
            receiveCompletion: { completion in
                if case .failure(let error) = completion { XCTFail("unexpected \(error)") }
                done.fulfill()
            },
            receiveValue: { output = $0 }
        )
        wait(for: [done], timeout: 10)
        XCTAssertEqual(output.map { String(decoding: $0.data, as: UTF8.self) }, "hello")
        XCTAssertEqual((output?.response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(output?.response.url?.path, "/a")
        cancellable.cancel()
    }

    func testDataTaskPublisherFailsWithTheURLError() {
        let session = StubURLProtocol.session(path: "/b", .failure(URLError(.notConnectedToInternet)))
        let done = expectation(description: "failed")
        var failure: URLError?
        let cancellable = session.dataTaskPublisher(for: URLRequest(url: URL(string: "https://example.invalid/b")!)).sink(
            receiveCompletion: { completion in
                if case .failure(let error) = completion { failure = error }
                done.fulfill()
            },
            receiveValue: { _ in XCTFail("no value expected") }
        )
        wait(for: [done], timeout: 10)
        XCTAssertEqual(failure?.code, .notConnectedToInternet)
        cancellable.cancel()
    }

    func testDataTaskPublisherWaitsForDemandAndStopsOnCancel() {
        let session = StubURLProtocol.session(path: "/c", .success(Data()))
        let publisher = session.dataTaskPublisher(for: URL(string: "https://example.invalid/c")!)
        XCTAssertEqual(publisher.request.url?.path, "/c")
        XCTAssertTrue(publisher.session === session)
        let recorder = RecordingSubscriber<URLSession.DataTaskPublisher.Output, URLError>(initialDemand: .none)
        publisher.subscribe(recorder)
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(StubURLProtocol.startCount(for: "/c"), 0, "no task before demand")
        recorder.cancel()
        recorder.request(.max(1))
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(StubURLProtocol.startCount(for: "/c"), 0, "no task after cancel")
        XCTAssertEqual(recorder.events.count, 1)
    }
}

/// A URL protocol that answers requests with a canned result for their path, counting the requests it starts.
final class StubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var results: [String: Result<Data, URLError>] = [:]
    nonisolated(unsafe) private static var starts: [String: Int] = [:]

    /// A session whose requests for `path` get `result`. Give each test its own path.
    static func session(path: String, _ result: Result<Data, URLError>) -> URLSession {
        lock.locked { results[path] = result }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    static func startCount(for path: String) -> Int { lock.locked { starts[path] ?? 0 } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let path = request.url?.path ?? ""
        let result: Result<Data, URLError>? = StubURLProtocol.lock.locked {
            StubURLProtocol.starts[path, default: 0] += 1
            return StubURLProtocol.results[path]
        }
        switch result ?? .failure(URLError(.unknown)) {
        case .success(let data):
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
#endif
