// MapKit's flat map: the Web Mercator projection of the whole world onto a square of 2^28 map points a side, the
// coordinate regions and spans on top of it, and the conversions between them. Pure value math, no UIKit.

import Foundation
import CoreLocation

/// WGS 84's semi-major axis (equatorial radius) in meters, and its first eccentricity squared.
let _mkEarthRadius = 6_378_137.0
let _mkEccentricitySquared = 0.00669437999014
/// Map points on each side of the world square.
let _mkWorldSide = 268_435_456.0
/// Web Mercator stops at the latitude where the world is square.
let _mkMaxLatitude = 85.05112877980659

// MARK: - Points, sizes and rects

/// A point on the flat map, in map points: x grows east from 180° W, y grows south from about 85° N.
/// Not `Equatable`, as on iOS.
public struct MKMapPoint: Sendable {
    public var x: Double
    public var y: Double

    public init() {
        x = 0
        y = 0
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    /// The point a coordinate projects to; latitudes beyond about ±85° land on the map's top or bottom edge.
    public init(_ coordinate: CLLocationCoordinate2D) {
        let latitude = min(max(coordinate.latitude, -_mkMaxLatitude), _mkMaxLatitude) * .pi / 180
        x = (coordinate.longitude + 180) / 360 * _mkWorldSide
        y = (1 - log(tan(latitude) + 1 / cos(latitude)) / .pi) / 2 * _mkWorldSide
    }

    /// The coordinate the point projects from. x outside the world wraps around in longitude.
    public var coordinate: CLLocationCoordinate2D {
        let latitude = atan(sinh(.pi * (1 - 2 * y / _mkWorldSide))) * 180 / .pi
        var longitude = x / _mkWorldSide * 360 - 180
        if longitude < -180 || longitude > 180 {
            longitude = (longitude + 180).truncatingRemainder(dividingBy: 360)
            if longitude < 0 { longitude += 360 }
            longitude -= 180
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Meters along the ground to another point.
    public func distance(to other: MKMapPoint) -> CLLocationDistance { MKMetersBetweenMapPoints(self, other) }
}

public struct MKMapSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init() {
        width = 0
        height = 0
    }

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    /// The size of the whole flat map.
    public static let world = MKMapSize(width: _mkWorldSide, height: _mkWorldSide)
}

/// A rectangle on the flat map. `null` (at infinity) means no rect, as `CGRect.null` does.
public struct MKMapRect: Equatable, Sendable {
    public var origin: MKMapPoint
    public var size: MKMapSize

    public init() {
        origin = MKMapPoint()
        size = MKMapSize()
    }

    public init(origin: MKMapPoint, size: MKMapSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        origin = MKMapPoint(x: x, y: y)
        size = MKMapSize(width: width, height: height)
    }

    public static func == (lhs: MKMapRect, rhs: MKMapRect) -> Bool {
        lhs.origin.x == rhs.origin.x && lhs.origin.y == rhs.origin.y && lhs.size == rhs.size
    }

    /// The whole flat map.
    public static let world = MKMapRect(origin: MKMapPoint(), size: .world)
    /// No rect: what an intersection of disjoint rects gives, and the identity of `union`.
    public static let null = MKMapRect(x: .infinity, y: .infinity, width: 0, height: 0)

    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public var width: Double { size.width }
    public var height: Double { size.height }

    public var isNull: Bool { origin.x.isInfinite || origin.y.isInfinite }
    /// Null, or without area.
    public var isEmpty: Bool { isNull || size.width == 0 || size.height == 0 }

    /// Whether the rect crosses the antimeridian (its right edge is east of the world's).
    public var spans180thMeridian: Bool { !isNull && maxX > _mkWorldSide }

    /// The part of a rect that crosses the antimeridian, moved back onto the world; null if none does.
    public var remainder: MKMapRect {
        guard spans180thMeridian else { return .null }
        let part = intersection(MKMapRect(x: _mkWorldSide, y: 0, width: _mkWorldSide, height: _mkWorldSide))
        return part.isNull ? .null : part.offsetBy(dx: -_mkWorldSide, dy: 0)
    }

    /// Whether the point is inside; points on the max edges are outside, as for `CGRect`.
    public func contains(_ point: MKMapPoint) -> Bool {
        !isNull && point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY
    }

    public func contains(_ rect: MKMapRect) -> Bool {
        !isNull && !rect.isNull && rect.minX >= minX && rect.maxX <= maxX && rect.minY >= minY && rect.maxY <= maxY
    }

    /// Whether the rects share any point, edges included; a null rect intersects nothing.
    public func intersects(_ rect: MKMapRect) -> Bool { !intersection(rect).isNull }

    public func intersection(_ rect: MKMapRect) -> MKMapRect {
        guard !isNull, !rect.isNull else { return .null }
        let x0 = Swift.max(minX, rect.minX), y0 = Swift.max(minY, rect.minY)
        let x1 = Swift.min(maxX, rect.maxX), y1 = Swift.min(maxY, rect.maxY)
        guard x0 <= x1, y0 <= y1 else { return .null }
        return MKMapRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// The smallest rect containing both; zero-size rects count (unlike `CGRect.union`), null ones don't.
    public func union(_ rect: MKMapRect) -> MKMapRect {
        if isNull { return rect }
        if rect.isNull { return self }
        let x0 = Swift.min(minX, rect.minX), y0 = Swift.min(minY, rect.minY)
        let x1 = Swift.max(maxX, rect.maxX), y1 = Swift.max(maxY, rect.maxY)
        return MKMapRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Shrinks each side by dx and dy (grows with negative values); null if nothing is left.
    public func insetBy(dx: Double, dy: Double) -> MKMapRect {
        guard !isNull else { return self }
        let w = size.width - 2 * dx, h = size.height - 2 * dy
        guard w >= 0, h >= 0 else { return .null }
        return MKMapRect(x: origin.x + dx, y: origin.y + dy, width: w, height: h)
    }

    public func offsetBy(dx: Double, dy: Double) -> MKMapRect {
        guard !isNull else { return self }
        return MKMapRect(x: origin.x + dx, y: origin.y + dy, width: size.width, height: size.height)
    }

    /// Splits off a slice `distance` deep from one edge, as `CGRect.divided(atDistance:from:)` does.
    public func divided(at distance: Double, from edge: CGRectEdge) -> (slice: MKMapRect, remainder: MKMapRect) {
        guard !isNull else { return (.null, .null) }
        switch edge {
        case .minXEdge:
            let d = Swift.min(Swift.max(distance, 0), width)
            return (MKMapRect(x: minX, y: minY, width: d, height: height), MKMapRect(x: minX + d, y: minY, width: width - d, height: height))
        case .maxXEdge:
            let d = Swift.min(Swift.max(distance, 0), width)
            return (MKMapRect(x: maxX - d, y: minY, width: d, height: height), MKMapRect(x: minX, y: minY, width: width - d, height: height))
        case .minYEdge:
            let d = Swift.min(Swift.max(distance, 0), height)
            return (MKMapRect(x: minX, y: minY, width: width, height: d), MKMapRect(x: minX, y: minY + d, width: width, height: height - d))
        case .maxYEdge:
            let d = Swift.min(Swift.max(distance, 0), height)
            return (MKMapRect(x: minX, y: maxY - d, width: width, height: d), MKMapRect(x: minX, y: minY, width: width, height: height - d))
        }
    }
}

/// How many screen points one map point takes up: `MKZoomScale(1)` draws the world 2^28 points wide.
public typealias MKZoomScale = CGFloat

// MARK: - Distances

/// Map points in one meter along the ground at a latitude (the projection stretches toward the poles).
public func MKMapPointsPerMeterAtLatitude(_ latitude: CLLocationDegrees) -> Double {
    let clamped = min(max(latitude, -_mkMaxLatitude), _mkMaxLatitude)
    return _mkWorldSide / (2 * .pi * _mkEarthRadius * cos(clamped * .pi / 180))
}

/// Meters of ground one map point covers at a latitude.
public func MKMetersPerMapPointAtLatitude(_ latitude: CLLocationDegrees) -> CLLocationDistance {
    1 / MKMapPointsPerMeterAtLatitude(latitude)
}

/// The distance between two map points along the ground, in meters (geodesic on WGS 84).
public func MKMetersBetweenMapPoints(_ a: MKMapPoint, _ b: MKMapPoint) -> CLLocationDistance {
    CLLocation._geodesicDistance(a.coordinate, b.coordinate)
}

// MARK: - Coordinate regions

/// The extent of a region in degrees: north to south and east to west.
public struct MKCoordinateSpan: Sendable {
    public var latitudeDelta: CLLocationDegrees
    public var longitudeDelta: CLLocationDegrees

    public init() {
        latitudeDelta = 0
        longitudeDelta = 0
    }

    public init(latitudeDelta: CLLocationDegrees, longitudeDelta: CLLocationDegrees) {
        self.latitudeDelta = latitudeDelta
        self.longitudeDelta = longitudeDelta
    }
}

/// A center coordinate and the span around it.
public struct MKCoordinateRegion: Sendable {
    public var center: CLLocationCoordinate2D
    public var span: MKCoordinateSpan

    public init() {
        center = CLLocationCoordinate2D()
        span = MKCoordinateSpan()
    }

    public init(center: CLLocationCoordinate2D, span: MKCoordinateSpan) {
        self.center = center
        self.span = span
    }

    /// A region spanning the given meters north to south and east to west of the center, measured on the WGS 84
    /// ellipsoid at the center's latitude.
    public init(center centerCoordinate: CLLocationCoordinate2D, latitudinalMeters: CLLocationDistance,
                longitudinalMeters: CLLocationDistance) {
        let phi = centerCoordinate.latitude * .pi / 180
        let w = 1 - _mkEccentricitySquared * sin(phi) * sin(phi)
        // Meters in a degree along the meridian and along the parallel.
        let meridional = _mkEarthRadius * (1 - _mkEccentricitySquared) / pow(w, 1.5) * .pi / 180
        let parallel = _mkEarthRadius * cos(phi) / w.squareRoot() * .pi / 180
        center = centerCoordinate
        span = MKCoordinateSpan(latitudeDelta: latitudinalMeters / meridional,
                                longitudeDelta: parallel > 0 ? longitudinalMeters / parallel : 360)
    }

    /// The region a map rect covers: its center, with the latitudes of its top and bottom edges and the
    /// longitudes of its sides.
    public init(_ rect: MKMapRect) {
        let top = MKMapPoint(x: rect.midX, y: rect.minY).coordinate.latitude
        let bottom = MKMapPoint(x: rect.midX, y: rect.maxY).coordinate.latitude
        center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        span = MKCoordinateSpan(latitudeDelta: top - bottom, longitudeDelta: rect.width / _mkWorldSide * 360)
    }

    /// The map rect around the region: its corners projected, the longitude span kept as width.
    var _mapRect: MKMapRect {
        let top = min(center.latitude + span.latitudeDelta / 2, _mkMaxLatitude)
        let bottom = max(center.latitude - span.latitudeDelta / 2, -_mkMaxLatitude)
        let topLeft = MKMapPoint(CLLocationCoordinate2D(latitude: top, longitude: center.longitude - span.longitudeDelta / 2))
        let bottomRight = MKMapPoint(CLLocationCoordinate2D(latitude: bottom, longitude: center.longitude + span.longitudeDelta / 2))
        let width = span.longitudeDelta / 360 * _mkWorldSide
        return MKMapRect(x: topLeft.x, y: topLeft.y, width: width, height: max(0, bottomRight.y - topLeft.y))
    }

    /// The smallest map rect centered on the center's map point that holds the region: what a map shows for it,
    /// as its center stays the region's center.
    var _mapRectCentered: MKMapRect {
        let rect = _mapRect
        let c = MKMapPoint(center)
        let halfHeight = max(c.y - rect.minY, rect.maxY - c.y, 0)
        return MKMapRect(x: c.x - rect.width / 2, y: c.y - halfHeight, width: rect.width, height: 2 * halfHeight)
    }
}
