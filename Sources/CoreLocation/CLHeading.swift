import Foundation

/// Which way the device points, as `CLLocationManager` reports it after `startUpdatingHeading()`: from Android's
/// rotation vector sensor (or its accelerometer and magnetometer), with the true heading from the World Magnetic
/// Model's declination where the device is.
open class CLHeading: NSObject, NSCopying, @unchecked Sendable {
    /// Degrees from magnetic north.
    open private(set) var magneticHeading: CLLocationDirection
    /// Degrees from true north; negative when unknown.
    open private(set) var trueHeading: CLLocationDirection
    /// The largest error in degrees; negative when the heading isn't valid.
    open private(set) var headingAccuracy: CLLocationDirection
    /// The raw geomagnetic field, in microteslas.
    open private(set) var x: Double
    open private(set) var y: Double
    open private(set) var z: Double
    open private(set) var timestamp: Date

    /// AndroidKit's own: iOS makes headings only in the manager.
    public init(magneticHeading: CLLocationDirection, trueHeading: CLLocationDirection, headingAccuracy: CLLocationDirection,
                x: Double = 0, y: Double = 0, z: Double = 0, timestamp: Date = Date()) {
        self.magneticHeading = magneticHeading
        self.trueHeading = trueHeading
        self.headingAccuracy = headingAccuracy
        self.x = x
        self.y = y
        self.z = z
        self.timestamp = timestamp
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        CLHeading(magneticHeading: magneticHeading, trueHeading: trueHeading, headingAccuracy: headingAccuracy,
                  x: x, y: y, z: z, timestamp: timestamp)
    }
}

/// A heading filter that lets every change through.
public let kCLHeadingFilterNone: CLLocationDegrees = -1
