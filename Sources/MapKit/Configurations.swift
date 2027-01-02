// Map configurations (the look a map or snapshot asks for), the map view's camera limits, map features and the
// selection accessory. The raster tiles are images, so configurations set the map's properties without changing
// what the tiles show, and the map has no selectable features (see docs/frameworks/mapkit.md's limits).

import Foundation
import CoreLocation
import UIKit

/// The look a map asks for: one of its subclasses.
open class MKMapConfiguration: NSObject, NSCopying, @unchecked Sendable {
    /// Whether the ground has relief.
    public enum ElevationStyle: Int, Sendable {
        case flat = 0
        case realistic = 1
    }

    /// Kept: the tiles are flat.
    open var elevationStyle: MKMapConfiguration.ElevationStyle = .flat

    override init() { super.init() }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = Self._make()
        copy.elevationStyle = elevationStyle
        _copyProperties(to: copy)
        return copy
    }

    class func _make() -> MKMapConfiguration { MKStandardMapConfiguration() }
    func _copyProperties(to copy: MKMapConfiguration) {}

    /// Sets the map's properties to match.
    @MainActor func _apply(to mapView: MKMapView) { mapView.mapType = .standard }
    func _apply(to options: MKMapSnapshotter.Options) { options.mapType = .standard }
}

/// A street map.
open class MKStandardMapConfiguration: MKMapConfiguration, @unchecked Sendable {
    /// How strongly the map's colors show.
    public enum EmphasisStyle: Int, Sendable {
        case `default` = 0
        case muted = 1
    }

    open var emphasisStyle: MKStandardMapConfiguration.EmphasisStyle = .default
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    open var showsTraffic = false

    public override init() { super.init() }

    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle) {
        self.init()
        self.elevationStyle = elevationStyle
    }

    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle,
                            emphasisStyle: MKStandardMapConfiguration.EmphasisStyle) {
        self.init(elevationStyle: elevationStyle)
        self.emphasisStyle = emphasisStyle
    }

    public convenience init(emphasisStyle: MKStandardMapConfiguration.EmphasisStyle) {
        self.init()
        self.emphasisStyle = emphasisStyle
    }

    override class func _make() -> MKMapConfiguration { MKStandardMapConfiguration() }

    override func _copyProperties(to copy: MKMapConfiguration) {
        guard let copy = copy as? MKStandardMapConfiguration else { return }
        copy.emphasisStyle = emphasisStyle
        copy.pointOfInterestFilter = pointOfInterestFilter
        copy.showsTraffic = showsTraffic
    }

    @MainActor override func _apply(to mapView: MKMapView) {
        mapView.mapType = emphasisStyle == .muted ? .mutedStandard : .standard
        mapView.showsTraffic = showsTraffic
        mapView.pointOfInterestFilter = pointOfInterestFilter
    }

    override func _apply(to options: MKMapSnapshotter.Options) {
        options.mapType = emphasisStyle == .muted ? .mutedStandard : .standard
        options.pointOfInterestFilter = pointOfInterestFilter
    }
}

/// Satellite imagery.
open class MKImageryMapConfiguration: MKMapConfiguration, @unchecked Sendable {
    public override init() { super.init() }

    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle) {
        self.init()
        self.elevationStyle = elevationStyle
    }

    override class func _make() -> MKMapConfiguration { MKImageryMapConfiguration() }
    @MainActor override func _apply(to mapView: MKMapView) { mapView.mapType = .satellite }
    override func _apply(to options: MKMapSnapshotter.Options) { options.mapType = .satellite }
}

/// Satellite imagery with roads and labels.
open class MKHybridMapConfiguration: MKMapConfiguration, @unchecked Sendable {
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    open var showsTraffic = false

