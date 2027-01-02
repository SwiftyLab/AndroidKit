// Gestures: taps, long presses, drags, pinches and rotations on UIKit gesture recognizers, and the gestures made
// from them (callbacks, mapped values, gesture state, and simultaneous, sequenced and exclusive pairs).
import UIKit

/// A gesture a view can recognize.
@MainActor @preconcurrency
public protocol Gesture<Value> {
    associatedtype Value
    associatedtype Body: Gesture
    @MainActor @preconcurrency var body: Self.Body { get }
}

extension Never: Gesture {
    public typealias Value = Never
}

extension Gesture where Body == Never {
    public var body: Never { fatalError("\(Self.self) is a primitive gesture") }
}

// MARK: Recognizer plumbing

/// Where a gesture is in its recognition.
enum _GesturePhase {
    case changed, ended, cancelled
}

/// What a gesture's recognizers report: a phase and the gesture's value.
typealias _GestureSink = @MainActor (_GesturePhase, Any) -> Void

/// A gesture that makes UIKit recognizers and reports its values through a sink.
@MainActor protocol _GestureMaking {
    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer]
}

/// The recognizers of any gesture: its own, or its body's.
@MainActor func _recognizers<G: Gesture>(for gesture: G, _ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
    if let making = gesture as? any _GestureMaking { return making._makeRecognizers(sink) }
    if G.Body.self == Never.self { return [] }
    return _recognizers(for: gesture.body, sink)
}

/// The recognizers of a gesture whose type isn't known.
@MainActor func _recognizers(forAny gesture: any Gesture, _ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
    _recognizers(for: gesture, sink)
}

extension Gesture {
    /// The gesture's first recognizer, with callbacks that do nothing (for tests).
    func makeRecognizer() -> UIGestureRecognizer? { _recognizers(for: self) { _, _ in }.first }
}

/// The touch types of a gesture's input kinds, for a recognizer's `allowedTouchTypes`.
func _allowedTouchTypes(_ kinds: GestureInputKinds) -> [NSNumber] {
    var types: [NSNumber] = []
    if kinds.contains(.directTouch) { types.append(NSNumber(value: UITouch.TouchType.direct.rawValue)) }
    if kinds.contains(.indirectTouch) { types.append(NSNumber(value: UITouch.TouchType.indirect.rawValue)) }
    if kinds.contains(.pencil) { types.append(NSNumber(value: UITouch.TouchType.pencil.rawValue)) }
    if kinds.contains(.pointer) { types.append(NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)) }
    return types
}

/// The kinds of input a gesture responds to.
public struct GestureInputKinds: OptionSet, Sendable {
    public typealias ArrayLiteralElement = GestureInputKinds
    public typealias Element = GestureInputKinds
    public typealias RawValue = Int8

    public let rawValue: Int8
    public init(rawValue: Int8) { self.rawValue = rawValue }

    public static let directTouch = GestureInputKinds(rawValue: 1)
    public static let indirectTouch = GestureInputKinds(rawValue: 2)
    public static let pencil = GestureInputKinds(rawValue: 4)
    public static let pointer = GestureInputKinds(rawValue: 8)
    public static let all: GestureInputKinds = [.directTouch, .indirectTouch, .pencil, .pointer]
}

// MARK: Primitive gestures

/// One or more taps.
public struct TapGesture: Gesture, _GestureMaking {
    public var count: Int
    var inputKinds: GestureInputKinds = .all
    nonisolated public init(count: Int = 1) { self.count = count }
    nonisolated public init(count: Int = 1, inputKinds: GestureInputKinds = .all) {
        self.count = count
        self.inputKinds = inputKinds
    }
    public typealias Value = Void
    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let recognizer = UITapGestureRecognizer { recognizer in
            if recognizer.state == .ended { sink(.ended, ()) }
        }
        recognizer.numberOfTapsRequired = count
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        return [recognizer]
    }
}

