import Foundation

/// Runs `body` on the main thread: now when already there, else on the main queue.
func onMainThread(_ body: @escaping () -> Void) {
    if MainThread.isCurrent { body() } else { DispatchQueue.main.async(execute: body) }
}

/// A manager of its own for the async types, telling them what its delegate hears. Made and used on the main thread.
final class ManagerObserver: NSObject, CLLocationManagerDelegate {
    let manager = CLLocationManager()
    var onAuthorization: ((CLLocationManager) -> Void)?
    var onLocations: (([CLLocation]) -> Void)?
    var onError: ((any Error) -> Void)?

    override init() {
        super.init()
        manager._onRequestEnded = { [weak self] in
            guard let self else { return }
            self.onAuthorization?(self.manager)
        }
        manager.delegate = self
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { onAuthorization?(manager) }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { onLocations?(locations) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { onError?(error) }
}

/// What the diagnostics of the async types are made from: the app's authorization as a manager sees it.
struct AuthorizationState: Equatable, Sendable {
    var status: CLAuthorizationStatus = .notDetermined
    var accuracy: CLAccuracyAuthorization = .fullAccuracy
    var servicesEnabled = true
    var requesting = false

    init(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        accuracy = manager.accuracyAuthorization
        servicesEnabled = CLLocationManager.locationServicesEnabled()
        requesting = manager.requestingAuthorization
    }

    init() {}

    var deniedGlobally: Bool { !servicesEnabled }
    var denied: Bool { servicesEnabled && status == .denied }
    var restricted: Bool { status == .restricted }
}

/// A location, or why there's none, from `liveUpdates`.
///
/// On Android the updates come from a `CLLocationManager` of their own, with its providers and authorization.
public struct CLLocationUpdate: Sendable {
    let _location: CLLocation?
    let _stationary: Bool
    let _state: AuthorizationState
    let _locationUnavailable: Bool

    init(location: CLLocation?, stationary: Bool = false, state: AuthorizationState, locationUnavailable: Bool = false) {
        _location = location
        _stationary = stationary
        _state = state
        _locationUnavailable = locationUnavailable
    }

    /// The device's location; nil in an update that only reports why there's none.
    public var location: CLLocation? { _location }
    @available(*, deprecated, renamed: "stationary")
    public var isStationary: Bool { _stationary }
    /// The device stopped moving: updates pause until it moves again.
    public var stationary: Bool { _stationary }
    /// The user refused location for the app.
    public var authorizationDenied: Bool { _state.denied }
    /// Location is off for the whole device.
    public var authorizationDeniedGlobally: Bool { _state.deniedGlobally }
    public var authorizationRestricted: Bool { _state.restricted }
    /// Always false on Android: an app allowed while in use gets locations whenever it runs.
    public var insufficientlyInUse: Bool { false }
    /// Authorized, but no location could be had.
    public var locationUnavailable: Bool { _locationUnavailable }
    /// Only approximate locations are allowed.
    public var accuracyLimited: Bool { _state.status.isAuthorized && _state.accuracy == .reducedAccuracy }
    /// Always false on Android: updates start without a service session.
    public var serviceSessionRequired: Bool { false }
    /// The permission dialog is up.
    public var authorizationRequestInProgress: Bool { _state.requesting }

    /// What the updates are for. It sets the manager's `activityType`, which Android's providers don't use.
    public enum LiveConfiguration: Hashable, Sendable {
        case `default`
        case automotiveNavigation
        case otherNavigation
        case fitness
        case airborne
        case maritime

        var activityType: CLActivityType {
            switch self {
            case .default: return .other
            case .automotiveNavigation: return .automotiveNavigation
            case .otherNavigation: return .otherNavigation
            case .fitness: return .fitness
            case .airborne: return .airborne
            case .maritime: return .maritime
            }
        }
    }

    /// The device's locations as they come, at the best accuracy. Iterating starts the updates (asking for location
    /// while in use when it hasn't been decided) and they stop when the iterator goes away.
    public static func liveUpdates(_ configuration: CLLocationUpdate.LiveConfiguration = .default) -> CLLocationUpdate.Updates {
        Updates(configuration: configuration)
    }

    /// The updates of `liveUpdates(_:)`.
    public struct Updates: AsyncSequence, Sendable {
        public typealias Element = CLLocationUpdate
        public typealias AsyncIterator = Iterator

        let configuration: LiveConfiguration

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CLLocationUpdate.Updates.Element
            let feed: LiveUpdateFeed
            var base: AsyncStream<CLLocationUpdate>.Iterator

            public mutating func next() async throws -> CLLocationUpdate.Updates.Element? {
                await base.next()
            }
        }

        public func makeAsyncIterator() -> CLLocationUpdate.Updates.Iterator {
            let feed = LiveUpdateFeed(configuration)
            return Iterator(feed: feed, base: feed.stream.makeAsyncIterator())
        }
    }
}

/// The manager behind one iteration of `liveUpdates`; it stops when the iterator lets it go.
final class LiveUpdateFeed: @unchecked Sendable {
    let stream: AsyncStream<CLLocationUpdate>
    private let continuation: AsyncStream<CLLocationUpdate>.Continuation
    /// Main thread only.
    private var observer: ManagerObserver?
    private var last: CLLocation?
    private var isStationary = false
    private var reported: AuthorizationState?

