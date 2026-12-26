// Input events: key presses, hover phases, raw spatial events (touches, pencil and pointer) and their gesture,
// UIKit gesture recognizers wrapped for SwiftUI, and the extra haptic feedback kinds.

import UIKit

// MARK: - Keys

extension EventModifiers {
    public typealias RawValue = Int
    public typealias Element = EventModifiers
    public typealias ArrayLiteralElement = EventModifiers

    public static let capsLock = EventModifiers(rawValue: 16)
    public static let numericPad = EventModifiers(rawValue: 32)
    public static let function = EventModifiers(rawValue: 64)
    public static let all: EventModifiers = [.shift, .control, .option, .command, .capsLock, .numericPad, .function]
}

/// A key press a view handles: the key, the characters it types, its modifiers, and whether it went down, repeated
/// or came up.
public struct KeyPress: Sendable, CustomDebugStringConvertible {
    /// Which parts of a key press to handle.
    public struct Phases: OptionSet, Sendable, CustomDebugStringConvertible {
        public typealias RawValue = Int
        public typealias Element = KeyPress.Phases
        public typealias ArrayLiteralElement = KeyPress.Phases
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let down = Phases(rawValue: 1)
        public static let `repeat` = Phases(rawValue: 2)
        public static let up = Phases(rawValue: 4)
        public static let all: Phases = [.down, .repeat, .up]

        public var debugDescription: String {
            var names: [String] = []
            if contains(.down) { names.append("down") }
            if contains(.repeat) { names.append("repeat") }
            if contains(.up) { names.append("up") }
            return "[" + names.joined(separator: ", ") + "]"
        }
    }

    /// Whether a handler used the key press, or it should go on to the next view.
    public enum Result: Hashable, Sendable {
        case handled
        case ignored
    }

    public let phase: KeyPress.Phases
    public let key: KeyEquivalent
    public let characters: String
    public let modifiers: EventModifiers

    init(phase: KeyPress.Phases, key: KeyEquivalent, characters: String, modifiers: EventModifiers) {
        self.phase = phase
        self.key = key
        self.characters = characters
        self.modifiers = modifiers
    }

    /// A key press from a UIKit key, as `pressesBegan`/`pressesEnded` report it.
    init(_ key: UIKey, phase: KeyPress.Phases) {
        var modifiers: EventModifiers = []
        if key.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if key.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if key.modifierFlags.contains(.alternate) { modifiers.insert(.option) }
        if key.modifierFlags.contains(.command) { modifiers.insert(.command) }
        if key.modifierFlags.contains(.alphaShift) { modifiers.insert(.capsLock) }
        if key.modifierFlags.contains(.numericPad) { modifiers.insert(.numericPad) }
        let character = key.charactersIgnoringModifiers.first ?? Character(" ")
        self.init(phase: phase, key: KeyEquivalent(character), characters: key.characters, modifiers: modifiers)
    }

    public var debugDescription: String {
        "KeyPress(phase: \(phase.debugDescription), key: \(String(key.character).debugDescription), "
            + "characters: \(characters.debugDescription), modifiers: \(modifiers.rawValue))"
    }
}

// MARK: - Hover

/// Where a pointer is over a view: hovering at a point, or gone.
@frozen public enum HoverPhase: Equatable, Sendable {
    case active(CGPoint)
    case ended
}

// MARK: - Spatial events

/// The touches, pencil contacts and pointer presses in progress, each with its location, phase and kind.
public struct SpatialEventCollection: Collection, Equatable, Sendable {
    /// One touch, pencil contact or pointer press.
    public struct Event: Identifiable, Hashable, Sendable {
        /// Identifies an event across updates while its touch lasts.
        public struct ID: Hashable, Sendable {
            let value: Int
        }

        /// Where a pencil points: its altitude above the surface and its azimuth around it.
        public struct InputDevicePose: Hashable, Sendable {
            public var altitude: Angle
            public var azimuth: Angle
        }

        /// What made the event.
        public enum Kind: Hashable, Sendable {
            case touch
            case pencil
            case pointer
        }

        /// Whether the event is in progress or done.
        public enum Phase: Hashable, Sendable {
            case active
            case ended
            case cancelled
        }

