#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform
#if canImport(AndroidJNIServices)
import AndroidJNIServices
#endif

/// CoreLocation's compass: the NDK's `ASensorManager` on the main looper (sensors.c), and `GeomagneticField`
/// through JNI for the declination.
extension NDKPlatform: HeadingServiceProviding {
    public var headingService: (any HeadingService)? { NDKHeading.shared }
}

/// The heading from the rotation vector sensor, which fuses the magnetometer, accelerometer and gyroscope and
/// estimates its own accuracy; on devices without one, from the accelerometer and magnetometer, smoothed, with
/// the accuracy guessed from the magnetometer's status. Each subscriber gets the heading of its own edge.
final class NDKHeading: HeadingService {
    nonisolated(unsafe) static let shared = NDKHeading()

    private final class Subscription: LocationUpdates {
        let id: Int
        init(id: Int) { self.id = id }
        func stop() { NDKHeading.shared.remove(id) }
    }

    private var subscribers: [Int: (axis: HeadingAxis, handler: (HeadingSample) -> Void)] = [:]
    private var nextID = 0
    /// What `auk_heading_start` started: 2 the rotation vector, 1 the accelerometer, 0 nothing.
    private var mode: Int32 = 0
    private var rotation: [Double]?
    private var rotationAccuracy: Double = -1
    private var gravity: (Double, Double, Double)?
    private var field: (Double, Double, Double)?
    private var fieldStatus: Int32 = -1

    // ASENSOR_STATUS_*
    private static let unreliable: Int32 = 0, low: Int32 = 1, medium: Int32 = 2, high: Int32 = 3

    var isAvailable: Bool { auk_heading_available() != 0 }

    func startUpdates(axis: HeadingAxis, onSample: @escaping (HeadingSample) -> Void) -> (any LocationUpdates)? {
        if subscribers.isEmpty {
            rotation = nil
            gravity = nil
            field = nil
            fieldStatus = -1
            mode = auk_heading_start(50_000, { _, kind, values, count, status in
                NDKHeading.shared.received(kind: kind, values: values, count: Int(count), status: status)
            }, nil)
            guard mode != 0 else { return nil }
        }
        nextID += 1
        subscribers[nextID] = (axis, onSample)
        return Subscription(id: nextID)
    }

    private func remove(_ id: Int) {
        guard subscribers.removeValue(forKey: id) != nil, subscribers.isEmpty else { return }
        auk_heading_stop()
        mode = 0
    }

    func declination(latitude: Double, longitude: Double, altitude: Double, timestamp: Double) -> Double? {
        #if canImport(AndroidJNIServices)
        return JNIGeomagnetic.declination(latitude: latitude, longitude: longitude, altitude: altitude, timestamp: timestamp)
        #else
        return nil
        #endif
    }

    private func received(kind: Int32, values: UnsafePointer<Float>, count: Int, status: Int32) {
        switch kind {
        case 0:
            guard count >= 3 else { return }
            let w = count >= 4 ? Double(values[3]) : nil
            rotation = HeadingMath.rotationMatrix(x: Double(values[0]), y: Double(values[1]), z: Double(values[2]), w: w)
            rotationAccuracy = count >= 5 && values[4] >= 0 ? Double(values[4]) * 180 / .pi : -1
            emit()
        case 1:
            gravity = Self.smooth(gravity, (Double(values[0]), Double(values[1]), Double(values[2])))
        case 2:
            field = Self.smooth(field, (Double(values[0]), Double(values[1]), Double(values[2])))
            fieldStatus = status
            if mode == 1 { emit() }
        default:
            break
        }
    }

    /// A low-pass filter: the accelerometer and magnetometer are noisy.
    private static func smooth(_ old: (Double, Double, Double)?, _ new: (Double, Double, Double)) -> (Double, Double, Double) {
        guard let old else { return new }
        let k = 0.2
        return (old.0 + k * (new.0 - old.0), old.1 + k * (new.1 - old.1), old.2 + k * (new.2 - old.2))
    }

    private func emit() {
        let matrix: [Double]?
        if mode == 2 {
            matrix = rotation
        } else if let gravity, let field {
            matrix = HeadingMath.rotationMatrix(gravity: gravity, field: field)
        } else {
            matrix = nil
        }
        guard let matrix else { return }
        var accuracy = rotationAccuracy
        if mode != 2 || accuracy < 0 {
            switch fieldStatus {
            case Self.high: accuracy = 10
            case Self.medium: accuracy = 20
            case Self.low: accuracy = 40
            default: accuracy = -1
            }
        }
        let raw = field ?? (0, 0, 0)
        let time = Date().timeIntervalSince1970
        let needsCalibration = fieldStatus == Self.unreliable || fieldStatus == Self.low
        for (_, subscriber) in subscribers.sorted(by: { $0.key < $1.key }) {
            guard let heading = HeadingMath.heading(rotation: matrix, axis: subscriber.axis) else { continue }
            subscriber.handler(HeadingSample(magneticHeading: heading, accuracy: accuracy, x: raw.0, y: raw.1, z: raw.2,
                                             timestamp: time, needsCalibration: needsCalibration))
        }
    }
}
#endif
