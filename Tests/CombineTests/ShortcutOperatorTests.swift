// Tests for the operators Just, Optional.Publisher, Result.Publisher and Publishers.Sequence have of their own, the
// fused Map/Filter/CompactMap chains and the longer merges: the types they return (spelled out, so the file only
// compiles if each overload is there) and the values those publishers send.
import Combine
import Foundation
import XCTest

final class ShortcutOperatorTests: XCTestCase {
    private func events<P: Publisher>(_ publisher: P) -> [String] {
        var out: [String] = []
        let cancellable = publisher.sink(
            receiveCompletion: { completion in
                switch completion {
                case .finished: out.append("finished")
                case .failure(let error): out.append("failure(\(error))")
                }
            },
            receiveValue: { out.append("\($0)") }
        )
        cancellable.cancel()
        return out
    }

    // MARK: Just

    func testJustOperatorsReturnSimplePublishers() {
        let just = Just(3)
        let mapped: Just<String> = just.map { "#\($0)" }
        XCTAssertEqual(mapped.output, "#3")
        let all: Just<Bool> = just.allSatisfy { $0 > 1 }
        XCTAssertEqual(all.output, true)
        let collected: Just<[Int]> = just.collect()
        XCTAssertEqual(collected.output, [3])
        let counted: Just<Int> = just.count()
        XCTAssertEqual(counted.output, 1)
        let contains: Just<Bool> = just.contains(4)
        XCTAssertEqual(contains.output, false)
        let filtered: Optional<Int>.Publisher = just.filter { $0 > 5 }
        XCTAssertNil(filtered.output)
        let compact: Optional<Int>.Publisher = just.compactMap { $0 == 3 ? 30 : nil }
        XCTAssertEqual(compact.output, 30)
        XCTAssertNil(just.dropFirst().output)
        XCTAssertEqual(just.dropFirst(0).output, 3)
        XCTAssertEqual(just.prefix(1).output, 3)
        XCTAssertNil(just.prefix(0).output)
        XCTAssertEqual(just.output(at: 0).output, 3)
        XCTAssertNil(just.output(at: 1).output)
        XCTAssertNil(just.output(in: 1...).output)
        XCTAssertEqual(just.output(in: ...3).output, 3)
        let first: Just<Int> = just.first()
        let smallest: Just<Int> = just.min()
        let unique: Just<Int> = just.removeDuplicates()
        XCTAssertEqual([first.output, smallest.output, unique.output], [3, 3, 3])
        let sum: Result<Int, Never>.Publisher = just.reduce(10, +)
        XCTAssertEqual(try sum.result.get(), 13)
        let typed: Result<Int, TestError>.Publisher = just.setFailureType(to: TestError.self)
        XCTAssertEqual(try typed.result.get(), 3)
        let ignored: Empty<Int, Never> = just.ignoreOutput()
        XCTAssertEqual(events(ignored), ["finished"])
    }

    func testJustTryOperatorsTurnThrowsIntoFailures() {
        let failing: Result<Int, Error>.Publisher = Just(1).tryMap { _ in throw TestError.failed }
        XCTAssertThrowsError(try failing.result.get())
        let fine: Result<Bool, Error>.Publisher = Just(1).tryAllSatisfy { $0 == 1 }
        XCTAssertEqual(try fine.result.get(), true)
    }

    func testJustAppendAndPrependMakeASequence() {
        let appended: Publishers.Sequence<[Int], Never> = Just(1).append(2, 3)
        XCTAssertEqual(appended.sequence, [1, 2, 3])
        let prepended: Publishers.Sequence<[Int], Never> = Just(1).prepend([7, 8])
        XCTAssertEqual(events(prepended), ["7", "8", "1", "finished"])
    }

    // MARK: Optional.Publisher

    func testOptionalPublisherOperators() {
        let some = Optional(4).publisher
        let none = Optional<Int>.none.publisher
        let mapped: Optional<String>.Publisher = some.map { "\($0)" }
        XCTAssertEqual(mapped.output, "4")
        XCTAssertEqual(events(none.collect()), ["[]", "finished"], "Nothing collects into an empty array")
        XCTAssertEqual(events(none.allSatisfy { $0 > 0 }), ["finished"])
        XCTAssertEqual(events(none.contains(1)), ["finished"])
        XCTAssertEqual(events(none.count()), ["finished"])
        XCTAssertEqual(events(none.reduce(5, +)), ["finished"])
        let replaced: Just<Int> = none.replaceEmpty(with: 9)
        XCTAssertEqual(replaced.output, 9)
        XCTAssertEqual(some.filter { $0 > 1 }.output, 4)
        XCTAssertNil(some.drop { $0 > 1 }.output)
        XCTAssertEqual(some.scan(1, +).output, 5)
    }

    // MARK: Result.Publisher

