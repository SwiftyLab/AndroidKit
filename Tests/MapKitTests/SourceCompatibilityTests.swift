import Foundation
import Testing
@testable import MapKit

@MainActor @Suite(.serialized, .sharedState) struct SourceCompatibilityTests {
    @Test func delegateMadeViewsAndRegisteredDefaults() {
        let screen = MapScreen()
        screen.loadViewIfNeeded()
        screen.mapView.tileSource = SolidTileSource()
        screen.mapView.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        screen.mapView.layoutIfNeeded()
        let here = CLLocationCoordinate2D(latitude: 10, longitude: 10)
        screen.mapView.region = MKCoordinateRegion(center: here, span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1))
        let pin = Pin(here, title: "pin")
        let bare = BarePin()
        bare.coordinate = here
        screen.mapView.addAnnotations([pin, bare])
        #expect(screen.mapView.view(for: pin) is RingAnnotationView)
        #expect(screen.mapView.view(for: bare) is GenericMarkerView<UILabel>)
        #expect(bare.title == nil)
        screen.traceOutline(of: screen.mapView.visibleMapRect.insetBy(dx: 1000, dy: 1000))
        #expect(screen.mapView.renderer(for: screen.outlineShape!) is MKPolygonRenderer)
        #expect(screen.mapView(screen.mapView, viewFor: MKUserLocation()) == nil)
        #expect(screen.mapView.zoomLevel() != nil)
        #expect(MKMapView(frame: .zero).zoomLevel() == nil)
        #expect(MKMapPoint(here) == MKMapPoint(here))
    }

    @Test func subclassedSnapshotsAndUserLocations() {
        let snapshotter = HeldSnapshotter(options: snapshotOptions(at: CLLocationCoordinate2D(), edge: 500, size: CGSize(width: 10, height: 10)))
        snapshotter.start { _, _ in }
        #expect(snapshotter.heldHandlers.count == 1)
        #expect(FixedSnapshot().point(for: CLLocationCoordinate2D()) == CGPoint(x: 5, y: 6))
        #expect(StubUserLocation(CLLocationCoordinate2D(latitude: 2, longitude: 3)).location?.coordinate.latitude == 2)
        #expect(SamplePlacemark().locality == "Town")
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 40, longitude: -70), span: MKCoordinateSpan(latitudeDelta: 2, longitudeDelta: 4))
        #expect(region.upperRightCorner.longitude == -68)
    }
}
