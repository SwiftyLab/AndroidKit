// Timers with a target and selector, which Android's Foundation lacks (it has only closure timers). The
// target must adopt `SelectorPerforming`; it gets the timer as the sender.
//
// Android's main thread runs the activity's looper, not a RunLoop, so target-selector timers made on the main
// thread run on the main dispatch queue instead: `scheduledTimer`, and on Android also timers made with an
// initializer, which iOS code then adds to `RunLoop.main` (Foundation's `add(_:forMode:)` can't be replaced).
// Off the main thread they go to the thread's RunLoop, as on iOS.
import Foundation

extension Timer {
    /// A timer that performs `selector` on `target` every `interval` seconds (once, unless `repeats`), starting
    /// `interval` seconds from now. Add it to a run loop to start it, or use `scheduledTimer`.
    ///
    /// Differs from iOS: `userInfo` stays nil on timers made with an initializer, as Android's `Timer` can't
    /// store it; read `selectorUserInfo`. On Android, a timer made on the main thread runs from the main dispatch
    /// queue from the start, as if it had been added to `RunLoop.main` (which Android doesn't run): adding it
    /// there, as iOS code does, changes nothing, but one that's never added fires too.
    public convenience init(timeInterval interval: TimeInterval, target: Any, selector: Selector, userInfo: Any?, repeats: Bool) {
        self.init(fireAt: Date(timeIntervalSinceNow: interval), interval: interval, target: target, selector: selector, userInfo: userInfo, repeats: repeats)
    }

    /// A timer that performs `selector` on `target` first at `date`, then every `interval` seconds if `repeats`.
    /// See `init(timeInterval:target:selector:userInfo:repeats:)` for how it differs from iOS.
    public convenience init(fireAt date: Date, interval: TimeInterval, target: Any, selector: Selector, userInfo: Any?, repeats: Bool) {
        self.init(fireAt: date, interval: interval, action: TimerAction(target: target, selector: selector, repeats: repeats), userInfo: userInfo)
    }

    private convenience init(fireAt date: Date, interval: TimeInterval, action: TimerAction, userInfo: Any?) {
        self.init(fire: date, interval: max(interval, 0.0001), repeats: action.repeats) { timer in action.fire(timer) }
        if let userInfo {
            AssociatedObjects.shared.set(owner: self, key: &TimerAction.userInfoKey, value: .init(userInfo, .OBJC_ASSOCIATION_RETAIN))
        }
        if TimerAction.drivesMainThreadTimers && Thread.isMainThread {
            action.drive(self)
        }
    }

    /// Makes a timer like `init(timeInterval:target:selector:userInfo:repeats:)` and starts it: on the main
    /// dispatch queue when called on the main thread, on the current run loop otherwise.
    ///
    /// Differs from iOS, on the main thread: after `invalidate()` the target is let go, and a new `fireDate`
    /// takes effect, within a quarter of a second rather than at once.
    @discardableResult
    public class func scheduledTimer(timeInterval interval: TimeInterval, target: Any, selector: Selector, userInfo: Any?, repeats: Bool) -> Timer {
        let action = TimerAction(target: target, selector: selector, repeats: repeats)
        let timer = Timer(fireAt: Date(timeIntervalSinceNow: interval), interval: interval, action: action, userInfo: userInfo)
        if Thread.isMainThread {
            // On Android the initializer has started it already.
            if !TimerAction.drivesMainThreadTimers { action.drive(timer) }
        } else {
            RunLoop.current.add(timer, forMode: .default)
        }
        return timer
    }

    /// The `userInfo` given to a target-selector timer made here.
    public var selectorUserInfo: Any? { AssociatedObjects.shared.get(owner: self, key: &TimerAction.userInfoKey) }
}

/// What a target-selector timer does when it fires. It retains the target, as iOS does, until a non-repeating
/// timer has fired or a driven timer is found invalidated.
final class TimerAction: @unchecked Sendable {
    nonisolated(unsafe) static var userInfoKey: UInt8 = 0

