// TimelineView, Canvas, springs, and the keyframe animator modifiers (keyframes themselves are in Graphics/Keyframes.swift).
import UIKit

// MARK: TimelineView

/// How often a timeline should update: `.lowFrequency` while the app shows a low-power display.
public enum TimelineScheduleMode: Hashable, Sendable {
    case normal
    case lowFrequency
}

/// When a timeline view updates: a sequence of dates.
public protocol TimelineSchedule {
    associatedtype Entries: Sequence where Self.Entries.Element == Date
    typealias Mode = TimelineScheduleMode

    /// The dates the view updates at, from `startDate` on.
    func entries(from startDate: Date, mode: Self.Mode) -> Self.Entries

    /// The first update after `date`. Defaults to the first entry later than `date`.
    func _nextDate(after date: Date) -> Date?
}

extension TimelineSchedule {
    public func _nextDate(after date: Date) -> Date? {
        entries(from: date, mode: .normal).lazy.prefix(10_000).first { $0 > date }
    }
}

public struct PeriodicTimelineSchedule: TimelineSchedule {
    let start: Date
    let interval: TimeInterval
    public init(from startDate: Date, by interval: TimeInterval) {
        start = startDate
        self.interval = interval
    }

    /// Dates `interval` apart in step with the schedule's start, from the last one at or before `startDate`.
    public struct Entries: Sequence, IteratorProtocol {
        public typealias Element = Date
        public typealias Iterator = PeriodicTimelineSchedule.Entries
        var upcoming: Date?
        let interval: TimeInterval
        public mutating func next() -> Date? {
            guard let date = upcoming else { return nil }
            upcoming = interval > 0 ? date.addingTimeInterval(interval) : nil
            return date
        }
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        guard interval > 0, startDate > start else { return Entries(upcoming: start, interval: interval) }
        let steps = (startDate.timeIntervalSince(start) / interval).rounded(.down)
        return Entries(upcoming: start.addingTimeInterval(steps * interval), interval: interval)
    }

    public func _nextDate(after date: Date) -> Date? {
        guard interval > 0 else { return nil }
        if date < start { return start }
        let steps = ((date.timeIntervalSince(start)) / interval).rounded(.down) + 1
        return start.addingTimeInterval(steps * interval)
    }
}

public struct EveryMinuteTimelineSchedule: TimelineSchedule {
    public init() {}

    /// `startDate`, then the start of every minute after it.
    public struct Entries: Sequence, IteratorProtocol {
        public typealias Element = Date
        public typealias Iterator = EveryMinuteTimelineSchedule.Entries
        var upcoming: Date
        public mutating func next() -> Date? {
            let date = upcoming
            let minute = (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 60
            upcoming = Date(timeIntervalSinceReferenceDate: minute)
            return date
        }
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { Entries(upcoming: startDate) }

    public func _nextDate(after date: Date) -> Date? {
        let seconds = date.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: (seconds / 60).rounded(.down) * 60 + 60)
    }
}

/// Updates for animation: AndroidKit updates 30 times a second (or at `minimumInterval`) unless paused.
public struct AnimationTimelineSchedule: TimelineSchedule {
    let interval: TimeInterval
    let paused: Bool
    public init(minimumInterval: Double? = nil, paused: Bool = false) {
        interval = max(minimumInterval ?? 1.0 / 30, 1.0 / 60)
        self.paused = paused
    }

    /// `startDate`, then a date every interval; nothing after `startDate` while paused.
    public struct Entries: Sequence, IteratorProtocol {
        public typealias Element = Date
        public typealias Iterator = AnimationTimelineSchedule.Entries
        var upcoming: Date?
        let interval: TimeInterval
        let paused: Bool
        public mutating func next() -> Date? {
            guard let date = upcoming else { return nil }
            upcoming = paused ? nil : date.addingTimeInterval(interval)
            return date
        }
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        // Low-frequency mode updates at most once a second.
        Entries(upcoming: startDate, interval: mode == .lowFrequency ? max(interval, 1) : interval, paused: paused)
    }

    public func _nextDate(after date: Date) -> Date? { paused ? nil : date.addingTimeInterval(interval) }
}

public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule where Entries.Element == Date {
    let source: Entries
    let dates: [Date]
    public init(_ dates: Entries) {
        source = dates
        self.dates = Array(dates).sorted()
    }

    /// The dates the schedule was made with.
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { source }

    public func _nextDate(after date: Date) -> Date? { dates.first { $0 > date } }
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule { .init(from: startDate, by: interval) }
}

extension TimelineSchedule where Self == EveryMinuteTimelineSchedule {
    public static var everyMinute: EveryMinuteTimelineSchedule { .init() }
}

extension TimelineSchedule where Self == AnimationTimelineSchedule {
    public static var animation: AnimationTimelineSchedule { .init() }
    public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule {
        .init(minimumInterval: minimumInterval, paused: paused)
    }
}

extension TimelineSchedule {
    public static func explicit<S: Sequence>(_ dates: S) -> ExplicitTimelineSchedule<S> where Self == ExplicitTimelineSchedule<S> { .init(dates) }
}

/// The context a `TimelineView`'s content gets, as on iOS: one type for every timeline, so a closure that reads it
/// doesn't make its own type depend on the view it builds.
public typealias TimelineViewDefaultContext = TimelineView<EveryMinuteTimelineSchedule, Never>.Context

/// A view that's made again from the date at each of a schedule's dates.
public struct TimelineView<Schedule: TimelineSchedule, Content: View>: View {
    public struct Context {
        public enum Cadence: Comparable, Sendable {
            case live, seconds, minutes

