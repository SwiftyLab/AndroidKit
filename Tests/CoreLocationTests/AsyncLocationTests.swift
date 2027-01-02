import Contacts
import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

/// Waits, letting the main queue and other tasks run, until `condition` holds (or gives up after a while).
@MainActor
func eventually(_ condition: () async -> Bool) async {
    for _ in 0..<200 {
        if await condition() { return }
        await drainMainQueue()
        await Task.yield()
    }
}

/// A fix with no speed, as a device standing still reports.
func stillFix(_ latitude: Double, _ longitude: Double, at time: Double = 1_700_000_000) -> LocationFix {
    LocationFix(latitude: latitude, longitude: longitude, horizontalAccuracy: 5, timestamp: time)
}

/// Records the beacon and deferred-update callbacks.
final class BeaconDelegate: NSObject, CLLocationManagerDelegate {
    var rangingFailures: [Int] = []
    var legacyFailures: [String] = []
    var deferred: [Int] = []

    func locationManager(_ manager: CLLocationManager, didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint, error: any Error) {
        rangingFailures.append((error as NSError).code)
    }

    func locationManager(_ manager: CLLocationManager, rangingBeaconsDidFailFor region: CLBeaconRegion, withError error: any Error) {
        legacyFailures.append(region.identifier)
    }

    func locationManager(_ manager: CLLocationManager, didFinishDeferredUpdatesWithError error: (any Error)?) {
        deferred.append((error as NSError?)?.code ?? -1)
    }
}

extension LocationManagerTests {
    /// `liveUpdates`, the sessions and `CLMonitor` against the fakes; nested so it runs serialized with the
    /// manager's tests.
    @Suite @MainActor struct AsyncLocationTests {
        @Test func liveUpdatesReportLocationsThenStationary() async throws {
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                var updates = CLLocationUpdate.liveUpdates(.fitness).makeAsyncIterator()
                #expect(location.active?.quality == .high)
                location.send(stillFix(10, 20))
                let first = try await updates.next()
                #expect(first?.location?.coordinate.latitude == 10)
                #expect(first?.stationary == false && first?.authorizationDenied == false && first?.accuracyLimited == false)
                // The same place again: one update says it stopped, the next ones wait.
                location.send(stillFix(10, 20, at: 1_700_000_010), stillFix(10, 20, at: 1_700_000_020))
                let still = try await updates.next()
                #expect(still?.stationary == true)
                location.send(stillFix(10.01, 20))
                let moved = try await updates.next()
                #expect(moved?.stationary == false && moved?.location?.coordinate.latitude == 10.01)
            }
        }

        @Test func liveUpdatesAskAndReportADenial() async throws {
            try await withFakes { location, _, _ in
                location.grant = LocationPermission(access: .denied, isPrecise: false)
                var updates = CLLocationUpdate.liveUpdates().makeAsyncIterator()
                #expect(location.permissionRequests == [false])
                var update = try await updates.next()
                if update?.authorizationRequestInProgress == true { update = try await updates.next() }
                #expect(update?.location == nil)
                #expect(update?.authorizationDenied == true)
            }
        }

