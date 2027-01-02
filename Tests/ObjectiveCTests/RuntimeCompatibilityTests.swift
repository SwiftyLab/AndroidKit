// Runtime tests for the rest of what the ObjC runtime gives NSObjects on iOS: `responds(to:)`, key-value coding and
// observing, `#KeyPath`, threads and main-thread timers that start from a selector.
@testable import ObjectiveC
import XCTest

final class Coded: NSObject, NSCoding {
    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) {}
}

final class Part {
    var name = "wheel"
    lazy var spare: String = "spare " + name
}

/// Declares a getter by name, as UIKit's cells declare `contentView`.
class Framed: NSObject, _SelectorRespondingClass {
    static var _respondedSelectorNames: Set<String> { ["frameView"] }
}

@SelectorTarget
final class FramedPanel: Framed {
    func ping() {}
}

struct Size {
    var width = 3
    var height = 4
}

@SelectorTarget
class Panel: NSObject {
    var title: String = "panel"
    var subtitle: String?
    weak var delegate: AnyObject?
    var part = Part()
    var size = Size()
    private var hidden: Int = 7
    var computed: Int { hidden * 2 }
    var ran: [String] = []

    func refresh(_ sender: Any?) { ran.append("refresh") }
}

@SelectorTarget
final class Worker: @unchecked Sendable {
    var onRun: ((Any?, Bool) -> Void)?
    func work(_ argument: Any?) { onRun?(argument, Thread.isMainThread) }
}

/// Announces its changes, as UIKit's scroll view does.
final class Gauge: NSObject, KeyValueCodingUndefinedKeys {
    var level = 0 {
        didSet { KeyValueObservers.didChange(self, key: "level", from: oldValue, to: level) }
    }
    var label = "" {
        didSet { didChangeValue(forKey: "label") }
    }
    var extra: [String: Any] = [:]

    func value(forUndefinedKey key: String) -> Any? { extra[key] }
    func setValue(_ value: Any?, forUndefinedKey key: String) { extra[key] = value }
}

final class GaugeWatcher: NSObject, KeyValueObserving {
    var heard: [(String?, [NSKeyValueChangeKey: Any]?)] = []
    func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        heard.append((keyPath, change))
    }
}

final class RuntimeCompatibilityTests: XCTestCase {
    override func tearDown() {
        SelectorDispatch.failureHandler = SelectorDispatch.defaultFailureHandler
        KeyValueCoding.undefinedKeyHandler = KeyValueCoding.defaultUndefinedKeyHandler
        super.tearDown()
    }

    // MARK: responds(to:)

