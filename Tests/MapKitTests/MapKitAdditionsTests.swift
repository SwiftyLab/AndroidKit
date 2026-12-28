import Foundation
import Testing
import CoreLocation
@testable import MapKit

@Suite struct GeometryHelperTests {
    @Test func stringsAndEquality() {
        let point = MKMapPoint(x: 1, y: 2.5)
        #expect(MKStringFromMapPoint(point) == "{1, 2.5}")
        #expect(MKStringFromMapSize(MKMapSize(width: 3, height: 4)) == "{3, 4}")
        #expect(MKStringFromMapRect(MKMapRect(x: 1, y: 2, width: 3, height: 4)) == "{{1, 2}, {3, 4}}")
        #expect(MKMapPointEqualToPoint(point, MKMapPoint(x: 1, y: 2.5)))
        #expect(!MKMapPointEqualToPoint(point, MKMapPoint(x: 1, y: 2)))
        #expect(MKMapSizeEqualToSize(MKMapSize(width: 1, height: 1), MKMapSize(width: 1, height: 1)))
        #expect(MKMapRectEqualToRect(MKMapRect(x: 0, y: 0, width: 1, height: 1), MKMapRect(x: 0, y: 0, width: 1, height: 1)))
    }

    @Test func divide() {
        var slice = MKMapRect(), remainder = MKMapRect()
        MKMapRectDivide(MKMapRect(x: 0, y: 0, width: 10, height: 4), &slice, &remainder, 3, .minXEdge)
        #expect(slice == MKMapRect(x: 0, y: 0, width: 3, height: 4))
        #expect(remainder == MKMapRect(x: 3, y: 0, width: 7, height: 4))
    }

    @Test func roadWidthGrowsWhenZoomedOut() {
        #expect(MKRoadWidthAtZoomScale(0.001) > MKRoadWidthAtZoomScale(1))
        #expect(MKRoadWidthAtZoomScale(1) > 0)
    }

    @Test func boxedValues() {
        let coordinate = CLLocationCoordinate2D(latitude: 48.85, longitude: 2.35)
        let value = NSValue(mkCoordinate: coordinate)
        #expect(value.mkCoordinateValue.latitude == 48.85)
        #expect(value.mkCoordinateValue.longitude == 2.35)
        let span = NSValue(mkCoordinateSpan: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.25))
        #expect(span.mkCoordinateSpanValue.latitudeDelta == 0.5)
        #expect(span.mkCoordinateSpanValue.longitudeDelta == 0.25)
    }

    @Test func userActivityCarriesMapItem() {
        let activity = NSUserActivity(activityType: "test.place")
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 10, longitude: 20)))
        item.name = "Harbor"
        item.phoneNumber = "+1 555 0100"
        activity.mapItem = item
        #expect(activity.mapItem.name == "Harbor")
        #expect(activity.mapItem.phoneNumber == "+1 555 0100")
        #expect(activity.mapItem.placemark.coordinate.latitude == 10)
        activity.mapItem = nil
        #expect(activity.mapItem == nil)
    }
}

@Suite struct DistanceFormatterTests {
    @Test func metric() {
        let f = MKDistanceFormatter()
        f.units = .metric
        f.locale = Locale(identifier: "en_US")
        #expect(f.string(fromDistance: 42) == "42 m")
        #expect(f.string(fromDistance: 347) == "350 m")
        #expect(f.string(fromDistance: 1234) == "1.2 km")
        #expect(f.string(fromDistance: 25_400) == "25 km")
        f.unitStyle = .full
        #expect(f.string(fromDistance: 2000) == "2 kilometers")
    }

    @Test func imperial() {
        let f = MKDistanceFormatter()
        f.locale = Locale(identifier: "en_US")
        f.units = .imperial
        #expect(f.string(fromDistance: 30) == "98 ft")
        #expect(f.string(fromDistance: 1609.344 * 2.5) == "2.5 mi")
        f.units = .imperialWithYards
        #expect(f.string(fromDistance: 91.44) == "100 yd")
    }

    @Test func parsing() {
        let f = MKDistanceFormatter()
        f.locale = Locale(identifier: "en_US")
        f.units = .metric
        #expect(f.distance(from: "1.5 km") == 1500)
        #expect(f.distance(from: "200") == 200)
        #expect(abs(f.distance(from: "2 mi") - 3218.688) < 0.001)
        #expect(f.distance(from: "lots") == 0)
    }
}

