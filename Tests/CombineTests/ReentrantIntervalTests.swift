import Combine
import Testing

@Suite struct ReentrantIntervalTests {
    private final class Clock: Scheduler {
        typealias SchedulerTimeType = VirtualTime
        typealias SchedulerOptions = String
        let base = VirtualTimeScheduler(now: VirtualTime(5_000_000))
        var firstRead: (() -> Void)?

        var now: VirtualTime {
            let callback = firstRead
            firstRead = nil
            callback?()
            return base.now
        }

        var minimumTolerance: VirtualTime.Stride { base.minimumTolerance }

        func schedule(options: String?, _ action: @escaping () -> Void) {
            base.schedule(options: options, action)
        }

        func schedule(after date: VirtualTime, tolerance: VirtualTime.Stride, options: String?,
                      _ action: @escaping () -> Void) {
            base.schedule(after: date, tolerance: tolerance, options: options, action)
        }

        func schedule(after date: VirtualTime, interval: VirtualTime.Stride, tolerance: VirtualTime.Stride,
                      options: String?, _ action: @escaping () -> Void) -> Cancellable {
            base.schedule(after: date, interval: interval, tolerance: tolerance, options: options, action)
        }
    }

    @Test func measuringAnEarlyCallbackDoesNotSkewLaterIntervalsOrDemand() {
        let source = ManualPublisher<Int, TestError>()
        let clock = Clock()
        let receiver = RecordingSubscriber<VirtualTime.Stride, TestError>(initialDemand: .max(1))
        // Model a misbehaving callback source which pushes while the scheduler
        // is still reading the subscription's start time, before initial demand.
        clock.firstRead = { source.send(0) }
        source.measureInterval(using: clock).subscribe(receiver)
        #expect(receiver.values == [.nanoseconds(0)])
        #expect(source.subscription?.requested == [.max(1)])
        clock.base.advance(by: .milliseconds(7))
        source.send(1)
        source.send(completion: .finished)
        source.send(2)
        #expect(receiver.values == [.nanoseconds(0), .milliseconds(7)])
        #expect(receiver.completions == [.finished])
    }
}
