// Queues: buffer queues of sample buffers (or any objects, through callbacks that give their times, sizes and
// readiness) with triggers on their duration, count and end of data; simple queues of pointers; and memory pools.
// Pure Swift.
import Foundation

public typealias CMBuffer = CFTypeRef
public typealias CMBufferGetTimeCallback = (CMBuffer, UnsafeMutableRawPointer?) -> CMTime
public typealias CMBufferGetTimeHandler = (CMBuffer) -> CMTime
public typealias CMBufferGetBooleanCallback = (CMBuffer, UnsafeMutableRawPointer?) -> DarwinBoolean
public typealias CMBufferGetBooleanHandler = (CMBuffer) -> Bool
public typealias CMBufferCompareCallback = (CMBuffer, CMBuffer, UnsafeMutableRawPointer?) -> CFComparisonResult
public typealias CMBufferCompareHandler = (CMBuffer, CMBuffer) -> CFComparisonResult
public typealias CMBufferGetSizeCallback = (CMBuffer, UnsafeMutableRawPointer?) -> Int
public typealias CMBufferGetSizeHandler = (CMBuffer) -> Int
public typealias CMBufferQueueTriggerToken = OpaquePointer
public typealias CMBufferQueueTriggerCallback = (UnsafeMutableRawPointer?, CMBufferQueueTriggerToken) -> Void
public typealias CMBufferQueueTriggerHandler = (CMBufferQueueTriggerToken) -> Void
public typealias CMBufferValidationCallback = (CMBufferQueue, CMBuffer, UnsafeMutableRawPointer?) -> OSStatus
public typealias CMBufferValidationHandler = (CMBufferQueue, CMBuffer) -> OSStatus

/// The callbacks a buffer queue asks about its buffers.
public struct CMBufferCallbacks: @unchecked Sendable {
    public var version: UInt32
    public var refcon: UnsafeMutableRawPointer?
    public var getDecodeTimeStamp: CMBufferGetTimeCallback?
    public var getPresentationTimeStamp: CMBufferGetTimeCallback?
    public var getDuration: CMBufferGetTimeCallback
    public var isDataReady: CMBufferGetBooleanCallback?
    public var compare: CMBufferCompareCallback?
    public var dataBecameReadyNotification: Unmanaged<NSString>?
    public var getSize: CMBufferGetSizeCallback?

    public init(version: UInt32, refcon: UnsafeMutableRawPointer?, getDecodeTimeStamp: CMBufferGetTimeCallback?,
                getPresentationTimeStamp: CMBufferGetTimeCallback?, getDuration: @escaping CMBufferGetTimeCallback,
                isDataReady: CMBufferGetBooleanCallback?, compare: CMBufferCompareCallback?,
                dataBecameReadyNotification: Unmanaged<NSString>?, getSize: CMBufferGetSizeCallback?) {
        self.version = version
        self.refcon = refcon
        self.getDecodeTimeStamp = getDecodeTimeStamp
        self.getPresentationTimeStamp = getPresentationTimeStamp
        self.getDuration = getDuration
        self.isDataReady = isDataReady
        self.compare = compare
        self.dataBecameReadyNotification = dataBecameReadyNotification
        self.getSize = getSize
    }
}

private func _sample(_ b: CMBuffer) -> CMSampleBuffer? { b as? CMSampleBuffer }

/// A queue of buffers in order of arrival, or sorted when it has a compare handler.
public final class CMBufferQueue: Hashable, @unchecked Sendable {
    /// What a queue and the queues made by `init(referencing:)` from it share.
    private final class _Shared {
        let lock = NSRecursiveLock()
        let capacity: Int
        let handlers: Handlers
        var items: [CMBuffer] = []
        var endOfData = false
        var triggers: [_Trigger] = []
        var nextTriggerID = 1
        var validation: ((CMBufferQueue, CMBuffer) -> OSStatus)?
        var inTrigger = false
        init(capacity: Int, handlers: Handlers) {
            self.capacity = capacity
            self.handlers = handlers
        }
    }

    private let _shared: _Shared
    private var lock: NSRecursiveLock { _shared.lock }
    private var capacity: Int { _shared.capacity }
    var handlers: Handlers { _shared.handlers }
    private var items: [CMBuffer] {
        get { _shared.items }
        _modify { yield &_shared.items }
        set { _shared.items = newValue }
    }
    private var endOfData: Bool {
        get { _shared.endOfData }
        set { _shared.endOfData = newValue }
    }
    private var triggers: [_Trigger] {
        get { _shared.triggers }
        _modify { yield &_shared.triggers }
        set { _shared.triggers = newValue }
    }
    private var nextTriggerID: Int {
        get { _shared.nextTriggerID }
        set { _shared.nextTriggerID = newValue }
    }
    private var validation: ((CMBufferQueue, CMBuffer) -> OSStatus)? {
        get { _shared.validation }
        set { _shared.validation = newValue }
    }
    private var inTrigger: Bool {
        get { _shared.inTrigger }
        set { _shared.inTrigger = newValue }
    }

