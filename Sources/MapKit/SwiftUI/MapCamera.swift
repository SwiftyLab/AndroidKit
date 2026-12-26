// The values SwiftUI's `Map` is configured with: camera positions, cameras, styles and interaction modes.
import SwiftUI

/// Where a map's camera looks from: its center, its distance from it in meters, and its heading and pitch.
public struct MapCamera: Equatable {
    public var centerCoordinate: CLLocationCoordinate2D
    public var distance: Double
    public var heading: Double
    public var pitch: Double

    public init(centerCoordinate: CLLocationCoordinate2D, distance: Double, heading: Double = 0, pitch: Double = 0) {
        self.centerCoordinate = centerCoordinate
        self.distance = distance
        self.heading = heading
        self.pitch = pitch
    }

    public init(_ camera: MKMapCamera) {
        self.init(centerCoordinate: camera.centerCoordinate, distance: camera.centerCoordinateDistance,
                  heading: camera.heading, pitch: Double(camera.pitch))
    }

    public static func == (lhs: MapCamera, rhs: MapCamera) -> Bool {
        lhs.centerCoordinate.latitude == rhs.centerCoordinate.latitude && lhs.centerCoordinate.longitude == rhs.centerCoordinate.longitude
            && lhs.distance == rhs.distance && lhs.heading == rhs.heading && lhs.pitch == rhs.pitch
    }

    /// The UIKit camera.
    var mkCamera: MKMapCamera {
        MKMapCamera(lookingAtCenter: centerCoordinate, fromDistance: distance, pitch: CGFloat(pitch), heading: heading)
    }

    /// The camera that shows `rect`'s height of ground.
    init(framing rect: MKMapRect) {
        let center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        let metersHigh = rect.height * MKMetersPerMapPointAtLatitude(center.latitude)
        self.init(centerCoordinate: center, distance: metersHigh / (2 * tan(MKMapCamera._verticalFieldOfView / 2)))
    }
}

/// Where a `Map` shows: a region, a rect, a camera, a map item, the user's location, or what fits its content.
///
/// When the user moves the map, its position binding is set to a position that's `positionedByUser`, whose
/// `region`, `rect`, `camera` and `item` are nil, as on iOS. Read the visible region with `onMapCameraChange`.
public struct MapCameraPosition: Equatable {
    enum Storage {
        case automatic
        case region(MKCoordinateRegion)
        case rect(MKMapRect)
        case camera(MapCamera)
        case item(MKMapItem, allowsAutomaticPitch: Bool)
        case userLocation(followsHeading: Bool, fallback: Box)
        case user(MapCamera, region: MKCoordinateRegion)
    }

    /// Holds a fallback position, which a struct can't hold directly.
    final class Box {
        let position: MapCameraPosition
        init(_ position: MapCameraPosition) { self.position = position }
    }

    let storage: Storage

    init(_ storage: Storage) { self.storage = storage }

    /// Whatever fits the map's content, or the map's current place when there's none.
    public static var automatic: MapCameraPosition { MapCameraPosition(.automatic) }

    public static func camera(_ camera: MapCamera) -> MapCameraPosition { MapCameraPosition(.camera(camera)) }

    public static func region(_ region: MKCoordinateRegion) -> MapCameraPosition { MapCameraPosition(.region(region)) }

    public static func rect(_ rect: MKMapRect) -> MapCameraPosition { MapCameraPosition(.rect(rect)) }

    /// A map item's place, about a kilometer across.
    public static func item(_ item: MKMapItem, allowsAutomaticPitch: Bool = true) -> MapCameraPosition {
        MapCameraPosition(.item(item, allowsAutomaticPitch: allowsAutomaticPitch))
    }

    /// The user's location, followed as it changes; `fallback` until it's known.
    public static func userLocation(followsHeading: Bool = false, fallback: MapCameraPosition) -> MapCameraPosition {
        MapCameraPosition(.userLocation(followsHeading: followsHeading, fallback: Box(fallback)))
    }

    /// A position the user moved the map to.
    static func positionedByUser(_ camera: MapCamera, region: MKCoordinateRegion) -> MapCameraPosition {
        MapCameraPosition(.user(camera, region: region))
    }

    /// The region a position the user moved the map to shows, for the deprecated region and rect bindings.
    var userRegion: MKCoordinateRegion? {
        if case .user(_, let region) = storage { return region }
        return nil
    }

    public var camera: MapCamera? {
        if case .camera(let camera) = storage { return camera }
        return nil
    }