        public var id: Event.ID
        public var timestamp: TimeInterval
        public var kind: Event.Kind
        public var location: CGPoint
        public var phase: Event.Phase
        public var modifierKeys: EventModifiers
        public var inputDevicePose: Event.InputDevicePose?

        public static func == (a: Event, b: Event) -> Bool {
            a.id == b.id && a.timestamp == b.timestamp && a.kind == b.kind && a.location == b.location
                && a.phase == b.phase && a.modifierKeys == b.modifierKeys && a.inputDevicePose == b.inputDevicePose
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(id)
            hasher.combine(timestamp)
            hasher.combine(kind)
            hasher.combine(phase)
        }
    }

    /// A position in the collection.
    public struct Index: Comparable, Sendable {
        let offset: Int
        public static func < (lhs: Index, rhs: Index) -> Bool { lhs.offset < rhs.offset }
    }

    /// Iterates the events in order.
    public struct Iterator: IteratorProtocol {
        public typealias Element = SpatialEventCollection.Event
        var events: IndexingIterator<[Event]>
        public mutating func next() -> SpatialEventCollection.Event? { events.next() }
    }

    public typealias Element = SpatialEventCollection.Event
    public typealias Indices = DefaultIndices<SpatialEventCollection>
    public typealias SubSequence = Slice<SpatialEventCollection>

    let events: [Event]

    init(_ events: [Event]) { self.events = events }

    public var startIndex: Index { Index(offset: 0) }
    public var endIndex: Index { Index(offset: events.count) }
    public func index(after i: Index) -> Index { Index(offset: i.offset + 1) }
    public subscript(position: Index) -> Event { events[position.offset] }
    public func makeIterator() -> Iterator { Iterator(events: events.makeIterator()) }

    /// The event with `index` as its id, if it's in the collection.
    public subscript(index: Event.ID) -> Event? { events.first { $0.id == index } }

    public static func == (lhs: SpatialEventCollection, rhs: SpatialEventCollection) -> Bool { lhs.events == rhs.events }
}

/// A gesture that reports every touch, pencil contact and pointer press as it changes.
nonisolated public struct SpatialEventGesture: Gesture, _GestureMaking {
    public typealias Value = SpatialEventCollection
    public typealias Body = Never

    public let coordinateSpace: CoordinateSpace

    nonisolated public init(coordinateSpace: any CoordinateSpaceProtocol = .local) {
        self.coordinateSpace = coordinateSpace.coordinateSpace
    }

    @MainActor func _makeRecognizers(_ sink: @escaping _GestureSink) -> [UIGestureRecognizer] {
        [_SpatialEventRecognizer(global: coordinateSpace == .global, sink: sink)]
    }
}

/// Tracks every touch it sees and reports them all on each change, without stopping other recognizers.
@MainActor final class _SpatialEventRecognizer: UIGestureRecognizer {
    let global: Bool
    let sink: _GestureSink
    private var ids: [ObjectIdentifier: Int] = [:]
    private var nextID = 0
    private var events: [ObjectIdentifier: SpatialEventCollection.Event] = [:]

    init(global: Bool, sink: @escaping _GestureSink) {
        self.global = global
        self.sink = sink
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
    }

