// Clocks and timebases. The host time clock counts the system's monotonic time in nanoseconds; a timebase runs
// at a rate from an anchor against a clock or another timebase, posts notifications when its rate changes or its
// time jumps, and moves Foundation and Dispatch timers to fire at times on it. Pure Swift and Dispatch.
import Dispatch
import Foundation

/// What clocks and timebases share: the time now and how it relates to the host clock's.
protocol _SyncNode: AnyObject {
    /// How fast the time runs against the host clock.
    var _effectiveRate: Double { get }
    /// The time at a host time.
    func _time(atHost host: CMTime) -> CMTime
    /// The host time at a time, when the rate isn't zero.
    func _hostTime(at time: CMTime) -> CMTime
}

func _hostNow() -> CMTime { CMTime(value: Int64(DispatchTime.now().uptimeNanoseconds), timescale: 1_000_000_000) }

/// A clock or a timebase.
public protocol CMSyncProtocol: Sendable {
    func rate<T>(relativeTo clockOrTimebase: T) -> Double where T: CMSyncProtocol
    func rateAndAnchorTime<T>(relativeTo clockOrTimebase: T) throws -> (rate: Double, anchorTime: CMTime, referenceTime: CMTime)
        where T: CMSyncProtocol
    func convertTime<T>(_ time: CMTime, to clockOrTimebase: T) -> CMTime where T: CMSyncProtocol
    func mightDrift<T>(relativeTo clockOrTimebase: T) -> Bool where T: CMSyncProtocol
    var time: CMTime { get }
}

/// The error codes of the clock and timebase calls.
public struct CMSync: Sendable {
    public struct Error: Sendable {}
}

public typealias CMClockOrTimebase = CFTypeRef

private func _node(_ value: Any) -> _SyncNode? { value as? _SyncNode }

private func _rate(_ a: _SyncNode, relativeTo b: _SyncNode) -> Double {
    let rb = b._effectiveRate
    return rb == 0 ? 0 : a._effectiveRate / rb
}

private func _convert(_ time: CMTime, from a: _SyncNode, to b: _SyncNode) -> CMTime {
    guard time.isNumeric else { return time }
    if a === b { return time }
    guard a._effectiveRate != 0 else { return .invalid }
    return b._time(atHost: a._hostTime(at: time))
}

// MARK: - Clocks

/// A source of time that only moves forward. The host time clock is the only one.
public final class CMClock: Hashable, @unchecked Sendable, CMSyncProtocol, _SyncNode {
    /// What a clock and the clocks made by `init(referencing:)` from it share: which clock they are.
    private final class _Identity {
        /// Whether it stands for an audio device's clock, which may drift from the host time clock.
        let isAudio: Bool
        init(isAudio: Bool) { self.isAudio = isAudio }
    }
    private let _identity: _Identity

    init(_audio: Bool = false) { _identity = _Identity(isAudio: _audio) }

    /// Another reference to the same clock: it tells the same time and compares equal.
    public init(referencing object: CMClock) { _identity = object._identity }

    /// Whether the two clocks may drift apart: an audio clock may from any other clock.
    func _mightDrift(from other: CMClock) -> Bool {
        _identity !== other._identity && (_identity.isAudio || other._identity.isAudio)
    }

