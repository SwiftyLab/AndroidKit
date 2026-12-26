// Location, geocoding and region monitoring: what the CoreLocation module runs on. Additive: a platform that has
// them conforms to `LocationServicesProviding` (NDKPlatform does, through AndroidJNIServices' `JNILocation`, which
// uses `android.location` and AndroidKit's LocationBridge Java helper). `LocationServicesOverride` takes precedence,
// so tests can install fakes and an app can swap in another backend (Google Play services' fused provider and
// Geofencing API, say) without changing CoreLocation.

/// One position report.
public struct LocationFix: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    /// Meters above the WGS 84 ellipsoid; nil when the provider has none.
    public var altitude: Double?
    /// Radius of 68% confidence, in meters; negative when unknown.
    public var horizontalAccuracy: Double
    /// In meters; nil when unknown.
    public var verticalAccuracy: Double?
    /// Meters per second; nil when unknown.
    public var speed: Double?
    public var speedAccuracy: Double?
    /// Degrees clockwise from true north; nil when unknown.
    public var course: Double?
    public var courseAccuracy: Double?
    /// Seconds since 1970.
    public var timestamp: Double
    /// The provider's name (`gps`, `network`, `fused`…).
    public var provider: String?
    /// Whether a mock location app made it.
    public var isSimulated: Bool

    public init(latitude: Double, longitude: Double, altitude: Double? = nil, horizontalAccuracy: Double,
                verticalAccuracy: Double? = nil, speed: Double? = nil, speedAccuracy: Double? = nil, course: Double? = nil,
                courseAccuracy: Double? = nil, timestamp: Double, provider: String? = nil, isSimulated: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.horizontalAccuracy = horizontalAccuracy
        self.verticalAccuracy = verticalAccuracy
        self.speed = speed
        self.speedAccuracy = speedAccuracy
        self.course = course
        self.courseAccuracy = courseAccuracy
        self.timestamp = timestamp
        self.provider = provider
        self.isSimulated = isSimulated
    }
}

/// What the app may do with location, from its runtime permissions.
public struct LocationPermission: Equatable, Sendable {
    public enum Access: Equatable, Sendable {
        /// Never asked.
        case notDetermined
        /// Asked and refused, or location is off for the whole device.
        case denied
        /// A device policy forbids it.
        case restricted
        /// While the app is in the foreground.
        case whileInUse
        /// In the background too (`ACCESS_BACKGROUND_LOCATION`).
        case always
    }

    public var access: Access
    /// Fine location (`ACCESS_FINE_LOCATION`) rather than only coarse.
    public var isPrecise: Bool

    public init(access: Access, isPrecise: Bool) {
        self.access = access
        self.isPrecise = isPrecise
    }
}

/// How accurate the fixes should be, which picks the providers and their power use.
public enum LocationQuality: Int, Sendable {
    /// GPS: a few meters.
    case high
    /// Wi-Fi and cell towers: about a hundred meters.
    case balanced
    /// Coarse: a few kilometers.
    case low
}

public enum LocationFailure: Error, Equatable, Sendable {
    /// No permission, or location is off.
    case denied
    /// No fix could be had (no provider enabled, or none answered in time).
    case unavailable
    /// The geocoder couldn't reach its server.
    case network
    /// The request found nothing.
    case noResult
    case cancelled
}

/// Location updates in progress; `stop()` ends them.
public protocol LocationUpdates: AnyObject {
    func stop()
}

/// The device's position. Handlers run on the main thread.
public protocol LocationService: AnyObject {
    var permission: LocationPermission { get }
    /// Whether location is on for the device (`LocationManager.isLocationEnabled`).
    var isLocationEnabled: Bool { get }
    /// Asks for location permission (fine and coarse, then background when `background` is set) if it hasn't
    /// been decided; the completion gets the permission after, on the main thread.
    func requestPermission(background: Bool, completion: @escaping (LocationPermission) -> Void)
    /// Starts reporting fixes at least `distanceFilter` meters apart (0 for every fix). Nil when updates
    /// couldn't start; `onError` then isn't called.
    func startUpdates(quality: LocationQuality, distanceFilter: Double, onLocation: @escaping ([LocationFix]) -> Void,
                      onError: @escaping (LocationFailure) -> Void) -> (any LocationUpdates)?
    /// One current fix, or a failure after the provider gives up.
    func requestLocation(quality: LocationQuality, completion: @escaping (Result<LocationFix, LocationFailure>) -> Void)
}