@Suite struct GeoJSONTests {
    let document = """
    {"type": "FeatureCollection", "features": [
      {"type": "Feature", "id": 7, "properties": {"name": "Pier"},
       "geometry": {"type": "Point", "coordinates": [-122.4, 37.8]}},
      {"type": "Feature", "id": "route", "properties": null,
       "geometry": {"type": "LineString", "coordinates": [[0, 0], [1, 1], [2, 0]]}},
      {"type": "Feature", "geometry": {"type": "Polygon",
       "coordinates": [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]], [[1, 1], [2, 1], [2, 2], [1, 1]]]}},
      {"type": "Feature", "geometry": {"type": "MultiPolygon",
       "coordinates": [[[[0, 0], [1, 0], [1, 1], [0, 0]]], [[[5, 5], [6, 5], [6, 6], [5, 5]]]]}},
      {"type": "Feature", "geometry": {"type": "MultiLineString", "coordinates": [[[0, 0], [1, 0]], [[2, 2], [3, 3]]]}},
      {"type": "Feature", "geometry": {"type": "MultiPoint", "coordinates": [[0, 0], [1, 1], [2, 2]]}}
    ]}
    """

    @Test func decodesFeatures() throws {
        let objects = try MKGeoJSONDecoder().decode(Data(document.utf8))
        let features = objects.compactMap { $0 as? MKGeoJSONFeature }
        #expect(features.count == 6)
        #expect(features[0].identifier == "7")
        let properties = try #require(features[0].properties)
        let json = try JSONSerialization.jsonObject(with: properties) as? [String: String]
        #expect(json?["name"] == "Pier")
        let point = try #require(features[0].geometry.first as? MKPointAnnotation)
        #expect(point.coordinate.latitude == 37.8)
        #expect(point.coordinate.longitude == -122.4)
        #expect(features[1].properties == nil)
        #expect((features[1].geometry.first as? MKPolyline)?.pointCount == 3)
        let polygon = try #require(features[2].geometry.first as? MKPolygon)
        #expect(polygon.interiorPolygons?.count == 1)
        #expect((features[3].geometry.first as? MKMultiPolygon)?.polygons.count == 2)
        #expect((features[4].geometry.first as? MKMultiPolyline)?.polylines.count == 2)
        #expect((features[5].geometry.first as? MKMultiPoint)?.pointCount == 3)
    }

    @Test func bareGeometryAndErrors() throws {
        let shapes = try MKGeoJSONDecoder().decode(Data(#"{"type": "Point", "coordinates": [1, 2]}"#.utf8))
        #expect((shapes.first as? MKPointAnnotation)?.coordinate.latitude == 2)
        #expect(throws: MKError.self) { try MKGeoJSONDecoder().decode(Data("[1, 2]".utf8)) }
        #expect(throws: MKError.self) { try MKGeoJSONDecoder().decode(Data(#"{"type": "Circle"}"#.utf8)) }
    }

    @Test func multiShapeBounds() {
        let a = MKPolyline(coordinates: [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 1, longitude: 1)], count: 2)
        let b = MKPolyline(coordinates: [CLLocationCoordinate2D(latitude: 5, longitude: 5), CLLocationCoordinate2D(latitude: 6, longitude: 6)], count: 2)
        let multi = MKMultiPolyline([a, b])
        #expect(multi.boundingMapRect == a.boundingMapRect.union(b.boundingMapRect))
    }

    @Test func geodesicLineCurves() {
        let ends = [CLLocationCoordinate2D(latitude: 40.6, longitude: -73.8), CLLocationCoordinate2D(latitude: 51.5, longitude: -0.4)]
        let line = MKGeodesicPolyline(coordinates: ends, count: 2)
        #expect(line.pointCount > 10)
        // The great circle from New York to London goes north of both ends.
        let coordinates = (0..<line.pointCount).map { line.points()[$0].coordinate }
        #expect(coordinates.map(\.latitude).max()! > 52)
        #expect(abs(coordinates.last!.latitude - 51.5) < 1e-6)
    }

    @Test func gradientColors() {
        let line = MKPolyline(coordinates: [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 0, longitude: 1)], count: 2)
        let renderer = MKGradientPolylineRenderer(polyline: line)
        renderer.setColors([.red, .blue], locations: [0, 1])
        #expect(renderer.locations == [0, 1])
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        renderer._color(at: 0.5).getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(abs(r - 0.5) < 0.01 && abs(b - 0.5) < 0.01)
        renderer.setColors([.red, .green, .blue], locations: [])
        #expect(renderer.locations == [0, 0.5, 1])
    }
}