    public override init() { super.init() }

    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle) {
        self.init()
        self.elevationStyle = elevationStyle
    }

    override class func _make() -> MKMapConfiguration { MKHybridMapConfiguration() }

    override func _copyProperties(to copy: MKMapConfiguration) {
        guard let copy = copy as? MKHybridMapConfiguration else { return }
        copy.pointOfInterestFilter = pointOfInterestFilter
        copy.showsTraffic = showsTraffic
    }

    @MainActor override func _apply(to mapView: MKMapView) {
        mapView.mapType = .hybrid
        mapView.showsTraffic = showsTraffic
        mapView.pointOfInterestFilter = pointOfInterestFilter
    }

    override func _apply(to options: MKMapSnapshotter.Options) {
        options.mapType = .hybrid
        options.pointOfInterestFilter = pointOfInterestFilter
    }
}

// MARK: Camera limits

extension MKMapView {
    /// The area a map's center stays inside.
    open class CameraBoundary: NSObject, NSCopying, @unchecked Sendable {
        public let mapRect: MKMapRect
        public let region: MKCoordinateRegion

        public init?(mapRect: MKMapRect) {
            guard !mapRect.isNull, !mapRect.isEmpty || mapRect.width >= 0 else { return nil }
            self.mapRect = mapRect
            region = MKCoordinateRegion(mapRect)
            super.init()
        }

        public init?(coordinateRegion region: MKCoordinateRegion) {
            guard CLLocationCoordinate2DIsValid(region.center), region.span.latitudeDelta >= 0,
                  region.span.longitudeDelta >= 0 else { return nil }
            self.region = region
            let a = MKMapPoint(CLLocationCoordinate2D(latitude: min(90, region.center.latitude + region.span.latitudeDelta / 2),
                                                      longitude: region.center.longitude - region.span.longitudeDelta / 2))
            let b = MKMapPoint(CLLocationCoordinate2D(latitude: max(-90, region.center.latitude - region.span.latitudeDelta / 2),
                                                      longitude: region.center.longitude + region.span.longitudeDelta / 2))
            mapRect = MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            super.init()
        }

        public required init?(coder: NSCoder) { nil }

        open func copy(with zone: NSZone? = nil) -> Any { self }
    }

    /// The nearest and farthest a map's camera may be from its center.
    open class CameraZoomRange: NSObject, NSCopying, @unchecked Sendable {
        public let minCenterCoordinateDistance: CLLocationDistance
        public let maxCenterCoordinateDistance: CLLocationDistance

        public init?(minCenterCoordinateDistance minDistance: CLLocationDistance,
                     maxCenterCoordinateDistance maxDistance: CLLocationDistance) {
            guard minDistance >= 0, maxDistance >= minDistance else { return nil }
            minCenterCoordinateDistance = minDistance
            maxCenterCoordinateDistance = maxDistance
            super.init()
        }

        public convenience init?(minCenterCoordinateDistance minDistance: CLLocationDistance) {
            self.init(minCenterCoordinateDistance: minDistance, maxCenterCoordinateDistance: .infinity)
        }

        public convenience init?(maxCenterCoordinateDistance maxDistance: CLLocationDistance) {
            self.init(minCenterCoordinateDistance: 0, maxCenterCoordinateDistance: maxDistance)
        }

        open func copy(with zone: NSZone? = nil) -> Any { self }
    }
}

/// The distance a camera framing a map item uses when the item says nothing about its size.
public let MKMapCameraZoomDefault: CLLocationDistance = -1

extension MKMapCamera {
    /// A camera that frames a map item in a view of the given size, from about a kilometer up unless the item's
    /// placemark has a region.
    public convenience init(lookingAt mapItem: MKMapItem, forViewSize viewSize: CGSize, allowPitch: Bool) {
        let coordinate = mapItem.placemark.coordinate
        var meters = 1000.0
        if let circle = mapItem.placemark.region as? CLCircularRegion { meters = max(circle.radius * 2, 200) }
        // Fit the meters across the view's shorter side.
        let aspect = viewSize.width > 0 && viewSize.height > 0 ? Double(max(viewSize.height / viewSize.width, 1)) : 1
        let distance = meters * aspect / (2 * tan(MKMapCamera._verticalFieldOfView / 2))
        self.init(lookingAtCenter: coordinate, fromDistance: distance, pitch: 0, heading: 0)
    }
}

