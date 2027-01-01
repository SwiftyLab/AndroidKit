[AndroidKit](../../README.md) / [Other frameworks](README.md)

# CoreLocation

Coordinates (`CLLocationCoordinate2D`, `CLLocationCoordinate2DIsValid`, `kCLLocationCoordinate2DInvalid`), the unit
type aliases and accuracy constants, `CLLocation` with `distance(from:)`, `CLError` bridged to `NSError` in
`kCLErrorDomain`, `CLAuthorizationStatus` and `CLAccuracyAuthorization`, `CLRegion` and `CLCircularRegion`,
`CLPlacemark` with its Contacts `postalAddress`, `CLHeading`, `CLLocationManager` with its delegate, and `CLGeocoder`
with its completion-handler and `async` forms. `distance(from:)` is the geodesic on the WGS 84 ellipsoid (Vincenty's
formula). The Swift concurrency API is there too: `CLLocationUpdate.liveUpdates(_:)`, `CLMonitor` with circular
conditions, `CLServiceSession` and `CLBackgroundActivitySession`, plus the beacon and visit types
(`CLBeaconRegion`, `CLBeaconIdentityConstraint`, `CLBeacon`, `CLVisit`) and `CLLocationPushServiceError`.

<details>
<summary>More about CoreLocation</summary>

The module doesn't depend on UIKit; it depends on Contacts for `CNPostalAddress`, which doesn't depend on it. It
runs on UIKitPlatform's `LocationServicesProviding`
([LocationServices.swift](../../Sources/UIKitPlatform/LocationServices.swift)): a `LocationService`, a `GeocoderService`
and a `RegionMonitoringService`. On Android, NDKPlatform provides them through `JNILocation`
([AndroidJNIServices/Location.swift](../../Sources/AndroidJNIServices/Location.swift)) and
[LocationBridge.java](../../Android/java/com/soumyamahunt/androidkit/LocationBridge.java). Headings run on a
`HeadingService` ([HeadingServices.swift](../../Sources/UIKitPlatform/HeadingServices.swift)), which NDKPlatform provides
from the NDK's sensors ([NDKPlatform+Heading.swift](../../Sources/NDKPlatform/NDKPlatform+Heading.swift)) and
`GeomagneticField` ([AndroidJNIServices/Geomagnetic.swift](../../Sources/AndroidJNIServices/Geomagnetic.swift)):

- **Authorization** is the location runtime permissions. `requestWhenInUseAuthorization()` asks for
  `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`; `requestAlwaysAuthorization()` asks for those, or, once one is
  granted, for `ACCESS_BACKGROUND_LOCATION` (Android 11 and later send the user to Settings for it). Granted is
  `.authorizedWhenInUse`, or `.authorizedAlways` with background location; only coarse location is
  `.reducedAccuracy`. Not granted is `.denied` when the user's last answer in the permission dialog was a refusal,
  and `.notDetermined` otherwise: before the app asks, while the dialog is up, if the dialog couldn't be shown, and
  after a one-time grant expires or the user sets "Ask every time" in Settings, so the app can ask again, as with
  iOS's "Allow Once". With location turned off for the device, a granted app is `.denied`, as on iOS. The status is
  read again when the app becomes active, so a change made in Settings reaches the delegate.
- **Locations** come from `LocationManager`'s providers: GPS and network for `desiredAccuracy` below 100 m, network
  then GPS below 1 km, and network (or passive) above, with `distanceFilter` as the minimum distance.
  `requestLocation()` uses `LocationManager.getCurrentLocation`. A recent last-known location (under two minutes old)
  is reported as soon as updates start. As on iOS, where the system keeps the last fix, a manager's `location` is the latest
  location any manager in the app received until it gets its own, so a map's user location (or a new manager) has
  it straight away.
- **Geocoding** is `android.location.Geocoder`, off the main thread, with up to five results. A placemark's `name` is
  the address's feature name when that's more than the house number, else its premises, street address or first line.
- **Region monitoring** is `LocationManager.addProximityAlert`, for `CLCircularRegion`s up to 100 km.

- **`CLLocationUpdate.liveUpdates(_:)`** runs a `CLLocationManager` on the main thread for as long as the sequence
  is iterated, asking for when-in-use permission first when it's not determined. The configuration sets the
  manager's `activityType` (and best accuracy for navigation and fitness). Each update carries the location or the
  reason there's none (`authorizationDenied`, `authorizationDeniedGlobally`, `accuracyLimited`,
  `locationUnavailable`, `authorizationRequestInProgress`). `stationary` is AndroidKit's guess, as Android doesn't
  say: a fix within the larger of 5 m and its accuracy of the last one, at under 0.5 m/s, gives one stationary
  update, and the next fix that moves ends it.