    init(_ configuration: CLLocationUpdate.LiveConfiguration) {
        (stream, continuation) = AsyncStream.makeStream(of: CLLocationUpdate.self, bufferingPolicy: .bufferingNewest(32))
        onMainThread { [self] in start(configuration) }
    }

    deinit {
        continuation.finish()
        let observer = observer
        onMainThread { observer?.manager.stopUpdatingLocation() }
    }

    private func start(_ configuration: CLLocationUpdate.LiveConfiguration) {
        let observer = ManagerObserver()
        self.observer = observer
        let manager = observer.manager
        manager.activityType = configuration.activityType
        manager.desiredAccuracy = kCLLocationAccuracyBest
        observer.onAuthorization = { [weak self] manager in self?.authorizationChanged(manager) }
        observer.onLocations = { [weak self] locations in self?.received(locations) }
        observer.onError = { [weak self] error in self?.failed(error) }
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
        authorizationChanged(manager)
    }

    /// Reports a change that leaves no locations: denied, restricted, off or being asked.
    private func authorizationChanged(_ manager: CLLocationManager) {
        let state = AuthorizationState(manager)
        defer { reported = state }
        guard state != reported else { return }
        if state.denied || state.deniedGlobally || state.restricted || (state.requesting && state.status == .notDetermined) {
            continuation.yield(CLLocationUpdate(location: nil, state: state))
        }
        // Allowed after waiting: the manager resumes the updates it was asked for.
    }

    private func received(_ locations: [CLLocation]) {
        guard let observer else { return }
        let state = AuthorizationState(observer.manager)
        for location in locations {
            if let last, Self.stayed(at: last, location) {
                // One update says it stopped; the next ones wait until it moves.
                if !isStationary {
                    isStationary = true
                    continuation.yield(CLLocationUpdate(location: location, stationary: true, state: state))
                }
                continue
            }
            isStationary = false
            last = location
            continuation.yield(CLLocationUpdate(location: location, state: state))
        }
    }

    /// Within the fixes' accuracy (at least 5 m) of the last one, and not moving faster than a slow walk.
    static func stayed(at last: CLLocation, _ location: CLLocation) -> Bool {
        let tolerance = max(5, max(last.horizontalAccuracy, location.horizontalAccuracy))
        let slow = location.speed < 0 || location.speed < 0.5
        return slow && location.distance(from: last) <= tolerance
    }