// MARK: Map features

/// The kinds of map features a user can select.
public struct MKMapFeatureOptions: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static var pointsOfInterest: MKMapFeatureOptions { MKMapFeatureOptions(rawValue: 1 << 0) }
    public static var territories: MKMapFeatureOptions { MKMapFeatureOptions(rawValue: 1 << 1) }
    public static var physicalFeatures: MKMapFeatureOptions { MKMapFeatureOptions(rawValue: 1 << 2) }
}

/// The colors and image of a map feature's icon.
open class MKIconStyle: NSObject, @unchecked Sendable {
    open private(set) var backgroundColor: UIColor
    open private(set) var image: UIImage

    init(backgroundColor: UIColor, image: UIImage) {
        self.backgroundColor = backgroundColor
        self.image = image
        super.init()
    }
}

/// A feature of the map the user selected. Raster tiles have none, so maps here never make one.
open class MKMapFeatureAnnotation: NSObject, MKAnnotation, @unchecked Sendable {
    public enum FeatureType: Int, Sendable {
        case pointOfInterest = 0
        case territory = 1
        case physicalFeature = 2
    }

    open private(set) var featureType: MKMapFeatureAnnotation.FeatureType
    open private(set) var pointOfInterestCategory: MKPointOfInterestCategory?
    open private(set) var iconStyle: MKIconStyle?
    open private(set) var coordinate: CLLocationCoordinate2D
    open private(set) var title: String?
    open private(set) var subtitle: String?

    init(featureType: MKMapFeatureAnnotation.FeatureType, coordinate: CLLocationCoordinate2D, title: String?) {
        self.featureType = featureType
        self.coordinate = coordinate
        self.title = title
        super.init()
    }
}

// MARK: Selection accessory

/// What a map shows beside a selected annotation. The map keeps showing its own callout (see
/// docs/frameworks/mapkit.md).
open class MKSelectionAccessory: NSObject, @unchecked Sendable {
    /// How a map item's details are shown.
    open class MapItemDetailPresentationStyle: NSObject, @unchecked Sendable {
        /// How big a callout is.
        public enum CalloutStyle: Int, Sendable {
            case automatic = 0
            case full = 1
            case compact = 2
        }

        enum Kind {
            case automatic(UIViewController?)
            case callout(CalloutStyle)
            case openInMaps
            case sheet(UIViewController)
        }

        let kind: Kind

        init(_ kind: Kind) {
            self.kind = kind
            super.init()
        }

        public static func automatic(presentationViewController: UIViewController? = nil)
            -> MKSelectionAccessory.MapItemDetailPresentationStyle {
            MapItemDetailPresentationStyle(.automatic(presentationViewController))
        }

        open class var callout: MKSelectionAccessory.MapItemDetailPresentationStyle { MapItemDetailPresentationStyle(.callout(.automatic)) }

        public static func callout(_ style: MKSelectionAccessory.MapItemDetailPresentationStyle.CalloutStyle = .automatic)
            -> MKSelectionAccessory.MapItemDetailPresentationStyle {
            MapItemDetailPresentationStyle(.callout(style))
        }

        open class var openInMaps: MKSelectionAccessory.MapItemDetailPresentationStyle { MapItemDetailPresentationStyle(.openInMaps) }

        open class func sheet(presentedFrom viewController: UIViewController) -> MKSelectionAccessory.MapItemDetailPresentationStyle {
            MapItemDetailPresentationStyle(.sheet(viewController))
        }
    }

    let presentationStyle: MapItemDetailPresentationStyle

    init(presentationStyle: MapItemDetailPresentationStyle) {
        self.presentationStyle = presentationStyle
        super.init()
    }

    /// An accessory showing the map item's details in the given way.
    open class func mapItemDetail(_ presentationStyle: MKSelectionAccessory.MapItemDetailPresentationStyle) -> MKSelectionAccessory {
        MKSelectionAccessory(presentationStyle: presentationStyle)
    }
}
