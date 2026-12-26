// Runtime tests for the Foundation selector APIs: notification observers, target-selector timers and delayed
// performs.
@testable import ObjectiveC
import XCTest

@SelectorTarget
final class Listener: @unchecked Sendable {
    var received: [String] = []
    var timerFires = 0
    var userInfo: Any?
    var onFire: (() -> Void)?
    var deinitialized: (() -> Void)?

    func heard(_ note: Notification) { received.append(note.name.rawValue) }
    func heardObject(_ note: Notification) { received.append("object \(note.name.rawValue)") }
    func tick(_ timer: Timer) {
        timerFires += 1
        userInfo = timer.selectorUserInfo
        onFire?()
    }
    func later(_ value: Any?) {
        received.append("later \(value.map { "\($0)" } ?? "nil")")
        onFire?()
    }

    deinit { deinitialized?() }
}

/// Removes itself from its center in deinit, the usual iOS cleanup.
@SelectorTarget
final class SelfRemovingListener {
    let center: NotificationCenter
    init(center: NotificationCenter, name: Notification.Name) {
        self.center = center
        center.addObserver(self, selector: #Selector(heard(_:)), name: name, object: nil)
    }
    func heard(_ note: Notification) {}
    deinit { center.removeObserver(self) }
}

final class FoundationSelectorTests: XCTestCase {
    let first = Notification.Name("ObjectiveCTests.first")
    let second = Notification.Name("ObjectiveCTests.second")

    override func tearDown() {
        SelectorDispatch.failureHandler = SelectorDispatch.defaultFailureHandler
        super.tearDown()
    }

    // MARK: Notifications

