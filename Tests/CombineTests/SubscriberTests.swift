// Tests for Subscribers.Sink, Subscribers.Assign, AnySubscriber and AnyPublisher.
import Combine
import Foundation
import XCTest

final class SubscriberTests: XCTestCase {
    private final class Target {
        var value = 0
        var text = ""
    }

    // MARK: Sink

    func testSinkRequestsUnlimitedAndReceivesValuesAndCompletion() {
        let publisher = ManualPublisher<Int, TestError>()
        var values: [Int] = []
        var completions: [Subscribers.Completion<TestError>] = []
        let cancellable = publisher.sink(receiveCompletion: { completions.append($0) }, receiveValue: { values.append($0) })
        XCTAssertEqual(publisher.subscription?.requested, [.unlimited])
        XCTAssertEqual(publisher.send(1), .none)
        publisher.send(2)
        publisher.send(completion: .failure(.failed))
        publisher.send(3)
        publisher.send(completion: .finished)
        XCTAssertEqual(values, [1, 2])
        XCTAssertEqual(completions, [.failure(.failed)])
        _ = cancellable
    }

    func testSinkReceiveValueOnlyForNever() {
        var values: [String] = []
        let cancellable = ["a", "b"].publisher.sink { values.append($0) }
        XCTAssertEqual(values, ["a", "b"])
        _ = cancellable
    }

    func testSinkCancelStopsValuesAndCancelsUpstreamOnce() {
        let publisher = ManualPublisher<Int, Never>()
        var values: [Int] = []
        let cancellable = publisher.sink { values.append($0) }
        publisher.send(1)
        cancellable.cancel()
        cancellable.cancel()
        publisher.send(2)
        XCTAssertEqual(values, [1])
        XCTAssertEqual(publisher.subscription?.cancelCount, 1)
    }

    func testSinkDeallocationCancelsUpstream() {
        let publisher = ManualPublisher<Int, Never>()
        var cancellable: AnyCancellable? = publisher.sink { _ in }
        XCTAssertNotNil(cancellable)
        cancellable = nil
        XCTAssertEqual(publisher.subscription?.cancelCount, 1)
    }

    func testSinkRejectsSecondSubscription() {
        let sink = Subscribers.Sink<Int, Never>(receiveCompletion: { _ in }, receiveValue: { _ in })
        let first = ManualPublisher<Int, Never>.ManualSubscription()
        let second = ManualPublisher<Int, Never>.ManualSubscription()
        sink.receive(subscription: first)
        sink.receive(subscription: second)
        XCTAssertEqual(first.requested, [.unlimited])
        XCTAssertEqual(second.cancelCount, 1)
        XCTAssertEqual(second.requested, [])
    }

    func testSinkIgnoresValuesBeforeSubscription() {
        var values: [Int] = []
        let sink = Subscribers.Sink<Int, Never>(receiveCompletion: { _ in }, receiveValue: { values.append($0) })
        XCTAssertEqual(sink.receive(1), .none)
        XCTAssertEqual(values, [])
    }

    func testSinkReleasesClosuresOnCompletionAndCancel() {
        final class Captured {}
        for cancelInstead in [false, true] {
            let publisher = ManualPublisher<Int, Never>()
            var captured: Captured? = Captured()
            let watcher = WeakBox(captured!)
            let cancellable = publisher.sink { [captured] _ in _ = captured }
            captured = nil
            XCTAssertNotNil(watcher.object)
            if cancelInstead { cancellable.cancel() } else { publisher.send(completion: .finished) }
            XCTAssertNil(watcher.object, cancelInstead ? "cancel" : "completion")
        }
    }

    func testSinkCancelFromInsideReceiveValue() {
        let subject = PassthroughSubject<Int, Never>()
        var values: [Int] = []
        var cancellable: AnyCancellable?
        cancellable = subject.sink { value in
            values.append(value)
            cancellable?.cancel()
        }
        subject.send(1)
        subject.send(2)
        XCTAssertEqual(values, [1])
    }

    // MARK: Assign

