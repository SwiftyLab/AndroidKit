import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

/// A compass the tests drive by hand.
final class FakeHeading: HeadingService {
    var isAvailable = true
    var declinationDegrees: Double? = 10
    private(set) var declinationRequests: [(Double, Double)] = []

    final class Updates: LocationUpdates {
        let axis: HeadingAxis
        let onSample: (HeadingSample) -> Void
        private(set) var stopped = false
        init(axis: HeadingAxis, onSample: @escaping (HeadingSample) -> Void) {
            self.axis = axis
            self.onSample = onSample
        }
        func stop() { stopped = true }
    }

    private(set) var started: [Updates] = []
    var active: Updates? { started.last { !$0.stopped } }

    func startUpdates(axis: HeadingAxis, onSample: @escaping (HeadingSample) -> Void) -> (any LocationUpdates)? {
        guard isAvailable else { return nil }
        let updates = Updates(axis: axis, onSample: onSample)
        started.append(updates)
        return updates
    }

    func declination(latitude: Double, longitude: Double, altitude: Double, timestamp: Double) -> Double? {
        declinationRequests.append((latitude, longitude))
        return declinationDegrees
    }

    func send(_ heading: Double, accuracy: Double = 5, calibrate: Bool = false) {
        active?.onSample(HeadingSample(magneticHeading: heading, accuracy: accuracy, x: 1, y: 2, z: 3, timestamp: 1_700_000_000,
                                       needsCalibration: calibrate))
    }
}

final class HeadingDelegate: NSObject, CLLocationManagerDelegate {
    var headings: [CLHeading] = []
    var calibrationAsks = 0
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) { headings.append(newHeading) }
    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        calibrationAsks += 1
        return true
    }
}

extension LocationManagerTests {
    @Suite @MainActor struct HeadingTests {
        private func withCompass(_ body: (FakeHeading, FakeLocation) async throws -> Void) async rethrows {
            try await withFakes { location, _, _ in
                let compass = FakeHeading()
                LocationServicesOverride.heading = compass
                CLLocationManager._lastLocation = nil
                defer {
                    LocationServicesOverride.heading = nil
                    CLLocationManager._lastLocation = nil
                }
                try await body(compass, location)
            }
        }

        @Test func withoutACompassNothingIsReported() async {
            LocationServicesOverride.heading = nil
            #expect(!CLLocationManager.headingAvailable())
            let manager = CLLocationManager(), delegate = HeadingDelegate()
            manager.delegate = delegate
            manager.startUpdatingHeading()
            await drainMainQueue()
            #expect(delegate.headings.isEmpty && manager.heading == nil)
        }

        @Test func reportsHeadingsPastTheFilter() async {
            await withCompass { compass, _ in
                #expect(CLLocationManager.headingAvailable())
                let manager = CLLocationManager(), delegate = HeadingDelegate()
                manager.delegate = delegate
                manager.headingFilter = 5
                manager.startUpdatingHeading()
                #expect(compass.active?.axis == .top)
                compass.send(100)
                compass.send(103)  // within the filter
                compass.send(106)
                compass.send(358)
                compass.send(2)    // 4 degrees across north: within the filter
                #expect(delegate.headings.map(\.magneticHeading) == [100, 106, 358])
                let last = manager.heading
                #expect(last?.headingAccuracy == 5 && last?.x == 1 && last?.y == 2 && last?.z == 3)
                #expect(last?.timestamp == Date(timeIntervalSince1970: 1_700_000_000))
                manager.headingFilter = kCLHeadingFilterNone
                compass.send(359)
                #expect(delegate.headings.count == 4)
                manager.stopUpdatingHeading()
                #expect(compass.active == nil)
                #expect(manager.heading?.magneticHeading == 359)
            }
        }

        @Test func trueHeadingNeedsALocation() async {
            await withCompass { compass, location in
                let manager = CLLocationManager(), delegate = HeadingDelegate()
                manager.delegate = delegate
                manager.headingFilter = kCLHeadingFilterNone
                manager.startUpdatingHeading()
                compass.send(90)
                // Not authorized: nothing is asked for, and there's no true heading.
                #expect(delegate.headings.last?.trueHeading == -1)
                #expect(location.oneShots.isEmpty)

                location.permission = LocationPermission(access: .whileInUse, isPrecise: false)
                _ = manager.authorizationStatus
                compass.send(91)
                #expect(delegate.headings.last?.trueHeading == -1)
                #expect(location.oneShots.count == 1 && location.oneShots.first?.0 == .low)
                location.oneShots.first?.1(.success(fix(48.0, 11.5)))
                compass.send(355)
                #expect(delegate.headings.last?.trueHeading == 5)  // 355 + 10, wrapped
                compass.send(10)
                #expect(delegate.headings.last?.trueHeading == 20)
                // The declination is kept while the device stays put.
                #expect(compass.declinationRequests.count == 1)
                #expect(location.oneShots.count == 1)
                manager.stopUpdatingHeading()
            }
        }