/// A press held for a time. Its value turns true when the press is recognized, and the gesture ends then.
public struct LongPressGesture: Gesture, _GestureMaking {
    public var minimumDuration: Double
    nonisolated public var maximumDistance: CGFloat
    var inputKinds: GestureInputKinds = .all
    nonisolated public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) {
        self.minimumDuration = minimumDuration
        self.maximumDistance = maximumDistance
    }
    nonisolated public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, inputKinds: GestureInputKinds = .all) {
        self.init(minimumDuration: minimumDuration, maximumDistance: maximumDistance)
        self.inputKinds = inputKinds
    }
    public typealias Value = Bool
    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let recognizer = UILongPressGestureRecognizer { recognizer in
            switch recognizer.state {
            case .began:
                sink(.changed, true)
                sink(.ended, true)
            case .cancelled, .failed: sink(.cancelled, false)
            default: break
            }
        }
        recognizer.minimumPressDuration = minimumDuration
        recognizer.allowableMovement = maximumDistance
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        return [recognizer]
    }
}

/// A drag: the touch's start, where it is now, and how far it's moved.
public struct DragGesture: Gesture, _GestureMaking {
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var location: CGPoint
        public var startLocation: CGPoint
        public var translation: CGSize
        public var velocity: CGSize
        public var predictedEndLocation: CGPoint
        public var predictedEndTranslation: CGSize

        public static func == (a: DragGesture.Value, b: DragGesture.Value) -> Bool {
            a.time == b.time && a.location == b.location && a.startLocation == b.startLocation && a.translation == b.translation
                && a.velocity == b.velocity && a.predictedEndLocation == b.predictedEndLocation
                && a.predictedEndTranslation == b.predictedEndTranslation
        }
    }

    public var minimumDistance: CGFloat
    public var coordinateSpace: CoordinateSpace
    var inputKinds: GestureInputKinds = .all

    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) {
        self.minimumDistance = minimumDistance
        self.coordinateSpace = coordinateSpace
    }

    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol) {
        self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace)
    }

    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local, inputKinds: GestureInputKinds = .all) {
        self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace)
        self.inputKinds = inputKinds
    }

    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        var start: CGPoint = .zero
        let space = coordinateSpace
        let recognizer = UIPanGestureRecognizer { recognizer in
            let pan = recognizer as! UIPanGestureRecognizer
            let view = space == .global ? nil : pan.view
            let location = pan.location(in: view)
            let translation = pan.translation(in: pan.view)
            if pan.state == .began { start = CGPoint(x: location.x - translation.x, y: location.y - translation.y) }
            let velocity = pan.velocity(in: pan.view)
            let value = Value(time: Date(), location: location, startLocation: start,
                              translation: CGSize(width: translation.x, height: translation.y),
                              velocity: CGSize(width: velocity.x, height: velocity.y),
                              predictedEndLocation: CGPoint(x: location.x + velocity.x * 0.25, y: location.y + velocity.y * 0.25),
                              predictedEndTranslation: CGSize(width: translation.x + velocity.x * 0.25, height: translation.y + velocity.y * 0.25))
            switch pan.state {
            case .began, .changed: sink(.changed, value)
            case .ended: sink(.ended, value)
            case .cancelled, .failed: sink(.cancelled, value)
            default: break
            }
        }
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        recognizer._minimumDistance = max(0, minimumDistance)
        return [recognizer]
    }
}

/// One or more taps, with where the last one was.
public struct SpatialTapGesture: Gesture, _GestureMaking {
    public struct Value: Equatable, @unchecked Sendable {
        public var location: CGPoint
    }

    public var count: Int
    public var coordinateSpace: CoordinateSpace
    var inputKinds: GestureInputKinds = .all

    @_disfavoredOverload
    nonisolated public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) {
        self.count = count
        self.coordinateSpace = coordinateSpace
    }

    nonisolated public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local) {
        self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace)
    }

    nonisolated public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, inputKinds: GestureInputKinds = .all) {
        self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace)
        self.inputKinds = inputKinds
    }

    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let space = coordinateSpace
        let recognizer = UITapGestureRecognizer { recognizer in
            guard recognizer.state == .ended else { return }
            // Window coordinates for `.global`; the view's own for the others.
            let location = recognizer.location(in: space == .global ? nil : recognizer.view)
            sink(.ended, Value(location: location))
        }
        recognizer.numberOfTapsRequired = count
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        return [recognizer]
    }
}

