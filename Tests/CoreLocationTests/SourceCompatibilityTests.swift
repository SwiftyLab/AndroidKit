import Foundation
import Testing
import CoreLocation

// Common CoreLocation call shapes, written as iOS code writes them: these must compile unchanged.

/// Adds up the distance between the locations it's given and stops after a set number of them.
final class OdometerDelegate: NSObject, CLLocationManagerDelegate {
    let limit: Int
    private(set) var meters: CLLocationDistance = 0
    private(set) var readings = 0
    private(set) var lastStatus: CLAuthorizationStatus?
    private(set) var failures: [String] = []
    private var previous: CLLocation?

    init(limit: Int) { self.limit = limit }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        lastStatus = manager.authorizationStatus
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.startUpdatingLocation()
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            failures.append("unauthorized")
        @unknown default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations where location.horizontalAccuracy >= 0 {
            if let previous { meters += location.distance(from: previous) }
            previous = location
            readings += 1
        }
        if readings >= limit { manager.stopUpdatingLocation() }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        switch error {
        case CLError.locationUnknown:
            failures.append("retrying")
        case CLError.denied:
            failures.append("denied")
            manager.stopUpdatingLocation()
        default:
            failures.append((error as? CLError).map { "code \($0.code.rawValue)" } ?? "other")
        }
    }
}

/// Answers forward geocoding from a fixed table instead of a service.
final class TableGeocoder: CLGeocoder {
    var table: [String: CLLocationCoordinate2D] = [:]

    override func geocodeAddressString(_ addressString: String, completionHandler: @escaping CLGeocodeCompletionHandler) {
        guard let coordinate = table[addressString.lowercased()] else {
            completionHandler(nil, CLError(.geocodeFoundNoResult))
            return
        }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        completionHandler([LabelledPlacemark(CLPlacemark(location: location), label: addressString, code: "00000")], nil)
    }
}

/// A placemark with its name and postal code replaced.
final class LabelledPlacemark: CLPlacemark, @unchecked Sendable {
    private let label: String
    private let code: String

    init(_ placemark: CLPlacemark, label: String, code: String) {
        self.label = label
        self.code = code
        super.init(placemark: placemark)
    }

    override var name: String? { label }
    override var postalCode: String? { code }
}

/// Reads a placemark's address through `postalAddress` in a file that imports CoreLocation but not Contacts, as iOS
/// code does.
extension CLPlacemark {
    var cityAndState: String? {
        guard let city = postalAddress?.city, !city.isEmpty else { return nil }
        if let state = postalAddress?.state, !state.isEmpty { return "\(city), \(state)" }
        return city
    }
}

extension LocationManagerTests {
    /// Nested so it runs serialized with the manager's tests, which install fake backends.
    @Suite @MainActor struct SourceCompatibilityTests {
        @Test func managerShapes() {
            let manager = CLLocationManager()
            let odometer = OdometerDelegate(limit: 2)
            manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            manager.distanceFilter = 25
            manager.delegate = odometer
            let start = CLLocation(latitude: 10, longitude: 20), end = CLLocation(latitude: 10.001, longitude: 20)
            odometer.locationManager(manager, didUpdateLocations: [start, end])
            #expect(odometer.readings == 2)
            #expect(odometer.meters > 100 && odometer.meters < 120)
            odometer.locationManager(manager, didFailWithError: CLError(.locationUnknown))
            odometer.locationManager(manager, didFailWithError: NSError(domain: kCLErrorDomain, code: CLError.denied.rawValue))
            odometer.locationManager(manager, didFailWithError: CLError(.network))
            #expect(odometer.failures == ["retrying", "denied", "code \(CLError.network.rawValue)"])
        }

        @Test func geocoderShapes() async throws {
            let geocoder = TableGeocoder()
            geocoder.table["harbor"] = CLLocationCoordinate2D(latitude: -5, longitude: 5)
            let found = try await geocoder.geocodeAddressString("Harbor")
            #expect(found.first?.name == "Harbor")
            #expect(found.first?.postalCode == "00000")
            #expect(found.first?.location?.coordinate.latitude == -5)
            var missing: Error?
            geocoder.geocodeAddressString("nowhere") { (placemarks: [CLPlacemark]?, error: Error?) in missing = error }
            #expect((missing as? CLError)?.code == .geocodeFoundNoResult)
            await #expect(throws: CLError.self) { try await geocoder.geocodeAddressString("nowhere") }

            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: -5, longitude: 5), radius: 250, identifier: "zone")
            region.notifyOnExit = true
            #expect(region.contains(CLLocationCoordinate2D(latitude: -5.001, longitude: 5)))
            #expect(CLLocationCoordinate2DIsValid(region.center))
        }

        @Test func postalAddressShapes() {
            let placemark = CLPlacemark(location: nil, locality: "Town", administrativeArea: "ST")
            #expect(placemark.cityAndState == "Town, ST")
            #expect(CLPlacemark().cityAndState == nil)
        }
    }
}