    /// Whether timers made with an initializer on the main thread run from the main dispatch queue at once: on
    /// Android, whose main thread never runs its RunLoop. Elsewhere they wait to be added to a run loop, as on iOS.
    /// Tests turn it on to check Android's behaviour.
    nonisolated(unsafe) static var drivesMainThreadTimers: Bool = {
        #if os(Android)
        return true
        #else
        return false
        #endif
    }()

    private let lock = NSLock()
    private var target: Any?
    private let selector: Selector
    let repeats: Bool

    init(target: Any, selector: Selector, repeats: Bool) {
        self.target = target
        self.selector = selector
        self.repeats = repeats
        if !(target is SelectorPerforming) {
            SelectorDispatch.report(.unsupported("timer target \(type(of: target)) must adopt SelectorPerforming to get \(selector.name)"))
        }
    }

    func fire(_ timer: Timer) {
        lock.lock()
        let target = self.target
        if !repeats { self.target = nil }
        lock.unlock()
        (target as? SelectorPerforming)?.perform(selector, with: timer)
    }

    func release() {
        lock.lock()
        let target = self.target
        self.target = nil
        lock.unlock()
        withExtendedLifetime(target) {}
    }

    /// How long a driven timer goes without checking whether it was invalidated or its fire date moved.
    static let checkInterval: TimeInterval = 0.25

    /// Fires `timer` from the main dispatch queue at its fire date (read again each time, so moving it works,
    /// and with its tolerance as leeway) until it's invalidated, then lets the target go. Repeating timers
    /// move their fire date on by their interval, skipping fire dates already missed, as a run loop does.
    ///
    /// A run loop the timer is also in may fire it first: that moves a repeating timer's fire date on (and
    /// invalidates a one-shot one), so it isn't fired twice. `invalidate()` and changes to the fire date can't be
    /// observed, so they're noticed when the timer next wakes, which is at most `checkInterval` away.
    func drive(_ timer: Timer) {
        let repeats = self.repeats
        let interval = max(timer.timeInterval, 0.0001)
        let source = DispatchSource.makeTimerSource(queue: .main)
        // Corelibs' DispatchSourceTimer isn't class-bound, so the weak reference goes through AnyObject.
        source.setEventHandler { [weak sourceObject = source as AnyObject, self] in
            guard let source = sourceObject as? DispatchSourceTimer else { return }
            func finish() {
                release()
                source.cancel()
            }
            guard timer.isValid else { return finish() }
            var next = timer.fireDate
            if next.timeIntervalSinceNow <= 0 {
                timer.fire()
                guard repeats, timer.isValid else {
                    timer.invalidate()
                    return finish()
                }
                if timer.fireDate == next {
                    // Unless the action moved it, the next fire date is the first step after now.
                    let missed = max(-next.timeIntervalSinceNow, 0)
                    next += (missed / interval).rounded(.down) * interval + interval
                    timer.fireDate = next
                } else {
                    next = timer.fireDate
                }
            }
            Self.schedule(source, for: timer, at: next)
        }
        // The source keeps itself (and the timer, through its handler) until it's cancelled.
        source.setCancelHandler { withExtendedLifetime(source) {} }
        Self.schedule(source, for: timer, at: timer.fireDate)
        source.resume()
    }

    /// Wakes `source` at `fireDate`, or sooner to check on `timer`.
    private static func schedule(_ source: DispatchSourceTimer, for timer: Timer, at fireDate: Date) {
        let wait = min(max(fireDate.timeIntervalSinceNow, 0), checkInterval)
        let leeway = DispatchTimeInterval.nanoseconds(Int(min(max(timer.tolerance, 0), 60) * 1_000_000_000))
        source.schedule(deadline: .now() + wait, leeway: leeway)
    }
}