- **`CLMonitor`** watches `CircularGeographicCondition`s with the same proximity alerts as region monitoring. Each
  condition's first state comes from a one-off location fix; events after that are crossings. A monitor's
  conditions and their last events are kept in the app's user defaults under its name, so `CLMonitor(_:)` with the
  same name in a new process watches them again. Conditions in a state that matches `assuming:` send no first event.
- **`CLServiceSession`** asks for the permission its requirement names (`whenInUse`, or `always` through
  `requestAlwaysAuthorization()`), and with a full-accuracy purpose key asks for precise location once. Its
  `diagnostics` report the authorization as it changes. `CLBackgroundActivitySession` only reports diagnostics.

Set `LocationServicesOverride.location`, `.geocoder` or `.regionMonitoring` (UIKitPlatform) to use another backend,
such as Google Play services' fused location provider and Geofencing API, or fakes in tests.

The app's manifest must declare the permissions it uses:

```xml
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<!-- Only for requestAlwaysAuthorization and monitoring regions in the background. -->
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
```

</details>

<details>
<summary>Limits (15 items)</summary>

- **Needs UIKit's platform on Android.** The backend comes from NDKPlatform, which UIKit installs at launch, and from
  LocationBridge, so the APK needs AndroidKit's Java (not `hasCode="false"`). Without them the status is `.denied`,
  `locationServicesEnabled()` is false and starting updates fails with `CLError.denied`.
- **Main thread.** Use the manager on the main thread; its delegate is called there, never from inside the call that
  caused it. `authorizationStatus`, `accuracyAuthorization` and `locationServicesEnabled()` may be read on any
  thread, but off the main thread they return what was last read on it (a manager reads them when it's made, when
  the app becomes active and when a request is answered), as Android's permission checks go through JNI caches that
  only the main thread may touch. A geocoder request made on another thread starts on the main thread. Completions
  run there too.
- **No Play services.** Locations come from the framework's GPS and network providers, not the fused provider, and
  region monitoring from proximity alerts. The system keeps an alert after the app's process ends (until it's
  removed, a reboot or an uninstall), but crossings reach only a running process and don't relaunch it, and
  `monitoredRegions` starts empty in a new process. Call `stopMonitoring(for:)` with a region of the same identifier
  to remove an alert an earlier process added. Both are behind `LocationServicesOverride` for a Play services
  backend.
- **Authorization nuances.** There's no `.restricted` (Android has no such policy for apps) and no
  `requestTemporaryFullAccuracyAuthorization` prompt of its own: it asks for fine location again. A one-time grant
  reads as granted until Android revokes it, then `.notDetermined`. The last refusal is kept in the app's
  preferences, so `.notDetermined` comes back after the app's data is cleared. After a refusal the status stays
  `.denied` even when Android would still show the dialog once more (it stops after two refusals) or the user picks
  "Ask every time" in Settings; it changes once a permission is granted. If the user turns a permission off in
  Settings after granting it, the status is `.notDetermined` until the app asks again, when Android answers at once
  or shows the dialog.
- **Enums are one byte.** `CLAuthorizationStatus`, `CLError.Code` and the other enums are Swift enums, not the
  `Int32`/`Int` C enums iOS imports, so they hold only their known cases. `unsafeBitCast` from an integer traps
  (the sizes differ), `init(rawValue:)` returns nil for an unknown value, and an `@unknown default` branch can't be
  reached, so a test that forges an unknown status needs another way in, such as a subclass overriding
  `authorizationStatus`.
- **`NSError` doesn't bridge back to `CLError`.** `CLError` bridges to `NSError`, and `catch CLError.denied` and
  `CLError.Code` patterns match an `NSError` in `kCLErrorDomain`, but without the Objective-C runtime `as? CLError`
  and `catch let error as CLError` don't turn an `NSError` into a `CLError` (Foundation's own errors, such as
  `URLError`, behave the same here). Compare `(error as NSError).code`, or wrap it with `CLError(_nsError:)`.
- **Delegate methods dispatch through the protocol.** The delegate's methods are protocol requirements with empty
  defaults, not `@objc optional` methods. If a class conforms without implementing one and a subclass implements
  it, the subclass's method isn't called; implement it in the conforming class (and override it in subclasses).
