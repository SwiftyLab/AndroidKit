import Foundation
import UIKitPlatform

/// A condition a `CLMonitor` watches.
public protocol CLCondition: Decodable, Encodable, Sendable {}

/// Whether a monitored condition holds.
public enum __CLMonitoringState: UInt, Sendable {
    case unknown = 0
    case satisfied = 1
    case unsatisfied = 2
    /// The condition isn't being monitored, e.g. because it's unsupported.
    case unmonitored = 3
}

/// Watches conditions by name and reports their changes as events.
///
/// On Android a circular condition is region monitoring's proximity alert (as `CLLocationManager.startMonitoring`),
/// and the first state comes from a one-off location. Conditions and their last states are kept in the app's user
/// defaults under the monitor's name, so a monitor opened again with that name has them. Beacon conditions are
/// unsupported: their events have `conditionUnsupported` and the state `.unmonitored`.
public actor CLMonitor {
    /// A circle on the earth's surface; satisfied inside it.
    public struct CircularGeographicCondition: CLCondition {
        public let center: CLLocationCoordinate2D
        public let radius: CLLocationDistance

        public init(center: CLLocationCoordinate2D, radius: CLLocationDistance) {
            self.center = center
            self.radius = radius
        }

        private enum CodingKeys: String, CodingKey { case latitude, longitude, radius }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            center = CLLocationCoordinate2D(latitude: try container.decode(Double.self, forKey: .latitude),
                                            longitude: try container.decode(Double.self, forKey: .longitude))
            radius = try container.decode(Double.self, forKey: .radius)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(center.latitude, forKey: .latitude)
            try container.encode(center.longitude, forKey: .longitude)
            try container.encode(radius, forKey: .radius)
        }
    }

    /// Beacons with a UUID, and optionally a major and a minor number. Unsupported on Android here.
    public struct BeaconIdentityCondition: CLCondition {
        public let uuid: UUID
        public let major: CLBeaconMajorValue?
        public let minor: CLBeaconMinorValue?

        public init(uuid: UUID) {
            self.uuid = uuid
            major = nil
            minor = nil
        }

        public init(uuid: UUID, major: CLBeaconMajorValue) {
            self.uuid = uuid
            self.major = major
            minor = nil
        }

        public init(uuid: UUID, major: CLBeaconMajorValue, minor: CLBeaconMinorValue) {
            self.uuid = uuid
            self.major = major
            self.minor = minor
        }

        private enum CodingKeys: String, CodingKey { case uuid, major, minor }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            uuid = try container.decode(UUID.self, forKey: .uuid)
            major = try container.decodeIfPresent(UInt16.self, forKey: .major)
            minor = try container.decodeIfPresent(UInt16.self, forKey: .minor)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(uuid, forKey: .uuid)
            try container.encodeIfPresent(major, forKey: .major)
            try container.encodeIfPresent(minor, forKey: .minor)
        }
    }

    /// A change of a condition's state, or a problem monitoring it.
    public struct Event: Sendable {
        public typealias State = __CLMonitoringState

        public var identifier: String { _identifier }
        /// What was seen more precisely than the condition; always nil on Android.
        public let refinement: (any CLCondition)?
        public var state: CLMonitor.Event.State { _state }
        public var date: Date { _date }
        public var authorizationDenied: Bool { _flags.contains(.authorizationDenied) }
        public var authorizationDeniedGlobally: Bool { _flags.contains(.authorizationDeniedGlobally) }
        public var authorizationRestricted: Bool { _flags.contains(.authorizationRestricted) }
        /// Always false on Android.
        public var insufficientlyInUse: Bool { false }
        public var accuracyLimited: Bool { _flags.contains(.accuracyLimited) }
        public var conditionUnsupported: Bool { _flags.contains(.conditionUnsupported) }
        /// Always false on Android: the platform's own limit on proximity alerts isn't known in advance.
        public var conditionLimitExceeded: Bool { false }
        public var persistenceUnavailable: Bool { false }
        /// Always false on Android.
        public var serviceSessionRequired: Bool { false }
        public var authorizationRequestInProgress: Bool { _flags.contains(.authorizationRequestInProgress) }

        struct Flags: OptionSet, Sendable {
            let rawValue: Int
            static let authorizationDenied = Flags(rawValue: 1)
            static let authorizationDeniedGlobally = Flags(rawValue: 2)
            static let authorizationRestricted = Flags(rawValue: 4)
            static let accuracyLimited = Flags(rawValue: 8)
            static let conditionUnsupported = Flags(rawValue: 16)
            static let authorizationRequestInProgress = Flags(rawValue: 32)
        }

        let _identifier: String
        let _state: State
        let _date: Date
        let _flags: Flags

        init(identifier: String, state: State, date: Date = Date(), flags: Flags = []) {
            _identifier = identifier
            _state = state
            _date = date
            _flags = flags
            refinement = nil
        }
    }

    /// A condition and the last event about it.
    public struct Record: Sendable {
        public let condition: any CLCondition
        public let lastEvent: CLMonitor.Event
    }

    /// The monitor's events, as they happen. Iterate them once.
    public struct Events: AsyncSequence, Sendable {
        public typealias Element = CLMonitor.Event
        public typealias AsyncIterator = Iterator

        let stream: AsyncStream<CLMonitor.Event>

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CLMonitor.Events.Element
            var base: AsyncStream<CLMonitor.Event>.Iterator

            public mutating func next() async throws -> CLMonitor.Events.Element? {
                await base.next()
            }
        }

        public func makeAsyncIterator() -> CLMonitor.Events.Iterator {
            Iterator(base: stream.makeAsyncIterator())
        }
    }

    public let events: CLMonitor.Events
    private let continuation: AsyncStream<CLMonitor.Event>.Continuation
    private let name: String
    private var records: [String: Record] = [:]
    /// Identifiers in the order they were added.
    private var order: [String] = []

    /// Opens the monitor with this name, with the conditions it had.
    public init(_ name: String) async {
        self.name = name
        let (stream, continuation) = AsyncStream.makeStream(of: CLMonitor.Event.self, bufferingPolicy: .bufferingNewest(64))
        events = Events(stream: stream)
        self.continuation = continuation
        MonitorRegistry.add(self, named: name)
        restore()
    }

    deinit {
        continuation.finish()
    }

    /// The identifiers of the conditions it watches.
    public var identifiers: [String] { order }

    /// Watches a condition, replacing the one with this identifier.
    public func add(_ Condition: any CLCondition, identifier: String) {
        start(Condition, identifier: identifier, assumed: .unknown)
    }

    /// Watches a condition, taking it to be in a state already: an event comes only if it's found in another.
    public func add(_ condition: any CLCondition, identifier: String, assuming state: CLMonitor.Event.State) {
        start(condition, identifier: identifier, assumed: state)
    }

    /// Stops watching the condition with this identifier.
    public func remove(_ identifier: String) {
        guard records.removeValue(forKey: identifier) != nil else { return }
        order.removeAll { $0 == identifier }
        let regionIdentifier = MonitorRegistry.regionIdentifier(monitor: name, condition: identifier)
        onMainThread { LocationServicesOverride.currentRegionMonitoring?.stopMonitoring(identifier: regionIdentifier) }
        save()
    }

    public func record(for identifier: String) -> CLMonitor.Record? { records[identifier] }

    // MARK: Monitoring

    private func start(_ condition: any CLCondition, identifier: String, assumed: CLMonitor.Event.State, saving: Bool = true) {
        if records[identifier] == nil { order.append(identifier) }
        records[identifier] = Record(condition: condition, lastEvent: Event(identifier: identifier, state: assumed))
        if saving { save() }
        guard let circle = condition as? CircularGeographicCondition else {
            report(Event(identifier: identifier, state: .unmonitored, flags: .conditionUnsupported))
            return
        }
        let regionIdentifier = MonitorRegistry.regionIdentifier(monitor: name, condition: identifier)
        onMainThread { [weak self] in
            guard let self else { return }
            let flags = Self.authorizationFlags()
            guard let regions = LocationServicesOverride.currentRegionMonitoring, circle.radius > 0,
                  circle.radius <= regions.maximumRadius,
                  regions.startMonitoring(identifier: regionIdentifier, latitude: circle.center.latitude,
                                          longitude: circle.center.longitude, radius: circle.radius,
                                          onEvent: RegionRegistry.handle) else {
                Task { await self.report(Event(identifier: identifier, state: .unmonitored, flags: flags.union(.conditionUnsupported))) }
                return
            }
            guard flags.isDisjoint(with: [.authorizationDenied, .authorizationDeniedGlobally, .authorizationRestricted]),
                  let location = CLLocationManager.service else {
                Task { await self.report(Event(identifier: identifier, state: .unknown, flags: flags)) }
                return
            }
            // The first state, from where the device is now; crossings come from the alert.
            location.requestLocation(quality: .balanced) { result in
                guard case .success(let fix) = result else { return }
                let inside = Geodesy.distance(circle.center, CLLocationCoordinate2D(latitude: fix.latitude, longitude: fix.longitude)) <= circle.radius
                Task { await self.report(Event(identifier: identifier, state: inside ? .satisfied : .unsatisfied, flags: flags)) }
            }
        }
    }

    /// Records an event, and passes it on when it's news: a different state, or a problem.
    private func report(_ event: Event) {
        guard let record = records[event.identifier] else { return }
        let news = event.state != record.lastEvent.state || !event._flags.isEmpty
        records[event.identifier] = Record(condition: record.condition, lastEvent: event)
        save()
        if news { continuation.yield(event) }
    }

    /// The region monitoring backend saw a crossing.
    func regionEvent(identifier: String, entered: Bool) {
        report(Event(identifier: identifier, state: entered ? .satisfied : .unsatisfied))
    }

    /// What the app's authorization keeps from a condition. Main thread.
    private static func authorizationFlags() -> Event.Flags {
        let (status, isPrecise) = CLLocationManager.authorization()
        var flags: Event.Flags = []
        if CLLocationManager.service == nil || !CLLocationManager.locationServicesEnabled() {
            flags.insert(.authorizationDeniedGlobally)
        } else if status == .denied {
            flags.insert(.authorizationDenied)
        } else if status == .restricted {
            flags.insert(.authorizationRestricted)
        } else if status.isAuthorized && !isPrecise {
            flags.insert(.accuracyLimited)
        }
        return flags
    }

    // MARK: Persistence

    private struct Stored: Codable {
        var identifier: String
        var circle: CircularGeographicCondition?
        var beacon: BeaconIdentityCondition?
        var state: UInt
    }

    private var defaultsKey: String { "AndroidKit.CLMonitor." + name }

    private func save() {
        let stored = order.compactMap { identifier -> Stored? in
            guard let record = records[identifier] else { return nil }
            return Stored(identifier: identifier, circle: record.condition as? CircularGeographicCondition,
                          beacon: record.condition as? BeaconIdentityCondition, state: record.lastEvent.state.rawValue)
        }
        if let data = try? JSONEncoder().encode(stored) { UserDefaults.standard.set(data, forKey: defaultsKey) }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let stored = try? JSONDecoder().decode([Stored].self, from: data) else { return }
        for entry in stored {
            guard let condition: any CLCondition = entry.circle ?? entry.beacon else { continue }
            start(condition, identifier: entry.identifier, assumed: Event.State(rawValue: entry.state) ?? .unknown, saving: false)
        }
    }
}