    public static func == (left: CMClock, right: CMClock) -> Bool { left._identity === right._identity }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(_identity)) }

    public static var typeID: CFTypeID { 79 }

    private static let _host = CMClock()

    /// The system's monotonic clock, in nanoseconds since the device started.
    public static var hostTimeClock: CMClock { _host }

    /// Nanoseconds, the host clock's units.
    public static func convertHostTimeToSystemUnits(_ hostTime: CMTime) -> UInt64 {
        let ns = hostTime.convertScale(1_000_000_000, method: .default)
        return ns.isNumeric && ns.value > 0 ? UInt64(ns.value) : 0
    }

    public static func convertSystemUnitsToHostTime(_ systemUnits: UInt64) -> CMTime {
        CMTime(value: Int64(clamping: systemUnits), timescale: 1_000_000_000)
    }

    public var time: CMTime { _hostNow() }

    /// The clock's time and the host time at the same moment: the same for the host time clock.
    public func anchorTime() throws -> (anchorTime: CMTime, referenceTime: CMTime) {
        let now = time
        return (now, now)
    }

    public func mightDrift(relativeTo otherClock: CMClock) -> Bool { _mightDrift(from: otherClock) }

    /// Does nothing: the host time clock can't stop.
    public func invalidate() {}

    public var implementsPreferredStartTimePattern: Bool { false }

    /// The times a clock prefers playback to start at.
    public struct StartTimePattern: Sendable, Hashable {
        public var clockStartTime: CMTime
        public var hostClockStartTime: CMTime
        public var deltaBetweenPreferredStartTimes: CMTime
        public init(clockStartTime: CMTime, hostClockStartTime: CMTime, deltaBetweenPreferredStartTimes: CMTime) {
            self.clockStartTime = clockStartTime
            self.hostClockStartTime = hostClockStartTime
            self.deltaBetweenPreferredStartTimes = deltaBetweenPreferredStartTimes
        }
    }

    /// Nil: the host time clock has no preferred start times.
    public func nextPreferredStartTimePattern() -> CMClock.StartTimePattern? { nil }

    public struct Error: Sendable {}

    // MARK: CMSyncProtocol

    public func rate<T>(relativeTo relativeToClockOrTimebase: T) -> Double where T: CMSyncProtocol {
        guard let other = _node(relativeToClockOrTimebase) else { return 0 }
        return _rate(self, relativeTo: other)
    }

    public func rateAndAnchorTime<T>(relativeTo clockOrTimebase: T) throws -> (rate: Double, anchorTime: CMTime, referenceTime: CMTime)
        where T: CMSyncProtocol {
        guard let other = _node(clockOrTimebase) else { throw CMSync.Error.invalidParameter }
        let now = time
        return (_rate(self, relativeTo: other), now, _convert(now, from: self, to: other))
    }

    public func convertTime<T>(_ time: CMTime, to clockOrTimebase: T) -> CMTime where T: CMSyncProtocol {
        guard let other = _node(clockOrTimebase) else { return .invalid }
        return _convert(time, from: self, to: other)
    }

    public func mightDrift<T>(relativeTo clockOrTimebase: T) -> Bool where T: CMSyncProtocol {
        _node(clockOrTimebase).flatMap(_rootClock).map(_mightDrift(from:)) ?? false
    }

    var _effectiveRate: Double { 1 }
    func _time(atHost host: CMTime) -> CMTime { host }
    func _hostTime(at time: CMTime) -> CMTime { time }
}

public func CMClockGetTypeID() -> CFTypeID { CMClock.typeID }
public func CMClockGetHostTimeClock() -> CMClock { .hostTimeClock }
public func CMClockGetTime(_ clock: CMClock) -> CMTime { clock.time }
public func CMClockConvertHostTimeToSystemUnits(_ hostTime: CMTime) -> UInt64 { CMClock.convertHostTimeToSystemUnits(hostTime) }
public func CMClockMakeHostTimeFromSystemUnits(_ hostTime: UInt64) -> CMTime { CMClock.convertSystemUnitsToHostTime(hostTime) }
public func CMClockInvalidate(_ clock: CMClock) { clock.invalidate() }

/// A clock for the device's audio output. Android doesn't hand out the output's own clock, so it runs with the
/// host time clock; it says it might drift from other clocks, as an audio device's clock may.
public func CMAudioClockCreate(allocator: CFAllocator?, clockOut: UnsafeMutablePointer<CMClock?>) -> OSStatus {
    clockOut.pointee = CMClock(_audio: true)
    return _noErr
}
public func CMClockMightDrift(_ clock: CMClock, otherClock: CMClock) -> Bool { clock.mightDrift(relativeTo: otherClock) }

public func CMClockGetAnchorTime(_ clock: CMClock, clockTimeOut: UnsafeMutablePointer<CMTime>,
                                 referenceClockTimeOut: UnsafeMutablePointer<CMTime>) -> OSStatus {
    let now = clock.time
    clockTimeOut.pointee = now
    referenceClockTimeOut.pointee = now
    return _noErr
}

// MARK: - Timebases

/// A time that runs at a rate, from an anchor, against a clock or another timebase. A new timebase is at zero
/// and stopped.
public final class CMTimebase: Hashable, @unchecked Sendable, CMSyncProtocol, _SyncNode {
    /// What a timebase and the timebases made by `init(referencing:)` from it share.
    private final class _Shared {
        let lock = NSRecursiveLock()
        var source: _SyncNode
        var rate: Double = 0
        var anchorTime: CMTime = .zero
        var anchorSourceTime: CMTime
        var children: [_WeakTimebase] = []
        var timers: [ObjectIdentifier: _TimebaseTimer] = [:]
        /// The timebase objects that are this timebase, which its notifications are posted for.
        var faces: [_WeakTimebase] = []
        init(source: _SyncNode) {
            self.source = source
            anchorSourceTime = source._time(atHost: _hostNow())
        }
    }

