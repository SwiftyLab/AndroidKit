import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

/// A client that polls the manager's state and relies on the delegate defaults.
private final class PollingLocationDelegate: NSObject, CLLocationManagerDelegate {}

extension LocationManagerTests {
    @MainActor @Suite struct LocationServiceJourneyTests {
        @Test func significantChangesAndRegionMonitoringHaveIndependentLifetimes() async throws {
            try await withFakes { location, _, regions in
                location.permission = LocationPermission(access: .always, isPrecise: true)
                let manager = CLLocationManager()
                let delegate = PollingLocationDelegate()
                manager.delegate = delegate
                defer { withExtendedLifetime(delegate) {} }

                #expect(CLLocationManager.authorizationStatus() == .authorized)
                try await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Route")
                #expect(location.permissionRequests.isEmpty)
                manager.startMonitoringSignificantLocationChanges()
                manager.startMonitoringVisits()
                #expect(location.active?.quality == .low)
                #expect(location.active?.distanceFilter == 500)
                location.send(fix(10, 20))
                let point = try #require(manager.location)
                #expect(point.coordinate.latitude == 10)
                manager.allowDeferredLocationUpdates(untilTraveled: 100, timeout: 10)
                await drainMainQueue()
                manager.disallowDeferredLocationUpdates()

                let circle = CLCircularRegion(center: point.coordinate, radius: 100, identifier: "pier")
                #expect(manager.maximumRegionMonitoringDistance == regions.maximumRadius)
                manager.startMonitoring(for: circle)
                await drainMainQueue()
                #expect(manager.monitoredRegions.contains(circle))
                #expect(regions.monitored[circle.identifier]?.2 == 100)
                manager.stopMonitoringVisits()
                manager.stopMonitoringSignificantLocationChanges()
                #expect(location.active == nil)

                manager.requestState(for: circle)
                let request = try #require(location.oneShots.last)
                request.1(.success(fix(10, 20)))
                regions.onEvent?(.entered(identifier: circle.identifier))
                regions.onEvent?(.exited(identifier: circle.identifier))
                manager.requestLocation()
                #expect(location.oneShots.count == 2)
                location.oneShots.last?.1(.failure(.unavailable))
                await drainMainQueue()
                #expect(manager.location?.coordinate == point.coordinate)
                #expect(manager.monitoredRegions.contains(circle))
                manager.stopMonitoring(for: circle)
                #expect(regions.monitored.isEmpty && manager.monitoredRegions.isEmpty)
            }
        }

        @Test func headingAndVisitCopiesRetainTheSampleAtArrival() async throws {
            try await withFakes { _, _, _ in
                let manager = CLLocationManager()
                let delegate = PollingLocationDelegate()
                manager.delegate = delegate
                let date = Date(timeIntervalSince1970: 1_700_000_000)
                let point = CLLocationCoordinate2D(latitude: 51, longitude: -2)
                let heading = CLHeading(magneticHeading: 92, trueHeading: 90, headingAccuracy: 3,
                                        x: 2, y: 3, z: 4, timestamp: date)
                let visit = CLVisit(arrivalDate: date, departureDate: date.addingTimeInterval(240),
                                    coordinate: point, horizontalAccuracy: 6)
                let copy = try #require(heading.copy(with: nil) as? CLHeading)
                let stay = try #require(visit.copy(with: nil) as? CLVisit)
                #expect(!delegate.locationManagerShouldDisplayHeadingCalibration(manager))
                delegate.locationManager(manager, didUpdateHeading: copy)
                delegate.locationManagerDidPauseLocationUpdates(manager)
                delegate.locationManager(manager, didVisit: stay)
                delegate.locationManagerDidResumeLocationUpdates(manager)
                #expect(copy !== heading && stay !== visit)
                #expect(copy.trueHeading == 90 && copy.magneticHeading == 92 && copy.headingAccuracy == 3)
                #expect(copy.x == 2 && copy.y == 3 && copy.z == 4)
                #expect(stay.coordinate == point && stay.horizontalAccuracy == 6)
                #expect(stay.arrivalDate == copy.timestamp && stay.departureDate.timeIntervalSince(copy.timestamp) == 240)

                let floor = CLFloor(level: 2)
                let bytes = try NSKeyedArchiver.archivedData(withRootObject: NSNumber(value: floor.level),
                                                            requiringSecureCoding: false)
                let decoder = try NSKeyedUnarchiver(forReadingFrom: bytes)
                defer { decoder.finishDecoding() }
                #expect(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSNumber == 2)
                #expect(CLVisit(coder: decoder) == nil)
            }
        }

        @Test func beaconFiltersSurviveLegacyConversionWithoutRegisteringUnsupportedServices() async throws {
            try await withFakes { location, _, regions in
                location.permission = LocationPermission(access: .always, isPrecise: true)
                let id = UUID()
                let all = CLBeaconRegion(proximityUUID: id, identifier: "all")
                let section = CLBeaconRegion(proximityUUID: id, major: 7, identifier: "section")
                let entry = CLBeaconRegion(proximityUUID: id, major: 7, minor: 9, identifier: "entry")
                let current = CLBeaconRegion(uuid: id, major: 7, identifier: section.identifier)
                #expect(all.proximityUUID == id && all.major == nil && all.minor == nil)
                #expect(section.beaconIdentityConstraint == current.beaconIdentityConstraint)
                #expect(section.major == 7 && section.minor == nil)
                let constraint = entry.beaconIdentityConstraint
                let sample = CLBeacon(uuid: id, major: 7, minor: 9, proximity: .near, accuracy: 3,
                                      rssi: -48, timestamp: Date(timeIntervalSince1970: 1_700_000_000))
                let beacon = try #require(sample.copy(with: nil) as? CLBeacon)
                #expect(beacon !== sample && beacon.proximityUUID == constraint.uuid)
                #expect(beacon.major == entry.major && beacon.minor == entry.minor)
                #expect(beacon.proximity == .near && beacon.accuracy == 3)
                #expect(beacon.timestamp == sample.timestamp && beacon.rssi == -48)

                let manager = CLLocationManager()
                let delegate = PollingLocationDelegate()
                manager.delegate = delegate
                #expect(!CLLocationManager.isRangingAvailable())
                manager.startMonitoring(for: entry)
                manager.startRangingBeacons(satisfying: constraint)
                manager.startRangingBeacons(in: entry)
                await drainMainQueue()
                #expect(manager.rangedRegions.isEmpty && manager.rangedBeaconConstraints.isEmpty)
                #expect(manager.monitoredRegions.isEmpty && regions.monitored.isEmpty)
                delegate.locationManager(manager, didRange: [beacon], satisfying: constraint)
                delegate.locationManager(manager, didRangeBeacons: [beacon], in: entry)
                manager.stopRangingBeacons(satisfying: constraint)
                manager.stopRangingBeacons(in: entry)
                #expect(manager.rangedRegions.isEmpty && manager.rangedBeaconConstraints.isEmpty)
            }
        }
    }
}
