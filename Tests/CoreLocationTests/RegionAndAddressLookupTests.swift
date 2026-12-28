@testable import CoreLocation
import Foundation
import Testing
import UIKitPlatform

extension LocationManagerTests {
    @MainActor @Suite struct RegionAndAddressLookupTests {
        @Test func restoringUnknownConditionKindsPreservesRecognizedBeaconsAndSkipsEmptyRows() async throws {
            try await withFakes { provider, _, regions in
                let name = UUID().uuidString
                let key = "AndroidKit.CLMonitor." + name
                defer { UserDefaults.standard.removeObject(forKey: key) }
                let uuid = UUID()
                let rows: [[String: Any]] = [
                    ["identifier": "empty", "state": 1],
                    ["identifier": "beacon", "beacon": ["uuid": uuid.uuidString], "state": 77],
                ]
                let data = try JSONSerialization.data(withJSONObject: rows)
                UserDefaults.standard.set(data, forKey: key)
                let monitor = await CLMonitor(name)
                let identifiers = await monitor.identifiers
                #expect(identifiers == ["beacon"])
                let record = await monitor.record(for: "beacon")
                let beacon = try #require(record?.condition as? CLMonitor.BeaconIdentityCondition)
                #expect(beacon.uuid == uuid && beacon.major == nil)
                #expect(record?.lastEvent.conditionUnsupported == true)
                #expect(record?.lastEvent.state == .unmonitored)
                await monitor.remove("beacon")
                #expect(provider.oneShots.isEmpty && regions.monitored.isEmpty)
            }
        }

        @Test func oversizedRegionReportsAnErrorEvenWhenAlreadyUnmonitored() async throws {
            try await withFakes { provider, _, regions in
                let name = UUID().uuidString
                defer { UserDefaults.standard.removeObject(forKey: "AndroidKit.CLMonitor." + name) }
                let monitor = await CLMonitor(name)
                var events = await monitor.events.makeAsyncIterator()
                let center = CLLocationCoordinate2D(latitude: 12, longitude: 42)
                let circle = CLMonitor.CircularGeographicCondition(center: center, radius: regions.maximumRadius + 1)
                await monitor.add(circle, identifier: "large", assuming: .unmonitored)
                let event = try await events.next()
                #expect(event?.identifier == "large" && event?.conditionUnsupported == true)
                #expect(event?.state == .unmonitored)
                #expect(regions.monitored.isEmpty && provider.oneShots.isEmpty)
                await monitor.remove("large")
            }
        }

        @Test func legacyAddressPartsTravelThroughTheGeocoderInPostalOrder() async throws {
            try await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                let record = GeocodedAddress(latitude: 4, longitude: 7, thoroughfare: "Quay", subThoroughfare: "17",
                                             locality: "Eastbank", postalCode: "54720")
                service.immediate = .success([record])
                let address: [AnyHashable: Any] = [
                    "SubThoroughfare": "17", "Thoroughfare": "Quay", "City": "Eastbank",
                    "SubLocality": "Port", "State": "Bay", "ZIP": "54720", "Country": "Lakes",
                ]
                let result: [CLPlacemark] = try await withCheckedThrowingContinuation { continuation in
                    geocoder.geocodeAddressDictionary(address) { places, error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: places ?? []) }
                    }
                }
                #expect(service.forward.first?.0 == "17 Quay, Port, Eastbank, Bay, 54720, Lakes")
                let match = try #require(result.first)
                #expect(match.location?.coordinate.latitude == 4)
                #expect(match.addressDictionary?["Street"] as? String == "17 Quay")
                #expect(match.locality == "Eastbank")
                #expect(!geocoder.isGeocoding)
            }
        }
    }
}
