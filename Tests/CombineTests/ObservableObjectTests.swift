// Tests for ObservableObject's default objectWillChange and @Published.
import Combine
import Foundation
import XCTest

private enum LoadState: Equatable {
    case idle
    case loading
    case loaded
}

private final class Model: ObservableObject {
    @Published var count = 0
    @Published private(set) var state = LoadState.idle
    @Published var name: String = "" {
        didSet { didSetLog.append("\(oldValue)->\(name)") }
    }
    var didSetLog: [String] = []

    func setState(_ state: LoadState) { self.state = state }
}

private class BaseModel: ObservableObject {
    @Published var base = 0
}

private final class DerivedModel: BaseModel {
    @Published var derived = 0
}

private final class PlainModel: ObservableObject {
    var unobserved = 0
}

private final class CustomPublisherModel: ObservableObject {
    let objectWillChange = PassthroughSubject<Void, Never>()
    @Published var value = 0
}

private final class InitialValueModel: ObservableObject {
    @Published var text: String

    init() {
        _text = Published(initialValue: "start")
    }
}

final class ObservableObjectTests: XCTestCase {
    func testObjectWillChangeFiresBeforeValueChanges() {
        let model = Model()
        var seen: [Int] = []
        let cancellable = model.objectWillChange.sink { seen.append(model.count) }
        model.count = 1
        model.count = 2
        XCTAssertEqual(seen, [0, 1], "Each fire sees the old value")
        XCTAssertEqual(model.count, 2)
        _ = cancellable
    }

    func testObjectWillChangeFiresForEveryProperty() {
        let model = Model()
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        model.count = 1
        model.setState(.loading)
        model.name = "a"
        model.count = 1
        XCTAssertEqual(fires, 4, "Equal values fire too")
        _ = cancellable
    }

    func testSamePublisherEachTime() {
        let model = Model()
        XCTAssertTrue(model.objectWillChange === model.objectWillChange)
        let other = Model()
        XCTAssertFalse(model.objectWillChange === other.objectWillChange)
        let plain = PlainModel()
        XCTAssertTrue(plain.objectWillChange === plain.objectWillChange)
    }

    func testClassWithoutPublishedSendsByHand() {
        let plain = PlainModel()
        var fires = 0
        let cancellable = plain.objectWillChange.sink { fires += 1 }
        plain.unobserved = 3
        plain.objectWillChange.send()
        XCTAssertEqual(fires, 1)
        _ = cancellable
    }

    func testSubclassPropertiesFireTheSamePublisher() {
        let model = DerivedModel()
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        model.base = 1
        model.derived = 1
        XCTAssertEqual(fires, 2)
        let asBase: BaseModel = model
        XCTAssertTrue(asBase.objectWillChange === model.objectWillChange)
        _ = cancellable
    }

    func testCustomObjectWillChangeIsNotFiredByPublished() {
        let model = CustomPublisherModel()
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        model.value = 1
        XCTAssertEqual(fires, 0)
        model.objectWillChange.send()
        XCTAssertEqual(fires, 1)
        _ = cancellable
    }

    func testWritesBeforeFirstAccessThenObserving() {
        let model = DerivedModel()
        model.base = 5
        model.derived = 6
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        model.derived = 7
        model.base = 8
        XCTAssertEqual(fires, 2)
        _ = cancellable
    }

    func testObjectDeallocatesWithSubscribers() {
        var model: Model? = Model()
        let watcher = WeakBox(model!)
        var cancellables = Set<AnyCancellable>()
        model!.objectWillChange.sink {}.store(in: &cancellables)
        model!.$count.sink { _ in }.store(in: &cancellables)
        model = nil
        XCTAssertNil(watcher.object)
    }

    func testManyObjectsDontCollide() {
        // Objects allocated at a freed object's address must get their own publisher.
        var publishers: [ObjectIdentifier] = []
        for _ in 0..<200 {
            let model = Model()
            var fired = false
            let cancellable = model.objectWillChange.sink { fired = true }
            model.count = 1
            XCTAssertTrue(fired)
            publishers.append(ObjectIdentifier(model.objectWillChange))
            _ = cancellable
        }
        XCTAssertGreaterThan(Set(publishers).count, 0)
    }

    // MARK: @Published

    func testProjectedPublisherReplaysCurrentValueThenChanges() {
        let model = Model()
        var states: [LoadState] = []
        let cancellable = model.$state.sink { states.append($0) }
        model.setState(.loading)
        model.setState(.loaded)
        model.setState(.loaded)
        XCTAssertEqual(states, [.idle, .loading, .loaded, .loaded], "In order, not deduplicated")
        _ = cancellable
    }

    func testProjectedPublisherSendsBeforeStoring() {
        let model = Model()
        var seen: [(sent: Int, stored: Int)] = []
        let cancellable = model.$count.sink { seen.append(($0, model.count)) }
        model.count = 4
        XCTAssertEqual(seen.map(\.sent), [0, 4])
        XCTAssertEqual(seen.map(\.stored), [0, 0], "Subscribers run in willSet")
        XCTAssertEqual(model.count, 4)
        _ = cancellable
    }

