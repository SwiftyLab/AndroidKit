// buffer(size:prefetch:whenFull:), collect(_:options:) by time, Future.value, Cancellable.store(in:) and the
// explicit equality and hashing of the publishers and values.
import Combine
import Foundation
import Testing

@Suite struct BufferTests {
    typealias Event = RecordingSubscriber<Int, TestError>.Event

    @Test func keepFullPrefetchesTheSizeAndRefillsAsValuesGoDownstream() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        upstream.buffer(size: 3, prefetch: .keepFull, whenFull: .dropNewest).subscribe(recorder)
        #expect(upstream.subscription?.requested == [.max(3)])
        upstream.send(1)
        upstream.send(2)
        #expect(recorder.values == [])
        recorder.request(.max(1))
        #expect(recorder.values == [1])
        #expect(upstream.subscription?.requested == [.max(3), .max(1)])
        recorder.request(.max(5))
        #expect(recorder.values == [1, 2])
        upstream.send(3)
        #expect(recorder.values == [1, 2, 3])
    }

    @Test func byRequestAsksForEverythingAndDropsByStrategy() {
        let upstream = ManualPublisher<Int, TestError>()
        let newest = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        upstream.buffer(size: 2, prefetch: .byRequest, whenFull: .dropNewest).subscribe(newest)
        #expect(upstream.subscription?.requested == [.unlimited])
        for value in 1...4 { upstream.send(value) }
        newest.request(.unlimited)
        #expect(newest.values == [1, 2])

        let oldestUpstream = ManualPublisher<Int, TestError>()
        let oldest = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        oldestUpstream.buffer(size: 2, prefetch: .byRequest, whenFull: .dropOldest).subscribe(oldest)
        for value in 1...4 { oldestUpstream.send(value) }
        oldest.request(.unlimited)
        #expect(oldest.values == [3, 4])
    }

    @Test func customErrorFailsAfterTheBufferedValues() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        upstream.buffer(size: 1, prefetch: .byRequest, whenFull: .customError({ .other })).subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        #expect(upstream.subscription?.cancelCount == 1)
        #expect(recorder.completions.isEmpty)
        recorder.request(.max(1))
        #expect(recorder.events == [.subscription, .value(1), .completion(.failure(.other))])
    }

    @Test func finishingWaitsForTheBufferToEmpty() {
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .none)
        upstream.buffer(size: 5, prefetch: .byRequest, whenFull: .dropNewest).subscribe(recorder)
        upstream.send(1)
        upstream.send(2)
        upstream.send(completion: .finished)
        #expect(recorder.completions.isEmpty)
        recorder.request(.max(2))
        #expect(recorder.events == [.subscription, .value(1), .value(2), .completion(.finished)])
    }

    @Test func prefetchStrategiesCompareAndHash() {
        #expect(Publishers.PrefetchStrategy.keepFull == .keepFull)
        #expect(Publishers.PrefetchStrategy.keepFull != .byRequest)
        #expect(Set([Publishers.PrefetchStrategy.keepFull, .keepFull, .byRequest]).count == 2)
    }
}

@Suite struct CollectByTimeTests {
    private func ms(_ value: Int) -> VirtualTime.Stride { .milliseconds(value) }

    @Test func byTimeSendsEachIntervalsValues() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<[Int], TestError>()
        upstream.collect(.byTime(scheduler, ms(10))).subscribe(recorder)
        #expect(upstream.subscription?.requested == [.unlimited])
        upstream.send(1)
        upstream.send(2)
        scheduler.advance(by: ms(10))
        #expect(recorder.values == [[1, 2]])
        scheduler.advance(by: ms(10))
        #expect(recorder.values == [[1, 2]], "an empty interval sends nothing")
        upstream.send(3)
        upstream.send(completion: .finished)
        #expect(recorder.values == [[1, 2], [3]])
        #expect(recorder.completions == [.finished])
    }

    @Test func byTimeOrCountSendsAFullArrayAtOnce() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<[Int], TestError>(initialDemand: .max(2))
        upstream.collect(.byTimeOrCount(scheduler, ms(10), 2)).subscribe(recorder)
        #expect(upstream.subscription?.requested == [.max(4)])
        upstream.send(1)
        upstream.send(2)
        #expect(recorder.values == [[1, 2]])
        upstream.send(3)
        scheduler.advance(by: ms(10))
        #expect(recorder.values == [[1, 2], [3]])
    }

    @Test func aFailureDropsTheGatheredValues() {
        let scheduler = VirtualTimeScheduler()
        let upstream = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<[Int], TestError>()
        upstream.collect(.byTime(scheduler, ms(10))).subscribe(recorder)
        upstream.send(1)
        upstream.send(completion: .failure(.failed))
        #expect(recorder.values.isEmpty)
        #expect(recorder.completions == [.failure(.failed)])
        scheduler.advance(by: ms(50))
        #expect(recorder.values.isEmpty)
        #expect(scheduler.pendingCount == 0, "the interval timer is cancelled")
    }
}

