// Searching for places: MKLocalSearch, MKLocalSearchCompleter, and the geocoding requests. iOS asks Apple's
// servers; here they go through CoreLocation's CLGeocoder, which is Android's `android.location.Geocoder` (Google's
// geocoding where the device has it). A query finds addresses and the places the geocoder knows by name; result
// types and address filters can't be told apart in its answers, so they're kept but don't filter.

import Foundation
import CoreLocation
import UIKit

/// The places a query found, as map items with a region around them.
enum _MKGeocoding {
    /// Tests answer searches here instead of the device's geocoder.
    nonisolated(unsafe) static var _forwardGeocode: (@Sendable (String, CLRegion?) async throws -> [CLPlacemark])?

    @MainActor static func geocode(_ query: String, in region: CLRegion?) async throws -> [CLPlacemark] {
        if let forward = _forwardGeocode { return try await forward(query, region) }
        return try await CLGeocoder().geocodeAddressString(query, in: region)
    }

    /// The circle that covers a region, for the geocoder's search bounds; nil for an empty region.
    static func circle(_ region: MKCoordinateRegion) -> CLCircularRegion? {
        guard CLLocationCoordinate2DIsValid(region.center), region.span.latitudeDelta > 0 || region.span.longitudeDelta > 0
        else { return nil }
        let meters = max(region.span.latitudeDelta, region.span.longitudeDelta) * 111_320 / 2
        return CLCircularRegion(center: region.center, radius: max(meters, 100), identifier: "MKLocalSearch")
    }

    static func items(_ placemarks: [CLPlacemark]) -> [MKMapItem] {
        placemarks.map { placemark in
            let item = MKMapItem(placemark: MKPlacemark(placemark: placemark))
            item.name = placemark.name ?? placemark.thoroughfare ?? placemark.locality
            item.timeZone = placemark.timeZone
            return item
        }
    }

    /// The region around the items, with a little room; the request's region when there are none.
    static func boundingRegion(_ items: [MKMapItem], fallback: MKCoordinateRegion) -> MKCoordinateRegion {
        let rect = items.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1.location.coordinate), size: MKMapSize())) }
        guard !rect.isNull else { return fallback }
        let side = max(rect.width, rect.height, MKMapPointsPerMeterAtLatitude(items[0].location.coordinate.latitude) * 1000)
        return MKCoordinateRegion(MKMapRect(x: rect.midX - side * 0.6, y: rect.midY - side * 0.6, width: side * 1.2, height: side * 1.2))
    }

    /// CoreLocation's "nothing found" as MapKit's.
    static func error(_ error: any Error) -> any Error {
        if let error = error as? CLError, error.code == .geocodeFoundNoResult { return MKError(.placemarkNotFound) }
        if let error = error as? CLError, error.code == .network { return MKError(.serverFailure) }
        return error
    }

    static func contains(_ region: MKCoordinateRegion, _ coordinate: CLLocationCoordinate2D) -> Bool {
        abs(coordinate.latitude - region.center.latitude) <= region.span.latitudeDelta / 2
            && abs(remainder(coordinate.longitude - region.center.longitude, 360)) <= region.span.longitudeDelta / 2
    }
}

/// How strictly a search keeps to its region.
public enum MKLocalSearchRegionPriority: Int, Sendable {
    /// The region is a hint: results may be elsewhere.
    case `default` = 0
    /// Only results inside the region.
    case required = 1
}

/// Which parts of an address a search may return results for.
open class MKAddressFilter: NSObject, NSCopying, @unchecked Sendable {
    public struct Options: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        public static var country: MKAddressFilter.Options { Options(rawValue: 1 << 0) }
        public static var administrativeArea: MKAddressFilter.Options { Options(rawValue: 1 << 1) }
        public static var subAdministrativeArea: MKAddressFilter.Options { Options(rawValue: 1 << 2) }
        public static var locality: MKAddressFilter.Options { Options(rawValue: 1 << 3) }
        public static var subLocality: MKAddressFilter.Options { Options(rawValue: 1 << 4) }
        public static var postalCode: MKAddressFilter.Options { Options(rawValue: 1 << 5) }
    }

    private let options: Options
    private let including: Bool

    public init(including options: MKAddressFilter.Options) {
        self.options = options
        including = true
        super.init()
    }

    public init(excluding options: MKAddressFilter.Options) {
        self.options = options
        including = false
        super.init()
    }

    open class var includingAll: MKAddressFilter { MKAddressFilter(excluding: []) }
    open class var excludingAll: MKAddressFilter { MKAddressFilter(including: []) }

    open func includes(_ options: MKAddressFilter.Options) -> Bool {
        including ? self.options.isSuperset(of: options) : self.options.isDisjoint(with: options)
    }

    open func excludes(_ options: MKAddressFilter.Options) -> Bool { !includes(options) }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// A search for places of interest around a point, by category.
