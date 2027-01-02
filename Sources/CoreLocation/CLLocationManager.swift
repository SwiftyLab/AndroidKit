import Foundation
import UIKitPlatform

/// What a location manager reports. Every method has a default that does nothing, so a delegate implements only
/// the ones it wants. They're called on the main thread.
public protocol CLLocationManagerDelegate: NSObjectProtocol {
    /// The app's authorization or accuracy changed. Also called once, soon after the delegate is first set.
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager)
    /// The older form of `locationManagerDidChangeAuthorization(_:)`, called with it.
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus)
    /// New locations, oldest first.
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation])
    /// A `CLError`: `.locationUnknown` (keeps trying), `.denied` (updates stop) or `.network`.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error)
    /// A new heading, after `startUpdatingHeading()`: when it turned by at least `headingFilter` degrees.
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading)
    /// The magnetometer says it wants calibrating. Asked once each time it starts to; Android has no calibration
    /// screen to show, so the answer changes nothing.
    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool
    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion)
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion)
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion)
    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: any Error)
    func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion)
    func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager)
    func locationManagerDidResumeLocationUpdates(_ manager: CLLocationManager)
    func locationManager(_ manager: CLLocationManager, didFinishDeferredUpdatesWithError error: (any Error)?)
    /// Beacons ranged for a constraint. Never called on Android: there's no beacon ranging.
    func locationManager(_ manager: CLLocationManager, didRange beacons: [CLBeacon], satisfying beaconConstraint: CLBeaconIdentityConstraint)
    /// Ranging a constraint failed: on Android always `CLError.rangingUnavailable`.
    func locationManager(_ manager: CLLocationManager, didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint, error: any Error)
    /// The older form of `locationManager(_:didRange:satisfying:)`.
    func locationManager(_ manager: CLLocationManager, didRangeBeacons beacons: [CLBeacon], in region: CLBeaconRegion)
    /// The older form of `locationManager(_:didFailRangingFor:error:)`, called with it.
    func locationManager(_ manager: CLLocationManager, rangingBeaconsDidFailFor region: CLBeaconRegion, withError error: any Error)
    /// A visit began or ended. Never called on Android: there's no visit monitoring.
    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit)
}

extension CLLocationManagerDelegate {
    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {}
    public func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {}
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    public func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
    public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {}
    public func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { false }
    public func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {}
    public func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {}
    public func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {}
    public func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: any Error) {}
    public func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) {}
    public func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {}
    public func locationManagerDidResumeLocationUpdates(_ manager: CLLocationManager) {}
    public func locationManager(_ manager: CLLocationManager, didFinishDeferredUpdatesWithError error: (any Error)?) {}
    public func locationManager(_ manager: CLLocationManager, didRange beacons: [CLBeacon], satisfying beaconConstraint: CLBeaconIdentityConstraint) {}
    public func locationManager(_ manager: CLLocationManager, didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint, error: any Error) {}
    public func locationManager(_ manager: CLLocationManager, didRangeBeacons beacons: [CLBeacon], in region: CLBeaconRegion) {}
    public func locationManager(_ manager: CLLocationManager, rangingBeaconsDidFailFor region: CLBeaconRegion, withError error: any Error) {}
    public func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {}
}

/// Authorization, location updates and region monitoring.
///
/// On Android it asks for the location runtime permissions and runs on `android.location.LocationManager`
/// (AndroidJNIServices' `JNILocation`); `LocationServicesOverride` in UIKitPlatform swaps the backend. Use it on the
/// main thread, where the delegate is called too; `authorizationStatus`, `accuracyAuthorization` and
/// `locationServicesEnabled()` may also be read from other threads.
open class CLLocationManager: NSObject {
    open weak var delegate: (any CLLocationManagerDelegate)? {
        didSet {
            guard delegate != nil, !announcedAuthorization else { return }
            announcedAuthorization = true
            later { [weak self] in self?.authorizationMayHaveChanged(announce: true) }
        }
    }

