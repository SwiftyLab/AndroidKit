import Foundation
import ObjectiveC
import Testing

@Suite struct SelectorDeliveryJourneyTests {
    private final class Target: SelectorPerforming {
        let receive: (Selector, Any?) -> Void

        init(_ receive: @escaping (Selector, Any?) -> Void) {
            self.receive = receive
        }

        func perform(_ selector: Selector, with sender: Any?) {
            receive(selector, sender)
        }
    }

    @Test func cancellingAllModesReleasesOnlyTheSelectedTargetsArguments() {
        let first = Target { _, _ in Issue.record("Cancelled request delivered") }
        let second = Target { _, _ in Issue.record("Cancelled request delivered") }
        defer {
            NSObject.cancelPreviousPerformRequests(withTarget: first)
            NSObject.cancelPreviousPerformRequests(withTarget: second)
        }
        weak var search: NSObject?
        weak var preview: NSObject?
        weak var unrelated: NSObject?
        do {
            let a = NSObject(), b = NSObject(), c = NSObject()
            search = a
            preview = b
            unrelated = c
            first.perform("search:", with: a, afterDelay: 3600, inModes: [.default])
            first.perform("preview:", with: b, afterDelay: 3600, inModes: [.common])
            second.perform("search:", with: c, afterDelay: 3600, inModes: [.default, .common])
        }
        #expect(search != nil && preview != nil && unrelated != nil)
        NSObject.cancelPreviousPerformRequests(withTarget: first)
        #expect(search == nil && preview == nil && unrelated != nil)
        NSObject.cancelPreviousPerformRequests(withTarget: second)
        #expect(unrelated == nil)
    }

    @Test func workerDeliversProgressThenPublishesResult() async {
        let events: [String] = await withCheckedContinuation { done in
            let worker = Target { selector, argument in
                var recorded = [selector.name, Thread.isMainThread ? "main" : "worker"]
                let listener = Target { step, value in
                    recorded.append(step.name + (value as? String ?? "missing"))
                }
                listener.perform("parse:", on: Thread.current, with: argument, waitUntilDone: true, modes: ["default"])
                recorded.append("parsed")
                listener.performSelector(onMainThread: "display:", with: argument, waitUntilDone: true, modes: nil)
                done.resume(returning: recorded)
            }
            worker.performSelector(inBackground: "fetch:", with: "result")
        }
        #expect(events == ["fetch:", "worker", "parse:result", "parsed", "display:result"])
    }
}
