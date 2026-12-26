import Contacts
import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

extension LocationManagerTests {
    /// Geocoding against a fake `GeocoderService`; nested so it runs serialized with the manager's tests.
    @Suite @MainActor struct GeocoderTests {
        let address = GeocodedAddress(latitude: 1, longitude: 2, name: "Somewhere", locality: "Town", countryCode: "XY")

        @Test func reverseGeocodesWithACompletion() async {
            await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                var result: ([CLPlacemark]?, (any Error)?)?
                geocoder.reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2), preferredLocale: Locale(identifier: "fr_FR")) {
                    result = ($0, $1)
                }
                #expect(geocoder.isGeocoding)
                #expect(service.reverse.count == 1 && service.reverse[0].0 == 1 && service.reverse[0].2 == "fr_FR")
                service.requests[0].completion(.success([address]))
                #expect(!geocoder.isGeocoding)
                #expect(result?.0?.first?.locality == "Town" && result?.1 == nil)
            }
        }

        @Test func asyncFormsReturnPlacemarksOrThrow() async throws {
            try await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                service.immediate = .success([address])
                let found = try await geocoder.reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2))
                #expect(found.map(\.name) == ["Somewhere"])
                service.immediate = .success([])
                await #expect(throws: CLError(.geocodeFoundNoResult)) { try await geocoder.geocodeAddressString("nowhere") }
                service.immediate = .failure(.network)
                do {
                    _ = try await geocoder.geocodeAddressString("x", in: nil)
                    Issue.record("expected an error")
                } catch CLError.network {
                } catch {
                    Issue.record("unexpected \(error)")
                }
            }
        }

        @Test func geocodedPlacemarksHaveAPostalAddress() async throws {
            try await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                service.immediate = .success([GeocodedAddress(
                    latitude: 1, longitude: 2, thoroughfare: "Main Street", subThoroughfare: "7", locality: "Town",
                    administrativeArea: "ST", postalCode: "12345", countryCode: "XY", countryName: "Exampleland")])
                let placemark = try #require(try await geocoder.reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2)).first)
                #expect(placemark.postalAddress?.street == "7 Main Street")
                #expect(placemark.postalAddress?.city == "Town")
                #expect(placemark.postalAddress?.state == "ST")
                #expect(placemark.postalAddress?.isoCountryCode == "XY")
            }
        }

        @Test func geocodingAPostalAddressSendsItAsOneLine() async throws {
            try await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                let address = CNMutablePostalAddress()
                address.street = "7 Main Street"
                address.city = "Town"
                address.state = "ST"
                address.postalCode = "12345"
                address.country = "Exampleland"
                var found: [CLPlacemark]?
                geocoder.geocodePostalAddress(address, preferredLocale: Locale(identifier: "en_GB")) { placemarks, _ in found = placemarks }
                #expect(service.forward.first?.0 == "7 Main Street, Town ST 12345, Exampleland")
                #expect(service.forward.first?.1 == nil)
                service.requests[0].completion(.success([self.address]))
                #expect(found?.first?.name == "Somewhere")
                service.immediate = .success([self.address])
                let again = try await geocoder.geocodePostalAddress(address)
                #expect(again.map(\.locality) == ["Town"])
            }
        }

        @Test func geocodingAnEmptyPostalAddressFindsNothing() async {
            await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                var failure: CLError?
                geocoder.geocodePostalAddress(CNPostalAddress()) { _, error in failure = error as? CLError }
                #expect(service.forward.isEmpty)
                #expect(failure?.code == .geocodeFoundNoResult)
                await #expect(throws: CLError.self) { try await geocoder.geocodePostalAddress(CNMutablePostalAddress()) }
            }
        }

        @Test func forwardGeocodingPassesTheRegionsBox() async {
            await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 11_132, identifier: "r")
                geocoder.geocodeAddressString("Main Street", in: region) { _, _ in }
                let bounds = service.forward.first?.1
                #expect(service.forward.first?.0 == "Main Street")
                #expect(bounds.map { abs($0.north - 0.1) < 0.001 && abs($0.west + 0.1) < 0.001 } == true)
                geocoder.geocodeAddressString("Elsewhere") { _, _ in }
                #expect(service.forward.last?.1 == nil)
            }
        }

        @Test func cancellingAndRestartingCancelTheEarlierRequest() async {
            await withFakes { _, service, _ in
                let geocoder = CLGeocoder()
                var codes: [Int] = []
                geocoder.reverseGeocodeLocation(CLLocation(latitude: 0, longitude: 0)) { _, error in codes.append((error as NSError?)?.code ?? -1) }
                geocoder.cancelGeocode()
                #expect(!geocoder.isGeocoding && service.requests[0].cancelled)
                geocoder.reverseGeocodeLocation(CLLocation(latitude: 0, longitude: 0)) { _, error in codes.append((error as NSError?)?.code ?? -1) }
                geocoder.geocodeAddressString("next") { _, error in codes.append((error as NSError?)?.code ?? 0) }
                #expect(service.requests[1].cancelled)
                service.requests[1].completion(.success([address]))  // Too late: ignored.
                service.requests[2].completion(.success([address]))
                await drainMainQueue()
                // The last request's success comes at once; the cancellations on the next turns of the main queue.
                #expect(codes == [0, CLError.geocodeCanceled.rawValue, CLError.geocodeCanceled.rawValue])
            }
        }

        @Test func withoutAGeocoderItFailsWithNetwork() async {
            await withFakes { _, service, _ in
                service.isAvailable = false
                let geocoder = CLGeocoder()
                var code: Int?
                geocoder.geocodeAddressString("anything") { _, error in code = (error as NSError?)?.code }
                await drainMainQueue()
                #expect(code == CLError.network.rawValue)
            }
        }

        /// Names each place by its rounded coordinate, without a service.
        final class GridGeocoder: CLGeocoder {
            override func reverseGeocodeLocation(_ location: CLLocation, completionHandler: @escaping CLGeocodeCompletionHandler) {
                let cell = "\(Int(location.coordinate.latitude.rounded()))/\(Int(location.coordinate.longitude.rounded()))"
                completionHandler([CLPlacemark(location: location, name: cell)], nil)
            }
        }

        @Test func aSubclassOverrideAlsoServesTheAsyncForm() async throws {
            LocationServicesOverride.geocoder = nil
            let found = try await GridGeocoder().reverseGeocodeLocation(CLLocation(latitude: 2.6, longitude: -7.2))
            #expect(found.first?.name == "3/-7")
        }
    }
}