    public var region: MKCoordinateRegion? {
        if case .region(let region) = storage { return region }
        return nil
    }

    public var rect: MKMapRect? {
        if case .rect(let rect) = storage { return rect }
        return nil
    }

    public var item: MKMapItem? {
        if case .item(let item, _) = storage { return item }
        return nil
    }

    /// Whether the user moved the map here.
    public var positionedByUser: Bool {
        if case .user = storage { return true }
        return false
    }

    public var followsUserLocation: Bool {
        if case .userLocation = storage { return true }
        return false
    }

    public var followsUserHeading: Bool {
        if case .userLocation(let heading, _) = storage { return heading }
        return false
    }

    public var fallbackPosition: MapCameraPosition? {
        if case .userLocation(_, let fallback) = storage { return fallback.position }
        return nil
    }

    public var allowsAutomaticPitch: Bool {
        if case .item(_, let pitch) = storage { return pitch }
        return false
    }

    public static func == (a: MapCameraPosition, b: MapCameraPosition) -> Bool {
        switch (a.storage, b.storage) {
        case (.automatic, .automatic): return true
        case (.region(let x), .region(let y)):
            return x.center.latitude == y.center.latitude && x.center.longitude == y.center.longitude
                && x.span.latitudeDelta == y.span.latitudeDelta && x.span.longitudeDelta == y.span.longitudeDelta
        case (.rect(let x), .rect(let y)): return x == y
        case (.camera(let x), .camera(let y)): return x == y
        case (.item(let x, let p), .item(let y, let q)): return x === y && p == q
        case (.userLocation(let h, let f), .userLocation(let k, let g)): return h == k && f.position == g.position
        case (.user(let x, _), .user(let y, _)): return x == y
        default: return false
        }
    }
}

/// Limits on where a map's camera can go. AndroidKit keeps the distances: the map clamps the zoom between them.
public struct MapCameraBounds {
    let centerRect: MKMapRect?
    let minimumDistance: Double?
    let maximumDistance: Double?

    public init(centerCoordinateBounds: MKCoordinateRegion, minimumDistance: Double? = nil, maximumDistance: Double? = nil) {
        self.init(centerRect: MKMapRect(region: centerCoordinateBounds), minimumDistance: minimumDistance, maximumDistance: maximumDistance)
    }

    public init(centerCoordinateBounds: MKMapRect, minimumDistance: Double? = nil, maximumDistance: Double? = nil) {
        self.init(centerRect: centerCoordinateBounds, minimumDistance: minimumDistance, maximumDistance: maximumDistance)
    }

    public init(minimumDistance: Double? = nil, maximumDistance: Double? = nil) {
        self.init(centerRect: nil, minimumDistance: minimumDistance, maximumDistance: maximumDistance)
    }

    private init(centerRect: MKMapRect?, minimumDistance: Double?, maximumDistance: Double?) {
        self.centerRect = centerRect
        self.minimumDistance = minimumDistance
        self.maximumDistance = maximumDistance
    }
}

extension MKMapRect {
    /// The rect a region covers.
    init(region: MKCoordinateRegion) {
        let a = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude + region.span.latitudeDelta / 2,
                                                  longitude: region.center.longitude - region.span.longitudeDelta / 2))
        let b = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude - region.span.latitudeDelta / 2,
                                                  longitude: region.center.longitude + region.span.longitudeDelta / 2))
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }
}

/// What the map's camera is showing, for `onMapCameraChange`.
public struct MapCameraUpdateContext {
    public let camera: MapCamera
    public let region: MKCoordinateRegion
    public let rect: MKMapRect
}

/// How often `onMapCameraChange` runs: when a change ends, or all the while the camera moves.
public struct MapCameraUpdateFrequency: Equatable, Sendable {
    let continuous: Bool
    public static var onEnd: MapCameraUpdateFrequency { MapCameraUpdateFrequency(continuous: false) }
    public static var continuous: MapCameraUpdateFrequency { MapCameraUpdateFrequency(continuous: true) }
}

/// The ways the user can move a map.
public struct MapInteractionModes: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let pan = MapInteractionModes(rawValue: 1)
    public static let zoom = MapInteractionModes(rawValue: 2)
    /// Kept: AndroidKit's map doesn't rotate.
    public static let rotate = MapInteractionModes(rawValue: 4)
    /// Kept: AndroidKit's map doesn't tilt.
    public static let pitch = MapInteractionModes(rawValue: 8)
    public static let all: MapInteractionModes = [.pan, .zoom, .rotate, .pitch]
}