    func testObserverGetsNotifications() {
        let center = NotificationCenter()
        let listener = Listener()
        center.addObserver(listener, selector: #Selector(listener.heard(_:)), name: first, object: nil)
        center.post(name: first, object: nil)
        center.post(name: second, object: nil)
        center.post(name: first, object: self)
        XCTAssertEqual(listener.received, [first.rawValue, first.rawValue])
    }

    func testObjectAndNameFilters() {
        let center = NotificationCenter()
        let listener = Listener()
        let sender = NSObject()
        center.addObserver(listener, selector: #Selector(listener.heardObject(_:)), name: nil, object: sender)
        center.post(name: first, object: sender)
        center.post(name: second, object: sender)
        center.post(name: first, object: NSObject())
        XCTAssertEqual(listener.received, ["object \(first.rawValue)", "object \(second.rawValue)"])
    }

    func testRemoveObserver() {
        let center = NotificationCenter()
        let listener = Listener()
        center.addObserver(listener, selector: #Selector(listener.heard(_:)), name: first, object: nil)
        center.addObserver(listener, selector: #Selector(listener.heard(_:)), name: second, object: nil)
        center.removeObserver(listener, name: second, object: nil)
        center.post(name: first, object: nil)
        center.post(name: second, object: nil)
        XCTAssertEqual(listener.received, [first.rawValue])

        center.removeObserver(listener)
        center.post(name: first, object: nil)
        XCTAssertEqual(listener.received, [first.rawValue])
        XCTAssertEqual(SelectorObservers.shared.count(center: center), 0)
    }

    func testRemoveSelectorObserversForAnyTypedObserver() {
        let center = NotificationCenter()
        let listener = Listener()
        let observer: Any = listener
        center.addObserver(observer, selector: #Selector(listener.heard(_:)), name: first, object: nil)
        center.removeSelectorObservers(observer)
        center.post(name: first, object: nil)
        XCTAssertEqual(listener.received, [])
    }

    func testClosureObserversStillRemovable() {
        let center = NotificationCenter()
        let box = Listener()
        let token = center.addObserver(forName: first, object: nil, queue: nil) { _ in box.received.append("closure") }
        center.post(name: first, object: nil)
        center.removeObserver(token)
        center.post(name: first, object: nil)
        XCTAssertEqual(box.received, ["closure"])
    }

    func testObserverIsNotRetainedAndIsDroppedWhenGone() {
        let center = NotificationCenter()
        var gone = false
        do {
            let listener = Listener()
            listener.deinitialized = { gone = true }
            center.addObserver(listener, selector: #Selector(listener.heard(_:)), name: first, object: nil)
        }
        XCTAssertTrue(gone)
        center.post(name: first, object: nil)
        XCTAssertEqual(SelectorObservers.shared.count(center: center), 0)
    }

    func testRemoveObserverInDeinit() {
        let center = NotificationCenter()
        do { _ = SelfRemovingListener(center: center, name: first) }
        XCTAssertEqual(SelectorObservers.shared.count(center: center), 0)
    }

    func testObserversMustPerformSelectors() {
        var failures: [String] = []
        SelectorDispatch.failureHandler = { failures.append($0.description) }
        let center = NotificationCenter()
        center.addObserver(NSObject(), selector: Selector("heard:"), name: first, object: nil)
        XCTAssertEqual(failures.count, 1)
        XCTAssertEqual(SelectorObservers.shared.count(center: center), 0)
    }

    // MARK: Timers

    func testScheduledTimerFiresOnce() {
        let listener = Listener()
        let fired = expectation(description: "fired")
        listener.onFire = { fired.fulfill() }
        let timer = Timer.scheduledTimer(
            timeInterval: 0.01, target: listener, selector: #Selector(listener.tick(_:)), userInfo: "info", repeats: false
        )
        wait(for: [fired], timeout: 5)
        XCTAssertEqual(listener.timerFires, 1)
        XCTAssertEqual(listener.userInfo as? String, "info")
        XCTAssertFalse(timer.isValid)
    }

    func testRepeatingTimerStopsWhenInvalidated() {
        let listener = Listener()
        let fired = expectation(description: "fired three times")
        fired.expectedFulfillmentCount = 3
        fired.assertForOverFulfill = false
        listener.onFire = { fired.fulfill() }
        let timer = Timer.scheduledTimer(
            timeInterval: 0.01, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: true
        )
        wait(for: [fired], timeout: 5)
        timer.invalidate()
        let count = listener.timerFires
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        XCTAssertEqual(listener.timerFires, count)
        XCTAssertNil(listener.userInfo)
    }

    func testTimerRetainsItsTargetUntilItFires() {
        var gone = false
        let fired = expectation(description: "fired")
        do {
            let listener = Listener()
            listener.deinitialized = { gone = true }
            listener.onFire = { fired.fulfill() }
            Timer.scheduledTimer(timeInterval: 0.01, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: false)
        }
        XCTAssertFalse(gone)
        wait(for: [fired], timeout: 5)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        XCTAssertTrue(gone)
    }

    func testInvalidatedTimerLetsItsTargetGo() {
        var gone = false
        var timer: Timer?
        do {
            let listener = Listener()
            listener.deinitialized = { gone = true }
            timer = Timer.scheduledTimer(timeInterval: 30, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: true)
        }
        timer?.invalidate()
        timer = nil
        // Within the driver's check interval rather than at the next fire, 30 seconds away.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: TimerAction.checkInterval * 2 + 0.1))
        XCTAssertTrue(gone)
    }

    func testMovingTheFireDatePausesAndResumes() {
        let listener = Listener()
        let timer = Timer.scheduledTimer(
            timeInterval: 0.02, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: true
        )
        defer { timer.invalidate() }
        timer.fireDate = .distantFuture
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertEqual(listener.timerFires, 0)

        let fired = expectation(description: "fired after resuming")
        fired.assertForOverFulfill = false
        listener.onFire = { fired.fulfill() }
        timer.fireDate = Date()
        wait(for: [fired], timeout: 5)
        XCTAssertTrue(timer.isValid)
    }

    func testTimerInitializerFiresWhenFired() {
        let listener = Listener()
        let timer = Timer(timeInterval: 10, target: listener, selector: #Selector(listener.tick(_:)), userInfo: 5, repeats: false)
        XCTAssertEqual(timer.selectorUserInfo as? Int, 5)
        timer.fire()
        XCTAssertEqual(listener.timerFires, 1)
        XCTAssertEqual(listener.userInfo as? Int, 5)
    }

    func testTimerOnABackgroundRunLoop() {
        let listener = Listener()
        let fired = expectation(description: "fired")
        listener.onFire = { fired.fulfill() }
        let thread = Thread {
            Timer.scheduledTimer(timeInterval: 0.01, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: false)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        }
        thread.start()
        wait(for: [fired], timeout: 5)
        XCTAssertEqual(listener.timerFires, 1)
    }

    // MARK: Delayed performs

    func testPerformAfterDelay() {
        let listener = Listener()
        let fired = expectation(description: "performed")
        listener.onFire = { fired.fulfill() }
        listener.perform(#Selector(listener.later(_:)), with: 3, afterDelay: 0.01)
        XCTAssertEqual(listener.received, [])
        wait(for: [fired], timeout: 5)
        XCTAssertEqual(listener.received, ["later 3"])
        XCTAssertEqual(DelayedPerforms.shared.count, 0)
    }

    func testCancelPreviousPerformRequests() {
        let listener = Listener()
        let fired = expectation(description: "performed")
        listener.onFire = { fired.fulfill() }
        listener.perform(#Selector(listener.later(_:)), with: 1, afterDelay: 0.02)
        listener.perform(#Selector(listener.later(_:)), with: 2, afterDelay: 0.02)
        listener.perform(#Selector(listener.later(_:)), with: "x", afterDelay: 0.05)
        NSObject.cancelPreviousPerformRequests(withTarget: listener, selector: #Selector(listener.later(_:)), object: 1)
        XCTAssertEqual(DelayedPerforms.shared.count, 2)
        cancelPreviousSelectorRequests(withTarget: listener, selector: #Selector(listener.later(_:)), object: 2)
        wait(for: [fired], timeout: 5)
        XCTAssertEqual(listener.received, ["later x"])

        listener.perform(#Selector(listener.later(_:)), with: nil, afterDelay: 0.01)
        cancelPreviousSelectorRequests(withTarget: listener)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        XCTAssertEqual(listener.received, ["later x"])
        XCTAssertEqual(DelayedPerforms.shared.count, 0)
    }

    func testDelayedPerformLetsItsTargetAndArgumentGo() {
        weak var weakTarget: Listener?
        weak var weakArgument: NSObject?
        let fired = expectation(description: "performed")
        do {
            let listener = Listener()
            let argument = NSObject()
            weakTarget = listener
            weakArgument = argument
            listener.onFire = { fired.fulfill() }
            listener.perform(#Selector(listener.later(_:)), with: argument, afterDelay: 0.01)
        }
        XCTAssertNotNil(weakTarget, "retained until it runs")
        wait(for: [fired], timeout: 5)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        XCTAssertNil(weakTarget)
        XCTAssertNil(weakArgument)

        do {
            let listener = Listener()
            weakTarget = listener
            listener.perform(#Selector(listener.later(_:)), with: nil, afterDelay: 0.05)
            cancelPreviousSelectorRequests(withTarget: listener)
        }
        XCTAssertNil(weakTarget, "released when cancelled")
    }

    func testPerformOnMainThread() {
        let listener = Listener()
        listener.performSelector(onMainThread: #Selector(listener.later(_:)), with: "now", waitUntilDone: true)
        XCTAssertEqual(listener.received, ["later now"])

        let fired = expectation(description: "performed")
        listener.onFire = { fired.fulfill() }
        DispatchQueue.global().async {
            // Corelibs spells the main thread `Thread.mainThread`; its `Thread.main` is only the instance method main().
            #if canImport(Darwin)
            let mainThread = Thread.main
            #else
            let mainThread = Thread.mainThread
            #endif
            listener.perform(#Selector(listener.later(_:)), on: mainThread, with: "queued", waitUntilDone: false)
        }
        wait(for: [fired], timeout: 5)
        XCTAssertEqual(listener.received, ["later now", "later queued"])
    }
}
