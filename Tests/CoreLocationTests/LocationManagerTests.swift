import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

/// The manager's state machine against a fake backend. Serialized: the backend is process-wide.
@Suite(.serialized, .sharedState) @MainActor struct LocationManagerTests {
    @Test func withoutABackendLocationIsDenied() async {
        LocationServicesOverride.location = nil
        let manager = CLLocationManager(), delegate = RecordingDelegate()
        manager.delegate = delegate
        #expect(manager.authorizationStatus == .denied)
        #expect(!CLLocationManager.locationServicesEnabled())
        manager.startUpdatingLocation()
        await drainMainQueue()
        #expect(delegate.events == [.authorization(.denied), .legacyAuthorization(.denied), .error(CLError.denied.rawValue)])
    }

    @Test func announcesAuthorizationOnceAfterTheDelegateIsSet() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            #expect(delegate.events.isEmpty)
            await drainMainQueue()
            #expect(delegate.events == [.authorization(.authorizedWhenInUse), .legacyAuthorization(.authorizedWhenInUse)])
            #expect(manager.accuracyAuthorization == .reducedAccuracy)
            manager.delegate = delegate
            await drainMainQueue()
            #expect(delegate.events.count == 2)
        }
    }

    @Test func requestingWhenInUseAsksOnceAndReportsTheChange() async {
        await withFakes { location, _, _ in
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            await drainMainQueue()
            delegate.clear()
            manager.requestWhenInUseAuthorization()
            await drainMainQueue()
            #expect(location.permissionRequests == [false])
            #expect(manager.authorizationStatus == .authorizedWhenInUse)
            #expect(delegate.events == [.authorization(.authorizedWhenInUse), .legacyAuthorization(.authorizedWhenInUse)])
            // Decided: asking again does nothing.
            manager.requestWhenInUseAuthorization()
            await drainMainQueue()
            #expect(location.permissionRequests == [false])
        }
    }

    @Test func requestingAlwaysUpgradesOnce() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            location.grant = LocationPermission(access: .always, isPrecise: true)
            let manager = CLLocationManager()
            manager.requestAlwaysAuthorization()
            await drainMainQueue()
            #expect(location.permissionRequests == [true])
            #expect(manager.authorizationStatus == .authorizedAlways)
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            manager.requestAlwaysAuthorization()
            #expect(location.permissionRequests == [true])
        }
    }

    @Test func updatesWaitForAuthorizationThenReportLocations() async {
        await withFakes { location, _, _ in
            location.grant = nil
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            manager.requestWhenInUseAuthorization()
            manager.startUpdatingLocation()
            await drainMainQueue()
            #expect(location.started.isEmpty)
            delegate.clear()
            location.answer(LocationPermission(access: .whileInUse, isPrecise: true))
            await drainMainQueue()
            #expect(delegate.events == [.authorization(.authorizedWhenInUse), .legacyAuthorization(.authorizedWhenInUse)])
            #expect(location.active?.quality == .balanced)
            location.send(fix(1, 2), fix(1.5, 2))
            #expect(delegate.events.last == .locations(["1.0,2.0", "1.5,2.0"]))
            #expect(manager.location?.coordinate.latitude == 1.5)
            #expect(manager.location?.speed == 1.5 && manager.location?.altitude == 12)
            manager.stopUpdatingLocation()
            #expect(location.active == nil)
        }
    }

    @Test func theDistanceFilterDropsSmallMoves() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            manager.distanceFilter = 1000
            manager.startUpdatingLocation()
            #expect(location.active?.distanceFilter == 1000)
            #expect(location.active?.quality == .high)
            location.send(fix(0, 0))
            location.send(fix(0, 0.001))  // About 111 m.
            location.send(fix(0, 0.02))   // About 2.2 km.
            #expect(delegate.events.filter { if case .locations = $0 { return true }; return false }
                == [.locations(["0.0,0.0"]), .locations(["0.0,0.02"])])
        }
    }

    @Test func changingTheAccuracyRestartsUpdates() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager()
            manager.startUpdatingLocation()
            let first = location.active
            manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
            #expect(first?.stopped == true)
            #expect(location.active?.quality == .low)
            #expect(location.started.count == 2)
        }
    }

    @Test func aDelegateCanStopFromItsCallback() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .always, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            delegate.onLocations = { $0.stopUpdatingLocation() }
            manager.delegate = delegate
            manager.startUpdatingLocation()
            let updates = location.active
            updates?.onLocation([fix(4, 4)])
            #expect(updates?.stopped == true)
        }
    }

    @Test func denialWhileUpdatingFailsWithDenied() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            await drainMainQueue()
            manager.startUpdatingLocation()
            let updates = location.active
            delegate.clear()
            location.permission = LocationPermission(access: .denied, isPrecise: false)
            NotificationCenter.default.post(name: Notification.Name("UIApplicationDidBecomeActiveNotification"), object: nil)
            #expect(updates?.stopped == true)
            #expect(delegate.events == [.authorization(.denied), .legacyAuthorization(.denied), .error(CLError.denied.rawValue)])
        }
    }

    @Test func providerErrorsReachTheDelegate() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            manager.startUpdatingLocation()
            location.active?.onError(.unavailable)
            #expect(delegate.events.last == .error(CLError.locationUnknown.rawValue))
            #expect(location.active != nil)
            location.refusesUpdates = true
            manager.stopUpdatingLocation()
            manager.startUpdatingLocation()
            await drainMainQueue()
            #expect(delegate.events.last == .error(CLError.locationUnknown.rawValue))
        }
    }

    @Test func requestLocationReportsOneFixOrAnError() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            await drainMainQueue()
            delegate.clear()
            manager.requestLocation()
            #expect(location.oneShots.count == 1)
            location.oneShots[0].1(.success(fix(7, 8)))
            location.oneShots[0].1(.success(fix(9, 9)))  // A second answer is ignored.
            #expect(delegate.events == [.locations(["7.0,8.0"])])
            manager.requestLocation()
            location.oneShots[1].1(.failure(.unavailable))
            #expect(delegate.events.last == .error(CLError.locationUnknown.rawValue))
            // Stopping cancels one in flight.
            manager.requestLocation()
            manager.stopUpdatingLocation()
            location.oneShots[2].1(.success(fix(1, 1)))
            #expect(delegate.events.count == 2)
        }
    }

    @Test func aNewManagerKnowsTheLastLocationAnotherReceived() async {
        await withFakes { location, _, _ in
            CLLocationManager._lastLocation = nil
            defer { CLLocationManager._lastLocation = nil }
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let first = CLLocationManager()
            #expect(first.location == nil)
            first.requestLocation()
            location.oneShots[0].1(.success(fix(7, 8)))
            // As on iOS, where the system keeps the last fix: a manager made later has it at once.
            let second = CLLocationManager()
            #expect(second.location?.coordinate.latitude == 7)
            #expect(second.location?.coordinate.longitude == 8)
        }
    }

    @Test func otherThreadsReadTheStatusLastReadOnTheMainThread() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
            let manager = CLLocationManager()
            location.permission = LocationPermission(access: .always, isPrecise: true)
            location.isLocationEnabled = false
            // The main thread waits without suspending, so no other suite's main-actor work can read (and so
            // refresh) the status in between.
            nonisolated(unsafe) var offMain: (CLAuthorizationStatus, CLAccuracyAuthorization, Bool)?
            let done = DispatchSemaphore(value: 0)
            Thread {
                offMain = (manager.authorizationStatus, manager.accuracyAuthorization, CLLocationManager.locationServicesEnabled())
                done.signal()
            }.start()
            #expect(done.wait(timeout: .now() + 10) == .success)
            #expect(offMain.map { $0 == (.authorizedWhenInUse, .reducedAccuracy, true) } == true)
            #expect(manager.authorizationStatus == .authorizedAlways)
            #expect(manager.accuracyAuthorization == .fullAccuracy)
            #expect(!CLLocationManager.locationServicesEnabled())
        }
    }

    final class StubbedManager: CLLocationManager {
        var stubbed: CLAuthorizationStatus = .restricted
        override var authorizationStatus: CLAuthorizationStatus { stubbed }
    }

    @Test func subclassesCanOverrideTheStatus() async {
        await withFakes { location, _, _ in
            let manager = StubbedManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            manager.startUpdatingLocation()
            await drainMainQueue()
            #expect(location.started.isEmpty)
            #expect(delegate.events.contains(.authorization(.restricted)))
            #expect(delegate.events.last == .error(CLError.denied.rawValue))
        }
    }

    @Test func regionMonitoring() async {
        await withFakes { location, _, regions in
            location.permission = LocationPermission(access: .always, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            await drainMainQueue()
            delegate.clear()
            #expect(CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self))
            #expect(!CLLocationManager.isMonitoringAvailable(for: CLRegion.self))
            let home = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 1, longitude: 1), radius: 200, identifier: "home")
            home.notifyOnExit = false
            manager.startMonitoring(for: home)
            await drainMainQueue()
            #expect(delegate.events == [.started("home")])
            #expect(regions.monitored["home"]?.2 == 200)
            #expect(manager.monitoredRegions.map(\.identifier) == ["home"])
            // Every manager sees the app's regions.
            #expect(CLLocationManager().monitoredRegions.count == 1)
            delegate.clear()
            regions.onEvent?(.entered(identifier: "home"))
            regions.onEvent?(.exited(identifier: "home"))
            #expect(delegate.events == [.state("home", .inside), .enter("home"), .state("home", .outside)])
            manager.stopMonitoring(for: home)
            #expect(regions.monitored.isEmpty && manager.monitoredRegions.isEmpty)
            delegate.clear()
            manager.startMonitoring(for: CLCircularRegion(center: home.center, radius: 50_000, identifier: "huge"))
            manager.startMonitoring(for: CLRegion())
            await drainMainQueue()
            #expect(delegate.events.map { if case .monitoringFailed(_, let code) = $0 { return code }; return -1 }
                == [CLError.regionMonitoringFailure.rawValue, CLError.regionMonitoringFailure.rawValue])
        }
    }

    @Test func regionMonitoringNeedsAuthorization() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .denied, isPrecise: false)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            manager.startMonitoring(for: CLCircularRegion(center: CLLocationCoordinate2D(), radius: 10, identifier: "r"))
            await drainMainQueue()
            #expect(delegate.events.last == .monitoringFailed("r", CLError.regionMonitoringDenied.rawValue))
        }
    }

    @Test func requestStateComparesAFreshFix() async {
        await withFakes { location, _, _ in
            location.permission = LocationPermission(access: .whileInUse, isPrecise: true)
            let manager = CLLocationManager(), delegate = RecordingDelegate()
            manager.delegate = delegate
            await drainMainQueue()
            delegate.clear()
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 500, identifier: "z")
            manager.requestState(for: region)
            location.oneShots[0].1(.success(fix(0, 0.001)))
            manager.requestState(for: region)
            location.oneShots[1].1(.success(fix(0, 1)))
            #expect(delegate.events == [.state("z", .inside), .state("z", .outside)])
        }
    }
}
