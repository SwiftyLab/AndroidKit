import CoreLocation
import Foundation

// When a notification is delivered. Time interval and calendar triggers become AlarmManager alarms (rescheduled
// by AndroidKit's receiver when they repeat, so they fire while the app isn't running); location triggers go to a
// proximity backend, by default LocationManager's proximity alerts.

/// When a notification request fires.
open class UNNotificationTrigger: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _repeats: Bool

    init(repeats: Bool) {
        _repeats = repeats
        super.init()
    }

    open var repeats: Bool { _repeats }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    var _json: [String: Any] { ["type": "unknown", "repeats": _repeats] }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_json), forKey: "UNTrigger") }
    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNTrigger") as? String).flatMap(_UNCoding.object)
        _repeats = (json?["repeats"] as? Bool) ?? false
        super.init()
    }
}

/// The trigger of a notification that came as a remote push.
open class UNPushNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    init() { super.init(repeats: false) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }
    override var _json: [String: Any] { ["type": "push", "repeats": false] }
    open override var description: String { "<UNPushNotificationTrigger: repeats: NO>" }
}

/// Fires after a number of seconds, and again every that many seconds when it repeats.
open class UNTimeIntervalNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let timeInterval: TimeInterval
    /// When the interval started: when the trigger was made, then when its request was added.
    var _start: Date

    /// Stops the app, as iOS does, unless `timeInterval` is above zero, and at least 60 seconds when it repeats.
    /// The public initializers of the triggers are `required`, so `self.init(...)` works through a metatype, as for
    /// the Objective-C factory initializers on iOS.
    public required init(timeInterval: TimeInterval, repeats: Bool) {
        precondition(timeInterval > 0, "UNTimeIntervalNotificationTrigger: the time interval must be greater than 0")
        precondition(!repeats || timeInterval >= 60, "UNTimeIntervalNotificationTrigger: the time interval must be at least 60 if repeating")
        self.timeInterval = timeInterval
        _start = Date()
        super.init(repeats: repeats)
    }

    init(timeInterval: TimeInterval, repeats: Bool, start: Date) {
        self.timeInterval = timeInterval
        _start = start
        super.init(repeats: repeats)
    }

    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNTrigger") as? String).flatMap(_UNCoding.object)
        timeInterval = (json?["interval"] as? Double) ?? 1
        _start = Date(timeIntervalSince1970: (json?["start"] as? Double) ?? Date().timeIntervalSince1970)
        super.init(coder: coder)
    }

    /// The next time it fires: the interval after it started, or for a repeating one the first repeat from now.
    open func nextTriggerDate() -> Date? {
        let first = _start.addingTimeInterval(timeInterval)
        guard repeats else { return first }
        let now = Date()
        guard first <= now else { return first }
        let periods = ((now.timeIntervalSince(first)) / timeInterval).rounded(.down) + 1
        return first.addingTimeInterval(periods * timeInterval)
    }

    override var _json: [String: Any] {
        ["type": "interval", "repeats": repeats, "interval": timeInterval, "start": _start.timeIntervalSince1970]
    }

    open override var description: String {
        "<UNTimeIntervalNotificationTrigger: repeats: \(repeats ? "YES" : "NO"), timeInterval: \(timeInterval)>"
    }
}

