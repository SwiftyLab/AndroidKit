// lint-allow: description: playgroundDescription is iOS API and must match description.
import Combine
import Dispatch
import Foundation
import Testing

@Suite struct PublisherOverloadJourneyTests {
    private func finishes<P: Publisher>(_ publisher: P, _ expected: [P.Output]) where P.Output: Equatable {
        let observer = RecordingSubscriber<P.Output, P.Failure>()
        publisher.subscribe(observer)
        #expect(observer.subscriptionCount == 1)
        #expect(observer.values == expected, "Values from \(P.self)")
        guard observer.completions.count == 1, case .finished = observer.completions.first else {
            Issue.record("Expected one successful completion from \(P.self)")
            return
        }
    }

    private func fails<P: Publisher>(_ publisher: P, after expected: [P.Output], with error: TestError = .failed)
        where P.Output: Equatable {
        let observer = RecordingSubscriber<P.Output, P.Failure>()
        publisher.subscribe(observer)
        #expect(observer.values == expected, "Values before failure from \(P.self)")
        guard observer.completions.count == 1, case .failure(let failure) = observer.completions.first else {
            Issue.record("Expected one failure from \(P.self)")
            return
        }
        #expect(failure as? TestError == error)
    }

    @Test func singleValueShortcutsSendTheSelectedValueOrFinishEmpty() {
        let value = Just(4)
        finishes(value.prepend(2, 3).append([5, 6]), [2, 3, 4, 5, 6])
        finishes(value.append([5, 6]), [4, 5, 6])
        finishes(value.contains(where: { $0 > 3 }), [true])
        fails(value.tryContains(where: { _ in throw TestError.failed }), after: [])
        finishes(value.drop(while: { $0 == 4 }), [])
        finishes(value.first(where: { $0 > 2 }), [4])
        finishes(value.last(where: { $0 > 5 }), [])
        finishes(value.prefix(while: { $0 < 5 }), [4])
        finishes(value.last().max().min(by: <).max(by: <), [4])
        finishes(value.scan(5, +), [9])
        finishes(value.tryScan(5, *), [20])
        fails(value.tryReduce(10) { _, _ -> Int in throw TestError.failed }, after: [])
        finishes(value.removeDuplicates(by: ==).tryRemoveDuplicates(by: ==), [4])
        finishes(value.replaceEmpty(with: 9).replaceError(with: 10).retry(2), [4])
        let typed: Result<Int, TestError>.Publisher = value.mapError { _ in TestError.failed }
        finishes(typed, [4])
    }

    @Test func optionalShortcutsDistinguishAbsenceFromARejectedValue() {
        for input in [Optional(7), nil] {
            let value = input.publisher
            let expected = input.map { [$0] } ?? []
            finishes(value.compactMap { $0 == 7 ? "seven" : nil }, input == nil ? [] : ["seven"])
            finishes(value.contains(where: { $0 == 0 }), input == nil ? [] : [false])
            finishes(value.dropFirst(), [])
            finishes(value.first().last().first(where: { $0 > 2 }), expected)
            finishes(value.last(where: { $0 < 2 }), [])
            finishes(value.ignoreOutput(), [])
            finishes(value.max(by: <).min(by: <).min().max(), expected)
            finishes(value.output(at: 0).output(in: 0..<1), expected)
            finishes(value.output(in: 1...).prefix(1), [])
            finishes(value.prefix(while: { $0 > 0 }), expected)
            finishes(value.removeDuplicates().removeDuplicates(by: ==).retry(2).replaceError(with: 10), expected)
        }
    }