open class MKLocalPointsOfInterestRequest: NSObject, NSCopying, @unchecked Sendable {
    /// The largest radius a request may have, in meters.
    public static let maxRadius: CLLocationDistance = 2000

    open private(set) var coordinate: CLLocationCoordinate2D
    open private(set) var radius: CLLocationDistance
    open var pointOfInterestFilter: MKPointOfInterestFilter?

    public init(center coordinate: CLLocationCoordinate2D, radius: CLLocationDistance) {
        self.coordinate = coordinate
        self.radius = min(max(radius, 0), Self.maxRadius)
        super.init()
    }

    public init(coordinateRegion region: MKCoordinateRegion) {
        coordinate = region.center
        radius = min(max(region.span.latitudeDelta, region.span.longitudeDelta) * 111_320 / 2, Self.maxRadius)
        _region = region
        super.init()
    }

    private var _region: MKCoordinateRegion?

    open var region: MKCoordinateRegion {
        _region ?? MKCoordinateRegion(center: coordinate, latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = MKLocalPointsOfInterestRequest(center: coordinate, radius: radius)
        copy._region = _region
        copy.pointOfInterestFilter = pointOfInterestFilter
        return copy
    }

    /// The categories' names as queries ("MKPOICategoryCafe" is "Cafe"), at most five.
    var _queries: [String] {
        let categories = pointOfInterestFilter?.includedCategories.map { Array($0) } ?? []
        return categories.map { category in
            var name = category.rawValue
            if name.hasPrefix("MKPOICategory") { name.removeFirst("MKPOICategory".count) }
            return name.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
        }.sorted().prefix(5).map { $0 }
    }
}

extension MKLocalSearch {
    /// The kinds of results a search returns.
    public struct ResultType: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        public static var address: MKLocalSearch.ResultType { ResultType(rawValue: 1 << 0) }
        public static var pointOfInterest: MKLocalSearch.ResultType { ResultType(rawValue: 1 << 1) }
        public static var physicalFeature: MKLocalSearch.ResultType { ResultType(rawValue: 1 << 2) }
    }

    /// What to search for and where.
    open class Request: NSObject, NSCopying, @unchecked Sendable {
        public typealias ResultType = MKLocalSearch.ResultType

        open var naturalLanguageQuery: String?
        /// Where to look; results nearer it come first. An empty region (the default) looks everywhere.
        open var region = MKCoordinateRegion()
        open var regionPriority: MKLocalSearchRegionPriority = .default
        open var resultTypes: MKLocalSearch.ResultType = [.address, .pointOfInterest]
        open var pointOfInterestFilter: MKPointOfInterestFilter?
        open var addressFilter: MKAddressFilter?

        public override init() { super.init() }

        /// A search for a completion's place, by its title and subtitle.
        public init(completion: MKLocalSearchCompletion) {
            naturalLanguageQuery = [completion.title, completion.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
            super.init()
        }

        public convenience init(naturalLanguageQuery: String) {
            self.init()
            self.naturalLanguageQuery = naturalLanguageQuery
        }

        public convenience init(naturalLanguageQuery: String, region: MKCoordinateRegion) {
            self.init(naturalLanguageQuery: naturalLanguageQuery)
            self.region = region
        }

        open func copy(with zone: NSZone? = nil) -> Any {
            let copy = Request()
            copy.naturalLanguageQuery = naturalLanguageQuery
            copy.region = region
            copy.regionPriority = regionPriority
            copy.resultTypes = resultTypes
            copy.pointOfInterestFilter = pointOfInterestFilter
            copy.addressFilter = addressFilter
            return copy
        }
    }

