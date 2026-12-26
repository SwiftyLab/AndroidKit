// Runtime tests for the associated-object side table: policies, removal, access in the owner's deinit, and that
// a dead object's values never reach a new object at the same address.
@testable import ObjectiveC
import XCTest

private final class Owner: Sendable {}
private final class Payload: NSObject, NSCopying {
    var value: Int
    init(_ value: Int) { self.value = value }
    func copy(with zone: NSZone? = nil) -> Any { Payload(value) }
}

private enum Keys {
    nonisolated(unsafe) static var first: UInt8 = 0
    nonisolated(unsafe) static var second: UInt8 = 0
    nonisolated(unsafe) static var other: UInt8 = 0
}

/// Reads its associated value, and clears another, in its own deinit.
private final class DeinitReader {
    let onDeinit: (Any?, Any?) -> Void
    init(onDeinit: @escaping (Any?, Any?) -> Void) {
        self.onDeinit = onDeinit
        objc_setAssociatedObject(self, &Keys.first, "value", .OBJC_ASSOCIATION_RETAIN)
        objc_setAssociatedObject(self, &Keys.second, Payload(1), .OBJC_ASSOCIATION_RETAIN)
    }
    deinit {
        let value = objc_getAssociatedObject(self, &Keys.first)
        objc_setAssociatedObject(self, &Keys.second, nil, .OBJC_ASSOCIATION_RETAIN)
        onDeinit(value, objc_getAssociatedObject(self, &Keys.second))
    }
}

/// A value whose deinit uses the associated-object table.
private final class ReentrantValue {
    deinit { _ = objc_getAssociatedObject(Owner(), &Keys.other) }
}

