import Dispatch
import Foundation
import UIKitPlatform

/// Watches the device's network and reports each change of path to `pathUpdateHandler` on the queue given to
/// `start(queue:)`.
///
/// On Android the paths come from `ConnectivityManager`'s default network callback (AndroidJNIServices, with
/// the `ACCESS_NETWORK_STATE` permission). Without those services (no Java helper, the permission missing, or
/// off Android) a monitor reads the interfaces that are up from `getifaddrs` when it starts and whenever
/// `currentPath` is read, and reports no changes.
public final class NWPathMonitor: @unchecked Sendable, CustomDebugStringConvertible {
    /// Called on the monitor's queue with the first path after `start(queue:)`, then with every change.
    public var pathUpdateHandler: (@Sendable (_ newPath: NWPath) -> Void)? {
        get { lock.withLock { updateHandler } }
        set { lock.withLock { updateHandler = newValue } }
    }

    /// Called on the monitor's queue once, after `cancel()`.
    public var cancelHandler: (@Sendable () -> Void)? {
        get { lock.withLock { cancelled } }
        set { lock.withLock { cancelled = newValue } }
    }

    /// The latest path: the last one reported once the monitor started, else what the system says now.
    public var currentPath: NWPath {
        get {
            if let path = lock.withLock({ latest }) { return path }
            return makePath(from: source()?.currentPath() ?? InterfaceScan.snapshot())
        }
        set { lock.withLock { latest = newValue } }
    }

    /// The queue the monitor was started on, or nil before `start(queue:)`.
    public var queue: DispatchQueue? { lock.withLock { startedQueue } }

    private let requiredType: NWInterface.InterfaceType?
    private let prohibitedTypes: [NWInterface.InterfaceType]
    private let lock = NSLock()
    private var updateHandler: (@Sendable (NWPath) -> Void)?
    private var cancelled: (@Sendable () -> Void)?
    private var latest: NWPath?
    private var startedQueue: DispatchQueue?
    private var observation: (service: any ConnectivityService, token: Int)?
    private var isCancelled = false

    /// The service the monitor watches; tests replace it.
    var source: () -> (any ConnectivityService)? = { NetworkServices.connectivity }

    /// Watches every interface.
    public init() {
        requiredType = nil
        prohibitedTypes = []
    }

    /// Watches one kind of interface: paths are satisfied only over it.
    public init(requiredInterfaceType: NWInterface.InterfaceType) {
        requiredType = requiredInterfaceType
        prohibitedTypes = []
    }

    /// Watches every interface but these.
    public init(prohibitedInterfaceTypes: [NWInterface.InterfaceType]) {
        requiredType = nil
        prohibitedTypes = prohibitedInterfaceTypes
    }

    private init(required: NWInterface.InterfaceType?, prohibited: [NWInterface.InterfaceType],
                 source: @escaping () -> (any ConnectivityService)?) {
        requiredType = required
        prohibitedTypes = prohibited
        self.source = source
    }

    deinit {
        if let observation { observation.service.removeObserver(observation.token) }
    }

    /// Starts watching; the first path arrives on `queue` soon after. Starting again, or after `cancel()`,
    /// does nothing.
    public func start(queue: DispatchQueue) {
        let begin = lock.withLock { () -> Bool in
            guard startedQueue == nil, !isCancelled else { return false }
            startedQueue = queue
            return true
        }
        guard begin else { return }
        let service = source()
        let first = makePath(from: service?.currentPath() ?? InterfaceScan.snapshot())
        lock.withLock { latest = first }
        queue.async { [weak self] in self?.deliver(first, force: true) }
        guard let service else { return }
        let token = service.addObserver { [weak self] snapshot in
            guard let self else { return }
            let path = self.makePath(from: snapshot)
            let target = self.lock.withLock { () -> DispatchQueue? in
                guard !self.isCancelled else { return nil }
                self.latest = path
                return self.startedQueue
            }
            target?.async { [weak self] in self?.deliver(path, force: false) }
        }
        let keep = lock.withLock { () -> Bool in
            guard !isCancelled else { return false }
            observation = (service, token)
            return true
        }
        if !keep { service.removeObserver(token) }
    }

    /// Stops watching. No paths are reported after it, and `cancelHandler` is called on the queue.
    public func cancel() {
        let (observation, queue, handler) = lock.withLock { () -> ((any ConnectivityService, Int)?, DispatchQueue?, (@Sendable () -> Void)?)? in
            guard !isCancelled else { return nil }
            isCancelled = true
            let current = self.observation
            self.observation = nil
            return (current, startedQueue, cancelled)
        } ?? (nil, nil, nil)
        if let observation { observation.0.removeObserver(observation.1) }
        if let handler {
            if let queue { queue.async(execute: handler) } else { handler() }
        }
    }

    /// Reports a path on the monitor's queue, unless it's the one reported last (paths repeat when only a
    /// detail the path doesn't carry changed) or the monitor was cancelled.
    private func deliver(_ path: NWPath, force: Bool) {
        let handler = lock.withLock { () -> (@Sendable (NWPath) -> Void)? in
            guard !isCancelled else { return nil }
            if !force, let reported, reported == path { return nil }
            reported = path
            latest = path
            return updateHandler
        }
        handler?(path)
    }

    private var reported: NWPath?

    public var debugDescription: String {
        var text = "NWPathMonitor"
        if let requiredType { text += " requiring \(requiredType)" }
        if !prohibitedTypes.isEmpty { text += " prohibiting \(prohibitedTypes)" }
        return text
    }

    private func makePath(from snapshot: NetworkPathSnapshot) -> NWPath {
        NWPath(snapshot, required: requiredType, prohibited: prohibitedTypes)
    }
}

extension NWPathMonitor: AsyncSequence {
    public typealias Element = NWPath
    public typealias AsyncIterator = NWPathMonitor.Iterator

    /// The paths: the current one, then each change. Every iteration watches with a monitor of its own, of the
    /// same interface types, started on its own queue and cancelled when iteration ends, so iterating leaves this
    /// monitor (its handler, and whether it's started) alone, and two iterations don't share one.
    public struct Iterator: AsyncIteratorProtocol {
        fileprivate var base: AsyncStream<NWPath>.Iterator
        public mutating func next() async -> NWPath? { await base.next() }
    }

    public func makeAsyncIterator() -> Iterator {
        let monitor = NWPathMonitor(required: requiredType, prohibited: prohibitedTypes, source: source)
        let stream = AsyncStream<NWPath> { continuation in
            monitor.pathUpdateHandler = { continuation.yield($0) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "Network.NWPathMonitor"))
        }
        return Iterator(base: stream.makeAsyncIterator())
    }
}
