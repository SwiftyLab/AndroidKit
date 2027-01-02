// GeoJSON (RFC 7946) decoding into MapKit's shapes, the multi-shapes it needs, geodesic polylines and the gradient
// polyline renderer. All pure Swift.

import Foundation
import CoreLocation
import UIKit

/// Something a GeoJSON document decodes to: a feature, or a shape.
public protocol MKGeoJSONObject: NSObjectProtocol {}

extension MKPointAnnotation: MKGeoJSONObject {}
extension MKMultiPoint: MKGeoJSONObject {}

/// A GeoJSON feature: its shapes, identifier and properties.
open class MKGeoJSONFeature: NSObject, MKGeoJSONObject, @unchecked Sendable {
    open private(set) var identifier: String?
    /// The feature's `properties` object as JSON, nil when it had none.
    open private(set) var properties: Data?
    open private(set) var geometry: [any MKShape & MKGeoJSONObject]

    init(identifier: String?, properties: Data?, geometry: [any MKShape & MKGeoJSONObject]) {
        self.identifier = identifier
        self.properties = properties
        self.geometry = geometry
        super.init()
    }
}

/// Decodes GeoJSON: a feature collection gives its features, a feature itself, and a geometry its shapes (a
/// geometry collection one shape per member). Points become `MKPointAnnotation`s, multi-points `MKMultiPoint`s,
/// lines `MKPolyline`s, polygons `MKPolygon`s (the first ring outside, the others holes) and the multi forms
/// `MKMultiPolyline` and `MKMultiPolygon`.
open class MKGeoJSONDecoder: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// Throws `MKError.decodingFailed` for anything that isn't GeoJSON.
    open func decode(_ data: Data) throws -> [any MKGeoJSONObject] {
        guard let object = try? JSONSerialization.jsonObject(with: data), let dictionary = object as? [String: Any] else {
            throw MKError(.decodingFailed)
        }
        return try objects(dictionary)
    }

    private func objects(_ object: [String: Any]) throws -> [any MKGeoJSONObject] {
        switch object["type"] as? String {
        case "FeatureCollection":
            guard let features = object["features"] as? [[String: Any]] else { throw MKError(.decodingFailed) }
            return try features.map(feature)
        case "Feature":
            return [try feature(object)]
        default:
            return try shapes(object)
        }
    }

    private func feature(_ object: [String: Any]) throws -> MKGeoJSONFeature {
        guard object["type"] as? String == "Feature" else { throw MKError(.decodingFailed) }
        var identifier: String?
        if let id = object["id"] as? String { identifier = id } else if let id = object["id"] as? NSNumber { identifier = id.stringValue }
        var properties: Data?
        if let value = object["properties"], !(value is NSNull) {
            properties = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        }
        var geometry: [any MKShape & MKGeoJSONObject] = []
        if let value = object["geometry"] as? [String: Any] { geometry = try shapes(value) }
        return MKGeoJSONFeature(identifier: identifier, properties: properties, geometry: geometry)
    }

    private func shapes(_ object: [String: Any]) throws -> [any MKShape & MKGeoJSONObject] {
        let type = object["type"] as? String
        if type == "GeometryCollection" {
            guard let members = object["geometries"] as? [[String: Any]] else { throw MKError(.decodingFailed) }
            return try members.flatMap(shapes)
        }
        let coordinates = object["coordinates"]
        switch type {
        case "Point":
            return [MKPointAnnotation(coordinate: try position(coordinates))]
        case "MultiPoint":
            return [MKMultiPoint(_points: try positions(coordinates).map(MKMapPoint.init))]
        case "LineString":
            return [MKPolyline(coordinates: try positions(coordinates))]
        case "MultiLineString":
            guard let lines = coordinates as? [Any] else { throw MKError(.decodingFailed) }
            return [MKMultiPolyline(try lines.map { MKPolyline(coordinates: try positions($0)) })]
        case "Polygon":
            return [try polygon(coordinates)]
        case "MultiPolygon":
            guard let polygons = coordinates as? [Any] else { throw MKError(.decodingFailed) }
            return [MKMultiPolygon(try polygons.map(polygon))]
        default:
            throw MKError(.decodingFailed)
        }
    }

    private func polygon(_ value: Any?) throws -> MKPolygon {
        guard let rings = value as? [Any], let outer = rings.first else { throw MKError(.decodingFailed) }
        let holes = try rings.dropFirst().map { MKPolygon(coordinates: try positions($0)) }
        return MKPolygon(coordinates: try positions(outer), interiorPolygons: holes.isEmpty ? nil : holes)
    }

    /// GeoJSON positions are longitude first.
    private func position(_ value: Any?) throws -> CLLocationCoordinate2D {
        guard let numbers = value as? [NSNumber], numbers.count >= 2 else { throw MKError(.decodingFailed) }
        return CLLocationCoordinate2D(latitude: numbers[1].doubleValue, longitude: numbers[0].doubleValue)
    }

    private func positions(_ value: Any?) throws -> [CLLocationCoordinate2D] {
        guard let list = value as? [Any] else { throw MKError(.decodingFailed) }
        return try list.map(position)
    }
}

