// Overlays: shapes drawn on the map in map points (polylines, polygons, circles) and the renderers that draw
// them.

import Foundation
import CoreLocation
import UIKit

/// An annotation with an area, which the map draws through a renderer instead of a view.
public protocol MKOverlay: MKAnnotation {
    /// The overlay's center, more or less: where an annotation for it would go.
    var coordinate: CLLocationCoordinate2D { get }
    /// The map rect the overlay draws in.
    var boundingMapRect: MKMapRect { get }
    /// Whether the overlay draws over every part of the map, so the base map needn't be drawn under it.
    var canReplaceMapContent: Bool { get }
    func intersects(_ mapRect: MKMapRect) -> Bool
}

extension MKOverlay {
    public var canReplaceMapContent: Bool { false }
    public func intersects(_ mapRect: MKMapRect) -> Bool { boundingMapRect.intersects(mapRect) }
}

/// Where overlays draw: over the roads (under labels on iOS), or over everything. Android's raster tiles have
/// their labels baked in, so both draw over the tiles.
public enum MKOverlayLevel: Int, Sendable {
    case aboveRoads = 0
    case aboveLabels = 1
}

// MARK: - Shapes

/// A shape made of map points.
open class MKMultiPoint: MKShape, @unchecked Sendable {
    let _points: [MKMapPoint]

    public override init() {
        _points = []
        super.init()
    }

    init(_points points: [MKMapPoint]) {
        _points = points
        super.init()
    }

    open var pointCount: Int { _points.count }

    /// The shape's points; valid for `pointCount` elements while the shape lives. Every call returns the same
    /// buffer, made the first time.
    open func points() -> UnsafeMutablePointer<MKMapPoint> {
        _bufferLock.withLock {
            if let buffer = _buffer { return buffer }
            let buffer = UnsafeMutablePointer<MKMapPoint>.allocate(capacity: max(_points.count, 1))
            buffer.initialize(from: _points, count: _points.count)
            _buffer = buffer
            return buffer
        }
    }

    private let _bufferLock = NSLock()
    private var _buffer: UnsafeMutablePointer<MKMapPoint>?
    deinit {
        guard let buffer = _buffer else { return }
        buffer.deinitialize(count: _points.count)
        buffer.deallocate()
    }

    /// Copies the coordinates of the points in `range` to `coords`.
    open func getCoordinates(_ coords: UnsafeMutablePointer<CLLocationCoordinate2D>, range: NSRange) {
        for (i, index) in (range.location..<(range.location + range.length)).enumerated() where index < _points.count {
            coords[i] = _points[index].coordinate
        }
    }

    /// The fraction of the way along the shape at which the point at `index` sits.
    open func location(atPointIndex index: Int) -> CGFloat {
        locations(at: IndexSet(integer: index)).first ?? 0
    }

    /// The fraction of the way along the shape at which each of the given points sits.
    open func locations(at indexes: IndexSet) -> [CGFloat] {
        guard _points.count > 1 else { return indexes.map { _ in 0 } }
        var lengths = [0.0]
        for i in 1..<_points.count {
            let a = _points[i - 1], b = _points[i]
            lengths.append(lengths[i - 1] + ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot())
        }
        let total = lengths.last ?? 0
        return indexes.map { total > 0 && $0 < lengths.count ? CGFloat(lengths[$0] / total) : 0 }
    }

    var _bounds: MKMapRect {
        _points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize())) }
    }

    open override var coordinate: CLLocationCoordinate2D {
        let b = _bounds
        return b.isNull ? kCLLocationCoordinate2DInvalid : MKMapPoint(x: b.midX, y: b.midY).coordinate
    }
}

/// An open line through map points.
open class MKPolyline: MKMultiPoint, MKOverlay, @unchecked Sendable {
    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int) {
        self.init(_points: Array(UnsafeBufferPointer(start: points, count: count)))
    }

    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) {
        self.init(_points: UnsafeBufferPointer(start: coords, count: count).map { MKMapPoint($0) })
    }

    /// Android addition: from an array, without a pointer.
    public convenience init(coordinates: [CLLocationCoordinate2D]) {
        self.init(_points: coordinates.map { MKMapPoint($0) })
    }

    open var boundingMapRect: MKMapRect { _bounds }
}

