import Foundation
import Testing
@testable import MapKit

/// Tiles of one color, handed out at once, so tests don't touch the network.
final class SolidTileSource: MKTileSource, @unchecked Sendable {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 19
    var attribution: String? = "Test tiles"
    var cachedPaths: [MKTileOverlayPath] = []
    /// When false, loads never finish (to test loading state).
    var answers = true
    /// Tiles answered with nil, as a source does for one it couldn't load.
    var missing: (MKTileOverlayPath) -> Bool = { _ in false }
    private let lock = NSLock()
    private var _requested: [MKTileOverlayPath] = []
    var requested: [MKTileOverlayPath] { lock.withLock { _requested } }

    static let image: CGImage = {
        let ctx = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)!
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return ctx.makeImage()!
    }()

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) {
        lock.withLock { _requested.append(path) }
        if answers { result(missing(path) ? nil : SolidTileSource.image) }
    }

    func cachedTileImage(at path: MKTileOverlayPath) -> CGImage? {
        cachedPaths.contains { $0.x == path.x && $0.y == path.y && $0.z == path.z } ? SolidTileSource.image : nil
    }
}

@MainActor final class RecordingDelegate: NSObject, MKMapViewDelegate {
    var events: [String] = []
    var viewMaker: ((MKMapView, any MKAnnotation) -> MKAnnotationView?)?
    var addedViews: [MKAnnotationView] = []
    var tappedControl: UIControl?

    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) { events.append("will") }
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) { events.append("did") }
    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        viewMaker?(mapView, annotation)
    }
    func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) { addedViews += views }
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) { events.append("select \(view.annotation?.title ?? "")") }
    func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) { events.append("deselect \(view.annotation?.title ?? "")") }
    func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) { events.append("mode \(mode.rawValue)") }
    func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) { events.append("location") }
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        let r = MKPolygonRenderer(overlay: overlay)
        r.fillColor = .red
        return r
    }
    func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
        tappedControl = control
    }
}

/// What a map says about loading its tiles.
@MainActor final class LoadingDelegate: NSObject, MKMapViewDelegate {
    var events: [String] = []
    /// Runs once, when a round first finishes or fails, as a delegate that re-fits the map then would.
    var onEnd: (@MainActor (MKMapView) -> Void)?
    func mapViewWillStartLoadingMap(_ mapView: MKMapView) { events.append("start") }
    func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {
        events.append("finish")
        endRound(mapView)
    }
    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: any Error) {
        events.append("fail \((error as? MKError)?.code == .serverFailure)")
        endRound(mapView)
    }
    private func endRound(_ mapView: MKMapView) {
        let run = onEnd
        onEnd = nil
        run?(mapView)
    }
    func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) { events.append("rendered \(fullyRendered)") }
}

@MainActor final class FakeLocationProvider: MKUserLocationProvider {
    var update: (@MainActor (CLLocation) -> Void)?
    var stopped = false
    func startUpdatingLocation(for mapView: MKMapView, update: @escaping @MainActor (CLLocation) -> Void) { self.update = update }
    func stopUpdatingLocation(for mapView: MKMapView) { stopped = true }
}

final class CustomPinView: MKAnnotationView {
    var reused = 0
    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        bounds.size = CGSize(width: 20, height: 20)
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func prepareForReuse() {
        super.prepareForReuse()
        reused += 1
    }
}

private let westCity = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
private let eastCity = CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)

/// Synchronous on the main actor (no awaits), so these don't interleave with UIKit's shared-state suites.
@MainActor @Suite(.serialized, .sharedState) struct MapViewTests {
    let tiles = SolidTileSource()