    /// The places a search found.
    open class Response: NSObject, @unchecked Sendable {
        open private(set) var mapItems: [MKMapItem]
        open private(set) var boundingRegion: MKCoordinateRegion

        init(mapItems: [MKMapItem], boundingRegion: MKCoordinateRegion) {
            self.mapItems = mapItems
            self.boundingRegion = boundingRegion
            super.init()
        }
    }
}

/// Finds places for a query, through the device's geocoder.
open class MKLocalSearch: NSObject, @unchecked Sendable {
    public typealias CompletionHandler = (MKLocalSearch.Response?, (any Error)?) -> Void

    private let queries: [String]
    private let region: MKCoordinateRegion
    private let regionPriority: MKLocalSearchRegionPriority
    private var task: Task<Void, Never>?
    private let lock = NSLock()

    public init(request: MKLocalSearch.Request) {
        queries = [request.naturalLanguageQuery ?? ""]
        region = request.region
        regionPriority = request.regionPriority
        super.init()
    }

    /// A search for the request's categories by name near its center, as the geocoder can't search by category.
    public init(request: MKLocalPointsOfInterestRequest) {
        queries = request._queries
        region = request.region
        regionPriority = .required
        super.init()
    }

    open var isSearching: Bool { lock.withLock { task != nil } }

    /// Searches; the handler runs on the main thread, with `MKError.placemarkNotFound` when nothing matched.
    open func start(completionHandler: @escaping @MainActor @Sendable (MKLocalSearch.Response?, (any Error)?) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        task?.cancel()
        // Made under the lock, which the task takes when it ends, so it can't end before it's kept.
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await self._search()
                self.lock.withLock { self.task = nil }
                completionHandler(response, nil)
            } catch {
                self.lock.withLock { self.task = nil }
                completionHandler(nil, error)
            }
        }
    }

    open func start() async throws -> MKLocalSearch.Response {
        try await withCheckedThrowingContinuation { continuation in
            start { response, error in
                if let response { continuation.resume(returning: response) } else { continuation.resume(throwing: error ?? MKError(.unknown)) }
            }
        }
    }

    /// Stops the search; its handler gets a `CancellationError` unless it had already been called.
    open func cancel() {
        let running = lock.withLock { () -> Task<Void, Never>? in
            defer { task = nil }
            return task
        }
        running?.cancel()
    }

    @MainActor private func _search() async throws -> MKLocalSearch.Response {
        let queries = queries.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !queries.isEmpty else { throw MKError(.placemarkNotFound) }
        var items: [MKMapItem] = []
        var lastError: (any Error)?
        for query in queries {
            try Task.checkCancellation()
            do {
                let placemarks = try await _MKGeocoding.geocode(query, in: _MKGeocoding.circle(region))
                items += _MKGeocoding.items(placemarks)
            } catch {
                lastError = error
            }
        }
        try Task.checkCancellation()
        if regionPriority == .required, _MKGeocoding.circle(region) != nil {
            items = items.filter { _MKGeocoding.contains(region, $0.location.coordinate) }
        }
        guard !items.isEmpty else { throw lastError.map(_MKGeocoding.error) ?? MKError(.placemarkNotFound) }
        return Response(mapItems: items, boundingRegion: _MKGeocoding.boundingRegion(items, fallback: region))
    }
}

// MARK: Completer

/// A suggestion for a partly typed query.
open class MKLocalSearchCompletion: NSObject, @unchecked Sendable {
    open private(set) var title: String
    open private(set) var subtitle: String
    /// Where the query's words appear in the title, as `NSValue`s of `NSRange`.
    open private(set) var titleHighlightRanges: [NSValue]
    open private(set) var subtitleHighlightRanges: [NSValue]

    init(title: String, subtitle: String, query: String) {
        self.title = title
        self.subtitle = subtitle
        titleHighlightRanges = Self.ranges(of: query, in: title)
        subtitleHighlightRanges = Self.ranges(of: query, in: subtitle)
        super.init()
    }