    init(_capacity: Int, handlers: Handlers) {
        _shared = _Shared(capacity: _capacity, handlers: handlers)
    }

    /// Another reference to the same queue: it has the same buffers and triggers, changes through either show in
    /// both, and it compares equal.
    public init(referencing object: CMBufferQueue) { _shared = object._shared }

    public static func == (left: CMBufferQueue, right: CMBufferQueue) -> Bool { left._shared === right._shared }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(_shared)) }

    public class var typeID: CFTypeID { 76 }

    /// A queue of up to `capacity` buffers, or any number when it's zero.
    public convenience init(capacity: CMItemCount, handlers: CMBufferQueue.Handlers) throws {
        guard capacity >= 0 else { throw CMBufferQueue.Error.requiredParameterMissing }
        self.init(_capacity: capacity, handlers: handlers)
    }

    // MARK: Handlers

    /// What a queue asks about its buffers.
    public struct Handlers: @unchecked Sendable {
        public let getDecodeTimeStamp: CMBufferGetTimeHandler?
        public let getPresentationTimeStamp: CMBufferGetTimeHandler?
        public let getDuration: CMBufferGetTimeHandler
        public let isDataReady: CMBufferGetBooleanHandler?
        public let compare: CMBufferCompareHandler?
        public let dataBecameReadyNotification: String?
        public let getSize: CMBufferGetSizeHandler?

        init(builder b: Builder) {
            getDecodeTimeStamp = b._getDecodeTimeStamp
            getPresentationTimeStamp = b._getPresentationTimeStamp
            getDuration = b._getDuration ?? { _ in .invalid }
            isDataReady = b._isDataReady
            compare = b._compare
            dataBecameReadyNotification = b.dataBecameReadyNotification
            getSize = b._getSize
        }

        public struct Builder: @unchecked Sendable {
            var _getDecodeTimeStamp: CMBufferGetTimeHandler?
            var _getPresentationTimeStamp: CMBufferGetTimeHandler?
            var _getDuration: CMBufferGetTimeHandler?
            var _isDataReady: CMBufferGetBooleanHandler?
            var _compare: CMBufferCompareHandler?
            var _getSize: CMBufferGetSizeHandler?
            public var dataBecameReadyNotification: String?

            public mutating func getDecodeTimeStamp(_ body: @escaping CMBufferGetTimeHandler) { _getDecodeTimeStamp = body }
            public mutating func getPresentationTimeStamp(_ body: @escaping CMBufferGetTimeHandler) { _getPresentationTimeStamp = body }
            public mutating func getDuration(_ body: @escaping CMBufferGetTimeHandler) { _getDuration = body }
            public mutating func isDataReady(_ body: @escaping CMBufferGetBooleanHandler) { _isDataReady = body }
            public mutating func compare(_ body: @escaping CMBufferCompareHandler) { _compare = body }
            public mutating func getSize(_ body: @escaping CMBufferGetSizeHandler) { _getSize = body }
        }

        public init(withHandlers body: (inout CMBufferQueue.Handlers.Builder) -> Void) {
            var b = Builder()
            body(&b)
            self.init(builder: b)
        }

        /// These handlers with some replaced.
        public func withHandlers(_ body: (inout CMBufferQueue.Handlers.Builder) -> Void) -> CMBufferQueue.Handlers {
            var b = Builder(_getDecodeTimeStamp: getDecodeTimeStamp, _getPresentationTimeStamp: getPresentationTimeStamp,
                            _getDuration: getDuration, _isDataReady: isDataReady, _compare: compare, _getSize: getSize,
                            dataBecameReadyNotification: dataBecameReadyNotification)
            body(&b)
            return Handlers(builder: b)
        }

        /// For sample buffers, kept in the order they're enqueued.
        public static let unsortedSampleBuffers = Handlers { b in
            b.getDecodeTimeStamp { _sample($0)?.decodeTimeStamp ?? .invalid }
            b.getPresentationTimeStamp { _sample($0)?.presentationTimeStamp ?? .invalid }
            b.getDuration { _sample($0)?.duration ?? .invalid }
            b.isDataReady { _sample($0)?.dataReadiness == .ready }
            b.getSize { _sample($0)?.totalSampleSize ?? 0 }
            b.dataBecameReadyNotification = kCMSampleBufferNotification_DataBecameReady
        }

        /// For sample buffers, sorted by output presentation time.
        public static let outputPTSSortedSampleBuffers = unsortedSampleBuffers.withHandlers { b in
            b.compare { a, c in
                let x = _sample(a)?.outputPresentationTimeStamp ?? .invalid, y = _sample(c)?.outputPresentationTimeStamp ?? .invalid
                let r = CMTimeCompare(x, y)
                return r < 0 ? .compareLessThan : r > 0 ? .compareGreaterThan : .compareEqualTo
            }
        }
    }

    // MARK: Queueing

    /// Adds the buffer, in order when the queue sorts.
    public func enqueue(_ buffer: CMBuffer) throws {
        try _check(_enqueue(buffer))
    }

    func _enqueue(_ buffer: CMBuffer) -> OSStatus {
        let status: OSStatus = lock.withLock {
            if inTrigger { return kCMBufferQueueError_CannotModifyQueueFromTriggerCallback }
            if endOfData { return kCMBufferQueueError_EnqueueAfterEndOfData }
            if capacity > 0, items.count >= capacity { return kCMBufferQueueError_QueueIsFull }
            if let validation {
                let s = validation(self, buffer)
                if s != _noErr { return s }
            }
            return _noErr
        }
        guard status == _noErr else { return status }
        _changing {
            if let compare = handlers.compare, let i = items.firstIndex(where: { compare(buffer, $0) == .compareLessThan }) {
                items.insert(buffer, at: i)
            } else {
                items.append(buffer)
            }
        }
        _observeReadiness(buffer)
        return _noErr
    }

    /// Takes the first buffer out.
    public func dequeue() -> CMBuffer? {
        guard lock.withLock({ !items.isEmpty && !inTrigger }) else { return nil }
        var head: CMBuffer?
        _changing { head = items.removeFirst() }
        return head
    }

    /// Takes the first buffer out if its data is ready.
    public func dequeueIfDataReady() -> CMBuffer? {
        guard let head = head, _ready(head) else { return nil }
        return dequeue()
    }

    public var head: CMBuffer? { lock.withLock { items.first } }
    public var isEmpty: Bool { lock.withLock { items.isEmpty } }

    /// Marks the end of the data: nothing more can be enqueued until the queue is reset.
    public func markEndOfData() throws {
        guard !lock.withLock({ inTrigger }) else { throw CMBufferQueue.Error.cannotModifyQueueFromTriggerCallback }
        _changing { endOfData = true }
    }

    public var containsEndOfData: Bool { lock.withLock { endOfData } }
    /// Whether the end of data has been marked and every buffer taken out.
    public var isAtEndOfData: Bool { lock.withLock { endOfData && items.isEmpty } }

    /// Empties the queue and clears the end of data.
    public func reset() throws {
        guard !lock.withLock({ inTrigger }) else { throw CMBufferQueue.Error.cannotModifyQueueFromTriggerCallback }
        _changing(reset: true) {
            items.removeAll()
            endOfData = false
        }
    }

    /// Empties the queue, calling `body` with each buffer first.
    public func reset(_ body: (CMBuffer) throws -> ()) throws {
        for b in lock.withLock({ items }) { try body(b) }
        try reset()
    }

    public var bufferCount: CMItemCount { lock.withLock { items.count } }

    /// The sum of the buffers' durations.
    public var duration: CMTime {
        lock.withLock { items.reduce(CMTime.zero) { $0 + handlers.getDuration($1) } }
    }

    private func _times(_ get: CMBufferGetTimeHandler?) -> [CMTime] {
        guard let get else { return [] }
        return lock.withLock { items.map(get).filter(\.isNumeric) }
    }

    public var minDecodeTimeStamp: CMTime { _times(handlers.getDecodeTimeStamp).min() ?? .invalid }
    public var firstDecodeTimeStamp: CMTime {
        lock.withLock { items.first.flatMap { handlers.getDecodeTimeStamp?($0) } ?? .invalid }
    }
    public var minPresentationTimeStamp: CMTime { _times(handlers.getPresentationTimeStamp).min() ?? .invalid }
    public var firstPresentationTimeStamp: CMTime {
        lock.withLock { items.first.flatMap { handlers.getPresentationTimeStamp?($0) } ?? .invalid }
    }
    public var maxPresentationTimeStamp: CMTime { _times(handlers.getPresentationTimeStamp).max() ?? .invalid }

    /// The latest time a buffer's presentation ends.
    public var endPresentationTimeStamp: CMTime {
        guard let pts = handlers.getPresentationTimeStamp else { return .invalid }
        return lock.withLock {
            items.compactMap { b -> CMTime? in
                let t = pts(b), d = handlers.getDuration(b)
                return t.isNumeric ? (d.isNumeric ? t + d : t) : nil
            }.max() ?? .invalid
        }
    }

    /// The sum of the buffers' sizes.
    public var totalSize: Int {
        guard let size = handlers.getSize else { return 0 }
        return lock.withLock { items.reduce(0) { $0 + size($1) } }
    }

    private func _ready(_ b: CMBuffer) -> Bool { handlers.isDataReady?(b) ?? true }

    /// The buffers, from the head.
    public struct Buffers: Sequence {
        public typealias Element = AnyObject
        let items: [CMBuffer]
        public struct Iterator: IteratorProtocol {
            public typealias Element = AnyObject
            var items: ArraySlice<CMBuffer>
            public mutating func next() -> CMBuffer? { items.popFirst() }
        }
        public func makeIterator() -> CMBufferQueue.Buffers.Iterator { Iterator(items: items[...]) }
    }

    public var buffers: CMBufferQueue.Buffers { Buffers(items: lock.withLock { items }) }

    /// Checks each buffer as it's enqueued; a thrown error refuses it.
    public func setValidationHandler(_ body: @escaping (CMBufferQueue, CMBuffer) throws -> Void) {
        lock.withLock {
            validation = { q, b in
                do {
                    try body(q, b)
                    return _noErr
                } catch let e as NSError {
                    return OSStatus(truncatingIfNeeded: e.code) == _noErr ? kCMBufferQueueError_InvalidBuffer : OSStatus(truncatingIfNeeded: e.code)
                }
            }
        }
    }

    func _setValidation(_ v: @escaping (CMBufferQueue, CMBuffer) -> OSStatus) { lock.withLock { validation = v } }

    // MARK: Triggers

    public typealias TriggerToken = CMBufferQueueTriggerToken

    /// When a trigger fires.
    public enum TriggerCondition: Sendable {
        case whenDurationBecomesLessThan(CMTime)
        case whenDurationBecomesLessThanOrEqualTo(CMTime)
        case whenDurationBecomesGreaterThan(CMTime)
        case whenDurationBecomesGreaterThanOrEqualTo(CMTime)
        case whenMinPresentationTimeStampChanges
        case whenMaxPresentationTimeStampChanges
        case whenDataBecomesReady
        case whenEndOfDataReached
        case whenReset
        case whenBufferCountBecomesLessThan(CMItemCount)
        case whenBufferCountBecomesGreaterThan(CMItemCount)
    }

    struct _Trigger {
        let id: Int
        let condition: CMBufferQueueTriggerCondition
        let time: CMTime
        let threshold: Int
        let handler: CMBufferQueueTriggerHandler?
        var wasTrue: Bool
        var lastValue: CMTime
        var token: CMBufferQueueTriggerToken { OpaquePointer(bitPattern: id)! }
    }

    private func _state(_ t: _Trigger) -> Bool {
        let d = duration, count = items.count
        switch t.condition {
        case kCMBufferQueueTrigger_WhenDurationBecomesLessThan: return d < t.time
        case kCMBufferQueueTrigger_WhenDurationBecomesLessThanOrEqualTo: return d <= t.time
        case kCMBufferQueueTrigger_WhenDurationBecomesGreaterThan: return d > t.time
        case kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualTo: return d >= t.time
        case kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualToAndBufferCountBecomesGreaterThan:
            return d >= t.time && count > t.threshold
        case kCMBufferQueueTrigger_WhenDataBecomesReady: return items.first.map(_ready) ?? false
        case kCMBufferQueueTrigger_WhenEndOfDataReached: return endOfData && items.isEmpty
        case kCMBufferQueueTrigger_WhenBufferCountBecomesLessThan: return count < t.threshold
        case kCMBufferQueueTrigger_WhenBufferCountBecomesGreaterThan: return count > t.threshold
        default: return false
        }
    }

    private func _watchedValue(_ t: _Trigger) -> CMTime {
        switch t.condition {
        case kCMBufferQueueTrigger_WhenMinPresentationTimeStampChanges: return minPresentationTimeStamp
        case kCMBufferQueueTrigger_WhenMaxPresentationTimeStampChanges: return maxPresentationTimeStamp
        default: return .invalid
        }
    }

    /// Makes a change, then fires the triggers that it made true.
    private func _changing(reset: Bool = false, _ change: () -> Void) {
        var fire: [(CMBufferQueueTriggerHandler, CMBufferQueueTriggerToken)] = []
        lock.withLock {
            change()
            for i in triggers.indices {
                let t = triggers[i]
                var fires = false
                switch t.condition {
                case kCMBufferQueueTrigger_WhenReset: fires = reset
                case kCMBufferQueueTrigger_WhenMinPresentationTimeStampChanges, kCMBufferQueueTrigger_WhenMaxPresentationTimeStampChanges:
                    let v = _watchedValue(t)
                    fires = v != t.lastValue || (v.isValid != t.lastValue.isValid)
                    triggers[i].lastValue = v
                default:
                    let now = _state(t)
                    fires = now && !t.wasTrue
                    triggers[i].wasTrue = now
                }
                if fires, let h = t.handler { fire.append((h, t.token)) }
            }
            inTrigger = !fire.isEmpty
        }
        for (h, token) in fire { h(token) }
        if !fire.isEmpty { lock.withLock { inTrigger = false } }
    }

    private func _install(condition: CMBufferQueueTriggerCondition, time: CMTime, threshold: Int,
                          handler: CMBufferQueueTriggerHandler?) throws -> CMBufferQueueTriggerToken {
        let durationConditions: Set<CMBufferQueueTriggerCondition> = [
            kCMBufferQueueTrigger_WhenDurationBecomesLessThan, kCMBufferQueueTrigger_WhenDurationBecomesLessThanOrEqualTo,
            kCMBufferQueueTrigger_WhenDurationBecomesGreaterThan, kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualTo,
            kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualToAndBufferCountBecomesGreaterThan,
        ]
        guard (kCMBufferQueueTrigger_WhenDurationBecomesLessThan...kCMBufferQueueTrigger_WhenBufferCountBecomesGreaterThan)
            .contains(condition) || condition == kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualToAndBufferCountBecomesGreaterThan else {
            throw CMBufferQueue.Error.invalidTriggerCondition
        }
        if durationConditions.contains(condition), !time.isNumeric { throw CMBufferQueue.Error.badTriggerDuration }
        return lock.withLock {
            var t = _Trigger(id: nextTriggerID, condition: condition, time: time, threshold: threshold, handler: handler,
                             wasTrue: false, lastValue: .invalid)
            nextTriggerID += 1
            t.wasTrue = _state(t)
            t.lastValue = _watchedValue(t)
            triggers.append(t)
            return t.token
        }
    }

    /// Calls `body` whenever the condition becomes true.
    public func installTrigger(condition: CMBufferQueue.TriggerCondition, _ body: CMBufferQueueTriggerHandler? = nil) throws
        -> CMBufferQueue.TriggerToken {
        let (c, time, threshold) = Self._raw(condition)
        return try _install(condition: c, time: time, threshold: threshold, handler: body)
    }

    static func _raw(_ condition: TriggerCondition) -> (CMBufferQueueTriggerCondition, CMTime, Int) {
        switch condition {
        case .whenDurationBecomesLessThan(let t): return (kCMBufferQueueTrigger_WhenDurationBecomesLessThan, t, 0)
        case .whenDurationBecomesLessThanOrEqualTo(let t): return (kCMBufferQueueTrigger_WhenDurationBecomesLessThanOrEqualTo, t, 0)
        case .whenDurationBecomesGreaterThan(let t): return (kCMBufferQueueTrigger_WhenDurationBecomesGreaterThan, t, 0)
        case .whenDurationBecomesGreaterThanOrEqualTo(let t): return (kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualTo, t, 0)
        case .whenMinPresentationTimeStampChanges: return (kCMBufferQueueTrigger_WhenMinPresentationTimeStampChanges, .invalid, 0)
        case .whenMaxPresentationTimeStampChanges: return (kCMBufferQueueTrigger_WhenMaxPresentationTimeStampChanges, .invalid, 0)
        case .whenDataBecomesReady: return (kCMBufferQueueTrigger_WhenDataBecomesReady, .invalid, 0)
        case .whenEndOfDataReached: return (kCMBufferQueueTrigger_WhenEndOfDataReached, .invalid, 0)
        case .whenReset: return (kCMBufferQueueTrigger_WhenReset, .invalid, 0)
        case .whenBufferCountBecomesLessThan(let n): return (kCMBufferQueueTrigger_WhenBufferCountBecomesLessThan, .invalid, n)
        case .whenBufferCountBecomesGreaterThan(let n): return (kCMBufferQueueTrigger_WhenBufferCountBecomesGreaterThan, .invalid, n)
        }
    }

    public func removeTrigger(_ triggerToken: CMBufferQueue.TriggerToken) throws {
        let removed: Bool = lock.withLock {
            let before = triggers.count
            triggers.removeAll { $0.token == triggerToken }
            return triggers.count != before
        }
        if !removed { throw CMBufferQueue.Error.invalidTriggerToken }
    }

    /// Whether the trigger's condition is true now.
    public func testTrigger(_ triggerToken: CMBufferQueue.TriggerToken) -> Bool {
        lock.withLock { triggers.first { $0.token == triggerToken }.map(_state) ?? false }
    }

    func _installRaw(condition: CMBufferQueueTriggerCondition, time: CMTime, threshold: Int,
                     handler: CMBufferQueueTriggerHandler?) -> (OSStatus, CMBufferQueueTriggerToken?) {
        do {
            return (_noErr, try _install(condition: condition, time: time, threshold: threshold, handler: handler))
        } catch let e as NSError {
            return (OSStatus(truncatingIfNeeded: e.code), nil)
        }
    }

    /// Re-checks the data-ready trigger when a queued sample buffer becomes ready.
    private func _observeReadiness(_ buffer: CMBuffer) {
        guard let name = handlers.dataBecameReadyNotification, !_ready(buffer),
              lock.withLock({ triggers.contains { $0.condition == kCMBufferQueueTrigger_WhenDataBecomesReady } }) else { return }
        let box = _TokenBox()
        box.token = NotificationCenter.default.addObserver(forName: NSNotification.Name(name), object: buffer, queue: nil) { [weak self] _ in
            if let token = box.token { NotificationCenter.default.removeObserver(token) }
            self?._changing {}
        }
    }

    public struct Error: Sendable {}
}