    private func failed(_ error: any Error) {
        guard let observer else { return }
        let state = AuthorizationState(observer.manager)
        if CLError.denied ~= error {
            reported = state
            continuation.yield(CLLocationUpdate(location: nil, state: state))
        } else {
            continuation.yield(CLLocationUpdate(location: nil, state: state, locationUnavailable: true))
        }
    }
}

/// The shared part of `CLServiceSession` and `CLBackgroundActivitySession`: a manager, and the diagnostics streams
/// told about each change of its authorization.
final class DiagnosticHub: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<AuthorizationState>.Continuation] = [:]
    private var current = AuthorizationState()
    private var invalidated = false
    /// Main thread only.
    private var observer: ManagerObserver?

    init(start: @escaping (CLLocationManager) -> Void) {
        onMainThread { [self] in
            guard !isInvalidated else { return }
            let observer = ManagerObserver()
            self.observer = observer
            observer.onAuthorization = { [weak self] manager in
                self?.publish(AuthorizationState(manager))
                start(manager)
            }
            start(observer.manager)
            publish(AuthorizationState(observer.manager))
        }
    }

    private var isInvalidated: Bool {
        lock.lock()
        defer { lock.unlock() }
        return invalidated
    }

    var state: AuthorizationState {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    private func publish(_ state: AuthorizationState) {
        lock.lock()
        let changed = state != current
        current = state
        let targets = Array(continuations.values)
        lock.unlock()
        if changed { for continuation in targets { continuation.yield(state) } }
    }

    /// A stream that starts with the current state, then each change.
    func stream() -> AsyncStream<AuthorizationState> {
        let (stream, continuation) = AsyncStream.makeStream(of: AuthorizationState.self, bufferingPolicy: .bufferingNewest(8))
        let id = UUID()
        lock.lock()
        if invalidated {
            lock.unlock()
            continuation.finish()
            return stream
        }
        continuations[id] = continuation
        let state = current
        lock.unlock()
        continuation.yield(state)
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.continuations[id] = nil
            self.lock.unlock()
        }
        return stream
    }

    func invalidate() {
        lock.lock()
        invalidated = true
        let targets = Array(continuations.values)
        continuations = [:]
        lock.unlock()
        for continuation in targets { continuation.finish() }
        onMainThread { [self] in observer = nil }
    }
}

/// Says the app needs location authorization while it's held, and reports what stands in the way.
///
/// On Android, making one asks for the permissions the requirement needs (as the manager's request methods do), and
/// with a purpose key asks for precise location when only approximate location is allowed.
public final class CLServiceSession: @unchecked Sendable {
    public enum AuthorizationRequirement: Hashable, Sendable {
        case none
        case whenInUse
        case always
    }

    /// What stands between the session and location.
    public struct Diagnostic: Sendable {
        let state: AuthorizationState
        let requirement: AuthorizationRequirement
        let wantsFullAccuracy: Bool

        public var authorizationDenied: Bool { state.denied }
        public var authorizationDeniedGlobally: Bool { state.deniedGlobally }
        public var authorizationRestricted: Bool { state.restricted }
        /// Always false on Android.
        public var insufficientlyInUse: Bool { false }
        /// A purpose key was given, and only approximate location is allowed.
        public var fullAccuracyDenied: Bool {
            wantsFullAccuracy && state.status.isAuthorized && state.accuracy == .reducedAccuracy
        }
        /// The session needs location always, and only location while in use is allowed after asking.
        public var alwaysAuthorizationDenied: Bool {
            requirement == .always && state.status == .authorizedWhenInUse && CLLocationManager.askedForAlways
        }
        /// Always false on Android.
        public var serviceSessionRequired: Bool { false }
        public var authorizationRequestInProgress: Bool { state.requesting }
    }

    /// The session's diagnostics: the current one, then one for each change, until the session is invalidated.
    public final class Diagnostics: AsyncSequence, @unchecked Sendable {
        public typealias Element = CLServiceSession.Diagnostic
        public typealias AsyncIterator = Iterator

        let session: CLServiceSession