@Suite struct OverlayAdditionTests {
    @Test func locationsAlongLine() {
        let line = MKPolyline(coordinates: [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 0, longitude: 1),
                                            CLLocationCoordinate2D(latitude: 0, longitude: 3)], count: 3)
        let locations = line.locations(at: IndexSet([0, 1, 2]))
        #expect(locations.first == 0)
        #expect(abs(locations[1] - 1.0 / 3) < 0.01)
        #expect(line.location(atPointIndex: 2) == 1)
    }

    @Test func strokeTrimming() {
        let line = MKPolyline(coordinates: [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 0, longitude: 1)], count: 2)
        let renderer = MKPolylineRenderer(polyline: line)
        #expect(renderer._strokedPath == nil)
        renderer.strokeEnd = 0.5
        let trimmed = try! #require(renderer._strokedPath)
        let full = renderer.path.boundingBox
        #expect(abs(trimmed.boundingBox.width - full.width / 2) < 1)
    }
}

@Suite struct DirectionsRequestTests {
    @Test func requestFromURL() throws {
        let url = try #require(URL(string: "maps://?saddr=1.5,2.5&daddr=3,4&dirflg=w"))
        let request = MKDirections.Request(contentsOf: url)
        #expect(request.source?.placemark.coordinate.latitude == 1.5)
        #expect(request.destination?.placemark.coordinate.longitude == 4)
        #expect(request.transportType == .walking)
        #expect(MKDirections.Request.isDirectionsRequest(url))
    }
}

/// Routes and search answers from fakes; MapKit-wide statics, so one at a time.
@Suite(.serialized) struct ServiceBackedTests {
    final class StraightLine: MKDirectionsSource {
        func routes(for request: MKDirections.Request) async throws -> [MKRoute] {
            let a = request.source!.placemark.coordinate, b = request.destination!.placemark.coordinate
            let line = MKPolyline(coordinates: [a, b], count: 2)
            let meters = MKMetersBetweenMapPoints(MKMapPoint(a), MKMapPoint(b))
            return [MKRoute(name: "Direct", polyline: line, steps: [], distance: meters, expectedTravelTime: meters / 10,
                            transportType: .automobile),
                    MKRoute(name: "Scenic", polyline: line, steps: [], distance: meters * 2, expectedTravelTime: meters / 5,
                            transportType: .automobile)]
        }
    }

    func request() -> MKDirections.Request {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0)))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0.01)))
        return request
    }

    @Test func directionsWithAndWithoutSource() async throws {
        MKDirections.source = nil
        await #expect(throws: MKError.self) { try await MKDirections(request: request()).calculate() }
        MKDirections.source = StraightLine()
        defer { MKDirections.source = nil }
        let single = try await MKDirections(request: request()).calculate()
        #expect(single.routes.map(\.name) == ["Direct"])
        let alternates = request()
        alternates.requestsAlternateRoutes = true
        #expect(try await MKDirections(request: alternates).calculate().routes.count == 2)
        let eta = try await MKDirections(request: request()).calculateETA()
        #expect(eta.expectedTravelTime > 0)
    }

    @Test func localSearch() async throws {
        _MKGeocoding._forwardGeocode = { query, _ in
            guard query == "coffee" else { throw CLError(.geocodeFoundNoResult) }
            return [CLPlacemark(location: CLLocation(latitude: 1, longitude: 1), name: "Corner Coffee"),
                    CLPlacemark(location: CLLocation(latitude: 40, longitude: 40), name: "Far Coffee")]
        }
        defer { _MKGeocoding._forwardGeocode = nil }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "coffee"
        request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 1, longitude: 1),
                                            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1))
        let response = try await MKLocalSearch(request: request).start()
        #expect(response.mapItems.map(\.name) == ["Corner Coffee", "Far Coffee"])
        request.regionPriority = .required
        #expect(try await MKLocalSearch(request: request).start().mapItems.map(\.name) == ["Corner Coffee"])
        request.naturalLanguageQuery = "tea"
        await #expect(throws: MKError.self) { try await MKLocalSearch(request: request).start() }
    }
}

