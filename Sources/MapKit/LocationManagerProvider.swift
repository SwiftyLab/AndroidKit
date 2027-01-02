import CoreLocation
import Foundation

/// The user location maps get when `MKMapView.userLocationProvider` is nil: one `CLLocationManager` shared by every
/// map, used only once the app has location permission, as on iOS, where showing the user's location never asks
/// for it.
@MainActor final class LocationManagerUserLocationProvider: NSObject, MKUserLocationProvider, CLLocationManagerDelegate {
    private static var shared: LocationManagerUserLocationProvider?

    /// The shared provider, or nil while the app isn't authorized to use location.
    static func ifAuthorized() -> LocationManagerUserLocationProvider? {
        let provider = shared ?? LocationManagerUserLocationProvider()
        shared = provider
        switch provider.manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: return provider
        default: return nil
        }
    }

    private let manager = CLLocationManager()
    private var updates: [ObjectIdentifier: @MainActor (CLLocation) -> Void] = [:]

    private override init() {
        super.init()
        manager.delegate = self
    }

    func startUpdatingLocation(for mapView: MKMapView, update: @escaping @MainActor (CLLocation) -> Void) {
        updates[ObjectIdentifier(mapView)] = update
        if let location = manager.location { update(location) }
        manager.startUpdatingLocation()
    }

    func stopUpdatingLocation(for mapView: MKMapView) {
        updates[ObjectIdentifier(mapView)] = nil
        if updates.isEmpty { manager.stopUpdatingLocation() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        MainActor.assumeIsolated {
            for update in updates.values { update(location) }
        }
    }
}