/// Holds an observer token for the block that removes it.
private final class _TokenBox: @unchecked Sendable {
    var token: NSObjectProtocol?
}

// MARK: - Buffer queue functions

private let _unsortedCallbacks: UnsafeMutablePointer<CMBufferCallbacks> = {
    let p = UnsafeMutablePointer<CMBufferCallbacks>.allocate(capacity: 1)
    p.initialize(to: CMBufferCallbacks(
        version: 0, refcon: nil,
        getDecodeTimeStamp: { b, _ in _sample(b)?.decodeTimeStamp ?? .invalid },
        getPresentationTimeStamp: { b, _ in _sample(b)?.presentationTimeStamp ?? .invalid },
        getDuration: { b, _ in _sample(b)?.duration ?? .invalid },
        isDataReady: { b, _ in DarwinBoolean(_sample(b)?.dataReadiness == .ready) },
        compare: nil, dataBecameReadyNotification: nil,
        getSize: { b, _ in _sample(b)?.totalSampleSize ?? 0 }))
    return p
}()

private let _sortedCallbacks: UnsafeMutablePointer<CMBufferCallbacks> = {
    let p = UnsafeMutablePointer<CMBufferCallbacks>.allocate(capacity: 1)
    var c = _unsortedCallbacks.pointee
    c.compare = { a, b, _ in
        let r = CMTimeCompare(_sample(a)?.outputPresentationTimeStamp ?? .invalid, _sample(b)?.outputPresentationTimeStamp ?? .invalid)
        return r < 0 ? .compareLessThan : r > 0 ? .compareGreaterThan : .compareEqualTo
    }
    p.initialize(to: c)
    return p
}()