@MainActor @Suite(.serialized, .sharedState) struct MapControlTests {
    func map() -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        map.tileSource = SolidTileSource()
        map.layoutIfNeeded()
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), latitudinalMeters: 2000, longitudinalMeters: 2000)
        return map
    }

    @Test func scaleLegendIsRound() throws {
        let map = map()
        let scale = MKScaleView(mapView: map)
        scale.scaleVisibility = .visible
        #expect(!scale.isHidden)
        let legend = try #require(scale._legend(maxWidth: 116))
        #expect(legend.width <= 116)
        // This region spans less than a mile at the legend width. Imperial labels round in feet.
        let units = Locale.current.usesMetricSystem ? legend.meters : legend.meters / 0.3048
        let normalized = units / pow(10, floor(log10(units)))
        #expect([1.0, 2, 5].contains { abs(normalized - $0) < 0.0001 })
        scale.scaleVisibility = .hidden
        #expect(scale.isHidden)
    }

    @Test func trackingButtonStepsModes() {
        let map = map()
        let button = MKUserTrackingButton(mapView: map)
        #expect(map.userTrackingMode == .none)
        button._tapped()
        #expect(map.userTrackingMode == .follow)
        button._tapped()
        #expect(map.userTrackingMode == .followWithHeading)
        button._tapped()
        #expect(map.userTrackingMode == .none)
        map.showsUserLocation = false
        let item = MKUserTrackingBarButtonItem(mapView: map)
        #expect(item.mapView === map)
        #expect(item.customView is MKUserTrackingButton)
    }

    @Test func showsScaleAddsAScaleView() {
        let map = map()
        map.showsScale = true
        #expect(map.subviews.contains { $0 is MKScaleView })
        map.showsScale = false
        #expect(!map.subviews.contains { $0 is MKScaleView })
    }

    @Test func zoomRangeAndBoundary() {
        let map = map()
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 5_000, maxCenterCoordinateDistance: 50_000)
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), latitudinalMeters: 100, longitudinalMeters: 100)
        let zoomedIn = map.region.span.latitudeDelta
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), latitudinalMeters: 1_000_000, longitudinalMeters: 1_000_000)
        let zoomedOut = map.region.span.latitudeDelta
        #expect(zoomedIn > 100 / 111_000.0 * 2)
        #expect(zoomedOut < 1_000_000 / 111_000.0)
    }

    @Test func overlayOrdering() {
        let map = map()
        let a = MKCircle(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), radius: 100)
        let b = MKCircle(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), radius: 200)
        let c = MKCircle(center: CLLocationCoordinate2D(latitude: 45, longitude: 7), radius: 300)
        map.addOverlay(a)
        map.addOverlay(c)
        map.insertOverlay(b, above: a)
        #expect(map.overlays.map { ($0 as! MKCircle).radius } == [100, 200, 300])
        map.exchangeOverlay(a, with: c)
        #expect(map.overlays.map { ($0 as! MKCircle).radius } == [300, 200, 100])
    }

    @Test func configurationSetsMapType() {
        let map = map()
        map.preferredConfiguration = MKImageryMapConfiguration()
        #expect(map.mapType == .satellite)
        map.preferredConfiguration = MKStandardMapConfiguration()
        #expect(map.mapType == .standard)
        let options = MKMapSnapshotter.Options()
        options.preferredConfiguration = MKHybridMapConfiguration()
        #expect(options.mapType == .hybrid)
    }

    @Test func detailControllerShowsPlace() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 45, longitude: 7)))
        item.name = "Lookout"
        item.pointOfInterestCategory = .nationalPark
        let controller = MKMapItemDetailViewController(mapItem: item, displaysMap: false)
        controller.loadViewIfNeeded()
        let labels = controller.view.subviews.flatMap(\.subviews).compactMap { ($0 as? UILabel)?.text }
        #expect(labels.contains("Lookout"))
        #expect(labels.contains("National Park"))
    }

    @Test func clusterAnnotationAverages() {
        let one = MKPointAnnotation(), two = MKPointAnnotation()
        one.coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        two.coordinate = CLLocationCoordinate2D(latitude: 2, longitude: 4)
        let cluster = MKClusterAnnotation(memberAnnotations: [one, two])
        #expect(cluster.coordinate.latitude == 1)
        #expect(cluster.coordinate.longitude == 2)
    }
}
