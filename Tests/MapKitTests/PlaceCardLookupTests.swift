import CoreLocation
import Foundation
@testable import MapKit
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

private final class LocalAddressBook: GeocoderService {
    final class Request: GeocodeRequest { func cancel() {} }
    let isAvailable = true
    var results = [GeocodedAddress(latitude: 42, longitude: -71, name: "Library", locality: "Elm")]

    func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String?,
                        completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        DispatchQueue.main.async { completion(.success(self.results)) }
        return Request()
    }

    func geocode(address: String, within bounds: GeoBounds?, localeIdentifier: String?,
                 completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        DispatchQueue.main.async { completion(.success(self.results)) }
        return Request()
    }
}

@MainActor @Suite(.sharedState) struct PlaceCardLookupTests {
    private final class Delegate: NSObject, MKMapItemDetailViewControllerDelegate {
        weak var finished: MKMapItemDetailViewController?
        func mapItemDetailViewControllerDidFinish(_ detailViewController: MKMapItemDetailViewController) {
            finished = detailViewController
        }
    }

    @Test func forwardAndReverseLookupsProduceCardsAndTranslateEmptyResults() async throws {
        let service = LocalAddressBook()
        let previous = LocationServicesOverride.geocoder
        LocationServicesOverride.geocoder = service
        defer { LocationServicesOverride.geocoder = previous }
        let location = CLLocation(latitude: 42, longitude: -71)
        let forward = try #require(MKGeocodingRequest(addressString: "Library"))
        let reverse = try #require(MKReverseGeocodingRequest(location: location))
        let places = try await forward.mapItems
        let landmarks = try await reverse.mapItems
        #expect(places.first?.name == "Library" && landmarks.first?.placemark.locality == "Elm")
        #expect(!forward.isLoading && !reverse.isLoading)
        service.results = []
        for isForward in [true, false] {
            do {
                _ = try await (isForward ? forward.mapItems : reverse.mapItems)
                Issue.record("Expected no local match")
            } catch let error as MKError {
                #expect(error.code == .placemarkNotFound)
            }
        }
    }

    @Test func placeCardOpensAnIntentAndFinishesThroughTheNavigationBar() async throws {
        let previous = SystemPlatforms.override
        let application = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { UIApplication._shared = application }
        let system = HeadlessSystem()
        SystemPlatforms.override = system
        defer { SystemPlatforms.override = previous }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 42, longitude: -71)))
        let controller = MKMapItemDetailViewController(mapItem: item, displaysMap: false)
        let delegate = Delegate()
        controller.delegate = delegate
        controller.loadViewIfNeeded()
        let stack = try #require(controller.view.subviews.compactMap { $0 as? UIStackView }.first)
        let labels = stack.arrangedSubviews.compactMap { ($0 as? UILabel)?.text }
        #expect(labels.contains("Unknown Place"))
        let open = try #require(stack.arrangedSubviews.compactMap { $0 as? UIButton }.first)
        open.sendActions(for: .touchUpInside)
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(system.openedURLs.first?.hasPrefix("geo:42.000000,-71.000000") == true)
        system.openableSchemes.insert("google.navigation")
        #expect(item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]))
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(system.openedURLs.last == "google.navigation:q=42.000000,-71.000000&mode=w")
        let done = try #require(controller.navigationItem.rightBarButtonItem)
        done.primaryAction?._perform(sender: done)
        #expect(delegate.finished === controller)
    }
}

private final class DeferredTiles: MKTileOverlay, @unchecked Sendable {
    var pending: [(Data?, (any Error)?) -> Void] = []

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
        pending.append(result)
    }
}

extension PlaceCardLookupTests {
    @Test func scaleVariantsShareOneLoadUntilEvicted() async throws {
        let tiles = DeferredTiles(urlTemplate: nil)
        tiles.cacheLimit = 1
        let first = MKTileOverlayPath(x: 0, y: 0, z: 1, contentScaleFactor: 1)
        let retina = MKTileOverlayPath(x: 0, y: 0, z: 1, contentScaleFactor: 2)
        let second = MKTileOverlayPath(x: 1, y: 0, z: 1, contentScaleFactor: 1)
        let previous = Platforms.current
        let platform = HeadlessPlatform()
        let payload = Data([1, 2, 3])
        platform.imageDecoder = { data in
            guard Data(data) == payload else { return nil }
            return Bitmap(width: 2, height: 2, pixels: [UInt8](repeating: 255, count: 16))
        }
        Platforms.current = platform
        defer { Platforms.current = previous }
        let events = AsyncStream<Int>.makeStream()
        func load(_ path: MKTileOverlayPath) {
            tiles.loadTileImage(at: path) { image in events.continuation.yield(image?.width ?? 0) }
        }
        load(first)
        load(retina)
        try #require(tiles.pending.count == 1)
        tiles.pending.removeFirst()(payload, nil)
        load(first)
        #expect(tiles.pending.isEmpty)
        load(second)
        try #require(tiles.pending.count == 1)
        tiles.pending.removeFirst()(payload, nil)
        #expect(tiles.cachedTileImage(at: first) == nil && tiles.cachedTileImage(at: second) != nil)
        load(retina)
        try #require(tiles.pending.count == 1)
        tiles.pending.removeFirst()(nil, MKError(.serverFailure))
        events.continuation.finish()
        var widths: [Int] = []
        for await width in events.stream { widths.append(width) }
        #expect(widths == [2, 2, 2, 2, 0])
    }
}