// MARK: Multi-shapes

/// Several polylines as one overlay.
open class MKMultiPolyline: MKShape, MKOverlay, MKGeoJSONObject, @unchecked Sendable {
    open private(set) var polylines: [MKPolyline]

    public init(_ polylines: [MKPolyline]) {
        self.polylines = polylines
        super.init()
    }

    open var boundingMapRect: MKMapRect { polylines.reduce(MKMapRect.null) { $0.union($1.boundingMapRect) } }

    open override var coordinate: CLLocationCoordinate2D {
        let b = boundingMapRect
        return b.isNull ? kCLLocationCoordinate2DInvalid : MKMapPoint(x: b.midX, y: b.midY).coordinate
    }
}

/// Several polygons as one overlay.
open class MKMultiPolygon: MKShape, MKOverlay, MKGeoJSONObject, @unchecked Sendable {
    open private(set) var polygons: [MKPolygon]

    public init(_ polygons: [MKPolygon]) {
        self.polygons = polygons
        super.init()
    }

    open var boundingMapRect: MKMapRect { polygons.reduce(MKMapRect.null) { $0.union($1.boundingMapRect) } }

    open override var coordinate: CLLocationCoordinate2D {
        let b = boundingMapRect
        return b.isNull ? kCLLocationCoordinate2DInvalid : MKMapPoint(x: b.midX, y: b.midY).coordinate
    }
}

/// Draws a multi-polyline's lines.
open class MKMultiPolylineRenderer: MKOverlayPathRenderer {
    public init(multiPolyline: MKMultiPolyline) { super.init(overlay: multiPolyline) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var multiPolyline: MKMultiPolyline { overlay as! MKMultiPolyline }

    open override func createPath() {
        let path = CGMutablePath()
        for line in (overlay as? MKMultiPolyline)?.polylines ?? [] { _path(through: line._points, closed: false, into: path) }
        self.path = path
    }
}

/// Draws a multi-polygon's polygons, with their holes.
open class MKMultiPolygonRenderer: MKOverlayPathRenderer {
    public init(multiPolygon: MKMultiPolygon) { super.init(overlay: multiPolygon) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var multiPolygon: MKMultiPolygon { overlay as! MKMultiPolygon }
    override var _fillRule: CGPathFillRule { .evenOdd }

    open override func createPath() {
        let path = CGMutablePath()
        for polygon in (overlay as? MKMultiPolygon)?.polygons ?? [] {
            _path(through: polygon._points, closed: true, into: path)
            for hole in polygon.interiorPolygons ?? [] { _path(through: hole._points, closed: true, into: path) }
        }
        self.path = path
    }
}

// MARK: Geodesic polyline

/// A polyline that follows the shortest path over the earth between its points: each segment is split into
/// points along the great circle, so it curves on the flat map.
open class MKGeodesicPolyline: MKPolyline, @unchecked Sendable {
    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int) {
        let coordinates = UnsafeBufferPointer(start: points, count: count).map(\.coordinate)
        self.init(_points: Self._geodesic(coordinates).map(MKMapPoint.init))
    }

    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) {
        self.init(_points: Self._geodesic(Array(UnsafeBufferPointer(start: coords, count: count))).map(MKMapPoint.init))
    }

