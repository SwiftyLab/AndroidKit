import Testing
import UIKitPlatform
@testable import CoreLocation

extension LocationManagerTests {
    @MainActor @Suite struct PermissionAdditionalServiceTests {
        @Test func coldBackgroundReadsUseTheLastMainThreadSnapshot() async {
            let snapshot = CLLocationManager.Snapshot.read { $0 }
            defer { CLLocationManager.Snapshot.write { $0 = snapshot } }
            await withFakes { location, _, _ in
                CLLocationManager.Snapshot.write { $0.enabled = nil }
                let first = await Task.detached { CLLocationManager.locationServicesEnabled() }.value
                #expect(!first)
                #expect(CLLocationManager.locationServicesEnabled())
                location.isLocationEnabled = false
                let cached = await Task.detached { CLLocationManager.locationServicesEnabled() }.value
                #expect(cached)
                #expect(!CLLocationManager.locationServicesEnabled())
            }
        }

        @Test func missingRegionBackendLeavesForegroundFixesAvailable() async {
            await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                let platform = Platforms.current
                Platforms.current = HeadlessPlatform()
                LocationServicesOverride.regionMonitoring = nil
                defer { Platforms.current = platform }
                let manager = CLLocationManager()
                #expect(!CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self))
                #expect(manager.maximumRegionMonitoringDistance == -1)
                manager.startUpdatingLocation()
                #expect(location.active != nil)
                manager.stopUpdatingLocation()
                #expect(location.active == nil)
            }
        }

        @Test func alwaysSessionReportsAnUnsuccessfulUpgradeFromWhenInUse() async throws {
            let previous = CLLocationManager.askedForAlways
            defer { CLLocationManager.askedForAlways = previous }
            try await withFakes { location, _, _ in
                location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
                let session = CLServiceSession(authorization: .always)
                defer { session.invalidate() }
                await drainMainQueue()
                var updates = session.diagnostics.makeAsyncIterator()
                let first = try await updates.next()
                let diagnostic = try #require(first)
                #expect(diagnostic.alwaysAuthorizationDenied)
                #expect(!diagnostic.authorizationDenied && !diagnostic.authorizationRequestInProgress)
                #expect(location.permissionRequests == [true])
            }
        }

        @Test func pendingPermissionAndGrantedFixArriveOnTheSameLiveStream() async throws {
            try await withFakes { location, _, _ in
                location.grant = nil
                var stream = CLLocationUpdate.liveUpdates().makeAsyncIterator()
                let pending = try await stream.next()
                #expect(pending?.authorizationRequestInProgress == true && pending?.location == nil)
                location.answer(LocationPermission(access: .whileInUse, isPrecise: true))
                await drainMainQueue()
                _ = try #require(location.active)
                location.send(stillFix(30, 50))
                let update = try await stream.next()
                #expect(update?.location?.coordinate.longitude == 50)
                #expect(update?.authorizationRequestInProgress == false)
            }
        }
    }
}