    @Test func resultShortcutsKeepAnUpstreamFailureAndReportThrownPredicates() {
        let success = Result<Int, TestError>.success(8).publisher
        let failure = Result<Int, TestError>.failure(.failed).publisher
        finishes(success.allSatisfy { $0.isMultiple(of: 2) }, [true])
        fails(success.tryAllSatisfy { _ in throw TestError.failed }, after: [])
        finishes(success.collect(), [[8]])
        finishes(success.contains(9), [false])
        finishes(success.contains(where: { $0 == 8 }), [true])
        fails(failure.tryContains(where: { _ in throw TestError.other }), after: [])
        finishes(success.first().last().max(by: <).min(by: <).max().min(), [8])
        finishes(success.tryMax(by: <).tryMin(by: <), [8])
        finishes(success.reduce(5, +), [13])
        finishes(success.scan(5, *), [40])
        fails(failure.tryReduce(5, +), after: [])
        fails(success.tryScan(1) { _, _ -> Int in throw TestError.failed }, after: [])
        finishes(success.removeDuplicates().removeDuplicates(by: ==).tryRemoveDuplicates(by: ==), [8])
        fails(failure.retry(3).replaceEmpty(with: 5), after: [])
    }

    @Test func sequenceAndStreamConcatenationRespectCollectionBoundaries() {
        let middle = [3, 4].publisher
        let joined = middle.prepend([1, 2].publisher).append([5, 6].publisher).prepend([-1, 0])
        finishes(joined, Array(-1...6))
        finishes(joined.compactMap { $0.isMultiple(of: 2) ? $0 : nil }.prefix(while: { $0 < 5 }), [0, 2, 4])
        finishes(joined.ignoreOutput(), [])
        fails(joined.tryReduce(0) { sum, value in
            if value < 0 { throw TestError.failed }
            return sum + value
        }, after: [])
        // An erased collection selects the Collection overloads instead of RandomAccessCollection.
        let collection = AnyCollection([4, 6, 8])
        let start = collection.startIndex
        let next = collection.index(after: start)
        finishes(collection.publisher.count(), [3])
        finishes(collection.publisher.output(at: next), [6])
        finishes(collection.publisher.output(in: next..<collection.endIndex), [6, 8])
        let stream = middle.eraseToAnyPublisher()
        finishes(stream.prepend(1, 2).append(5, 6), Array(1...6))
        finishes(stream.prepend(1...2).append(5...6), Array(1...6))
    }

