import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing

@MainActor @Suite(.sharedState) struct MapPolygonGeometryTests {
    private let origin = CLLocationCoordinate2D(latitude: 35, longitude: -95)

    @Test func geometryCollectionPreservesInteriorRingsAndSeparateLinesInRendererCoordinates() throws {
        let geoJSON = """
        {"type":"GeometryCollection","geometries":[
          {"type":"MultiPolygon","coordinates":[[
            [[0,0],[0.0001,0],[0.0001,0.0001],[0,0.0001],[0,0]],
            [[0.00003,0.00003],[0.00007,0.00003],[0.00007,0.00007],[0.00003,0.00007],[0.00003,0.00003]]
          ]]},
          {"type":"GeometryCollection","geometries":[
            {"type":"MultiLineString","coordinates":[[[0,0],[0.0001,0]],[[0,0.0001],[0.0001,0.0001]]]}
          ]}
        ]}
        """
        let decoded = try MKGeoJSONDecoder().decode(Data(geoJSON.utf8))
        try #require(decoded.count == 2)
        let area = try #require(decoded[0] as? MKMultiPolygon)
        let lines = try #require(decoded[1] as? MKMultiPolyline)
        #expect(area.polygons.first?.interiorPolygons?.count == 1)
        #expect(lines.polylines.count == 2)
        let regions = MKMultiPolygonRenderer(multiPolygon: area)
        let roads = MKMultiPolylineRenderer(multiPolyline: lines)
        let shape = try #require(regions.path)
        let outline = try #require(roads.path)
        #expect(!outline.isEmpty && !shape.isEmpty)
        #expect(shape.contains(CGPoint(x: 8, y: 8), using: regions._fillRule))
        #expect(!shape.contains(CGPoint(x: 37, y: 37), using: regions._fillRule))
        regions.fillColor = .green
        roads.strokeColor = .blue
        roads.lineWidth = 2
        roads.lineDashPattern = [4, 2]
        let image = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).image { renderer in
            regions.draw(area.boundingMapRect, zoomScale: 1, in: renderer.cgContext)
            roads.draw(lines.boundingMapRect, zoomScale: 1, in: renderer.cgContext)
        }
        #expect(image.cgImage != nil)
        let before = outline.boundingBoxOfPath
        roads.invalidatePath()
        #expect(roads.path.boundingBoxOfPath == before)
    }

    @Test func partialStrokesTrimTheOutlineWithoutCuttingTheFill() throws {
        let points = [MKMapPoint(x: 2, y: 2), MKMapPoint(x: 82, y: 2),
                      MKMapPoint(x: 82, y: 82), MKMapPoint(x: 2, y: 82)]
        let polygon = MKPolygon(points: points, count: points.count)
        let square = MKPolygonRenderer(polygon: polygon)
        let circle = MKCircleRenderer(circle: MKCircle(mapRect: polygon.boundingMapRect))
        #expect(square._strokedPath == nil && circle._strokedPath == nil)
        square.strokeEnd = 0.25
        circle.strokeStart = 0.25
        circle.strokeEnd = 0.5
        let edge = try #require(square._strokedPath)
        let arc = try #require(circle._strokedPath)
        #expect(edge.boundingBoxOfPath.width == 80 && edge.boundingBoxOfPath.height == 0)
        #expect(!arc.isEmpty && arc.boundingBoxOfPath.width < circle.path.boundingBoxOfPath.width)
        #expect(square.path.contains(CGPoint(x: 40, y: 40)))
        let renderers: [MKOverlayPathRenderer] = [square, circle]
        let image = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 90)).image { renderer in
            for overlay in renderers {
                overlay.applyFillProperties(to: renderer.cgContext, atZoomScale: 2)
                overlay.fillColor = .orange
                overlay.strokeColor = .black
                overlay.lineWidth = 3
                overlay.draw(polygon.boundingMapRect, zoomScale: 2, in: renderer.cgContext)
            }
        }
        #expect(image.cgImage != nil)
        let dot = MKPolyline(points: points, count: 1)
        #expect(dot.locations(at: IndexSet(integersIn: 0..<3)) == [0, 0, 0])
        let single = MKGradientPolylineRenderer(polyline: dot)
        #expect(single._color(at: 0.5) == .clear)
        single.strokeColor = .blue
        #expect(single._color(at: 0.5) == .blue)
    }

    @Test func mapContentFallsBackToAnExistingStrokeAndComputesBoundsBeforeHosting() throws {
        let points = [MKMapPoint(x: 4, y: 8), MKMapPoint(x: 40, y: 72), MKMapPoint(x: 48, y: 36)]
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let path = MapPolyline(points: points).stroke(gradient, lineWidth: 2)
        let area = MapPolygon(points: points).stroke(Color.green).stroke(gradient, style: StrokeStyle(lineWidth: 5))
        let halo = MapCircle(center: origin, radius: 50).stroke(gradient, style: StrokeStyle(lineWidth: 3))
        let elements = _mapElements(of: TupleMapContent((path, area, halo)))
        try #require(elements.count == 3)
        #expect(elements.map(\.style.lineWidth) == [2, 5, 3])
        #expect(elements.allSatisfy { $0.style.stroke != nil })
        #expect(elements[0].boundingMapRect == MKMapRect(x: 4, y: 8, width: 44, height: 64))
        #expect(elements[1].boundingMapRect == elements[0].boundingMapRect)
        #expect(elements[2].boundingMapRect == MKCircle(center: origin, radius: 50).boundingMapRect)
        let unnamed = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        let label = Annotation(item: unnamed) { Text("Here") }
        let views = _mapElements(of: TupleMapContent((Marker(item: unnamed), label)))
        #expect(views.count == 2 && views.allSatisfy { $0.boundingMapRect == nil })
        let camera = MapCamera(centerCoordinate: origin, distance: 1000)
        #expect(MapCamera(camera.mkCamera) == camera)
        let fallback = MapCameraPosition.item(unnamed, allowsAutomaticPitch: false)
        #expect(fallback == .item(unnamed, allowsAutomaticPitch: false))
        #expect(fallback != .item(unnamed, allowsAutomaticPitch: true))
        let following = MapCameraPosition.userLocation(followsHeading: true, fallback: fallback)
        #expect(following == .userLocation(followsHeading: true, fallback: fallback))
        #expect(following != .userLocation(followsHeading: true, fallback: .camera(camera)))
    }
}