public func CMBufferQueueGetCallbacksForUnsortedSampleBuffers() -> UnsafePointer<CMBufferCallbacks> { UnsafePointer(_unsortedCallbacks) }

public func CMBufferQueueGetCallbacksForSampleBuffersSortedByOutputPTS() -> UnsafePointer<CMBufferCallbacks> {
    UnsafePointer(_sortedCallbacks)
}

public func CMBufferQueueGetTypeID() -> CFTypeID { CMBufferQueue.typeID }

public func CMBufferQueueCreate(allocator: CFAllocator?, capacity: CMItemCount, callbacks: UnsafePointer<CMBufferCallbacks>,
                                queueOut: UnsafeMutablePointer<CMBufferQueue?>) -> OSStatus {
    guard capacity >= 0 else { return kCMBufferQueueError_RequiredParameterMissing }
    let c = callbacks.pointee
    let refcon = c.refcon
    let handlers = CMBufferQueue.Handlers { b in
        if let f = c.getDecodeTimeStamp { b.getDecodeTimeStamp { f($0, refcon) } }
        if let f = c.getPresentationTimeStamp { b.getPresentationTimeStamp { f($0, refcon) } }
        b.getDuration { c.getDuration($0, refcon) }
        if let f = c.isDataReady { b.isDataReady { f($0, refcon).boolValue } }
        if let f = c.compare { b.compare { f($0, $1, refcon) } }
        if let f = c.getSize { b.getSize { f($0, refcon) } }
        b.dataBecameReadyNotification = c.dataBecameReadyNotification.map { String(describing: $0.takeUnretainedValue()) }
            ?? (c.isDataReady != nil ? kCMSampleBufferNotification_DataBecameReady : nil)
    }
    queueOut.pointee = CMBufferQueue(_capacity: capacity, handlers: handlers)
    return _noErr
}