/// A closed shape, which may have holes (`interiorPolygons`).
open class MKPolygon: MKMultiPoint, MKOverlay, @unchecked Sendable {
    public private(set) var interiorPolygons: [MKPolygon]?

    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int) {
        self.init(_points: Array(UnsafeBufferPointer(start: points, count: count)))
    }

    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int, interiorPolygons: [MKPolygon]?) {
        self.init(_points: Array(UnsafeBufferPointer(start: points, count: count)))
        self.interiorPolygons = interiorPolygons
    }

    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) {
        self.init(_points: UnsafeBufferPointer(start: coords, count: count).map { MKMapPoint($0) })
    }

    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int, interiorPolygons: [MKPolygon]?) {
        self.init(_points: UnsafeBufferPointer(start: coords, count: count).map { MKMapPoint($0) })
        self.interiorPolygons = interiorPolygons
    }

    /// Android addition: from an array, without a pointer.
    public convenience init(coordinates: [CLLocationCoordinate2D], interiorPolygons: [MKPolygon]? = nil) {
        self.init(_points: coordinates.map { MKMapPoint($0) })
        self.interiorPolygons = interiorPolygons
    }

    open var boundingMapRect: MKMapRect { _bounds }
}

/// A circle of a radius in meters around a coordinate.
open class MKCircle: MKShape, MKOverlay, @unchecked Sendable {
    private let _center: CLLocationCoordinate2D
    public let radius: CLLocationDistance

    public init(center coord: CLLocationCoordinate2D, radius: CLLocationDistance) {
        _center = coord
        self.radius = radius
        super.init()
    }

    /// The circle that encloses a map rect.
    public convenience init(mapRect: MKMapRect) {
        let center = MKMapPoint(x: mapRect.midX, y: mapRect.midY)
        let radius = MKMetersBetweenMapPoints(center, MKMapPoint(x: mapRect.maxX, y: mapRect.maxY))
        self.init(center: center.coordinate, radius: radius)
    }

    open override var coordinate: CLLocationCoordinate2D { _center }

    open var boundingMapRect: MKMapRect {
        let center = MKMapPoint(_center)
        let r = radius * MKMapPointsPerMeterAtLatitude(_center.latitude)
        return MKMapRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
    }
}

// MARK: - Renderers

/// Draws an overlay. Subclasses override `draw(_:zoomScale:in:)`, which draws in map points relative to the
/// overlay's bounding rect (see `point(for:)`), with `zoomScale` screen points per map point.
open class MKOverlayRenderer: NSObject {
    public let overlay: any MKOverlay
    open var alpha: CGFloat = 1 { didSet { setNeedsDisplay() } }
    /// How the overlay's drawing combines with what's under it.
    open var blendMode: CGBlendMode = .normal { didSet { setNeedsDisplay() } }
    open var contentScaleFactor: CGFloat { 1 }
    weak var _host: UIView?

    public init(overlay: any MKOverlay) {
        self.overlay = overlay
        super.init()
    }

    /// The renderer's drawing point for a map point: relative to the overlay's bounding rect's origin.
    open func point(for mapPoint: MKMapPoint) -> CGPoint {
        let origin = overlay.boundingMapRect.origin
        return CGPoint(x: mapPoint.x - origin.x, y: mapPoint.y - origin.y)
    }

    open func mapPoint(for point: CGPoint) -> MKMapPoint {
        let origin = overlay.boundingMapRect.origin
        return MKMapPoint(x: Double(point.x) + origin.x, y: Double(point.y) + origin.y)
    }

    open func rect(for mapRect: MKMapRect) -> CGRect {
        let p = point(for: mapRect.origin)
        return CGRect(x: p.x, y: p.y, width: mapRect.width, height: mapRect.height)
    }

    open func mapRect(for rect: CGRect) -> MKMapRect {
        let p = mapPoint(for: rect.origin)
        return MKMapRect(origin: p, size: MKMapSize(width: Double(rect.width), height: Double(rect.height)))
    }

    open func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool { true }

    open func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {}