        @Test func asksAboutCalibrationOncePerEpisode() async {
            await withCompass { compass, _ in
                let manager = CLLocationManager(), delegate = HeadingDelegate()
                manager.delegate = delegate
                manager.headingFilter = kCLHeadingFilterNone
                manager.startUpdatingHeading()
                compass.send(10, calibrate: true)
                compass.send(11, calibrate: true)
                #expect(delegate.calibrationAsks == 1)
                compass.send(12)
                compass.send(13, calibrate: true)
                #expect(delegate.calibrationAsks == 2)
                manager.dismissHeadingCalibrationDisplay()
                manager.stopUpdatingHeading()
            }
        }

        @Test func orientationPicksTheEdge() async {
            await withCompass { compass, _ in
                let manager = CLLocationManager()
                manager.startUpdatingHeading()
                manager.headingOrientation = .landscapeLeft
                #expect(compass.active?.axis == .right)
                manager.headingOrientation = .landscapeRight
                #expect(compass.active?.axis == .left)
                manager.headingOrientation = .portraitUpsideDown
                #expect(compass.active?.axis == .bottom)
                manager.headingOrientation = .faceUp
                #expect(compass.active?.axis == .top)
                #expect(compass.started.count == 5)
                manager.stopUpdatingHeading()
                manager.headingOrientation = .portrait
                #expect(compass.started.count == 5)
            }
        }
    }
}

@Suite struct HeadingMathTests {
    private func close(_ a: Double?, _ b: Double, _ tolerance: Double = 0.01) -> Bool {
        guard let a else { return false }
        return HeadingMath.difference(a, b) < tolerance
    }

    /// The rotation vector for a turn of `degrees` about an axis.
    private func rotation(_ degrees: Double, axis: (Double, Double, Double)) -> [Double] {
        let half = degrees * .pi / 360
        return HeadingMath.rotationMatrix(x: axis.0 * sin(half), y: axis.1 * sin(half), z: axis.2 * sin(half), w: cos(half))
    }

    @Test func aZeroSensorEstimateIsntAPerfectHeading() {
        #expect(close(HeadingMath.accuracy(rotationEstimate: .pi / 18, fieldStatus: 1), 10))
        #expect(HeadingMath.accuracy(rotationEstimate: 0, fieldStatus: 3) == 10)
        #expect(HeadingMath.accuracy(rotationEstimate: -1, fieldStatus: 1) == 40)
        #expect(HeadingMath.accuracy(rotationEstimate: nil, fieldStatus: 0) < 0)
    }

    @Test func flatDeviceHeadings() {
        let identity = rotation(0, axis: (0, 0, 1))
        #expect(close(HeadingMath.heading(rotation: identity, axis: .top), 0))
        #expect(close(HeadingMath.heading(rotation: identity, axis: .right), 90))
        #expect(close(HeadingMath.heading(rotation: identity, axis: .bottom), 180))
        #expect(close(HeadingMath.heading(rotation: identity, axis: .left), 270))
        // Turned 30° counterclockwise seen from above (about up): the top points 30° west of north.
        #expect(close(HeadingMath.heading(rotation: rotation(30, axis: (0, 0, 1)), axis: .top), 330))
        // The scalar part is worked out when the sensor leaves it out.
        let half = 45.0 * .pi / 360
        #expect(close(HeadingMath.heading(rotation: HeadingMath.rotationMatrix(x: 0, y: 0, z: sin(half)), axis: .top), 315))
    }

    @Test func uprightDeviceReportsWhereItsBackFaces() {
        // Tilted 90° up about its x axis: the top points up, the back faces north.
        let upright = rotation(90, axis: (1, 0, 0))
        #expect(close(HeadingMath.heading(rotation: upright, axis: .top), 0))
        // Tilted 60° up and turned to face east.
        let tilted = multiply(rotation(-90, axis: (0, 0, 1)), rotation(60, axis: (1, 0, 0)))
        #expect(close(HeadingMath.heading(rotation: tilted, axis: .top), 90))
        // Rolled sideways while flat: the top still decides.
        #expect(close(HeadingMath.heading(rotation: rotation(40, axis: (0, 1, 0)), axis: .top), 0))
    }

    @Test func gravityAndFieldGiveTheRotation() throws {
        // Flat, face up, top pointing north: the field points north and down.
        let flat = try #require(HeadingMath.rotationMatrix(gravity: (0, 0, 9.8), field: (0, 22, -40)))
        #expect(close(HeadingMath.heading(rotation: flat, axis: .top), 0))
        // Top pointing east: north is to the device's left.
        let east = try #require(HeadingMath.rotationMatrix(gravity: (0, 0, 9.8), field: (-22, 0, -40)))
        #expect(close(HeadingMath.heading(rotation: east, axis: .top), 90))
        #expect(HeadingMath.rotationMatrix(gravity: (0, 0, 9.8), field: (0, 0, -40)) == nil)
        #expect(HeadingMath.rotationMatrix(gravity: (0, 0, 0), field: (0, 22, -40)) == nil)
    }

    @Test func angles() {
        #expect(HeadingMath.normalized(-10) == 350)
        #expect(HeadingMath.normalized(725) == 5)
        #expect(HeadingMath.difference(358, 2) == 4)
        #expect(HeadingMath.difference(90, 270) == 180)
    }

    private func multiply(_ a: [Double], _ b: [Double]) -> [Double] {
        var r = [Double](repeating: 0, count: 9)
        for i in 0..<3 { for j in 0..<3 { for k in 0..<3 { r[i * 3 + j] += a[i * 3 + k] * b[k * 3 + j] } } }
        return r
    }
}