    private let _shared: _Shared
    private var lock: NSRecursiveLock { _shared.lock }
    private var _source: _SyncNode {
        get { _shared.source }
        set { _shared.source = newValue }
    }
    private var _rate: Double {
        get { _shared.rate }
        set { _shared.rate = newValue }
    }
    private var _anchorTime: CMTime {
        get { _shared.anchorTime }
        set { _shared.anchorTime = newValue }
    }
    private var _anchorSourceTime: CMTime {
        get { _shared.anchorSourceTime }
        set { _shared.anchorSourceTime = newValue }
    }
    private var _children: [_WeakTimebase] {
        get { _shared.children }
        _modify { yield &_shared.children }
        set { _shared.children = newValue }
    }
    private var _timers: [ObjectIdentifier: _TimebaseTimer] {
        get { _shared.timers }
        _modify { yield &_shared.timers }
        set { _shared.timers = newValue }
    }

    init(source: _SyncNode) {
        _shared = _Shared(source: source)
        _shared.faces = [_WeakTimebase(value: self)]
        (source as? CMTimebase)?._addChild(self)
    }

    /// Another reference to the same timebase: it has the same time, rate, source and timers, changes through
    /// either show in both, its notifications are posted for both, and it compares equal.
    public init(referencing object: CMTimebase) {
        _shared = object._shared
        lock.withLock {
            _shared.faces.removeAll { $0.value == nil }
            _shared.faces.append(_WeakTimebase(value: self))
        }
    }

    /// Posts a notification for each object that is this timebase.
    private func _post(_ name: NSNotification.Name) {
        let info = [CMTimebase.NotificationKey.eventTime.rawValue: time]
        for face in lock.withLock({ _shared.faces.compactMap(\.value) }) {
            NotificationCenter.default.post(name: name, object: face, userInfo: info)
        }
    }