    open func setNeedsDisplay() { _hostNeedsDisplay() }
    open func setNeedsDisplay(_ mapRect: MKMapRect) { _hostNeedsDisplay() }
    open func setNeedsDisplay(_ mapRect: MKMapRect, zoomScale: MKZoomScale) { _hostNeedsDisplay() }

    private func _hostNeedsDisplay() {
        guard let host = _host else { return }
        if Thread.isMainThread { MainActor.assumeIsolated { host.setNeedsDisplay() } }
        else { DispatchQueue.main.async { host.setNeedsDisplay() } }
    }
}

/// Draws an overlay as a path, filled and stroked.
open class MKOverlayPathRenderer: MKOverlayRenderer {
    open var fillColor: UIColor? { didSet { setNeedsDisplay() } }
    open var strokeColor: UIColor? { didSet { setNeedsDisplay() } }
    /// In screen points, whatever the zoom.
    open var lineWidth: CGFloat = 0 { didSet { setNeedsDisplay() } }
    open var lineJoin: CGLineJoin = .round
    open var lineCap: CGLineCap = .round
    open var miterLimit: CGFloat = 10
    open var lineDashPhase: CGFloat = 0
    open var lineDashPattern: [NSNumber]?
    open var shouldRasterize = false

    private var _path: CGPath?
    /// The path in the renderer's drawing points; `createPath()` makes it the first time it's read.
    open var path: CGPath! {
        get {
            if _path == nil { createPath() }
            return _path
        }
        set { _path = newValue }
    }

    open func createPath() {}
    open func invalidatePath() { _path = nil; setNeedsDisplay() }

    open func applyStrokeProperties(to context: CGContext, atZoomScale zoomScale: MKZoomScale) {
        context.setStrokeColor((strokeColor ?? .clear).cgColor)
        context.setLineWidth(lineWidth / max(zoomScale, .leastNonzeroMagnitude))
        context.setLineJoin(lineJoin)
        context.setLineCap(lineCap)
        context.setMiterLimit(miterLimit)
        if let pattern = lineDashPattern, !pattern.isEmpty {
            context.setLineDash(phase: lineDashPhase / zoomScale, lengths: pattern.map { CGFloat($0.doubleValue) / zoomScale })
        }
    }

    open func applyFillProperties(to context: CGContext, atZoomScale zoomScale: MKZoomScale) {
        context.setFillColor((fillColor ?? .clear).cgColor)
    }

    open func strokePath(_ path: CGPath, in context: CGContext) {
        context.addPath(path)
        context.strokePath()
    }

    open func fillPath(_ path: CGPath, in context: CGContext) {
        context.addPath(path)
        context.fillPath(using: _fillRule)
    }

    var _fillRule: CGPathFillRule { .winding }

    open override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let path else { return }
        context.saveGState()
        context.setAlpha(alpha)
        context.setBlendMode(blendMode)
        if fillColor != nil {
            applyFillProperties(to: context, atZoomScale: zoomScale)
            fillPath(path, in: context)
        }
        if strokeColor != nil, lineWidth > 0 {
            applyStrokeProperties(to: context, atZoomScale: zoomScale)
            strokePath(_strokedPath ?? path, in: context)
        }
        context.restoreGState()
    }

    /// The part of the outline to stroke when it isn't the whole path (`strokeStart` and `strokeEnd`).
    var _strokedPath: CGPath? { nil }

    /// The part of a line through `points` from `start` to `end`, as fractions of its length.
    func _trimmed(_ points: [CGPoint], start: CGFloat, end: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard points.count > 1 else { return path }
        var lengths: [CGFloat] = [0]
        for i in 1..<points.count { lengths.append(lengths[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)) }
        let total = lengths[lengths.count - 1]
        guard total > 0 else { return path }
        let from = max(0, min(start, end)) * total, to = min(1, max(start, end)) * total
        func point(at distance: CGFloat) -> CGPoint {
            let i = max(1, lengths.firstIndex { $0 >= distance } ?? lengths.count - 1)
            let span = lengths[i] - lengths[i - 1]
            let t = span > 0 ? (distance - lengths[i - 1]) / span : 0
            return CGPoint(x: points[i - 1].x + (points[i].x - points[i - 1].x) * t,
                           y: points[i - 1].y + (points[i].y - points[i - 1].y) * t)
        }
        path.move(to: point(at: from))
        for (i, length) in lengths.enumerated() where length > from && length < to { path.addLine(to: points[i]) }
        path.addLine(to: point(at: to))
        return path
    }

    func _path(through points: [MKMapPoint], closed: Bool, into path: CGMutablePath) {
        guard let first = points.first else { return }
        path.move(to: point(for: first))
        for p in points.dropFirst() { path.addLine(to: point(for: p)) }
        if closed { path.closeSubpath() }
    }
}