    func makeMap(width: CGFloat = 400, height: CGFloat = 600) -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        map.tileSource = tiles
        map.layoutIfNeeded()
        return map
    }

    @Test func setRegionShowsAtLeastTheRegionAtTheViewsAspect() {
        let map = makeMap()
        let wanted = MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        map.setRegion(wanted, animated: false)
        let shown = map.region
        #expect(near(shown.center.longitude, westCity.longitude, 1e-9))
        #expect(near(shown.center.latitude, westCity.latitude, 1e-4))
        #expect(shown.span.longitudeDelta >= 0.05 - 1e-9)
        #expect(shown.span.latitudeDelta >= 0.05 - 1e-9)
        let rect = map.visibleMapRect
        #expect(near(rect.width / rect.height, 400.0 / 600.0, 1e-9))
        #expect(rect.contains(MKMapPoint(westCity)))
        #expect(!rect.contains(MKMapPoint(eastCity)))
    }

    @Test func regionSetBeforeTheViewHasASizeAppliesAtLayout() {
        let map = MKMapView(frame: .zero)
        map.tileSource = tiles
        map.region = MKCoordinateRegion(center: eastCity, latitudinalMeters: 1000, longitudinalMeters: 1000)
        #expect(near(map.centerCoordinate.longitude, eastCity.longitude, 1e-9))
        map.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        map.layoutIfNeeded()
        let region = map.region
        #expect(near(region.center.longitude, eastCity.longitude, 1e-9))
        #expect(near(region.span.longitudeDelta, MKCoordinateRegion(center: eastCity, latitudinalMeters: 1000, longitudinalMeters: 1000).span.longitudeDelta, 1e-3))
    }

    @Test func convertsBetweenCoordinatesAndPoints() {
        let map = makeMap()
        map.setRegion(MKCoordinateRegion(center: westCity, latitudinalMeters: 5000, longitudinalMeters: 5000), animated: false)
        let center = map.convert(westCity, toPointTo: map)
        #expect(abs(center.x - 200) < 1e-6 && abs(center.y - 300) < 1e-6)
        let corner = map.convert(CGPoint(x: 0, y: 0), toCoordinateFrom: map)
        let back = map.convert(corner, toPointTo: map)
        #expect(abs(back.x) < 1e-6 && abs(back.y) < 1e-6)
        // Regions and rects.
        let region = map.convert(CGRect(x: 100, y: 150, width: 200, height: 300), toRegionFrom: map)
        let rect = map.convert(region, toRectTo: map)
        // Longitude is linear on the map; latitude isn't, so a region's top and bottom come back a little off.
        #expect(abs(rect.minX - 100) < 1e-3 && abs(rect.width - 200) < 1e-3, "\(rect)")
        #expect(abs(rect.minY - 150) < 0.5 && abs(rect.height - 300) < 0.5, "\(rect)")
        // Into another view's coordinates.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 800, height: 800))
        map.frame.origin = CGPoint(x: 50, y: 70)
        container.addSubview(map)
        let inContainer = map.convert(westCity, toPointTo: container)
        #expect(abs(inContainer.x - 250) < 1e-6 && abs(inContainer.y - 370) < 1e-6)
    }

    @Test func visibleMapRectWithEdgePadding() {
        let map = makeMap()
        let target = MKMapRect(origin: MKMapPoint(westCity), size: MKMapSize(width: 10_000, height: 10_000))
        map.setVisibleMapRect(target, edgePadding: UIEdgeInsets(top: 100, left: 20, bottom: 0, right: 20), animated: false)
        // The target fills the padded width, and its center sits at the padded area's center.
        let topLeft = map.convert(MKMapPoint(x: target.minX, y: target.minY).coordinate, toPointTo: map)
        let bottomRight = map.convert(MKMapPoint(x: target.maxX, y: target.maxY).coordinate, toPointTo: map)
        #expect(abs(topLeft.x - 20) < 0.01 && abs(bottomRight.x - 380) < 0.01)
        #expect(abs((topLeft.y + bottomRight.y) / 2 - 350) < 0.01)
        #expect(map.mapRectThatFits(target, edgePadding: UIEdgeInsets(top: 100, left: 20, bottom: 0, right: 20)) == map.visibleMapRect)
    }

    @Test func regionChangesTellTheDelegate() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.delegate = delegate
        map.setRegion(MKCoordinateRegion(center: eastCity, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)), animated: false)
        #expect(delegate.events == ["will", "did"])
        // Setting the same region again changes nothing.
        map.setVisibleMapRect(map.visibleMapRect, animated: false)
        #expect(delegate.events == ["will", "did"])
        // Off-window animation applies at once.
        map.setCenter(westCity, animated: true)
        #expect(delegate.events == ["will", "did", "will", "did"])
        #expect(near(map.centerCoordinate.latitude, westCity.latitude, 1e-6))
    }

    @Test func cameraRoundTrips() {
        let map = makeMap()
        map.setRegion(MKCoordinateRegion(center: westCity, latitudinalMeters: 2000, longitudinalMeters: 2000), animated: false)
        let before = map.visibleMapRect
        let camera = map.camera
        #expect(camera.centerCoordinateDistance > 0)
        map.setCenter(eastCity, animated: false)
        map.setCamera(camera, animated: false)
        #expect(near(map.visibleMapRect.width, before.width, 1e-3))
        #expect(near(map.centerCoordinate.latitude, westCity.latitude, 1e-6))
        let eye = MKMapCamera(lookingAtCenter: eastCity, fromEyeCoordinate: eastCity, eyeAltitude: 1000)
        #expect(eye.centerCoordinateDistance == 1000 && eye.pitch == 0)
    }

    @Test func zoomStaysWithinLimits() {
        let map = makeMap()
        map.setRegion(MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0, longitudeDelta: 0)), animated: false)
        #expect(map.visibleMapRect.width == 400 * 0.5)
        map.setVisibleMapRect(MKMapRect.world.insetBy(dx: -1e9, dy: -1e9), animated: false)
        #expect(map.visibleMapRect.width <= MKMapSize.world.width + 1)
    }

    @Test func tilesCoverTheView() {
        let map = makeMap(width: 512, height: 512)
        // A quarter of the world's width across 512 points is zoom 3 for 256-point tiles.
        map.setVisibleMapRect(MKMapRect(x: 0, y: 0, width: MKMapSize.world.width / 4, height: MKMapSize.world.height / 4), animated: false)
        #expect(map._tileZoom == 3)
        let frames = map._tileFrames
        #expect(frames.count == 4)
        let union = frames.values.reduce(CGRect.null) { $0.union($1) }
        #expect(union == CGRect(x: 0, y: 0, width: 512, height: 512))
        #expect(map._tileContents.values.allSatisfy { ($0 as? CGImage) === SolidTileSource.image })
        #expect(tiles.requested.filter { $0.z == 3 }.count == 4)
        #expect(!map.isLoadingTiles)
    }

    // A source answers nil for a tile it couldn't load: with none loaded (no network) the map failed to load, as
    // iOS's does offline; with some missing it finished but isn't fully rendered.
    @Test func tilesThatDontLoadAreReported() {
        let map = makeMap(width: 512, height: 512)
        let delegate = LoadingDelegate()
        map.delegate = delegate
        tiles.missing = { _ in true }
        map.setVisibleMapRect(MKMapRect(x: 0, y: 0, width: MKMapSize.world.width / 4, height: MKMapSize.world.height / 4), animated: false)
        #expect(delegate.events == ["start", "fail true", "rendered false"])
        #expect(!map.isLoadingTiles)

        delegate.events = []
        tiles.missing = { $0.x == 0 && $0.y == 0 }
        map.setVisibleMapRect(MKMapRect(x: 0, y: 0, width: MKMapSize.world.width / 8, height: MKMapSize.world.height / 8), animated: false)
        #expect(delegate.events == ["start", "finish", "rendered false"])

        delegate.events = []
        tiles.missing = { _ in false }
        map.setVisibleMapRect(MKMapRect(x: MKMapSize.world.width / 2, y: MKMapSize.world.height / 2,
                                        width: MKMapSize.world.width / 8, height: MKMapSize.world.height / 8), animated: false)
        #expect(delegate.events == ["start", "finish", "rendered true"])
    }

    // A delegate that moves the map when a round ends starts a round of its own, counted apart from the first.
    @Test func aRoundStartedByTheDelegateIsCountedOnItsOwn() {
        let map = makeMap(width: 512, height: 512)
        let delegate = LoadingDelegate()
        map.delegate = delegate
        tiles.missing = { _ in true }
        delegate.onEnd = { [tiles] map in
            tiles.missing = { _ in false }
            map.setVisibleMapRect(MKMapRect(x: MKMapSize.world.width / 2, y: MKMapSize.world.height / 2,
                                            width: MKMapSize.world.width / 8, height: MKMapSize.world.height / 8), animated: false)
        }
        map.setVisibleMapRect(MKMapRect(x: 0, y: 0, width: MKMapSize.world.width / 4, height: MKMapSize.world.height / 4), animated: false)
        #expect(delegate.events == ["start", "fail true", "start", "finish", "rendered true", "rendered false"])
        #expect(!map.isLoadingTiles)
    }

    @Test func pendingTilesShowACachedParent() {
        let map = makeMap(width: 512, height: 512)
        tiles.answers = false
        tiles.cachedPaths = [MKTileOverlayPath(x: 0, y: 0, z: 0, contentScaleFactor: 1)]
        map.setVisibleMapRect(MKMapRect(x: 0, y: 0, width: MKMapSize.world.width / 4, height: MKMapSize.world.height / 4), animated: false)
        #expect(map.isLoadingTiles)
        #expect(map._tileContents.values.allSatisfy { ($0 as? CGImage) === SolidTileSource.image })
    }

    @Test func tileOverlayThatReplacesContentBecomesTheBaseMap() {
        let map = makeMap()
        let replacement = MKTileOverlay(urlTemplate: "https://tiles.invalid/{z}/{x}/{y}.png")
        replacement.canReplaceMapContent = true
        replacement.attribution = "Other tiles"
        map.addOverlay(replacement)
        #expect(map._baseTileSource === replacement)
        map.removeOverlay(replacement)
        #expect(map._baseTileSource === tiles)
    }

    @Test func annotationsGetViewsFromTheDelegateOrMarkers() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.delegate = delegate
        map.setRegion(MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)), animated: false)
        let here = MKPointAnnotation(coordinate: westCity, title: "here", subtitle: nil)
        let far = MKPointAnnotation(coordinate: eastCity, title: "far", subtitle: nil)
        map.addAnnotations([here, far])
        #expect(map.annotations.count == 2)
        // Only on-screen annotations get views; nil from the delegate means a marker.
        let view = map.view(for: here)
        #expect(view is MKMarkerAnnotationView)
        #expect(map.view(for: far) == nil)
        #expect(delegate.addedViews.count == 1)
        // The marker's tip is on the coordinate.
        let point = map.convert(westCity, toPointTo: map)
        #expect(abs(view!.frame.midX - point.x) < 1e-6 && abs(view!.frame.maxY - point.y) < 1e-6)
        // Moving there makes its view.
        map.setCenter(eastCity, animated: false)
        #expect(map.view(for: far) != nil)
        #expect(map.view(for: here) == nil)
        map.removeAnnotation(far)
        #expect(map.annotations.count == 1)
        #expect(map.view(for: far) == nil)
    }

    @Test func registeredViewsAreMadeAndReused() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.register(CustomPinView.self, forAnnotationViewWithReuseIdentifier: "pin")
        delegate.viewMaker = { map, annotation in
            map.dequeueReusableAnnotationView(withIdentifier: "pin", for: annotation)
        }
        map.delegate = delegate
        map.setRegion(MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)), animated: false)
        let first = MKPointAnnotation(coordinate: westCity)
        map.addAnnotation(first)
        let view = map.view(for: first) as? CustomPinView
        #expect(view != nil)
        #expect(view?.reuseIdentifier == "pin")
        #expect(view?.annotation === first)
        map.removeAnnotation(first)
        let second = MKPointAnnotation(coordinate: westCity)
        map.addAnnotation(second)
        let reused = map.view(for: second) as? CustomPinView
        #expect(reused === view)
        #expect(reused?.reused == 1)
        #expect(reused?.annotation === second)
    }

    @Test func selectionTellsTheDelegateAndStacksOnTop() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.delegate = delegate
        map.setRegion(MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)), animated: false)
        let a = MKPointAnnotation(coordinate: westCity, title: "a", subtitle: nil)
        let b = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 37.76, longitude: -122.42), title: "b", subtitle: nil)
        map.addAnnotations([a, b])
        delegate.events = []
        map.selectAnnotation(a, animated: false)
        #expect(map.selectedAnnotations.count == 1 && map.selectedAnnotations.first === a)
        #expect(map.view(for: a)?.isSelected == true)
        #expect(map._annotationContainer.subviews.last === map.view(for: a))
        map.selectAnnotation(b, animated: false)
        #expect(delegate.events == ["select a", "deselect a", "select b"])
        map.deselectAnnotation(b, animated: false)
        #expect(map.selectedAnnotations.isEmpty)
        #expect(map.view(for: b)?.isSelected == false)
    }

    @Test func zPriorityOrdersViews() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        delegate.viewMaker = { _, annotation in
            let v = CustomPinView(annotation: annotation, reuseIdentifier: nil)
            v.zPriority = annotation.title == "top" ? .max : .min
            return v
        }
        map.delegate = delegate
        map.setCenter(westCity, animated: false)
        let top = MKPointAnnotation(coordinate: westCity, title: "top", subtitle: nil)
        let bottom = MKPointAnnotation(coordinate: westCity, title: "bottom", subtitle: nil)
        map.addAnnotations([top, bottom])
        #expect(map._annotationContainer.subviews.last === map.view(for: top))
    }

    @Test func lowerPriorityViewsHideWhenTheyOverlap() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        delegate.viewMaker = { _, annotation in
            let v = CustomPinView(annotation: annotation, reuseIdentifier: nil)
            v.displayPriority = annotation.title == "high" ? .required : .defaultLow
            return v
        }
        map.delegate = delegate
        map.setCenter(westCity, animated: false)
        let high = MKPointAnnotation(coordinate: westCity, title: "high", subtitle: nil)
        let low = MKPointAnnotation(coordinate: westCity, title: "low", subtitle: nil)
        map.addAnnotations([high, low])
        #expect(map.view(for: low)?.layer.opacity == 0)
        #expect(map.view(for: high)?.layer.opacity == 1)
        map.view(for: low)?.displayPriority = .required
        #expect(map.view(for: low)?.layer.opacity == 1)
    }

    @Test func calloutAccessoryTapsReachTheDelegate() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
        delegate.viewMaker = { _, annotation in
            let v = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
            v.canShowCallout = true
            v.rightCalloutAccessoryView = button
            return v
        }
        map.delegate = delegate
        map.setCenter(westCity, animated: false)
        let a = MKPointAnnotation(coordinate: westCity, title: "a", subtitle: "sub")
        map.addAnnotation(a)
        map.selectAnnotation(a, animated: false)
        #expect(button.superview != nil)
        button.sendActions(for: .touchUpInside)
        #expect(delegate.tappedControl === button)
        map.deselectAnnotation(a, animated: false)
        #expect(button.superview == nil)
    }

    @Test func userLocationFromTheProvider() {
        let provider = FakeLocationProvider()
        MKMapView.userLocationProvider = provider
        defer { MKMapView.userLocationProvider = nil }
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.delegate = delegate
        map.showsUserLocation = true
        #expect(map.userLocation.isUpdating)
        #expect(map.annotations.isEmpty)
        provider.update?(CLLocation(latitude: eastCity.latitude, longitude: eastCity.longitude))
        #expect(map.annotations.count == 1 && map.annotations.first === map.userLocation)
        #expect(delegate.events.contains("location"))
        map.setUserTrackingMode(.follow, animated: false)
        #expect(map.userTrackingMode == .follow)
        #expect(near(map.centerCoordinate.longitude, eastCity.longitude, 1e-6))
        #expect(map.isUserLocationVisible)
        provider.update?(CLLocation(latitude: westCity.latitude, longitude: westCity.longitude))
        #expect(near(map.centerCoordinate.longitude, westCity.longitude, 1e-6))
        #expect(map.view(for: map.userLocation) != nil)
        map.showsUserLocation = false
        #expect(provider.stopped)
        #expect(map.annotations.isEmpty)
    }

    @Test func overlaysGetRenderersAndDraw() {
        let map = makeMap()
        let delegate = RecordingDelegate()
        map.delegate = delegate
        map.setRegion(MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)), animated: false)
        let polygon = MKPolygon(coordinates: [
            CLLocationCoordinate2D(latitude: 37.70, longitude: -122.50), CLLocationCoordinate2D(latitude: 37.70, longitude: -122.30),
            CLLocationCoordinate2D(latitude: 37.85, longitude: -122.40),
        ])
        map.addOverlay(polygon)
        #expect(map.overlays.count == 1)
        let renderer = map.renderer(for: polygon) as? MKPolygonRenderer
        #expect(renderer != nil)
        // The polygon's map-point path, drawn at the map's zoom, lands where the map puts its coordinates.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: map.bounds.size, format: format).image { ctx in map.layer.render(in: ctx.cgContext) }
        let p = map.convert(CLLocationCoordinate2D(latitude: 37.75, longitude: -122.40), toPointTo: map)
        let px = image.cgImage!.bitmap.pixels
        let i = (Int(p.y) * image.cgImage!.width + Int(p.x)) * 4
        #expect(px[i] > 200 && px[i + 2] < 50, "\(px[i]) \(px[i + 1]) \(px[i + 2]) \(px[i + 3]) at \(p)")
        map.removeOverlay(polygon)
        #expect(map.overlays.isEmpty && map.renderer(for: polygon) == nil)
    }
}