    /// The coordinates with points every 100 km or so along each great circle segment, on a sphere.
    static func _geodesic(_ coordinates: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        guard coordinates.count > 1 else { return coordinates }
        var result = [coordinates[0]]
        for (a, b) in zip(coordinates, coordinates.dropFirst()) {
            let φ1 = a.latitude * .pi / 180, λ1 = a.longitude * .pi / 180
            let φ2 = b.latitude * .pi / 180, λ2 = b.longitude * .pi / 180
            let d = 2 * asin(min(1, (pow(sin((φ2 - φ1) / 2), 2) + cos(φ1) * cos(φ2) * pow(sin((λ2 - λ1) / 2), 2)).squareRoot()))
            let steps = max(1, Int(d * 6_371 / 100))
            guard d > 1e-12 else { result.append(b); continue }
            for i in 1...steps {
                let f = Double(i) / Double(steps)
                let A = sin((1 - f) * d) / sin(d), B = sin(f * d) / sin(d)
                let x = A * cos(φ1) * cos(λ1) + B * cos(φ2) * cos(λ2)
                let y = A * cos(φ1) * sin(λ1) + B * cos(φ2) * sin(λ2)
                let z = A * sin(φ1) + B * sin(φ2)
                result.append(CLLocationCoordinate2D(latitude: atan2(z, (x * x + y * y).squareRoot()) * 180 / .pi,
                                                     longitude: atan2(y, x) * 180 / .pi))
            }
        }
        return result
    }
}

// MARK: Gradient polyline

/// A polyline stroked with colors that change along it.
open class MKGradientPolylineRenderer: MKPolylineRenderer {
    open private(set) var colors: [UIColor] = []
    /// Where each color sits along the line, from 0 to 1.
    open private(set) var locations: [CGFloat] = []

    /// The colors at the locations (evenly spread when the counts differ).
    open func setColors(_ colors: [UIColor], locations: [CGFloat]) {
        self.colors = colors
        self.locations = locations.count == colors.count ? locations
            : colors.indices.map { colors.count > 1 ? CGFloat($0) / CGFloat(colors.count - 1) : 0 }
        setNeedsDisplay()
    }

    /// The color at a fraction of the way along the line.
    func _color(at fraction: CGFloat) -> UIColor {
        guard let first = colors.first else { return strokeColor ?? .clear }
        guard let upper = locations.firstIndex(where: { $0 >= fraction }) else { return colors[colors.count - 1] }
        guard upper > 0 else { return first }
        let lower = upper - 1
        let span = locations[upper] - locations[lower]
        let t = span > 0 ? (fraction - locations[lower]) / span : 0
        var a = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0)), b = a
        colors[lower].getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        colors[upper].getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(red: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t, blue: a.2 + (b.2 - a.2) * t,
                       alpha: a.3 + (b.3 - a.3) * t)
    }

    open override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard !colors.isEmpty, lineWidth > 0, let line = overlay as? MKMultiPoint, line._points.count > 1 else {
            return super.draw(mapRect, zoomScale: zoomScale, in: context)
        }
        let points = line._points.map { point(for: $0) }
        let fractions = line.locations(at: IndexSet(integersIn: 0..<points.count))
        context.saveGState()
        context.setAlpha(alpha)
        context.setBlendMode(blendMode)
        applyStrokeProperties(to: context, atZoomScale: zoomScale)
        for i in 1..<points.count {
            let middle = (fractions[i - 1] + fractions[i]) / 2
            guard middle >= strokeStart, middle <= strokeEnd else { continue }
            context.setStrokeColor(_color(at: middle).cgColor)
            context.move(to: points[i - 1])
            context.addLine(to: points[i])
            context.strokePath()
        }
        context.restoreGState()
    }
}
