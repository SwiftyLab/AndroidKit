// Publishers.Multicast, multicast(_:) and multicast(subject:): one upstream subscription shared through a subject,
// started by connect().

extension Publishers {
    /// A connectable publisher that sends the upstream's values to all its subscribers through one subject.
    ///
    /// The subject is made by `createSubject` the first time it's needed, and only once. Subscribers attach to it;
    /// the upstream is subscribed only when `connect()` is called. Calling `connect()` while connected returns the
    /// same connection; after it's cancelled, `connect()` subscribes to the upstream again (same subject).
    public final class Multicast<Upstream: Publisher, SubjectType: Subject>: ConnectablePublisher
    where SubjectType.Output == Upstream.Output, SubjectType.Failure == Upstream.Failure {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let createSubject: () -> SubjectType

        private let lock = CombineLock()
        private var subject: SubjectType?
        private var connection: MulticastConnection?

        public init(upstream: Upstream, createSubject: @escaping () -> SubjectType) {
            self.upstream = upstream
            self.createSubject = createSubject
        }

        /// The subject, made on first use. `createSubject` runs outside the lock; if two threads race, the first
        /// subject stored wins.
        private var lazySubject: SubjectType {
            if let subject = lock.withLock({ subject }) { return subject }
            let made = createSubject()
            return lock.withLock {
                if let subject { return subject }
                subject = made
                return made
            }
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            lazySubject.subscribe(subscriber)
        }

        public func connect() -> Cancellable {
            let subject = lazySubject
            let (connection, isNew): (MulticastConnection, Bool) = lock.withLock {
                if let connection { return (connection, false) }
                let made = MulticastConnection { [weak self] in self?.disconnected($0) }
                connection = made
                return (made, true)
            }
            if isNew { connection.attach(upstream.subscribe(subject)) }
            return connection
        }

        private func disconnected(_ connection: MulticastConnection) {
            lock.withLock {
                if self.connection === connection { self.connection = nil }
            }
        }
    }
}

/// The handle `Multicast.connect()` returns: cancelling it cancels the upstream subscription feeding the subject.
final class MulticastConnection: Cancellable {
    private let lock = CombineLock()
    private var upstream: AnyCancellable?
    private var isCancelled = false
    private var onCancel: ((MulticastConnection) -> Void)?

    init(onCancel: @escaping (MulticastConnection) -> Void) {
        self.onCancel = onCancel
    }

    /// Stores the subscription feeding the subject, or cancels it straight away if the connection was cancelled
    /// while it was being made.
    func attach(_ upstream: AnyCancellable) {
        let cancelled: Bool = lock.withLock {
            if !isCancelled { self.upstream = upstream }
            return isCancelled
        }
        if cancelled { upstream.cancel() }
    }

    func cancel() {
        let (upstream, onCancel): (AnyCancellable?, ((MulticastConnection) -> Void)?) = lock.withLock {
            guard !isCancelled else { return (nil, nil) }
            isCancelled = true
            defer {
                self.upstream = nil
                self.onCancel = nil
            }
            return (self.upstream, self.onCancel)
        }
        onCancel?(self)
        upstream?.cancel()
    }
}

extension Publisher {
    /// Shares this publisher through a subject made by `createSubject` (called once, when first needed). Call
    /// `connect()` on the result to start it.
    public func multicast<S: Subject>(_ createSubject: @escaping () -> S) -> Publishers.Multicast<Self, S>
    where S.Failure == Failure, S.Output == Output {
        Publishers.Multicast(upstream: self, createSubject: createSubject)
    }

    /// Shares this publisher through `subject`. Call `connect()` on the result to start it.
    public func multicast<S: Subject>(subject: S) -> Publishers.Multicast<Self, S>
    where S.Failure == Failure, S.Output == Output {
        Publishers.Multicast(upstream: self) { subject }
    }
}
