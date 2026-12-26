// `NotificationCenter.notifications(named:object:)`, the async sequence of notifications iOS 15's Foundation has and
// Android's lacks.
import Foundation

extension NotificationCenter {
    /// The notifications of one name (and, optionally, one sender) that a center posts, as an async sequence.
    ///
    /// As on iOS, the observation starts when the sequence is made, not when it is iterated: notifications posted in
    /// between are buffered and delivered in order. It ends when the sequence and its iterators are released. An
    /// iteration whose task is cancelled ends with `nil`.
    public struct Notifications: AsyncSequence, Sendable {
        public typealias Element = Notification
        public typealias Failure = Never

        fileprivate let observation: NotificationObservation

        /// Iterates the sequence. Its iterators share one buffer, so each notification reaches only one of them.
        public final class Iterator: AsyncIteratorProtocol {
            public typealias Element = Notification
            public typealias Failure = Never

            fileprivate let observation: NotificationObservation

            fileprivate init(observation: NotificationObservation) {
                self.observation = observation
            }

            /// The next notification, waiting until one is posted, or `nil` once the task is cancelled.
            public func next() async -> Notification? {
                await observation.next()
            }
        }

        public func makeAsyncIterator() -> Iterator {
            Iterator(observation: observation)
        }
    }

    /// The notifications named `name` that this center posts, from `object` or (if nil) from any sender.
    public func notifications(named name: Notification.Name, object: (any AnyObject & Sendable)? = nil) -> Notifications {
        Notifications(observation: NotificationObservation(center: self, name: name, object: object))
    }
}

/// The observer behind a `Notifications` sequence: it buffers what is posted until an iterator asks for it, and
/// stops observing when it is released.
fileprivate final class NotificationObservation: @unchecked Sendable {
    private let lock = NSLock()
    private let center: NotificationCenter
    private var token: (any NSObjectProtocol)?
    private var buffered: [Notification] = []
    /// The iterations waiting for a notification, oldest first, by a number that lets cancellation find its own.
    private var waiting: [(id: Int, continuation: CheckedContinuation<Notification?, Never>)] = []
    private var nextID = 0

    init(center: NotificationCenter, name: Notification.Name, object: AnyObject?) {
        self.center = center
        token = center.addObserver(forName: name, object: object, queue: nil) { [weak self] notification in
            self?.deliver(notification)
        }
    }

    deinit {
        if let token { center.removeObserver(token) }
    }

    private func deliver(_ notification: Notification) {
        lock.lock()
        if waiting.isEmpty {
            buffered.append(notification)
            lock.unlock()
        } else {
            let waiter = waiting.removeFirst()
            lock.unlock()
            waiter.continuation.resume(returning: notification)
        }
    }

    func next() async -> Notification? {
        let id = lock.withLock {
            defer { nextID += 1 }
            return nextID
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Notification?, Never>) in
                lock.lock()
                if Task.isCancelled {
                    lock.unlock()
                    continuation.resume(returning: nil)
                } else if !buffered.isEmpty {
                    let notification = buffered.removeFirst()
                    lock.unlock()
                    continuation.resume(returning: notification)
                } else {
                    waiting.append((id, continuation))
                    lock.unlock()
                }
            }
        } onCancel: {
            lock.lock()
            let index = waiting.firstIndex { $0.id == id }
            let waiter = index.map { waiting.remove(at: $0) }
            lock.unlock()
            waiter?.continuation.resume(returning: nil)
        }
    }
}
