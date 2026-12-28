import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

extension LocationManagerTests {
    @MainActor @Suite struct LocationSubscriptionPermissionTests {
        @Test func grantingAccessStartsBothSubscriptionsAndProviderFailuresStopOnlyTheirOwnStream() async throws {
            try await withFakes { provider, _, _ in
                provider.grant = nil
                let manager = CLLocationManager()
                let recorder = RecordingDelegate()
                manager.delegate = recorder
                manager.distanceFilter = 15
                manager.startUpdatingLocation()
                manager.startMonitoringSignificantLocationChanges()
                manager.requestWhenInUseAuthorization()
                await drainMainQueue()
                #expect(provider.started.isEmpty)
                provider.answer(LocationPermission(access: .whileInUse, isPrecise: false))
                await drainMainQueue()
                let precise = try #require(provider.started.first { $0.distanceFilter == 15 })
                let significant = try #require(provider.started.first { $0.distanceFilter == 500 })
                recorder.clear()
                precise.onError(.unavailable)
                #expect(recorder.events == [.error(CLError.locationUnknown.rawValue)])
                #expect(!precise.stopped && !significant.stopped)
                precise.onError(.denied)
                #expect(precise.stopped && !significant.stopped)
                #expect(recorder.events.last == .error(CLError.denied.rawValue))
                significant.onLocation([fix(32, 17)])
                #expect(manager.location?.coordinate.latitude == 32)
                significant.onError(.denied)
                #expect(provider.active == nil && significant.stopped)
                manager.startUpdatingLocation()
                #expect(provider.started.count == 3)
                manager.stopUpdatingLocation()
            }
        }

        @Test func approximateAccessCanUpgradeWhileDenialForbidsOneShotLocationAndRegionState() async throws {
            try await withFakes { provider, _, _ in
                provider.permission = LocationPermission(access: .whileInUse, isPrecise: false)
                let manager = CLLocationManager()
                let recorder = RecordingDelegate()
                manager.delegate = recorder
                await drainMainQueue()
                #expect(manager.accuracyAuthorization == .reducedAccuracy)
                try await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Directions")
                #expect(provider.permissionRequests == [false])
                #expect(manager.accuracyAuthorization == .fullAccuracy)
                provider.permission = LocationPermission(access: .denied, isPrecise: false)
                manager.authorizationMayHaveChanged(announce: true)
                recorder.clear()
                manager.requestLocation()
                let area = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 3, longitude: 6), radius: 90,
                                            identifier: "terminal")
                manager.requestState(for: area)
                var denial: Int?
                manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Directions") {
                    denial = ($0 as NSError?)?.code
                }
                await drainMainQueue()
                #expect(denial == CLError.denied.rawValue)
                #expect(recorder.events == [.error(CLError.denied.rawValue), .state("terminal", .unknown)])
                #expect(provider.oneShots.isEmpty)
            }
        }

        private final class BusyGeocoder: GeocoderService {
            let isAvailable = true
            func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String?,
                                completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
                nil
            }
            func geocode(address: String, within bounds: GeoBounds?, localeIdentifier: String?,
                         completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
                nil
            }
        }

        @Test func rejectedGeocodingRequestsFinishWithANetworkErrorAndPermitRetry() async {
            await withFakes { _, service, _ in
                let busy = BusyGeocoder()
                LocationServicesOverride.geocoder = busy
                let geocoder = CLGeocoder()
                var errors: [Int] = []
                geocoder.geocodeAddressString("Station") { _, error in
                    if let error { errors.append((error as NSError).code) }
                }
                await drainMainQueue()
                #expect(errors == [CLError.network.rawValue] && !geocoder.isGeocoding)
                LocationServicesOverride.geocoder = service
                service.immediate = .success([])
                geocoder.geocodeAddressString("Station") { _, error in
                    if let error { errors.append((error as NSError).code) }
                }
                await drainMainQueue()
                #expect(errors == [CLError.network.rawValue, CLError.geocodeFoundNoResult.rawValue])
            }
        }
    }
}
