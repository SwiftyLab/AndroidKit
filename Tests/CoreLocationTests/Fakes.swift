import Foundation
import UIKitPlatform
@testable import CoreLocation

/// A location backend the tests drive by hand.
final class FakeLocation: LocationService {
    var permission = LocationPermission(access: .notDetermined, isPrecise: true)
    var isLocationEnabled = true
    /// What the next permission request ends with; nil leaves it pending.
    var grant: LocationPermission? = LocationPermission(access: .whileInUse, isPrecise: true)
    private(set) var permissionRequests: [Bool] = []
    private var pendingPermission: ((LocationPermission) -> Void)?

    final class Updates: LocationUpdates {
        let quality: LocationQuality
        let distanceFilter: Double
        let onLocation: ([LocationFix]) -> Void
        let onError: (LocationFailure) -> Void
        private(set) var stopped = false

        init(quality: LocationQuality, distanceFilter: Double, onLocation: @escaping ([LocationFix]) -> Void,
             onError: @escaping (LocationFailure) -> Void) {
            self.quality = quality
            self.distanceFilter = distanceFilter
            self.onLocation = onLocation
            self.onError = onError
        }

        func stop() { stopped = true }
    }

    private(set) var started: [Updates] = []
    var active: Updates? { started.last(where: { !$0.stopped }) }
    private(set) var oneShots: [(LocationQuality, (Result<LocationFix, LocationFailure>) -> Void)] = []
    /// When set, `startUpdates` fails.
    var refusesUpdates = false

    func requestPermission(background: Bool, completion: @escaping (LocationPermission) -> Void) {
        permissionRequests.append(background)
        pendingPermission = completion
        if let grant { answer(grant) }
    }

    /// Ends the pending permission request, as the dialog would, on the next main-queue turn.
    func answer(_ result: LocationPermission) {
        permission = result
        guard let completion = pendingPermission else { return }
        pendingPermission = nil
        DispatchQueue.main.async { completion(result) }
    }

    func startUpdates(quality: LocationQuality, distanceFilter: Double, onLocation: @escaping ([LocationFix]) -> Void,
                      onError: @escaping (LocationFailure) -> Void) -> (any LocationUpdates)? {
        guard !refusesUpdates else { return nil }
        let updates = Updates(quality: quality, distanceFilter: distanceFilter, onLocation: onLocation, onError: onError)
        started.append(updates)
        return updates
    }

    func requestLocation(quality: LocationQuality, completion: @escaping (Result<LocationFix, LocationFailure>) -> Void) {
        oneShots.append((quality, completion))
    }

    /// Reports fixes to the running updates.
    func send(_ fixes: LocationFix...) { active?.onLocation(fixes) }
}

func fix(_ latitude: Double, _ longitude: Double, accuracy: Double = 5, at time: Double = 1_700_000_000) -> LocationFix {
    LocationFix(latitude: latitude, longitude: longitude, altitude: 12, horizontalAccuracy: accuracy, verticalAccuracy: 3,
                speed: 1.5, speedAccuracy: 0.5, course: 90, courseAccuracy: 10, timestamp: time, provider: "test")
}

final class FakeGeocoder: GeocoderService {
    var isAvailable = true
    final class Request: GeocodeRequest {
        let completion: (Result<[GeocodedAddress], LocationFailure>) -> Void
        private(set) var cancelled = false
        init(_ completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) { self.completion = completion }
        func cancel() { cancelled = true }
    }

    private(set) var reverse: [(Double, Double, String?)] = []
    private(set) var forward: [(String, GeoBounds?)] = []
    private(set) var requests: [Request] = []
    /// When set, every request ends at once with it.
    var immediate: Result<[GeocodedAddress], LocationFailure>?

    func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String?,
                        completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        reverse.append((latitude, longitude, localeIdentifier))
        return made(completion)
    }

    func geocode(address: String, within bounds: GeoBounds?, localeIdentifier: String?,
                 completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        forward.append((address, bounds))
        return made(completion)
    }

    private func made(_ completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> Request {
        let request = Request(completion)
        requests.append(request)
        if let immediate { DispatchQueue.main.async { completion(immediate) } }
        return request
    }
}

final class FakeRegions: RegionMonitoringService {
    var maximumRadius = 10_000.0
    private(set) var monitored: [String: (Double, Double, Double)] = [:]
    var onEvent: ((RegionEvent) -> Void)?
    var refuses = false

    func startMonitoring(identifier: String, latitude: Double, longitude: Double, radius: Double,
                         onEvent: @escaping (RegionEvent) -> Void) -> Bool {
        guard !refuses else { return false }
        monitored[identifier] = (latitude, longitude, radius)
        self.onEvent = onEvent
        return true
    }

    func stopMonitoring(identifier: String) { monitored[identifier] = nil }
}

/// Records what a manager tells its delegate.
final class RecordingDelegate: NSObject, CLLocationManagerDelegate {
    enum Event: Equatable {
        case authorization(CLAuthorizationStatus)
        case legacyAuthorization(CLAuthorizationStatus)
        case locations([String])
        case error(Int)
        case enter(String), exit(String), state(String, CLRegionState), started(String), monitoringFailed(String?, Int)
    }

    private(set) var events: [Event] = []
    var onLocations: ((CLLocationManager) -> Void)?

    func clear() { events = [] }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        events.append(.authorization(manager.authorizationStatus))
    }

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        events.append(.legacyAuthorization(status))
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        events.append(.locations(locations.map { "\($0.coordinate.latitude),\($0.coordinate.longitude)" }))
        onLocations?(manager)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        events.append(.error((error as NSError).code))
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) { events.append(.enter(region.identifier)) }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { events.append(.exit(region.identifier)) }

    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        events.append(.state(region.identifier, state))
    }

    func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) {
        events.append(.started(region.identifier))
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: any Error) {
        events.append(.monitoringFailed(region?.identifier, (error as NSError).code))
    }
}

/// Lets everything already queued on the main queue run (twice, for work that queues more).
@MainActor
func drainMainQueue() async {
    for _ in 0..<3 {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

/// Installs fakes for one test and removes them after.
@MainActor
func withFakes(_ body: (FakeLocation, FakeGeocoder, FakeRegions) async throws -> Void) async rethrows {
    let location = FakeLocation(), geocoder = FakeGeocoder(), regions = FakeRegions()
    LocationServicesOverride.location = location
    LocationServicesOverride.geocoder = geocoder
    LocationServicesOverride.regionMonitoring = regions
    CLLocationManager.askedForAlways = false
    RegionRegistry.regions = [:]
    defer {
        LocationServicesOverride.location = nil
        LocationServicesOverride.geocoder = nil
        LocationServicesOverride.regionMonitoring = nil
        RegionRegistry.regions = [:]
    }
    try await body(location, geocoder, regions)
    await drainMainQueue()
}
