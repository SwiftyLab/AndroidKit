// Directions: MKDirections, its request and responses, and MKRoute. iOS asks Apple's routing servers; Android has
// no routing service of its own, so routes come from an `MKDirectionsSource` the app sets (an Android addition,
// as `MKTileSource` is for tiles), over whichever routing backend it uses. Without one, `calculate` fails with
// `MKError.directionsNotFound`, and `openInMaps` with a directions mode still hands directions to the maps app.

import Foundation
import CoreLocation
import UIKit

/// How a route travels.
public struct MKDirectionsTransportType: OptionSet, Sendable, Hashable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static var automobile: MKDirectionsTransportType { MKDirectionsTransportType(rawValue: 1 << 0) }
    public static var walking: MKDirectionsTransportType { MKDirectionsTransportType(rawValue: 1 << 1) }
    public static var transit: MKDirectionsTransportType { MKDirectionsTransportType(rawValue: 1 << 2) }
    public static var cycling: MKDirectionsTransportType { MKDirectionsTransportType(rawValue: 1 << 3) }
    public static var any: MKDirectionsTransportType { MKDirectionsTransportType(rawValue: 0x0FFF_FFFF) }
}

/// Android addition: where `MKDirections` gets routes. Set `MKDirections.source` to one that asks your routing
/// service; it's called off the main thread.
public protocol MKDirectionsSource: AnyObject, Sendable {
    /// The routes for the request, best first; empty when there are none.
    func routes(for request: MKDirections.Request) async throws -> [MKRoute]
}

/// One way from a source to a destination.
open class MKRoute: NSObject, @unchecked Sendable {
    /// One leg of a route, with what to do at its start.
    open class Step: NSObject, @unchecked Sendable {
        open private(set) var polyline: MKPolyline
        open private(set) var instructions: String
        open private(set) var notice: String?
        open private(set) var distance: CLLocationDistance
        open private(set) var transportType: MKDirectionsTransportType

        /// Android addition, for an `MKDirectionsSource`.
        public init(polyline: MKPolyline, instructions: String, notice: String? = nil, distance: CLLocationDistance,
                    transportType: MKDirectionsTransportType) {
            self.polyline = polyline
            self.instructions = instructions
            self.notice = notice
            self.distance = distance
            self.transportType = transportType
            super.init()
        }
    }

    open private(set) var name: String
    open private(set) var advisoryNotices: [String]
    open private(set) var distance: CLLocationDistance
    open private(set) var expectedTravelTime: TimeInterval
    open private(set) var transportType: MKDirectionsTransportType
    open private(set) var polyline: MKPolyline
    open private(set) var steps: [MKRoute.Step]
    open private(set) var hasTolls: Bool
    open private(set) var hasHighways: Bool

    /// Android addition, for an `MKDirectionsSource`.
    public init(name: String, polyline: MKPolyline, steps: [MKRoute.Step], distance: CLLocationDistance,
                expectedTravelTime: TimeInterval, transportType: MKDirectionsTransportType,
                advisoryNotices: [String] = [], hasTolls: Bool = false, hasHighways: Bool = false) {
        self.name = name
        self.polyline = polyline
        self.steps = steps
        self.distance = distance
        self.expectedTravelTime = expectedTravelTime
        self.transportType = transportType
        self.advisoryNotices = advisoryNotices
        self.hasTolls = hasTolls
        self.hasHighways = hasHighways
        super.init()
    }
}

extension MKDirections {
    /// Whether a route may use something (tolls, highways).
    public enum RoutePreference: Int, Sendable {
        case any = 0
        case avoid = 1
    }

    /// Where from, where to, how and when.
    open class Request: NSObject, @unchecked Sendable {
        open var source: MKMapItem?
        open var destination: MKMapItem?
        open var transportType: MKDirectionsTransportType = .any
        open var requestsAlternateRoutes = false
        open var departureDate: Date?
        open var arrivalDate: Date?
        open var tollPreference: MKDirections.RoutePreference = .any
        open var highwayPreference: MKDirections.RoutePreference = .any

        public override init() { super.init() }

