// Tests for handleEvents, print, breakpoint, assertNoFailure (the non-failing path) and encode/decode.
import Combine
import Foundation
import XCTest

/// A text stream that keeps what it is given.
private final class Lines: TextOutputStream {
    var text = ""
    func write(_ string: String) { text += string }
    var lines: [String] { text.split(separator: "\n").map(String.init) }
}

private struct Item: Codable, Equatable {
    var id: Int
    var name: String
}

final class DebuggingOperatorTests: XCTestCase {
    typealias Recorder<T> = RecordingSubscriber<T, TestError>

    // MARK: handleEvents

    func testHandleEventsOrderAndDemand() {
        let upstream = ManualPublisher<Int, TestError>()
        var log: [String] = []
        let recorder = Recorder<Int>(initialDemand: .max(2), demandPerValue: { $0 == 1 ? .max(1) : .none })
        recorder.onSubscribe = { _ in log.append("downstream subscribed") }
        recorder.onValue = { log.append("downstream got \($0)") }
        upstream.handleEvents(
            receiveSubscription: { _ in log.append("subscription") },
            receiveOutput: { log.append("output \($0)") },
            receiveCompletion: { log.append("completion \($0)") },
            receiveCancel: { log.append("cancel") },
            receiveRequest: { log.append("request \($0)") }
        ).subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        upstream.send(completion: .finished)

        XCTAssertEqual(log, [
            "subscription", "downstream subscribed", "request \(Subscribers.Demand.max(2))",
            "output 1", "downstream got 1", "request \(Subscribers.Demand.max(1))",
            "output 2", "downstream got 2",
            "completion finished",
        ])
        XCTAssertEqual(upstream.subscription?.requested, [.max(2)])
        XCTAssertEqual(recorder.completions, [.finished])
    }

    func testHandleEventsCancel() {
        let upstream = ManualPublisher<Int, TestError>()
        var cancels = 0
        let recorder = Recorder<Int>()
        upstream.handleEvents(receiveCancel: { cancels += 1 }).subscribe(recorder)
        recorder.cancel()
        recorder.cancel()
        XCTAssertEqual(cancels, 1)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(upstream.send(1), .none)
        XCTAssertEqual(recorder.values, [])
    }

    func testHandleEventsWithNoClosuresIsTransparent() {
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .max(2))
        (1...3).publisher.handleEvents().subscribe(recorder)
        XCTAssertEqual(recorder.values, [1, 2])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .value(3), .completion(.finished)])
    }

    func testHandleEventsNoCancelAfterCompletion() {
        let upstream = ManualPublisher<Int, TestError>()
        var cancels = 0
        let recorder = Recorder<Int>()
        upstream.handleEvents(receiveCancel: { cancels += 1 }).subscribe(recorder)
        upstream.send(completion: .failure(.failed))
        recorder.cancel()
        XCTAssertEqual(cancels, 0)
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
    }

    // MARK: print

    func testPrintWritesOneLinePerEvent() {
        let upstream = ManualPublisher<Int, TestError>()
        let lines = Lines()
        let recorder = Recorder<Int>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        upstream.print("tag", to: lines).subscribe(recorder)
        upstream.send(5)
        upstream.send(completion: .failure(.failed))
        XCTAssertEqual(lines.lines.count, 5)
        XCTAssertTrue(lines.lines[0].hasPrefix("tag: receive subscription: ("))
        XCTAssertEqual(Array(lines.lines.dropFirst()), [
            "tag: request max: (1)",
            "tag: receive value: (5)",
            "tag: request max: (1) (synchronous)",
            "tag: receive error: (failed)",
        ])
        XCTAssertEqual(recorder.values, [5])
    }

    func testPrintWithoutPrefixAndCancel() {
        let lines = Lines()
        let subject = PassthroughSubject<String, Never>()
        let cancellable = subject.print(to: lines).sink { _ in }
        subject.send("hi")
        cancellable.cancel()
        XCTAssertEqual(Array(lines.lines.dropFirst()), [
            "request unlimited",
            "receive value: (hi)",
            "receive cancel",
        ])
    }

    func testPrintFinished() {
        let lines = Lines()
        _ = Just(1).print(">", to: lines).sink { _ in }
        XCTAssertEqual(lines.lines.last, ">: receive finished")
    }

    // MARK: breakpoint

    func testBreakpointRunsChecksAndPassesEventsThrough() {
        var checked: [String] = []
        let recorder = Recorder<Int>()
        Fail<Int, TestError>(error: .failed).breakpoint(
            receiveSubscription: { _ in checked.append("subscription"); return true },
            receiveOutput: { _ in checked.append("output"); return true },
            receiveCompletion: { _ in checked.append("completion"); return true }
        ).subscribe(recorder)
        XCTAssertEqual(checked, ["subscription", "completion"])
        XCTAssertEqual(recorder.events, [.subscription, .completion(.failure(.failed))])

        let onError = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.breakpointOnError().subscribe(onError)
        XCTAssertEqual(onError.values, [1, 2])
    }

    // MARK: assertNoFailure

    func testAssertNoFailurePassesValuesAndFinished() {
        let recorder = RecordingSubscriber<Int, Never>()
        [1, 2].publisher.setFailureType(to: TestError.self).assertNoFailure("never").subscribe(recorder)
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    // MARK: encode / decode

    func testEncodeThenDecodeRoundTrip() {
        let items = [Item(id: 1, name: "one"), Item(id: 2, name: "two")]
        let recorder = RecordingSubscriber<Item, Error>()
        items.publisher
            .encode(encoder: JSONEncoder())
            .decode(type: Item.self, decoder: JSONDecoder())
            .subscribe(recorder)
        XCTAssertEqual(recorder.values, items)
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertNil(recorder.completions.first.flatMap(failedWith))
    }

    func testEncodeProducesJSON() throws {
        let recorder = RecordingSubscriber<Data, Error>()
        Just(Item(id: 3, name: "x")).encode(encoder: JSONEncoder()).subscribe(recorder)
        let data = try XCTUnwrap(recorder.values.first)
        let decoded = try JSONDecoder().decode(Item.self, from: data)
        XCTAssertEqual(decoded, Item(id: 3, name: "x"))
    }

    func testDecodeFailureCancelsUpstream() {
        let upstream = ManualPublisher<Data, TestError>()
        let recorder = RecordingSubscriber<Item, Error>()
        upstream.decode(type: Item.self, decoder: JSONDecoder()).subscribe(recorder)
        upstream.send(Data("not json".utf8))
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
        XCTAssertEqual(recorder.values, [])
        XCTAssertEqual(recorder.completions.count, 1)
        XCTAssertTrue(recorder.completions.first.flatMap(failedWith) is DecodingError)
    }

    func testPropertyListCoders() {
        let recorder = RecordingSubscriber<Item, Error>()
        Just(Item(id: 4, name: "plist"))
            .encode(encoder: PropertyListEncoder())
            .decode(type: Item.self, decoder: PropertyListDecoder())
            .subscribe(recorder)
        XCTAssertEqual(recorder.values, [Item(id: 4, name: "plist")])
    }

    func testCustomTopLevelCoder() {
        struct Describer: TopLevelEncoder {
            func encode<T: Encodable>(_ value: T) throws -> String { "\(value)" }
        }
        let recorder = RecordingSubscriber<String, Error>()
        Just(7).encode(encoder: Describer()).subscribe(recorder)
        XCTAssertEqual(recorder.values, ["7"])
    }
}