/// A queue that asks `handlers` about its buffers. Blocks can't sit in a C structure here, so `handlers` points
/// at a `CMBufferQueue.Handlers` value, as `withUnsafePointer(to:)` gives one.
public func CMBufferQueueCreateWithHandlers(_ allocator: CFAllocator?, _ capacity: CMItemCount, _ handlers: OpaquePointer,
                                            _ queueOut: UnsafeMutablePointer<CMBufferQueue?>) -> OSStatus {
    guard capacity >= 0 else { return kCMBufferQueueError_RequiredParameterMissing }
    queueOut.pointee = CMBufferQueue(_capacity: capacity, handlers: UnsafePointer<CMBufferQueue.Handlers>(handlers).pointee)
    return _noErr
}

public func CMBufferQueueEnqueue(_ queue: CMBufferQueue, buffer buf: CMBuffer) -> OSStatus { queue._enqueue(buf) }
public func CMBufferQueueDequeue(_ queue: CMBufferQueue) -> CMBuffer? { queue.dequeue() }
public func CMBufferQueueDequeueIfDataReady(_ queue: CMBufferQueue) -> CMBuffer? { queue.dequeueIfDataReady() }
public func CMBufferQueueCopyHead(_ queue: CMBufferQueue) -> CMBuffer? { queue.head }
@available(*, deprecated, renamed: "CMBufferQueueCopyHead(_:)")
public func CMBufferQueueGetHead(_ queue: CMBufferQueue) -> CMBuffer? { queue.head }
public func CMBufferQueueIsEmpty(_ queue: CMBufferQueue) -> Bool { queue.isEmpty }
public func CMBufferQueueMarkEndOfData(_ queue: CMBufferQueue) -> OSStatus {
    do { try queue.markEndOfData(); return _noErr } catch { return kCMBufferQueueError_CannotModifyQueueFromTriggerCallback }
}
public func CMBufferQueueContainsEndOfData(_ queue: CMBufferQueue) -> Bool { queue.containsEndOfData }
public func CMBufferQueueIsAtEndOfData(_ queue: CMBufferQueue) -> Bool { queue.isAtEndOfData }
public func CMBufferQueueReset(_ queue: CMBufferQueue) -> OSStatus {
    do { try queue.reset(); return _noErr } catch { return kCMBufferQueueError_CannotModifyQueueFromTriggerCallback }
}

