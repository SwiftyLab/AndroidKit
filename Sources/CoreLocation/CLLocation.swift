import Foundation
import UIKitPlatform

/// A floor of a building.
open class CLFloor: NSObject, @unchecked Sendable {
    /// 0 is the ground floor; negative levels are below it.
    open private(set) var level: Int

    public init(level: Int) {
        self.level = level
    }
}

/// Where a location came from.
open class CLLocationSourceInformation: NSObject, @unchecked Sendable {
    /// Made by a mock location app (Android's `Location.isMock`).
    open private(set) var isSimulatedBySoftware: Bool
    /// Reported by an external accessory.
    open private(set) var isProducedByAccessory: Bool

    public init(softwareSimulationState isSoftware: Bool, andExternalAccessoryState isAccessory: Bool) {
        isSimulatedBySoftware = isSoftware
        isProducedByAccessory = isAccessory
    }

    public override convenience init() {
        self.init(softwareSimulationState: false, andExternalAccessoryState: false)
    }
}

/// A position with its altitude, accuracies, speed, course and time. Immutable.
open class CLLocation: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var coordinate: CLLocationCoordinate2D
    /// Meters above sea level.
    open private(set) var altitude: CLLocationDistance
    /// Meters above the WGS 84 ellipsoid. Android reports only this one, so `altitude` is the same value there.
    open private(set) var ellipsoidalAltitude: CLLocationDistance
    /// Negative when `coordinate` isn't valid.
    open private(set) var horizontalAccuracy: CLLocationAccuracy
    /// Negative when `altitude` isn't valid.
    open private(set) var verticalAccuracy: CLLocationAccuracy
    /// Negative when unknown.
    open private(set) var course: CLLocationDirection
    open private(set) var courseAccuracy: CLLocationDirectionAccuracy
    /// Negative when unknown.
    open private(set) var speed: CLLocationSpeed
    open private(set) var speedAccuracy: CLLocationSpeedAccuracy
    open private(set) var timestamp: Date
    open private(set) var floor: CLFloor?
    open private(set) var sourceInformation: CLLocationSourceInformation?

    /// A location at a coordinate now, with no altitude, course or speed.
    public convenience init(latitude: CLLocationDegrees, longitude: CLLocationDegrees) {
        self.init(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), altitude: 0,
                  horizontalAccuracy: 0, verticalAccuracy: -1, timestamp: Date())
    }

    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance,
                            horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            timestamp: Date) {
        self.init(coordinate: coordinate, altitude: altitude, horizontalAccuracy: hAccuracy, verticalAccuracy: vAccuracy,
                  course: -1, courseAccuracy: -1, speed: -1, speedAccuracy: -1, timestamp: timestamp)
    }

    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance,
                            horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            course: CLLocationDirection, speed: CLLocationSpeed, timestamp: Date) {
        self.init(coordinate: coordinate, altitude: altitude, horizontalAccuracy: hAccuracy, verticalAccuracy: vAccuracy,
                  course: course, courseAccuracy: -1, speed: speed, speedAccuracy: -1, timestamp: timestamp)
    }

    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance,
                            horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            course: CLLocationDirection, courseAccuracy: CLLocationDirectionAccuracy, speed: CLLocationSpeed,
                            speedAccuracy: CLLocationSpeedAccuracy, timestamp: Date) {
        self.init(coordinate: coordinate, altitude: altitude, horizontalAccuracy: hAccuracy, verticalAccuracy: vAccuracy,
                  course: course, courseAccuracy: courseAccuracy, speed: speed, speedAccuracy: speedAccuracy,
                  timestamp: timestamp, sourceInfo: CLLocationSourceInformation())
    }

    public init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance,
                horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                course: CLLocationDirection, courseAccuracy: CLLocationDirectionAccuracy, speed: CLLocationSpeed,
                speedAccuracy: CLLocationSpeedAccuracy, timestamp: Date, sourceInfo: CLLocationSourceInformation) {
        self.coordinate = coordinate
        self.altitude = altitude
        ellipsoidalAltitude = altitude
        horizontalAccuracy = hAccuracy
        verticalAccuracy = vAccuracy
        self.course = course
        self.courseAccuracy = courseAccuracy
        self.speed = speed
        self.speedAccuracy = speedAccuracy
        self.timestamp = timestamp
        sourceInformation = sourceInfo
    }

    public override convenience init() {
        self.init(latitude: 0, longitude: 0)
    }

    /// The distance over the earth's surface (the WGS 84 ellipsoid) to another location, in meters, ignoring
    /// altitude.
    open func distance(from location: CLLocation) -> CLLocationDistance {
        Geodesy.distance(coordinate, location.coordinate)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CLLocation(coordinate: coordinate, altitude: altitude, horizontalAccuracy: horizontalAccuracy,
                              verticalAccuracy: verticalAccuracy, course: course, courseAccuracy: courseAccuracy, speed: speed,
                              speedAccuracy: speedAccuracy, timestamp: timestamp,
                              sourceInfo: sourceInformation ?? CLLocationSourceInformation())
        copy.ellipsoidalAltitude = ellipsoidalAltitude
        copy.floor = floor
        return copy
    }

    open override var description: String {
        func signed(_ value: Double) -> String { String(format: "%+.8f", value) }
        return "<\(signed(coordinate.latitude)),\(signed(coordinate.longitude))> +/- "
            + String(format: "%.2fm (speed %.2f mps / course %.2f) @ ", horizontalAccuracy, speed, course)
            + "\(timestamp)"
    }
}

extension CLLocation {
    /// A location from a platform fix. A value Android reports without its accuracy gets an accuracy of -1, unknown,
    /// as an accuracy of 0 would claim it exact.
    convenience init(fix: LocationFix) {
        func accuracy(_ value: Double?, _ accuracy: Double?) -> Double {
            guard value != nil, let accuracy, accuracy >= 0 else { return -1 }
            return accuracy
        }
        self.init(coordinate: CLLocationCoordinate2D(latitude: fix.latitude, longitude: fix.longitude), altitude: fix.altitude ?? 0,
                  horizontalAccuracy: fix.horizontalAccuracy, verticalAccuracy: accuracy(fix.altitude, fix.verticalAccuracy),
                  course: fix.course ?? -1, courseAccuracy: accuracy(fix.course, fix.courseAccuracy),
                  speed: fix.speed ?? -1, speedAccuracy: accuracy(fix.speed, fix.speedAccuracy),
                  timestamp: Date(timeIntervalSince1970: fix.timestamp),
                  sourceInfo: CLLocationSourceInformation(softwareSimulationState: fix.isSimulated, andExternalAccessoryState: false))
    }
}
