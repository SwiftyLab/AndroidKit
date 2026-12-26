import Testing
@testable import MapKit

func near(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool { abs(a - b) <= tolerance }

@Suite struct MapPointTests {
    @Test func originOfCoordinatesIsTheWorldsCenter() {
        let p = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: 0))
        #expect(p.x == 134_217_728)
        #expect(near(p.y, 134_217_728, 1e-6))
    }

    @Test func worldEdgesAreTheAntimeridianAndMercatorLimit() {
        #expect(MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: -180)).x == 0)
        #expect(MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: 180)).x == MKMapSize.world.width)
        #expect(near(MKMapPoint(CLLocationCoordinate2D(latitude: 85.05112877980659, longitude: 0)).y, 0, 1e-3))
        #expect(near(MKMapPoint(CLLocationCoordinate2D(latitude: -85.05112877980659, longitude: 0)).y, MKMapSize.world.height, 1e-3))
        // Beyond the limit clamps to the edge.
        #expect(near(MKMapPoint(CLLocationCoordinate2D(latitude: 89.9, longitude: 0)).y, 0, 1e-3))
    }

    @Test func projectsAMidLatitude() {
        // y = (1 - ln(tan φ + sec φ) / π) / 2 · 2^28 at φ = 51.5°.
        let p = MKMapPoint(CLLocationCoordinate2D(latitude: 51.5, longitude: 90))
        #expect(near(p.x, 201_326_592, 1e-6))
        #expect(near(p.y, 89_270_504.806, 1e-2))
    }

    @Test func roundTripsCoordinates() {
        for (lat, lon) in [(51.5, -0.12), (-33.86, 151.2), (40.7, -74.0), (0.0, 0.0), (-80.0, 179.9)] {
            let c = MKMapPoint(CLLocationCoordinate2D(latitude: lat, longitude: lon)).coordinate
            #expect(near(c.latitude, lat, 1e-9))
            #expect(near(c.longitude, lon, 1e-9))
        }
    }

    @Test func coordinateWrapsXOutsideTheWorld() {
        let c = MKMapPoint(x: MKMapSize.world.width * 1.25, y: MKMapSize.world.height / 2).coordinate
        #expect(near(c.longitude, -90, 1e-9))
    }
}

@Suite struct DistanceTests {
    @Test func pointsPerMeterAtKnownLatitudes() {
        // 2^28 map points over the equator's 2π·6378137 m.
        #expect(near(MKMapPointsPerMeterAtLatitude(0), 6.698324247899813, 1e-12))
        #expect(near(MKMapPointsPerMeterAtLatitude(60), 13.396648495799624, 1e-9))
        #expect(near(MKMetersPerMapPointAtLatitude(0) * MKMapPointsPerMeterAtLatitude(0), 1, 1e-12))
    }

    @Test func metersBetweenPointsAlongTheEquatorAndMeridian() {
        let origin = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: 0))
        // One degree of longitude on the equator is a·π/180; one of latitude from the equator is 110574.389 m.
        #expect(near(MKMetersBetweenMapPoints(origin, MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: 1))), 111_319.491, 1e-2))
        #expect(near(MKMetersBetweenMapPoints(origin, MKMapPoint(CLLocationCoordinate2D(latitude: 1, longitude: 0))), 110_574.389, 1e-2))
        #expect(MKMetersBetweenMapPoints(origin, origin) == 0)
        #expect(near(origin.distance(to: MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: 1))), 111_319.491, 1e-2))
    }

    @Test func locationDistanceMatchesVincentysExample() {
        // Vincenty's (1975) test line: Flinders Peak to Buninyong, 54972.271 m.
        let a = CLLocation(latitude: -(37 + 57 / 60.0 + 3.72030 / 3600), longitude: 144 + 25 / 60.0 + 29.52440 / 3600)
        let b = CLLocation(latitude: -(37 + 39 / 60.0 + 10.15610 / 3600), longitude: 143 + 55 / 60.0 + 35.38390 / 3600)
        #expect(near(a.distance(from: b), 54_972.271, 1e-3))
    }

    @Test func nearlyAntipodalPointsStillGetADistance() {
        let d = CLLocation(latitude: 0, longitude: 0).distance(from: CLLocation(latitude: 0.5, longitude: 179.7))
        #expect(d > 19_900_000 && d < 20_100_000)
    }
}

