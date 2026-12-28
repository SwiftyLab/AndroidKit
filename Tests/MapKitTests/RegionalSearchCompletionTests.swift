import CoreLocation
import Foundation
@testable import MapKit
import Testing

private final class CompletionUpdates: NSObject, MKLocalSearchCompleterDelegate {
    let updates = AsyncStream<Result<[MKLocalSearchCompletion], Error>>.makeStream()

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        updates.continuation.yield(.success(completer.results))
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        updates.continuation.yield(.failure(error))
    }
}

// This suite already serializes searches that install a query provider.
extension ServiceBackedTests {
@MainActor @Suite(.sharedState) struct RegionalSearchCompletionTests {
    private let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 38, longitude: -92),
                                            span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))

    @Test func completionsRespectTheCurrentRegionAndOnlyPublishTheLatestQuery() async throws {
        let saved = _MKGeocoding._forwardGeocode
        defer { _MKGeocoding._forwardGeocode = saved }
        _MKGeocoding._forwardGeocode = { query, bounds in
            guard query == "Oak", bounds != nil else { throw CLError(.network) }
            let location = CLLocation(latitude: 38, longitude: -92)
            return [
                CLPlacemark(location: location, name: "Oakwood Oak House", locality: "Village"),
                CLPlacemark(location: location, thoroughfare: "Oak Street", locality: "Village"),
                CLPlacemark(location: location, administrativeArea: "County"),
                CLPlacemark(location: location),
                CLPlacemark(location: CLLocation(latitude: 44, longitude: -85), name: "Far Oak")
            ]
        }
        let updates = CompletionUpdates()
        let completer = MKLocalSearchCompleter()
        completer.regionPriority = .required
        completer.region = region
        completer.delegate = updates
        defer {
            completer.cancel()
            updates.updates.continuation.finish()
        }
        var stream = updates.updates.stream.makeAsyncIterator()
        completer.queryFragment = "O"
        completer.queryFragment = "Oak"
        let event = await stream.next()
        let results = try #require(event).get()
        #expect(results.map(\.title) == ["Oakwood Oak House", "Oak Street", "County", "Oak"])
        let street = try #require(results.first { $0.title == "Oak Street" })
        #expect(street.subtitle == "Village")
        #expect(street.titleHighlightRanges.first?.rangeValue == NSRange(location: 0, length: 3))
        let query = MKLocalSearch.Request(completion: street)
        #expect(query.naturalLanguageQuery?.contains("Oak Street") == true)
        let phrase = MKLocalSearchCompletion(title: "Soaked oak", subtitle: "Wood", query: "oak")
        #expect(phrase.titleHighlightRanges.first?.rangeValue == NSRange(location: 7, length: 3))
        completer.queryFragment = " "
        let cleared = await stream.next()
        #expect(try #require(cleared).get().isEmpty)
    }

    @Test func fallbackAddressPartsAndDirectionsWithoutASourceRemainUsable() throws {
        let location = CLLocation(latitude: 38, longitude: -92)
        let places = _MKGeocoding.items([
            CLPlacemark(location: location, locality: "Valley", administrativeArea: "Province"),
            CLPlacemark(location: location, administrativeArea: "North", subAdministrativeArea: "Lakes"),
            CLPlacemark(location: location, country: "Country")
        ])
        #expect(places.first?.name == "Valley")
        #expect(places.compactMap { $0.addressRepresentations?.cityWithContext } == ["Valley, Province", "Lakes, North", "Country"])
        let incomplete = MKMapItem(placemark: MKPlacemark(placemark: CLPlacemark(location: nil)))
        #expect(!CLLocationCoordinate2DIsValid(incomplete.location.coordinate))
        let blank = try #require(URL(string: "maps://"))
        let empty = MKDirections.Request(contentsOf: blank)
        #expect(empty.source?.isCurrentLocation == true && empty.destination == nil)
        #expect(!MKDirections.Request.isDirectionsRequest(blank))
        let destination = try #require(URL(string: "maps://?daddr=38,-92&dirflg=w"))
        let route = MKDirections.Request(contentsOf: destination)
        #expect(route.source?.isCurrentLocation == true && route.transportType == .walking)
        #expect(route.destination?.location.coordinate.latitude == 38)
        let horizontal = MKCoordinateRegion(center: region.center, span: MKCoordinateSpan(latitudeDelta: 0, longitudeDelta: 0.1))
        #expect(_MKGeocoding.circle(horizontal) != nil)
    }

    @Test func emptyAndOutOfRegionSearchResultsUseTheSameNotFoundError() async throws {
        let saved = _MKGeocoding._forwardGeocode
        defer { _MKGeocoding._forwardGeocode = saved }
        _MKGeocoding._forwardGeocode = { _, _ in
            [CLPlacemark(location: CLLocation(latitude: 15, longitude: 30), name: "Library")]
        }
        let empty = MKLocalSearch(request: MKLocalSearch.Request())
        let nearby = MKLocalPointsOfInterestRequest(coordinateRegion: region)
        #expect(nearby._queries.isEmpty)
        nearby.pointOfInterestFilter = MKPointOfInterestFilter(including: [.library])
        let filtered = MKLocalSearch(request: nearby)
        for search in [empty, filtered] {
            do {
                _ = try await search.start()
                Issue.record("Search unexpectedly returned a distant location")
            } catch let error as MKError {
                #expect(error.code == .placemarkNotFound)
            }
            #expect(!search.isSearching)
        }
    }
}
}
