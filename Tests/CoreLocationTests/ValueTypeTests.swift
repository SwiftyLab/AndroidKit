import Foundation
import Testing
import UIKitPlatform
@testable import CoreLocation

// Conformances an app may add itself (with @retroactive, from outside the package): they must not clash with the
// module's own.
extension CLLocationCoordinate2D: Equatable {}
public func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
    lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
}

extension CLLocationCoordinate2D: Codable {
    enum CodingKeys: String, CodingKey { case lat, lng }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        latitude = try container.decode(Double.self, forKey: .lat)
        longitude = try container.decode(Double.self, forKey: .lng)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(latitude, forKey: .lat)
        try container.encode(longitude, forKey: .lng)
    }
}

@Suite struct CoordinateTests {
    @Test func defaultsToZeroAndValidates() {
        let origin = CLLocationCoordinate2D()
        #expect(origin.latitude == 0 && origin.longitude == 0)
        #expect(CLLocationCoordinate2DIsValid(origin))
        #expect(CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 90, longitude: -180)))
        #expect(!CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 90.1, longitude: 0)))
        #expect(!CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 0, longitude: 180.5)))
        #expect(!CLLocationCoordinate2DIsValid(kCLLocationCoordinate2DInvalid))
        #expect(CLLocationCoordinate2DMake(1, 2) == CLLocationCoordinate2D(latitude: 1, longitude: 2))
    }

    @Test func appConformancesWork() throws {
        let coordinate = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        let data = try JSONEncoder().encode(coordinate)
        #expect(try JSONDecoder().decode(CLLocationCoordinate2D.self, from: data) == coordinate)
    }

    @Test func accuracyConstants() {
        #expect(kCLLocationAccuracyBestForNavigation < kCLLocationAccuracyBest)
        #expect(kCLLocationAccuracyBest < kCLLocationAccuracyNearestTenMeters)
        #expect(kCLLocationAccuracyHundredMeters == 100 && kCLLocationAccuracyKilometer == 1000)
        #expect(kCLDistanceFilterNone < 0)
    }
}

@Suite struct LocationTests {
    @Test func latitudeLongitudeInitializerDefaults() {
        let before = Date()
        let location = CLLocation(latitude: 10, longitude: 20)
        #expect(location.coordinate == CLLocationCoordinate2D(latitude: 10, longitude: 20))
        #expect(location.altitude == 0)
        #expect(location.horizontalAccuracy == 0)
        #expect(location.verticalAccuracy < 0)
        #expect(location.speed < 0 && location.course < 0)
        #expect(location.timestamp >= before)
        #expect(location.floor == nil)
    }