    private func update(_ touches: Set<UITouch>, phase: SpatialEventCollection.Event.Phase, with event: UIEvent) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            let id: Int
            if let known = ids[key] {
                id = known
            } else {
                id = nextID
                nextID += 1
                ids[key] = id
            }
            let kind: SpatialEventCollection.Event.Kind
            switch touch.type {
            case .pencil: kind = .pencil
            case .indirectPointer: kind = .pointer
            default: kind = .touch
            }
            let pose = kind == .pencil
                ? SpatialEventCollection.Event.InputDevicePose(altitude: .radians(Double(touch.altitudeAngle)),
                                                               azimuth: .radians(Double(touch.azimuthAngle(in: view))))
                : nil
            events[key] = SpatialEventCollection.Event(
                id: .init(value: id), timestamp: touch.timestamp, kind: kind,
                location: touch.location(in: global ? nil : view), phase: phase,
                modifierKeys: Self.modifiers(event.modifierFlags), inputDevicePose: pose)
        }
        let collection = SpatialEventCollection(events.values.sorted { $0.id.value < $1.id.value })
        let done = events.values.allSatisfy { $0.phase != .active }
        sink(done ? .ended : .changed, collection)
        for (key, value) in events where value.phase != .active {
            events[key] = nil
            ids[key] = nil
        }
        if state == .possible { state = .began } else if done { state = .ended } else { state = .changed }
    }

    static func modifiers(_ flags: UIKeyModifierFlags) -> EventModifiers {
        var modifiers: EventModifiers = []
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.alternate) { modifiers.insert(.option) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.alphaShift) { modifiers.insert(.capsLock) }
        return modifiers
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { update(touches, phase: .active, with: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { update(touches, phase: .active, with: event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { update(touches, phase: .ended, with: event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        update(touches, phase: .cancelled, with: event)
    }

    override func reset() {
        super.reset()
        events.removeAll()
        ids.removeAll()
    }
}

// MARK: - UIKit gesture recognizers in SwiftUI

/// Converts a wrapped recognizer's locations and movement into SwiftUI coordinate spaces.
public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter {
    weak var recognizer: UIGestureRecognizer?

    /// The recognizer's location in its view.
    public var localLocation: CGPoint { location(in: .local) }

    /// A pan recognizer's translation in its view (`nil` for other recognizers).
    public var localTranslation: CGPoint? { translation(in: .local) }

    /// A pan recognizer's velocity in its view (`nil` for other recognizers).
    public var localVelocity: CGPoint? { velocity(in: .local) }

    private func view(for space: some CoordinateSpaceProtocol) -> UIView? {
        MainActor.assumeIsolated { space.coordinateSpace == .global ? nil : recognizer?.view }
    }

    public func location(in coordinateSpace: some CoordinateSpaceProtocol) -> CGPoint {
        let view = view(for: coordinateSpace)
        return MainActor.assumeIsolated { recognizer?.location(in: view) ?? .zero }
    }

    public func translation(in coordinateSpace: some CoordinateSpaceProtocol) -> CGPoint? {
        let view = view(for: coordinateSpace)
        return MainActor.assumeIsolated { (recognizer as? UIPanGestureRecognizer)?.translation(in: view) }
    }

    public func velocity(in coordinateSpace: some CoordinateSpaceProtocol) -> CGPoint? {
        let view = view(for: coordinateSpace)
        return MainActor.assumeIsolated { (recognizer as? UIPanGestureRecognizer)?.velocity(in: view) }
    }

    /// `globalPoint` (in window coordinates) in `coordinateSpace`.
    public func convert(globalPoint: CGPoint, to coordinateSpace: some CoordinateSpaceProtocol = .local) -> CGPoint {
        let target = view(for: coordinateSpace)
        return MainActor.assumeIsolated {
            guard let target else { return globalPoint }
            return target.convert(globalPoint, from: nil)
        }
    }
}

/// What a wrapped recognizer's methods get: its coordinator and a converter for its coordinates.
public struct UIGestureRecognizerRepresentableContext<Representable: UIGestureRecognizerRepresentable> {
    public let coordinator: Representable.Coordinator
    public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter
}

/// A UIKit gesture recognizer to attach to a SwiftUI view.
@MainActor @preconcurrency
public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType: UIGestureRecognizer
    associatedtype Coordinator = Void

    typealias Context = UIGestureRecognizerRepresentableContext<Self>
    typealias CoordinateSpaceConverter = UIGestureRecognizerRepresentableCoordinateSpaceConverter

    @MainActor @preconcurrency func makeUIGestureRecognizer(context: Self.Context) -> Self.UIGestureRecognizerType
    @MainActor @preconcurrency func handleUIGestureRecognizerAction(_ recognizer: Self.UIGestureRecognizerType, context: Self.Context)
    @MainActor @preconcurrency func updateUIGestureRecognizer(_ recognizer: Self.UIGestureRecognizerType, context: Self.Context)
    @MainActor @preconcurrency func makeCoordinator(converter: Self.CoordinateSpaceConverter) -> Self.Coordinator
}

extension UIGestureRecognizerRepresentable {
    @MainActor @preconcurrency
    public func handleUIGestureRecognizerAction(_ recognizer: Self.UIGestureRecognizerType, context: Self.Context) {}

    @MainActor @preconcurrency
    public func updateUIGestureRecognizer(_ recognizer: Self.UIGestureRecognizerType, context: Self.Context) {}
}

extension UIGestureRecognizerRepresentable where Self.Coordinator == () {
    @MainActor @preconcurrency
    public func makeCoordinator(converter: Self.CoordinateSpaceConverter) {}
}

extension UIGestureRecognizerRepresentable {
    /// Makes the recognizer, wires its action to `handleUIGestureRecognizerAction`, and runs the first update.
    /// A view modifier (`gesture(_:)` for representables) attaches what this returns.
    @MainActor func _makeRecognizer() -> UIGestureRecognizer {
        var converter = UIGestureRecognizerRepresentableCoordinateSpaceConverter()
        let coordinator = makeCoordinator(converter: converter)
        let placeholder = Context(coordinator: coordinator, converter: converter)
        let recognizer = makeUIGestureRecognizer(context: placeholder)
        converter.recognizer = recognizer
        let context = Context(coordinator: coordinator, converter: converter)
        recognizer.addTarget { [self] recognizer in
            guard let recognizer = recognizer as? UIGestureRecognizerType else { return }
            handleUIGestureRecognizerAction(recognizer, context: context)
        }
        updateUIGestureRecognizer(recognizer, context: context)
        return recognizer
    }
}

// MARK: - Haptics

extension SensoryFeedback: Equatable {
    public static func == (lhs: SensoryFeedback, rhs: SensoryFeedback) -> Bool { lhs.raw == rhs.raw }

    /// How firm the objects colliding in an impact feel.
    public struct Flexibility: Equatable, Sendable {
        let raw: Int
        public static let rigid = Flexibility(raw: 0)
        public static let solid = Flexibility(raw: 1)
        public static let soft = Flexibility(raw: 2)
    }

    /// The control a press is on.
    public struct PressFeedback: Hashable, Sendable {
        let raw: Int
        public static let button = PressFeedback(raw: 0)
        public static let buttonIconOnly = PressFeedback(raw: 1)
        public static let slider = PressFeedback(raw: 2)
        public static let tab = PressFeedback(raw: 3)
        public static let toggle = PressFeedback(raw: 4)
    }

    /// The control a release is on.
    public struct ReleaseFeedback: Hashable, Sendable {
        let raw: Int
        public static let slider = ReleaseFeedback(raw: 0)
    }

    /// What a selection change reached.
    public struct SelectionFeedback: Hashable, Sendable {
        let raw: Int
        public static let on = SelectionFeedback(raw: 0)
        public static let off = SelectionFeedback(raw: 1)
        public static let minimum = SelectionFeedback(raw: 2)
        public static let maximum = SelectionFeedback(raw: 3)
    }

    /// An impact of middling weight.
    public static var impact: SensoryFeedback { impact(weight: .medium) }

    /// An impact between objects of `flexibility`.
    public static func impact(flexibility: Flexibility, intensity: Double = 1.0) -> SensoryFeedback {
        SensoryFeedback(raw: 20 + flexibility.raw)
    }

    /// A drawn path being completed.
    public static let pathComplete = SensoryFeedback(raw: 30)

    public static func press(_ feedback: PressFeedback) -> SensoryFeedback { SensoryFeedback(raw: 40 + feedback.raw) }

    public static func release(_ feedback: ReleaseFeedback) -> SensoryFeedback { SensoryFeedback(raw: 50 + feedback.raw) }

    public static func selection(_ feedback: SelectionFeedback) -> SensoryFeedback { SensoryFeedback(raw: 60 + feedback.raw) }
}

extension SensoryFeedback.Weight: Equatable {
    public static func == (lhs: SensoryFeedback.Weight, rhs: SensoryFeedback.Weight) -> Bool { lhs.raw == rhs.raw }
}

// MARK: - Hand gestures

/// A hand gesture that triggers a control on devices that recognize them; Android devices recognize none, as
/// iPhones and iPads don't, so the shortcut never fires.
public struct HandGestureShortcut: Equatable, Sendable {
    let raw: Int
    /// The gesture for a screen's main action.
    public static let primaryAction = HandGestureShortcut(raw: 0)
}