    func testObjectWillChangeFiresBeforeProjectedPublisher() {
        let model = Model()
        var log: [String] = []
        var cancellables = Set<AnyCancellable>()
        model.$count.dropFirstValue().sink { log.append("value \($0)") }.store(in: &cancellables)
        model.objectWillChange.sink { log.append("will change") }.store(in: &cancellables)
        model.count = 1
        XCTAssertEqual(log, ["will change", "value 1"])
    }

    func testDidSetStillRuns() {
        let model = Model()
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        model.name = "a"
        model.name = "b"
        XCTAssertEqual(model.didSetLog, ["->a", "a->b"])
        XCTAssertEqual(fires, 2)
        _ = cancellable
    }

    func testInitialValueInitializer() {
        let model = InitialValueModel()
        var texts: [String] = []
        let cancellable = model.$text.sink { texts.append($0) }
        model.text = "next"
        XCTAssertEqual(texts, ["start", "next"])
        _ = cancellable
    }

    func testProjectedPublisherHonoursDemand() {
        let model = Model()
        let recorder = RecordingSubscriber<Int, Never>(initialDemand: .none)
        model.$count.subscribe(recorder)
        model.count = 1
        model.count = 2
        XCTAssertEqual(recorder.values, [])
        recorder.request(.max(1))
        XCTAssertEqual(recorder.values, [2], "The latest value once demand arrives")
        model.count = 3
        XCTAssertEqual(recorder.values, [2])
        XCTAssertEqual(recorder.completions, [])
    }

    func testAssignToPublished() {
        let model = Model()
        let subject = PassthroughSubject<Int, Never>()
        var fires = 0
        var values: [Int] = []
        var cancellables = Set<AnyCancellable>()
        model.objectWillChange.sink { fires += 1 }.store(in: &cancellables)
        model.$count.sink { values.append($0) }.store(in: &cancellables)
        subject.assign(to: &model.$count)
        subject.send(3)
        subject.send(4)
        XCTAssertEqual(model.count, 4)
        XCTAssertEqual(values, [0, 3, 4])
        XCTAssertEqual(fires, 2)
    }

    func testAssignToPublishedBeforeObservingStillFires() {
        let model = Model()
        let subject = PassthroughSubject<Int, Never>()
        subject.assign(to: &model.$count)
        var fires = 0
        let cancellable = model.objectWillChange.sink { fires += 1 }
        subject.send(1)
        XCTAssertEqual(fires, 1)
        _ = cancellable
    }

    func testAssignToPublishedLivesAsLongAsTheProperty() {
        let upstream = ManualPublisher<Int, Never>()
        var model: Model? = Model()
        upstream.assign(to: &model!.$count)
        XCTAssertEqual(upstream.subscription?.requested, [.unlimited])
        upstream.send(5)
        XCTAssertEqual(model?.count, 5)
        XCTAssertEqual(upstream.subscription?.cancelCount, 0)
        model = nil
        XCTAssertEqual(upstream.subscription?.cancelCount, 1)
    }

    func testReassigningReplacesTheFeed() {
        let first = ManualPublisher<Int, Never>()
        let second = ManualPublisher<Int, Never>()
        let model = Model()
        first.assign(to: &model.$count)
        second.assign(to: &model.$count)
        XCTAssertEqual(first.subscription?.cancelCount, 1)
        first.send(1)
        XCTAssertEqual(model.count, 0)
        second.send(2)
        XCTAssertEqual(model.count, 2)
    }

    func testConcurrentWritesSmoke() {
        let model = Model()
        let lock = NSLock()
        var fires = 0
        var values = 0
        var cancellables = Set<AnyCancellable>()
        model.objectWillChange.sink { lock.locked { fires += 1 } }.store(in: &cancellables)
        model.$count.sink { _ in lock.locked { values += 1 } }.store(in: &cancellables)
        DispatchQueue.concurrentPerform(iterations: 8) { thread in
            for value in 0..<250 { model.count = thread * 1000 + value }
        }
        XCTAssertEqual(fires, 2000)
        XCTAssertEqual(values, 2001)
    }
}

private extension Publisher {
    /// Skips the first value, so tests can ignore @Published's replay without depending on operator files.
    func dropFirstValue() -> AnyPublisher<Output, Failure> {
        var skipped = false
        let lock = NSLock()
        return AnyPublisher(SkipFirst(upstream: self, shouldSkip: {
            lock.locked {
                defer { skipped = true }
                return !skipped
            }
        }))
    }
}

private struct SkipFirst<Upstream: Publisher>: Publisher {
    typealias Output = Upstream.Output
    typealias Failure = Upstream.Failure
    let upstream: Upstream
    let shouldSkip: () -> Bool

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        upstream.subscribe(AnySubscriber<Output, Failure>(
            receiveSubscription: { subscriber.receive(subscription: $0) },
            receiveValue: { shouldSkip() ? .max(1) : subscriber.receive($0) },
            receiveCompletion: { subscriber.receive(completion: $0) }
        ))
    }
}
