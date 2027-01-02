import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing

@MainActor @Suite(.sharedState) struct MapBindingJourneyTests {
    private let center = CLLocationCoordinate2D(latitude: 41.5, longitude: -72.7)

    @Test func movingBetweenRegionAndRectangleMapsChangesTheirBackingBindings() throws {
        struct Place: Identifiable {
            let id: Int
            let point: CLLocationCoordinate2D
        }
        var region = MKCoordinateRegion(center: center, latitudinalMeters: 600, longitudinalMeters: 500)
        let byRegion = Map(coordinateRegion: Binding(get: { region }, set: { region = $0 }),
                           interactionModes: .pan, showsUserLocation: true)
        let newRegion = MKCoordinateRegion(center: center, latitudinalMeters: 300, longitudinalMeters: 250)
        byRegion.position?.wrappedValue = .region(newRegion)
        #expect(region.span.latitudeDelta == newRegion.span.latitudeDelta && byRegion.showsUserLocation)
        var rect = MKMapRect(region: region)
        let binding = Binding(get: { rect }, set: { rect = $0 })
        let plain = Map(mapRect: binding, interactionModes: .zoom)
        let stops = [Place(id: 10, point: center), Place(id: 20, point: .init(latitude: 41.6, longitude: -72.7))]
        let annotated = Map(mapRect: binding, annotationItems: stops) { place in
            MapPin(coordinate: place.point, tint: .blue)
        }
        let moved = MKMapRect(x: 100, y: 120, width: 320, height: 240)
        plain.position?.wrappedValue = .rect(moved)
        #expect(annotated.position?.wrappedValue.rect == moved && rect == moved)
        let pins = _mapElements(of: annotated.content)
        #expect(pins.compactMap { $0.coordinate?.latitude } == stops.map { $0.point.latitude })
        #expect(Set(pins.map(\.id)).count == stops.count)
    }

    @Test func selectionFollowsTagsAcrossBoundAndAutomaticallyFramedMaps() throws {
        var selected: Int?
        let selection = Binding(get: { selected }, set: { selected = $0 })
        var camera = MapCameraPosition.automatic
        let position = Binding(get: { camera }, set: { camera = $0 })
        let bounds = MapCameraBounds(minimumDistance: 10, maximumDistance: 5000)
        let automatic = Map(bounds: bounds, interactionModes: .pan)
        let controlled = Map(position: position, bounds: bounds, interactionModes: .zoom)
        #expect(automatic.position == nil && automatic.bounds?.minimumDistance == 10)
        #expect(controlled.interactionModes == .zoom && _mapElements(of: controlled.content).isEmpty)
        let stop = center
        let tags = Map(selection: selection) {
            ForEach(0..<3) { index in
                Marker(String(index), coordinate: stop).tag(index)
            }
        }
        let elements = _mapElements(of: tags.content)
        #expect(elements.compactMap { $0.tag as? Int } == [0, 1, 2])
        let detail = Map(position: position, selection: selection) {
            Annotation(String("Stop"), coordinate: stop, anchor: .bottom) { Text("2") }.tag(2)
        }
        tags.selection?.set(elements.last?.tag)
        #expect(detail.selection?.get() == AnyHashable(2) && selected == 2)
        let region = MKCoordinateRegion(center: stop, latitudinalMeters: 100, longitudinalMeters: 100)
        detail.position?.wrappedValue = .region(region)
        #expect(controlled.position?.wrappedValue.region?.center.latitude == stop.latitude)
        detail.selection?.set(nil)
        #expect(tags.selection?.get() == nil)
    }

    @MapContentBuilder private func landmarks(_ place: MKMapItem) -> some MapContent {
        Annotation("Entrance", coordinate: center, anchor: .bottom, accessoryAnchor: .top) { Text("A") }
        Annotation(item: place, anchor: .top, accessoryAnchor: .bottom) { Text("B") }
        Marker("Gallery", monogram: Text("G"), coordinate: center)
        Marker("Library", image: "library-pin", coordinate: center)
        Marker(item: place)
        UserAnnotation<EmptyView>(anchor: .bottom)
    }

    @Test func typeErasedContentRetainsMarkerLabelsIconsAndAnchors() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: center))
        item.name = "Museum"
        let content = AnyMapContent(landmarks(item))
        let elements = _mapElements(of: AnyMapContent(content))
        #expect(elements.map(\.id) == _mapElements(of: content).map(\.id))
        let labels = elements.compactMap { element -> String? in
            switch element.kind {
            case let .annotation(_, _, _, title): return title
            case let .marker(_, title, _, image, monogram): return monogram ?? image ?? title
            case let .user(anchor, view):
                #expect(anchor == .bottom && view != nil)
                return "User"
            default: return nil
            }
        }
        #expect(labels == ["Entrance", "Museum", "G", "library-pin", "Museum", "User"])
    }

    @Test func customImageSizingDoesNotInterfereWithSelectedMarkerAndScaleLayout() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let size = CGSize(width: 16, height: 10)
        let glyph = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            UIColor.red.setFill()
            renderer.fill(CGRect(origin: .zero, size: size))
        }
        let pin = MKAnnotationView(annotation: nil, reuseIdentifier: "image")
        pin.image = glyph
        #expect(pin.bounds.size == size && pin.layer.contentsScale == 2)
        pin.image = nil
        #expect(pin.layer.contents == nil && pin.layer.contentsScale == 1)
        let marker = MKMarkerAnnotationView(annotation: nil, reuseIdentifier: "marker")
        marker.glyphTintColor = .white
        marker.selectedGlyphImage = glyph
        marker.selectedZPriority = MKAnnotationViewZPriority(900)
        let original = marker.bounds.size
        marker.setSelected(true, animated: false)
        #expect(marker.bounds.width > original.width && marker.selectedGlyphImage === glyph)
        #expect(marker.selectedZPriority > marker.zPriority)
        marker.setSelected(false, animated: false)
        #expect(marker.bounds.size == original)
        let scale = MKScaleView(mapView: nil)
        scale.legendAlignment = .trailing
        #expect(scale.legendAlignment == .trailing && scale.layer.needsDisplay())
        let circle = MKCircle(center: center, radius: 40)
        let renderer = MKOverlayRenderer(overlay: circle)
        renderer.blendMode = .multiply
        #expect(renderer.blendMode == .multiply && renderer.overlay === circle)
    }
}
