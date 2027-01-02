// lint-allow: description: Combine's subscribers and subscriptions describe themselves by operator name, as iOS's do.
import Combine
import Foundation
import Testing

private class CounterTarget {
    var value = 0
}

private final class BadgeTarget: CounterTarget {}

@Suite struct ForwardedSubscriptionPathTests {
    @Test func erasurePreservesTheIdentityAndDemandOfAnUnnamedSubscriber() throws {
        let source = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1)) { _ in .max(2) }
        let erased = AnySubscriber(AnySubscriber(recorder))
        source.subscribe(erased)
        let stored = try #require(source.subscribers.first)
        #expect(stored.combineIdentifier == recorder.combineIdentifier)
        #expect(stored.description == String(describing: type(of: recorder)))
        #expect(source.subscription?.requested == [.max(1)])
        #expect(source.send(4) == .max(2))
        source.send(completion: .failure(.other))
        #expect(recorder.events == [.subscription, .value(4), .completion(.failure(.other))])
    }

    @Test func assignmentReleasesTheConcreteTargetOnCompletionOrCancellation() throws {
        for cancel in [true, false] {
            let source = ManualPublisher<Int, Never>()
            var counter: CounterTarget? = BadgeTarget()
            let weakCounter = WeakBox(try #require(counter))
            let subscriber = Subscribers.Assign<CounterTarget, Int>(
                object: try #require(counter), keyPath: \.value)
            source.subscribe(subscriber)
            counter = nil
            let attached = try #require(source.subscribers.first)
            #expect(attached.description == "Assign BadgeTarget")
            #expect(source.subscription?.totalDemand == .unlimited)
            source.send(12)
            #expect(weakCounter.object?.value == 12)
            if cancel {
                subscriber.cancel()
            } else {
                source.send(completion: .finished)
            }
            #expect(subscriber.object == nil && weakCounter.object == nil)
            #expect(attached.description == "Assign CounterTarget")
            #expect(source.subscription?.cancelCount == (cancel ? 1 : 0))
        }
    }

    @Test func forwardingToACurrentValueSubjectRetainsOnlyTheFinalValidValue() throws {
        let source = ManualPublisher<Int, TestError>()
        let subject = CurrentValueSubject<Int, TestError>(1)
        let forwarding = source.subscribe(subject)
        #expect(source.subscribers.first?.description == "Subject")
        #expect(source.subscription?.requested == [.unlimited])
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(1))
        subject.subscribe(recorder)
        source.send(2)
        source.send(3)
        #expect(recorder.values == [1])
        recorder.request(.max(1))
        #expect(recorder.values == [1, 3])
        source.send(completion: .failure(.failed))
        subject.send(completion: .finished)
        subject.send(8)
        source.send(10)
        forwarding.cancel()
        #expect(subject.value == 3)
        #expect(recorder.completions == [.failure(.failed)])
        let late = RecordingSubscriber<Int, TestError>()
        subject.subscribe(late)
        #expect(late.events == [.subscription, .completion(.failure(.failed))])
        #expect(source.subscription?.cancelCount == 0)
    }

    @Test func retryAndRecoveryCarryOnlyTheDemandRemainingOnEachLeg() throws {
        let primary = ManualPublisher<Int, TestError>()
        let backup = ManualPublisher<Int, TestError>()
        let recorder = RecordingSubscriber<Int, TestError>(initialDemand: .max(3))
        let retried = primary.retry(1)
        retried.catch { error in
            #expect(error == .other)
            return backup
        }.subscribe(recorder)
        let first = try #require(primary.subscribers.first)
        #expect(first.description == "Retry")
        #expect(primary.subscription?.requested == [.max(3)])
        primary.send(11)
        primary.send(completion: .failure(.failed))
        #expect(primary.subscribers.count == 2)
        #expect(primary.subscription?.requested == [.max(2)])
        #expect(first.receive(77) == .none)
        primary.send(12)
        primary.send(completion: .failure(.other))
        #expect(backup.subscribers.first?.description == "Catch")
        #expect(backup.subscription?.requested == [.max(1)])
        backup.send(13)
        recorder.request(.max(2))
        #expect(backup.subscription?.requested == [.max(1), .max(2)])
        backup.send(14)
        recorder.cancel()
        backup.send(15)
        backup.send(completion: .finished)
        #expect(backup.subscription?.cancelCount == 1)
        #expect(recorder.events == [.subscription, .value(11), .value(12), .value(13), .value(14)])
    }

    @Test func iteratorSubscriptionEndsWhenTheIteratorLeavesScope() throws {
        let source = ManualPublisher<Int, Never>()
        func inspectIterator() throws {
            let iterator = source.values.makeAsyncIterator()
            try withExtendedLifetime(iterator) {
                let subscriber = try #require(source.subscribers.first)
                #expect(subscriber.description == "AsyncPublisher")
                #expect(source.subscription?.totalDemand == Subscribers.Demand.none)
                #expect(source.subscription?.cancelCount == 0)
            }
        }
        try inspectIterator()
        #expect(source.subscription?.cancelCount == 1)
    }

    @Test func eachReaderAsksForOnlyOneValueAndCanStopIndependently() async {
        let subject = CurrentValueSubject<Int, Never>(3)
        var requests: [Subscribers.Demand] = []
        var cancellations = 0
        let source = subject.handleEvents(receiveCancel: { cancellations += 1 },
                                          receiveRequest: { requests.append($0) })
        var continuing = source.values.makeAsyncIterator()
        let first = await continuing.next()
        #expect(first == 3)
        do {
            var temporary = source.values.makeAsyncIterator()
            let initial = await temporary.next()
            #expect(initial == 3)
        }
        #expect(cancellations == 1)
        subject.send(5)
        subject.send(8)
        let latest = await continuing.next()
        #expect(latest == 8)
        #expect(requests == [.max(1), .max(1), .max(1)])
        subject.send(completion: .finished)
        let end = await continuing.next()
        #expect(end == nil)
        #expect(cancellations == 1)
    }

    @Test func throwingIteratorReportsAnEarlyFailureOnlyOnce() async throws {
        let source = ManualPublisher<Int, TestError>()
        var iterator = source.values.makeAsyncIterator()
        #expect(source.subscribers.first?.description == "AsyncPublisher")
        source.send(completion: .failure(.failed))
        source.send(completion: .failure(.other))
        do {
            _ = try await iterator.next()
            Issue.record("The first pending failure must reach the reader")
        } catch {
            #expect(error as? TestError == .failed)
        }
        let next = try await iterator.next()
        #expect(next == nil)
        #expect(source.subscription?.requested.isEmpty == true)
    }
}