final class AssociatedObjectTests: XCTestCase {
    func testSetGetAndReplace() {
        let owner = Owner()
        objc_setAssociatedObject(owner, &Keys.first, "one", .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        objc_setAssociatedObject(owner, &Keys.second, 2, .OBJC_ASSOCIATION_RETAIN)
        XCTAssertEqual(objc_getAssociatedObject(owner, &Keys.first) as? String, "one")
        XCTAssertEqual(objc_getAssociatedObject(owner, &Keys.second) as? Int, 2)
        XCTAssertNil(objc_getAssociatedObject(Owner(), &Keys.first))

        objc_setAssociatedObject(owner, &Keys.first, "uno", .OBJC_ASSOCIATION_RETAIN)
        XCTAssertEqual(objc_getAssociatedObject(owner, &Keys.first) as? String, "uno")
        objc_setAssociatedObject(owner, &Keys.first, nil, .OBJC_ASSOCIATION_RETAIN)
        XCTAssertNil(objc_getAssociatedObject(owner, &Keys.first))
        XCTAssertEqual(objc_getAssociatedObject(owner, &Keys.second) as? Int, 2)

        objc_removeAssociatedObjects(owner)
        XCTAssertNil(objc_getAssociatedObject(owner, &Keys.second))
    }

    func testPolicies() {
        let owner = Owner()
        let payload = Payload(1)
        objc_setAssociatedObject(owner, &Keys.first, payload, .OBJC_ASSOCIATION_COPY)
        let copied = objc_getAssociatedObject(owner, &Keys.first) as? Payload
        XCTAssertEqual(copied?.value, 1)
        XCTAssertFalse(copied === payload)

        objc_setAssociatedObject(owner, &Keys.second, payload, .OBJC_ASSOCIATION_RETAIN)
        XCTAssertTrue(objc_getAssociatedObject(owner, &Keys.second) as? Payload === payload)

        // Assigned objects aren't retained.
        weak var weakAssigned: Payload?
        do {
            let assigned = Payload(2)
            weakAssigned = assigned
            objc_setAssociatedObject(owner, &Keys.second, assigned, .OBJC_ASSOCIATION_ASSIGN)
            XCTAssertTrue(objc_getAssociatedObject(owner, &Keys.second) as? Payload === assigned)
        }
        XCTAssertNil(weakAssigned)
        XCTAssertNil(objc_getAssociatedObject(owner, &Keys.second))
    }

    func testValuesAreNotAttachedToValueTypes() {
        objc_setAssociatedObject(5, &Keys.first, "five", .OBJC_ASSOCIATION_RETAIN)
        XCTAssertNil(objc_getAssociatedObject(5, &Keys.first))
    }

    func testRetainedValuesOutliveTheirOwnerOnlyUntilPruned() {
        weak var weakPayload: Payload?
        do {
            let owner = Owner()
            let payload = Payload(3)
            weakPayload = payload
            objc_setAssociatedObject(owner, &Keys.first, payload, .OBJC_ASSOCIATION_RETAIN)
        }
        AssociatedObjects.shared.prune()
        XCTAssertNil(weakPayload)
    }

    func testDeadOwnersValuesDontReachANewObjectAtTheSameAddress() {
        var oldID: ObjectIdentifier?
        do {
            let owner = Owner()
            oldID = ObjectIdentifier(owner)
            objc_setAssociatedObject(owner, &Keys.first, "stale", .OBJC_ASSOCIATION_RETAIN)
        }
        // Allocate until the allocator hands out the dead owner's address again (it usually does at once).
        var reused = false
        var keep: [Owner] = []
        for _ in 0..<10_000 {
            let candidate = Owner()
            if ObjectIdentifier(candidate) == oldID {
                XCTAssertNil(objc_getAssociatedObject(candidate, &Keys.first))
                reused = true
                break
            }
            keep.append(candidate)
        }
        if !reused { print("AssociatedObjectTests: the address wasn't reused; nothing to check") }
    }

    func testValuesCanBeReadAndClearedInTheOwnersDeinit() {
        var seen: (Any?, Any?) = ("unset", "unset")
        weak var weakPayload: Payload?
        do {
            let reader = DeinitReader { seen = ($0, $1) }
            weakPayload = objc_getAssociatedObject(reader, &Keys.second) as? Payload
        }
        XCTAssertEqual(seen.0 as? String, "value")
        XCTAssertNil(seen.1)
        XCTAssertNil(weakPayload)
    }

    func testReleasingADeadOwnersValuesMayUseTheTable() {
        // Values whose deinit reads the table, left on owners that die, then reached through new objects
        // (which may get the same address): releasing them must not happen inside the table's lock.
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            for _ in 0..<2_000 {
                do {
                    let owner = NSObject()
                    objc_setAssociatedObject(owner, &Keys.other, ReentrantValue(), .OBJC_ASSOCIATION_RETAIN)
                }
                _ = objc_getAssociatedObject(NSObject(), &Keys.other)
                objc_setAssociatedObject(NSObject(), &Keys.other, nil, .OBJC_ASSOCIATION_RETAIN)
            }
            done.signal()
        }
        XCTAssertEqual(done.wait(timeout: .now() + 20), .success, "deadlocked releasing a dead owner's values")
        AssociatedObjects.shared.prune()
    }

    func testThreadSafety() {
        let owners = (0..<16).map { _ in Owner() }
        DispatchQueue.concurrentPerform(iterations: 2_000) { index in
            let owner = owners[index % owners.count]
            objc_setAssociatedObject(owner, &Keys.first, index, .OBJC_ASSOCIATION_RETAIN)
            _ = objc_getAssociatedObject(owner, &Keys.first)
            if index % 7 == 0 { objc_removeAssociatedObjects(owner) }
            // Short-lived owners exercise pruning.
            objc_setAssociatedObject(Owner(), &Keys.second, index, .OBJC_ASSOCIATION_RETAIN)
        }
        AssociatedObjects.shared.prune()
        XCTAssertLessThanOrEqual(AssociatedObjects.shared.count, owners.count)
    }
}