    /// The accuracy to aim for, which picks Android's providers: GPS below 100 m, Wi-Fi and cell towers below 1 km,
    /// coarse location above.
    open var desiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyBest {
        didSet { if oldValue != desiredAccuracy { restartUpdates() } }
    }

    /// How far, in meters, the device moves before a new location is reported; `kCLDistanceFilterNone` for every one.
    open var distanceFilter: CLLocationDistance = kCLDistanceFilterNone {
        didSet { if oldValue != distanceFilter { restartUpdates() } }
    }

    /// Recorded only: Android has no such hint.
    open var activityType: CLActivityType = .other
    /// Recorded only: Android never pauses updates on its own.
    open var pausesLocationUpdatesAutomatically = true
    /// Recorded only: Android keeps updating in the background with `ACCESS_BACKGROUND_LOCATION`.
    open var allowsBackgroundLocationUpdates = false
    open var showsBackgroundLocationIndicator = false
    /// How many degrees the heading turns before a new one is reported; `kCLHeadingFilterNone` (or 0) for every one.
    open var headingFilter: CLLocationDegrees = 1
    /// Which edge of the device the heading is for: the top in portrait (and face up, face down or unknown), the
    /// bottom upside down, and in landscape the edge that's then on top.
    open var headingOrientation: CLDeviceOrientation = .portrait {
        didSet { if oldValue != headingOrientation { restartHeading() } }
    }
    /// Recorded only: headings are always measured against the Earth's poles.
    open var headingBody: (any CLBodyIdentifiable)?

    /// The most recent location the manager reported, else the latest any manager in the app received.
    open private(set) var location: CLLocation? {
        get { _location ?? Self._lastLocation }
        set {
            _location = newValue
            if let newValue { Self._lastLocation = newValue }
        }
    }
    private var _location: CLLocation?
    /// The latest location any manager in the app received: as on iOS, where the system keeps the last fix, a
    /// new manager's `location` has it before its own updates start.
    nonisolated(unsafe) static var _lastLocation: CLLocation?
    /// The heading last reported to the delegate; nil before the first.
    open private(set) var heading: CLHeading?

    /// Read off the main thread, it's the value last read on it (a manager reads it as it's made, and again when
    /// the app comes back to the foreground or a request is answered).
    open var authorizationStatus: CLAuthorizationStatus { Self.authorization().status }

    open var accuracyAuthorization: CLAccuracyAuthorization {
        let authorization = Self.authorization()
        guard authorization.status.isAuthorized else { return .fullAccuracy }
        return authorization.isPrecise ? .fullAccuracy : .reducedAccuracy
    }

    /// The largest circle region monitoring takes, in meters; -1 without region monitoring.
    open var maximumRegionMonitoringDistance: CLLocationDistance {
        LocationServicesOverride.currentRegionMonitoring?.maximumRadius ?? -1
    }

    /// The regions monitored for the app, by any manager.
    open var monitoredRegions: Set<CLRegion> { Set(RegionRegistry.regions.values) }
    /// Always empty: there's no beacon ranging.
    open var rangedRegions: Set<CLRegion> { [] }
    /// Always empty: there's no beacon ranging.
    open var rangedBeaconConstraints: Set<CLBeaconIdentityConstraint> { [] }

    /// Whether a widget may use location: on Android widgets run in the app's process, so it's whether the app may.
    open var isAuthorizedForWidgetUpdates: Bool { authorizationStatus.isAuthorized }