public func CMBufferQueueResetWithCallback(_ queue: CMBufferQueue, callback: (CMBuffer, UnsafeMutableRawPointer?) -> Void,
                                           refcon: UnsafeMutableRawPointer?) -> OSStatus {
    do { try queue.reset { callback($0, refcon) }; return _noErr } catch { return kCMBufferQueueError_CannotModifyQueueFromTriggerCallback }
}

/// Calls `callback` with each buffer from the head, stopping at the first error it returns.
public func CMBufferQueueCallForEachBuffer(_ queue: CMBufferQueue, callback: (CMBuffer, UnsafeMutableRawPointer?) -> OSStatus,
                                           refcon: UnsafeMutableRawPointer?) -> OSStatus {
    for b in queue.buffers {
        let s = callback(b, refcon)
        if s != _noErr { return s }
    }
    return _noErr
}

public func CMBufferQueueGetBufferCount(_ queue: CMBufferQueue) -> CMItemCount { queue.bufferCount }
public func CMBufferQueueGetDuration(_ queue: CMBufferQueue) -> CMTime { queue.duration }
public func CMBufferQueueGetEndPresentationTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.endPresentationTimeStamp }
public func CMBufferQueueGetFirstDecodeTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.firstDecodeTimeStamp }
public func CMBufferQueueGetFirstPresentationTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.firstPresentationTimeStamp }
public func CMBufferQueueGetMaxPresentationTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.maxPresentationTimeStamp }
public func CMBufferQueueGetMinDecodeTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.minDecodeTimeStamp }
public func CMBufferQueueGetMinPresentationTimeStamp(_ queue: CMBufferQueue) -> CMTime { queue.minPresentationTimeStamp }
public func CMBufferQueueGetTotalSize(_ queue: CMBufferQueue) -> Int { queue.totalSize }

