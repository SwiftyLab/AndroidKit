@testable import CoreLocation
import Foundation
import Testing
import UIKitPlatform

private final class EmptyAddressProvider: CLGeocoder {
    override func geocodeAddressString(_ addressString: String, completionHandler: @escaping CLGeocodeCompletionHandler) {
        completionHandler(nil, addressString.isEmpty ? CLError(.geocodeFoundNoResult) : nil)
    }
}

private final class ImportedPosition: CLLocation, @unchecked Sendable {
    override var sourceInformation: CLLocationSourceInformation? { nil }
}

extension LocationManagerTests {
    @MainActor @Suite struct LocationCopyAndSpeedTests {
        @Test func theAsyncBridgeAcceptsAnEmptyResultButPreservesAnExplicitError() async throws {
            let hits = try await EmptyAddressProvider().geocodeAddressString("Empty")
            #expect(hits.isEmpty)
            await #expect(throws: CLError.self) { try await EmptyAddressProvider().geocodeAddressString("") }
        }

        @Test func copyingAnImportedLocationSuppliesDefaultSourceInformation() throws {
            let fix = ImportedPosition(latitude: 10, longitude: -20)
            let snapshot = try #require(fix.copy() as? CLLocation)
            #expect(snapshot.sourceInformation?.isSimulatedBySoftware == false)
            #expect(snapshot.sourceInformation?.isProducedByAccessory == false)
            #expect(snapshot.distance(from: fix) == 0)
            #expect(fix.sourceInformation == nil)
        }

        @Test func reportedSpeedDistinguishesStationaryFixesAtTheSameCoordinate() {
            let origin = CLLocation(latitude: 45, longitude: 5)
            func fix(_ speed: Double) -> CLLocation {
                CLLocation(coordinate: origin.coordinate, altitude: 0, horizontalAccuracy: 4, verticalAccuracy: 1,
                           course: 12, speed: speed, timestamp: origin.timestamp)
            }
            #expect(LiveUpdateFeed.stayed(at: origin, fix(0.49)))
            #expect(!LiveUpdateFeed.stayed(at: origin, fix(0.5)))
        }

        @Test func diagnosticSnapshotsAndFirstStreamValueReflectTheSamePermission() async {
            await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .always, isPrecise: true)
                let hub = DiagnosticHub { _ in }
                await drainMainQueue()
                var iterator = hub.stream().makeAsyncIterator()
                let first = await iterator.next()
                #expect(first == hub.state)
                #expect(hub.state.status == .authorizedAlways)
                hub.invalidate()
                var ended = hub.stream().makeAsyncIterator()
                let value = await ended.next()
                #expect(value == nil)
            }
        }
    }
}