            private var rank: Int {
                switch self {
                case .live: 0
                case .seconds: 1
                case .minutes: 2
                }
            }

            public static func < (lhs: Cadence, rhs: Cadence) -> Bool { lhs.rank < rhs.rank }
        }
        public let date: Date
        public let cadence: Cadence
        let invalidate: @MainActor () -> Void

        init(date: Date, cadence: Cadence, invalidate: @escaping @MainActor () -> Void = {}) {
            self.date = date
            self.cadence = cadence
            self.invalidate = invalidate
        }

        /// Makes the timeline's content again now, outside its schedule.
        public func invalidateTimelineContent() { MainActor.assumeIsolated { invalidate() } }
    }

    let schedule: Schedule
    let content: (TimelineViewDefaultContext) -> Content
    @State private var date = Date()

    public init(_ schedule: Schedule, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) {
        self.schedule = schedule
        self.content = content
    }

    public var body: some View {
        let state = $date
        return content(TimelineViewDefaultContext(date: date, cadence: .live, invalidate: { state.wrappedValue = Date() }))
            .task(id: _ScheduleKey(schedule)) { await run() }
    }

    @MainActor private func run() async {
        while !Task.isCancelled {
            let now = Date()
            guard let next = schedule._nextDate(after: now) else { return }
            let wait = max(0, next.timeIntervalSince(now))
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            if Task.isCancelled { return }
            date = Date()
        }
    }
}

/// A schedule's identity for restarting the timer: its type and, when it can tell, whether it's paused.
struct _ScheduleKey: Equatable {
    let type: ObjectIdentifier
    let paused: Bool
    init<S: TimelineSchedule>(_ schedule: S) {
        type = ObjectIdentifier(S.self)
        paused = (schedule as? AnimationTimelineSchedule)?.paused ?? false
    }
}

/// A damped spring: its mass, stiffness and damping, and its closed-form motion, which code that drives its own
/// animation (in a `TimelineView`, say) samples with `value(…)` and `velocity(…)`.
public struct Spring: Hashable, Sendable {
    public let mass: Double
    public let stiffness: Double
    public let damping: Double

    /// A spring that settles in about `duration` seconds; `bounce` 0 is critically damped, up to 1 bouncier and
    /// below 0 overdamped.
    public init(duration: TimeInterval = 0.5, bounce: Double = 0) {
        self.init(response: duration, dampingRatio: bounce >= 0 ? 1 - bounce : 1 / (1 + bounce))
    }

    /// A spring whose undamped period is `response` seconds, with `dampingRatio` 1 critically damped.
    public init(response: Double, dampingRatio: Double) {
        let response = max(response, 0.0001)
        mass = 1
        stiffness = pow(2 * .pi / response, 2)
        damping = 4 * .pi * dampingRatio / response
    }