- **Headings** come from the NDK's sensors: the rotation vector sensor (which fuses the magnetometer, accelerometer
  and gyroscope and estimates its own accuracy), else the accelerometer and magnetometer, smoothed, with the
  accuracy guessed from the magnetometer's status (10°, 20° or 40°, negative when unreliable). Some devices'
  rotation vector estimates 0, which gets the magnetometer's guess too. `headingAvailable()`
  is whether the device has them; without them `startUpdatingHeading()` reports nothing, as on an iOS device
  without a compass. Updates come about 20 times a second, filtered by `headingFilter`. The heading is the
  direction of the `headingOrientation`'s top edge along the ground, turning toward where the device's back faces
  as the edge tilts up or down, so a device held upright reports where its back faces. `trueHeading` adds the
  declination from Android's `GeomagneticField` (the World Magnetic Model) at the manager's latest location; with
  none it's -1, and when the app has location permission one coarse fix is asked for to work it out (not reported
  to the delegate). `x`, `y` and `z` are the smoothed magnetometer reading. When the magnetometer reports itself
  unreliable or of low accuracy, `locationManagerShouldDisplayHeadingCalibration(_:)` is asked once per episode;
  Android has no calibration screen, so the answer is ignored and `dismissHeadingCalibrationDisplay()` does nothing.
- **No beacons, visits or deferred updates.** `isRangingAvailable()` is false. Ranging beacons (`startRangingBeacons(satisfying:)` and the deprecated
  region form) fails through the delegate with `CLError.rangingUnavailable`, and a `CLMonitor`
  `BeaconIdentityCondition` reports `conditionUnsupported` and `.unmonitored`; `rangedBeaconConstraints` is empty.
  `deferredLocationUpdatesAvailable()` is false and `allowDeferredLocationUpdates` ends at once with
  `CLError.deferredFailed` (or `.deferredNotUpdatingLocation`). `startMonitoringVisits()` is recorded only:
  `didVisit` is never called. `CLBeaconRegion.peripheralData(withMeasuredPower:)` gives the beacon advertisement
  (the UUID, major, minor and measured power bytes under `kCBAdvDataAppleBeaconKey`) for an app's own Bluetooth
  advertiser. Significant-change monitoring is
  ordinary updates on the low-power providers with a 500 m filter. `activityType`,
  `pausesLocationUpdatesAutomatically` and `allowsBackgroundLocationUpdates` are recorded and ignored.
- **Session details.** `CLMonitor.Event.refinement` is nil, and `insufficientlyInUse`, `serviceSessionRequired`,
  `conditionLimitExceeded` and `persistenceUnavailable` are always false. `CLBackgroundActivitySession` doesn't keep
  the app running in the background: Android needs a foreground service for that, which the app declares itself.
  `isAuthorizedForWidgetUpdates` is true whenever the app has location permission. `CLLocationManager.headingBody`
  is recorded and ignored: headings are always measured against the Earth's poles.
- **Unavailable on Android:** location pushes (`CLLocationPushServiceExtension`,
  `startMonitoringLocationPushes(completion:)` and its `async` form, `stopMonitoringLocationPushes()`), which come
  from Apple's push service. They're marked `@available(Android, unavailable)`.
- **Geocoder.** Android's `Geocoder` needs a backend on the device (`Geocoder.isPresent`) and the network; without
  them requests fail with `CLError.network`. Starting a request while one runs cancels the first, whose completion
  gets `CLError.geocodeCanceled`. Placemarks have no `timeZone`, `inlandWater` or `ocean`; `areasOfInterest` is the
  address's premises; `region` is a 100 m circle around the result. `geocodePostalAddress` sends the address as one
  line of text (its formatted lines joined with commas), as Android's geocoder takes no structured address.
- **`postalAddress`** is made from the placemark's parts: its street is the `subThoroughfare` then the `thoroughfare`
  (`"7 Main Street"`) whatever the country's own order, and it's nil when the placemark has no address parts. A
  placemark made with an address (`CLPlacemark(location:name:postalAddress:)`, MapKit's `postalAddress:` forms) gives
  back a copy of that one. A subclass that overrides parts such as `locality` but not `postalAddress` gets an address
  made from its overridden parts, where iOS reads the placemark's own stored address (likely nil for one built from
  `MKPlacemark(coordinate:)`). `geocodePostalAddress` with an empty address fails with
  `CLError.geocodeFoundNoResult` without asking Android's geocoder. `CLPlacemark(location:name:postalAddress:)` is CoreLocation's here, not Intents' as on iOS,
  so code that imports only CoreLocation or MapKit finds it. The deprecated `addressDictionary` is made from the
  same parts with the old Address Book keys (`Street`, `City`, `State`, `ZIP`, `FormattedAddressLines` and so on),
  and `geocodeAddressDictionary` joins such a dictionary's parts into one line for `geocodeAddressString`.
- **Not provided:** `NSSecureCoding` on the value classes (`CLVisit(coder:)` returns nil). `CLPlacemark(location:name:...)` and
  `CLHeading(magneticHeading:...)` are AndroidKit's own initializers, for geocoders and other frameworks built on
  this one.
- **Region events go to every manager**, as on iOS; a region's `notifyOnEntry` and `notifyOnExit` pick which of
  `didEnterRegion` and `didExitRegion` are sent, and `didDetermineState` comes with each crossing. A region that's
  equal to another (same kind and identifier) replaces it.

</details>