/// Which points of interest a map shows.
public struct PointOfInterestCategories: ExpressibleByArrayLiteral {
    let filter: MKPointOfInterestFilter?

    public static var all: PointOfInterestCategories { PointOfInterestCategories(filter: nil) }
    public static var excludingAll: PointOfInterestCategories { PointOfInterestCategories(filter: .excludingAll) }
    public static func including(_ categories: [MKPointOfInterestCategory]) -> PointOfInterestCategories {
        PointOfInterestCategories(filter: MKPointOfInterestFilter(including: categories))
    }
    public static func including(_ categories: MKPointOfInterestCategory...) -> PointOfInterestCategories { including(categories) }
    public static func excluding(_ categories: [MKPointOfInterestCategory]) -> PointOfInterestCategories {
        PointOfInterestCategories(filter: MKPointOfInterestFilter(excluding: categories))
    }
    public static func excluding(_ categories: MKPointOfInterestCategory...) -> PointOfInterestCategories { excluding(categories) }

    public init(arrayLiteral categories: MKPointOfInterestCategory...) { filter = MKPointOfInterestFilter(including: categories) }

    init(filter: MKPointOfInterestFilter?) { self.filter = filter }
}

/// How a map looks: its type, points of interest and traffic. AndroidKit's tiles come from the map's tile source,
/// so these set the map view's properties without changing what the tiles show.
public struct MapStyle {
    /// Whether terrain and buildings are drawn in 3D. Kept: AndroidKit's map is flat.
    public struct Elevation: Sendable {
        let raw: Int
        public static var automatic: Elevation { Elevation(raw: 0) }
        public static var flat: Elevation { Elevation(raw: 1) }
        public static var realistic: Elevation { Elevation(raw: 2) }
    }

    /// How strongly a standard map's colors show.
    public struct StandardEmphasis: Sendable {
        let muted: Bool
        public static var automatic: StandardEmphasis { StandardEmphasis(muted: false) }
        public static var muted: StandardEmphasis { StandardEmphasis(muted: true) }
    }

    let mapType: MKMapType
    let pointsOfInterest: PointOfInterestCategories
    let showsTraffic: Bool

    public static var standard: MapStyle { .standard() }
    public static var imagery: MapStyle { .imagery() }
    public static var hybrid: MapStyle { .hybrid() }

    public static func standard(elevation: Elevation = .automatic, emphasis: StandardEmphasis = .automatic,
                                pointsOfInterest: PointOfInterestCategories = .all, showsTraffic: Bool = false) -> MapStyle {
        MapStyle(mapType: emphasis.muted ? .mutedStandard : .standard, pointsOfInterest: pointsOfInterest, showsTraffic: showsTraffic)
    }

    public static func imagery(elevation: Elevation = .automatic) -> MapStyle {
        MapStyle(mapType: .satellite, pointsOfInterest: .excludingAll, showsTraffic: false)
    }

    public static func hybrid(elevation: Elevation = .automatic, pointsOfInterest: PointOfInterestCategories = .all,
                              showsTraffic: Bool = false) -> MapStyle {
        MapStyle(mapType: .hybrid, pointsOfInterest: pointsOfInterest, showsTraffic: showsTraffic)
    }
}

/// A feature of the map itself, such as a point of interest, that the user can select. AndroidKit's tiles are
/// images, so the map has none: feature selection never happens.
public struct MapFeature: Hashable, Sendable {
    /// What kind of feature it is.
    public struct FeatureKind: Hashable, Sendable {
        let raw: Int
        public static var pointOfInterest: FeatureKind { FeatureKind(raw: 0) }
        public static var territory: FeatureKind { FeatureKind(raw: 1) }
        public static var physicalFeature: FeatureKind { FeatureKind(raw: 2) }
    }

    let latitude: Double
    let longitude: Double
    public let title: String?
    public let kind: FeatureKind
    public let pointOfInterestCategory: MKPointOfInterestCategory?

    public var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    public var backgroundColor: Color? { nil }
    public var image: Image? { nil }

    public static func == (lhs: MapFeature, rhs: MapFeature) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude && lhs.title == rhs.title && lhs.kind == rhs.kind
            && lhs.pointOfInterestCategory == rhs.pointOfInterestCategory
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(latitude)
        hasher.combine(longitude)
        hasher.combine(title)
    }
}

/// How the deprecated `Map` initializers follow the user.
public enum MapUserTrackingMode: Hashable, Sendable {
    case none
    case follow
    case followWithHeading
}
