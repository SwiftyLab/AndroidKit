import CoreLocation
import Dispatch
import Foundation
@testable import MapKit
import SwiftUI
import Testing
import UIKitPlatform

@MainActor @Suite(.sharedState) struct UserLocationAndScaleTests {
    private let center = CLLocationCoordinate2D(latitude: 41, longitude: -74)

    private func mapView() -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 360, height: 260))
        map.tileSource = SolidTileSource()
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 1000, longitudinalMeters: 1000)
        map.layoutIfNeeded()
        return map
    }

    private final class Selection: NSObject, MKMapViewDelegate {
        var deselected: [any MKAnnotation] = []
        func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation) {
            deselected.append(annotation)
        }
    }

    @Test func disablingUserLocationRemovesTheSelectedPinWithoutDisturbingOtherAnnotations() throws {
        let previous = MKMapView.userLocationProvider
        let provider = FakeLocationProvider()
        MKMapView.userLocationProvider = provider
        let map = mapView()
        defer { map.showsUserLocation = false; MKMapView.userLocationProvider = previous }
        let delegate = Selection()
        map.delegate = delegate
        let landmark = MKPointAnnotation()
        landmark.coordinate = center
        landmark.title = "Transit"
        map.addAnnotation(landmark)
        map.showsUserLocation = true
        let send = try #require(provider.update)
        send(CLLocation(latitude: center.latitude, longitude: center.longitude))
        let pin = try #require(map.view(for: map.userLocation))
        map.selectAnnotation(map.userLocation, animated: false)
        #expect(map.selectedAnnotations.first === map.userLocation && pin.isSelected)
        #expect(pin.superview != nil && map.isUserLocationVisible)
        map.showsUserLocation = false
        #expect(map.selectedAnnotations.isEmpty)
        #expect(pin.superview == nil && map.view(for: map.userLocation) == nil)
        #expect(!map.isUserLocationVisible && !map.userLocation.isUpdating && provider.stopped)
        #expect(delegate.deselected.count == 1 && delegate.deselected.first === map.userLocation)
        send(CLLocation(latitude: 42, longitude: -73))
        #expect(map.annotations.count == 1 && map.annotations.first === landmark)
        map.selectAnnotation(landmark, animated: false)
        map.showsUserLocation = true
        provider.update?(CLLocation(latitude: center.latitude, longitude: center.longitude))
        #expect(map.view(for: map.userLocation) != nil)
        map.showsUserLocation = false
        #expect(map.selectedAnnotations.first === landmark && delegate.deselected.count == 1)
        #expect(map.view(for: map.userLocation) == nil)
    }

    @Test func anExplicitScaleVisibilityTakesPrecedenceOverAnAdaptiveZoom() {
        let map = mapView()
        let scale = MKScaleView(mapView: map)
        #expect(scale.isHidden)
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 250, longitudinalMeters: 250)
        #expect(!scale.isHidden)
        scale.scaleVisibility = .hidden
        #expect(scale.isHidden)
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 500, longitudinalMeters: 500)
        #expect(scale.isHidden)
        scale.scaleVisibility = .visible
        #expect(!scale.isHidden)
    }

    private final class ManualScale: MKScaleView {
        var scheduled = [DispatchWorkItem]()
        override func _scheduleHide(_ item: DispatchWorkItem) { scheduled.append(item) }
    }

    @Test func aZoomTemporarilyRevealsTheScaleAndItsLegendRemainsProportional() throws {
        let map = mapView()
        let scale = ManualScale(mapView: map)
        scale.scaleVisibility = .adaptive
        #expect(scale.isHidden)
        let initial = try #require(scale._legend(maxWidth: 100))
        #expect(initial.width > 0 && initial.width <= 100)
        #expect(scale._legend(maxWidth: 0) == nil)
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 100, longitudinalMeters: 100)
        #expect(!scale.isHidden)
        let updated = try #require(scale._legend(maxWidth: 100))
        #expect(updated.meters < initial.meters)
        let actual = updated.meters / Double(updated.width)
        let expected = map._scale * MKMetersPerMapPointAtLatitude(map.centerCoordinate.latitude)
        #expect(abs(actual - expected) < 0.00001)
        let firstHide = try #require(scale.scheduled.last)
        map.region = MKCoordinateRegion(center: center, latitudinalMeters: 500, longitudinalMeters: 500)
        let lastHide = try #require(scale.scheduled.last)
        #expect(firstHide.isCancelled && !lastHide.isCancelled)
        firstHide.perform()
        #expect(!scale.isHidden)
        lastHide.perform()
        #expect(scale.isHidden)
        scale.scaleVisibility = .visible
        #expect(!scale.isHidden)
    }

    @Test func restoringAnActivityCreatesAPlaceCardAndReusesItsEmbeddedMap() throws {
        let previous = MKMapView.defaultTileSource
        MKMapView.defaultTileSource = SolidTileSource()
        defer { MKMapView.defaultTileSource = previous }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: center))
        item.name = "Market"
        item.url = URL(string: "https://example.org/market")
        let activity = NSUserActivity(activityType: "sample.place")
        activity.mapItem = item
        let restored = try #require(activity.mapItem)
        #expect(restored !== item && restored.url == item.url)
        let card = MKMapItemDetailViewController(mapItem: restored)
        let stack = try #require(card.view.subviews.compactMap { $0 as? UIStackView }.first)
        let map = try #require(stack.arrangedSubviews.first as? MKMapView)
        #expect(map.annotations.first?.title == "Market")
        let labels = stack.arrangedSubviews.compactMap { ($0 as? UILabel)?.text }
        #expect(labels.contains("https://example.org/market"))
        card.mapItem = nil
        #expect(stack.arrangedSubviews.isEmpty)
        restored.name = "Library"
        card.mapItem = restored
        #expect(stack.arrangedSubviews.first === map)
        #expect(map.annotations.count == 1 && map.annotations.first?.title == "Library")
    }

    @Test func aPinWithoutATitleSkipsTheCalloutAndRestoresItsOpacityAfterACollision() throws {
        let map = mapView()
        let delegate = RecordingDelegate()
        delegate.viewMaker = { _, annotation in
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.canShowCallout = true
            return view
        }
        map.delegate = delegate
        let pin = MKPointAnnotation()
        pin.coordinate = center
        map.addAnnotation(pin)
        let view = try #require(map.view(for: pin))
        map.selectAnnotation(pin, animated: false)
        let container = try #require(view.superview)
        #expect(view.isSelected && !container.subviews.contains { $0 is _MKCalloutView })
        map.deselectAnnotation(pin, animated: false)
        view.layer.opacity = 0.6
        view._collisionHidden = true
        #expect(view._collisionHidden && view.layer.opacity == 0)
        view._collisionHidden = false
        #expect(!view._collisionHidden && view.layer.opacity == 0.6)
        let placeholder = _MKCalloutView(annotationView: MKAnnotationView(annotation: nil, reuseIdentifier: nil))
        #expect(placeholder.subviews.compactMap { $0 as? UILabel }.count == 2)
        #expect(placeholder.subviews.compactMap { $0 as? UILabel }.allSatisfy { $0.text == nil })
        #expect(placeholder.bounds.width == 20)
    }

    private final class SparseLine: MKMultiPoint, @unchecked Sendable {
        override func locations(at indexes: IndexSet) -> [CGFloat] {
            indexes.contains(1) ? [0.75] : []
        }
    }

    @Test func sparseSamplesAndStrokesPastTheEndOfTheLineHaveDeterministicGeometry() {
        let samples = SparseLine()
        #expect(samples.location(atPointIndex: 1) == 0.75)
        #expect(samples.location(atPointIndex: 3) == 0)
        let renderer = MKPolylineRenderer(overlay: MKCircle(center: center, radius: 10))
        let points = [CGPoint.zero, CGPoint(x: 12, y: 0), CGPoint(x: 12, y: 8)]
        let clip = renderer._trimmed(points, start: 1.1, end: 1.2)
        #expect(!clip.isEmpty)
        #expect(clip.currentPoint == points[2])
        let reversed = renderer._trimmed(points, start: 0.9, end: 0.1)
        #expect(reversed.currentPoint == CGPoint(x: 12, y: 6))
    }
}