    public init(mass: Double = 1, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {
        self.mass = max(mass, 0.0001)
        self.stiffness = max(stiffness, 0.0001)
        let critical = 2 * (self.stiffness * self.mass).squareRoot()
        self.damping = allowOverDamping ? max(damping, 0) : min(max(damping, 0), critical)
    }

    public init(settlingDuration: TimeInterval, dampingRatio: Double, epsilon: Double = 0.001) {
        // The envelope e^(-ζω₀t) falls to epsilon at the settling duration.
        let ratio = max(dampingRatio, 0.0001)
        let naturalFrequency = -log(epsilon) / (ratio * max(settlingDuration, 0.0001))
        self.init(response: 2 * .pi / naturalFrequency, dampingRatio: ratio)
    }

    public var response: Double { 2 * .pi * (mass / stiffness).squareRoot() }
    public var dampingRatio: Double { damping / (2 * (stiffness * mass).squareRoot()) }
    public var duration: TimeInterval { response }
    public var bounce: Double { dampingRatio <= 1 ? 1 - dampingRatio : 1 / dampingRatio - 1 }
    public var settlingDuration: TimeInterval { settlingDuration(target: 1.0, epsilon: 0.001) }

    /// The spring's offset from its rest point at `time`, for a start offset of 1 and no start velocity
    /// (`position`), and for no start offset and a start velocity of 1 (`velocity`); and the rates of both.
    private func coefficients(at time: TimeInterval) -> (offset: Double, velocity: Double, offsetRate: Double,
                                                        velocityRate: Double)
    {
        let t = max(time, 0)
        let omega = (stiffness / mass).squareRoot()
        let zeta = dampingRatio
        if zeta < 1 - 1e-9 {
            let omegaD = omega * (1 - zeta * zeta).squareRoot()
            let decay = exp(-zeta * omega * t), c = cos(omegaD * t), s = sin(omegaD * t)
            let x0 = decay * (c + zeta * omega / omegaD * s)
            let v0 = decay * s / omegaD
            let dx0 = -decay * omega * omega / omegaD * s
            let dv0 = decay * (c - zeta * omega / omegaD * s)
            return (x0, v0, dx0, dv0)
        } else if zeta > 1 + 1e-9 {
            let root = (zeta * zeta - 1).squareRoot()
            let r1 = -omega * (zeta - root), r2 = -omega * (zeta + root)
            let e1 = exp(r1 * t), e2 = exp(r2 * t)
            // x(t) = a·e^(r1 t) + b·e^(r2 t), with a + b = x₀ and a·r1 + b·r2 = v₀.
            let x0 = (-r2 * e1 + r1 * e2) / (r1 - r2)
            let v0 = (e1 - e2) / (r1 - r2)
            let dx0 = (-r2 * r1 * e1 + r1 * r2 * e2) / (r1 - r2)
            let dv0 = (r1 * e1 - r2 * e2) / (r1 - r2)
            return (x0, v0, dx0, dv0)
        } else {
            let decay = exp(-omega * t)
            return (decay * (1 + omega * t), decay * t, -decay * omega * omega * t, decay * (1 - omega * t))
        }
    }

    /// The value at `time` of a spring that starts at zero, moving at `initialVelocity`, toward `target`.
    public func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        value(fromValue: .zero, toValue: target, initialVelocity: initialVelocity, time: time)
    }

    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        velocity(fromValue: .zero, toValue: target, initialVelocity: initialVelocity, time: time)
    }

    /// The value at `time` of a spring that starts at `fromValue`, moving at `initialVelocity`, toward `toValue`.
    public func value<V: VectorArithmetic>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        let k = coefficients(at: time)
        var offset = fromValue - toValue
        offset.scale(by: k.offset)
        var moving = initialVelocity
        moving.scale(by: k.velocity)
        return toValue + offset + moving
    }

    public func velocity<V: VectorArithmetic>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        let k = coefficients(at: time)
        var offset = fromValue - toValue
        offset.scale(by: k.offsetRate)
        var moving = initialVelocity
        moving.scale(by: k.velocityRate)
        return offset + moving
    }

    /// How long until the spring stays within `epsilon` of `target`, from zero.
    public func settlingDuration<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, epsilon: Double)
        -> TimeInterval
    {
        let omega = (stiffness / mass).squareRoot()
        let rate = dampingRatio <= 1 ? dampingRatio * omega : omega * (dampingRatio - (dampingRatio * dampingRatio - 1).squareRoot())
        let amplitude = target.magnitudeSquared.squareRoot() + initialVelocity.magnitudeSquared.squareRoot() / omega
        guard amplitude > epsilon, rate > 0 else { return 0 }
        return log(amplitude / epsilon) / rate
    }
}

extension View {
    /// Animates a value through keyframes, re-rendering `content` with it on each frame (see `KeyframeAnimator`).
    public func keyframeAnimator<Value, Content: View>(initialValue: Value, repeating: Bool = true,
                                                       @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> Content,
                                                       @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View {
        KeyframeAnimator(initialValue: initialValue, repeating: repeating,
                         content: { value in content(PlaceholderContentView(content: self), value) }, keyframes: keyframes)
    }

    public func keyframeAnimator<Value, Content: View>(initialValue: Value, trigger: some Equatable,
                                                       @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> Content,
                                                       @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View {
        KeyframeAnimator(initialValue: initialValue, trigger: trigger,
                         content: { value in content(PlaceholderContentView(content: self), value) }, keyframes: keyframes)
    }

    /// Groups the view's geometry for animations: nothing to do without animations.
    public func geometryGroup() -> some View { self }
}

/// The view a keyframe or phase animator's content modifies.
public struct PlaceholderContentView<Value>: View {
    let content: AnyView
    init(content: Value) where Value: View { self.content = AnyView(content) }
    init<C: View>(erasing content: C) { self.content = AnyView(content) }
    public var body: some View { content }
}

extension Path {

    /// The area the path covers when stroked with `style`, as a path to fill (see `CGPath.copy(strokingWithWidth:…)`:
    /// fill it with the default non-zero rule).
    public func strokedPath(_ style: StrokeStyle) -> Path {
        Path(cgPath._strokedOutline(width: style.lineWidth, cap: style.lineCap, join: style.lineJoin,
                                    miterLimit: style.miterLimit, dashes: style.dash, dashPhase: style.dashPhase))
    }
}