    func testAssignWritesValues() {
        let target = Target()
        let subject = PassthroughSubject<Int, Never>()
        let cancellable = subject.assign(to: \.value, on: target)
        subject.send(4)
        XCTAssertEqual(target.value, 4)
        subject.send(9)
        XCTAssertEqual(target.value, 9)
        cancellable.cancel()
        subject.send(1)
        XCTAssertEqual(target.value, 9)
    }

    func testAssignRequestsUnlimitedAndReleasesObject() {
        let publisher = ManualPublisher<String, Never>()
        var target: Target? = Target()
        let watcher = WeakBox(target!)
        let assign = Subscribers.Assign(object: target!, keyPath: \Target.text)
        target = nil
        publisher.subscribe(assign)
        XCTAssertEqual(publisher.subscription?.requested, [.unlimited])
        publisher.send("hi")
        XCTAssertEqual(watcher.object?.text, "hi")
        XCTAssertNotNil(assign.object)
        publisher.send(completion: .finished)
        XCTAssertNil(assign.object)
        XCTAssertNil(watcher.object)
    }

    func testAssignCancelReleasesObjectAndCancelsUpstream() {
        let publisher = ManualPublisher<Int, Never>()
        var target: Target? = Target()
        let watcher = WeakBox(target!)
        let cancellable = publisher.assign(to: \.value, on: target!)
        target = nil
        cancellable.cancel()
        XCTAssertNil(watcher.object)
        XCTAssertEqual(publisher.subscription?.cancelCount, 1)
    }

    // MARK: AnySubscriber

    func testAnySubscriberForwardsAndKeepsIdentifier() {
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1), demandPerValue: { _ in .max(2) })
        let erased = AnySubscriber(recorder)
        XCTAssertEqual(erased.combineIdentifier, recorder.combineIdentifier)
        XCTAssertEqual(AnySubscriber(erased).combineIdentifier, recorder.combineIdentifier)
        let subscription = ManualPublisher<Int, TestError>.ManualSubscription()
        erased.receive(subscription: subscription)
        XCTAssertEqual(erased.receive(5), .max(2))
        erased.receive(completion: .failure(.failed))
        XCTAssertEqual(recorder.events, [.subscription, .value(5), .completion(.failure(.failed))])
        XCTAssertEqual(subscription.requested, [.max(1)])
    }

    func testAnySubscriberFromClosures() {
        var log: [String] = []
        let subscriber = AnySubscriber<Int, Never>(
            receiveSubscription: { _ in log.append("subscription") },
            receiveValue: { log.append("value \($0)"); return .max(1) },
            receiveCompletion: { _ in log.append("completion") }
        )
        subscriber.receive(subscription: Subscriptions.empty)
        XCTAssertEqual(subscriber.receive(3), .max(1))
        subscriber.receive(completion: .finished)
        XCTAssertEqual(log, ["subscription", "value 3", "completion"])
        XCTAssertNotEqual(subscriber.combineIdentifier, AnySubscriber<Int, Never>().combineIdentifier)
        XCTAssertEqual(AnySubscriber<Int, Never>().receive(1), .none)
    }

    func testAnySubscriberFromSubject() {
        let subject = PassthroughSubject<Int, Never>()
        let recorder = RecordingSubscriber<Int, Never>()
        subject.subscribe(recorder)
        let subscriber = AnySubscriber(subject)
        let upstream = ManualPublisher<Int, Never>.ManualSubscription()
        subscriber.receive(subscription: upstream)
        XCTAssertEqual(upstream.requested, [.unlimited])
        XCTAssertEqual(subscriber.receive(8), .none)
        subscriber.receive(completion: .finished)
        XCTAssertEqual(recorder.events, [.subscription, .value(8), .completion(.finished)])
    }

    // MARK: AnyPublisher

    func testAnyPublisherForwards() {
        let subject = PassthroughSubject<Int, TestError>()
        let erased = subject.eraseToAnyPublisher()
        let twice = erased.eraseToAnyPublisher()
        let recorder = RecordingSubscriber<Int, TestError>()
        twice.subscribe(recorder)
        subject.send(1)
        subject.send(completion: .failure(.other))
        XCTAssertEqual(recorder.events, [.subscription, .value(1), .completion(.failure(.other))])
    }
}
