// lint-allow: description: Combine's subscriptions describe themselves by operator name, as iOS's do.
@testable import Combine
import Testing

private typealias NumberRecorder = RecordingSubscriber<Int, TestError>

private final class PositiveValues: OperatorSubscription<Int, TestError, NumberRecorder> {
    override func receiveUpstream(_ input: Int) -> Subscribers.Demand {
        input > 0 ? downstream.receive(input) : .max(1)
    }

    override func receiveUpstream(completion: Subscribers.Completion<TestError>) {
        forward(completion)
    }
}

private final class FirstPairSum: ReducingSubscription<Int, TestError, NumberRecorder> {
    private var numbers: [Int] = []

    override func accumulate(_ input: Int) -> ReduceStep<TestError> {
        numbers.append(input)
        return numbers.count == 2 ? .finish : .proceed
    }

    override func result() -> Int? {
        numbers.isEmpty ? nil : numbers.reduce(0, +)
    }
}

private final class Countdown: DrainingSubscription<NumberRecorder> {
    private var remaining = 3

    override func nextAction() -> Action? {
        guard remaining > 0 else { return .completion(.finished) }
        guard demand.canSend else { return nil }
        defer { remaining -= 1 }
        return .value(remaining, tag: remaining)
    }

    override func takeUpstreams() -> [Subscription] { [] }
}

@Suite struct OperatorSubscriptionPathTests {
    @Test func defaultOperatorIdentityAndReplacementDemandPassThroughTypeErasure() {
        let source = ManualPublisher<Int, TestError>()
        let recorder = NumberRecorder(initialDemand: .max(1))
        source.subscribe(PositiveValues(downstream: recorder))
        #expect(source.subscription?.requested == [.max(1)])
        #expect(source.send(-3) == .max(1))
        #expect(source.send(8) == .none)
        source.send(completion: .failure(.failed))
        source.send(42)
        #expect(recorder.events == [.subscription, .value(8), .completion(.failure(.failed))])
    }

    @Test func aReducerCanFinishUpstreamBeforeTheDownstreamAsksForItsResult() {
        let source = ManualPublisher<Int, TestError>()
        let recorder = NumberRecorder(initialDemand: .none)
        source.subscribe(FirstPairSum(downstream: recorder, mapFailure: { $0 }))
        #expect(source.subscription?.totalDemand == .unlimited)
        source.send(2)
        source.send(8)
        source.send(16)
        #expect(source.subscription?.cancelCount == 1)
        #expect(recorder.events == [.subscription])
        recorder.request(.max(1))
        recorder.request(.max(1))
        #expect(recorder.events == [.subscription, .value(10), .completion(.finished)])
    }

    @Test func synchronousRequestsDuringADrainDoNotReenterTheReceiver() {
        let recorder = NumberRecorder(initialDemand: .max(1))
        var receiving = false
        recorder.onValue = { [weak recorder] value in
            #expect(!receiving)
            receiving = true
            if value != 1 { recorder?.request(.max(1)) }
            receiving = false
        }
        let countdown = Countdown(downstream: recorder)
        countdown.start()
        recorder.request(.unlimited)
        recorder.cancel()
        #expect(recorder.events == [.subscription, .value(3), .value(2), .value(1), .completion(.finished)])
    }

    @Test func successfulThrowingReductionDeliversItsAccumulatedOutputOnDemand() {
        let source = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<[Int], Error>(initialDemand: .none)
        source.tryReduce([Int]()) { values, value in
            guard value >= 0 else { throw TestError.failed }
            return values + [value]
        }.subscribe(recorder)
        #expect(source.subscribers.first?.description == "TryReduce")
        source.send(1)
        source.send(4)
        source.send(completion: .finished)
        #expect(recorder.values.isEmpty && recorder.completions.isEmpty)
        recorder.request(.max(1))
        #expect(recorder.values == [[1, 4]])
        guard case .finished? = recorder.completions.first else {
            Issue.record("An accumulated value should be followed by completion")
            return
        }
        #expect(recorder.completions.count == 1)
    }

    @Test func fourWayPublishersPreserveSourceOrderAndCompareEveryPosition() {
        let a = Just(1), b = Just(2), c = Just(3), d = Just(4)
        let zipped = a.zip(b, c, d)
        let latest = a.combineLatest(b, c, d)
        #expect(zipped == Just(1).zip(Just(2), Just(3), Just(4)))
        #expect(latest == Just(1).combineLatest(Just(2), Just(3), Just(4)))
        #expect(zipped != a.zip(b, c, a))
        #expect(latest != a.combineLatest(b, c, a))
        let zippedOutput = RecordingSubscriber<[Int], Never>()
        let latestOutput = RecordingSubscriber<[Int], Never>()
        zipped.map { [$0.0, $0.1, $0.2, $0.3] }.subscribe(zippedOutput)
        latest.map { [$0.0, $0.1, $0.2, $0.3] }.subscribe(latestOutput)
        let expected: [RecordingSubscriber<[Int], Never>.Event] = [
            .subscription, .value([1, 2, 3, 4]), .completion(.finished)
        ]
        #expect(zippedOutput.events == expected)
        #expect(latestOutput.events == expected)
    }
}
