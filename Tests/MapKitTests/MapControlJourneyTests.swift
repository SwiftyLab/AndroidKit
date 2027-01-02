import CoreLocation
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapControlJourneyTests {
    private final class Delegate: NSObject, MKMapViewDelegate {}
    private let center = CLLocationCoordinate2D(latitude: 39.5, longitude: -90)
    private let frame = CGRect(x: 0, y: 0, width: 320, height: 220)

    private func restoredMap() throws -> MKMapView {
        let map = try #require(MKMapView(coder: NSCoder()))
        map.tileSource = SolidTileSource()
        map.frame = frame
        map.layoutIfNeeded()
        map.centerCoordinate = center
        return map
    }

    @Test func configurationAndCameraCopiesRemainIndependentOfTheOriginals() throws {
        let map = try restoredMap()
        let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        let category = MKPointOfInterestCategory(rawValue: "City.Stop")
        config.pointOfInterestFilter = MKPointOfInterestFilter(excluding: [category])
        map.preferredConfiguration = config
        let restored = try #require(map.preferredConfiguration as? MKStandardMapConfiguration)
        #expect(restored !== config && restored.emphasisStyle == .muted)
        #expect(restored.pointOfInterestFilter?.excludes(category) == true)
        let item = MKMapItem(placemark: MKPlacemark(coordinate: center))
        let suggested = MKMapCamera(lookingAt: item, forViewSize: frame.size, allowPitch: false)
        #expect(suggested.centerCoordinate.latitude == center.latitude && suggested.centerCoordinateDistance > 0)
        let camera = MKMapCamera(lookingAtCenter: center, fromDistance: 800, pitch: 0, heading: 30, altitude: 800)
        let copy = try #require(camera.copy(with: nil) as? MKMapCamera)
        camera.altitude = 500
        #expect(copy.altitude == 800 && camera.centerCoordinateDistance == 500)
        map.camera = copy
        let rect = map.visibleMapRect
        map.cameraBoundary = MKMapView.CameraBoundary(mapRect: rect)
        map.visibleMapRect = rect
        #expect(map.cameraBoundary != nil && map.visibleMapRect.width > 0)
        #expect(MKMapView.CameraBoundary(coder: NSCoder()) == nil)
        let span = MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.1)
        #expect(NSValue(MKCoordinate: center).mkCoordinateValue.latitude == center.latitude)
        #expect(NSValue(MKCoordinateSpan: span).mkCoordinateSpanValue.longitudeDelta == span.longitudeDelta)
    }

    @Test func restoredMapControlsRenderAndKeepTheirTrackingTarget() throws {
        let map = try restoredMap()
        let scale = try #require(MKScaleView(coder: NSCoder()))
        let compass = try #require(MKCompassButton(coder: NSCoder()))
        let tracking = try #require(MKUserTrackingButton(coder: NSCoder()))
        let bar = try #require(MKUserTrackingBarButtonItem(coder: NSCoder()))
        bar.mapView = map
        scale.mapView = map
        compass.mapView = map
        tracking.mapView = map
        map.userTrackingMode = .none
        #expect(bar.mapView === map && tracking.mapView === map)
        #expect(scale.intrinsicContentSize == scale.sizeThatFits(frame.size))
        #expect(tracking.sizeThatFits(frame.size) == tracking.intrinsicContentSize)
        #expect(MKCompassButton(frame: frame).intrinsicContentSize == compass.intrinsicContentSize)
        tracking.touchesBegan([], with: nil)
        tracking.touchesEnded([], with: nil)
        #expect(map.userTrackingMode == .none)
        for control: UIView in [scale, compass, tracking] {
            let size = control.intrinsicContentSize
            control.frame = CGRect(origin: .zero, size: size)
            let image = UIGraphicsImageRenderer(size: size).image { _ in control.draw(control.bounds) }
            #expect(image.size == size && image.cgImage != nil)
        }
    }

    @Test func selectingAStopAndClusteringPinsUseTheDefaultDelegateFallbacks() throws {
        let map = try restoredMap()
        let delegate = Delegate()
        map.delegate = delegate
        let first = MKPointAnnotation()
        first.coordinate = center
        let last = MKPointAnnotation()
        last.coordinate = CLLocationCoordinate2D(latitude: center.latitude + 0.001, longitude: center.longitude)
        map.addAnnotations([first, last])
        map.selectedAnnotations = [first]
        #expect(map.selectedAnnotations.first === first && map.annotationVisibleRect.width > 0)
        let cluster = delegate.mapView(map, clusterAnnotationForMemberAnnotations: [first, last])
        #expect(cluster.memberAnnotations.count == 2)
        #expect(delegate.mapView(map, viewFor: first) == nil && delegate.mapView(map, selectionAccessoryFor: last) == nil)
        let pin = MKPinAnnotationView(annotation: first, reuseIdentifier: "stop")
        pin.frame = CGRect(x: 0, y: 0, width: 36, height: 56)
        let colors: [(MKPinAnnotationColor, UIColor)] = [
            (.red, MKPinAnnotationView.redPinColor()), (.green, MKPinAnnotationView.greenPinColor()),
            (.purple, MKPinAnnotationView.purplePinColor())
        ]
        for (color, tint) in colors {
            pin.pinColor = color
            #expect(pin.pinColor == color && pin.pinTintColor == tint)
            let image = UIGraphicsImageRenderer(size: pin.bounds.size).image { _ in pin.draw(pin.bounds) }
            #expect(image.cgImage != nil)
        }
        delegate.mapViewWillStartRenderingMap(map)
        delegate.mapView(map, annotationView: pin, calloutAccessoryControlTapped: UIButton())
        delegate.mapView(map, annotationView: pin, didChange: .ending, fromOldState: .dragging)
        delegate.mapView(map, didUpdate: map.userLocation)
        delegate.mapView(map, didChange: .none, animated: false)
        let failure = NSError(domain: "MapControlTests", code: 1)
        delegate.mapView(map, didFailToLocateUserWithError: failure)
        delegate.mapViewDidFailLoadingMap(map, withError: failure)
        delegate.mapView(map, didAddOverlayViews: [])
        #expect(map.selectedAnnotations.first === first)
        map.selectedAnnotations = []
        #expect(map.selectedAnnotations.isEmpty)
    }

    @Test func selectionAccessoriesRetainTheRequestedDetailPresentation() throws {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: center))
        let details = MKMapItemDetailViewController(mapItem: item)
        let restored = try #require(MKMapItemDetailViewController(coder: NSCoder()))
        restored.mapItem = item
        #expect(details.mapItem === item && restored.mapItem === item)
        let styles: [MKSelectionAccessory.MapItemDetailPresentationStyle] = [
            .automatic(presentationViewController: details), .callout, .callout(.compact), .openInMaps,
            .sheet(presentedFrom: restored)
        ]
        for style in styles {
            #expect(MKSelectionAccessory.mapItemDetail(style).presentationStyle === style)
        }
    }

    @Test func pinColorsAreTheSystemColorsAndOneFixedPurple() {
        #expect(MKPinAnnotationView.redPinColor() === UIColor.systemRed)
        #expect(MKPinAnnotationView.greenPinColor() === UIColor.systemGreen)
        let purple = MKPinAnnotationView.purplePinColor()
        #expect(purple === MKPinAnnotationView.purplePinColor())
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        #expect(purple.getRed(&r, green: &g, blue: &b, alpha: &a))
        #expect([r, g, b, a].map { Int(($0 * 255).rounded()) } == [201, 105, 224, 255])
        let pin = MKPinAnnotationView(annotation: nil, reuseIdentifier: nil)
        #expect(pin.pinColor == .red)
        pin.pinTintColor = .systemGreen
        #expect(pin.pinColor == .green)
        for other: UIColor? in [.systemPurple, .green, .blue, nil] {
            pin.pinTintColor = other
            #expect(pin.pinColor == .red)
        }
    }
}