        @Test func liveUpdatesReportReducedAccuracyAndMissingLocations() async throws {
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
                var updates = CLLocationUpdate.liveUpdates().makeAsyncIterator()
                location.active?.onError(.unavailable)
                let missing = try await updates.next()
                #expect(missing?.locationUnavailable == true && missing?.location == nil)
                location.send(stillFix(1, 1))
                let approximate = try await updates.next()
                #expect(approximate?.accuracyLimited == true)
            }
        }

        @Test func aServiceSessionAsksAndReportsDiagnostics() async throws {
            try await withFakes { location, _, _ in
                location.grant = nil
                let session = CLServiceSession(authorization: .whenInUse)
                #expect(location.permissionRequests == [false])
                var diagnostics = session.diagnostics.makeAsyncIterator()
                let asking = try await diagnostics.next()
                #expect(asking?.authorizationRequestInProgress == true)
                location.answer(LocationPermission(access: .denied, isPrecise: false))
                let denied = try await diagnostics.next()
                #expect(denied?.authorizationDenied == true && denied?.authorizationRequestInProgress == false)
                session.invalidate()
                #expect(try await diagnostics.next() == nil)
            }
        }

        @Test func aFullAccuracySessionAsksForPreciseLocation() async throws {
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
                location.grant = nil
                let session = CLServiceSession(authorization: .whenInUse, fullAccuracyPurposeKey: "Directions")
                var diagnostics = session.diagnostics.makeAsyncIterator()
                let first = try await diagnostics.next()
                #expect(first?.fullAccuracyDenied == true)
                #expect(location.permissionRequests == [false])
                _ = session
            }
        }

        @Test func aBackgroundSessionReportsGlobalDenial() async throws {
            try await withFakes { location, _, _ in
                location.isLocationEnabled = false
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                let session = CLBackgroundActivitySession()
                var diagnostics = session.diagnostics.makeAsyncIterator()
                let first = try await diagnostics.next()
                #expect(first?.authorizationDeniedGlobally == true && first?.authorizationDenied == false)
                session.invalidate()
            }
        }

        @Test func aMonitorReportsCircleStatesAndKeepsThem() async throws {
            try await withFakes { location, _, regions in
                location.permission = LocationPermission(access: .always, isPrecise: true)
                let name = "test-" + UUID().uuidString
                let monitor = await CLMonitor(name)
                var events = await monitor.events.makeAsyncIterator()
                let home = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 10, longitude: 20), radius: 200)
                await monitor.add(home, identifier: "home")
                #expect(await monitor.identifiers == ["home"])
                await eventually { !location.oneShots.isEmpty }
                #expect(regions.monitored.count == 1)
                let regionIdentifier = try #require(regions.monitored.keys.first)
                #expect(regions.monitored[regionIdentifier]?.2 == 200)
                // The device is at the center: satisfied.
                location.oneShots[0].1(.success(stillFix(10, 20)))
                let inside = try await events.next()
                #expect(inside?.identifier == "home" && inside?.state == .satisfied)
                // The alert reports leaving.
                regions.onEvent?(.exited(identifier: regionIdentifier))
                let outside = try await events.next()
                #expect(outside?.state == .unsatisfied)
                #expect(await monitor.record(for: "home")?.lastEvent.state == .unsatisfied)
                #expect(await monitor.record(for: "home")?.condition is CLMonitor.CircularGeographicCondition)

                // Opened again with the name, it has the condition and its last state.
                let reopened = await CLMonitor(name)
                #expect(await reopened.identifiers == ["home"])
                #expect(await reopened.record(for: "home")?.lastEvent.state == .unsatisfied)
                await reopened.remove("home")
                #expect(await reopened.identifiers.isEmpty)
                await eventually { regions.monitored.isEmpty }
                #expect(regions.monitored.isEmpty)
                UserDefaults.standard.removeObject(forKey: "AndroidKit.CLMonitor." + name)
            }
        }

        @Test func aMonitorReportsBeaconsAsUnsupportedAndDenialAsSuch() async throws {
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .denied, isPrecise: false)
                let name = "test-" + UUID().uuidString
                let monitor = await CLMonitor(name)
                var events = await monitor.events.makeAsyncIterator()
                await monitor.add(CLMonitor.BeaconIdentityCondition(uuid: UUID(), major: 1), identifier: "beacon")
                let beacon = try await events.next()
                #expect(beacon?.conditionUnsupported == true && beacon?.state == .unmonitored)
                let circle = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 50)
                await monitor.add(circle, identifier: "circle", assuming: .unsatisfied)
                let denied = try await events.next()
                #expect(denied?.identifier == "circle" && denied?.authorizationDenied == true)
                UserDefaults.standard.removeObject(forKey: "AndroidKit.CLMonitor." + name)
            }
        }

        @Test func conditionsRoundTripThroughCoding() throws {
            let circle = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 1.5, longitude: -2), radius: 30)
            let decoded = try JSONDecoder().decode(CLMonitor.CircularGeographicCondition.self, from: JSONEncoder().encode(circle))
            #expect(decoded.center.latitude == 1.5 && decoded.center.longitude == -2 && decoded.radius == 30)
            let uuid = UUID()
            let beacon = CLMonitor.BeaconIdentityCondition(uuid: uuid, major: 7, minor: 9)
            let back = try JSONDecoder().decode(CLMonitor.BeaconIdentityCondition.self, from: JSONEncoder().encode(beacon))
            #expect(back.uuid == uuid && back.major == 7 && back.minor == 9)
            #expect(CLMonitor.BeaconIdentityCondition(uuid: uuid).major == nil)
            #expect(CL_TARGET_SUPPORTS_CONDITIONS == 1)
        }

        @Test func rangingAndDeferredUpdatesFailAsOnDevicesWithout() async {
            await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                let manager = CLLocationManager(), delegate = BeaconDelegate()
                manager.delegate = delegate
                let constraint = CLBeaconIdentityConstraint(uuid: UUID(), major: 3)
                manager.startRangingBeacons(satisfying: constraint)
                manager.allowDeferredLocationUpdates(untilTraveled: 100, timeout: 60)
                await drainMainQueue()
                #expect(delegate.rangingFailures == [CLError.rangingUnavailable.rawValue])
                #expect(delegate.deferred == [CLError.deferredNotUpdatingLocation.rawValue])
                #expect(manager.rangedBeaconConstraints.isEmpty)
                #expect(!CLLocationManager.deferredLocationUpdatesAvailable())
                let region = CLBeaconRegion(uuid: constraint.uuid, major: 3, minor: 4, identifier: "door")
                #expect(region.major == 3 && region.minor == 4 && region.beaconIdentityConstraint == CLBeaconIdentityConstraint(uuid: constraint.uuid, major: 3, minor: 4))
                manager.startRangingBeacons(in: region)
                await drainMainQueue()
                #expect(delegate.legacyFailures == ["door"])
                #expect(manager.isAuthorizedForWidgetUpdates)
            }
        }

        @Test func addressDictionariesGeocodeAsText() async {
            await withFakes { _, geocoder, _ in
                CLGeocoder().geocodeAddressDictionary(["Street": "1 Main St", "City": "Springfield", "State": "IL", "ZIP": "62701"]) { _, _ in }
                #expect(geocoder.forward.first?.0 == "1 Main St, Springfield, IL, 62701")
                CLGeocoder().geocodeAddressDictionary(["FormattedAddressLines": ["1 Main St", "Springfield"]]) { _, _ in }
                #expect(geocoder.forward.last?.0 == "1 Main St, Springfield")
            }
        }
    }
}