extension UserLocationAndScaleTests {
    private final class DuplicateReplyTiles: MKTileOverlay, @unchecked Sendable {
        override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
            result(nil, MKError(.serverFailure))
            result(nil, MKError(.unknown))
        }
    }

    @Test func insertingReplacementTilesChangesTheBaseLayerAndCompletesEachRequestJustOnce() async {
        let map = MKMapView(frame: .zero)
        let original = SolidTileSource()
        map.tileSource = original
        let tiles = DuplicateReplyTiles(urlTemplate: nil)
        tiles.canReplaceMapContent = true
        map.insertOverlay(tiles, at: 0, level: .aboveRoads)
        #expect(map._baseTileSource === tiles)
        let events = AsyncStream<Bool>.makeStream()
        let path = MKTileOverlayPath(x: 0, y: 0, z: 0, contentScaleFactor: 1)
        tiles.loadTileImage(at: path) { image in events.continuation.yield(image == nil) }
        events.continuation.finish()
        var results: [Bool] = []
        for await failed in events.stream { results.append(failed) }
        #expect(results == [true])
        #expect(tiles.cachedTileImage(at: path) == nil)
        map.removeOverlay(tiles)
        #expect(map._baseTileSource === original)
    }

    @Test func theHostedMapReportsEachNewCameraOnceEvenWithoutGestureRecognizers() throws {
        let previous = MKMapView.defaultTileSource
        MKMapView.defaultTileSource = SolidTileSource()
        defer { MKMapView.defaultTileSource = previous }
        let region = MKCoordinateRegion(center: center, latitudinalMeters: 1000, longitudinalMeters: 1000)
        var changes = 0
        let host = UIHostingController(rootView:
            Map(initialPosition: .region(region)).onMapCameraChange(frequency: .onEnd) { () in changes += 1 }
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 410))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()
        func findMap(_ view: UIView) -> MKMapView? {
            if let map = view as? MKMapView { return map }
            for child in view.subviews {
                if let map = findMap(child) { return map }
            }
            return nil
        }
        let map = try #require(findMap(host.view))
        map.gestureRecognizers = nil
        let before = changes
        let moved = CLLocationCoordinate2D(latitude: 42, longitude: -73)
        map.setCenter(moved, animated: false)
        #expect(changes == before + 1)
        #expect(abs(map.centerCoordinate.latitude - moved.latitude) < 0.00001)
        map.setCenter(moved, animated: false)
        map.setNeedsLayout()
        map.layoutIfNeeded()
        #expect(changes == before + 1)
    }

    private final class MissingTintLocation: MKUserLocationView {
        override var tintColor: UIColor! { get { nil } set {} }
    }

    @Test func markerFallbackColorsMatchTheStandardTintedImages() throws {
        func render(_ view: UIView) throws -> Data {
            let image = UIGraphicsImageRenderer(size: view.bounds.size).image { _ in view.draw(view.bounds) }
            return try #require(image.pngData())
        }
        let location = MissingTintLocation(annotation: nil, reuseIdentifier: nil)
        let reference = MKUserLocationView(annotation: nil, reuseIdentifier: nil)
        reference.tintColor = .systemBlue
        let dot = try render(location)
        #expect(try render(reference) == dot)
        let pin = MKPinAnnotationView(annotation: nil, reuseIdentifier: nil)
        pin.pinTintColor = nil
        let standard = try render(pin)
        pin.pinTintColor = .systemRed
        #expect(try render(pin) == standard)
        pin.pinTintColor = .systemGreen
        #expect(try render(pin) != standard)
    }
}