    @Test func fullInitializerKeepsValues() {
        let date = Date(timeIntervalSince1970: 1_000)
        let location = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2), altitude: 30,
                                  horizontalAccuracy: kCLLocationAccuracyNearestTenMeters, verticalAccuracy: -1, timestamp: date)
        #expect(location.altitude == 30 && location.ellipsoidalAltitude == 30)
        #expect(location.horizontalAccuracy == 10)
        #expect(location.timestamp == date)
        let moving = CLLocation(coordinate: location.coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
                                course: 45, speed: 3, timestamp: date)
        #expect(moving.course == 45 && moving.speed == 3)
        let copy = moving.copy() as! CLLocation
        #expect(copy !== moving && copy.course == 45 && copy.coordinate == moving.coordinate)
    }

    @Test func distanceFollowsTheEllipsoid() {
        let origin = CLLocation(latitude: 0, longitude: 0)
        // One degree along the equator and along a meridian on WGS 84.
        #expect(abs(origin.distance(from: CLLocation(latitude: 0, longitude: 1)) - 111_319.49) < 0.1)
        #expect(abs(origin.distance(from: CLLocation(latitude: 1, longitude: 0)) - 110_574.39) < 0.1)
        #expect(origin.distance(from: origin) == 0)
        let a = CLLocation(latitude: 40.0, longitude: -74.0), b = CLLocation(latitude: 34.0, longitude: -118.0)
        #expect(abs(a.distance(from: b) - b.distance(from: a)) < 0.001)
        #expect(abs(a.distance(from: b) - 3_950_000) < 50_000)
        // Nearly antipodal points: no convergence, the great-circle answer instead (about half the circumference).
        let far = origin.distance(from: CLLocation(latitude: 0.5, longitude: 179.7))
        #expect(far > 19_900_000 && far < 20_100_000)
    }

    @Test func fromAPlatformFix() {
        let location = CLLocation(fix: LocationFix(latitude: 3, longitude: 4, horizontalAccuracy: 8, timestamp: 100, isSimulated: true))
        #expect(location.coordinate.latitude == 3)
        #expect(location.verticalAccuracy < 0 && location.speed < 0 && location.course < 0)
        #expect(location.timestamp == Date(timeIntervalSince1970: 100))
        #expect(location.sourceInformation?.isSimulatedBySoftware == true)
    }

    @Test func valuesWithoutAnAccuracyAreMarkedUnknown() {
        let bare = CLLocation(fix: LocationFix(latitude: 1, longitude: 2, altitude: 30, horizontalAccuracy: 5, speed: 2, course: 90,
                                               timestamp: 0))
        #expect(bare.altitude == 30 && bare.speed == 2 && bare.course == 90)
        #expect(bare.verticalAccuracy == -1 && bare.speedAccuracy == -1 && bare.courseAccuracy == -1)
        let measured = CLLocation(fix: LocationFix(latitude: 1, longitude: 2, altitude: 30, horizontalAccuracy: 5, verticalAccuracy: 4,
                                                   speed: 2, speedAccuracy: 0.5, course: 90, courseAccuracy: 10, timestamp: 0))
        #expect(measured.verticalAccuracy == 4 && measured.speedAccuracy == 0.5 && measured.courseAccuracy == 10)
    }
}

@Suite struct ErrorTests {
    @Test func bridgesToNSError() {
        let error = CLError(.network) as NSError
        #expect(error.domain == kCLErrorDomain)
        #expect(error.code == CLError.network.rawValue)
        #expect(CLError.denied.rawValue == 1 && CLError.headingFailure.rawValue == 3 && CLError.geocodeCanceled.rawValue == 10)
        #expect(CLError(.denied).code == .denied)
        #expect(CLError(.denied) == CLError(.denied))
    }

    @Test func matchesInCatchClauses() {
        func thrower(_ error: any Error) throws { throw error }
        var matched = false
        do { try thrower(CLError(.denied)) } catch CLError.denied { matched = true } catch {}
        #expect(matched)
        matched = false
        do { try thrower(NSError(domain: kCLErrorDomain, code: 2)) } catch CLError.network { matched = true } catch {}
        #expect(matched)
        #expect(!(CLError.denied ~= NSError(domain: "other", code: 1)))
    }

    @Test func wrapsAnNSError() {
        let error = CLError(_nsError: NSError(domain: kCLErrorDomain, code: 1, userInfo: ["key": "value"]))
        #expect(error.code == .denied)
        #expect(error.userInfo["key"] as? String == "value")
        #expect(CLError(_nsError: NSError(domain: kCLErrorDomain, code: 999)).code == .locationUnknown)
    }

    @Test func authorizationValues() {
        #expect(CLAuthorizationStatus.notDetermined.rawValue == 0)
        #expect(CLAuthorizationStatus.denied.rawValue == 2)
        #expect(CLAuthorizationStatus.authorizedWhenInUse.rawValue == 4)
        func label(_ status: CLAuthorizationStatus) -> String {
            switch status {
            case .notDetermined: return "n"
            case .restricted, .denied: return "d"
            case .authorizedAlways, .authorizedWhenInUse: return "a"
            @unknown default: return "?"
            }
        }
        #expect(label(.authorizedAlways) == "a")
    }
}

