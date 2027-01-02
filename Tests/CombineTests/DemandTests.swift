// lint-allow: description: Demand's description is the form iOS prints.
// Tests for Subscribers.Demand arithmetic, comparison and coding, and Subscribers.Completion.
import Combine
import Foundation
import XCTest

final class DemandTests: XCTestCase {
    typealias Demand = Subscribers.Demand

    func testAddition() {
        XCTAssertEqual(Demand.max(3) + .max(2), .max(5))
        XCTAssertEqual(Demand.unlimited + .max(1), .unlimited)
        XCTAssertEqual(Demand.max(1) + .unlimited, .unlimited)
        XCTAssertEqual(Demand.max(Int.max) + .max(1), .unlimited, "Saturates past Int.max")
        XCTAssertEqual(Demand.max(Int.max) + .none, .max(Int.max))
        XCTAssertEqual(Demand.max(3) + 2, .max(5))
        XCTAssertEqual(Demand.max(3) + (-1), .max(2))
        XCTAssertEqual(Demand.max(3) + (-5), .none)
        XCTAssertEqual(Demand.max(Int.max) + 1, .unlimited)
        var demand = Demand.none
        demand += .max(2)
        demand += 3
        XCTAssertEqual(demand, .max(5))
    }

    func testSubtraction() {
        XCTAssertEqual(Demand.max(5) - .max(2), .max(3))
        XCTAssertEqual(Demand.max(3) - .max(5), .none, "Clamped at zero")
        XCTAssertEqual(Demand.unlimited - .max(5), .unlimited)
        XCTAssertEqual(Demand.unlimited - .unlimited, .unlimited)
        XCTAssertEqual(Demand.max(3) - .unlimited, .none)
        XCTAssertEqual(Demand.max(3) - 1, .max(2))
        XCTAssertEqual(Demand.max(3) - 4, .none)
        XCTAssertEqual(Demand.max(3) - (-2), .max(5))
        XCTAssertEqual(Demand.unlimited - 1, .unlimited)
        var demand = Demand.max(4)
        demand -= 1
        demand -= .max(1)
        XCTAssertEqual(demand, .max(2))
    }

    func testMultiplication() {
        XCTAssertEqual(Demand.max(3) * 2, .max(6))
        XCTAssertEqual(Demand.max(3) * 0, .none)
        XCTAssertEqual(Demand.max(Int.max) * 2, .unlimited)
        XCTAssertEqual(Demand.max(Int.max / 2 + 1) * 2, .unlimited)
        XCTAssertEqual(Demand.unlimited * 3, .unlimited)
        var demand = Demand.max(2)
        demand *= 5
        XCTAssertEqual(demand, .max(10))
    }

    func testComparison() {
        XCTAssertTrue(Demand.unlimited > .max(Int.max))
        XCTAssertTrue(Demand.none < .max(1))
        XCTAssertEqual(Demand.max(0), .none)
        XCTAssertTrue(Demand.max(2) == 2)
        XCTAssertTrue(2 == Demand.max(2))
        XCTAssertTrue(Demand.unlimited != Int.max)
        XCTAssertFalse(Demand.unlimited == Int.max)
        XCTAssertTrue(Demand.unlimited > Int.max)
        XCTAssertTrue(Demand.unlimited >= 0)
        XCTAssertFalse(Demand.unlimited < 5)
        XCTAssertTrue(Demand.max(2) < 3)
        XCTAssertTrue(Demand.max(2) <= 2)
        XCTAssertTrue(Demand.max(2) > 1)
        XCTAssertTrue(Demand.max(2) >= 2)
        XCTAssertTrue(1 < Demand.max(2))
        XCTAssertTrue(3 > Demand.max(2))
        XCTAssertTrue(5 < Demand.unlimited)
        XCTAssertTrue(2 <= Demand.max(2))
        XCTAssertTrue(2 >= Demand.max(2))
        XCTAssertTrue(0 != Demand.max(1))
    }

    func testMaxAndDescription() {
        XCTAssertEqual(Demand.max(7).max, 7)
        XCTAssertNil(Demand.unlimited.max)
        XCTAssertEqual(Demand.none.max, 0)
        XCTAssertEqual(Demand.max(7).description, "max(7)")
        XCTAssertEqual(Demand.unlimited.description, "unlimited")
    }

    func testHashable() {
        let set: Set<Demand> = [.max(1), .max(1), .unlimited, .none]
        XCTAssertEqual(set.count, 3)
    }

    func testCodable() throws {
        for demand in [Demand.none, .max(42), .max(Int.max), .unlimited] {
            let data = try JSONEncoder().encode([demand])
            XCTAssertEqual(try JSONDecoder().decode([Demand].self, from: data), [demand])
        }
    }

    func testCompletionEquatableAndCodable() throws {
        struct CodableError: Error, Codable, Equatable { let code: Int }
        typealias Completion = Subscribers.Completion<CodableError>
        XCTAssertEqual(Completion.finished, .finished)
        XCTAssertNotEqual(Completion.finished, .failure(CodableError(code: 1)))
        let completions: [Completion] = [.finished, .failure(CodableError(code: 3))]
        let data = try JSONEncoder().encode(completions)
        XCTAssertEqual(try JSONDecoder().decode([Completion].self, from: data), completions)
    }
}
