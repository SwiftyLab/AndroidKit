import CoreLocation
import Testing
import UIKitPlatform

private final class CachedAuthorizationManager: CLLocationManager {
    var useCache = true
    override var authorizationStatus: CLAuthorizationStatus {
        useCache ? .notDetermined : super.authorizationStatus
    }
}

extension LocationManagerTests {
    @MainActor @Suite struct ProviderLossAuthorizationTests {
        @Test func aLostProviderDoesNotBlockAuthorizationOnTheNextAttempt() async {
            let previous = LocationServicesOverride.location
            let platform = Platforms.current
            Platforms.current = HeadlessPlatform()
            LocationServicesOverride.location = nil
            defer {
                LocationServicesOverride.location = previous
                Platforms.current = platform
            }
            let manager = CachedAuthorizationManager()
            manager.requestWhenInUseAuthorization()
            await drainMainQueue()
            manager.useCache = false
            #expect(manager.authorizationStatus == .denied)
            let replacement = FakeLocation()
            LocationServicesOverride.location = replacement
            #expect(manager.authorizationStatus == .notDetermined)
            manager.requestWhenInUseAuthorization()
            await drainMainQueue()
            #expect(replacement.permissionRequests == [false])
            #expect(manager.authorizationStatus == .authorizedWhenInUse)
        }
    }
}
