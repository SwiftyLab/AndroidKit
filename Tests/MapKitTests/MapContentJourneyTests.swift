import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing

@MainActor @Suite(.sharedState) struct MapContentJourneyTests {
    private let stop = CLLocationCoordinate2D(latitude: 42, longitude: -71)
    private let route = [CLLocationCoordinate2D(latitude: 42, longitude: -71),
                         CLLocationCoordinate2D(latitude: 42.01, longitude: -71),
                         CLLocationCoordinate2D(latitude: 42, longitude: -71.01)]

    @Test func fallbackCameraFramesTheSelectedStopWithoutRequiringAUserLocation() throws {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: stop))
        let proxy = MapProxy(storage: _MapReaderStorage())
        let camera = proxy.camera(framing: item, allowPitch: false)
        #expect(abs(camera.centerCoordinate.latitude - stop.latitude) < 0.0001 && camera.distance > 0)
        let fallback = MapCameraPosition.camera(camera)
        let following = MapCameraPosition.userLocation(followsHeading: true, fallback: fallback)
        #expect(following.followsUserHeading && following.fallbackPosition?.camera == camera)
        let selected = MapCameraPosition.item(item, allowsAutomaticPitch: true)
        #expect(selected.item === item && selected.allowsAutomaticPitch && !selected.followsUserHeading)
        #expect(selected.fallbackPosition == nil && following.item == nil)
        let region = MKCoordinateRegion(center: stop, latitudinalMeters: 500, longitudinalMeters: 500)
        let limits = MapCameraBounds(centerCoordinateBounds: region, minimumDistance: 50, maximumDistance: 2000)
        let rect = try #require(limits.centerRect)
        let copy = MapCameraBounds(centerCoordinateBounds: rect, minimumDistance: 50, maximumDistance: 2000)
        let zoom = MapCameraBounds(minimumDistance: 50, maximumDistance: 2000)
        #expect(copy.centerRect == limits.centerRect && zoom.centerRect == nil)
        #expect(limits.minimumDistance == zoom.minimumDistance && copy.maximumDistance == zoom.maximumDistance)
    }

    @Test func switchingStylesKeepsOnlyTheChosenCategories() {
        let categories: PointOfInterestCategories = [.cafe, .museum]
        let include: [PointOfInterestCategories] = [categories, .including(.cafe, .museum), .including([.cafe, .museum])]
        for filter in include {
            let style = MapStyle.hybrid(elevation: .realistic, pointsOfInterest: filter, showsTraffic: true)
            #expect(style.mapType == MapStyle.hybrid.mapType && style.showsTraffic)
            #expect(style.pointsOfInterest.filter?.includes(.museum) == true)
            #expect(style.pointsOfInterest.filter?.excludes(.park) == true)
        }
        let exclude: [PointOfInterestCategories] = [.excluding(.park), .excluding([.park])]
        for filter in exclude {
            #expect(filter.filter?.includes(.museum) == true && filter.filter?.excludes(.park) == true)
        }
        #expect(MapStyle.imagery(elevation: .flat).mapType == MapStyle.imagery.mapType)
        let kinds: [MapFeature.FeatureKind] = [.pointOfInterest, .territory, .physicalFeature]
        let features = kinds.map {
            MapFeature(latitude: stop.latitude, longitude: stop.longitude, title: "Station", kind: $0, pointOfInterestCategory: .cafe)
        }
        #expect(Set(features + features).count == kinds.count)
        #expect(features.allSatisfy { $0.coordinate.latitude == stop.latitude && $0.backgroundColor == nil && $0.image == nil })
    }

    @MapContentBuilder private func stops(showStation: Bool) -> some MapContent {
        if showStation {
            Marker(coordinate: stop) { Text("Station") }
        } else {
            Annotation(coordinate: stop, anchor: .center, accessoryAnchor: .bottom) {
                Text("S")
            } label: { Text("Stop") }
        }
        ForEach(Array(route.indices), id: \.self) { index in
            Marker(coordinate: route[index]) { Text("Stop") }.tag(index)
        }
        UserAnnotation(anchor: .center) { Text("You") }
    }

    @Test func conditionalContentRetainsStableTagsForUnchangedStops() {
        let markers = _mapElements(of: stops(showStation: true))
        let annotations = _mapElements(of: stops(showStation: false))
        #expect(markers.count == 5 && annotations.count == 5)
        #expect(markers.compactMap { $0.tag as? Int } == [0, 1, 2])
        #expect(markers.dropFirst().map(\.id) == annotations.dropFirst().map(\.id))
        let label = Marker(coordinate: stop) { Text("Station") }.annotationTitles(.visible).annotationSubtitles(.hidden)
        let optional = MapContentBuilder.buildIf(Optional(label))
        let visible = _mapElements(of: MapContentBuilder.buildLimitedAvailability(optional))
        #expect(visible.first?.style.titleVisibility == .visible)
        #expect(_mapElements(of: MapContentBuilder.buildBlock()).isEmpty)
        let old = MapMarker(coordinate: stop, tint: .blue)
        let pin = MapPin(coordinate: stop, tint: .red)
        #expect(old.coordinate.latitude == pin.marker.coordinate.latitude)
    }

    @Test func overlayShapesResolveTheirOwnStylesInDrawingOrder() {
        let points = route.map(MKMapPoint.init)
        let line = MKPolyline(points: points, count: points.count)
        let polygon = MKPolygon(points: points, count: points.count)
        let rect = polygon.boundingMapRect
        let circle = MapCircle(mapRect: rect).stroke(lineWidth: 5)
        let track = MapPolyline(points: points, contourStyle: .geodesic)
            .stroke(Color.red, style: StrokeStyle(lineWidth: 4)).mapOverlayLevel(level: .aboveLabels)
        let area = MapPolygon(coordinates: route).strokeStyle(style: StrokeStyle(lineWidth: 2))
        let elements = _mapElements(of: TupleMapContent((circle, track, area)))
        #expect(elements.compactMap { $0.style.lineWidth } == [5, 4, 2])
        #expect(elements.contains { $0.style.level == .aboveLabels && $0.style.stroke != nil })
        let converted = _mapElements(of: TupleMapContent((MapPolyline(line), MapPolygon(polygon), MapPolygon(points: points))))
        #expect(converted.count == 3)
        for element in converted {
            switch element.kind {
            case .polyline(let values), .polygon(let values): #expect(values == points)
            default: Issue.record("Unexpected annotation in the overlay collection")
            }
        }
    }

    @Test func controlsShareAScopeAndForwardTheirVisibilityPolicy() {
        let scope = Namespace().wrappedValue
        let controls = HStack {
            MapCompass(scope: scope).body
            MapScaleView(anchorEdge: .trailing, scope: scope).body
            MapUserLocationButton(scope: scope).body
            MapPitchToggle(scope: scope).body
            DefaultUserAnnotationContent().body
        }
        let scoped = controls.mapScope(scope).mapControlVisibility(.visible)
            .mapFeatureSelectionDisabled { $0.kind == .territory }
            .mapFeatureSelectionContent { feature in Marker("Place", coordinate: feature.coordinate) }
            .onMapCameraChange(frequency: .continuous) {}
        #expect(!MapCameraUpdateFrequency.onEnd.continuous && MapCameraUpdateFrequency.continuous.continuous)
        _ = scoped
    }
}