/// A pinch: how much the fingers have spread apart since they touched down.
public struct MagnifyGesture: Gesture, _GestureMaking {
    public struct Value: Equatable, Sendable {
        public var time: Date
        /// The distance between the fingers over their distance at the start.
        public var magnification: CGFloat
        /// How fast the magnification changes, per second.
        public var velocity: CGFloat
        /// Where the fingers started, as a fraction of the view's size.
        public var startAnchor: UnitPoint
        /// Where the fingers started, in the view.
        public var startLocation: CGPoint
    }

    public var minimumScaleDelta: CGFloat
    var inputKinds: GestureInputKinds = .all

    nonisolated public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }

    nonisolated public init(minimumScaleDelta: CGFloat = 0.01, inputKinds: GestureInputKinds = .all) {
        self.minimumScaleDelta = minimumScaleDelta
        self.inputKinds = inputKinds
    }

    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let minimumScaleDelta = minimumScaleDelta
        var start: CGPoint = .zero
        var started = false
        let recognizer = UIPinchGestureRecognizer { recognizer in
            let pinch = recognizer as! UIPinchGestureRecognizer
            let view = pinch.view
            if pinch.state == .began { start = pinch.location(in: view); started = false }
            let size = view?.bounds.size ?? .zero
            let value = Value(time: Date(), magnification: pinch.scale, velocity: pinch.velocity,
                              startAnchor: UnitPoint(x: size.width > 0 ? start.x / size.width : 0, y: size.height > 0 ? start.y / size.height : 0),
                              startLocation: start)
            switch pinch.state {
            case .began, .changed:
                // Changes start once the scale has moved by the minimum.
                if !started, abs(pinch.scale - 1) < minimumScaleDelta { return }
                started = true
                sink(.changed, value)
            case .ended: sink(.ended, value)
            case .cancelled, .failed: sink(.cancelled, value)
            default: break
            }
        }
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        return [recognizer]
    }
}

/// The older pinch gesture, whose value is only the magnification.
@available(*, deprecated, renamed: "MagnifyGesture")
public struct MagnificationGesture: Gesture, _GestureMaking {
    public typealias Value = CGFloat
    public typealias Body = Never
    var gesture: MagnifyGesture

    public var minimumScaleDelta: CGFloat {
        get { gesture.minimumScaleDelta }
        set { gesture.minimumScaleDelta = newValue }
    }

    public init(minimumScaleDelta: CGFloat = 0.01) { gesture = MagnifyGesture(minimumScaleDelta: minimumScaleDelta) }

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        gesture._makeRecognizers { phase, value in sink(phase, (value as! MagnifyGesture.Value).magnification) }
    }
}

/// A two-finger rotation: the angle turned since the fingers touched down.
public struct RotateGesture: Gesture, _GestureMaking {
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var rotation: Angle
        /// How fast the angle changes, per second.
        public var velocity: Angle
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint

        public static func == (a: RotateGesture.Value, b: RotateGesture.Value) -> Bool {
            a.time == b.time && a.rotation == b.rotation && a.velocity == b.velocity && a.startAnchor == b.startAnchor
                && a.startLocation == b.startLocation
        }
    }

    public var minimumAngleDelta: Angle
    var inputKinds: GestureInputKinds = .all

    nonisolated public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }

    nonisolated public init(minimumAngleDelta: Angle = .degrees(1), inputKinds: GestureInputKinds = .all) {
        self.minimumAngleDelta = minimumAngleDelta
        self.inputKinds = inputKinds
    }

    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let minimum = abs(minimumAngleDelta.radians)
        var start: CGPoint = .zero
        var started = false
        let recognizer = UIRotationGestureRecognizer { recognizer in
            let rotation = recognizer as! UIRotationGestureRecognizer
            let view = rotation.view
            if rotation.state == .began { start = rotation.location(in: view); started = false }
            let size = view?.bounds.size ?? .zero
            let value = Value(time: Date(), rotation: .radians(Double(rotation.rotation)), velocity: .radians(Double(rotation.velocity)),
                              startAnchor: UnitPoint(x: size.width > 0 ? start.x / size.width : 0, y: size.height > 0 ? start.y / size.height : 0),
                              startLocation: start)
            switch rotation.state {
            case .began, .changed:
                if !started, abs(Double(rotation.rotation)) < minimum { return }
                started = true
                sink(.changed, value)
            case .ended: sink(.ended, value)
            case .cancelled, .failed: sink(.cancelled, value)
            default: break
            }
        }
        recognizer.allowedTouchTypes = _allowedTouchTypes(inputKinds)
        return [recognizer]
    }
}