    public static func == (left: CMTimebase, right: CMTimebase) -> Bool { left._shared === right._shared }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(_shared)) }

    public static var typeID: CFTypeID { 80 }

    public convenience init(sourceClock: CMClock) throws { self.init(source: sourceClock) }
    @available(*, deprecated, renamed: "init(sourceClock:)")
    public convenience init(masterClock: CMClock) throws { self.init(source: masterClock) }
    public convenience init(sourceTimebase: CMTimebase) throws { self.init(source: sourceTimebase) }
    @available(*, deprecated, renamed: "init(sourceTimebase:)")
    public convenience init(masterTimebase: CMTimebase) throws { self.init(source: masterTimebase) }

    private func _addChild(_ child: CMTimebase) {
        lock.withLock {
            _children.removeAll { $0.value == nil }
            _children.append(_WeakTimebase(value: child))
        }
    }

    // MARK: Source

    public var sourceTimebase: CMTimebase? { lock.withLock { _source as? CMTimebase } }
    public var sourceClock: CMClock? { lock.withLock { _source as? CMClock } }
    @available(*, deprecated, renamed: "sourceTimebase")
    public var masterTimebase: CMTimebase? { sourceTimebase }
    @available(*, deprecated, renamed: "sourceClock")
    public var masterClock: CMClock? { sourceClock }

    /// The clock or timebase it runs against. Changing it keeps the time where it is.
    public var source: any CMSyncProtocol {
        get { lock.withLock { _source as! any CMSyncProtocol } }
        set {
            guard let node = _node(newValue), (node as? CMTimebase) != self else { return }
            _setSource(node)
        }
    }

    @available(*, deprecated, renamed: "source")
    public var master: any CMSyncProtocol {
        get { source }
        set { source = newValue }
    }

    func _setSource(_ node: _SyncNode) {
        let before = _effectiveRate
        lock.withLock {
            let now = _currentTime()
            (_source as? CMTimebase)?._removeChild(self)
            _source = node
            _anchorTime = now
            _anchorSourceTime = node._time(atHost: _hostNow())
        }
        (node as? CMTimebase)?._addChild(self)
        _rateMayHaveChanged(from: before)
    }

    private func _removeChild(_ child: CMTimebase) { lock.withLock { _children.removeAll { $0.value === child || $0.value == nil } } }

    /// The clock at the end of the chain of sources.
    public var ultimateSourceClock: CMClock {
        var node: _SyncNode = self
        while let tb = node as? CMTimebase { node = tb.lock.withLock { tb._source } }
        return node as? CMClock ?? .hostTimeClock
    }

    @available(*, deprecated, renamed: "ultimateSourceClock")
    public var ultimateMasterClock: CMClock { ultimateSourceClock }

    // MARK: Time and rate

    private func _currentTime() -> CMTime { _time(atSource: _source._time(atHost: _hostNow())) }

    private func _time(atSource sourceTime: CMTime) -> CMTime {
        guard _rate != 0, sourceTime.isNumeric, _anchorSourceTime.isNumeric else { return _anchorTime }
        return _anchorTime + CMTimeMultiplyByFloat64(sourceTime - _anchorSourceTime, multiplier: _rate)
    }

    public var time: CMTime { lock.withLock { _currentTime() } }

    public func time(withTimescale timescale: CMTimeScale, rounding: CMTimeRoundingMethod = .default) -> CMTime {
        time.convertScale(timescale, method: rounding)
    }

    /// Moves the time, posting `timeJumped`.
    public func setTime(_ time: CMTime) throws {
        guard time.isValid else { throw CMTimebase.Error.invalidParameter }
        lock.withLock {
            _anchorTime = time
            _anchorSourceTime = _source._time(atHost: _hostNow())
        }
        _timeJumped()
    }

    /// Makes the timebase be at `anchorTime` when its source is at `referenceTime`.
    public func setAnchorTime(_ anchorTime: CMTime, referenceTime: CMTime) throws {
        guard anchorTime.isValid, referenceTime.isValid else { throw CMTimebase.Error.invalidParameter }
        lock.withLock {
            _anchorTime = anchorTime
            _anchorSourceTime = referenceTime
        }
        _timeJumped()
    }

    public var rate: Double { lock.withLock { _rate } }

    public var timeAndRate: (time: CMTime, rate: Double) { lock.withLock { (_currentTime(), _rate) } }

    /// Changes the rate from now on, posting `effectiveRateChanged`.
    public func setRate(_ rate: Double) throws {
        let before = _effectiveRate
        lock.withLock {
            _anchorTime = _currentTime()
            _anchorSourceTime = _source._time(atHost: _hostNow())
            _rate = rate
        }
        _rateMayHaveChanged(from: before)
    }

    public func setRateAndAnchorTime(rate: Double, anchorTime: CMTime, referenceTime: CMTime) throws {
        guard anchorTime.isValid, referenceTime.isValid else { throw CMTimebase.Error.invalidParameter }
        let before = _effectiveRate
        lock.withLock {
            _rate = rate
            _anchorTime = anchorTime
            _anchorSourceTime = referenceTime
        }
        _rateMayHaveChanged(from: before)
        _timeJumped()
    }

    /// The rate against the host clock: this rate times its sources'.
    public var effectiveRate: Double { _effectiveRate }

    var _effectiveRate: Double { lock.withLock { _rate * _source._effectiveRate } }

    func _time(atHost host: CMTime) -> CMTime { lock.withLock { _time(atSource: _source._time(atHost: host)) } }

    func _hostTime(at time: CMTime) -> CMTime {
        lock.withLock {
            guard _rate != 0 else { return .invalid }
            let sourceTime = _anchorSourceTime + CMTimeMultiplyByFloat64(time - _anchorTime, multiplier: 1 / _rate)
            return _source._hostTime(at: sourceTime)
        }
    }

    private func _rateMayHaveChanged(from before: Double) {
        if _effectiveRate != before {
            _post(CMTimebase.effectiveRateChanged)
        }
        _rescheduleTimers()
        for child in lock.withLock({ _children.compactMap(\.value) }) { child._sourceChanged() }
    }

    private func _sourceChanged() {
        _post(CMTimebase.effectiveRateChanged)
        _rescheduleTimers()
        for child in lock.withLock({ _children.compactMap(\.value) }) { child._sourceChanged() }
    }

    private func _timeJumped() {
        _post(CMTimebase.timeJumped)
        _rescheduleTimers()
        for child in lock.withLock({ _children.compactMap(\.value) }) { child._sourceChanged() }
    }

    /// Notifications are posted as things change, so there's nothing to wait for.
    public func notificationBarrier() throws {}

    // MARK: Timers

    /// A timer interval long enough never to come.
    public static let veryLongTimeInterval: CFTimeInterval = 256 * 365 * 24 * 60 * 60
    public static let farFuture: CFAbsoluteTime = 256 * 365 * 24 * 60 * 60

    /// Adds a timer to the run loop, to fire when `setTimerNextFireTime(_:fireTime:)` says. Until then it's set to
    /// fire in the far future.
    public func addTimer(_ timer: Timer, on runloop: RunLoop) throws {
        timer.fireDate = .distantFuture
        runloop.add(timer, forMode: .common)
        lock.withLock { _timers[ObjectIdentifier(timer)] = _TimebaseTimer(kind: .foundation(timer), fireTime: nil) }
    }

    public func removeTimer(_ timer: Timer) throws {
        lock.withLock { _timers[ObjectIdentifier(timer)] = nil }
        timer.fireDate = .distantFuture
    }

    /// Makes the timer fire when the timebase reaches `fireTime`, moving it when the rate or time changes.
    public func setTimerNextFireTime(_ timer: Timer, fireTime: CMTime) throws {
        try _setFireTime(ObjectIdentifier(timer), fireTime)
    }

    public func setTimerToFireImmediately(_ timer: Timer) throws {
        guard lock.withLock({ _timers[ObjectIdentifier(timer)] != nil }) else { throw CMTimebase.Error.invalidParameter }
        lock.withLock { _timers[ObjectIdentifier(timer)]?.fireTime = nil }
        timer.fireDate = Date()
    }

    public func addTimer<T>(_ timer: T) throws where T: DispatchSourceTimer {
        timer.schedule(deadline: .distantFuture)
        lock.withLock { _timers[ObjectIdentifier(timer as AnyObject)] = _TimebaseTimer(kind: .dispatch(timer), fireTime: nil) }
    }

    public func removeTimer<T>(_ timer: T) throws where T: DispatchSourceTimer {
        lock.withLock { _timers[ObjectIdentifier(timer as AnyObject)] = nil }
        timer.schedule(deadline: .distantFuture)
    }

    public func setTimerNextFireTime<T>(_ timer: T, fireTime: CMTime) throws where T: DispatchSourceTimer {
        try _setFireTime(ObjectIdentifier(timer as AnyObject), fireTime)
    }

    public func setTimerToFireImmediately<T>(_ timer: T) throws where T: DispatchSourceTimer {
        guard lock.withLock({ _timers[ObjectIdentifier(timer as AnyObject)] != nil }) else { throw CMTimebase.Error.invalidParameter }
        lock.withLock { _timers[ObjectIdentifier(timer as AnyObject)]?.fireTime = nil }
        timer.schedule(deadline: .now())
    }

    private func _setFireTime(_ id: ObjectIdentifier, _ fireTime: CMTime) throws {
        guard fireTime.isValid else { throw CMTimebase.Error.invalidParameter }
        let entry: _TimebaseTimer? = lock.withLock {
            _timers[id]?.fireTime = fireTime
            return _timers[id]
        }
        guard let entry else { throw CMTimebase.Error.invalidParameter }
        _schedule(entry)
    }

    /// Seconds from now until the timebase reaches the time, or nil if it never will at this rate.
    func _secondsUntil(_ fireTime: CMTime) -> Double? {
        let rate = _effectiveRate
        guard rate != 0, fireTime.isNumeric else { return nil }
        let seconds = (fireTime - time).seconds / rate
        return seconds.isFinite ? max(seconds, 0) : nil
    }

    private func _schedule(_ entry: _TimebaseTimer) {
        guard let fireTime = entry.fireTime else { return }
        let seconds = _secondsUntil(fireTime)
        switch entry.kind {
        case .foundation(let timer):
            timer.fireDate = seconds.map { Date().addingTimeInterval($0) } ?? .distantFuture
        case .dispatch(let timer):
            timer.schedule(deadline: seconds.map { .now() + $0 } ?? .distantFuture)
        }
    }

    private func _rescheduleTimers() {
        for entry in lock.withLock({ Array(_timers.values) }) { _schedule(entry) }
    }

    // MARK: Notifications

    /// Posted when the effective rate changes, with the time under `NotificationKey.eventTime`.
    public static let effectiveRateChanged = NSNotification.Name(kCMTimebaseNotification_EffectiveRateChanged)
    /// Posted when the time jumps.
    public static let timeJumped = NSNotification.Name(kCMTimebaseNotification_TimeJumped)

    public struct NotificationKey: RawRepresentable, Hashable, @unchecked Sendable {
        public typealias RawValue = CFString
        public var rawValue: CFString
        public init(rawValue: CFString) { self.rawValue = rawValue }
    }

    public struct Error: Sendable {}

    // MARK: CMSyncProtocol

    public func rate<T>(relativeTo relativeToClockOrTimebase: T) -> Double where T: CMSyncProtocol {
        guard let other = _node(relativeToClockOrTimebase) else { return 0 }
        return CoreMedia._rate(self, relativeTo: other)
    }

    public func rateAndAnchorTime<T>(relativeTo clockOrTimebase: T) throws -> (rate: Double, anchorTime: CMTime, referenceTime: CMTime)
        where T: CMSyncProtocol {
        guard let other = _node(clockOrTimebase) else { throw CMSync.Error.invalidParameter }
        let host = _hostNow()
        return (CoreMedia._rate(self, relativeTo: other), _time(atHost: host), other._time(atHost: host))
    }

    public func convertTime<T>(_ time: CMTime, to clockOrTimebase: T) -> CMTime where T: CMSyncProtocol {
        guard let other = _node(clockOrTimebase) else { return .invalid }
        return _convert(time, from: self, to: other)
    }

    public func mightDrift<T>(relativeTo clockOrTimebase: T) -> Bool where T: CMSyncProtocol {
        guard let mine = _rootClock(self), let other = _node(clockOrTimebase).flatMap(_rootClock) else { return false }
        return mine._mightDrift(from: other)
    }

    var _sourceNode: _SyncNode { lock.withLock { _source } }
}