@Suite struct RegionAndPlacemarkTests {
    @Test func circularRegion() {
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 10, longitude: 10), radius: 1000, identifier: "spot")
        #expect(region.notifyOnEntry && region.notifyOnExit)
        #expect(region.contains(CLLocationCoordinate2D(latitude: 10.005, longitude: 10)))
        #expect(!region.contains(CLLocationCoordinate2D(latitude: 10.02, longitude: 10)))
        let same = CLCircularRegion(center: CLLocationCoordinate2D(), radius: 5, identifier: "spot")
        #expect(region == same)
        #expect(Set<CLRegion>([region, same]).count == 1)
        #expect(region != CLCircularRegion(center: region.center, radius: 1000, identifier: "other"))
    }

    final class TestPlacemark: CLPlacemark, @unchecked Sendable {
        override var locality: String? { "Overridden" }
    }

    @Test func placemarkCopiesAndSubclasses() {
        let base = CLPlacemark(location: CLLocation(latitude: 1, longitude: 2), name: "Place", locality: "Town",
                               isoCountryCode: "XY", country: "Country")
        let copy = CLPlacemark(placemark: base)
        #expect(copy.name == "Place" && copy.locality == "Town" && copy.isoCountryCode == "XY")
        #expect(copy.location?.coordinate == CLLocationCoordinate2D(latitude: 1, longitude: 2))
        let subclass = TestPlacemark(placemark: base)
        #expect(subclass.locality == "Overridden" && subclass.country == "Country")
        #expect(CLPlacemark(placemark: subclass).locality == "Overridden")
    }

    @Test func placemarkFromAGeocodedAddress() {
        let placemark = CLPlacemark(address: GeocodedAddress(
            latitude: 5, longitude: 6, name: "1 Main St", thoroughfare: "Main St", subThoroughfare: "1", locality: "Town",
            administrativeArea: "State", postalCode: "12345", countryCode: "XY", countryName: "Country", lines: ["1 Main St", "Town"]))
        #expect(placemark.name == "1 Main St")
        #expect(placemark.thoroughfare == "Main St" && placemark.subThoroughfare == "1")
        #expect(placemark.administrativeArea == "State" && placemark.postalCode == "12345")
        #expect(placemark.isoCountryCode == "XY" && placemark.country == "Country")
        #expect(placemark.location?.coordinate == CLLocationCoordinate2D(latitude: 5, longitude: 6))
        let region = placemark.region as? CLCircularRegion
        #expect(region?.identifier == "1 Main St, Town")
        #expect(placemark.areasOfInterest == nil && placemark.timeZone == nil)
    }
}

@Suite struct BeaconAdvertisementTests {
    @Test func peripheralDataHoldsTheBeaconBytes() throws {
        let uuid = try #require(UUID(uuidString: "E2C56DB5-DFFB-48D2-B060-D0F5A71096E0"))
        let region = CLBeaconRegion(uuid: uuid, major: 0x0102, minor: 0x0304, identifier: "beacon")
        let data = try #require(region.peripheralData(withMeasuredPower: -60)["kCBAdvDataAppleBeaconKey"] as? Data)
        #expect(data.count == 21)
        #expect(Array(data.prefix(16)) == withUnsafeBytes(of: uuid.uuid) { Array($0) })
        #expect(Array(data[16..<20]) == [1, 2, 3, 4])
        #expect(Int8(bitPattern: data[20]) == -60)

        let plain = CLBeaconRegion(uuid: uuid, identifier: "any")
        let defaults = try #require(plain.peripheralData(withMeasuredPower: nil)["kCBAdvDataAppleBeaconKey"] as? Data)
        #expect(Array(defaults[16..<20]) == [0, 0, 0, 0])
        #expect(Int8(bitPattern: defaults[20]) == -59)
    }
}
