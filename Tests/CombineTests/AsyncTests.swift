// Tests of AsyncPublisher and AsyncThrowingPublisher: reading publishers with `for await`.
import Combine
import Foundation
import XCTest

final class AsyncPublisherTests: XCTestCase {
    func testIteratesASequence() async {
        var received: [Int] = []
        for await value in [1, 2, 3].publisher.values { received.append(value) }
        XCTAssertEqual(received, [1, 2, 3])
    }

    func testEmptyPublisherEndsAtOnce() async {
        var iterator = Empty<Int, Never>().values.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertNil(first)
        XCTAssertNil(second)
    }

    func testRequestsOneValueAtATime() async {
        let upstream = ManualPublisher<Int, Never>()
        var iterator = upstream.values.makeAsyncIterator()
        XCTAssertEqual(upstream.subscription?.requested, [])

        let task = Task { await iterator.next() }
        await waitUntil { upstream.subscription?.requested == [.max(1)] }
        upstream.send(7)
        let value = await task.value
        XCTAssertEqual(value, 7)
        XCTAssertEqual(upstream.subscription?.requested, [.max(1)])
    }

    func testTaskCancellationEndsIterationAndCancelsSubscription() async {
        let upstream = ManualPublisher<Int, Never>()
        // Subscribe on this thread: ManualPublisher isn't safe to subscribe to while it's being polled.
        let iterator = upstream.values.makeAsyncIterator()
        let task = Task { () -> [Int] in
            var iterator = iterator
            var received: [Int] = []
            while let value = await iterator.next() { received.append(value) }
            return received
        }
        await waitUntil { upstream.subscription?.requested.count == 1 }
        upstream.send(1)
        await waitUntil { upstream.subscription?.requested.count == 2 }
        task.cancel()
        let received = await task.value
        XCTAssertEqual(received, [1])
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testDroppingTheIteratorCancelsTheSubscription() {
        let upstream = ManualPublisher<Int, Never>()
        do {
            let iterator = upstream.values.makeAsyncIterator()
            _ = iterator
        }
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testSubjectValuesArriveInOrder() async {
        let subject = CurrentValueSubject<Int, Never>(0)
        let task = Task { () -> [Int] in
            var received: [Int] = []
            for await value in subject.values {
                received.append(value)
                if value < 3 { subject.send(value + 1) } else { subject.send(completion: .finished) }
            }
            return received
        }
        let received = await task.value
        XCTAssertEqual(received, [0, 1, 2, 3])
    }
}

final class AsyncThrowingPublisherTests: XCTestCase {
    func testThrowsTheFailureOnceThenEnds() async {
        let publisher = [1, 2].publisher.setFailureTypeForAsyncTest().append(Fail(error: TestError.failed))
        var iterator = publisher.values.makeAsyncIterator()
        var received: [Int] = []
        do {
            while let value = try await iterator.next() { received.append(value) }
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? TestError, .failed)
        }
        XCTAssertEqual(received, [1, 2])
        let after = try? await iterator.next()
        XCTAssertNil(after ?? nil)
    }

    func testFinishesNormally() async throws {
        var received: [Int] = []
        for try await value in Just(5).setFailureTypeForAsyncTest().values { received.append(value) }
        XCTAssertEqual(received, [5])
    }

    func testCancellationReturnsNil() async throws {
        let upstream = ManualPublisher<Int, TestError>()
        let iterator = upstream.values.makeAsyncIterator()
        let task = Task { () throws -> Int? in
            var iterator = iterator
            return try await iterator.next()
        }
        await waitUntil { upstream.subscription?.requested.count == 1 }
        task.cancel()
        let value = try await task.value
        XCTAssertNil(value)
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }
}

/// Polls `condition` until it holds, failing after about two seconds.
private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    for _ in 0..<2000 {
        if condition() { return }
        try? await Task.sleep(nanoseconds: 1_000_000)
    }
    XCTFail("condition never held", file: file, line: line)
}

private extension Publisher where Failure == Never {
    func setFailureTypeForAsyncTest() -> AnyPublisher<Output, TestError> {
        Publishers.SetFailureType<Self, TestError>(upstream: self).eraseToAnyPublisher()
    }
}