        init(session: CLServiceSession) { self.session = session }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CLServiceSession.Diagnostics.Element
            let session: CLServiceSession
            var base: AsyncStream<AuthorizationState>.Iterator

            public mutating func next() async throws -> CLServiceSession.Diagnostics.Element? {
                guard let state = await base.next() else { return nil }
                return Diagnostic(state: state, requirement: session.requirement, wantsFullAccuracy: session.purposeKey != nil)
            }
        }

        public final func makeAsyncIterator() -> CLServiceSession.Diagnostics.Iterator {
            Iterator(session: session, base: session.hub.stream().makeAsyncIterator())
        }
    }

    let requirement: AuthorizationRequirement
    let purposeKey: String?
    private var hub: DiagnosticHub!

    public convenience init(authorization: CLServiceSession.AuthorizationRequirement) {
        self.init(authorization, purposeKey: nil)
    }

    public convenience init(authorization: CLServiceSession.AuthorizationRequirement, fullAccuracyPurposeKey: String) {
        self.init(authorization, purposeKey: fullAccuracyPurposeKey)
    }

    private init(_ requirement: AuthorizationRequirement, purposeKey: String?) {
        self.requirement = requirement
        self.purposeKey = purposeKey
        var askedForAccuracy = false
        hub = DiagnosticHub { manager in
            switch requirement {
            case .none: break
            case .whenInUse: manager.requestWhenInUseAuthorization()
            case .always: manager.requestAlwaysAuthorization()
            }
            if let purposeKey, !askedForAccuracy, manager.authorizationStatus.isAuthorized,
               manager.accuracyAuthorization == .reducedAccuracy {
                askedForAccuracy = true
                manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: purposeKey)
            }
        }
    }

    deinit { hub.invalidate() }

    public final var diagnostics: CLServiceSession.Diagnostics { Diagnostics(session: self) }

    /// Ends the session and its diagnostics.
    public final func invalidate() { hub.invalidate() }
}

/// Says the app means to keep using location in the background, and reports what stands in the way.
///
/// On Android it doesn't keep the app running: updates continue in the background only with
/// `ACCESS_BACKGROUND_LOCATION` (`requestAlwaysAuthorization()`) while the process lives.
public final class CLBackgroundActivitySession: @unchecked Sendable {
    public struct Diagnostic: Sendable {
        let state: AuthorizationState

        public var authorizationDenied: Bool { state.denied }
        public var authorizationDeniedGlobally: Bool { state.deniedGlobally }
        public var authorizationRestricted: Bool { state.restricted }
        /// Always false on Android.
        public var insufficientlyInUse: Bool { false }
        /// Always false on Android.
        public var serviceSessionRequired: Bool { false }
        public var authorizationRequestInProgress: Bool { state.requesting }
    }

    /// The session's diagnostics: the current one, then one for each change, until the session is invalidated.
    public final class Diagnostics: AsyncSequence, @unchecked Sendable {
        public typealias Element = CLBackgroundActivitySession.Diagnostic
        public typealias AsyncIterator = Iterator

        let hub: DiagnosticHub

        init(hub: DiagnosticHub) { self.hub = hub }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = CLBackgroundActivitySession.Diagnostics.Element
            var base: AsyncStream<AuthorizationState>.Iterator

            public mutating func next() async throws -> CLBackgroundActivitySession.Diagnostics.Element? {
                guard let state = await base.next() else { return nil }
                return Diagnostic(state: state)
            }
        }

        public final func makeAsyncIterator() -> CLBackgroundActivitySession.Diagnostics.Iterator {
            Iterator(base: hub.stream().makeAsyncIterator())
        }
    }

    private let hub = DiagnosticHub { _ in }

    public init() {}

    deinit { hub.invalidate() }

    public final var diagnostics: CLBackgroundActivitySession.Diagnostics { Diagnostics(hub: hub) }

    public final func invalidate() { hub.invalidate() }
}