    func testRespondsThroughNSObjectProtocol() {
        let panel = Panel()
        let object: NSObject = panel
        XCTAssertTrue(object.responds(to: #Selector(panel.refresh(_:))))
        XCTAssertTrue(object.responds(to: #Selector(getter: \Panel.title)))
        XCTAssertFalse(object.responds(to: Selector("missing:")))
        // NSObject's own selectors.
        XCTAssertTrue(object.responds(to: Selector("description")))
        XCTAssertTrue(object.responds(to: #Selector(NSObject.isEqual(_:))))

        let plain = NSObject()
        XCTAssertFalse(plain.responds(to: #Selector(panel.refresh(_:))))
        XCTAssertTrue(plain.responds(to: Selector("hash")))
    }

    func testRespondsIsTheSameForEveryStaticType() {
        let panel = Panel()
        let selectors = [Selector("description"), #Selector(NSObject.isEqual(_:)), #Selector(panel.refresh(_:)), Selector("missing:")]
        XCTAssertEqual(selectors.map { panel.responds(to: $0) }, [true, true, true, false])
        XCTAssertEqual(selectors.map { (panel as NSObjectProtocol).responds(to: $0) }, [true, true, true, false])

        let framed = FramedPanel()
        let framedSelectors = [Selector("frameView"), Selector("hash"), #Selector(framed.ping), Selector("missing")]
        XCTAssertEqual(framedSelectors.map { framed.responds(to: $0) }, [true, true, true, false])
        XCTAssertEqual(framedSelectors.map { (framed as NSObject).responds(to: $0) }, [true, true, true, false])

        // A selector target that isn't an NSObject has only its own selectors.
        XCTAssertFalse(Worker().responds(to: Selector("description")))
        XCTAssertTrue(Worker().responds(to: #Selector(Worker.work(_:))))
    }

    func testRespondsToFoundationProtocols() {
        let items: [Any] = [Coded(), NSObject(), "text"]
        let serializable = items.map { ($0 as? NSObjectProtocol)?.responds(to: #Selector(NSCoding.encode(with:))) == true }
        XCTAssertEqual(serializable, [true, false, false])
        XCTAssertTrue(Coded().responds(to: Selector("encodeWithCoder:")))
    }

    // MARK: Key-value coding

    func testValueForKeyReadsStoredProperties() {
        let panel = Panel()
        XCTAssertEqual(panel.value(forKey: "title") as? String, "panel")
        XCTAssertEqual(panel.value(forKey: "hidden") as? Int, 7)
        XCTAssertNil(panel.value(forKey: "subtitle"))
        panel.subtitle = "sub"
        XCTAssertEqual(panel.value(forKey: "subtitle") as? String, "sub")
        let delegate = NSObject()
        panel.delegate = delegate
        XCTAssertTrue(panel.value(forKey: "delegate") as AnyObject === delegate)
        XCTAssertEqual(panel.value(forKeyPath: "part.name") as? String, "wheel")
        XCTAssertEqual(panel.value(forKeyPath: "size.height") as? Int, 4)
    }

    func testLazyPropertiesReadTheirStorage() {
        let panel = Panel()
        XCTAssertNil(panel.value(forKeyPath: "part.spare"), "not used yet")
        _ = panel.part.spare
        XCTAssertEqual(panel.value(forKeyPath: "part.spare") as? String, "spare wheel")
    }

    func testFoundationContainersUseTheirOwnKeyValueCoding() {
        var unknown: [String] = []
        KeyValueCoding.undefinedKeyHandler = { _, key in unknown.append(key) }

        let dictionary = NSMutableDictionary()
        dictionary.setValue(2, forKey: "b")
        XCTAssertEqual(dictionary.object(forKey: "b") as? Int, 2)
        XCTAssertEqual(dictionary.value(forKey: "b") as? Int, 2)
        dictionary.setValue(nil, forKey: "b")
        XCTAssertEqual(dictionary.count, 0)
        XCTAssertNil(NSDictionary(dictionary: ["a": 1]).value(forKey: "z"))

        let suite = "ObjectiveCTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.setValue("on", forKey: "mode")
        XCTAssertEqual(defaults.string(forKey: "mode"), "on")
        XCTAssertEqual(defaults.value(forKey: "mode") as? String, "on")
        defaults.setValue(nil, forKey: "mode")
        XCTAssertNil(defaults.object(forKey: "mode"))

        let panels = NSArray(array: [Panel(), Panel()])
        panels.setValue("same", forKey: "title")
        XCTAssertEqual((panels.value(forKey: "title") as? NSArray)?.compactMap { $0 as? String }, ["same", "same"])
        XCTAssertEqual(unknown, [])
    }

    func testUnknownKeysAreReported() {
        var unknown: [String] = []
        KeyValueCoding.undefinedKeyHandler = { _, key in unknown.append(key) }
        let panel = Panel()
        XCTAssertNil(panel.value(forKey: "computed"), "computed properties can't be found")
        panel.setValue(1, forKey: "nothing")
        XCTAssertEqual(unknown, ["computed", "nothing"])
    }

    func testSetValueGoesThroughTheSetter() {
        let panel = Panel()
        panel.setValue("renamed", forKey: "title")
        XCTAssertEqual(panel.title, "renamed")
        panel.setValue("sub", forKey: "subtitle")
        XCTAssertEqual(panel.subtitle, "sub")
        panel.setValue(nil, forKey: "subtitle")
        XCTAssertNil(panel.subtitle)
        panel.setValue(nil, forKey: "delegate")
        XCTAssertNil(panel.delegate)
    }

    func testUndefinedKeyHandling() {
        let gauge = Gauge()
        gauge.setValue(3, forKey: "spare")
        XCTAssertEqual(gauge.value(forKey: "spare") as? Int, 3)
        XCTAssertEqual(gauge.value(forKey: "level") as? Int, 0)
    }

    // MARK: Key-value observing

    func testObserveKeyPath() {
        let gauge = Gauge()
        var changes: [(Int?, Int?)] = []
        let observation = gauge.observe(\.level, options: [.old, .new, .initial]) { object, change in
            XCTAssertTrue(object === gauge)
            changes.append((change.oldValue, change.newValue))
        }
        gauge.level = 1
        gauge.level = 1  // no change: not reported
        gauge.label = "x"  // another key: the level is the same, so not reported
        gauge.level = 5
        XCTAssertEqual(changes.map(\.0), [nil, 0, 1])
        XCTAssertEqual(changes.map(\.1), [0, 1, 5])

        observation.invalidate()
        gauge.level = 6
        XCTAssertEqual(changes.count, 3)
    }

    func testReleasingTheObservationEndsIt() {
        let gauge = Gauge()
        var count = 0
        var observation: NSKeyValueObservation? = gauge.observe(\.level) { _, change in
            XCTAssertNil(change.newValue, "not asked for")
            count += 1
        }
        gauge.level = 1
        XCTAssertNotNil(observation)
        observation = nil
        gauge.level = 2
        XCTAssertEqual(count, 1)
    }

    func testAddObserverForKeyPath() {
        let gauge = Gauge()
        let watcher = GaugeWatcher()
        gauge.addObserver(watcher, forKeyPath: "level", options: [.new, .old], context: nil)
        gauge.addObserver(watcher, forKeyPath: "label", options: [.new], context: nil)
        gauge.level = 2
        gauge.label = "on"
        XCTAssertEqual(watcher.heard.map(\.0), ["level", "label"])
        XCTAssertEqual(watcher.heard[0].1?[.oldKey] as? Int, 0)
        XCTAssertEqual(watcher.heard[0].1?[.newKey] as? Int, 2)
        XCTAssertEqual(watcher.heard[1].1?[.newKey] as? String, "on")

        gauge.removeObserver(watcher, forKeyPath: "level")
        gauge.level = 3
        XCTAssertEqual(watcher.heard.count, 2)
        gauge.removeObserver(watcher, forKeyPath: "label", context: nil)
        gauge.label = "off"
        XCTAssertEqual(watcher.heard.count, 2)
        XCTAssertFalse(KeyValueObservers.hasObservers(gauge))
    }

    func testObserversAreNotRetained() {
        let gauge = Gauge()
        weak var gone: GaugeWatcher?
        do {
            let watcher = GaugeWatcher()
            gone = watcher
            gauge.addObserver(watcher, forKeyPath: "level", options: [.new], context: nil)
        }
        XCTAssertNil(gone)
        gauge.level = 1
    }

    // MARK: #KeyPath

    func testKeyPathStrings() {
        XCTAssertEqual(#KeyPath(\Panel.title), "title")
        XCTAssertEqual(#KeyPath(\Panel.part.name), "part.name")
        XCTAssertEqual(#KeyPath(\Panel.subtitle?.count), "subtitle.count")
    }

    // MARK: Threads

    func testDetachNewThreadSelector() {
        let worker = Worker()
        let ran = expectation(description: "ran")
        var result: (Any?, Bool)?
        worker.onRun = { argument, onMain in
            result = (argument, onMain)
            ran.fulfill()
        }
        Thread.detachNewThreadSelector(#Selector(worker.work(_:)), toTarget: worker, with: "payload")
        wait(for: [ran], timeout: 5)
        XCTAssertEqual(result?.0 as? String, "payload")
        XCTAssertEqual(result?.1, false)
    }

    func testThreadWithTargetAndSelector() {
        let worker = Worker()
        let ran = expectation(description: "ran")
        worker.onRun = { argument, _ in
            XCTAssertEqual(argument as? Int, 4)
            ran.fulfill()
        }
        let thread = Thread(target: worker, selector: #Selector(worker.work(_:)), object: 4)
        thread.start()
        wait(for: [ran], timeout: 5)
    }

    func testThreadTargetMustPerformSelectors() {
        var failures: [String] = []
        SelectorDispatch.failureHandler = { failures.append($0.description) }
        Thread.detachNewThreadSelector(Selector("work:"), toTarget: NSObject(), with: nil)
        XCTAssertEqual(failures.count, 1)
    }

    // MARK: Main run loop timers

    /// Android's behaviour: a timer made on the main thread runs from the main queue, as Android never runs the
    /// main RunLoop. Here it's added for a mode nothing runs, which would keep a run loop timer from firing.
    func testMainThreadTimerFiresWithoutTheRunLoop() {
        let drovePreviously = TimerAction.drivesMainThreadTimers
        TimerAction.drivesMainThreadTimers = true
        defer { TimerAction.drivesMainThreadTimers = drovePreviously }
        XCTAssertTrue(Thread.isMainThread)
        let listener = Listener()
        let fired = expectation(description: "fired")
        listener.onFire = { fired.fulfill() }
        let timer = Timer(
            fireAt: Date(timeIntervalSinceNow: 0.02), interval: 1, target: listener,
            selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: false
        )
        RunLoop.current.add(timer, forMode: RunLoop.Mode("ObjectiveCTests.neverRun"))
        wait(for: [fired], timeout: 5)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        XCTAssertEqual(listener.timerFires, 1)
        XCTAssertFalse(timer.isValid)
    }

    /// When the main RunLoop does run (as it does while a test waits), it and the main queue don't both fire a
    /// repeating timer for the same fire date.
    func testMainThreadTimerIsNotFiredTwice() {
        let drovePreviously = TimerAction.drivesMainThreadTimers
        TimerAction.drivesMainThreadTimers = true
        defer { TimerAction.drivesMainThreadTimers = drovePreviously }
        let listener = Listener()
        let timer = Timer(timeInterval: 0.05, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: true)
        // Count scheduled fire dates directly. A loaded builder can return from
        // RunLoop.run(until:) late enough to deliver additional valid intervals.
        let fired = expectation(description: "five successive timer deadlines")
        var deadlines: [Date] = []
        listener.onFire = { [weak timer] in
            guard let timer else { return }
            deadlines.append(timer.fireDate)
            if deadlines.count == 5 { fired.fulfill() }
        }
        RunLoop.current.add(timer, forMode: .common)
        wait(for: [fired], timeout: 5)
        timer.invalidate()
        XCTAssertEqual(listener.timerFires, deadlines.count)
        for (previous, next) in zip(deadlines, deadlines.dropFirst()) {
            XCTAssertGreaterThanOrEqual(next.timeIntervalSince(previous), timer.timeInterval - 0.001)
        }
    }

    func testInvalidatedMainThreadTimerLetsItsTargetGo() {
        let drovePreviously = TimerAction.drivesMainThreadTimers
        TimerAction.drivesMainThreadTimers = true
        defer { TimerAction.drivesMainThreadTimers = drovePreviously }
        var gone = false
        var timer: Timer?
        do {
            let listener = Listener()
            listener.deinitialized = { gone = true }
            timer = Timer(timeInterval: 30, target: listener, selector: #Selector(listener.tick(_:)), userInfo: nil, repeats: true)
            RunLoop.main.add(timer!, forMode: .default)
        }
        timer?.invalidate()
        timer = nil
        RunLoop.current.run(until: Date(timeIntervalSinceNow: TimerAction.checkInterval * 2 + 0.1))
        XCTAssertTrue(gone)
    }
}