/// The older rotation gesture, whose value is only the angle.
@available(*, deprecated, renamed: "RotateGesture")
public struct RotationGesture: Gesture, _GestureMaking {
    public typealias Value = Angle
    public typealias Body = Never
    public var minimumAngleDelta: Angle

    nonisolated public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        RotateGesture(minimumAngleDelta: minimumAngleDelta)._makeRecognizers { phase, value in
            sink(phase, (value as! RotateGesture.Value).rotation)
        }
    }
}

// MARK: Callbacks, maps and state

/// A gesture that runs an action each time its value changes.
public struct _ChangedGesture<Content: Gesture>: Gesture, _GestureMaking {
    public var _content: Content
    let action: (Content.Value) -> Void
    public typealias Value = Content.Value
    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let action = action
        return _recognizers(for: _content) { phase, value in
            if phase == .changed, let value = value as? Content.Value { action(value) }
            sink(phase, value)
        }
    }
}

/// A gesture that runs an action when it ends.
public struct _EndedGesture<Content: Gesture>: Gesture, _GestureMaking {
    public var _content: Content
    let action: (Content.Value) -> Void
    public typealias Value = Content.Value
    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let action = action
        return _recognizers(for: _content) { phase, value in
            sink(phase, value)
            if phase == .ended, let value = value as? Content.Value { action(value) }
        }
    }
}

/// A gesture whose values are another's, transformed.
public struct _MapGesture<Content: Gesture, Value>: Gesture, _GestureMaking {
    public var _content: Content
    let transform: (Content.Value) -> Value
    public typealias Body = Never

    func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let transform = transform
        return _recognizers(for: _content) { phase, value in
            guard let value = value as? Content.Value else { return }
            sink(phase, transform(value))
        }
    }
}

/// A gesture that updates a gesture state while it's active.
nonisolated public struct GestureStateGesture<Base, State>: Gesture where Base: Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never
    public var base: Base
    public var state: GestureState<State>
    public var body: (GestureStateGesture<Base, State>.Value, inout State, inout Transaction) -> Void

    nonisolated public init(base: Base, state: GestureState<State>,
                            body: @escaping (GestureStateGesture<Base, State>.Value, inout State, inout Transaction) -> Void) {
        self.base = base
        self.state = state
        self.body = body
    }
}

extension GestureStateGesture: _GestureMaking {
    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let state = state, update = body
        return _recognizers(for: base) { phase, value in
            if phase == .changed, let value = value as? Base.Value {
                var current = state.wrappedValue
                var transaction = Transaction()
                update(value, &current, &transaction)
                state.set(current)
            }
            sink(phase, value)
            if phase != .changed { state.reset() }
        }
    }
}

/// A gesture of any type with the given value.
nonisolated public struct AnyGesture<Value>: Gesture, _GestureMaking {
    public typealias Body = Never
    let make: @MainActor (@escaping _GestureSink) -> [UIGestureRecognizer]

    nonisolated public init<T>(_ gesture: T) where Value == T.Value, T: Gesture {
        make = { @MainActor sink in _recognizers(for: gesture, sink) }
    }

    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] { make(sink) }
}

// MARK: Combined gestures

/// What a combined gesture remembers between its parts' events.
final class _GestureBox<Value> {
    var value: Value
    var active = (false, false)
    init(_ value: Value) { self.value = value }
}

