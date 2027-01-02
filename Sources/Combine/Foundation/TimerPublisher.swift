// Timer.publish(every:tolerance:on:in:options:): a connectable publisher of the current date at a fixed interval.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android.
#if !canImport(Darwin)
import Dispatch
import Foundation

extension Timer {
    /// Makes a publisher that sends the current date every `interval` seconds on `runLoop` in `mode`, once
    /// connected. Use `autoconnect()` to start it with the first subscriber.
    ///
    /// On Android the main thread runs Android's looper rather than a `RunLoop`, so a publisher on `RunLoop.main`
    /// ticks on the main dispatch queue (whatever the mode) instead.
    public static func publish(
        every interval: TimeInterval,
        tolerance: TimeInterval? = nil,
        on runLoop: RunLoop,
        in mode: RunLoop.Mode,
        options: RunLoop.SchedulerOptions? = nil
    ) -> TimerPublisher {
        TimerPublisher(interval: interval, tolerance: tolerance, runLoop: runLoop, mode: mode, options: options)
    }

    /// A connectable publisher that sends the date each time its timer fires. It never completes; cancel the
    /// connection to stop the timer. A subscriber without demand misses the ticks it has no demand for.
    public final class TimerPublisher: ConnectablePublisher {
        public typealias Output = Date
        public typealias Failure = Never

        public let interval: TimeInterval
        public let tolerance: TimeInterval?
        public let runLoop: RunLoop
        public let mode: RunLoop.Mode
        public let options: RunLoop.SchedulerOptions?

        private let lock = CombineLock()
        private var subscribers = ConduitList<Date, Never>()
        private var connection: Connection?

        public init(
            interval: TimeInterval,
            tolerance: TimeInterval? = nil,
            runLoop: RunLoop,
            mode: RunLoop.Mode,
            options: RunLoop.SchedulerOptions? = nil
        ) {
            self.interval = interval
            self.tolerance = tolerance
            self.runLoop = runLoop
            self.mode = mode
            self.options = options
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Date, S.Failure == Never {
            let conduit = BroadcastConduit(subscriber) { [weak self] conduit in
                guard let self else { return }
                self.lock.withLock { self.subscribers.remove(conduit) }
            }
            lock.withLock { subscribers.append(conduit) }
            conduit.attach()
        }

        /// Starts the timer, unless it's already running, and returns a cancellable that stops it.
        public func connect() -> Cancellable {
            lock.lock()
            if let connection {
                lock.unlock()
                return connection
            }
            let connection = Connection(publisher: self)
            self.connection = connection
            lock.unlock()
            connection.start()
            return connection
        }

        fileprivate func tick() {
            let conduits = lock.withLock { subscribers.conduits }
            let date = Date()
            for conduit in conduits { conduit.offer(date) }
        }

        fileprivate func disconnect(_ ended: Connection) {
            lock.withLock {
                if connection === ended { connection = nil }
            }
        }
    }
}

extension Timer.TimerPublisher {
    /// One run of the timer, from `connect()` until cancelled. It holds the publisher (and so its subscribers)
    /// until then, so ticks keep reaching them after the code that made the publisher lets go of it.
    fileprivate final class Connection: Cancellable {
        private let lock = CombineLock()
        private var publisher: Timer.TimerPublisher?
        private var stop: (() -> Void)?
        private var isCancelled = false

        init(publisher: Timer.TimerPublisher) {
            self.publisher = publisher
        }

        func start() {
            guard let publisher = lock.withLock({ self.publisher }) else { return }
            let interval = Swift.max(publisher.interval, 0.000_1)
            let leeway = Swift.max(publisher.tolerance ?? 0, 0)
            let stop: () -> Void
            if let queue = publisher.runLoop.mainQueueStandIn {
                let timer = DispatchSource.makeTimerSource(queue: queue)
                let ns = Int(Swift.min(interval * 1_000_000_000, Double(Int.max / 2)))
                timer.schedule(
                    deadline: .now() + .nanoseconds(ns),
                    repeating: .nanoseconds(ns),
                    leeway: .nanoseconds(Int(Swift.min(leeway * 1_000_000_000, Double(Int.max / 2))))
                )
                timer.setEventHandler { [weak self] in self?.fire() }
                timer.resume()
                stop = { timer.cancel() }
            } else {
                let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.fire() }
                timer.tolerance = leeway
                publisher.runLoop.add(timer, forMode: publisher.mode)
                stop = { timer.invalidate() }
            }
            let alreadyCancelled: Bool = lock.withLock {
                guard !isCancelled else { return true }
                self.stop = stop
                return false
            }
            if alreadyCancelled { stop() }
        }

        private func fire() {
            let publisher: Timer.TimerPublisher? = lock.withLock { isCancelled ? nil : self.publisher }
            publisher?.tick()
        }

        func cancel() {
            let ended: (stop: (() -> Void)?, publisher: Timer.TimerPublisher?)? = lock.withLock {
                guard !isCancelled else { return nil }
                isCancelled = true
                defer { self.stop = nil; self.publisher = nil }
                return (self.stop, self.publisher)
            }
            guard let ended else { return }
            ended.stop?()
            ended.publisher?.disconnect(self)
        }
    }
}
#endif