    private func merged<P: Publisher & Equatable>(_ base: P, _ variants: [P], count: Int) where P.Output == Int {
        for variant in variants { #expect(variant == base) }
        finishes(base, Array(1...count))
    }

    @Test func wideningAMergeKeepsEachSourceInSubscriptionOrder() {
        let a = Just(1), b = Just(2), c = Just(3), d = Just(4)
        let e = Just(5), f = Just(6), g = Just(7), h = Just(8)
        let pair = Publishers.Merge(a, b)
        let three = pair.merge(with: c)
        let four = three.merge(with: d)
        let five = four.merge(with: e)
        let six = five.merge(with: f)
        let seven = six.merge(with: g)
        let eight = seven.merge(with: h)
        merged(pair, [Publishers.Merge(Just(1), Just(2))], count: 2)
        merged(three, [a.merge(with: b, c)], count: 3)
        merged(four, [a.merge(with: b, c, d), pair.merge(with: c, d)], count: 4)
        merged(five, [a.merge(with: b, c, d, e), pair.merge(with: c, d, e), three.merge(with: d, e)], count: 5)
        merged(six, [a.merge(with: b, c, d, e, f), pair.merge(with: c, d, e, f),
                     three.merge(with: d, e, f), four.merge(with: e, f)], count: 6)
        merged(seven, [a.merge(with: b, c, d, e, f, g), pair.merge(with: c, d, e, f, g),
                       three.merge(with: d, e, f, g), four.merge(with: e, f, g), five.merge(with: f, g)], count: 7)
        merged(eight, [a.merge(with: b, c, d, e, f, g, h), pair.merge(with: c, d, e, f, g, h),
                       three.merge(with: d, e, f, g, h), four.merge(with: e, f, g, h),
                       five.merge(with: f, g, h), six.merge(with: g, h)], count: 8)
        #expect(eight != seven.merge(with: Just(9)))
    }

    @Test func mergeCancelsRemainingSourcesAfterFailureOrDownstreamCancellation() {
        for shouldFail in [false, true] {
            let sources = (0..<5).map { _ in ManualPublisher<Int, TestError>() }
            let combined = sources[0].merge(with: sources[1], sources[2], sources[3], sources[4])
            let observer = RecordingSubscriber<Int, TestError>()
            combined.subscribe(observer)
            sources[3].send(30)
            sources[1].send(10)
            if shouldFail { sources[2].send(completion: .failure(.failed)) }
            else { observer.cancel() }
            observer.cancel()
            for index in [0, 1, 3, 4] {
                #expect(sources[index].subscription?.cancelCount == 1)
                sources[index].send(99)
                sources[index].send(completion: .finished)
            }
            #expect(observer.values == [30, 10])
            let expected: [Subscribers.Completion<TestError>] = shouldFail ? [.failure(.failed)] : []
            #expect(observer.completions == expected)
        }
    }

    @Test func zipAndCombineLatestKeepTheOrderOfTheirSources() {
        let a = Just(1), b = Just(2), c = Just(3), d = Just(4)
        let triple = a.zip(b, c)
        let quadruple = a.zip(b, c, d)
        #expect(triple == Publishers.Zip3(a, b, c))
        #expect(quadruple != a.zip(b, d, c))
        finishes(triple.map { [$0.0, $0.1, $0.2] }, [[1, 2, 3]])
        finishes(quadruple.map { [$0.0, $0.1, $0.2, $0.3] }, [[1, 2, 3, 4]])
        let latest = a.combineLatest(b, c)
        let all = a.combineLatest(b, c, d)
        #expect(latest == Publishers.CombineLatest3(a, b, c))
        #expect(all != a.combineLatest(b, d, c))
        finishes(latest.map { [$0.0, $0.1, $0.2] }, [[1, 2, 3]])
        finishes(all.map { [$0.0, $0.1, $0.2, $0.3] }, [[1, 2, 3, 4]])
    }

    @Test func fusedThrowingTransformsStopBeforeTheRejectedValue() {
        let source = [0, 1, 2, 3, 4].publisher.eraseToAnyPublisher()
        let filtered = source.filter { $0 > 0 }.tryFilter { $0 < 4 }.filter { $0 != 2 }.tryFilter { value in
            if value == 3 { throw TestError.failed }
            return true
        }
        fails(filtered, after: [1])
        let mapped = source.map { $0 + 1 }.tryMap { $0 * 2 }.tryMap { value -> Int in
            if value == 6 { throw TestError.failed }
            return value
        }
        fails(mapped, after: [2, 4])
        let selected = source.compactMap { $0 == 0 ? nil : $0 }.compactMap { $0.isMultiple(of: 2) ? $0 : nil }
        finishes(selected, [2, 4])
        let throwing = source.tryCompactMap { $0 == 0 ? nil : $0 }.compactMap { value -> Int? in
            if value > 2 { throw TestError.failed }
            return value == 1 ? nil : value
        }
        fails(throwing, after: [2])
        let mappedError = Publishers.MapError(upstream: throwing, { _ in TestError.other })
        fails(mappedError, after: [2], with: .other)
    }

    @Test func predicatesShortCircuitAndReducersRespectStreamOrder() {
        let stream = [6, 2, 7, 4].publisher.eraseToAnyPublisher()
        finishes(stream.first(where: { $0.isMultiple(of: 2) }), [6])
        finishes(stream.last(where: { $0.isMultiple(of: 2) }), [4])
        finishes(stream.min(), [2])
        finishes(stream.min(by: >), [7])
        finishes(stream.max(by: >), [2])
        finishes(stream.scan(0, +), [6, 8, 15, 19])
        finishes(stream.tryContains(where: { value in
            if value == 7 { throw TestError.failed }
            return value == 2
        }), [true])
        fails(stream.tryAllSatisfy { value in
            if value == 7 { throw TestError.failed }
            return value > 0
        }, after: [])
        let source = ManualPublisher<Int, TestError>()
        let observer = RecordingSubscriber<Bool, Error>()
        source.tryContains(where: { _ in throw TestError.other }).subscribe(observer)
        source.send(12)
        source.send(13)
        source.send(completion: .finished)
        #expect(source.subscription?.cancelCount == 1 && observer.values.isEmpty)
        #expect(observer.completions.count == 1)
        if case .failure(let error) = observer.completions.first {
            #expect(error as? TestError == .other)
        } else {
            Issue.record("A throwing predicate should terminate with its error")
        }
    }

    @Test func operatorEqualityIncludesUpstreamAndConfiguration() {
        let source = [2, 3, 4].publisher.drop(untilOutputFrom: Just(true))
        let same = [2, 3, 4].publisher.drop(untilOutputFrom: Just(true))
        let other = [2, 3, 4].publisher.drop(untilOutputFrom: Just(false))
        #expect(source == same && source != other)
        #expect(source.collect() == same.collect())
        #expect(source.collect(2) != same.collect(3))
        #expect(source.contains(2) != same.contains(3))
        #expect(source.count() == same.count())
        #expect(source.first() != other.first())
        #expect(source.last() == same.last())
        #expect(source.ignoreOutput() == same.ignoreOutput())
        #expect(source.output(in: 0..<2) != same.output(in: 1..<3))
        #expect(source.replaceEmpty(with: 0) != same.replaceEmpty(with: 1))
        let typed = source.setFailureType(to: TestError.self)
        #expect(typed == same.setFailureType(to: TestError.self))
        #expect(typed.retry(1) != typed.retry(2))
        #expect(typed.replaceError(with: 0) != typed.replaceError(with: 1))
        finishes(typed.retry(1).collect(2), [[2, 3], [4]])
    }

    @Test func subscriberInspectionDoesNotRetainTheAssignmentTargetAfterCancellation() {
        final class Counter { var value = 0 }
        let counter = Counter()
        let assignment = Subscribers.Assign(object: counter, keyPath: \Counter.value)
        let source = PassthroughSubject<Int, Never>()
        source.subscribe(assignment)
        source.send(3)
        #expect(counter.value == 3)
        #expect(assignment.playgroundDescription as? String == assignment.description)
        #expect(assignment.customMirror.children.compactMap(\.label) == ["object", "keyPath"])
        assignment.cancel()
        source.send(4)
        #expect(counter.value == 3 && assignment.object == nil)

        var completions = 0
        let sink = Subscribers.Sink<Void, Never>(
            receiveCompletion: { _ in completions += 1 },
            receiveValue: { counter.value += 1 }
        )
        let erased = AnySubscriber(sink)
        #expect(erased.playgroundDescription as? String == erased.description)
        #expect(sink.customMirror.children.isEmpty)
        erased.receive(subscription: Subscriptions.empty)
        #expect(erased.receive() == .none)
        erased.receive(completion: .finished)
        sink.receiveValue(())
        sink.receiveCompletion(.finished)
        #expect(counter.value == 4 && completions == 1)
    }

    private func checkStride<S: SignedNumeric & Comparable>(_ one: S, _ two: S, _ three: S) {
        var total = one
        total += two
        #expect(total == three && one < total)
        total -= one
        total *= two
        #expect(total == two * two)
        #expect(total - one == three)
    }

    @Test func schedulerStridesUseTheCorrectUnitsWithoutAdvancingARealClock() {
        typealias QueueTime = OperationQueue.SchedulerTimeType
        typealias LoopTime = RunLoop.SchedulerTimeType
        typealias Instant = ImmediateScheduler.SchedulerTimeType.Stride
        checkStride(QueueTime.Stride.seconds(1), .seconds(2.0), 3.0)
        checkStride(LoopTime.Stride.seconds(1), .seconds(2.0), 3.0)
        checkStride(Instant(1), Instant(2), 3.0)
        let date = Date(timeIntervalSince1970: 1_000)
        let start = QueueTime(date)
        let end = start.advanced(by: .microseconds(500_000) + .nanoseconds(500_000_000))
        #expect(start < end && start.distance(to: end) == .seconds(1))
        #expect(LoopTime(date) < LoopTime(end.date))
        #expect(Instant.seconds(1.5) == .zero && Instant.microseconds(1) == .zero && Instant.nanoseconds(1) == .zero)
        var stride = DispatchQueue.SchedulerTimeType.Stride.nanoseconds(4)
        stride *= .nanoseconds(3)
        #expect(stride == .nanoseconds(12))
    }
}
