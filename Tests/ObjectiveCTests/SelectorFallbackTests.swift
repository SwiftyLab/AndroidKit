import Foundation
import ObjectiveC
import Testing

@Suite struct SelectorFallbackTests {
    private final class Observer: SelectorPerforming {
        let receive: (String) -> Void
        init(_ receive: @escaping (String) -> Void) { self.receive = receive }
        func perform(_ selector: Selector, with sender: Any?) { receive(selector.name) }
    }

    @Test func removingOneSenderKeepsTheOtherSenderAndWildcard() {
        let center = NotificationCenter()
        let name = Notification.Name("completed")
        let first = NSObject(), second = NSObject()
        var events: [String] = []
        let observer = Observer { events.append($0) }
        defer { center.removeObserver(observer) }
        center.addObserver(observer, selector: "first:", name: name, object: first)
        center.addObserver(observer, selector: "second:", name: name, object: second)
        center.addObserver(observer, selector: "either:", name: name, object: nil)
        center.removeObserver(observer, name: name, object: first)
        center.post(name: name, object: first)
        #expect(events == ["either:"])
        center.post(name: name, object: second)
        #expect(events.sorted() == ["either:", "either:", "second:"])
    }

    @Test func workerRunLoopDeliversDeferredSelectors() async {
        let delivered: [String] = await withCheckedContinuation { completion in
            Thread.detachNewThread {
                var events: [String] = []
                let target = Observer { events.append($0) }
                target.perform("next:", on: .current, with: nil, waitUntilDone: false)
                target.perform("timer:", with: nil, afterDelay: 0)
                let limit = Date(timeIntervalSinceNow: 5)
                while events.count < 2 && Date() < limit {
                    if !RunLoop.current.run(mode: .default, before: limit) { break }
                }
                completion.resume(returning: events)
            }
        }
        #expect(delivered.sorted() == ["next:", "timer:"])
    }

    @Test func otherThreadsUseTheBackgroundQueue() async {
        let other = Thread {}
        var synchronous: String?
        let observer = Observer { synchronous = $0 }
        observer.perform("sync:", on: other, with: nil, waitUntilDone: true)
        #expect(synchronous == "sync:")
        let name: String = await withCheckedContinuation { result in
            let target = Observer { result.resume(returning: $0) }
            target.perform("async:", on: other, with: nil, waitUntilDone: false)
        }
        #expect(name == "async:")
    }
}
