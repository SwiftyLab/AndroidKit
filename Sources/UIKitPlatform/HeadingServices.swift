// The compass: what CoreLocation's heading updates run on. NDKPlatform provides it from the NDK's sensors (the
// rotation vector, else the accelerometer and the magnetometer) and Android's `GeomagneticField` (through JNI) for
// the declination; `LocationServicesOverride.heading` takes precedence, for fakes in tests.

import Foundation

/// The edge of the device whose heading is reported (CoreLocation's `headingOrientation`).
public enum HeadingAxis: Sendable, Equatable {
    /// The top edge (portrait).
    case top
    /// The bottom edge (portrait upside down).
    case bottom
    /// The left edge (landscape, top edge to the right).
    case left
    /// The right edge (landscape, top edge to the left).
    case right
}

/// One compass reading.
public struct HeadingSample: Equatable, Sendable {
    /// Degrees clockwise from magnetic north, 0 up to 360.
    public var magneticHeading: Double
    /// The largest likely error in degrees; negative when unknown.
    public var accuracy: Double
    /// The geomagnetic field along the device's axes, in microteslas.
    public var x: Double
    public var y: Double
    public var z: Double
    /// Seconds since 1970.
    public var timestamp: Double
    /// The magnetometer reports its readings as unreliable: it wants calibrating (moving the device in a figure 8).
    public var needsCalibration: Bool

    public init(magneticHeading: Double, accuracy: Double, x: Double = 0, y: Double = 0, z: Double = 0,
                timestamp: Double, needsCalibration: Bool = false) {
        self.magneticHeading = magneticHeading
        self.accuracy = accuracy
        self.x = x
        self.y = y
        self.z = z
        self.timestamp = timestamp
        self.needsCalibration = needsCalibration
    }
}

/// The device's compass. Called and calling back on the main thread.
public protocol HeadingService: AnyObject {
    /// Whether the device has the sensors for a heading.
    var isAvailable: Bool { get }
    /// Starts reporting the heading of an edge of the device, about 20 times a second. Nil when it couldn't start.
    func startUpdates(axis: HeadingAxis, onSample: @escaping (HeadingSample) -> Void) -> (any LocationUpdates)?
    /// Degrees east of true north that magnetic north lies at a place and time (negative to the west); nil when
    /// unknown. Add it to a magnetic heading for the true heading.
    func declination(latitude: Double, longitude: Double, altitude: Double, timestamp: Double) -> Double?
}

/// A platform with a compass.
public protocol HeadingServiceProviding: AnyObject {
    var headingService: (any HeadingService)? { get }
}

extension LocationServicesOverride {
    nonisolated(unsafe) public static var heading: (any HeadingService)?

    /// The override, else the current platform's.
    public static var currentHeading: (any HeadingService)? {
        heading ?? (Platforms.current as? any HeadingServiceProviding)?.headingService
    }
}

/// The geometry behind a heading. Rotation matrices are 3 × 3, row by row, and turn a vector on the device's axes
/// (x to the right, y to the top, z out of the screen) into one on the world's (east, north, up).
public enum HeadingMath {
    /// The largest likely error of a heading, in degrees: the rotation vector sensor's own estimate (radians) when
    /// it gives a positive one (some devices' fusion reports 0, which isn't a perfect heading), else a guess from
    /// the magnetometer's `ASENSOR_STATUS_*` (3 high, 2 medium, 1 low); negative when neither says.
    public static func accuracy(rotationEstimate: Double?, fieldStatus: Int32) -> Double {
        if let rotationEstimate, rotationEstimate > 0 { return rotationEstimate * 180 / .pi }
        switch fieldStatus {
        case 3: return 10
        case 2: return 20
        case 1: return 40
        default: return -1
        }
    }

    /// The rotation a rotation vector sensor reports: the vector part of a unit quaternion, and its scalar part when
    /// the sensor gives it (else it's worked out).
    public static func rotationMatrix(x: Double, y: Double, z: Double, w: Double? = nil) -> [Double] {
        let w = w ?? (1 - x * x - y * y - z * z).squareRoot().nanToZero
        let xx = 2 * x * x, yy = 2 * y * y, zz = 2 * z * z
        let xy = 2 * x * y, xz = 2 * x * z, yz = 2 * y * z
        let xw = 2 * x * w, yw = 2 * y * w, zw = 2 * z * w
        return [1 - yy - zz, xy - zw, xz + yw,
                xy + zw, 1 - xx - zz, yz - xw,
                xz - yw, yz + xw, 1 - xx - yy]
    }

    /// The rotation from gravity (an accelerometer's reading of a device at rest, pointing up) and the geomagnetic
    /// field; nil when they're too close to parallel (in free fall, or by a strong magnet) to tell.
    public static func rotationMatrix(gravity g: (Double, Double, Double), field m: (Double, Double, Double)) -> [Double]? {
        // East is the field crossed with up; north is up crossed with east.
        var east = (m.1 * g.2 - m.2 * g.1, m.2 * g.0 - m.0 * g.2, m.0 * g.1 - m.1 * g.0)
        let eastLength = (east.0 * east.0 + east.1 * east.1 + east.2 * east.2).squareRoot()
        let gravityLength = (g.0 * g.0 + g.1 * g.1 + g.2 * g.2).squareRoot()
        guard eastLength > 0.1, gravityLength > 0.1 else { return nil }
        east = (east.0 / eastLength, east.1 / eastLength, east.2 / eastLength)
        let up = (g.0 / gravityLength, g.1 / gravityLength, g.2 / gravityLength)
        let north = (up.1 * east.2 - up.2 * east.1, up.2 * east.0 - up.0 * east.2, up.0 * east.1 - up.1 * east.0)
        return [east.0, east.1, east.2, north.0, north.1, north.2, up.0, up.1, up.2]
    }

    /// Degrees clockwise from north that the edge points to, 0 up to 360. The edge's direction is taken along the
    /// ground; the more it tilts up or down, the more the back of the device counts instead, so a device held
    /// upright reports where its back faces. Nil when the rotation says nothing about it.
    public static func heading(rotation r: [Double], axis: HeadingAxis) -> Double? {
        guard r.count == 9 else { return nil }
        let d: (Double, Double)
        switch axis {
        case .top: d = (0, 1)
        case .bottom: d = (0, -1)
        case .left: d = (-1, 0)
        case .right: d = (1, 0)
        }
        // The edge and the back of the device (-z) in the world.
        let edge = (r[0] * d.0 + r[1] * d.1, r[3] * d.0 + r[4] * d.1, r[6] * d.0 + r[7] * d.1)
        let back = (-r[2], -r[5])
        let tilt = abs(edge.2)
        let east = edge.0 + tilt * back.0, north = edge.1 + tilt * back.1
        guard east * east + north * north > 1e-6 else { return nil }
        return normalized(atan2(east, north) * 180 / .pi)
    }

    /// The angle in 0 up to 360.
    public static func normalized(_ degrees: Double) -> Double {
        let value = degrees.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    /// The smallest angle between two headings, in degrees (0 up to 180).
    public static func difference(_ a: Double, _ b: Double) -> Double {
        let d = abs(normalized(a) - normalized(b))
        return min(d, 360 - d)
    }
}

private extension Double {
    var nanToZero: Double { isNaN ? 0 : self }
}