@Suite struct CoordinateRegionTests {
    @Test func regionFromMetersAtTheEquator() {
        let r = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), latitudinalMeters: 1000, longitudinalMeters: 1000)
        #expect(near(r.span.latitudeDelta, 0.00904369477050381, 1e-12))
        #expect(near(r.span.longitudeDelta, 0.008983152841195214, 1e-12))
    }

    @Test func regionFromMetersWidensInLongitudeTowardThePoles() {
        let r = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 60, longitude: 10), latitudinalMeters: 2000, longitudinalMeters: 2000)
        // A degree of latitude is about 111.4 km at 60°, a degree of longitude about 55.8 km.
        #expect(near(r.span.latitudeDelta, 2000 / 111_412.0, 1e-5))
        #expect(near(r.span.longitudeDelta, 2000 / 55_800.0, 1e-4))
        #expect(r.center.latitude == 60 && r.center.longitude == 10)
    }

    @Test func regionOfTheWorldRect() {
        let r = MKCoordinateRegion(MKMapRect.world)
        #expect(near(r.center.latitude, 0, 1e-9))
        #expect(near(r.center.longitude, 0, 1e-9))
        #expect(near(r.span.longitudeDelta, 360, 1e-9))
        #expect(near(r.span.latitudeDelta, 2 * 85.05112877980659, 1e-9))
    }

    @Test func mapRectAndRegionRoundTrip() {
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.77, longitude: -122.42),
                                        span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.3))
        let back = MKCoordinateRegion(region._mapRect)
        #expect(near(back.span.longitudeDelta, 0.3, 1e-9))
        #expect(near(back.span.latitudeDelta, 0.2, 1e-9))
        // The projection isn't linear in latitude, so the rect's middle is a little off the region's center.
        #expect(near(back.center.latitude, 37.77, 1e-3))
        #expect(near(back.center.longitude, -122.42, 1e-9))
    }
}

@Suite struct MapRectTests {
    @Test func nullIsTheIdentityOfUnion() {
        let a = MKMapRect(x: 10, y: 20, width: 30, height: 40)
        #expect(MKMapRect.null.isNull)
        #expect(MKMapRect.null.union(a) == a)
        #expect(a.union(.null) == a)
        #expect(MKMapRect.null.isEmpty)
    }

    @Test func unionCountsZeroSizeRects() {
        let p = MKMapRect(origin: MKMapPoint(x: 5, y: 5), size: MKMapSize())
        let q = MKMapRect(origin: MKMapPoint(x: 15, y: 25), size: MKMapSize(width: 0, height: 0))
        let u = p.union(q)
        #expect(u == MKMapRect(x: 5, y: 5, width: 10, height: 20))
        #expect(!p.isNull && p.isEmpty)
    }

    @Test func edgesAndMiddles() {
        let r = MKMapRect(x: 100, y: 200, width: 1_000, height: 2_000)
        #expect(r.minX == 100 && r.midX == 600 && r.maxX == 1_100)
        #expect(r.minY == 200 && r.midY == 1_200 && r.maxY == 2_200)
        #expect(r.width == 1_000 && r.height == 2_000)
    }

    @Test func containsIsHalfOpen() {
        let r = MKMapRect(x: 0, y: 0, width: 10, height: 10)
        #expect(r.contains(MKMapPoint(x: 0, y: 0)))
        #expect(r.contains(MKMapPoint(x: 9.99, y: 5)))
        #expect(!r.contains(MKMapPoint(x: 10, y: 5)))
        #expect(r.contains(MKMapRect(x: 2, y: 2, width: 8, height: 8)))
        #expect(!r.contains(MKMapRect(x: 2, y: 2, width: 9, height: 8)))
        #expect(!MKMapRect.null.contains(MKMapPoint()))
    }