    /// The ranges of each of the query's words where they start a word of the text, ignoring case.
    static func ranges(of query: String, in text: String) -> [NSValue] {
        let lowered = text.lowercased() as NSString
        var ranges: [NSValue] = []
        for word in query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," }) {
            var search = NSRange(location: 0, length: lowered.length)
            while true {
                let found = lowered.range(of: String(word), options: [], range: search)
                guard found.location != NSNotFound else { break }
                let startsWord = found.location == 0
                    || !CharacterSet.alphanumerics.contains(UnicodeScalar(lowered.character(at: found.location - 1)) ?? " ")
                if startsWord {
                    ranges.append(NSValue(range: found))
                    break
                }
                search = NSRange(location: found.location + 1, length: lowered.length - found.location - 1)
            }
        }
        return ranges
    }
}

/// What a completer tells its delegate. Both methods are optional.
public protocol MKLocalSearchCompleterDelegate: NSObjectProtocol {
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter)
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error)
}

extension MKLocalSearchCompleterDelegate {
    public func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {}
    public func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {}
}

/// Suggests places as the user types: after a short pause in `queryFragment` changes it asks the geocoder and
/// turns its answers into completions (title the place's name or street, subtitle the rest of its address).
open class MKLocalSearchCompleter: NSObject, @unchecked Sendable {
    public struct ResultType: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        public static var address: MKLocalSearchCompleter.ResultType { ResultType(rawValue: 1 << 0) }
        public static var pointOfInterest: MKLocalSearchCompleter.ResultType { ResultType(rawValue: 1 << 1) }
        public static var query: MKLocalSearchCompleter.ResultType { ResultType(rawValue: 1 << 2) }
        public static var physicalFeature: MKLocalSearchCompleter.ResultType { ResultType(rawValue: 1 << 3) }
    }

    @available(*, deprecated, message: "Use resultTypes")
    public enum FilterType: Int, Sendable {
        case locationsAndQueries = 0
        case locationsOnly = 1
    }

    open weak var delegate: (any MKLocalSearchCompleterDelegate)?
    open var queryFragment: String = "" { didSet { if queryFragment != oldValue { _schedule() } } }
    open var region = MKCoordinateRegion()
    open var regionPriority: MKLocalSearchRegionPriority = .default
    open var resultTypes: MKLocalSearchCompleter.ResultType = [.address, .pointOfInterest, .query]
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    open var addressFilter: MKAddressFilter?
    @available(*, deprecated, message: "Use resultTypes")
    open var filterType: MKLocalSearchCompleter.FilterType {
        get { resultTypes.contains(.query) ? .locationsAndQueries : .locationsOnly }
        set { resultTypes = newValue == .locationsOnly ? [.address, .pointOfInterest] : [.address, .pointOfInterest, .query] }
    }

    open private(set) var results: [MKLocalSearchCompletion] = []
    private var task: Task<Void, Never>?

    public override init() { super.init() }

    open var isSearching: Bool { task != nil }

    open func cancel() {
        task?.cancel()
        task = nil
    }

    /// How long the completer waits after the last change before asking.
    static let debounce: UInt64 = 300_000_000

    private func _schedule() {
        task?.cancel()
        let query = queryFragment
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: MKLocalSearchCompleter.debounce)
            guard let self, !Task.isCancelled else { return }
            await self._complete(query)
        }
    }

    @MainActor private func _complete(_ query: String) async {
        // A newer query cancels this one and owns `task`.
        defer { if !Task.isCancelled { task = nil } }
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            results = []
            delegate?.completerDidUpdateResults(self)
            return
        }
        do {
            let placemarks = try await _MKGeocoding.geocode(query, in: _MKGeocoding.circle(region))
            guard !Task.isCancelled else { return }
            var items = _MKGeocoding.items(placemarks)
            if regionPriority == .required, _MKGeocoding.circle(region) != nil {
                items = items.filter { _MKGeocoding.contains(region, $0.location.coordinate) }
            }
            results = items.map { item in
                let representations = item.addressRepresentations
                let title = item.name ?? representations?.fullAddress(includingRegion: false, singleLine: true) ?? query
                var subtitle = representations?.fullAddress(includingRegion: true, singleLine: true) ?? ""
                if subtitle.hasPrefix(title) {
                    subtitle = String(subtitle.dropFirst(title.count)).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
                }
                return MKLocalSearchCompletion(title: title, subtitle: subtitle, query: query)
            }
            delegate?.completerDidUpdateResults(self)
        } catch {
            guard !Task.isCancelled else { return }
            if let clError = error as? CLError, clError.code == .geocodeFoundNoResult {
                results = []
                delegate?.completerDidUpdateResults(self)
            } else {
                delegate?.completer(self, didFailWithError: _MKGeocoding.error(error))
            }
        }
    }
}

