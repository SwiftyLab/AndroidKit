import Contacts
import CoreLocation
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapSearchJourneyTests {
    private let center = CLLocationCoordinate2D(latitude: 34, longitude: -118)

    @Test func copyARegionalSearchBeforeChangingTheFilters() throws {
        let region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.015))
        let city: MKAddressFilter.Options = [.locality, .subLocality]
        let state: MKAddressFilter.Options = [.administrativeArea, .subAdministrativeArea]
        let all: MKAddressFilter.Options = city.union(state).union([.country, .postalCode])
        #expect(MKAddressFilter.includingAll.includes(all) && MKAddressFilter.excludingAll.excludes(all))
        let allowed = MKAddressFilter(including: city)
        let blocked = MKAddressFilter(excluding: state)
        #expect(allowed.includes(.locality) && allowed.excludes([.locality, .country]))
        #expect(blocked.includes(city) && blocked.excludes(.administrativeArea))
        let copy = try #require(allowed.copy() as? MKAddressFilter)
        #expect(copy.includes(city) && copy.excludes(.postalCode))
        let request = MKLocalSearch.Request(naturalLanguageQuery: "Museum", region: region)
        request.addressFilter = allowed
        request.regionPriority = .required
        request.resultTypes = [.address, .physicalFeature]
        let saved = try #require(request.copy() as? MKLocalSearch.Request)
        request.naturalLanguageQuery = "Studio"
        request.addressFilter = blocked
        request.resultTypes = .pointOfInterest
        #expect(saved.naturalLanguageQuery == "Museum" && saved.regionPriority == .required)
        #expect(saved.addressFilter?.excludes(.postalCode) == true)
        #expect(saved.resultTypes.contains(.physicalFeature) && !saved.resultTypes.contains(.pointOfInterest))
        let search = MKLocalSearch(request: saved)
        search.cancel()
        #expect(!search.isSearching)

        let filter = MKPointOfInterestFilter(including: [.cafe])
        #expect(filter.includes(.cafe) && filter.excludes(.landmark))
        let nearby = MKLocalPointsOfInterestRequest(coordinateRegion: region)
        nearby.pointOfInterestFilter = filter
        let stored = try #require(nearby.copy() as? MKLocalPointsOfInterestRequest)
        #expect(stored.pointOfInterestFilter?.includes(.cafe) == true)
        #expect(stored.region.span.longitudeDelta == region.span.longitudeDelta)
        let broad = MKLocalPointsOfInterestRequest(center: center, radius: 50_000)
        #expect(broad.radius == MKLocalPointsOfInterestRequest.maxRadius && broad.region.span.latitudeDelta > 0)
        #expect(MKLocalPointsOfInterestRequest(center: center, radius: -1).radius == 0)
        let categories = MKLocalSearch(request: stored)
        categories.cancel()
        #expect(!categories.isSearching)
        let completer = MKLocalSearchCompleter()
        completer.region = region
        completer.regionPriority = .required
        completer.resultTypes = [.address, .pointOfInterest, .physicalFeature, .query]
        completer.queryFragment = ""
        completer.cancel()
        #expect(!completer.isSearching && completer.results.isEmpty && completer.resultTypes.contains(.query))
    }

    @Test func placemarkLabelsAndAnnotationFollowTheMapItem() throws {
        let address = CNMutablePostalAddress()
        address.street = "2 Grove Lane"
        address.city = "Lakeview"
        address.state = "CA"
        address.postalCode = "90001"
        address.country = "United States"
        address.isoCountryCode = "US"
        let location = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let item = MKMapItem(placemark: MKPlacemark(location: location, name: "Garden", postalAddress: address))
        let parts = try #require(item.addressRepresentations)
        #expect(parts.cityName == "Lakeview" && parts.cityWithContext(.short) == parts.cityName)
        #expect(parts.cityWithContext(.full) == "Lakeview, CA, United States")
        #expect(parts.cityWithContext?.hasPrefix("Lakeview") == true)
        #expect(parts.region?.identifier == "US" && parts.regionName == "United States")
        #expect(parts.fullAddress(includingRegion: true, singleLine: false)?.hasSuffix("\nUnited States") == true)
        let compact = parts.fullAddress(includingRegion: false, singleLine: true)
        #expect(compact?.contains("Lakeview, CA 90001") == true)
        let annotation = try #require(MKMapItemAnnotation(mapItem: item))
        #expect(annotation.coordinate.latitude == center.latitude && annotation.title == "Garden" && annotation.subtitle == compact)
        item.name = "Main gate"
        #expect(annotation.title == "Main gate" && item.identifier == nil && item.alternateIdentifiers.isEmpty)
        #expect(MKAddress(fullAddress: "  ", shortAddress: nil) == nil)
        let short = try #require(MKAddress(fullAddress: "2 Grove Lane, Lakeview", shortAddress: "Grove"))
        let custom = MKMapItem(location: location, address: short)
        #expect(custom.address?.shortAddress == "Grove")
        let key = try #require(MKMapItem.Identifier(rawValue: "place-1"))
        let same = try #require(MKMapItem.Identifier(rawValue: key.rawValue))
        #expect(Set([key, same]).count == 1 && MKMapItem.Identifier(rawValue: "") == nil)
    }

    @Test func mapBoundsConstrainTheCameraAndOverlayOrdering() throws {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 480, height: 360))
        map.tileSource = SolidTileSource()
        let region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.3))
        let limits = try #require(MKMapView.CameraBoundary(coordinateRegion: region))
        let rect = try #require(MKMapView.CameraBoundary(mapRect: limits.mapRect))
        let copy = try #require(rect.copy() as? MKMapView.CameraBoundary)
        #expect(copy.mapRect == limits.mapRect && !copy.mapRect.isEmpty)
        #expect(MKMapView.CameraBoundary(mapRect: .null) == nil)
        map.setCameraBoundary(copy, animated: false)
        let range = try #require(MKMapView.CameraZoomRange(maxCenterCoordinateDistance: 5000))
        map.cameraZoomRange = range
        #expect(map.cameraBoundary?.mapRect == limits.mapRect && map.cameraZoomRange?.maxCenterCoordinateDistance == 5000)
        #expect(map.regionThatFits(region).span.longitudeDelta > 0)
        let start = MKPointAnnotation()
        start.coordinate = center
        let end = MKPointAnnotation()
        end.coordinate = CLLocationCoordinate2D(latitude: 34.01, longitude: -118.01)
        map.addAnnotations([start, end])
        map.showAnnotations([start, end], animated: false)
        #expect(map.annotations(in: limits.mapRect).count == 2)
        let line = MKPolyline(coordinates: [center, end.coordinate], count: 2)
        let startRadius = MKCircle(center: center, radius: 200)
        let endRadius = MKCircle(center: end.coordinate, radius: 100)
        map.addOverlays([line])
        map.insertOverlay(startRadius, below: line)
        map.insertOverlay(endRadius, above: line)
        let overlays = map.overlays(in: .aboveLabels)
        #expect(overlays.count == 3 && overlays.first === startRadius && overlays.last === endRadius)
        map.removeOverlays(overlays)
        #expect(map.overlays.isEmpty)
    }

    @Test func multipartOverlaysRebuildPathsAndConvertCoordinates() throws {
        let b = CLLocationCoordinate2D(latitude: 34.01, longitude: -118.02)
        let c = CLLocationCoordinate2D(latitude: 34.04, longitude: -118)
        let line = MKPolyline(coordinates: [center, b, c], count: 3)
        let polygon = MKPolygon(coordinates: [center, b, c], count: 3)
        let lines = MKMultiPolyline([line]), areas = MKMultiPolygon([polygon])
        #expect(lines.boundingMapRect == line.boundingMapRect && areas.boundingMapRect == polygon.boundingMapRect)
        #expect(CLLocationCoordinate2DIsValid(lines.coordinate) && CLLocationCoordinate2DIsValid(areas.coordinate))
        let route = MKMultiPolylineRenderer(multiPolyline: lines)
        let fill = MKMultiPolygonRenderer(multiPolygon: areas)
        #expect(route.multiPolyline === lines && fill.multiPolygon === areas)
        #expect(route.path != nil && fill.path != nil)
        route.invalidatePath()
        route.alpha = 0.5
        route.setNeedsDisplay(lines.boundingMapRect)
        fill.setNeedsDisplay(areas.boundingMapRect, zoomScale: 1)
        #expect(route.path != nil && route.alpha == 0.5 && route.contentScaleFactor == 1)
        let point = MKMapPoint(b)
        #expect(route.mapPoint(for: route.point(for: point)) == point)
        #expect(fill.mapRect(for: fill.rect(for: areas.boundingMapRect)) == areas.boundingMapRect)
        let stroke = MKPolylineRenderer(polyline: line)
        stroke.strokeStart = 0.25
        #expect(stroke.polyline === line && stroke.strokeStart == 0.25 && stroke.path != nil)
        let outline = MKPolygonRenderer(polygon: polygon)
        outline.strokeStart = 0.125
        outline.strokeEnd = 0.875
        #expect(outline.polygon === polygon && outline.strokeEnd - outline.strokeStart == 0.75)
        let circle = MKCircle(center: center, radius: 500)
        let ring = MKCircleRenderer(circle: circle)
        ring.strokeStart = 0.5
        ring.strokeEnd = 1
        #expect(ring.circle === circle && ring.strokeEnd > ring.strokeStart && ring.path != nil)
    }

    @Test func switchingMapStylesAndDecodingErrors() {
        let muted = MKStandardMapConfiguration(emphasisStyle: .muted)
        let terrain = MKStandardMapConfiguration(elevationStyle: .realistic)
        let imagery = MKImageryMapConfiguration(elevationStyle: .flat)
        let hybrid = MKHybridMapConfiguration(elevationStyle: .realistic)
        #expect(muted.emphasisStyle == .muted && terrain.elevationStyle == hybrid.elevationStyle)
        #expect(imagery.elevationStyle == .flat)
        let features: MKMapFeatureOptions = [.pointsOfInterest, .territories, .physicalFeatures]
        #expect(features.subtracting(.pointsOfInterest) == [.territories, .physicalFeatures])
        let codes = [MKError.unknown, MKError.serverFailure, MKError.loadingThrottled, MKError.placemarkNotFound,
                     MKError.directionsNotFound, MKError.decodingFailed]
        for (index, code) in codes.enumerated() {
            let ns = MKError(code) as NSError
            #expect(ns.domain == MKErrorDomain && ns.code == index + 1)
        }
    }
}
