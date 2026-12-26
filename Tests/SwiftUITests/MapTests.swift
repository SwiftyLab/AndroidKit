import Foundation
import Testing
import UIKitPlatform
@testable import MapKit
@testable import SwiftUI
@testable import UIKit

/// Tiles of one color, handed out at once, so the maps here don't touch the network.
private final class FlatTiles: MKTileSource, @unchecked Sendable {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 19
    var attribution: String? = nil

    static let image: CGImage = {
        let ctx = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)!
        ctx.setFillColor(CGColor(red: 0.9, green: 0.9, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        return ctx.makeImage()!
    }()

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) { result(Self.image) }
    func cachedTileImage(at path: MKTileOverlayPath) -> CGImage? { Self.image }
}

/// A location provider the tests drive.
@MainActor private final class ManualLocations: MKUserLocationProvider {
    var update: (@MainActor (CLLocation) -> Void)?
    func startUpdatingLocation(for mapView: MKMapView, update: @escaping @MainActor (CLLocation) -> Void) { self.update = update }
    func stopUpdatingLocation(for mapView: MKMapView) { update = nil }
}

private let harbor = CLLocationCoordinate2D(latitude: 51.5007, longitude: -0.1246)
private let hill = CLLocationCoordinate2D(latitude: 51.5079, longitude: -0.0877)
private let park = CLLocationCoordinate2D(latitude: 51.5033, longitude: -0.1195)

private struct Place: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
}

private let places = [Place(id: "a", coordinate: harbor), Place(id: "b", coordinate: hill)]

@MainActor @MapContentBuilder private func sampleContent(useMarker: Bool, showUser: Bool) -> some MapContent {
    if useMarker {
        Marker("Harbor", coordinate: harbor).tag("harbor")
    } else {
        Annotation("Harbor", coordinate: harbor) { Text("H") }
    }
    ForEach(places) { place in
        Annotation(coordinate: place.coordinate) { Text(place.id) } label: { EmptyView() }
    }
    if showUser {
        UserAnnotation()
    }
    MapCircle(center: park, radius: 100).stroke(Color.red, lineWidth: 3)
    MapPolyline(coordinates: [harbor, hill])
}

/// Records what a map reports, across a test.
@MainActor private final class MapLog {
    var continuous: [MKMapRect] = []
    var ended: [MKMapRect] = []
    var taps: [CGPoint] = []
    var proxy: MapProxy?
}

/// A map with a position in state, and buttons that set it.
private struct PositionedMap: View {
    @State var position: MapCameraPosition = .rect(MKMapRect(origin: MKMapPoint(harbor), size: MKMapSize(width: 20000, height: 20000)))
    let log: MapLog
    let onPosition: (MapCameraPosition) -> Void

