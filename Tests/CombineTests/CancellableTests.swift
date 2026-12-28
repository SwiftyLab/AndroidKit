// lint-allow: description: CombineIdentifier's description is its hexadecimal value, as on iOS.
// Tests for AnyCancellable and CombineIdentifier.
import Combine
import Foundation
import XCTest

final class CancellableTests: XCTestCase {
    private final class Counter: Cancellable {
        var count = 0
        func cancel() { count += 1 }
    }

    func testCancelsOnceWhenCancelledThenDeallocated() {
        var count = 0
        var cancellable: AnyCancellable? = AnyCancellable { count += 1 }
        cancellable?.cancel()
        cancellable?.cancel()
        XCTAssertEqual(count, 1)
        cancellable = nil
        XCTAssertEqual(count, 1)
    }

    func testCancelsOnDeinit() {
        var count = 0
        var cancellable: AnyCancellable? = AnyCancellable { count += 1 }
        XCTAssertNotNil(cancellable)
        cancellable = nil
        XCTAssertEqual(count, 1)
    }

    func testWrapsCancellable() {
        let counter = Counter()
        do {
            let cancellable = AnyCancellable(counter)
            _ = cancellable
        }
        XCTAssertEqual(counter.count, 1)
    }

    func testStoreInSetCancelsWhenSetIsEmptied() {
        var count = 0
        var set = Set<AnyCancellable>()
        AnyCancellable { count += 1 }.store(in: &set)
        AnyCancellable { count += 1 }.store(in: &set)
        XCTAssertEqual(set.count, 2)
        XCTAssertEqual(count, 0)
        set.removeAll()
        XCTAssertEqual(count, 2)
    }

    func testStoreInRangeReplaceableCollection() {
        var count = 0
        var array: [AnyCancellable] = []
        let cancellable = AnyCancellable { count += 1 }
        cancellable.store(in: &array)
        cancellable.store(in: &array)
        XCTAssertEqual(array.count, 2)
        array.removeAll()
        XCTAssertEqual(count, 0, "Still held by the local")
        _ = cancellable
    }

    func testHashableByIdentity() {
        let first = AnyCancellable {}
        let second = AnyCancellable {}
        XCTAssertEqual(first, first)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(Set([first, first, second]).count, 2)
    }

    func testCancelFromSeveralThreadsRunsOnce() {
        let lock = NSLock()
        var count = 0
        let cancellable = AnyCancellable { lock.locked { count += 1 } }
        DispatchQueue.concurrentPerform(iterations: 64) { _ in cancellable.cancel() }
        XCTAssertEqual(count, 1)
    }

    func testCombineIdentifiers() {
        let first = CombineIdentifier()
        let second = CombineIdentifier()
        XCTAssertNotEqual(first, second)
        let object = Counter()
        XCTAssertEqual(CombineIdentifier(object), CombineIdentifier(object))
        XCTAssertNotEqual(CombineIdentifier(object), CombineIdentifier(Counter()))
        XCTAssertTrue(first.description.hasPrefix("0x"))
    }

    func testClassesGetIdentifierFromAddress() {
        let subscriber = Subscribers.Sink<Int, Never>(receiveCompletion: { _ in }, receiveValue: { _ in })
        XCTAssertEqual(subscriber.combineIdentifier, CombineIdentifier(subscriber))
    }

    func testIdentifiersUniqueAcrossThreads() {
        let lock = NSLock()
        var ids = Set<CombineIdentifier>()
        DispatchQueue.concurrentPerform(iterations: 1000) { _ in
            let id = CombineIdentifier()
            lock.locked { _ = ids.insert(id) }
        }
        XCTAssertEqual(ids.count, 1000)
    }
}