/// The clock a clock or timebase runs from, at the end of its chain of sources.
func _rootClock(_ node: _SyncNode) -> CMClock? {
    var node = node
    while let timebase = node as? CMTimebase { node = timebase._sourceNode }
    return node as? CMClock
}

private struct _WeakTimebase {
    weak var value: CMTimebase?
}

private struct _TimebaseTimer {
    enum Kind {
        case foundation(Timer)
        case dispatch(any DispatchSourceTimer)
    }
    var kind: Kind
    var fireTime: CMTime?
}

// MARK: - Timebase functions

private func _status(_ body: () throws -> Void) -> OSStatus {
    do {
        try body()
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

public func CMTimebaseGetTypeID() -> CFTypeID { CMTimebase.typeID }

public func CMTimebaseCreateWithSourceClock(allocator: CFAllocator?, sourceClock: CMClock,
                                            timebaseOut: UnsafeMutablePointer<CMTimebase?>) -> OSStatus {
    timebaseOut.pointee = CMTimebase(source: sourceClock)
    return _noErr
}

public func CMTimebaseCreateWithSourceTimebase(allocator: CFAllocator?, sourceTimebase: CMTimebase,
                                               timebaseOut: UnsafeMutablePointer<CMTimebase?>) -> OSStatus {
    timebaseOut.pointee = CMTimebase(source: sourceTimebase)
    return _noErr
}

@available(*, deprecated, renamed: "CMTimebaseCreateWithSourceClock(allocator:sourceClock:timebaseOut:)")
public func CMTimebaseCreateWithMasterClock(allocator: CFAllocator?, masterClock: CMClock,
                                            timebaseOut: UnsafeMutablePointer<CMTimebase?>) -> OSStatus {
    CMTimebaseCreateWithSourceClock(allocator: allocator, sourceClock: masterClock, timebaseOut: timebaseOut)
}

@available(*, deprecated, renamed: "CMTimebaseCreateWithSourceTimebase(allocator:sourceTimebase:timebaseOut:)")
public func CMTimebaseCreateWithMasterTimebase(allocator: CFAllocator?, masterTimebase: CMTimebase,
                                               timebaseOut: UnsafeMutablePointer<CMTimebase?>) -> OSStatus {
    CMTimebaseCreateWithSourceTimebase(allocator: allocator, sourceTimebase: masterTimebase, timebaseOut: timebaseOut)
}

public func CMTimebaseCopySource(_ timebase: CMTimebase) -> CMClockOrTimebase { timebase.source as AnyObject }
public func CMTimebaseCopySourceClock(_ timebase: CMTimebase) -> CMClock? { timebase.sourceClock }
public func CMTimebaseCopySourceTimebase(_ timebase: CMTimebase) -> CMTimebase? { timebase.sourceTimebase }
public func CMTimebaseCopyUltimateSourceClock(_ timebase: CMTimebase) -> CMClock { timebase.ultimateSourceClock }

@available(*, deprecated, renamed: "CMTimebaseCopySource(_:)")
public func CMTimebaseCopyMaster(_ timebase: CMTimebase) -> CMClockOrTimebase { CMTimebaseCopySource(timebase) }
@available(*, deprecated, renamed: "CMTimebaseCopySourceClock(_:)")
public func CMTimebaseCopyMasterClock(_ timebase: CMTimebase) -> CMClock? { timebase.sourceClock }
@available(*, deprecated, renamed: "CMTimebaseCopySourceTimebase(_:)")
public func CMTimebaseCopyMasterTimebase(_ timebase: CMTimebase) -> CMTimebase? { timebase.sourceTimebase }
@available(*, deprecated, renamed: "CMTimebaseCopyUltimateSourceClock(_:)")
public func CMTimebaseCopyUltimateMasterClock(_ timebase: CMTimebase) -> CMClock { timebase.ultimateSourceClock }
@available(*, deprecated, renamed: "CMTimebaseCopySource(_:)")
public func CMTimebaseGetMaster(_ timebase: CMTimebase) -> CMClockOrTimebase? { CMTimebaseCopySource(timebase) }
@available(*, deprecated, renamed: "CMTimebaseCopySourceClock(_:)")
public func CMTimebaseGetMasterClock(_ timebase: CMTimebase) -> CMClock? { timebase.sourceClock }
@available(*, deprecated, renamed: "CMTimebaseCopySourceTimebase(_:)")
public func CMTimebaseGetMasterTimebase(_ timebase: CMTimebase) -> CMTimebase? { timebase.sourceTimebase }
@available(*, deprecated, renamed: "CMTimebaseCopyUltimateSourceClock(_:)")
public func CMTimebaseGetUltimateMasterClock(_ timebase: CMTimebase) -> CMClock? { timebase.ultimateSourceClock }

public func CMTimebaseSetSourceClock(_ timebase: CMTimebase, _ newSourceClock: CMClock) -> OSStatus {
    timebase._setSource(newSourceClock)
    return _noErr
}

public func CMTimebaseSetSourceTimebase(_ timebase: CMTimebase, _ newSourceTimebase: CMTimebase) -> OSStatus {
    guard newSourceTimebase != timebase else { return kCMTimebaseError_InvalidParameter }
    timebase._setSource(newSourceTimebase)
    return _noErr
}

@available(*, deprecated, renamed: "CMTimebaseSetSourceClock(_:_:)")
public func CMTimebaseSetMasterClock(_ timebase: CMTimebase, _ newMasterClock: CMClock) -> OSStatus {
    CMTimebaseSetSourceClock(timebase, newMasterClock)
}

@available(*, deprecated, renamed: "CMTimebaseSetSourceTimebase(_:_:)")
public func CMTimebaseSetMasterTimebase(_ timebase: CMTimebase, _ newMasterTimebase: CMTimebase) -> OSStatus {
    CMTimebaseSetSourceTimebase(timebase, newMasterTimebase)
}

public func CMTimebaseGetTime(_ timebase: CMTimebase) -> CMTime { timebase.time }

public func CMTimebaseGetTimeWithTimeScale(_ timebase: CMTimebase, timescale: CMTimeScale, method: CMTimeRoundingMethod) -> CMTime {
    timebase.time(withTimescale: timescale, rounding: method)
}

public func CMTimebaseSetTime(_ timebase: CMTimebase, time: CMTime) -> OSStatus { _status { try timebase.setTime(time) } }

public func CMTimebaseSetAnchorTime(_ timebase: CMTimebase, timebaseTime: CMTime, immediateSourceTime: CMTime) -> OSStatus {
    _status { try timebase.setAnchorTime(timebaseTime, referenceTime: immediateSourceTime) }
}

@available(*, deprecated, renamed: "CMTimebaseSetAnchorTime(_:timebaseTime:immediateSourceTime:)")
public func CMTimebaseSetAnchorTime(_ timebase: CMTimebase, timebaseTime: CMTime, immediateMasterTime: CMTime) {
    _ = CMTimebaseSetAnchorTime(timebase, timebaseTime: timebaseTime, immediateSourceTime: immediateMasterTime)
}

public func CMTimebaseGetRate(_ timebase: CMTimebase) -> Float64 { timebase.rate }

public func CMTimebaseGetTimeAndRate(_ timebase: CMTimebase, timeOut: UnsafeMutablePointer<CMTime>?,
                                     rateOut: UnsafeMutablePointer<Float64>?) -> OSStatus {
    let (time, rate) = timebase.timeAndRate
    timeOut?.pointee = time
    rateOut?.pointee = rate
    return _noErr
}

public func CMTimebaseSetRate(_ timebase: CMTimebase, rate: Float64) -> OSStatus { _status { try timebase.setRate(rate) } }

public func CMTimebaseSetRateAndAnchorTime(_ timebase: CMTimebase, rate: Float64, anchorTime timebaseTime: CMTime,
                                           immediateSourceTime: CMTime) -> OSStatus {
    _status { try timebase.setRateAndAnchorTime(rate: rate, anchorTime: timebaseTime, referenceTime: immediateSourceTime) }
}

@available(*, deprecated, renamed: "CMTimebaseSetRateAndAnchorTime(_:rate:anchorTime:immediateSourceTime:)")
public func CMTimebaseSetRateAndAnchorTime(_ timebase: CMTimebase, rate: Double, anchorTime: CMTime, immediateMasterTime: CMTime) {
    _ = CMTimebaseSetRateAndAnchorTime(timebase, rate: rate, anchorTime: anchorTime, immediateSourceTime: immediateMasterTime)
}

public func CMTimebaseGetEffectiveRate(_ timebase: CMTimebase) -> Float64 { timebase.effectiveRate }

public func CMTimebaseNotificationBarrier(_ timebase: CMTimebase) -> OSStatus { _noErr }

// MARK: - Sync functions

public func CMSyncGetTime(_ clockOrTimebase: CMClockOrTimebase) -> CMTime {
    _node(clockOrTimebase).map { $0._time(atHost: _hostNow()) } ?? .invalid
}

public func CMSyncConvertTime(_ time: CMTime, from fromClockOrTimebase: CMClockOrTimebase,
                              to toClockOrTimebase: CMClockOrTimebase) -> CMTime {
    guard let a = _node(fromClockOrTimebase), let b = _node(toClockOrTimebase) else { return .invalid }
    return _convert(time, from: a, to: b)
}

public func CMSyncGetRelativeRate(_ ofClockOrTimebase: CMClockOrTimebase, relativeTo relativeToClockOrTimebase: CMClockOrTimebase) -> Float64 {
    guard let a = _node(ofClockOrTimebase), let b = _node(relativeToClockOrTimebase) else { return 0 }
    return _rate(a, relativeTo: b)
}

public func CMSyncGetRelativeRateAndAnchorTime(_ ofClockOrTimebase: CMClockOrTimebase,
                                               relativeTo relativeToClockOrTimebase: CMClockOrTimebase,
                                               relativeRateOut outRelativeRate: UnsafeMutablePointer<Float64>?,
                                               anchorTimeOut outOfClockOrTimebaseAnchorTime: UnsafeMutablePointer<CMTime>?,
                                               relativeToAnchorTimeOut outRelativeToClockOrTimebaseAnchorTime: UnsafeMutablePointer<CMTime>?) -> OSStatus {
    guard let a = _node(ofClockOrTimebase), let b = _node(relativeToClockOrTimebase) else { return kCMSyncError_InvalidParameter }
    let host = _hostNow()
    outRelativeRate?.pointee = _rate(a, relativeTo: b)
    outOfClockOrTimebaseAnchorTime?.pointee = a._time(atHost: host)
    outRelativeToClockOrTimebaseAnchorTime?.pointee = b._time(atHost: host)
    return _noErr
}

/// False: every clock and timebase here runs off the one host clock.
public func CMSyncMightDrift(_ clockOrTimebase1: CMClockOrTimebase, _ clockOrTimebase2: CMClockOrTimebase) -> Bool {
    guard let a = _node(clockOrTimebase1).flatMap(_rootClock), let b = _node(clockOrTimebase2).flatMap(_rootClock) else { return false }
    return a._mightDrift(from: b)
}

// MARK: - Timebase timers as dispatch sources

/// The timer a dispatch source is, or nil when it's another kind of source.
private func _timerSource(_ source: DispatchSource) -> DispatchSourceTimer? { (source as AnyObject) as? DispatchSourceTimer }

private func _timerStatus(_ body: () throws -> Void) -> OSStatus {
    do {
        try body()
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

/// Adds a timer dispatch source to fire at times on the timebase. Until a fire time is set it's set to fire in
/// the far future.
public func CMTimebaseAddTimerDispatchSource(_ timebase: CMTimebase, timerSource: DispatchSource) -> OSStatus {
    guard let timer = _timerSource(timerSource) else { return kCMTimebaseError_InvalidParameter }
    return _timerStatus { try timebase.addTimer(timer) }
}

public func CMTimebaseRemoveTimerDispatchSource(_ timebase: CMTimebase, timerSource: DispatchSource) -> OSStatus {
    guard let timer = _timerSource(timerSource) else { return kCMTimebaseError_InvalidParameter }
    return _timerStatus { try timebase.removeTimer(timer) }
}

public func CMTimebaseSetTimerDispatchSourceNextFireTime(_ timebase: CMTimebase, timerSource: DispatchSource, fireTime: CMTime,
                                                         flags: UInt32) -> OSStatus {
    guard let timer = _timerSource(timerSource) else { return kCMTimebaseError_InvalidParameter }
    return _timerStatus { try timebase.setTimerNextFireTime(timer, fireTime: fireTime) }
}

public func CMTimebaseSetTimerDispatchSourceToFireImmediately(_ timebase: CMTimebase, timerSource: DispatchSource) -> OSStatus {
    guard let timer = _timerSource(timerSource) else { return kCMTimebaseError_InvalidParameter }
    return _timerStatus { try timebase.setTimerToFireImmediately(timer) }
}
