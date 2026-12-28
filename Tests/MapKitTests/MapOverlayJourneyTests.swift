import CoreLocation
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapOverlayJourneyTests {
    private final class Delegate: NSObject, MKMapViewDelegate {}

    private final class LocalOverlay: MKTileOverlay, @unchecked Sendable {
        override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
            result(Data([UInt8(path.x), UInt8(path.y), UInt8(path.z)]), nil)
        }
    }

    @Test func nestedPolygonsAndLinesRenderThroughTheirDesignatedOverlays() throws {
        let points = [MKMapPoint(x: 12, y: 12), MKMapPoint(x: 96, y: 12), MKMapPoint(x: 84, y: 96)]
        let hole = MKPolygon(points: [MKMapPoint(x: 54, y: 28), MKMapPoint(x: 68, y: 28), MKMapPoint(x: 66, y: 34)], count: 3)
        let polygon = MKPolygon(points: points, count: points.count, interiorPolygons: [hole])
        let coordinates = points.map(\.coordinate)
        let converted = MKPolygon(coordinates: coordinates, count: coordinates.count, interiorPolygons: [hole])
        #expect(polygon.interiorPolygons?.first === hole && converted.interiorPolygons?.first === hole)
        #expect(polygon.pointCount == converted.pointCount && !polygon.canReplaceMapContent)
        let line = MKGeodesicPolyline(points: points, count: points.count)
        let circle = MKCircle(mapRect: polygon.boundingMapRect)
        let multiLine = MKMultiPolyline([line])
        let multiArea = MKMultiPolygon([polygon, converted])
        let lineRenderer = MKPolylineRenderer(overlay: line)
        let circles = MKCircleRenderer(overlay: circle)
        let lines = MKMultiPolylineRenderer(overlay: multiLine)
        let areas = MKMultiPolygonRenderer(overlay: multiArea)
        #expect(circles.circle === circle && lineRenderer.polyline === line)
        #expect(lines.multiPolyline === multiLine && areas.multiPolygon === multiArea)
        let gradient = MKGradientPolylineRenderer(polyline: line)
        gradient.setColors([.red, .green, .blue], locations: [])
        gradient.lineWidth = 3
        #expect(gradient.locations == [0, 0.5, 1])
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 128, height: 128))
        map.tileSource = SolidTileSource()
        let delegate = Delegate()
        map.delegate = delegate
        map.addOverlay(line)
        map.insertOverlay(circle, at: 0)
        #expect(map.overlays.count == 2 && map.overlays.first === circle)
        let basic = delegate.mapView(map, rendererFor: line)
        let paths = MKOverlayPathRenderer(overlay: polygon)
        paths.createPath()
        paths.strokeColor = .red
        paths.lineWidth = 2
        let image = UIGraphicsImageRenderer(size: map.bounds.size).image { context in
            let cg = context.cgContext
            let bounds = polygon.boundingMapRect
            basic.draw(bounds, zoomScale: 1, in: cg)
            gradient.draw(bounds, zoomScale: 1, in: cg)
            paths.applyStrokeProperties(to: cg, atZoomScale: 1)
            paths.strokePath(UIBezierPath(rect: map.bounds).cgPath, in: cg)
        }
        #expect(image.cgImage != nil && basic.overlay === line)
        #expect(MKShape().coordinate.latitude == 0)
        let empty = MKMultiPoint()
        #expect(empty.pointCount == 0 && !CLLocationCoordinate2DIsValid(empty.coordinate))
    }

    @Test func loadingLocalTilesAndTakingSnapshotsPreservesAppearance() async throws {
        let overlay = LocalOverlay(urlTemplate: nil)
        let path = MKTileOverlayPath()
        let data = try await overlay.loadTile(at: path)
        #expect(data == Data([0, 0, 0]) && overlay.boundingMapRect == .world)
        #expect(overlay.coordinate.latitude == 0)
        let renderer = MKTileOverlayRenderer(tileOverlay: overlay)
        renderer.reloadData()
        overlay.removeCachedTiles()
        #expect(overlay.cachedTileImage(at: path) == nil && renderer.overlay === overlay)
        #expect(!MKMapSnapshotter().isLoading)
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: 120, height: 80)
        options.scale = 1
        options.tileSource = SolidTileSource()
        options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        options.preferredConfiguration = MKStandardMapConfiguration()
        #expect(options.preferredConfiguration is MKStandardMapConfiguration)
        let snapshotter = MKMapSnapshotter(options: options)
        let first: MKMapSnapshotter.Snapshot? = await withCheckedContinuation { continuation in
            snapshotter.start { image, _ in continuation.resume(returning: image) }
        }
        #expect(first?.image.size == options.size && first?.traitCollection.userInterfaceStyle == .dark)
        let next = try await snapshotter.start(with: DispatchQueue.global())
        #expect(next.image.size == first?.image.size && !snapshotter.isLoading)
    }
}