@Suite struct SnapshotterTests {
    @Test func rendersTilesAtTheRequestedSize() async throws {
        let options = MKMapSnapshotter.Options()
        options.tileSource = SolidTileSource()
        options.size = CGSize(width: 120, height: 80)
        options.scale = 2
        options.region = MKCoordinateRegion(center: westCity, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        let snapshot = try await MKMapSnapshotter(options: options).start()
        #expect(snapshot.image.size == CGSize(width: 120, height: 80))
        #expect(snapshot.image.scale == 2)
        let center = snapshot.point(for: westCity)
        #expect(abs(center.x - 60) < 0.01 && abs(center.y - 40) < 0.5)
        // Tiles are blue; the corner is under the attribution box, so look in the middle.
        let image = try #require(snapshot.image.cgImage)
        let i = (80 * image.width + 120) * 4
        #expect(image.bitmap.pixels[i + 2] > 200 && image.bitmap.pixels[i] < 50)
    }

    @Test func failsWithoutTiles() async {
        let options = MKMapSnapshotter.Options()
        let source = SolidTileSource()
        source.answers = false
        options.tileSource = source
        options.timeout = 0.2
        await #expect(throws: MKError.self) { try await MKMapSnapshotter(options: options).start() }
    }

    @Test func secondStartWhileLoadingIsThrottled() async {
        let options = MKMapSnapshotter.Options()
        let source = SolidTileSource()
        source.answers = false
        options.tileSource = source
        options.timeout = 0.5
        let snapshotter = MKMapSnapshotter(options: options)
        snapshotter.start(with: .global()) { _, _ in }
        let error: (any Error)? = await withCheckedContinuation { continuation in
            snapshotter.start(with: .global()) { _, error in continuation.resume(returning: error) }
        }
        #expect((error as? MKError)?.code == .loadingThrottled)
    }

    @Test func cameraSetsTheRegion() {
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: 100, height: 100)
        options.camera = MKMapCamera(lookingAtCenter: eastCity, fromDistance: 1000, pitch: 0, heading: 0)
        #expect(near(options.region.center.longitude, eastCity.longitude, 1e-9))
        #expect(near(options.camera.centerCoordinateDistance, 1000, 1e-6))
    }
}
