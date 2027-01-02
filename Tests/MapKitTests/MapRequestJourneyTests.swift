import CoreLocation
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapRequestJourneyTests {
    private final class Results: NSObject, MKLocalSearchCompleterDelegate {}

    @Test func cancelledLookupsStopBeforeConnecting() async throws {
        #expect(MKGeocodingRequest(addressString: " ") == nil)
        let forward = try #require(MKGeocodingRequest(addressString: "Station"))
        let reverse = try #require(MKReverseGeocodingRequest(location: CLLocation(latitude: 42, longitude: -71)))
        forward.cancel()
        reverse.cancel()
        await #expect(throws: CancellationError.self) { _ = try await forward.mapItems }
        await #expect(throws: CancellationError.self) { _ = try await reverse.mapItems }
        #expect(forward.isCancelled && !forward.isLoading)
        #expect(reverse.isCancelled && !reverse.isLoading)
    }

    @Test func completionBecomesAPlaceQuery() {
        let completer = MKLocalSearchCompleter()
        let delegate = Results()
        completer.delegate = delegate
        completer.filterType = .locationsOnly
        #expect(completer.filterType == .locationsOnly && !completer.resultTypes.contains(.query))
        let completion = MKLocalSearchCompletion(title: "Station", subtitle: "Central", query: "Sta")
        let request = MKLocalSearch.Request(completion: completion)
        #expect(request.naturalLanguageQuery == "Station, Central")
        delegate.completerDidUpdateResults(completer)
        delegate.completer(completer, didFailWithError: MKError(.serverFailure))
        #expect(completer.results.isEmpty)
    }

    @Test func directionsDescribeTheSelectedLeg() throws {
        let request = MKDirections.Request()
        request.transportType = [.transit, .cycling]
        let directions = MKDirections(request: request)
        directions.cancel()
        #expect(!directions.isCalculating)
        let line = MKPolyline(points: [MKMapPoint(x: 100, y: 20), MKMapPoint(x: 200, y: 80)], count: 2)
        let step = MKRoute.Step(polyline: line, instructions: "Board", notice: "Northbound", distance: 750, transportType: .transit)
        #expect(request.transportType.contains(step.transportType) && step.polyline === line)
        let formatter = try #require(MKDistanceFormatter(coder: NSCoder()))
        #expect(formatter.string(for: NSNumber(value: step.distance)) == formatter.string(fromDistance: 750))
        #expect(formatter.string(for: "invalid") == nil)
    }

    @Test func openingWithoutADestinationFailsAcrossEntryPoints() async {
        #expect(!MKMapItem().isCurrentLocation)
        let origin = MKMapItem.forCurrentLocation()
        #expect(!origin.openInMaps(launchOptions: nil))
        let opened = await origin.openInMaps(launchOptions: nil, from: nil)
        let empty = await MKMapItem.openMaps(with: [], launchOptions: nil, from: nil)
        let single: Bool = await withCheckedContinuation { sink in
            origin.openInMaps(launchOptions: nil, from: nil) { sink.resume(returning: $0) }
        }
        let list: Bool = await withCheckedContinuation { sink in
            MKMapItem.openMaps(with: [origin], launchOptions: nil, from: nil) { sink.resume(returning: $0) }
        }
        #expect(!opened && !empty && !single && !list)
    }
}