@Suite struct CoreLocationValueAdditionsTests {
    @Test func placemarksGiveAnAddressDictionary() throws {
        let placemark = CLPlacemark(location: nil, name: "Office", thoroughfare: "Main Street", subThoroughfare: "7",
                                    locality: "Springfield", administrativeArea: "IL", postalCode: "62701",
                                    isoCountryCode: "US", country: "United States")
        let dictionary = try #require(placemark.addressDictionary)
        #expect(dictionary["Street"] as? String == "7 Main Street")
        #expect(dictionary["City"] as? String == "Springfield")
        #expect(dictionary["ZIP"] as? String == "62701")
        #expect(dictionary["CountryCode"] as? String == "US")
        #expect((dictionary["FormattedAddressLines"] as? [String])?.isEmpty == false)
        #expect(CLPlacemark(location: nil).addressDictionary == nil)
    }

    @Test func pushErrorsMatchByCode() {
        let error: any Error = CLLocationPushServiceError(.unsupportedPlatform)
        #expect(CLLocationPushServiceError.Code.unsupportedPlatform ~= error)
        #expect(!(CLLocationPushServiceError.Code.unknown ~= error))
        #expect((error as NSError).domain == CLLocationPushServiceErrorDomain)
        #expect((error as NSError).code == 4)
    }

    @Test func beaconValuesAndEnums() {
        #expect(CLProximity.far.rawValue == 3)
        #expect(CLActivityType.maritime.rawValue == 6)
        #expect(__CLMonitoringState.unmonitored.rawValue == 3)
        let uuid = UUID()
        let constraint = CLBeaconIdentityConstraint(uuid: uuid)
        #expect(constraint.major == nil && constraint.minor == nil)
        #expect((constraint.copy() as? CLBeaconIdentityConstraint) == constraint)
        #expect(Set([constraint, CLBeaconIdentityConstraint(uuid: uuid)]).count == 1)
        #expect(CLLocationUpdate.LiveConfiguration.maritime.activityType == .maritime)
    }
}