    @Test func intersections() {
        let a = MKMapRect(x: 0, y: 0, width: 10, height: 10)
        #expect(a.intersection(MKMapRect(x: 5, y: 5, width: 10, height: 10)) == MKMapRect(x: 5, y: 5, width: 5, height: 5))
        #expect(a.intersection(MKMapRect(x: 20, y: 0, width: 5, height: 5)).isNull)
        #expect(a.intersects(MKMapRect(x: 5, y: 5, width: 1, height: 1)))
        #expect(!a.intersects(MKMapRect(x: 11, y: 0, width: 1, height: 1)))
        #expect(!a.intersects(.null))
        // A point rect inside intersects.
        #expect(a.intersects(MKMapRect(origin: MKMapPoint(x: 3, y: 3), size: MKMapSize())))
    }

    @Test func insetAndOffset() {
        let a = MKMapRect(x: 0, y: 0, width: 10, height: 10)
        #expect(a.insetBy(dx: 2, dy: 3) == MKMapRect(x: 2, y: 3, width: 6, height: 4))
        #expect(a.insetBy(dx: -5, dy: -5) == MKMapRect(x: -5, y: -5, width: 20, height: 20))
        #expect(a.insetBy(dx: 6, dy: 0).isNull)
        #expect(a.offsetBy(dx: 3, dy: -4) == MKMapRect(x: 3, y: -4, width: 10, height: 10))
        #expect(MKMapRect.null.offsetBy(dx: 1, dy: 1).isNull)
    }

    @Test func antimeridian() {
        let w = MKMapSize.world.width
        let r = MKMapRect(x: w - 100, y: 0, width: 300, height: 50)
        #expect(r.spans180thMeridian)
        #expect(r.remainder == MKMapRect(x: 0, y: 0, width: 200, height: 50))
        #expect(!MKMapRect(x: 0, y: 0, width: 10, height: 10).spans180thMeridian)
        #expect(MKMapRect(x: 0, y: 0, width: 10, height: 10).remainder.isNull)
    }

    @Test func divided() {
        let r = MKMapRect(x: 0, y: 0, width: 10, height: 20)
        let (slice, rest) = r.divided(at: 4, from: .minYEdge)
        #expect(slice == MKMapRect(x: 0, y: 0, width: 10, height: 4))
        #expect(rest == MKMapRect(x: 0, y: 4, width: 10, height: 16))
    }

    @Test func worldRect() {
        #expect(MKMapRect.world == MKMapRect(x: 0, y: 0, width: 268_435_456, height: 268_435_456))
    }
}

@Suite struct CoordinateTests {
    @Test func validity() {
        #expect(CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 90, longitude: -180)))
        #expect(!CLLocationCoordinate2DIsValid(kCLLocationCoordinate2DInvalid))
        #expect(!CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: .nan, longitude: 0)))
        #expect(!CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 0, longitude: 181)))
    }
}

@Suite struct ShapeTests {
    @Test func polygonBoundsAndCenter() {
        var coordinates = [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 0, longitude: 10),
                           CLLocationCoordinate2D(latitude: 10, longitude: 10)]
        let polygon = MKPolygon(coordinates: &coordinates, count: coordinates.count)
        #expect(polygon.pointCount == 3)
        let box = polygon.boundingMapRect
        #expect(near(box.minX, MKMapPoint(coordinates[0]).x, 1e-6))
        #expect(near(box.maxX, MKMapPoint(coordinates[1]).x, 1e-6))
        #expect(near(box.minY, MKMapPoint(coordinates[2]).y, 1e-6))
        var out = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: 3)
        polygon.getCoordinates(&out, range: NSRange(location: 0, length: 3))
        #expect(near(out[2].latitude, 10, 1e-9))
        #expect(polygon.intersects(box))
    }

    @Test func circleBoundsInMeters() {
        let circle = MKCircle(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 1000)
        #expect(near(circle.boundingMapRect.width, 2000 * MKMapPointsPerMeterAtLatitude(0), 1e-6))
        #expect(near(circle.boundingMapRect.midX, MKMapSize.world.width / 2, 1e-6))
    }

    @Test func placemarkAddressAndTitle() {
        let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2),
                                    addressDictionary: ["Street": "1 Main St", "City": "Springfield", "State": "ST", "ZIP": "12345"])
        #expect(placemark.locality == "Springfield")
        #expect(placemark.thoroughfare == "1 Main St")
        #expect(placemark.title == "1 Main St, Springfield, ST 12345")
        #expect(placemark.location?.coordinate.latitude == 1)
        #expect(placemark.coordinate.longitude == 2)
    }

    @Test func pointAnnotationDefaultsAndUserLocation() {
        let point = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 3, longitude: 4), title: "A", subtitle: nil)
        #expect(point.title == "A")
        point.coordinate = CLLocationCoordinate2D(latitude: 5, longitude: 6)
        #expect(point.coordinate.latitude == 5)
        let user = MKUserLocation()
        #expect(user.location == nil)
        #expect(!CLLocationCoordinate2DIsValid(user.coordinate))
        let heading: CLHeading? = user.heading
        #expect(heading?.trueHeading == nil)
    }
}

