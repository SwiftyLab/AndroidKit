// Threads that start by performing a selector, which Android's Foundation lacks (it has only closure threads). The
// target must adopt `SelectorPerforming`; it gets the argument as the sender.
import Foundation

extension Thread {
    /// Starts a new thread that performs `selector` on `target` with `argument`. The target and argument are
    /// retained until the thread finishes, as on iOS.
    public class func detachNewThreadSelector(_ selector: Selector, toTarget target: Any, with argument: Any?) {
        let call = SelectorCall(target: target, selector: selector, argument: argument)
        Thread.detachNewThread { call.run() }
    }

    /// A thread that performs `selector` on `target` with `argument` once started. The target and argument are
    /// retained until the thread finishes.
    public convenience init(target: Any, selector: Selector, object argument: Any?) {
        let call = SelectorCall(target: target, selector: selector, argument: argument)
        self.init { call.run() }
    }
}

/// A selector to perform later, on another thread: the target and argument are only handed over, never shared.
private final class SelectorCall: @unchecked Sendable {
    let target: Any
    let selector: Selector
    let argument: Any?

    init(target: Any, selector: Selector, argument: Any?) {
        self.target = target
        self.selector = selector
        self.argument = argument
        if !(target is SelectorPerforming) {
            SelectorDispatch.report(.unsupported("thread target \(type(of: target)) must adopt SelectorPerforming to get \(selector.name)"))
        }
    }

    func run() {
        (target as? SelectorPerforming)?.perform(selector, with: argument)
    }
}