extension UserLocationAndScaleTests {
    private final class TrackingWithoutTint: MKUserTrackingButton {
        override var tintColor: UIColor! { get { nil } set {} }
    }

    private final class UnspecifiedDistanceLocale: MKDistanceFormatter, @unchecked Sendable {
        override var locale: Locale! { get { nil } set {} }
    }

    @Test func anUntintedTrackingArrowUsesTheSystemBlueAndMissingLocalesUseSystemUnits() throws {
        let tracking = TrackingWithoutTint(mapView: nil)
        let reference = MKUserTrackingButton(mapView: nil)
        reference.tintColor = .systemBlue
        let renderer = UIGraphicsImageRenderer(size: reference.bounds.size)
        let actual = try #require(renderer.image { _ in tracking.draw(tracking.bounds) }.pngData())
        #expect(renderer.image { _ in reference.draw(reference.bounds) }.pngData() == actual)
        let formatter = UnspecifiedDistanceLocale()
        #expect(formatter._resolvedUnits == MKDistanceFormatter()._resolvedUnits)
    }

    @Test func completionRangesUseUTF16OffsetsAfterASupplementaryScalar() {
        let query = "market"
        let text = "📍Market Square"
        let matches = MKLocalSearchCompletion.ranges(of: query, in: text)
        #expect(matches.map(\.rangeValue) == [NSRange(location: 2, length: 6)])
        #expect(MKLocalSearchCompletion.ranges(of: "arket", in: text).isEmpty)
    }
}
