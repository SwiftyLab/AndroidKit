import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing

@MainActor @Suite(.sharedState) struct MapShapeRefreshTests {
    private let center = CLLocationCoordinate2D(latitude: 40, longitude: -75)

    @MapContentBuilder private func elements(radius: Double, shift: Double, width: CGFloat) -> some MapContent {
        let east = CLLocationCoordinate2D(latitude: 40, longitude: -74.999 + shift)
        let north = CLLocationCoordinate2D(latitude: 40.001, longitude: -75)
        MapCircle(center: center, radius: radius)
        MapPolyline(coordinates: [center, east]).stroke(lineWidth: width)
        MapPolygon(coordinates: [center, north, east])
        Marker("Library", image: "library", coordinate: center).tag(1)
        Annotation("Exit", coordinate: north, anchor: .bottom) {
            Text("Exit").frame(width: width * 20, height: 20)
        }.tag(2)
    }

    @Test func repeatedUpdatesRestyleExistingShapesAndReplaceOnlyChangedGeometry() throws {
        let map = _SwiftUIMapView(frame: CGRect(x: 0, y: 0, width: 320, height: 440))
        map.tileSource = SolidTileSource()
        let coordinator = _MapCoordinator()
        map.delegate = coordinator
        map._coordinator = coordinator
        var position = MapCameraPosition.region(MKCoordinateRegion(center: center, latitudinalMeters: 1000, longitudinalMeters: 1000))
        var selected: Int?
        let selection = Binding<Int?>(get: { selected }, set: { selected = $0 })
        var environment = EnvironmentValues()
        let reader = _MapReaderStorage()
        environment._mapReader = reader
        environment._mapControlVisibility = .hidden
        environment._mapFeatureSelectionDisabled = { $0.kind == .territory }
        let physical = MapFeature(latitude: 40, longitude: -75, title: "Peak", kind: .physicalFeature, pointOfInterestCategory: nil)
        #expect(environment._mapFeatureSelectionDisabled?(physical) == false)
        func apply(_ radius: Double, _ shift: Double, _ width: CGFloat) {
            let entries = _mapElements(of: elements(radius: radius, shift: shift, width: width))
            let config = _MapViewRepresentable(position: Binding(get: { position }, set: { position = $0 }),
                bounds: nil, interactionModes: [.zoom, .pan], selection: _MapSelection(selection),
                elements: entries, showsUserLocation: false)
            coordinator.update(map, with: config, environment: environment)
            map.layoutIfNeeded()
        }
        apply(30, 0, 2)
        #expect(reader.mapView === map && !map.showsCompass && !map.showsScale)
        let initial = map.overlays
        try #require(initial.count == 3)
        let line = try #require(initial.compactMap { $0 as? MKPolyline }.first)
        let circle = try #require(initial.compactMap { $0 as? MKCircle }.first)
        let fill = try #require(map.renderer(for: circle) as? MKCircleRenderer)
        let stroke = try #require(map.renderer(for: line) as? MKPolylineRenderer)
        #expect(stroke.lineWidth == 2 && stroke.strokeColor != nil && stroke.fillColor == nil)
        #expect(fill.fillColor != nil && fill.strokeColor == nil)
        let exit = try #require(map.annotations.first { $0.title == "Exit" })
        let hosted = try #require(map.view(for: exit) as? _MapHostingAnnotationView)
        #expect(hosted.bounds.width == 40 && hosted.centerOffset.y == -10)
        selected = 1
        apply(30, 0, 4)
        #expect(initial.allSatisfy { item in map.overlays.contains { $0 === item } })
        #expect(map.renderer(for: line) === stroke && stroke.lineWidth == 4)
        #expect(map.selectedAnnotations.first?.title == "Library")
        #expect(map.view(for: exit) === hosted && hosted.bounds.width == 80)
        map.selectAnnotation(exit, animated: false)
        #expect(selected == 2)
        apply(40, 0, 4)
        #expect(!map.overlays.contains { $0 === circle })
        #expect(map.overlays.contains { $0 === line })
        apply(40, 0.001, 4)
        #expect(!map.overlays.contains { $0 === line })
        #expect(map.overlays.count == 3)
        let doubleTap = try #require(map.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first { $0.numberOfTapsRequired == 2 })
        doubleTap.state = .ended
        #expect(position.positionedByUser)
        _MapViewRepresentable.dismantleUIView(map, coordinator: coordinator)
        #expect(reader.mapView == nil && map.annotations.isEmpty && hosted.annotation == nil)
    }

    @Test func placeholderAnnotationsCanBeResizedBeforeTheyHaveACoordinate() throws {
        let circle = MapCircle(center: center, radius: 20)
        let element = try #require(_mapElements(of: circle).first)
        let placeholder = _MapContentAnnotation(element)
        #expect(!CLLocationCoordinate2DIsValid(placeholder.coordinate))
        let view = _MapHostingAnnotationView(_annotation: placeholder, reuseIdentifier: nil)
        view.setContent(AnyView(Text("Boarding").frame(width: 92, height: 25)), anchor: .topLeading)
        #expect(view.bounds.size == CGSize(width: 92, height: 25))
        #expect(view.centerOffset == CGPoint(x: 46, y: 12.5))
        view.controller.preferredContentSize = CGSize(width: 120, height: 40)
        #expect(view.controller.view.frame == view.bounds)
        let user = UserAnnotation<EmptyView>(anchor: .center)
        let content = try #require(user.content)
        let location = UserLocation(location: nil, heading: nil)
        let empty = UIHostingController(rootView: content(location))
        #expect(empty.sizeThatFits(in: .zero) == .zero)
    }
}