/// Two gestures recognized at the same time; its value has each one's while it's active.
nonisolated public struct SimultaneousGesture<First, Second>: Gesture where First: Gesture, Second: Gesture {
    public struct Value {
        public var first: First.Value?
        public var second: Second.Value?
    }

    public typealias Body = Never
    public var first: First
    public var second: Second

    nonisolated public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

extension SimultaneousGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {
    public static func == (a: SimultaneousGesture<First, Second>.Value, b: SimultaneousGesture<First, Second>.Value) -> Bool {
        a.first == b.first && a.second == b.second
    }
}

extension SimultaneousGesture.Value: Hashable where First.Value: Hashable, Second.Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(first)
        hasher.combine(second)
    }
}

extension SimultaneousGesture: _GestureMaking {
    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let box = _GestureBox(Value(first: nil, second: nil))
        func report(_ phase: _GesturePhase, isFirst: Bool) {
            if phase == .changed {
                if isFirst { box.active.0 = true } else { box.active.1 = true }
                sink(.changed, box.value)
                return
            }
            if isFirst { box.active.0 = false } else { box.active.1 = false }
            // The pair ends when neither is still going.
            if !box.active.0 && !box.active.1 {
                sink(phase, box.value)
                box.value = Value(first: nil, second: nil)
            } else {
                sink(.changed, box.value)
            }
        }
        let a = _recognizers(for: first) { phase, value in
            box.value.first = value as? First.Value
            report(phase, isFirst: true)
        }
        let b = _recognizers(for: second) { phase, value in
            box.value.second = value as? Second.Value
            report(phase, isFirst: false)
        }
        for recognizer in a + b { recognizer.delegate = _SimultaneousGestureDelegate.shared }
        return a + b
    }
}

/// One gesture, then another once the first has ended.
nonisolated public struct SequenceGesture<First, Second>: Gesture where First: Gesture, Second: Gesture {
    public enum Value {
        case first(First.Value)
        case second(First.Value, Second.Value?)
    }

    public typealias Body = Never
    public var first: First
    public var second: Second

    nonisolated public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {
    public static func == (a: SequenceGesture<First, Second>.Value, b: SequenceGesture<First, Second>.Value) -> Bool {
        switch (a, b) {
        case let (.first(x), .first(y)): x == y
        case let (.second(x1, x2), .second(y1, y2)): x1 == y1 && x2 == y2
        default: false
        }
    }
}

extension SequenceGesture: _GestureMaking {
    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let box = _GestureBox<First.Value?>(nil)
        let a = _recognizers(for: first) { phase, value in
            guard let value = value as? First.Value else { return }
            switch phase {
            case .changed: sink(.changed, Value.first(value))
            case .ended:
                // The second gesture's turn: the sequence goes on.
                box.value = value
                sink(.changed, Value.second(value, nil))
            case .cancelled: sink(.cancelled, Value.first(value))
            }
        }
        let b = _recognizers(for: second) { phase, value in
            // The second gesture only counts once the first has ended.
            guard let firstValue = box.value else { return }
            sink(phase, Value.second(firstValue, value as? Second.Value))
            if phase != .changed { box.value = nil }
        }
        for recognizer in a + b { recognizer.delegate = _SimultaneousGestureDelegate.shared }
        return a + b
    }
}

/// Two gestures where only one can succeed: the second is recognized only if the first fails.
nonisolated public struct ExclusiveGesture<First, Second>: Gesture where First: Gesture, Second: Gesture {
    public enum Value {
        case first(First.Value)
        case second(Second.Value)
    }

    public typealias Body = Never
    public var first: First
    public var second: Second

    nonisolated public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

extension ExclusiveGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {
    public static func == (a: ExclusiveGesture<First, Second>.Value, b: ExclusiveGesture<First, Second>.Value) -> Bool {
        switch (a, b) {
        case let (.first(x), .first(y)): x == y
        case let (.second(x), .second(y)): x == y
        default: false
        }
    }
}

extension ExclusiveGesture: _GestureMaking {
    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        let a = _recognizers(for: first) { phase, value in
            if let value = value as? First.Value { sink(phase, Value.first(value)) }
        }
        let b = _recognizers(for: second) { phase, value in
            if let value = value as? Second.Value { sink(phase, Value.second(value)) }
        }
        for recognizer in b {
            for other in a { recognizer.require(toFail: other) }
        }
        return a + b
    }
}