@Suite struct MapItemTests {
    @Test func geoURIWithLabel() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 12.5, longitude: -45.25)))
        item.name = "A Place (East)"
        let urls = item._mapsURLs(launchOptions: [:])
        #expect(urls.count == 1)
        #expect(urls.first?.absoluteString == "geo:12.500000,-45.250000?q=12.500000,-45.250000(A%20Place%20%20East%20)")
    }

    @Test func directionsTryNavigationFirst() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2)))
        let urls = item._mapsURLs(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
        #expect(urls.map(\.absoluteString) == ["google.navigation:q=1.000000,2.000000&mode=w", "geo:1.000000,2.000000?q=1.000000,2.000000"])
    }

    @Test func currentLocationIsSkipped() {
        #expect(MKMapItem.forCurrentLocation().isCurrentLocation)
        #expect(!MKMapItem.openMaps(with: [MKMapItem.forCurrentLocation()]))
    }
}

@Suite struct TileMathTests {
    @Test func zoomForScale() {
        let source = MKTileOverlay(urlTemplate: "https://tiles.invalid/{z}/{x}/{y}.png")
        // The world 256 points wide is zoom 0; each halving of map points per point is a level.
        #expect(_MKTiles.zoom(mapPointsPerPoint: MKMapSize.world.width / 256, source: source) == 0)
        #expect(_MKTiles.zoom(mapPointsPerPoint: MKMapSize.world.width / 256 / 1024, source: source) == 10)
        #expect(_MKTiles.zoom(mapPointsPerPoint: 0.01, source: source) == 19)
    }

    @Test func tilesCoveringARectWrapColumns() {
        let side = MKMapSize.world.width / 4
        let rect = MKMapRect(x: -side / 2, y: side * 0.5, width: side, height: side)
        let tiles = _MKTiles.tiles(covering: rect, zoom: 2)
        #expect(tiles.map(\.column) == [-1, 0, -1, 0])
        #expect(tiles.map(\.row) == [0, 0, 1, 1])
        #expect(_MKTiles.path(column: -1, row: 0, zoom: 2, scale: 1).x == 3)
    }

    @Test func urlTemplate() {
        let overlay = MKTileOverlay(urlTemplate: "https://tiles.invalid/{z}/{x}/{y}@{scale}x.png")
        #expect(overlay.url(forTilePath: MKTileOverlayPath(x: 3, y: 5, z: 7, contentScaleFactor: 2)).absoluteString
            == "https://tiles.invalid/7/3/5@2x.png")
        overlay.isGeometryFlipped = true
        #expect(overlay.url(forTilePath: MKTileOverlayPath(x: 3, y: 5, z: 7, contentScaleFactor: 2)).absoluteString
            == "https://tiles.invalid/7/3/122@2x.png")
    }

    @Test func fallbackUsesTheCachedParentsQuarter() {
        let source = SolidTileSource()
        source.cachedPaths = [MKTileOverlayPath(x: 1, y: 2, z: 3, contentScaleFactor: 1)]
        let fallback = _MKTiles.fallback(for: MKTileOverlayPath(x: 3, y: 4, z: 4, contentScaleFactor: 1), source: source)
        #expect(fallback?.1 == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
    }
}