public func CMBufferQueueInstallTrigger(_ queue: CMBufferQueue, callback: CMBufferQueueTriggerCallback?, refcon: UnsafeMutableRawPointer?,
                                        condition: CMBufferQueueTriggerCondition, time: CMTime,
                                        triggerTokenOut: UnsafeMutablePointer<CMBufferQueueTriggerToken?>?) -> OSStatus {
    let (status, token) = queue._installRaw(condition: condition, time: time, threshold: 0,
                                            handler: callback.map { cb in { cb(refcon, $0) } })
    triggerTokenOut?.pointee = token
    return status
}

public func CMBufferQueueInstallTriggerWithIntegerThreshold(_ queue: CMBufferQueue, callback: CMBufferQueueTriggerCallback?,
                                                            refcon: UnsafeMutableRawPointer?, condition: CMBufferQueueTriggerCondition,
                                                            threshold: CMItemCount,
                                                            triggerTokenOut: UnsafeMutablePointer<CMBufferQueueTriggerToken?>?) -> OSStatus {
    let (status, token) = queue._installRaw(condition: condition, time: .invalid, threshold: threshold,
                                            handler: callback.map { cb in { cb(refcon, $0) } })
    triggerTokenOut?.pointee = token
    return status
}

public func CMBufferQueueInstallTriggerHandler(_ queue: CMBufferQueue, _ condition: CMBufferQueueTriggerCondition, _ time: CMTime,
                                               _ triggerTokenOut: UnsafeMutablePointer<CMBufferQueueTriggerToken?>?,
                                               _ handler: CMBufferQueueTriggerHandler?) -> OSStatus {
    let (status, token) = queue._installRaw(condition: condition, time: time, threshold: 0, handler: handler)
    triggerTokenOut?.pointee = token
    return status
}

public func CMBufferQueueInstallTriggerHandlerWithIntegerThreshold(_ queue: CMBufferQueue, _ condition: CMBufferQueueTriggerCondition,
                                                                   _ threshold: CMItemCount,
                                                                   _ triggerTokenOut: UnsafeMutablePointer<CMBufferQueueTriggerToken?>?,
                                                                   _ handler: CMBufferQueueTriggerHandler?) -> OSStatus {
    let (status, token) = queue._installRaw(condition: condition, time: .invalid, threshold: threshold, handler: handler)
    triggerTokenOut?.pointee = token
    return status
}

public func CMBufferQueueRemoveTrigger(_ queue: CMBufferQueue, triggerToken: CMBufferQueueTriggerToken) -> OSStatus {
    do { try queue.removeTrigger(triggerToken); return _noErr } catch { return kCMBufferQueueError_InvalidTriggerToken }
}

