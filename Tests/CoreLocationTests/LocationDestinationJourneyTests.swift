import Contacts
import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

/// Keep the address fields alongside the condition that can be handed back to a monitor.
private struct SavedDestination: Codable {
    let name: String
    let street: String
    let city: String
    let condition: CLMonitor.CircularGeographicCondition

    func placemark() -> CLPlacemark {
        let region = CLCircularRegion(center: condition.center, radius: condition.radius, identifier: name)
        let location = CLLocation(latitude: region.center.latitude, longitude: region.center.longitude)
        return CLPlacemark(location: location, name: name, thoroughfare: street, locality: city, region: region)
    }
}

extension LocationManagerTests {
    @MainActor @Suite struct LocationDestinationJourneyTests {
        @Test func geocodedDestinationSurvivesPersistenceAndLocalizedLookup() async throws {
            try await withFakes { _, service, _ in
                let place = GeocodedAddress(latitude: 12.5, longitude: -30.25, name: "Oak Hall", thoroughfare: "Lake Road",
                                             subThoroughfare: "8", locality: "Town", countryCode: "XY", countryName: "Example")
                service.immediate = .success([place])
                let geocoder = CLGeocoder()
                let locale = Locale(identifier: "en_GB")
                let fix = CLLocation(latitude: 12.5, longitude: -30.25)
                let reverse = try await geocoder.reverseGeocodeLocation(fix, preferredLocale: locale)
                let original = try #require(reverse.first)
                let postal = try #require(original.postalAddress)
                let circle = try #require(original.region as? CLCircularRegion)
                #expect(service.reverse.first?.2 == locale.identifier)
                #expect(circle.contains(fix.coordinate))
                                        let saved = SavedDestination(name: circle.identifier, street: postal.street, city: postal.city,
                                             condition: .init(center: circle.center, radius: circle.radius))
                let data = try JSONEncoder().encode(saved)
                let restored = try JSONDecoder().decode(SavedDestination.self, from: data).placemark()
                let copy = try #require(restored.copy(with: nil) as? CLPlacemark)
                let region = try #require(copy.region as? CLCircularRegion)
                #expect(copy.name == original.name)
                #expect(copy.postalAddress?.street == "8 Lake Road")
                #expect(copy.postalAddress?.city == postal.city)
                #expect(region.center == circle.center && region.radius == 100)
                #expect(!region.contains(CLLocationCoordinate2D(latitude: 12.51, longitude: -30.25)))
                let byName = try await geocoder.geocodeAddressString(saved.name, in: region, preferredLocale: locale)
                let byAddress = try await geocoder.geocodePostalAddress(postal, preferredLocale: locale)
                #expect(service.forward.count == 2)
                #expect(service.forward.first?.1 != nil)
                #expect(service.forward.last?.0.contains("8 Lake Road") == true)
                #expect(byAddress.first?.location?.coordinate == byName.first?.location?.coordinate)
                #expect(byName.first?.name == saved.name)
            }
        }

        @Test func monitoringARegionAtReducedAccuracyKeepsItsDiagnosticState() async throws {
            try await withFakes { location, _, regions in
                location.permission = LocationPermission(access: .always, isPrecise: false)
                let name = "destination-" + UUID().uuidString
                defer { UserDefaults.standard.removeObject(forKey: "AndroidKit.CLMonitor." + name) }
                let monitor = await CLMonitor(name)
                var events = await monitor.events.makeAsyncIterator()
                let center = CLLocationCoordinate2D(latitude: 2, longitude: 3)
                await monitor.add(CLMonitor.CircularGeographicCondition(center: center, radius: 250), identifier: "hall")
                await eventually { !location.oneShots.isEmpty }
                let request = try #require(location.oneShots.first)
                request.1(.success(stillFix(2, 3)))
                let first = try await events.next()
                let event = try #require(first)
                #expect(event.state == .satisfied)
                #expect(event.accuracyLimited)
                #expect(!event.authorizationDeniedGlobally && !event.authorizationRestricted)
                #expect(!event.insufficientlyInUse && !event.authorizationRequestInProgress)
                #expect(!event.conditionLimitExceeded && !event.persistenceUnavailable && !event.serviceSessionRequired)
                let record = await monitor.record(for: "hall")
                #expect(record?.lastEvent.date == event.date)
                #expect(record?.lastEvent.identifier == "hall")
                await monitor.remove("hall")
                await eventually { regions.monitored.isEmpty }
                #expect(regions.monitored.isEmpty)
            }
        }