/// An address the geocoder found.
public struct GeocodedAddress: Equatable, Sendable {
    public var latitude: Double?
    public var longitude: Double?
    /// The place's own name (a building or point of interest), or its street address.
    public var name: String?
    public var thoroughfare: String?
    public var subThoroughfare: String?
    public var locality: String?
    public var subLocality: String?
    public var administrativeArea: String?
    public var subAdministrativeArea: String?
    public var postalCode: String?
    /// ISO 3166-1 alpha-2.
    public var countryCode: String?
    public var countryName: String?
    /// Named areas the address is in (a park, a campus).
    public var areasOfInterest: [String]
    /// The address as lines for display.
    public var lines: [String]

    public init(latitude: Double? = nil, longitude: Double? = nil, name: String? = nil, thoroughfare: String? = nil,
                subThoroughfare: String? = nil, locality: String? = nil, subLocality: String? = nil,
                administrativeArea: String? = nil, subAdministrativeArea: String? = nil, postalCode: String? = nil,
                countryCode: String? = nil, countryName: String? = nil, areasOfInterest: [String] = [], lines: [String] = []) {
        self.latitude = latitude
        self.longitude = longitude
        self.name = name
        self.thoroughfare = thoroughfare
        self.subThoroughfare = subThoroughfare
        self.locality = locality
        self.subLocality = subLocality
        self.administrativeArea = administrativeArea
        self.subAdministrativeArea = subAdministrativeArea
        self.postalCode = postalCode
        self.countryCode = countryCode
        self.countryName = countryName
        self.areasOfInterest = areasOfInterest
        self.lines = lines
    }
}

/// A latitude and longitude box: south-west and north-east corners.
public struct GeoBounds: Equatable, Sendable {
    public var south, west, north, east: Double

    public init(south: Double, west: Double, north: Double, east: Double) {
        self.south = south
        self.west = west
        self.north = north
        self.east = east
    }
}

/// A geocoding request in flight.
public protocol GeocodeRequest: AnyObject {
    /// Its completion won't be called.
    func cancel()
}

/// Addresses for positions and positions for addresses (`android.location.Geocoder`). Completions run on the main
/// thread.
public protocol GeocoderService: AnyObject {
    /// Whether the device has a geocoder at all (`Geocoder.isPresent`).
    var isAvailable: Bool { get }
    func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String?,
                        completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)?
    func geocode(address: String, within bounds: GeoBounds?, localeIdentifier: String?,
                 completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)?
}

/// A boundary crossing of a monitored circle.
public enum RegionEvent: Equatable, Sendable {
    case entered(identifier: String)
    case exited(identifier: String)
}

/// Circles the system watches, telling the app when the device crosses one (`LocationManager.addProximityAlert`).
public protocol RegionMonitoringService: AnyObject {
    /// The largest radius it takes, in meters.
    var maximumRadius: Double { get }
    /// Starts watching a circle (replacing one with the same identifier); false when it can't. `onEvent` gets
    /// every circle's crossings, on the main thread; the last one set is kept.
    func startMonitoring(identifier: String, latitude: Double, longitude: Double, radius: Double,
                         onEvent: @escaping (RegionEvent) -> Void) -> Bool
    func stopMonitoring(identifier: String)
}

/// A platform with location services; each is nil when the device or APK lacks it.
public protocol LocationServicesProviding: AnyObject {
    var locationService: (any LocationService)? { get }
    var geocoderService: (any GeocoderService)? { get }
    var regionMonitoringService: (any RegionMonitoringService)? { get }
}

/// Services that take precedence over the platform's: fakes in tests, or another backend an app installs.
public enum LocationServicesOverride {
    nonisolated(unsafe) public static var location: (any LocationService)?
    nonisolated(unsafe) public static var geocoder: (any GeocoderService)?
    nonisolated(unsafe) public static var regionMonitoring: (any RegionMonitoringService)?

    /// The override, else the current platform's.
    public static var currentLocation: (any LocationService)? {
        location ?? (Platforms.current as? any LocationServicesProviding)?.locationService
    }

    public static var currentGeocoder: (any GeocoderService)? {
        geocoder ?? (Platforms.current as? any LocationServicesProviding)?.geocoderService
    }

    public static var currentRegionMonitoring: (any RegionMonitoringService)? {
        regionMonitoring ?? (Platforms.current as? any LocationServicesProviding)?.regionMonitoringService
    }
}
