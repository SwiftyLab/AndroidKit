import Foundation
import Testing
@testable import MapKit

private let harbor = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)

/// Tiles of one color that arrive after a delay, on another thread.
final class SlowTileSource: MKTileSource, @unchecked Sendable {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 19
    let attribution: String? = nil
    let delay: TimeInterval
    init(delay: TimeInterval) { self.delay = delay }

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { result(SolidTileSource.image) }
    }
}

/// A tile overlay over the base map, of red tiles handed out at once.
final class TintTileOverlay: NSObject, MKOverlay, MKTileSource, @unchecked Sendable {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 19
    let attribution: String? = nil
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D() }
    var boundingMapRect: MKMapRect { .world }

    static let image: CGImage = {
        let ctx = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)!
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return ctx.makeImage()!
    }()

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) { result(Self.image) }
}

@MainActor final class TileRendererDelegate: NSObject, MKMapViewDelegate {
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        MKTileOverlayRenderer(overlay: overlay)
    }
}

@MainActor final class CountingLocationProvider: MKUserLocationProvider {
    var starts = 0
    var stops = 0
    func startUpdatingLocation(for mapView: MKMapView, update: @escaping @MainActor (CLLocation) -> Void) { starts += 1 }
    func stopUpdatingLocation(for mapView: MKMapView) { stops += 1 }
}

/// Edge cases of the map view's state outside the usual sequence of calls.
@MainActor @Suite(.serialized, .sharedState) struct MapViewEdgeCaseTests {
    let tiles = SolidTileSource()

    @Test func regionSetBeforeLayoutReadsBackAndSurvivesRecentering() {
        let map = MKMapView(frame: .zero)
        map.tileSource = tiles
        map.setRegion(MKCoordinateRegion(center: harbor, span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)), animated: false)
        #expect(map.region.span.latitudeDelta > 0.1)
        #expect(map.visibleMapRect.width > 0)
        #expect(map.camera.centerCoordinateDistance > 0)
        let moved = CLLocationCoordinate2D(latitude: 48.85, longitude: 2.35)
        map.setCenter(moved, animated: false)
        map.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        map.layoutIfNeeded()
        #expect(map.region.span.longitudeDelta < 1)
        #expect(map.region.span.longitudeDelta >= 0.2 - 1e-6)
        #expect(near(map.centerCoordinate.longitude, moved.longitude, 1e-6))
    }

    @Test func cameraSetBeforeLayoutKeepsItsDistance() {
        let map = MKMapView(frame: .zero)
        map.tileSource = tiles
        map.camera = MKMapCamera(lookingAtCenter: harbor, fromDistance: 2000, pitch: 0, heading: 0)
        map.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        map.layoutIfNeeded()
        #expect(near(map.camera.centerCoordinateDistance, 2000, 1))
    }

    @Test func selectingAnAnnotationNotOnTheMapDoesNothing() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        map.tileSource = tiles
        map.layoutIfNeeded()
        let stray = MKPointAnnotation(coordinate: map.centerCoordinate, title: "stray", subtitle: nil)
        map.selectAnnotation(stray, animated: false)
        #expect(map.selectedAnnotations.isEmpty)
        #expect(map.view(for: stray) == nil)
        #expect(!map._annotationContainer.subviews.contains { $0 is MKAnnotationView })
    }

    @Test func tileOverlayOverTheBaseMapDraws() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        map.tileSource = tiles
        map.layoutIfNeeded()
        let delegate = TileRendererDelegate()
        map.delegate = delegate
        let overlay = TintTileOverlay()
        map.addOverlay(overlay)
        #expect(map.renderer(for: overlay) is MKTileOverlayRenderer)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // The first draw asks for the tiles; they arrive at once and the next draw shows them.
        _ = UIGraphicsImageRenderer(size: map.bounds.size, format: format).image { ctx in map.layer.render(in: ctx.cgContext) }
        let image = UIGraphicsImageRenderer(size: map.bounds.size, format: format).image { ctx in map.layer.render(in: ctx.cgContext) }
        let px = image.cgImage!.bitmap.pixels
        let i = (100 * image.cgImage!.width + 100) * 4
        #expect(px[i] > 200 && px[i + 2] < 50, "\(px[i]) \(px[i + 1]) \(px[i + 2])")
    }

    @Test func userLocationStopsOffScreenAndWhenFreed() {
        let provider = CountingLocationProvider()
        MKMapView.userLocationProvider = provider
        defer { MKMapView.userLocationProvider = nil }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        var map: MKMapView? = MKMapView(frame: window.bounds)
        map!.tileSource = tiles
        window.addSubview(map!)
        map!.showsUserLocation = true
        #expect(provider.starts == 1)
        map!.removeFromSuperview()
        #expect(provider.stops == 1 && !map!.userLocation.isUpdating)
        window.addSubview(map!)
        #expect(provider.starts == 2)
        map!.removeFromSuperview()
        #expect(provider.stops == 2)
        map = nil
        #expect(provider.stops == 2)

        var unattached: MKMapView? = MKMapView(frame: .zero)
        unattached!.showsUserLocation = true
        #expect(provider.starts == 3)
        unattached = nil
        #expect(provider.stops == 3)
    }
}