        @Test func liveUpdatesDistinguishApproximateFixesFromUnavailableServices() async throws {
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
                var stream = CLLocationUpdate.liveUpdates().makeAsyncIterator()
                location.send(stillFix(5, 6))
                let initial = try await stream.next()
                let update = try #require(initial)
                #expect(update.accuracyLimited && !update.isStationary)
                #expect(!update.authorizationDeniedGlobally && !update.authorizationRestricted)
                #expect(!update.serviceSessionRequired && !update.insufficientlyInUse)
                location.send(stillFix(5, 6, at: 1_700_000_005))
                let next = try await stream.next()
                #expect(next?.isStationary == true)
            }
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                location.isLocationEnabled = false
                let service = CLServiceSession(authorization: .none)
                let background = CLBackgroundActivitySession()
                defer {
                    service.invalidate()
                    background.invalidate()
                }
                var foregroundReports = service.diagnostics.makeAsyncIterator()
                var backgroundReports = background.diagnostics.makeAsyncIterator()
                let a = try await foregroundReports.next()
                let b = try await backgroundReports.next()
                let foreground = try #require(a)
                let inactive = try #require(b)
                #expect(foreground.authorizationDeniedGlobally && inactive.authorizationDeniedGlobally)
                #expect(!foreground.authorizationRestricted && !inactive.authorizationRestricted)
                #expect(!foreground.insufficientlyInUse && !inactive.insufficientlyInUse)
                #expect(!foreground.serviceSessionRequired && !inactive.serviceSessionRequired)
                #expect(!foreground.alwaysAuthorizationDenied && !inactive.authorizationRequestInProgress)
            }
        }

        @Test func regionErrorsRetainTheAlternateRegionWhenBridged() {
            let center = CLLocationCoordinate2D(latitude: 20, longitude: 40)
            let fallback = CLCircularRegion(center: center, radius: 80, identifier: "entrance")
            let codes = [
                CLError.locationUnknown, CLError.denied, CLError.network, CLError.headingFailure,
                CLError.regionMonitoringDenied, CLError.regionMonitoringFailure, CLError.regionMonitoringSetupDelayed,
                CLError.regionMonitoringResponseDelayed, CLError.geocodeFoundNoResult, CLError.geocodeFoundPartialResult,
                CLError.geocodeCanceled, CLError.deferredFailed, CLError.deferredNotUpdatingLocation, CLError.deferredAccuracyTooLow,
                CLError.deferredDistanceFiltered, CLError.deferredCanceled, CLError.rangingUnavailable, CLError.rangingFailure,
                CLError.promptDeclined, CLError.historicalLocationError
            ]
            let errors = codes.map { CLError($0, userInfo: [kCLErrorUserInfoAlternateRegionKey: fallback]) }
            #expect(Set(errors + errors).count == codes.count)
            for original in errors {
                let bridged = original as NSError
                #expect(bridged.domain == kCLErrorDomain)
                let restored = CLError(_nsError: bridged)
                #expect(restored == original)
                #expect(restored.alternateRegion === fallback)
            }
            typealias Failure = CLLocationPushServiceError
            let push = [Failure.unknown, Failure.missingPushExtension, Failure.missingPushServerEnvironment,
                        Failure.missingEntitlement, Failure.unsupportedPlatform].map { Failure($0) }
            #expect(Set(push + push).count == 5)
            #expect(push.allSatisfy { ($0 as NSError).domain == CLLocationPushServiceErrorDomain })
        }
    }
}