        /// A request from a directions URL: `saddr` and `daddr` query items with "latitude,longitude" (the form
        /// maps apps and `maps:` links use), and `dirflg` (`w` walking, `r` transit, `b` cycling, else driving).
        /// A missing source is the current location.
        public init(contentsOf url: URL) {
            super.init()
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func item(_ name: String) -> MKMapItem? {
                guard let value = items.first(where: { $0.name == name })?.value else { return nil }
                let parts = value.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                guard parts.count == 2 else { return nil }
                return MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: parts[0], longitude: parts[1])))
            }
            source = item("saddr") ?? MKMapItem.forCurrentLocation()
            destination = item("daddr")
            switch items.first(where: { $0.name == "dirflg" })?.value {
            case "w": transportType = .walking
            case "r": transportType = .transit
            case "b": transportType = .cycling
            case "d": transportType = .automobile
            default: break
            }
        }

        /// Whether the URL asks for directions (it has a `daddr`).
        open class func isDirectionsRequest(_ url: URL) -> Bool {
            URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "daddr" } ?? false
        }

        func _copy() -> Request {
            let copy = Request()
            copy.source = source
            copy.destination = destination
            copy.transportType = transportType
            copy.requestsAlternateRoutes = requestsAlternateRoutes
            copy.departureDate = departureDate
            copy.arrivalDate = arrivalDate
            copy.tollPreference = tollPreference
            copy.highwayPreference = highwayPreference
            return copy
        }
    }

    /// The routes found.
    open class Response: NSObject, @unchecked Sendable {
        open private(set) var source: MKMapItem
        open private(set) var destination: MKMapItem
        open private(set) var routes: [MKRoute]

        init(source: MKMapItem, destination: MKMapItem, routes: [MKRoute]) {
            self.source = source
            self.destination = destination
            self.routes = routes
            super.init()
        }
    }

    /// How long the best route takes.
    open class ETAResponse: NSObject, @unchecked Sendable {
        open private(set) var source: MKMapItem
        open private(set) var destination: MKMapItem
        open private(set) var expectedTravelTime: TimeInterval
        open private(set) var distance: CLLocationDistance
        open private(set) var expectedArrivalDate: Date
        open private(set) var expectedDepartureDate: Date
        open private(set) var transportType: MKDirectionsTransportType

        init(response: Response, request: Request) {
            let route = response.routes[0]
            source = response.source
            destination = response.destination
            expectedTravelTime = route.expectedTravelTime
            distance = route.distance
            transportType = route.transportType
            if let arrival = request.arrivalDate {
                expectedArrivalDate = arrival
                expectedDepartureDate = arrival.addingTimeInterval(-route.expectedTravelTime)
            } else {
                expectedDepartureDate = request.departureDate ?? Date()
                expectedArrivalDate = expectedDepartureDate.addingTimeInterval(route.expectedTravelTime)
            }
            super.init()
        }
    }

    public typealias DirectionsHandler = (MKDirections.Response?, (any Error)?) -> Void
    public typealias ETAHandler = (MKDirections.ETAResponse?, (any Error)?) -> Void
}

/// Finds routes between two places, through `MKDirections.source`.
open class MKDirections: NSObject, @unchecked Sendable {
    /// Android addition: where routes come from. Nil (the default) finds none.
    nonisolated(unsafe) public static var source: (any MKDirectionsSource)?

    private let request: Request
    private let lock = NSLock()
    private var task: Task<Void, Never>?

    public init(request: MKDirections.Request) {
        self.request = request._copy()
        super.init()
    }

    open var isCalculating: Bool { lock.withLock { task != nil } }

    /// Finds the routes; the handler runs on the main thread.
    open func calculate(completionHandler: @escaping @Sendable (MKDirections.Response?, (any Error)?) -> Void) {
        _run { result in
            switch result {
            case .success(let response): completionHandler(response, nil)
            case .failure(let error): completionHandler(nil, error)
            }
        }
    }

    open func calculate() async throws -> MKDirections.Response {
        try await withCheckedThrowingContinuation { continuation in
            calculate { response, error in
                if let response { continuation.resume(returning: response) } else { continuation.resume(throwing: error ?? MKError(.unknown)) }
            }
        }
    }

    /// The travel time of the best route; the handler runs on the main thread.
    open func calculateETA(completionHandler: @escaping @Sendable (MKDirections.ETAResponse?, (any Error)?) -> Void) {
        let request = request
        _run { result in
            switch result {
            case .success(let response): completionHandler(ETAResponse(response: response, request: request), nil)
            case .failure(let error): completionHandler(nil, error)
            }
        }
    }

    open func calculateETA() async throws -> MKDirections.ETAResponse {
        try await withCheckedThrowingContinuation { continuation in
            calculateETA { response, error in
                if let response { continuation.resume(returning: response) } else { continuation.resume(throwing: error ?? MKError(.unknown)) }
            }
        }
    }

    /// Stops the calculation; its handler gets a `CancellationError`.
    open func cancel() {
        let running = lock.withLock { () -> Task<Void, Never>? in
            defer { task = nil }
            return task
        }
        running?.cancel()
    }

    private func _run(_ finish: @escaping @Sendable (Result<Response, any Error>) -> Void) {
        let request = request
        lock.lock()
        defer { lock.unlock() }
        task?.cancel()
        // Made under the lock, which the task takes when it ends, so it can't end before it's kept.
        task = Task.detached { [weak self] in
            let result: Result<Response, any Error>
            do {
                guard let source = request.source, let destination = request.destination else { throw MKError(.directionsNotFound) }
                guard let provider = MKDirections.source else { throw MKError(.directionsNotFound) }
                let routes = try await provider.routes(for: request)
                try Task.checkCancellation()
                guard !routes.isEmpty else { throw MKError(.directionsNotFound) }
                result = .success(Response(source: source, destination: destination,
                                           routes: request.requestsAlternateRoutes ? routes : [routes[0]]))
            } catch {
                result = .failure(Task.isCancelled ? CancellationError() : error)
            }
            if let self { self.lock.withLock { self.task = nil } }
            DispatchQueue.main.async { finish(result) }
        }
    }
}