    var body: some View {
        VStack(spacing: 0) {
            MapReader { proxy in
                Map(position: $position) {
                    ForEach(places) { place in
                        Annotation(coordinate: place.coordinate, anchor: .bottom) {
                            Text("Pin \(place.id)").frame(width: 60, height: 30)
                        } label: {
                            EmptyView()
                        }
                    }
                }
                .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
                .mapControls { MapScaleView() }
                .onMapCameraChange(frequency: .continuous) { log.continuous.append($0.rect) }
                .onMapCameraChange { log.ended.append($0.rect) }
                .onAppear { log.proxy = proxy }
            }
            .frame(width: 400, height: 600)
            Button("Hill") { withAnimation(.easeInOut(duration: 0.3)) { position = .region(MKCoordinateRegion(center: hill, latitudinalMeters: 800, longitudinalMeters: 800)) } }
            Button("Back") { position = .rect(MKMapRect(origin: MKMapPoint(harbor), size: MKMapSize(width: 20000, height: 20000))) }
        }
        .onChange(of: position) { _, new in onPosition(new) }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct MapTests {
    init() { MKMapView.defaultTileSource = FlatTiles() }

    func mapView(in hosted: Hosted<some View>) throws -> MKMapView { try #require(hosted.all(MKMapView.self).first) }

    /// The view an annotation showing `text` is hosted in.
    func annotationView(showing text: String, in hosted: Hosted<some View>) -> MKAnnotationView? {
        guard let label = hosted.label(text) else { return nil }
        return sequence(first: label as UIView, next: { $0.superview }).compactMap { $0 as? MKAnnotationView }.first
    }

    /// Drags with one finger from `start` by `offset`, in window coordinates.
    func drag(_ hosted: Hosted<some View>, from start: CGPoint, by offset: CGSize) async {
        TouchIDs.next += 1
        let id = TouchIDs.next
        var time = CACurrentMediaTime() + 100
        func send(_ phase: TouchPhase, _ point: CGPoint) {
            let touch = PlatformTouch(id: id, phase: phase, x: Float(point.x), y: Float(point.y), timestamp: time)
            _TouchRouter.shared.handle([touch], windows: [hosted.window], scale: 1) { hosted.window.sendEvent($0) }
        }
        send(.began, start)
        for step in 1...10 {
            time += 0.016
            send(.moved, CGPoint(x: start.x + offset.width * CGFloat(step) / 10, y: start.y + offset.height * CGFloat(step) / 10))
        }
        time += 0.016
        send(.ended, CGPoint(x: start.x + offset.width, y: start.y + offset.height))
        await hosted.settle()
    }

    // MARK: Content

    @Test func contentBuilderResolvesEveryKindOfContent() {
        let content = sampleContent(useMarker: true, showUser: true)
        let elements = _mapElements(of: content)
        #expect(elements.count == 6)
        guard elements.count == 6 else { return }
        if case .marker(_, let title, _, _, _) = elements[0].kind { #expect(title == "Harbor") } else { Issue.record("not a marker") }
        #expect(elements[0].tag == AnyHashable("harbor"))
        if case .annotation = elements[1].kind {} else { Issue.record("not an annotation") }
        if case .annotation = elements[2].kind {} else { Issue.record("not an annotation") }
        // Each element is identified by where it is: tuple index, then the ForEach id.
        #expect(elements[1].id == [AnyHashable(1), AnyHashable("a")])
        #expect(elements[2].id == [AnyHashable(1), AnyHashable("b")])
        if case .user(_, let content) = elements[3].kind { #expect(content == nil) } else { Issue.record("not the user") }
        if case .circle(_, let radius) = elements[4].kind { #expect(radius == 100) } else { Issue.record("not a circle") }
        #expect(elements[4].style.lineWidth == 3)
        if case .polyline(let points) = elements[5].kind { #expect(points.count == 2) } else { Issue.record("not a line") }
    }

    @Test func annotationsAreSwiftUIViewsHostedOverTheMapAtTheirCoordinates() async throws {
        let log = MapLog()
        let hosted = Hosted(PositionedMap(log: log) { _ in })
        await hosted.settle()
        let map = try mapView(in: hosted)
        let view = try #require(annotationView(showing: "Pin a", in: hosted))
        #expect(view.superview?.isDescendant(of: map) == true)
        // Anchored at its bottom center.
        let point = map.convert(harbor, toPointTo: hosted.window)
        let frame = view.convert(view.bounds, to: hosted.window)
        #expect(abs(frame.midX - point.x) < 0.5)
        #expect(abs(frame.maxY - point.y) < 0.5)
        #expect(frame.size == CGSize(width: 60, height: 30))
        #expect(annotationView(showing: "Pin b", in: hosted) != nil || !map.visibleMapRect.contains(MKMapPoint(hill)))
    }

    @Test func positionBindingMovesTheMapAndTheUserMovingItSetsIt() async throws {
        let log = MapLog()
        var positions: [MapCameraPosition] = []
        let hosted = Hosted(PositionedMap(log: log) { positions.append($0) })
        await hosted.settle()
        let map = try mapView(in: hosted)
        #expect(map.visibleMapRect.contains(MKMapPoint(harbor)))
        #expect(map.mapType == .mutedStandard)
        #expect(map.showsCompass == false)
        #expect(map.showsScale)
        #expect(map.showsPointsOfInterest == false)

        await hosted.tap(text: "Hill")
        await hosted.settle()
        #expect(abs(map.centerCoordinate.latitude - hill.latitude) < 1e-6)
        #expect(abs(map.centerCoordinate.longitude - hill.longitude) < 1e-6)
        #expect(positions.last?.region != nil)

        // The user drags the map: the binding is set to a position of theirs, with no rect or region.
        let center = map.centerCoordinate
        await drag(hosted, from: CGPoint(x: 200, y: 300), by: CGSize(width: 80, height: 0))
        #expect(map.centerCoordinate.longitude < center.longitude)
        let last = try #require(positions.last)
        #expect(last.positionedByUser)
        #expect(last.rect == nil && last.region == nil && last.camera == nil)

        // Setting the same region as before moves the map back to it.
        await hosted.tap(text: "Hill")
        await hosted.settle()
        #expect(abs(map.centerCoordinate.longitude - hill.longitude) < 1e-6)
        #expect(positions.last?.positionedByUser == false)
    }

    @Test func cameraChangesAreReportedContinuouslyAndWhenTheyEnd() async throws {
        let log = MapLog()
        let hosted = Hosted(PositionedMap(log: log) { _ in })
        await hosted.settle()
        let map = try mapView(in: hosted)
        // Once the map has its size.
        #expect(log.ended.last == map.visibleMapRect)
        #expect(log.continuous.last == map.visibleMapRect)
        let endedBefore = log.ended.count, continuousBefore = log.continuous.count
        await drag(hosted, from: CGPoint(x: 200, y: 300), by: CGSize(width: 0, height: 100))
        #expect(log.continuous.count >= continuousBefore + 5)
        #expect(log.ended.count == endedBefore + 1)
        #expect(log.ended.last == map.visibleMapRect)
    }

    @Test func mapProxyConvertsBetweenCoordinatesAndPoints() async throws {
        let log = MapLog()
        let hosted = Hosted(PositionedMap(log: log) { _ in })
        await hosted.settle()
        let map = try mapView(in: hosted)
        let proxy = try #require(log.proxy)
        let local = try #require(proxy.convert(harbor, to: .local))
        let expected = map.convert(harbor, toPointTo: map)
        #expect(abs(local.x - expected.x) < 1e-6 && abs(local.y - expected.y) < 1e-6)
        let global = try #require(proxy.convert(harbor, to: .global))
        let origin = map.convert(CGPoint.zero, to: hosted.window)
        #expect(abs(global.x - (local.x + origin.x)) < 1e-6 && abs(global.y - (local.y + origin.y)) < 1e-6)
        let back = try #require(proxy.convert(global, from: .global))
        #expect(abs(back.latitude - harbor.latitude) < 1e-6 && abs(back.longitude - harbor.longitude) < 1e-6)
        #expect(proxy.convert(harbor, to: .named("elsewhere")) == nil)
        let camera = proxy.camera(framing: MKCoordinateRegion(center: hill, latitudinalMeters: 1000, longitudinalMeters: 1000))
        #expect(abs(camera.centerCoordinate.latitude - hill.latitude) < 1e-4)
        #expect(camera.distance > 1000)
    }

    @Test func userAnnotationShowsItsViewAtTheUsersLocation() async throws {
        let locations = ManualLocations()
        MKMapView.userLocationProvider = locations
        defer { MKMapView.userLocationProvider = nil }
        struct UserMap: View {
            @State var position = MapCameraPosition.userLocation(fallback: .region(MKCoordinateRegion(center: harbor, latitudinalMeters: 2000, longitudinalMeters: 2000)))
            var body: some View {
                Map(position: $position) {
                    UserAnnotation { Text("Me").frame(width: 20, height: 20) }
                }
            }
        }
        let hosted = Hosted(UserMap())
        await hosted.settle()
        let map = try mapView(in: hosted)
        #expect(map.showsUserLocation)
        // The fallback until there's a location.
        #expect(abs(map.centerCoordinate.latitude - harbor.latitude) < 1e-6)
        locations.update?(CLLocation(latitude: park.latitude, longitude: park.longitude))
        await hosted.settle()
        let view = try #require(annotationView(showing: "Me", in: hosted))
        let point = map.convert(park, toPointTo: hosted.window)
        let frame = view.convert(view.bounds, to: hosted.window)
        #expect(abs(frame.midX - point.x) < 0.5 && abs(frame.midY - point.y) < 0.5)
        // Following the user, the map moves to center on them (animated, by the clock).
        #expect(map.userTrackingMode == .follow)
        try await Task.sleep(nanoseconds: 400_000_000)
        await hosted.finishTransitions(0.1)
        #expect(abs(map.centerCoordinate.latitude - park.latitude) < 1e-6)
    }

    @Test func markersAndSelectionByTag() async throws {
        struct Selecting: View {
            @State var selection: String?
            var body: some View {
                VStack {
                    Map(initialPosition: .region(MKCoordinateRegion(center: park, latitudinalMeters: 3000, longitudinalMeters: 3000)), selection: $selection) {
                        Marker("Harbor", systemImage: "star", coordinate: harbor).tag("harbor").tint(.orange)
                        Annotation("Park", coordinate: park) { Text("P").frame(width: 30, height: 30) }.tag("park")
                    }
                    .frame(height: 500)
                    Text("Selected \(selection ?? "none")")
                    Button("Pick harbor") { selection = "harbor" }
                }
            }
        }
        let hosted = Hosted(Selecting())
        await hosted.settle()
        let map = try mapView(in: hosted)
        let marker = try #require(hosted.all(MKMarkerAnnotationView.self).first)
        #expect(marker.annotation?.title == "Harbor")
        #expect(marker.markerTintColor != nil)
        await hosted.tap(text: "Pick harbor")
        await hosted.settle()
        #expect(map.selectedAnnotations.first?.title == "Harbor")
        // Tapping the annotation selects it, as its tag.
        let parkView = try #require(annotationView(showing: "P", in: hosted))
        let frame = parkView.convert(parkView.bounds, to: hosted.window)
        await hosted.tap(CGPoint(x: frame.midX, y: frame.midY))
        try await Task.sleep(nanoseconds: 400_000_000)
        await hosted.settle()
        #expect(hosted.texts.contains("Selected park"))
    }

    @Test func overlaysAreDrawnWithTheirStyles() async throws {
        let hosted = Hosted(Map(initialPosition: .automatic) {
            MapCircle(center: park, radius: 200).foregroundStyle(Color.red)
            MapPolyline(coordinates: [harbor, hill]).stroke(Color.blue, lineWidth: 4)
        })
        await hosted.settle()
        let map = try mapView(in: hosted)
        #expect(map.overlays.count == 2)
        let circle = try #require(map.overlays.first { $0 is MKCircle })
        let renderer = try #require(map.renderer(for: circle) as? MKCircleRenderer)
        #expect(renderer.fillColor != nil)
        let line = try #require(map.overlays.first { $0 is MKPolyline })
        let lineRenderer = try #require(map.renderer(for: line) as? MKPolylineRenderer)
        #expect(lineRenderer.lineWidth == 4)
        // `.automatic` fits the content.
        #expect(map.visibleMapRect.contains(MKMapPoint(harbor)) && map.visibleMapRect.contains(MKMapPoint(hill)))
    }

    @Test func deprecatedRegionMapWithAnnotationItems() async throws {
        struct Legacy: View {
            @State var region = MKCoordinateRegion(center: harbor, latitudinalMeters: 4000, longitudinalMeters: 4000)
            var body: some View {
                VStack {
                    Map(coordinateRegion: $region, annotationItems: places) { place in
                        MapAnnotation(coordinate: place.coordinate) { Text("Old \(place.id)") }
                    }
                    .frame(height: 500)
                    Text(String(format: "Lon %.3f", region.center.longitude))
                }
            }
        }
        let hosted = Hosted(Legacy())
        await hosted.settle()
        #expect(annotationView(showing: "Old a", in: hosted) != nil)
        await drag(hosted, from: CGPoint(x: 200, y: 200), by: CGSize(width: -100, height: 0))
        await hosted.settle()
        let map = try mapView(in: hosted)
        #expect(hosted.texts.contains(String(format: "Lon %.3f", map.region.center.longitude)))
        #expect(!hosted.texts.contains(String(format: "Lon %.3f", harbor.longitude)))
    }

    @Test func removedAnnotationsAndTheirHostedViewsAreFreed() async throws {
        struct Toggling: View {
            @State var show = true
            var body: some View {
                VStack {
                    Map(initialPosition: .region(MKCoordinateRegion(center: harbor, latitudinalMeters: 2000, longitudinalMeters: 2000))) {
                        if show { Annotation("Pin", coordinate: harbor) { Text("Gone soon").frame(width: 40, height: 20) } }
                    }
                    .frame(height: 400)
                    Button("Hide") { show = false }
                }
            }
        }
        let hosted = Hosted(Toggling())
        await hosted.settle()
        weak var view = annotationView(showing: "Gone soon", in: hosted)
        weak var annotation = view?.annotation as? _MapContentAnnotation
        #expect(view != nil && annotation != nil)
        await hosted.tap(text: "Hide")
        await hosted.settle()
        let map = try mapView(in: hosted)
        #expect(map.annotations.isEmpty)
        #expect(view == nil)
        #expect(annotation == nil)
    }

    @Test func automaticPositionFramesContentThatComesLater() async throws {
        struct Later: View {
            @State var show = false
            var body: some View {
                VStack {
                    Map {
                        if show {
                            Annotation("A", coordinate: harbor) { Text("A") }
                            Annotation("B", coordinate: hill) { Text("B") }
                        }
                    }
                    .frame(height: 400)
                    Button("Show") { show = true }
                }
            }
        }
        let hosted = Hosted(Later())
        await hosted.settle()
        let map = try mapView(in: hosted)
        let world = map.visibleMapRect
        await hosted.tap(text: "Show")
        await hosted.settle()
        let rect = map.visibleMapRect
        #expect(rect.width < world.width / 100)
        #expect(rect.contains(MKMapPoint(harbor)) && rect.contains(MKMapPoint(hill)))
    }

    @Test func gesturesOnTheMapRecognizeAlongWithItsOwn() async throws {
        let log = MapLog()
        var drags = 0
        let hosted = Hosted(Map(initialPosition: .region(MKCoordinateRegion(center: harbor, latitudinalMeters: 2000, longitudinalMeters: 2000)))
            .simultaneousGesture(SpatialTapGesture().onEnded { log.taps.append($0.location) })
            .simultaneousGesture(DragGesture(minimumDistance: 1).onChanged { _ in drags += 1 })
            .simultaneousGesture(MagnifyGesture().onChanged { _ in }))
        await hosted.settle()
        await hosted.tap(CGPoint(x: 120, y: 340))
        try await Task.sleep(nanoseconds: 400_000_000)
        await hosted.settle()
        #expect(log.taps.count == 1)
        if let tap = log.taps.first { #expect(abs(tap.x - 120) < 0.5 && abs(tap.y - 340) < 0.5) }
        // A drag both moves the map and reaches the drag gesture.
        let map = try mapView(in: hosted)
        let center = map.centerCoordinate
        await drag(hosted, from: CGPoint(x: 200, y: 300), by: CGSize(width: 0, height: 80))
        #expect(drags > 0)
        #expect(map.centerCoordinate.latitude > center.latitude)
    }
}
}

// MARK: Source compatibility

// Separate, minimal call shapes of the modern Map API: these only need to compile.

private struct ReaderAndPositionShape: View {
    @State private var position: MapCameraPosition = .rect(.world)

    var body: some View {
        MapReader { proxy in
            Map(position: $position)
                .onTapGesture { _ in _ = proxy.convert(harbor, to: .local) }
        }
    }
}

private struct AnchoredAnnotationShape: View {
    var body: some View {
        Map {
            Annotation(coordinate: hill, anchor: .top) { Image(systemName: "flag") } label: { Text("Flag") }
        }
    }
}

private struct UserAnnotationShape: View {
    var body: some View {
        Map { UserAnnotation { Capsule().frame(width: 12, height: 8) } }
    }
}

private struct ModifierShape: View {
    var body: some View {
        Map()
            .mapStyle(.standard)
            .mapControls { MapCompass(); MapScaleView() }
            .mapFeatureSelectionDisabled { _ in false }
            .simultaneousGesture(SpatialTapGesture().onEnded { _ in })
            .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.1).onChanged { _ in })
            .onMapCameraChange(frequency: .onEnd) { _ in }
    }
}

@MainActor private func rectReadAndWrite(_ position: inout MapCameraPosition) {
    if let rect = position.rect { position = .rect(rect.insetBy(dx: 10, dy: 10)) }
}