open class MKPolylineRenderer: MKOverlayPathRenderer {
    public init(polyline: MKPolyline) { super.init(overlay: polyline) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var polyline: MKPolyline { overlay as! MKPolyline }
    /// Where along the line the stroke starts, from 0 to 1.
    open var strokeStart: CGFloat = 0 { didSet { setNeedsDisplay() } }
    /// Where along the line the stroke ends, from 0 to 1.
    open var strokeEnd: CGFloat = 1 { didSet { setNeedsDisplay() } }

    override var _strokedPath: CGPath? {
        guard strokeStart > 0 || strokeEnd < 1, let line = overlay as? MKMultiPoint else { return nil }
        return _trimmed(line._points.map { point(for: $0) }, start: strokeStart, end: strokeEnd)
    }

    open override func createPath() {
        let path = CGMutablePath()
        if let line = overlay as? MKMultiPoint { _path(through: line._points, closed: false, into: path) }
        self.path = path
    }
}

open class MKPolygonRenderer: MKOverlayPathRenderer {
    public init(polygon: MKPolygon) { super.init(overlay: polygon) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var polygon: MKPolygon { overlay as! MKPolygon }
    override var _fillRule: CGPathFillRule { .evenOdd }
    /// Where along the outline the stroke starts, from 0 to 1.
    open var strokeStart: CGFloat = 0 { didSet { setNeedsDisplay() } }
    /// Where along the outline the stroke ends, from 0 to 1.
    open var strokeEnd: CGFloat = 1 { didSet { setNeedsDisplay() } }

    override var _strokedPath: CGPath? {
        guard strokeStart > 0 || strokeEnd < 1, let shape = overlay as? MKMultiPoint, let first = shape._points.first else { return nil }
        return _trimmed((shape._points + [first]).map { point(for: $0) }, start: strokeStart, end: strokeEnd)
    }

    open override func createPath() {
        let path = CGMutablePath()
        if let shape = overlay as? MKPolygon {
            _path(through: shape._points, closed: true, into: path)
            for hole in shape.interiorPolygons ?? [] { _path(through: hole._points, closed: true, into: path) }
        } else if let shape = overlay as? MKMultiPoint {
            _path(through: shape._points, closed: true, into: path)
        }
        self.path = path
    }
}

open class MKCircleRenderer: MKOverlayPathRenderer {
    public init(circle: MKCircle) { super.init(overlay: circle) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var circle: MKCircle { overlay as! MKCircle }
    /// Where around the circle (clockwise from the top) the stroke starts, from 0 to 1.
    open var strokeStart: CGFloat = 0 { didSet { setNeedsDisplay() } }
    /// Where around the circle the stroke ends, from 0 to 1.
    open var strokeEnd: CGFloat = 1 { didSet { setNeedsDisplay() } }

    override var _strokedPath: CGPath? {
        guard strokeStart > 0 || strokeEnd < 1 else { return nil }
        let r = rect(for: overlay.boundingMapRect)
        let path = CGMutablePath()
        let from = -CGFloat.pi / 2 + 2 * .pi * max(0, min(strokeStart, strokeEnd))
        let to = -CGFloat.pi / 2 + 2 * .pi * min(1, max(strokeStart, strokeEnd))
        path.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2, startAngle: from, endAngle: to, clockwise: false)
        return path
    }

    open override func createPath() {
        let path = CGMutablePath()
        path.addEllipse(in: rect(for: overlay.boundingMapRect))
        self.path = path
    }
}