public func CMBufferQueueTestTrigger(_ queue: CMBufferQueue, triggerToken: CMBufferQueueTriggerToken) -> Bool {
    queue.testTrigger(triggerToken)
}

public func CMBufferQueueSetValidationCallback(_ queue: CMBufferQueue, callback: @escaping CMBufferValidationCallback,
                                               refcon: UnsafeMutableRawPointer?) -> OSStatus {
    queue._setValidation { callback($0, $1, refcon) }
    return _noErr
}

public func CMBufferQueueSetValidationHandler(_ queue: CMBufferQueue, _ handler: @escaping CMBufferValidationHandler) -> OSStatus {
    queue._setValidation(handler)
    return _noErr
}

// MARK: - Simple queues

/// A fixed-size first-in, first-out queue of pointers.
public final class CMSimpleQueue: Hashable, @unchecked Sendable {
    /// What a queue and the queues made by `init(referencing:)` from it share.
    private final class _Shared {
        let lock = NSLock()
        var elements: [UnsafeRawPointer] = []
        let capacity: Int
        init(capacity: Int) { self.capacity = capacity }
    }

    private let _shared: _Shared
    private var lock: NSLock { _shared.lock }
    private var elements: [UnsafeRawPointer] {
        get { _shared.elements }
        _modify { yield &_shared.elements }
        set { _shared.elements = newValue }
    }
    private var _capacity: Int { _shared.capacity }

    init(_capacity: Int) { _shared = _Shared(capacity: _capacity) }

    /// Another reference to the same queue: what's enqueued on either is dequeued from both, and it compares equal.
    public init(referencing object: CMSimpleQueue) { _shared = object._shared }

    public static func == (left: CMSimpleQueue, right: CMSimpleQueue) -> Bool { left._shared === right._shared }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(_shared)) }

    public static var typeID: CFTypeID { 77 }

    public convenience init(capacity: Int) throws {
        guard capacity > 0, capacity <= Int(Int32.max) else { throw CMSimpleQueue.Error.parameterOutOfRange }
        self.init(_capacity: capacity)
    }

    public func enqueue(_ element: UnsafeRawPointer) throws {
        try lock.withLock {
            guard elements.count < _capacity else { throw CMSimpleQueue.Error.queueIsFull }
            elements.append(element)
        }
    }

    public func dequeue() -> UnsafeRawPointer? { lock.withLock { elements.isEmpty ? nil : elements.removeFirst() } }
    public var head: UnsafeRawPointer? { lock.withLock { elements.first } }
    public func reset() throws { lock.withLock { elements.removeAll() } }
    public var capacity: Int { _capacity }
    public var count: Int { lock.withLock { elements.count } }
    /// How full it is, from 0 to 1.
    public var fullness: Float { Float(count) / Float(_capacity) }

    public struct Error: Sendable {}
}

public func CMSimpleQueueGetTypeID() -> CFTypeID { CMSimpleQueue.typeID }

public func CMSimpleQueueCreate(allocator: CFAllocator?, capacity: Int32, queueOut: UnsafeMutablePointer<CMSimpleQueue?>) -> OSStatus {
    guard capacity > 0 else { return kCMSimpleQueueError_ParameterOutOfRange }
    queueOut.pointee = CMSimpleQueue(_capacity: Int(capacity))
    return _noErr
}

public func CMSimpleQueueEnqueue(_ queue: CMSimpleQueue, element: UnsafeRawPointer) -> OSStatus {
    do { try queue.enqueue(element); return _noErr } catch { return kCMSimpleQueueError_QueueIsFull }
}

public func CMSimpleQueueDequeue(_ queue: CMSimpleQueue) -> UnsafeRawPointer? { queue.dequeue() }
public func CMSimpleQueueGetHead(_ queue: CMSimpleQueue) -> UnsafeRawPointer? { queue.head }
public func CMSimpleQueueReset(_ queue: CMSimpleQueue) -> OSStatus { _ = try? queue.reset(); return _noErr }
public func CMSimpleQueueGetCapacity(_ queue: CMSimpleQueue) -> Int32 { Int32(queue.capacity) }
public func CMSimpleQueueGetCount(_ queue: CMSimpleQueue) -> Int32 { Int32(queue.count) }

// MARK: - Memory pools

/// A pool block buffers allocate from. Swift manages the memory here, so the pool hands out the default
/// allocator and has nothing to flush.
public final class CMMemoryPool: Hashable, Sendable {
    init() {}
    public static func == (left: CMMemoryPool, right: CMMemoryPool) -> Bool { left === right }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

public func CMMemoryPoolGetTypeID() -> CFTypeID { 82 }
public func CMMemoryPoolCreate(options: CFDictionary?) -> CMMemoryPool { CMMemoryPool() }
public func CMMemoryPoolGetAllocator(_ pool: CMMemoryPool) -> CFAllocator { kCFAllocatorDefault }
public func CMMemoryPoolFlush(_ pool: CMMemoryPool) {}
public func CMMemoryPoolInvalidate(_ pool: CMMemoryPool) {}
