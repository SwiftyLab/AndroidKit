import CoreLocation
import Dispatch
import Foundation
@testable import MapKit
import Testing

@MainActor @Suite(.sharedState) struct MapWireEdgeTests {
    // Some custom providers complete with neither a result nor an error. The async
    // adapters must still finish their continuations with a useful failure.
    private final class EmptyDirections: MKDirections, @unchecked Sendable {
        override func calculate(completionHandler: @escaping @Sendable (MKDirections.Response?, (any Error)?) -> Void) {
            completionHandler(nil, nil)
        }
        override func calculateETA(completionHandler: @escaping @Sendable (MKDirections.ETAResponse?, (any Error)?) -> Void) {
            completionHandler(nil, nil)
        }
    }

    private final class EmptySearch: MKLocalSearch, @unchecked Sendable {
        override func start(completionHandler: @escaping @MainActor @Sendable (MKLocalSearch.Response?, (any Error)?) -> Void) {
            Task { @MainActor in completionHandler(nil, nil) }
        }
    }

    private final class EmptyAddress: MKGeocodingRequest, @unchecked Sendable {
        override func getMapItems(completionHandler: @escaping @MainActor @Sendable ([MKMapItem]?, (any Error)?) -> Void) {
            Task { @MainActor in completionHandler(nil, nil) }
        }
    }

    private final class EmptyLocation: MKReverseGeocodingRequest, @unchecked Sendable {
        override func getMapItems(completionHandler: @escaping @MainActor @Sendable ([MKMapItem]?, (any Error)?) -> Void) {
            Task { @MainActor in completionHandler(nil, nil) }
        }
    }

    private final class EmptySnapshot: MKMapSnapshotter, @unchecked Sendable {
        override func start(with queue: DispatchQueue, completionHandler: @escaping MKMapSnapshotter.CompletionHandler) {
            queue.async { completionHandler(nil, nil) }
        }
    }

    private final class EmptyTiles: MKTileOverlay, @unchecked Sendable {
        override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
            result(nil, nil)
        }
    }

    @Test func missingProviderResultsCompleteAsUnknownErrors() async throws {
        let address = try #require(EmptyAddress(addressString: "Town Hall"))
        let location = try #require(EmptyLocation(location: CLLocation(latitude: 42, longitude: -72)))
        let search = EmptySearch(request: MKLocalSearch.Request())
        let directions = EmptyDirections(request: MKDirections.Request())
        let snapshotter = EmptySnapshot(options: MKMapSnapshotter.Options())
        await #expect(throws: MKError(.unknown)) { _ = try await address.mapItems }
        await #expect(throws: MKError(.unknown)) { _ = try await location.mapItems }
        await #expect(throws: MKError(.unknown)) { _ = try await search.start() }
        await #expect(throws: MKError(.unknown)) { _ = try await directions.calculate() }
        await #expect(throws: MKError(.unknown)) { _ = try await directions.calculateETA() }
        await #expect(throws: MKError(.unknown)) { _ = try await snapshotter.start(with: .global()) }
        #expect(!directions.isCalculating && !search.isSearching)
    }

    @Test func absentAndInvalidTemplatesDoNotProduceCacheEntries() async {
        let blank = EmptyTiles(urlTemplate: nil)
        let malformed = EmptyTiles(urlTemplate: "https://[")
        let path = MKTileOverlayPath(x: 3, y: 1, z: 3, contentScaleFactor: 2)
        #expect(blank.url(forTilePath: path).host == nil)
        #expect(malformed.url(forTilePath: path) == URL(fileURLWithPath: "/"))
        for layer in [blank, malformed] {
            await #expect(throws: MKError(.serverFailure)) { _ = try await layer.loadTile(at: path) }
            #expect(layer.cachedTileImage(at: path) == nil)
        }
    }

    @Test func fallbackRenderersHandleUnregisteredAndUnrelatedOverlayTypes() throws {
        let map = MKMapView(frame: .zero)
        map.tileSource = SolidTileSource()
        let coordinator = _MapCoordinator()
        let circle = MKCircle(center: CLLocationCoordinate2D(latitude: 44, longitude: 4), radius: 12)
        let renderer = try #require(coordinator.mapView(map, rendererFor: circle) as? MKCircleRenderer)
        #expect(renderer.circle === circle)
        let lines = MKMultiPolylineRenderer(overlay: circle)
        let polygons = MKMultiPolygonRenderer(overlay: circle)
        lines.createPath()
        polygons.createPath()
        #expect(lines.path.isEmpty && polygons.path.isEmpty)
        let formatter = MKDistanceFormatter()
        formatter.locale = Locale(identifier: "en_US")
        #expect(formatter.distance(from: "2 nautical leagues") == 0)
        #expect(formatter.distance(from: "2 kilometres") == 2000)
    }
}
