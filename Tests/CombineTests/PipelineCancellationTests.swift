// lint-allow: description: Combine's subscriptions describe themselves by operator name, as iOS's do.
import Combine
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

@Suite struct PipelineCancellationTests {
    // A client can inspect a subscription and cancel it synchronously without ever
    // requesting a value. This must also remove observers and queued time operations.
    private func cancel<P: Publisher>(_ publisher: P, expecting label: String) {
        var descriptions: [String] = []
        let subscriber = AnySubscriber<P.Output, P.Failure>(
            receiveSubscription: { subscription in
                descriptions.append(String(describing: subscription))
                subscription.cancel()
                subscription.cancel()
            },
            receiveValue: { _ in Issue.record("Cancelled pipeline produced a value"); return .none },
            receiveCompletion: { _ in Issue.record("Cancelled pipeline completed") }
        )
        publisher.subscribe(subscriber)
        #expect(descriptions == [label])
    }

    @Test func cancellationBeforeDemandPropagatesAcrossTransformations() {
        let source = PassthroughSubject<Int, Never>()
        cancel(source.map { $0 + 1 }, expecting: "Map")
        cancel(source.tryMap { $0 + 1 }, expecting: "TryMap")
        cancel(source.compactMap { Optional($0) }, expecting: "CompactMap")
        cancel(source.tryCompactMap { Optional($0) }, expecting: "TryCompactMap")
        cancel(source.removeDuplicates(), expecting: "RemoveDuplicates")
        cancel(source.tryRemoveDuplicates(by: ==), expecting: "TryRemoveDuplicates")
        cancel(source.dropFirst(), expecting: "Drop")
        cancel(source.prefix(2), expecting: "Output")
        cancel(source.prefix(while: { $0 < 3 }), expecting: "PrefixWhile")
        cancel(source.tryPrefix(while: { $0 < 3 }), expecting: "TryPrefixWhile")
        cancel(source.ignoreOutput(), expecting: "IgnoreOutput")
        cancel(source.collect(2), expecting: "CollectByCount")
        cancel(source.buffer(size: 3, prefetch: .byRequest, whenFull: .dropOldest), expecting: "Buffer")
        cancel(source.setFailureType(to: TestError.self), expecting: "SetFailureType")
        cancel(PassthroughSubject<Int, TestError>().mapError { $0 }, expecting: "MapError")
        cancel(source.share(), expecting: "Share")
        cancel(source.makeConnectable().autoconnect(), expecting: "Autoconnect")
        source.send(1)
        source.send(completion: .finished)
    }

    @Test func cancelledSubscriptionsLeaveNoScheduledDeliveries() {
        let source = PassthroughSubject<Int, Never>()
        let scheduler = VirtualTimeScheduler()
        let interval = VirtualTime.Stride.milliseconds(2)
        cancel(source.measureInterval(using: scheduler), expecting: "MeasureInterval")
        cancel(source.debounce(for: interval, scheduler: scheduler), expecting: "Debounce")
        cancel(source.timeout(interval, scheduler: scheduler), expecting: "Timeout")
        cancel(source.throttle(for: interval, scheduler: scheduler, latest: true), expecting: "Throttle")
        cancel(source.collect(.byTime(scheduler, interval)), expecting: "CollectByTime")
        cancel(source.subscribe(on: ImmediateScheduler.shared), expecting: "SubscribeOn")
        source.send(8)
        scheduler.run()
        source.send(completion: .finished)
    }

    @Test func cancellationBeforeStartingWorkDoesNotLoadAURLOrDeliverNotifications() throws {
        let center = NotificationCenter()
        let name = Notification.Name("refresh")
        cancel(center.publisher(for: name), expecting: "NotificationCenter Observer")
        center.post(name: name, object: nil)
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://example.invalid/no-request"))
        cancel(session.dataTaskPublisher(for: url), expecting: "DataTaskPublisher")
        cancel(Future<Int, Never> { $0(.success(2)) }, expecting: "Future")
        cancel([1, 2].publisher, expecting: "Sequence")
        let anonymous = AnySubscriber<Int, Never>()
        let empty = Subscriptions.empty
        anonymous.receive(subscription: empty)
        #expect(anonymous.receive(7) == .none)
        anonymous.receive(completion: .finished)
        empty.cancel()
        #expect(String(describing: empty) == "Empty")
    }

    @Test func operatorsForwardTerminationWhenNoValueMatches() {
        func finish<P: Publisher>(_ publisher: P, _ source: PassthroughSubject<Int, Never>) {
            var finished = 0
            let token = publisher.sink(receiveCompletion: {
                if case .finished = $0 { finished += 1 }
            }, receiveValue: { _ in Issue.record("Unexpected element") })
            source.send(completion: .finished)
            #expect(finished == 1)
            token.cancel()
        }
        let a = PassthroughSubject<Int, Never>()
        finish(a.dropFirst(), a)
        let b = PassthroughSubject<Int, Never>()
        finish(b.tryCompactMap { Optional($0) }, b)
        let c = PassthroughSubject<Int, Never>()
        finish(c.tryRemoveDuplicates(by: ==), c)
        let d = PassthroughSubject<Int, Never>()
        finish(d.prefix(while: { $0 > 0 }), d)
        let e = PassthroughSubject<Int, Never>()
        finish(e.tryPrefix(while: { $0 > 0 }), e)
    }
}