    private var announcedAuthorization = false
    /// The status last reported to the delegate.
    private var reportedStatus: CLAuthorizationStatus = .notDetermined
    private var reportedAccuracy: CLAccuracyAuthorization = .fullAccuracy
    /// A permission request this manager made hasn't been answered.
    private(set) var requestingAuthorization = false
    /// Called when a permission request this manager made is answered, for the session types' diagnostics.
    var _onRequestEnded: (() -> Void)?
    /// `startUpdatingLocation` was called and `stopUpdatingLocation` hasn't been.
    private var wantsUpdates = false
    private var wantsSignificantChanges = false
    private var updates: (any LocationUpdates)?
    private var significantUpdates: (any LocationUpdates)?
    /// `requestLocation` was called and hasn't answered.
    private var wantsOneLocation = false
    private var oneLocationGeneration = 0
    private var activeObserver: NSObjectProtocol?
    /// `startUpdatingHeading` was called and `stopUpdatingHeading` hasn't been.
    private var wantsHeading = false
    private var headingUpdates: (any LocationUpdates)?
    /// The magnetometer asked for calibration and the delegate was told.
    private var askedToCalibrate = false
    /// The declination last worked out, and where.
    private var declination: (latitude: Double, longitude: Double, degrees: Double)?
    /// A fix asked for to work out true headings with, when none was known.
    private var headingFix: CLLocation?
    private var requestedHeadingFix = false