// MARK: Building gestures

extension Gesture {
    /// The gesture, running `action` with its value when it ends.
    nonisolated public func onEnded(_ action: @escaping (Self.Value) -> Void) -> _EndedGesture<Self> {
        _EndedGesture(_content: self, action: action)
    }

    /// The gesture with its values transformed by `body`.
    nonisolated public func map<T>(_ body: @escaping (Self.Value) -> T) -> _MapGesture<Self, T> { _MapGesture(_content: self, transform: body) }

    /// This gesture and `other`, recognized together.
    nonisolated public func simultaneously<Other>(with other: Other) -> SimultaneousGesture<Self, Other> where Other: Gesture {
        SimultaneousGesture(self, other)
    }

    /// This gesture, then `other` once it ends.
    @MainActor @preconcurrency
    public func sequenced<Other>(before other: Other) -> SequenceGesture<Self, Other> where Other: Gesture { SequenceGesture(self, other) }

    /// This gesture, or `other` if this one fails.
    nonisolated public func exclusively<Other>(before other: Other) -> ExclusiveGesture<Self, Other> where Other: Gesture {
        ExclusiveGesture(self, other)
    }

    /// The gesture, updating `state` with `body` while it's active; the state goes back to its initial value after.
    @MainActor @preconcurrency
    public func updating<State>(_ state: GestureState<State>, body: @escaping (Self.Value, inout State, inout Transaction) -> Void)
        -> GestureStateGesture<Self, State>
    {
        GestureStateGesture(base: self, state: state, body: body)
    }
}

extension Gesture where Self.Value: Equatable {
    /// The gesture, running `action` with each new value.
    nonisolated public func onChanged(_ action: @escaping (Self.Value) -> Void) -> _ChangedGesture<Self> {
        _ChangedGesture(_content: self, action: action)
    }
}

// MARK: Gesture state

/// State a gesture updates while it's active, back to its initial value after.
@propertyWrapper
public struct GestureState<Value>: DynamicProperty {
    let state: State<Value>
    let initial: Value
    let resetAction: ((Value, inout Transaction) -> Void)?

    public init(wrappedValue: Value) {
        state = State(wrappedValue: wrappedValue)
        initial = wrappedValue
        resetAction = nil
    }

    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }

    /// AndroidKit applies the reset without animating, so the transaction isn't used.
    public init(wrappedValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: wrappedValue) }

    public init(initialValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: initialValue) }

    /// State whose reset also runs `reset` with the value it had.
    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        state = State(wrappedValue: wrappedValue)
        initial = wrappedValue
        resetAction = reset
    }

    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        self.init(wrappedValue: initialValue, reset: reset)
    }

    public var wrappedValue: Value { state.wrappedValue }

    public var projectedValue: GestureState<Value> { self }

    func set(_ value: Value) { state.wrappedValue = value }
    func reset() {
        let last = state.wrappedValue
        state.wrappedValue = initial
        if let resetAction {
            var transaction = Transaction()
            resetAction(last, &transaction)
        }
    }
}

extension GestureState where Value: ExpressibleByNilLiteral {
    public init(resetTransaction: Transaction = Transaction()) { self.init(wrappedValue: nil) }

    public init(reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: nil, reset: reset) }
}

extension GestureState: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { state._install(in: node, key: key) }
}

/// Which of a view's gestures recognize.
public struct GestureMask: OptionSet, Sendable {
    public typealias ArrayLiteralElement = GestureMask
    public typealias Element = GestureMask
    public typealias RawValue = UInt32

    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let none = GestureMask([])
    public static let gesture = GestureMask(rawValue: 1)
    public static let subviews = GestureMask(rawValue: 2)
    public static let all: GestureMask = [.gesture, .subviews]
}

