import CoreLocation
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapGestureAndSelectionTests {
    private let center = CLLocationCoordinate2D(latitude: 40, longitude: -75)

    private func makeMap() -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        map.tileSource = SolidTileSource()
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 10_000, longitudinalMeters: 12_000)
        map.layoutIfNeeded()
        return map
    }

    @Test func pinchAndDoubleTapHoldTheGeographicAnchorAndNotifyTheDelegate() throws {
        let map = makeMap()
        let recorder = RecordingDelegate()
        map.setCameraZoomRange(nil, animated: false)
        #expect(map.cameraZoomRange.minCenterCoordinateDistance == 0)
        #expect(map.cameraZoomRange.maxCenterCoordinateDistance.isInfinite)
        map.delegate = recorder
        let gestures = map.gestureRecognizers ?? []
        let pinch = try #require(gestures.compactMap { $0 as? UIPinchGestureRecognizer }.first)
        let doubleTap = try #require(gestures.compactMap { $0 as? UITapGestureRecognizer }.first { $0.numberOfTapsRequired == 2 })
        let before = map.visibleMapRect.width
        let anchor = pinch.location(in: map)
        let position = map.convert(anchor, toCoordinateFrom: map)
        pinch.state = .began
        pinch.scale = 2
        pinch.state = .changed
        pinch.state = .ended
        let after = map.convert(position, toPointTo: map)
        #expect(abs(after.x - anchor.x) < 0.01 && abs(after.y - anchor.y) < 0.01)
        #expect(abs(map.visibleMapRect.width / before - 0.5) < 0.001)
        doubleTap.state = .ended
        #expect(abs(map.visibleMapRect.width / before - 0.25) < 0.001)
        #expect(recorder.events.filter { $0 == "will" || $0 == "did" } == ["will", "did", "will", "did"])
        let locked = map.visibleMapRect
        map.isZoomEnabled = false
        doubleTap.reset()
        doubleTap.state = .ended
        #expect(map.visibleMapRect == locked)
    }

    @Test func mapAndSnapshotRespectConfigurationChangesAndDetachedControls() {
        let map = makeMap()
        let options = MKMapSnapshotter.Options()
        options.tileSource = SolidTileSource()
        let standard = MKMapConfiguration()
        standard.elevationStyle = .realistic
        let copy = standard.copy() as? MKStandardMapConfiguration
        #expect(copy?.elevationStyle == .realistic)
        let hybrid = MKHybridMapConfiguration()
        hybrid.showsTraffic = true
        hybrid.pointOfInterestFilter = MKPointOfInterestFilter(excluding: [.cafe])
        map.preferredConfiguration = hybrid
        options.preferredConfiguration = MKImageryMapConfiguration()
        #expect(map.mapType == .hybrid && map.showsTraffic && options.mapType == .satellite)
        #expect(map.pointOfInterestFilter?.excludes(.cafe) == true)
        #expect(map.pointOfInterestFilter?.includes(.park) == true)
        standard._apply(to: map)
        standard._apply(to: options)
        #expect(map.mapType == .standard && options.mapType == .standard)
        let point = MKMapPoint(center)
        let boundary = MKMapView.CameraBoundary(mapRect: MKMapRect(origin: point, size: MKMapSize(width: 0, height: 0)))
        #expect(boundary?.mapRect.origin == point)
        let scale = MKScaleView(mapView: map)
        let tracking = MKUserTrackingButton(mapView: map)
        let replacement = makeMap()
        scale.mapView = replacement
        tracking.mapView = nil
        map.centerCoordinate = CLLocationCoordinate2D(latitude: 39, longitude: -76)
        #expect(scale.mapView === replacement && tracking.mapView == nil)
        let size = tracking.intrinsicContentSize
        tracking.frame = CGRect(origin: .zero, size: size)
        let rendered = UIGraphicsImageRenderer(size: size).image { _ in tracking.draw(tracking.bounds) }
        #expect(rendered.cgImage != nil)
    }

    @Test func selectedOffscreenFeatureKeepsItsViewUntilDeselection() throws {
        let map = makeMap()
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        let place = MKMapFeatureAnnotation(featureType: .pointOfInterest,
            coordinate: CLLocationCoordinate2D(latitude: 42, longitude: -75), title: "Visitor Center")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { context in
            context.cgContext.setFillColor(UIColor.red.cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }
        let icon = MKIconStyle(backgroundColor: .green, image: image)
        map.addAnnotation(place)
        #expect(map.view(for: place) == nil)
        map.selectAnnotation(place, animated: false)
        let marker = try #require(map.view(for: place) as? MKMarkerAnnotationView)
        marker.markerTintColor = icon.backgroundColor
        marker.glyphImage = icon.image
        #expect(marker.isSelected && marker.selectedGlyphImage == nil)
        let glyph = UIGraphicsImageRenderer(size: CGSize(width: 52, height: 72)).image { _ in marker.draw(marker.bounds) }
        #expect(glyph.cgImage != nil && marker.glyphImage === image)
        map._updateAnnotationViews()
        #expect(map.view(for: place) === marker && !marker._collisionHidden)
        map.deselectAnnotation(place, animated: false)
        #expect(map.view(for: place) == nil && map.selectedAnnotations.isEmpty)
    }

    @Test func annotationCalloutLaysOutAllThreeAccessoriesAndReleasesThemOnDismissal() throws {
        let map = makeMap()
        let place = MKPointAnnotation(coordinate: center)
        place.title = "Bridge"
        place.subtitle = "South entrance"
        map.addAnnotation(place)
        let marker = try #require(map.view(for: place))
        let left = UIButton(type: .system)
        left.setTitle("Info", for: .normal)
        let right = UIButton(type: .system)
        right.setTitle("Save", for: .normal)
        let detail = UILabel(frame: CGRect(x: 0, y: 0, width: 110, height: 22))
        detail.text = "Open every day"
        marker.canShowCallout = true
        marker.leftCalloutAccessoryView = left
        marker.rightCalloutAccessoryView = right
        marker.detailCalloutAccessoryView = detail
        map.selectAnnotation(place, animated: false)
        let callout = try #require(detail.superview)
        callout.layoutIfNeeded()
        #expect(left.superview === callout && right.superview === callout)
        #expect(left.frame.minX < right.frame.minX && detail.frame.width > 0)
        let labels = callout.subviews.compactMap { ($0 as? UILabel)?.text }
        #expect(labels.contains("South entrance"))
        map.deselectAnnotation(place, animated: false)
        #expect(callout.superview == nil)
    }
}