/// Fires when the date and time match the components given, e.g. `hour: 9` fires each day at 9:00:00. Components
/// smaller than the smallest one given count as zero; larger ones not given match anything.
open class UNCalendarNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let dateComponents: DateComponents

    public required init(dateMatching dateComponents: DateComponents, repeats: Bool) {
        self.dateComponents = dateComponents
        super.init(repeats: repeats)
    }

    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNTrigger") as? String).flatMap(_UNCoding.object)
        dateComponents = UNCalendarNotificationTrigger._components((json?["components"] as? [String: Any]) ?? [:])
        super.init(coder: coder)
    }

    /// The next date after now that matches the components, in the components' calendar and time zone (the
    /// current ones when they have none).
    open func nextTriggerDate() -> Date? { _nextDate(after: Date()) }

    func _nextDate(after date: Date) -> Date? {
        var calendar = dateComponents.calendar ?? Calendar.current
        if let zone = dateComponents.timeZone { calendar.timeZone = zone }
        var matching = DateComponents()
        matching.era = dateComponents.era
        matching.year = dateComponents.year
        matching.month = dateComponents.month
        matching.day = dateComponents.day
        matching.hour = dateComponents.hour
        matching.minute = dateComponents.minute
        matching.second = dateComponents.second
        matching.weekday = dateComponents.weekday
        matching.weekdayOrdinal = dateComponents.weekdayOrdinal
        matching.weekOfYear = dateComponents.weekOfYear
        matching.weekOfMonth = dateComponents.weekOfMonth
        // The time units below the smallest one given are zero (so `hour: 9` is 9:00:00).
        let dayLevel = [matching.era, matching.year, matching.month, matching.day, matching.weekday, matching.weekdayOrdinal,
                        matching.weekOfYear, matching.weekOfMonth].contains { $0 != nil }
        if matching.second == nil {
            if matching.minute != nil || matching.hour != nil || dayLevel { matching.second = 0 }
            if matching.minute == nil, matching.hour != nil || dayLevel {
                matching.minute = 0
                if matching.hour == nil, dayLevel { matching.hour = 0 }
            }
        }
        guard matching != DateComponents() else { return nil }
        return calendar.nextDate(after: date, matching: matching, matchingPolicy: .nextTime)
    }

    override var _json: [String: Any] {
        ["type": "calendar", "repeats": repeats, "components": UNCalendarNotificationTrigger._json(dateComponents)]
    }

    static func _json(_ c: DateComponents) -> [String: Any] {
        var json: [String: Any] = [:]
        let pairs: [(String, Int?)] = [
            ("era", c.era), ("year", c.year), ("month", c.month), ("day", c.day), ("hour", c.hour), ("minute", c.minute),
            ("second", c.second), ("weekday", c.weekday), ("weekdayOrdinal", c.weekdayOrdinal), ("weekOfYear", c.weekOfYear),
            ("weekOfMonth", c.weekOfMonth),
        ]
        for (key, value) in pairs { if let value { json[key] = value } }
        if let zone = c.timeZone { json["timeZone"] = zone.identifier }
        return json
    }

    static func _components(_ json: [String: Any]) -> DateComponents {
        var c = DateComponents()
        c.era = json["era"] as? Int
        c.year = json["year"] as? Int
        c.month = json["month"] as? Int
        c.day = json["day"] as? Int
        c.hour = json["hour"] as? Int
        c.minute = json["minute"] as? Int
        c.second = json["second"] as? Int
        c.weekday = json["weekday"] as? Int
        c.weekdayOrdinal = json["weekdayOrdinal"] as? Int
        c.weekOfYear = json["weekOfYear"] as? Int
        c.weekOfMonth = json["weekOfMonth"] as? Int
        c.timeZone = (json["timeZone"] as? String).flatMap(TimeZone.init(identifier:))
        return c
    }

    open override var description: String {
        "<UNCalendarNotificationTrigger: repeats: \(repeats ? "YES" : "NO"), dateComponents: \(dateComponents)>"
    }
}

// MARK: Location

/// A circle on the map that a location trigger watches: AndroidKit's own type, what the proximity backend gets.
public struct UNGeofence: Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    /// In metres.
    public var radius: Double
    public var notifyOnEntry: Bool
    public var notifyOnExit: Bool

    public init(latitude: Double, longitude: Double, radius: Double, notifyOnEntry: Bool = true, notifyOnExit: Bool = true) {
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
        self.notifyOnEntry = notifyOnEntry
        self.notifyOnExit = notifyOnExit
    }

    var _json: [String: Any] {
        ["latitude": latitude, "longitude": longitude, "radius": radius, "entry": notifyOnEntry, "exit": notifyOnExit]
    }

    init?(_json json: [String: Any]) {
        guard let latitude = json["latitude"] as? Double, let longitude = json["longitude"] as? Double,
              let radius = json["radius"] as? Double else { return nil }
        self.init(latitude: latitude, longitude: longitude, radius: radius,
                  notifyOnEntry: (json["entry"] as? Bool) ?? true, notifyOnExit: (json["exit"] as? Bool) ?? true)
    }
}

/// A region that says which circle it covers. Regions that don't adopt it are read by their stored properties: a
/// coordinate named `center` (with `latitude` and `longitude`), a `radius`, and `notifyOnEntry`/`notifyOnExit`.
public protocol UNGeofenceProviding {
    var geofence: UNGeofence? { get }
}