// MARK: Attaching gestures

/// Lets a `simultaneousGesture`'s recognizer recognize along with any other.
@MainActor final class _SimultaneousGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = _SimultaneousGestureDelegate()
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

struct _GestureModifier: ViewModifier, _PrimitiveModifier {
    let makeRecognizers: @MainActor () -> [UIGestureRecognizer]
    typealias Body = Never
    func makeNode() -> ViewNode { GestureNode() }
}

/// A wrapper view with the gesture's recognizers; they're made again on each update, with the new closures. While one
/// of them is following a touch (a drag that updates state as it goes re-renders its view), the ones there stay until
/// the touch ends, as SwiftUI keeps a gesture going through updates: replacing them would lose the drag and its end.
@MainActor final class GestureNode: EffectNode<_GestureModifier> {
    private var recognizers: [UIGestureRecognizer] = []
    private var needsRebuild = false

    override func didUpdateContent() {
        if recognizers.contains(where: \._isTracking) {
            needsRebuild = true
            return
        }
        rebuild()
    }

    private func rebuild() {
        needsRebuild = false
        for recognizer in recognizers { wrapper.removeGestureRecognizer(recognizer) }
        recognizers = modifier.makeRecognizers()
        for recognizer in recognizers {
            // Once a touch the recognizers kept ends, they're made again with the latest closures.
            recognizer.addTarget { [weak self] r in
                guard r.state == .ended || r.state == .cancelled || r.state == .failed else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.needsRebuild, !self.recognizers.contains(where: \._isTracking) else { return }
                    self.rebuild()
                }
            }
            wrapper.addGestureRecognizer(recognizer)
        }
    }
}

extension View {
    /// Runs `action` when the view is tapped `count` times.
    public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        gesture(TapGesture(count: count).onEnded(action))
    }

    /// Runs `action` with the tap's location when the view is tapped.
    public func onTapGesture(count: Int = 1, coordinateSpace: CoordinateSpace = .local, perform action: @escaping (CGPoint) -> Void) -> some View {
        gesture(SpatialTapGesture(count: count, coordinateSpace: coordinateSpace).onEnded { action($0.location) })
    }

    /// Runs `action` when the view is pressed for `minimumDuration`.
    public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform action: @escaping () -> Void,
                                   onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        gesture(LongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance).onEnded { _ in action() })
    }

    /// Runs `action` with the tap's location when the view is tapped. Android reports every touch as a direct touch, so
    /// `inputKinds` only matters when it leaves direct touches out, and then no tap is seen.
    @_disfavoredOverload
    public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, inputKinds: GestureInputKinds = .all,
                             perform action: @escaping (CGPoint) -> Void) -> some View {
        gesture(SpatialTapGesture(count: count, coordinateSpace: coordinateSpace.coordinateSpace).onEnded { action($0.location) },
                including: inputKinds.contains(.directTouch) ? .all : .subviews)
    }

    /// Runs `action` when the view is pressed for `minimumDuration`; `inputKinds` as for `onTapGesture`.
    @_disfavoredOverload
    public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, inputKinds: GestureInputKinds = .all,
                                   perform action: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        gesture(LongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance).onEnded { _ in action() },
                including: inputKinds.contains(.directTouch) ? .all : .subviews)
    }

    /// Adds a gesture.
    public func gesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View {
        modifier(_GestureModifier { mask.contains(.gesture) ? _recognizers(for: gesture) { _, _ in } : [] })
    }

    /// Adds a gesture that recognizes along with the view's others, and with those of the views inside it (a map's
    /// pan, a scroll view's).
    public func simultaneousGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View {
        modifier(_GestureModifier {
            guard mask.contains(.gesture) else { return [] }
            let recognizers = _recognizers(for: gesture) { _, _ in }
            for recognizer in recognizers { recognizer.delegate = _SimultaneousGestureDelegate.shared }
            return recognizers
        })
    }

    /// Adds a gesture that recognizes before the view's others.
    public func highPriorityGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { self.gesture(gesture, including: mask) }
}
