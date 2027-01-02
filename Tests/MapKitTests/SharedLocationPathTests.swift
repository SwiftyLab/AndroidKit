import CoreLocation
import Foundation
@testable import MapKit
import Testing
import UIKitPlatform

@MainActor @Suite(.sharedState) struct SharedLocationPathTests {
    private final class Receiver: LocationService, LocationUpdates {
        let permission = LocationPermission(access: .whileInUse, isPrecise: true)
        let isLocationEnabled = true
        var starts = 0
        var stops = 0
        var receive: (([LocationFix]) -> Void)?

        func requestPermission(background: Bool, completion: @escaping (LocationPermission) -> Void) {
            Issue.record("Showing the user should not request permission")
            completion(permission)
        }

        func requestLocation(quality: LocationQuality, completion: @escaping (Result<LocationFix, LocationFailure>) -> Void) {
            Issue.record("Maps should share the continuous location stream")
        }

        func startUpdates(quality: LocationQuality, distanceFilter: Double, onLocation: @escaping ([LocationFix]) -> Void,
                          onError: @escaping (LocationFailure) -> Void) -> (any LocationUpdates)? {
            starts += 1
            receive = onLocation
            return self
        }

        func stop() {
            receive = nil
            stops += 1
        }
    }

    @Test func twoMapsShareUpdatesUntilTheLastMapStopsFollowing() async throws {
        let original = LocationServicesOverride.location
        let provider = MKMapView.userLocationProvider
        let service = Receiver()
        LocationServicesOverride.location = service
        MKMapView.userLocationProvider = nil
        let first = MKMapView(frame: .zero), second = MKMapView(frame: .zero)
        defer {
            first.showsUserLocation = false
            second.showsUserLocation = false
            MKMapView.userLocationProvider = provider
            LocationServicesOverride.location = original
            _ = CLLocationManager().authorizationStatus
        }

        first.showsUserLocation = true
        second.showsUserLocation = true
        try #require(service.starts == 1)
        let send = try #require(service.receive)
        let a = LocationFix(latitude: 48, longitude: 2, horizontalAccuracy: 2, timestamp: 100)
        let b = LocationFix(latitude: 49, longitude: 3, horizontalAccuracy: 2, timestamp: 101)
        send([a, b])
        await withCheckedContinuation { ready in DispatchQueue.main.async { ready.resume() } }
        #expect(first.userLocation.location?.coordinate.latitude == 49)
        #expect(second.userLocation.location?.coordinate.longitude == 3)
        first.showsUserLocation = false
        #expect(service.stops == 0)
        send([LocationFix(latitude: 50, longitude: 4, horizontalAccuracy: 2, timestamp: 102)])
        await withCheckedContinuation { ready in DispatchQueue.main.async { ready.resume() } }
        #expect(first.userLocation.location?.coordinate.latitude != 50)
        #expect(second.userLocation.location?.coordinate.latitude == 50)
        second.showsUserLocation = false
        #expect(service.stops == 1 && service.receive == nil)
    }
}
