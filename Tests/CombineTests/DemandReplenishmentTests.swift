import Combine
import Foundation
import Testing

@Suite struct DemandReplenishmentTests {
    @Test func downstreamDemandReplenishesCountAndTimeWindows() {
        let scheduler = VirtualTimeScheduler()
        let interval = VirtualTime.Stride.milliseconds(10)
        let source = PassthroughSubject<Int, TestError>()
        let arrays = RecordingSubscriber<[Int], TestError>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        source.collect(.byTimeOrCount(scheduler, interval, 2)).subscribe(arrays)
        source.send(1)
        source.send(2)
        source.send(3)
        scheduler.advance(by: interval)
        source.send(4)
        source.send(5)
        source.send(completion: .finished)
        #expect(arrays.values == [[1, 2], [3], [4, 5]])
        #expect(arrays.completions == [.finished])
    }

    @Test func debounceAndThrottleCanContinueWithOneOutstandingRequest() {
        let scheduler = VirtualTimeScheduler()
        let interval = VirtualTime.Stride.milliseconds(5)
        let source = PassthroughSubject<Int, Never>()
        let quiet = RecordingSubscriber<Int, Never>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        let limited = RecordingSubscriber<Int, Never>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        source.debounce(for: interval, scheduler: scheduler).subscribe(quiet)
        source.throttle(for: interval, scheduler: scheduler, latest: true).subscribe(limited)
        for value in 1...3 {
            source.send(value)
            scheduler.advance(by: interval)
        }
        #expect(quiet.values == [1, 2, 3])
        #expect(limited.values == quiet.values)
        quiet.cancel()
        limited.cancel()
        #expect(scheduler.pendingCount == 0)
    }

    @Test func prefixDemandTransfersToTheSuffixWithoutASecondSubscription() {
        let first = PassthroughSubject<Int, TestError>()
        let second = PassthroughSubject<Int, TestError>()
        let observer = RecordingSubscriber<Int, TestError>(initialDemand: .max(1), demandPerValue: { _ in .max(1) })
        first.append(second).subscribe(observer)
        first.send(1)
        first.send(completion: .finished)
        second.send(2)
        second.send(3)
        second.send(completion: .finished)
        #expect(observer.events == [.subscription, .value(1), .value(2), .value(3), .completion(.finished)])
    }

    @Test func workerRunLoopDrivesPublishersAndOneShotAndRepeatingTasks() async {
        let delivered: [Int] = await withCheckedContinuation { completion in
            Thread.detachNewThread {
                let loop = RunLoop.current
                var events: Set<Int> = []
                loop.schedule(after: loop.now, tolerance: .zero, options: nil) { events.insert(1) }
                let repeatTask = loop.schedule(after: loop.now, interval: .milliseconds(5), tolerance: .zero,
                                               options: nil) { events.insert(2) }
                let publisher = Timer.publish(every: 0.01, on: loop, in: .default)
                let receiver = publisher.sink { _ in events.insert(3) }
                let connection = publisher.connect()
                let deadline = Date().addingTimeInterval(3)
                while events.count < 3, Date() < deadline {
                    _ = loop.run(mode: .default, before: deadline)
                }
                connection.cancel()
                receiver.cancel()
                repeatTask.cancel()
                completion.resume(returning: events.sorted())
            }
        }
        #expect(delivered == [1, 2, 3])
    }

    @Test func publishingAcrossRegistryCleanupKeepsEveryLiveBinding() {
        final class ProgressModel: ObservableObject {
            @Published var count = 0
        }
        let models = (0..<140).map { _ in ProgressModel() }
        let publishers = models.map(\.objectWillChange)
        let source = PassthroughSubject<Int, Never>()
        source.assign(to: &models[0].$count)
        source.send(4)
        source.send(completion: .finished)
        #expect(models[0].count == 4)
        #expect(models.dropFirst().allSatisfy { $0.count == 0 })
        for (model, publisher) in zip(models, publishers) {
            #expect(model.objectWillChange === publisher)
        }
    }
}