/// Watches geofences for location triggers. The default (`UNLocationNotificationTrigger.proximityBackend` nil) is
/// the platform's: LocationManager's proximity alerts, which need the app to hold location permission and fire
/// while the app isn't running. Set a backend (one on the Play Services Geofencing API, say) to replace it; it
/// calls `UNUserNotificationCenter.current().proximityTriggered(requestIdentifier:)` when a geofence fires, and
/// works while the app runs.
public protocol UNProximityBackend: AnyObject {
    /// Starts watching; false when it can't (no permission, say).
    func startMonitoring(requestIdentifier: String, geofence: UNGeofence, repeats: Bool) -> Bool
    func stopMonitoring(requestIdentifiers: [String])
}

/// Fires when the device enters or leaves a region.
open class UNLocationNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let region: CLRegion
    let _geofence: UNGeofence?

    /// Replaces the platform's proximity alerts for location triggers added from now on.
    nonisolated(unsafe) public static var proximityBackend: (any UNProximityBackend)?

    public required init(region: CLRegion, repeats: Bool) {
        self.region = region
        _geofence = UNLocationNotificationTrigger.geofence(of: region)
        super.init(repeats: repeats)
    }

    init(region: CLRegion, geofence: UNGeofence?, repeats: Bool) {
        self.region = region
        _geofence = geofence
        super.init(repeats: repeats)
    }

    public required init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNTrigger") as? String).flatMap(_UNCoding.object)
        _geofence = (json?["geofence"] as? [String: Any]).flatMap(UNGeofence.init(_json:))
        region = UNLocationNotificationTrigger.region(of: _geofence)
        super.init(coder: coder)
    }

    /// The region a stored trigger's geofence stands for: a `CLCircularRegion`, or an empty region without one.
    static func region(of geofence: UNGeofence?) -> CLRegion {
        guard let geofence else { return CLRegion() }
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: geofence.latitude, longitude: geofence.longitude),
                                      radius: geofence.radius, identifier: UUID().uuidString)
        region.notifyOnEntry = geofence.notifyOnEntry
        region.notifyOnExit = geofence.notifyOnExit
        return region
    }

    /// The circle a region covers: a `CLCircularRegion`'s, or one the region gives (see `UNGeofenceProviding`).
    public static func geofence(of region: CLRegion) -> UNGeofence? {
        if let providing = region as? any UNGeofenceProviding { return providing.geofence }
        if let circle = region as? CLCircularRegion {
            return UNGeofence(latitude: circle.center.latitude, longitude: circle.center.longitude, radius: circle.radius,
                              notifyOnEntry: circle.notifyOnEntry, notifyOnExit: circle.notifyOnExit)
        }
        var values: [String: Any] = [:]
        var mirror: Mirror? = Mirror(reflecting: region)
        while let m = mirror {
            for child in m.children {
                guard var label = child.label else { continue }
                if label.hasPrefix("_") { label.removeFirst() }
                if label.hasPrefix("$__lazy_storage_$_") { continue }
                if values[label] == nil { values[label] = child.value }
            }
            mirror = m.superclassMirror
        }
        func number(_ value: Any?) -> Double? {
            switch value {
            case let d as Double: d
            case let f as Float: Double(f)
            case let i as Int: Double(i)
            default: nil
            }
        }
        guard let center = values["center"], let radius = number(values["radius"]) else { return nil }
        var latitude: Double?, longitude: Double?
        for child in Mirror(reflecting: center).children {
            switch child.label?.trimmingCharacters(in: CharacterSet(charactersIn: "_")) {
            case "latitude": latitude = number(child.value)
            case "longitude": longitude = number(child.value)
            default: break
            }
        }
        guard let latitude, let longitude else { return nil }
        return UNGeofence(latitude: latitude, longitude: longitude, radius: radius,
                          notifyOnEntry: (values["notifyOnEntry"] as? Bool) ?? true, notifyOnExit: (values["notifyOnExit"] as? Bool) ?? true)
    }

    override var _json: [String: Any] {
        var json: [String: Any] = ["type": "location", "repeats": repeats]
        json["geofence"] = _geofence?._json
        return json
    }

    open override var description: String {
        "<UNLocationNotificationTrigger: repeats: \(repeats ? "YES" : "NO"), region: \(_geofence.map { "\($0)" } ?? "\(region)")>"
    }
}