@Suite struct MultiPointBufferTests {
    @Test func pointsReturnsOneBuffer() {
        let line = MKPolyline(coordinates: [harbor, CLLocationCoordinate2D(latitude: 52, longitude: 0)])
        let first = line.points()
        #expect(first == line.points())
        #expect(first[1] == MKMapPoint(CLLocationCoordinate2D(latitude: 52, longitude: 0)))
    }
}

@Suite struct SnapshotterCancellationTests {
    func options(delay: TimeInterval) -> MKMapSnapshotter.Options {
        let options = MKMapSnapshotter.Options()
        options.tileSource = SlowTileSource(delay: delay)
        options.size = CGSize(width: 64, height: 64)
        options.scale = 1
        options.region = MKCoordinateRegion(center: harbor, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        return options
    }

    @Test func cancelEndsAnAwaitedStart() async {
        let snapshotter = MKMapSnapshotter(options: options(delay: 0.3))
        let task = Task.detached { try await snapshotter.start() }
        try? await Task.sleep(nanoseconds: 50_000_000)
        snapshotter.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!snapshotter.isLoading)
    }

    @Test func cancellingTheTaskEndsTheStart() async {
        let snapshotter = MKMapSnapshotter(options: options(delay: 2))
        let task = Task.detached { try await snapshotter.start() }
        try? await Task.sleep(nanoseconds: 50_000_000)
        let began = Date()
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(Date().timeIntervalSince(began) < 1)
        #expect(!snapshotter.isLoading)
    }

    @Test func aRestartDropsOnlyTheCancelledRender() async throws {
        // Tiles come only when the test hands them out, so how slow the machine is doesn't change what happens.
        let tiles = GatedTileSource()
        let gated = options(delay: 0)
        gated.tileSource = tiles
        let snapshotter = MKMapSnapshotter(options: gated)
        let firstCalls = _Counter(), secondCalls = _Counter()
        snapshotter.start(with: .global()) { _, _ in firstCalls.add() }
        let firstTiles = tiles.pending
        #expect(firstTiles > 0)
        snapshotter.cancel()
        snapshotter.start(with: .global()) { snapshot, _ in if snapshot != nil { secondCalls.add() } }
        #expect(tiles.pending > firstTiles)
        // The cancelled render gets its tiles first: the second still loads.
        tiles.deliver(first: firstTiles)
        #expect(snapshotter.isLoading)
        tiles.deliver(first: tiles.pending)
        let deadline = Date().addingTimeInterval(10)
        while secondCalls.value == 0 && Date() < deadline { try await Task.sleep(nanoseconds: 2_000_000) }
        #expect(firstCalls.value == 0)
        #expect(secondCalls.value == 1)
        #expect(!snapshotter.isLoading)
    }
}

/// Tiles of one color that arrive only when `deliver` hands them out.
final class GatedTileSource: MKTileSource, @unchecked Sendable {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 19
    let attribution: String? = nil
    private let lock = NSLock()
    private var waiting: [@Sendable (CGImage?) -> Void] = []

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) {
        lock.withLock { waiting.append(result) }
    }

    /// How many requests wait for their tile.
    var pending: Int { lock.withLock { waiting.count } }

    /// Answers the `count` oldest requests.
    func deliver(first count: Int) {
        let answered: [@Sendable (CGImage?) -> Void] = lock.withLock {
            let n = min(count, waiting.count)
            defer { waiting.removeFirst(n) }
            return Array(waiting.prefix(n))
        }
        for result in answered { result(SolidTileSource.image) }
    }
}

final class _Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}