@Suite struct FutureValueTests {
    @Test func valueWaitsForTheResult() async throws {
        nonisolated(unsafe) var fulfil: ((Result<Int, Never>) -> Void)?
        let future = Future<Int, Never> { fulfil = $0 }
        nonisolated(unsafe) let promise = fulfil
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { promise?(.success(7)) }
        #expect(await future.value == 7)
        #expect(await future.value == 7, "a second read gets the same result")
    }

    @Test func throwingValueThrowsTheFailure() async {
        let future = Future<Int, TestError> { $0(.failure(.other)) }
        await #expect(throws: TestError.other) { try await future.value }
        let success = Future<Int, TestError> { $0(.success(3)) }
        #expect((try? await success.value) == 3)
    }
}

@Suite struct ConformanceTests {
    @Test func cancellableStoresItselfWrapped() {
        final class Counter: Cancellable {
            var count = 0
            func cancel() { count += 1 }
        }
        let counter = Counter()
        var set = Set<AnyCancellable>()
        var array: [AnyCancellable] = []
        counter.store(in: &set)
        counter.store(in: &array)
        #expect(set.count == 1)
        #expect(array.count == 1)
        set.removeAll()
        array.removeAll()
        #expect(counter.count == 2, "each wrapper cancels when it goes away")
    }

    @Test func publishersCompareByTheirParts() {
        #expect(Just(1) == Just(1))
        #expect(Just(1) != Just(2))
        #expect(Fail<Int, TestError>(error: .failed) == Fail(error: .failed))
        #expect(Publishers.Sequence<[Int], Never>(sequence: [1, 2]) == Publishers.Sequence(sequence: [1, 2]))
        #expect(Just(1).zip(Just(2)) == Just(1).zip(Just(2)))
        #expect(Just(1).merge(with: Just(2)) != Just(1).merge(with: Just(3)))
        #expect(Publishers.Drop(upstream: Just(1), count: 1) == Publishers.Drop(upstream: Just(1), count: 1))
        #expect(Publishers.Drop(upstream: Just(1), count: 1) != Publishers.Drop(upstream: Just(1), count: 2))
        // Just's own dropFirst gives what's left, so both of these are empty.
        #expect(Just(1).dropFirst(1) == Just(1).dropFirst(2))
        #expect(Optional.Publisher(1) == Optional.Publisher(1))
        #expect(Result<Int, TestError>.Publisher(.success(1)) == Result<Int, TestError>.Publisher(.success(1)))
    }

    @Test func valuesHashConsistently() {
        let completions: Set<Subscribers.Completion<TestError>> = [.finished, .finished, .failure(.failed), .failure(.other)]
        #expect(completions.count == 3)
        let demands: Set<Subscribers.Demand> = [.max(1), .max(1), .unlimited]
        #expect(demands.count == 2)
        let id = CombineIdentifier()
        #expect(Set([id, id, CombineIdentifier()]).count == 2)
    }

    @Test func immediateStrideEncodesAsItsValue() throws {
        let stride = ImmediateScheduler.SchedulerTimeType.Stride(5)
        let data = try JSONEncoder().encode([stride])
        #expect(String(decoding: data, as: UTF8.self) == "[5]")
        #expect(try JSONDecoder().decode([ImmediateScheduler.SchedulerTimeType.Stride].self, from: data) == [stride])
    }

    @Test func recordingEncodesIntoAnEncoder() throws {
        struct Box: Encodable {
            let recording: Record<Int, TestCodableError>.Recording
            func encode(to encoder: any Encoder) throws { try recording.encode(into: encoder) }
        }
        let recording = Record<Int, TestCodableError>.Recording(output: [1, 2])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let viaInto = try encoder.encode(Box(recording: recording))
        let viaTo = try encoder.encode(recording)
        #expect(viaInto == viaTo)
    }

    @Test func reflectionDescribesTheWrappers() {
        let subscriber = AnySubscriber<Int, Never>()
        #expect(Mirror(reflecting: subscriber).children.first?.label == "combineIdentifier")
        #expect(AnyPublisher(Just(1)).playgroundDescription as? String == "AnyPublisher")
        let sink = Subscribers.Sink<Int, Never>(receiveCompletion: { _ in }, receiveValue: { _ in })
        #expect(sink.playgroundDescription as? String == "Sink")
    }
}

struct TestCodableError: Error, Codable, Equatable {}