/// The open monitors, which get the region events of their conditions.
enum MonitorRegistry {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var monitors: [String: Weak] = [:]
    private static let prefix = "CLMonitor\u{1F}"

    private struct Weak { weak var monitor: CLMonitor? }

    static func add(_ monitor: CLMonitor, named name: String) {
        lock.lock()
        monitors[name] = Weak(monitor: monitor)
        lock.unlock()
    }

    /// The backend's identifier for a monitor's condition.
    static func regionIdentifier(monitor: String, condition: String) -> String {
        prefix + monitor + "\u{1F}" + condition
    }

    /// Passes a monitor condition's event on; false when the event is a manager's region's.
    static func handle(_ event: RegionEvent) -> Bool {
        let identifier: String, entered: Bool
        switch event {
        case .entered(let id): (identifier, entered) = (id, true)
        case .exited(let id): (identifier, entered) = (id, false)
        }
        guard identifier.hasPrefix(prefix) else { return false }
        let parts = identifier.dropFirst(prefix.count).split(separator: "\u{1F}", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return true }
        lock.lock()
        let monitor = monitors[String(parts[0])]?.monitor
        lock.unlock()
        let condition = String(parts[1])
        if let monitor { Task { await monitor.regionEvent(identifier: condition, entered: entered) } }
        return true
    }
}