    func testResultPublisherOperators() {
        let success = Result<Int, TestError>.Publisher(2)
        let failure = Result<Int, TestError>.Publisher(TestError.failed)
        let mapped: Result<String, TestError>.Publisher = success.map { "\($0)" }
        XCTAssertEqual(try mapped.result.get(), "2")
        XCTAssertEqual(events(failure.count()), ["failure(failed)"])
        XCTAssertEqual(events(failure.ignoreOutput()), ["finished"])
        let replaced: Result<Int, Never>.Publisher = failure.replaceError(with: 4)
        XCTAssertEqual(events(replaced), ["4", "finished"])
        let remapped: Result<Int, URLError>.Publisher = failure.mapError { _ in URLError(.badURL) }
        XCTAssertThrowsError(try remapped.result.get())
        let tried: Result<Int, Error>.Publisher = success.tryMap { $0 * 3 }
        XCTAssertEqual(try tried.result.get(), 6)
        let never = Result<Int, Never>.Publisher(1).setFailureType(to: TestError.self)
        XCTAssertEqual(try never.result.get(), 1)
    }

    // MARK: Publishers.Sequence

    func testSequenceOperatorsWorkOnTheWholeSequence() {
        let numbers = [1, 2, 3].publisher
        let mapped: Publishers.Sequence<[Int], Never> = numbers.map { $0 * 2 }
        XCTAssertEqual(mapped.sequence, [2, 4, 6])
        let scanned: Publishers.Sequence<[Int], Never> = numbers.scan(0, +)
        XCTAssertEqual(scanned.sequence, [1, 3, 6])
        XCTAssertEqual([1, 1, 2, 1].publisher.removeDuplicates().sequence, [1, 2, 1])
        XCTAssertEqual(numbers.output(in: 1..<3).sequence, [2, 3])
        let missing: Optional<Int>.Publisher = numbers.output(at: 5)
        XCTAssertNil(missing.output)
        XCTAssertEqual(numbers.output(at: 1).output, 2)
        XCTAssertEqual([1, nil, 3].publisher.replaceNil(with: 0).sequence, [1, 0, 3])
        let joined: Publishers.Sequence<[Int], Never> = [1, 2].publisher.prepend(9).append([7])
        XCTAssertEqual(joined.sequence, [9, 1, 2, 7])
        let counted: Just<Int> = numbers.count()
        XCTAssertEqual(counted.output, 3)
        let dropped: Publishers.Sequence<DropFirstSequence<[Int]>, Never> = numbers.dropFirst(2)
        XCTAssertEqual(events(dropped), ["3", "finished"])
        let prefixed: Publishers.Sequence<PrefixSequence<[Int]>, Never> = numbers.prefix(2)
        XCTAssertEqual(Array(prefixed.sequence), [1, 2])
        let first: Optional<Int>.Publisher = numbers.first()
        let last: Optional<Int>.Publisher = numbers.last()
        let largest: Optional<Int>.Publisher = numbers.max()
        XCTAssertEqual([first.output, last.output, largest.output], [1, 3, 3])
        let collected: Result<[Int], Never>.Publisher = numbers.collect()
        XCTAssertEqual(try collected.result.get(), [1, 2, 3])
        let summed: Result<Int, Never>.Publisher = numbers.reduce(0, +)
        XCTAssertEqual(try summed.result.get(), 6)
        let typed: Publishers.Sequence<[Int], TestError> = numbers.setFailureType(to: TestError.self)
        XCTAssertEqual(typed.sequence, [1, 2, 3])
        let failable = [1, 2].publisher.setFailureType(to: TestError.self)
        let failableCount: Result<Int, TestError>.Publisher = failable.count()
        XCTAssertEqual(try failableCount.result.get(), 2)
    }

    // MARK: Fused chains and merges

    func testMapAndFilterChainsFuse() {
        let subject = PassthroughSubject<Int, Never>()
        let twice: Publishers.Map<PassthroughSubject<Int, Never>, String> = subject.map { $0 + 1 }.map { "\($0)" }
        let filtered: Publishers.Filter<PassthroughSubject<Int, Never>> = subject.filter { $0 > 0 }.filter { $0 < 10 }
        let compact: Publishers.CompactMap<PassthroughSubject<Int, Never>, Int> =
            subject.compactMap { $0 > 0 ? $0 : nil }.map { $0 * 2 }
        let tryMapped: Publishers.TryMap<PassthroughSubject<Int, Never>, Int> = subject.tryMap { $0 }.map { $0 + 1 }
        var seen: [String] = []
        let cancellables = [
            twice.sink { seen.append("map \($0)") },
            filtered.sink { seen.append("filter \($0)") },
            compact.sink { seen.append("compact \($0)") },
            tryMapped.sink(receiveCompletion: { _ in }, receiveValue: { seen.append("try \($0)") }),
        ]
        subject.send(4)
        subject.send(-1)
        subject.send(12)
        XCTAssertEqual(seen, [
            "map 5", "filter 4", "compact 8", "try 5",
            "map 0", "try 0",
            "map 13", "compact 24", "try 13",
        ])
        cancellables.forEach { $0.cancel() }
    }

    func testMergesOfOneTypeAndWiderMerges() {
        let many: Publishers.MergeMany<Just<Int>> = Just(1).merge(with: Just(2))
        XCTAssertEqual(events(many), ["1", "2", "finished"])
        let pair = Publishers.Merge(Just(1), Just(0).eraseToAnyPublisher())
        let wider: Publishers.Merge4<Just<Int>, AnyPublisher<Int, Never>, Just<Int>, Just<Int>> =
            pair.merge(with: Just(3), Just(4))
        XCTAssertEqual(events(wider).sorted(), ["0", "1", "3", "4", "finished"])
    }
}
