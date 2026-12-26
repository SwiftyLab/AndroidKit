// NotificationCenter.publisher(for:object:): a publisher of the notifications a center posts.
//
// On Apple platforms Foundation already declares these members for Apple's own Combine, so they're compiled only
// where it doesn't: Linux and Android.
#if !canImport(Darwin)
import Foundation

extension NotificationCenter {
    /// Makes a publisher that sends each notification named `name` (from `object`, if given) that this center
    /// posts.
    public func publisher(for name: Notification.Name, object: AnyObject? = nil) -> NotificationCenter.Publisher {
        NotificationCenter.Publisher(center: self, name: name, object: object)
    }

    /// A publisher of the notifications a center posts with one name. Each subscriber gets its own observer,
    /// added when it subscribes and removed when it cancels. Notifications arrive on the posting thread; one that
    /// is posted while the subscriber has no demand is dropped. It never completes.
    public struct Publisher: _PublisherProtocol, Equatable {
        public typealias Output = Notification
        public typealias Failure = Never

        public let center: NotificationCenter
        public let name: Notification.Name
        public let object: AnyObject?

        public init(center: NotificationCenter, name: Notification.Name, object: AnyObject? = nil) {
            self.center = center
            self.name = name
            self.object = object
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Notification, S.Failure == Never {
            let subscription = NotificationSubscription(downstream: subscriber)
            subscription.observe(center: center, name: name, object: object)
            subscriber.receive(subscription: subscription)
        }

        public static func == (lhs: Publisher, rhs: Publisher) -> Bool {
            lhs.center === rhs.center && lhs.name == rhs.name && lhs.object === rhs.object
        }
    }
}

/// A notification observer that forwards to one subscriber as its demand allows.
private final class NotificationSubscription<Downstream: Subscriber>: Subscription, CustomStringConvertible,
    @unchecked Sendable
where Downstream.Input == Notification, Downstream.Failure == Never {
    private let lock = CombineLock()
    private let deliveryLock = CombineRecursiveLock()
    private var downstream: Downstream?
    private var demand = DemandCounter()
    private var observer: (center: NotificationCenter, token: NSObjectProtocol)?

    init(downstream: Downstream) {
        self.downstream = downstream
    }

    var description: String { "NotificationCenter Observer" }

    func observe(center: NotificationCenter, name: Notification.Name, object: AnyObject?) {
        let token = center.addObserver(forName: name, object: object, queue: nil) { [weak self] notification in
            self?.deliver(notification)
        }
        let keep: Bool = lock.withLock {
            guard downstream != nil else { return false }
            observer = (center, token)
            return true
        }
        if !keep { center.removeObserver(token) }
    }

    private func deliver(_ notification: Notification) {
        deliveryLock.lock()
        defer { deliveryLock.unlock() }
        let target: Downstream? = lock.withLock {
            guard let downstream, demand.consumeOne() else { return nil }
            return downstream
        }
        guard let target else { return }
        let more = target.receive(notification)
        guard more > 0 else { return }
        lock.withLock { if downstream != nil { demand.add(more) } }
    }

    func request(_ more: Subscribers.Demand) {
        guard more > 0 else { return }
        lock.withLock { if downstream != nil { demand.add(more) } }
    }

    func cancel() {
        let observer: (center: NotificationCenter, token: NSObjectProtocol)? = lock.withLock {
            downstream = nil
            defer { self.observer = nil }
            return self.observer
        }
        if let observer { observer.center.removeObserver(observer.token) }
    }
}
#endif
