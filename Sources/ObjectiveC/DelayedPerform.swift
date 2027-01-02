// NSObject's delayed and cross-thread `perform` calls, for `SelectorPerforming` targets. iOS has them on every
// NSObject; Android's Foundation has none.
//
// As with timers, delayed performs made on the main thread run from the main dispatch queue (Android's main
// thread doesn't run a RunLoop); off it they go to the current RunLoop, as on iOS.
import Foundation

extension SelectorPerforming {
    /// Performs `selector` with `argument` after `delay` seconds, on this thread. The target and argument are
    /// retained until it has run or been cancelled. `NSObject.cancelPreviousPerformRequests(withTarget:)`
    /// cancels it.
    public func perform(_ selector: Selector, with argument: Any?, afterDelay delay: TimeInterval) {
        DelayedPerforms.shared.schedule(target: self, selector: selector, argument: argument, delay: delay)
    }

    /// Like `perform(_:with:afterDelay:)`. Differs from iOS: the modes are ignored.
    public func perform(_ selector: Selector, with argument: Any?, afterDelay delay: TimeInterval, inModes modes: [RunLoop.Mode]) {
        perform(selector, with: argument, afterDelay: delay)
    }

    /// Performs `selector` on the main thread: now when called there and `wait` is true, otherwise from the
    /// main queue (waiting for it if `wait`).
    public func performSelector(onMainThread selector: Selector, with argument: Any?, waitUntilDone wait: Bool) {
        if Thread.isMainThread && wait {
            perform(selector, with: argument)
        } else if wait {
            DispatchQueue.main.sync { self.perform(selector, with: argument) }
        } else {
            DispatchQueue.main.async { self.perform(selector, with: argument) }
        }
    }

    /// Like `performSelector(onMainThread:with:waitUntilDone:)`. Differs from iOS: the modes are ignored.
    public func performSelector(onMainThread selector: Selector, with argument: Any?, waitUntilDone wait: Bool, modes: [String]?) {
        performSelector(onMainThread: selector, with: argument, waitUntilDone: wait)
    }

    /// Performs `selector` on `thread`.
    ///
    /// Differs from iOS: only the main thread and the current one can be reached (the current one through its
    /// RunLoop unless `wait`). For another thread the call is reported to `SelectorDispatch.failureHandler` and
    /// made on a background queue instead.
    public func perform(_ selector: Selector, on thread: Thread, with argument: Any?, waitUntilDone wait: Bool) {
        if thread.isMainThread {
            performSelector(onMainThread: selector, with: argument, waitUntilDone: wait)
        } else if thread == Thread.current {
            if wait {
                perform(selector, with: argument)
            } else {
                RunLoop.current.perform { self.perform(selector, with: argument) }
            }
        } else {
            SelectorDispatch.report(.unsupported("\(selector.name) can't be sent to another thread's run loop; it runs on a background queue"))
            if wait {
                DispatchQueue.global().sync { self.perform(selector, with: argument) }
            } else {
                DispatchQueue.global().async { self.perform(selector, with: argument) }
            }
        }
    }

    /// Like `perform(_:on:with:waitUntilDone:)`. Differs from iOS: the modes are ignored.
    public func perform(_ selector: Selector, on thread: Thread, with argument: Any?, waitUntilDone wait: Bool, modes: [String]?) {
        perform(selector, on: thread, with: argument, waitUntilDone: wait)
    }

    /// Performs `selector` on a new thread.
    public func performSelector(inBackground selector: Selector, with argument: Any?) {
        Thread.detachNewThread { self.perform(selector, with: argument) }
    }
}

extension NSObject {
    #if !_runtime(_ObjC)
    /// Cancels every `perform(_:with:afterDelay:)` request of `target` that hasn't run yet.
    public class func cancelPreviousPerformRequests(withTarget target: Any) {
        cancelPreviousSelectorRequests(withTarget: target)
    }
    #endif

    /// Cancels `target`'s `perform(_:with:afterDelay:)` requests for `selector` whose argument equals `argument`
    /// (`==` for hashable values, identity for objects; nil matches nil).
    public class func cancelPreviousPerformRequests(withTarget target: Any, selector: Selector, object argument: Any?) {
        cancelPreviousSelectorRequests(withTarget: target, selector: selector, object: argument)
    }
}

/// Cancels `target`'s `perform(_:with:afterDelay:)` requests: all of them, or those for `selector` with an
/// argument equal to `argument` when a selector is given. `NSObject.cancelPreviousPerformRequests` calls this.
public func cancelPreviousSelectorRequests(withTarget target: Any, selector: Selector? = nil, object argument: Any? = nil) {
    guard type(of: target) is AnyClass else { return }
    DelayedPerforms.shared.cancel(target: target as AnyObject, selector: selector, argument: argument)
}

/// The delayed performs that haven't run yet.
final class DelayedPerforms: @unchecked Sendable {
    static let shared = DelayedPerforms()

    final class Request: @unchecked Sendable {
        let target: SelectorPerforming
        let selector: Selector
        let argument: Any?
        var workItem: DispatchWorkItem?
        var timer: Timer?

        init(target: SelectorPerforming, selector: Selector, argument: Any?) {
            self.target = target
            self.selector = selector
            self.argument = argument
        }
    }

    private let lock = NSLock()
    private var requests: [Request] = []

    func schedule(target: SelectorPerforming, selector: Selector, argument: Any?, delay: TimeInterval) {
        let request = Request(target: target, selector: selector, argument: argument)
        // Only `requests` keeps a pending request (with its target and argument) alive: the work item or timer
        // that runs it holds it weakly, so it's released once it has run or been cancelled.
        let run: () -> Void = { [self, weak request] in
            guard let request, take(request) else { return }
            request.target.perform(request.selector, with: request.argument)
        }
        lock.lock()
        requests.append(request)
        if Thread.isMainThread {
            let item = DispatchWorkItem(block: run)
            request.workItem = item
            lock.unlock()
            DispatchQueue.main.asyncAfter(deadline: .now() + max(delay, 0), execute: item)
        } else {
            let timer = Timer(fire: Date(timeIntervalSinceNow: max(delay, 0)), interval: 0, repeats: false) { _ in run() }
            request.timer = timer
            lock.unlock()
            RunLoop.current.add(timer, forMode: .default)
        }
    }

    /// Removes `request` if it's still pending, returning whether it was.
    private func take(_ request: Request) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let index = requests.firstIndex(where: { $0 === request }) else { return false }
        requests.remove(at: index)
        return true
    }

    func cancel(target: AnyObject, selector: Selector?, argument: Any?) {
        lock.lock()
        var cancelled: [Request] = []
        requests.removeAll { request in
            guard request.target === target else { return false }
            if let selector, request.selector != selector || !Self.equal(request.argument, argument) { return false }
            cancelled.append(request)
            return true
        }
        lock.unlock()
        for request in cancelled {
            request.workItem?.cancel()
            request.timer?.invalidate()
        }
    }

    /// The number of pending requests (for tests).
    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return requests.count
    }

    /// Arguments match when both are nil, equal hashable values, or the same object.
    static func equal(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case (let l?, let r?):
            if let l = l as? AnyHashable, let r = r as? AnyHashable { return l == r }
            if type(of: l) is AnyClass, type(of: r) is AnyClass { return (l as AnyObject) === (r as AnyObject) }
            return false
        default: return false
        }
    }
}