    public override init() {
        super.init()
        reportedStatus = authorizationStatus
        reportedAccuracy = accuracyAuthorization
        _ = Self.locationServicesEnabled() // Kept for reads off the main thread.
        // UIKit posts it as the app comes back to the foreground, maybe from changing the permission in Settings.
        activeObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("UIApplicationDidBecomeActiveNotification"), object: nil, queue: nil
        ) { [weak self] _ in
            self?.authorizationMayHaveChanged(announce: false)
        }
        RegionRegistry.add(self)
    }

    deinit {
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
        updates?.stop()
        significantUpdates?.stop()
        headingUpdates?.stop()
    }

    // MARK: Availability

    /// Whether location is on for the device. Off the main thread it's the value last read on it.
    open class func locationServicesEnabled() -> Bool {
        guard MainThread.isCurrent else { return Snapshot.read { $0.enabled } ?? false }
        let enabled = service?.isLocationEnabled ?? false
        Snapshot.write { $0.enabled = enabled }
        return enabled
    }

    @available(*, deprecated, message: "Use the authorizationStatus property")
    open class func authorizationStatus() -> CLAuthorizationStatus { authorization().status }

    /// Whether the device has a compass: a magnetometer, with a rotation vector sensor or an accelerometer.
    open class func headingAvailable() -> Bool { headingService?.isAvailable ?? false }
    open class func significantLocationChangeMonitoringAvailable() -> Bool { service != nil }
    open class func isRangingAvailable() -> Bool { false }

    /// True for `CLCircularRegion` when the platform has region monitoring.
    open class func isMonitoringAvailable(for regionClass: AnyClass) -> Bool {
        regionClass is CLCircularRegion.Type && LocationServicesOverride.currentRegionMonitoring != nil
    }

    // MARK: Authorization

    /// Asks for location while the app is in use (fine and coarse location), when it hasn't been decided yet.
    open func requestWhenInUseAuthorization() {
        guard authorizationStatus == .notDetermined else { return }
        requestAuthorization(background: false)
    }

    /// Asks for location in the background too. On Android 11 and later the system sends the user to Settings for
    /// that, and only after location while in use is allowed, so call it again after `.authorizedWhenInUse`.
    open func requestAlwaysAuthorization() {
        let status = authorizationStatus
        guard status == .notDetermined || status == .authorizedWhenInUse, !Self.askedForAlways else { return }
        if status == .authorizedWhenInUse { Self.askedForAlways = true }
        requestAuthorization(background: true)
    }

    /// Asks to upgrade approximate location to precise location. The completion gets the error if it can't ask.
    open func requestTemporaryFullAccuracyAuthorization(withPurposeKey purposeKey: String,
                                                        completion: (((any Error)?) -> Void)? = nil) {
        guard authorizationStatus.isAuthorized, Self.service != nil else {
            later { completion?(CLError(.denied)) }
            return
        }
        guard accuracyAuthorization == .reducedAccuracy else {
            later { completion?(nil) }
            return
        }
        requestAuthorization(background: false) { completion?(nil) }
    }

    open func requestTemporaryFullAccuracyAuthorization(withPurposeKey purposeKey: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            requestTemporaryFullAccuracyAuthorization(withPurposeKey: purposeKey) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private func requestAuthorization(background: Bool, then done: (() -> Void)? = nil) {
        guard let service = Self.service else {
            later { done?() }
            return
        }
        guard !requestingAuthorization else {
            // The request in flight decides; its answer reaches the delegate.
            later { done?() }
            return
        }
        requestingAuthorization = true
        service.requestPermission(background: background) { [weak self] _ in
            self?.requestingAuthorization = false
            self?.authorizationMayHaveChanged(announce: false)
            self?._onRequestEnded?()
            done?()
        }
    }

    /// Tells the delegate when the status or accuracy differs from what it was last told (always when `announce`),
    /// then starts or stops what waits on it.
    func authorizationMayHaveChanged(announce: Bool) {
        let status = authorizationStatus, accuracy = accuracyAuthorization
        _ = Self.locationServicesEnabled()
        let changed = status != reportedStatus || accuracy != reportedAccuracy
        reportedStatus = status
        reportedAccuracy = accuracy
        if changed || announce {
            delegate?.locationManagerDidChangeAuthorization(self)
            delegate?.locationManager(self, didChangeAuthorization: status)
        }
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            if wantsUpdates && updates == nil { startUpdates() }
            if wantsSignificantChanges && significantUpdates == nil { startSignificantUpdates() }
            if wantsOneLocation { fetchOneLocation() }
        case .denied, .restricted:
            let waiting = wantsUpdates || wantsSignificantChanges || wantsOneLocation
            stopEverything()
            if waiting && changed { delegate?.locationManager(self, didFailWithError: CLError(.denied)) }
        case .notDetermined:
            break
        }
    }

    // MARK: Location updates

    /// Starts reporting locations to `locationManager(_:didUpdateLocations:)`. While authorization isn't decided it
    /// waits for it; when it's denied the delegate gets `CLError.denied`.
    open func startUpdatingLocation() {
        wantsUpdates = true
        switch authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            if updates == nil { startUpdates() }
        case .denied, .restricted:
            wantsUpdates = false
            later { [weak self] in
                guard let self else { return }
                self.delegate?.locationManager(self, didFailWithError: CLError(.denied))
            }
        case .notDetermined:
            break
        }
    }

    /// Stops location updates, and a `requestLocation()` still waiting.
    open func stopUpdatingLocation() {
        wantsUpdates = false
        updates?.stop()
        updates = nil
        wantsOneLocation = false
        oneLocationGeneration += 1
    }

    /// Reports one location, the current one, then stops; or `didFailWithError` if it can't get one.
    open func requestLocation() {
        switch authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            wantsOneLocation = true
            fetchOneLocation()
        case .denied, .restricted:
            later { [weak self] in
                guard let self else { return }
                self.delegate?.locationManager(self, didFailWithError: CLError(.denied))
            }
        case .notDetermined:
            wantsOneLocation = true
        }
    }

    /// Updates for moves of about 500 m, on the low-power providers.
    open func startMonitoringSignificantLocationChanges() {
        wantsSignificantChanges = true
        if authorizationStatus.isAuthorized && significantUpdates == nil { startSignificantUpdates() }
    }

    open func stopMonitoringSignificantLocationChanges() {
        wantsSignificantChanges = false
        significantUpdates?.stop()
        significantUpdates = nil
    }

    /// Records only: Android has no visit detection here, so `didVisit` is never called.
    open func startMonitoringVisits() {}
    open func stopMonitoringVisits() {}

    // MARK: Headings

    /// Starts reporting headings to `locationManager(_:didUpdateHeading:)`, from the compass sensors; without them
    /// (`headingAvailable()` false) nothing is reported. Like iOS, it needs no authorization; the true heading does, as it needs to know where the device is: it's negative until a
    /// location is known (one is asked for, at low accuracy, when the app may have it).
    open func startUpdatingHeading() {
        wantsHeading = true
        if headingUpdates == nil { startHeading() }
    }

    open func stopUpdatingHeading() {
        wantsHeading = false
        headingUpdates?.stop()
        headingUpdates = nil
        askedToCalibrate = false
    }

    /// Does nothing: Android has no calibration screen to dismiss.
    open func dismissHeadingCalibrationDisplay() {}

    private func startHeading() {
        guard let service = Self.headingService,
              let started = service.startUpdates(axis: Self.axis(for: headingOrientation), onSample: { [weak self] sample in
                  self?.received(sample)
              })
        else {
            // As on an iOS device without a compass, nothing is reported.
            wantsHeading = false
            return
        }
        headingUpdates = started
    }

    private func restartHeading() {
        guard headingUpdates != nil else { return }
        headingUpdates?.stop()
        headingUpdates = nil
        startHeading()
    }

    static func axis(for orientation: CLDeviceOrientation) -> HeadingAxis {
        switch orientation {
        case .portraitUpsideDown: return .bottom
        // Landscape left has the top edge on the left, so the right edge is on top.
        case .landscapeLeft: return .right
        case .landscapeRight: return .left
        default: return .top
        }
    }

    private func received(_ sample: HeadingSample) {
        guard wantsHeading else { return }
        if sample.needsCalibration {
            if !askedToCalibrate, let delegate {
                askedToCalibrate = true
                _ = delegate.locationManagerShouldDisplayHeadingCalibration(self)
            }
        } else {
            askedToCalibrate = false
        }
        if let last = heading, headingFilter > 0,
           HeadingMath.difference(last.magneticHeading, sample.magneticHeading) < headingFilter {
            return
        }
        var trueHeading: CLLocationDirection = -1
        if let degrees = declinationForHeading() { trueHeading = HeadingMath.normalized(sample.magneticHeading + degrees) }
        let new = CLHeading(magneticHeading: sample.magneticHeading, trueHeading: trueHeading, headingAccuracy: sample.accuracy,
                            x: sample.x, y: sample.y, z: sample.z, timestamp: Date(timeIntervalSince1970: sample.timestamp))
        heading = new
        delegate?.locationManager(self, didUpdateHeading: new)
    }

    /// The declination where the device is, worked out again when it has moved about 10 km; nil while no location
    /// is known, after asking for one if the app may have it.
    private func declinationForHeading() -> Double? {
        guard let fix = location ?? headingFix else {
            if !requestedHeadingFix, authorizationStatus.isAuthorized, let service = Self.service {
                requestedHeadingFix = true
                service.requestLocation(quality: .low) { [weak self] result in
                    if case .success(let fix) = result { self?.headingFix = CLLocation(fix: fix) }
                }
            }
            return nil
        }
        let coordinate = fix.coordinate
        if let declination, abs(declination.latitude - coordinate.latitude) < 0.1,
           abs(declination.longitude - coordinate.longitude) < 0.1 {
            return declination.degrees
        }
        guard let degrees = Self.headingService?.declination(latitude: coordinate.latitude, longitude: coordinate.longitude,
                                                             altitude: fix.altitude, timestamp: Date().timeIntervalSince1970)
        else { return nil }
        declination = (coordinate.latitude, coordinate.longitude, degrees)
        return degrees
    }

    private var quality: LocationQuality {
        if desiredAccuracy < kCLLocationAccuracyHundredMeters { return .high }
        if desiredAccuracy < kCLLocationAccuracyKilometer { return .balanced }
        return .low
    }

    private func startUpdates() {
        guard let service = Self.service else {
            delegate?.locationManager(self, didFailWithError: CLError(.locationUnknown))
            return
        }
        updates = service.startUpdates(
            quality: quality, distanceFilter: max(0, distanceFilter),
            onLocation: { [weak self] fixes in self?.received(fixes) },
            onError: { [weak self] failure in self?.failed(failure, stopping: { $0.stopUpdatingLocation() }) })
        if updates == nil {
            wantsUpdates = false
            later { [weak self] in
                guard let self else { return }
                self.delegate?.locationManager(self, didFailWithError: CLError(.locationUnknown))
            }
        }
    }

    private func startSignificantUpdates() {
        guard let service = Self.service else { return }
        significantUpdates = service.startUpdates(
            quality: .low, distanceFilter: 500,
            onLocation: { [weak self] fixes in self?.received(fixes, filter: 0) },
            onError: { [weak self] failure in self?.failed(failure, stopping: { $0.stopMonitoringSignificantLocationChanges() }) })
    }

    private func restartUpdates() {
        guard updates != nil else { return }
        updates?.stop()
        updates = nil
        startUpdates()
    }

    private func fetchOneLocation() {
        guard let service = Self.service else { return }
        oneLocationGeneration += 1
        let generation = oneLocationGeneration
        service.requestLocation(quality: quality) { [weak self] result in
            guard let self, self.wantsOneLocation, generation == self.oneLocationGeneration else { return }
            self.wantsOneLocation = false
            switch result {
            case .success(let fix):
                let location = CLLocation(fix: fix)
                self.location = location
                self.delegate?.locationManager(self, didUpdateLocations: [location])
            case .failure(let failure):
                self.delegate?.locationManager(self, didFailWithError: Self.error(failure))
            }
        }
    }

    /// Reports the fixes that moved at least the distance filter from the last one reported.
    private func received(_ fixes: [LocationFix], filter: CLLocationDistance? = nil) {
        let filter = filter ?? distanceFilter
        var reported: [CLLocation] = []
        var last = location
        for fix in fixes {
            let location = CLLocation(fix: fix)
            if filter > 0, let last, location.distance(from: last) < filter { continue }
            reported.append(location)
            last = location
        }
        guard !reported.isEmpty else { return }
        location = reported.last
        delegate?.locationManager(self, didUpdateLocations: reported)
    }

    private func failed(_ failure: LocationFailure, stopping stop: (CLLocationManager) -> Void) {
        if failure == .denied { stop(self) }
        delegate?.locationManager(self, didFailWithError: Self.error(failure))
    }

    private func stopEverything() {
        wantsUpdates = false
        updates?.stop()
        updates = nil
        wantsSignificantChanges = false
        significantUpdates?.stop()
        significantUpdates = nil
        wantsOneLocation = false
        oneLocationGeneration += 1
    }

    // MARK: Beacons and deferred updates

    /// Android has no beacon ranging here: the delegate gets `didFailRangingFor` with `CLError.rangingUnavailable`,
    /// as on an iOS device without ranging.
    open func startRangingBeacons(satisfying constraint: CLBeaconIdentityConstraint) {
        later { [weak self] in
            guard let self else { return }
            self.delegate?.locationManager(self, didFailRangingFor: constraint, error: CLError(.rangingUnavailable))
        }
    }

    open func stopRangingBeacons(satisfying constraint: CLBeaconIdentityConstraint) {}

    /// Fails as `startRangingBeacons(satisfying:)` does, through both delegate methods.
    @available(*, deprecated, renamed: "startRangingBeacons(satisfying:)")
    open func startRangingBeacons(in region: CLBeaconRegion) {
        later { [weak self] in
            guard let self, let delegate = self.delegate else { return }
            delegate.locationManager(self, rangingBeaconsDidFailFor: region, withError: CLError(.rangingUnavailable))
            delegate.locationManager(self, didFailRangingFor: region.beaconIdentityConstraint, error: CLError(.rangingUnavailable))
        }
    }

    @available(*, deprecated, renamed: "stopRangingBeacons(satisfying:)")
    open func stopRangingBeacons(in region: CLBeaconRegion) {}

    /// False, as on current iOS devices: updates are never deferred.
    @available(*, deprecated, message: "Deferred location updates are no longer supported")
    open class func deferredLocationUpdatesAvailable() -> Bool { false }

    /// Ends at once: the delegate gets `didFinishDeferredUpdatesWithError` with `CLError.deferredFailed`, or
    /// `.deferredNotUpdatingLocation` when updates aren't running.
    @available(*, deprecated, message: "Deferred location updates are no longer supported")
    open func allowDeferredLocationUpdates(untilTraveled distance: CLLocationDistance, timeout: TimeInterval) {
        let code: CLError.Code = wantsUpdates ? .deferredFailed : .deferredNotUpdatingLocation
        later { [weak self] in
            guard let self else { return }
            self.delegate?.locationManager(self, didFinishDeferredUpdatesWithError: CLError(code))
        }
    }

    @available(*, deprecated, message: "Deferred location updates are no longer supported")
    open func disallowDeferredLocationUpdates() {}

    // MARK: Location pushes

    @available(Android, unavailable, message: "Not available on Android: location pushes come from Apple's push service")
    open func startMonitoringLocationPushes(completion: (@Sendable (Data?, (any Error)?) -> Void)? = nil) {
        completion?(nil, CLLocationPushServiceError(.unsupportedPlatform))
    }

    @available(Android, unavailable, message: "Not available on Android: location pushes come from Apple's push service")
    open func startMonitoringLocationPushes() async throws -> Data {
        throw CLLocationPushServiceError(.unsupportedPlatform)
    }

    @available(Android, unavailable, message: "Not available on Android: location pushes come from Apple's push service")
    open func stopMonitoringLocationPushes() {}

    // MARK: Region monitoring

    /// Starts monitoring a `CLCircularRegion` for the app (replacing one with its identifier). The delegate gets
    /// `didStartMonitoringFor`, or `monitoringDidFailFor` when it can't: another kind of region, no region
    /// monitoring, a radius over `maximumRegionMonitoringDistance` or no location authorization.
    open func startMonitoring(for region: CLRegion) {
        func fail(_ code: CLError.Code) {
            later { [weak self] in
                guard let self else { return }
                let error = CLError(code, userInfo: [kCLErrorUserInfoAlternateRegionKey: region])
                self.delegate?.locationManager(self, monitoringDidFailFor: region, withError: error)
            }
        }
        guard let circle = region as? CLCircularRegion, let service = LocationServicesOverride.currentRegionMonitoring else {
            return fail(.regionMonitoringFailure)
        }
        guard authorizationStatus.isAuthorized else { return fail(.regionMonitoringDenied) }
        guard circle.radius > 0, circle.radius <= service.maximumRadius else { return fail(.regionMonitoringFailure) }
        guard service.startMonitoring(identifier: circle.identifier, latitude: circle.center.latitude,
                                      longitude: circle.center.longitude, radius: circle.radius,
                                      onEvent: RegionRegistry.handle) else {
            return fail(.regionMonitoringFailure)
        }
        RegionRegistry.regions[circle.identifier] = circle
        later { [weak self] in
            guard let self else { return }
            self.delegate?.locationManager(self, didStartMonitoringFor: circle)
        }
    }

    /// Stops monitoring the region with this one's identifier. The backend is told even when this process didn't
    /// start it: Android keeps a proximity alert after the process that added it ends.
    open func stopMonitoring(for region: CLRegion) {
        RegionRegistry.regions.removeValue(forKey: region.identifier)
        LocationServicesOverride.currentRegionMonitoring?.stopMonitoring(identifier: region.identifier)
    }

    /// Reports whether the device is inside a circular region, from a fresh location.
    open func requestState(for region: CLRegion) {
        guard let circle = region as? CLCircularRegion, let service = Self.service, authorizationStatus.isAuthorized else {
            later { [weak self] in
                guard let self else { return }
                self.delegate?.locationManager(self, didDetermineState: .unknown, for: region)
            }
            return
        }
        service.requestLocation(quality: .balanced) { [weak self] result in
            guard let self else { return }
            var state = CLRegionState.unknown
            if case .success(let fix) = result {
                state = circle.contains(CLLocationCoordinate2D(latitude: fix.latitude, longitude: fix.longitude)) ? .inside : .outside
            }
            self.delegate?.locationManager(self, didDetermineState: state, for: region)
        }
    }

    // MARK: Helpers

    static var service: (any LocationService)? { LocationServicesOverride.currentLocation }
    static var headingService: (any HeadingService)? { LocationServicesOverride.currentHeading }

    nonisolated(unsafe) static var askedForAlways = false

    /// The backend's answers, kept for reads off the main thread: the backends (JNI's caches among them) are only
    /// safe on it, and iOS lets any thread read the status.
    enum Snapshot {
        struct Values {
            var status: CLAuthorizationStatus = .notDetermined
            var isPrecise = false
            var enabled: Bool?
        }

        private static let lock = NSLock()
        nonisolated(unsafe) private static var values = Values()

        static func read<T>(_ body: (Values) -> T) -> T {
            lock.lock()
            defer { lock.unlock() }
            return body(values)
        }

        static func write(_ body: (inout Values) -> Void) {
            lock.lock()
            defer { lock.unlock() }
            body(&values)
        }
    }

    /// The status and precision: from the backend on the main thread, else as last read there.
    static func authorization() -> (status: CLAuthorizationStatus, isPrecise: Bool) {
        guard MainThread.isCurrent else { return Snapshot.read { ($0.status, $0.isPrecise) } }
        guard let service else {
            Snapshot.write { $0.status = .denied; $0.isPrecise = false }
            return (.denied, false)
        }
        let permission = service.permission
        let current = Self.status(of: permission.access)
        Snapshot.write { $0.status = current; $0.isPrecise = permission.isPrecise }
        return (current, permission.isPrecise)
    }

    static func status(of access: LocationPermission.Access) -> CLAuthorizationStatus {
        switch access {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .restricted: return .restricted
        case .whileInUse: return .authorizedWhenInUse
        case .always: return .authorizedAlways
        }
    }

    static func error(_ failure: LocationFailure) -> CLError {
        switch failure {
        case .denied: return CLError(.denied)
        case .unavailable: return CLError(.locationUnknown)
        case .network: return CLError(.network)
        case .noResult: return CLError(.geocodeFoundNoResult)
        case .cancelled: return CLError(.geocodeCanceled)
        }
    }

    /// Runs on the main queue after the current call returns, as iOS never calls the delegate from inside a call.
    private func later(_ body: @escaping () -> Void) {
        DispatchQueue.main.async(execute: body)
    }

    // MARK: Region events

    func regionEvent(_ event: RegionEvent) {
        let identifier: String, entered: Bool
        switch event {
        case .entered(let id): (identifier, entered) = (id, true)
        case .exited(let id): (identifier, entered) = (id, false)
        }
        guard let region = RegionRegistry.regions[identifier], let delegate else { return }
        delegate.locationManager(self, didDetermineState: entered ? .inside : .outside, for: region)
        if entered && region.notifyOnEntry { delegate.locationManager(self, didEnterRegion: region) }
        if !entered && region.notifyOnExit { delegate.locationManager(self, didExitRegion: region) }
    }
}

/// The app's monitored regions, and the managers to tell about their events (as on iOS, every manager hears them).
enum RegionRegistry {
    nonisolated(unsafe) static var regions: [String: CLRegion] = [:]
    nonisolated(unsafe) private static var managers: [Weak] = []

    private struct Weak { weak var manager: CLLocationManager? }

    static func add(_ manager: CLLocationManager) {
        managers.removeAll { $0.manager == nil }
        managers.append(Weak(manager: manager))
    }

    static func handle(_ event: RegionEvent) {
        if MonitorRegistry.handle(event) { return }
        managers.removeAll { $0.manager == nil }
        for entry in managers { entry.manager?.regionEvent(event) }
    }
}