// MARK: Geocoding requests

/// Finds the places at an address.
open class MKGeocodingRequest: NSObject, @unchecked Sendable {
    open private(set) var addressString: String
    open var preferredLocale: Locale?
    /// Results near it come first.
    open var region = MKCoordinateRegion()
    open private(set) var isCancelled = false
    open private(set) var isLoading = false
    private var geocoder: CLGeocoder?

    /// Nil for an empty address.
    public init?(addressString: String) {
        guard !addressString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.addressString = addressString
        super.init()
    }

    open func getMapItems(completionHandler: @escaping @MainActor @Sendable ([MKMapItem]?, (any Error)?) -> Void) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard !isCancelled else { return completionHandler(nil, CancellationError()) }
                let geocoder = CLGeocoder()
                self.geocoder = geocoder
                isLoading = true
                geocoder.geocodeAddressString(addressString, in: _MKGeocoding.circle(region), preferredLocale: preferredLocale) { placemarks, error in
                    MainActor.assumeIsolated {
                        self.isLoading = false
                        self.geocoder = nil
                        if let placemarks { completionHandler(_MKGeocoding.items(placemarks), nil) }
                        else { completionHandler(nil, error.map(_MKGeocoding.error) ?? MKError(.placemarkNotFound)) }
                    }
                }
            }
        }
    }

    open var mapItems: [MKMapItem] {
        get async throws {
            try await withCheckedThrowingContinuation { continuation in
                getMapItems { items, error in
                    if let items { continuation.resume(returning: items) } else { continuation.resume(throwing: error ?? MKError(.unknown)) }
                }
            }
        }
    }

    open func cancel() {
        isCancelled = true
        let geocoder = geocoder
        DispatchQueue.main.async { geocoder?.cancelGeocode() }
    }
}

/// Finds the places at a location.
open class MKReverseGeocodingRequest: NSObject, @unchecked Sendable {
    open private(set) var location: CLLocation
    open var preferredLocale: Locale?
    open private(set) var isCancelled = false
    open private(set) var isLoading = false
    private var geocoder: CLGeocoder?

    /// Nil for a location without a valid coordinate.
    public init?(location: CLLocation) {
        guard CLLocationCoordinate2DIsValid(location.coordinate) else { return nil }
        self.location = location
        super.init()
    }

    open func getMapItems(completionHandler: @escaping @MainActor @Sendable ([MKMapItem]?, (any Error)?) -> Void) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard !isCancelled else { return completionHandler(nil, CancellationError()) }
                let geocoder = CLGeocoder()
                self.geocoder = geocoder
                isLoading = true
                geocoder.reverseGeocodeLocation(location, preferredLocale: preferredLocale) { placemarks, error in
                    MainActor.assumeIsolated {
                        self.isLoading = false
                        self.geocoder = nil
                        if let placemarks { completionHandler(_MKGeocoding.items(placemarks), nil) }
                        else { completionHandler(nil, error.map(_MKGeocoding.error) ?? MKError(.placemarkNotFound)) }
                    }
                }
            }
        }
    }

    open var mapItems: [MKMapItem] {
        get async throws {
            try await withCheckedThrowingContinuation { continuation in
                getMapItems { items, error in
                    if let items { continuation.resume(returning: items) } else { continuation.resume(throwing: error ?? MKError(.unknown)) }
                }
            }
        }
    }

    open func cancel() {
        isCancelled = true
        let geocoder = geocoder
        DispatchQueue.main.async { geocoder?.cancelGeocode() }
    }
}
