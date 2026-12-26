// MKMapView: a UIView that draws raster tiles from a tile source (see Tiles.swift) as layers, overlays over them,
// and annotation views over those, and pans and zooms with gestures. The camera always looks straight down,
// north up.

import Foundation
import CoreLocation
import UIKit

public let MKMapViewDefaultAnnotationViewReuseIdentifier = "MKMapViewDefaultAnnotationViewReuseIdentifier"
public let MKMapViewDefaultClusterAnnotationViewReuseIdentifier = "MKMapViewDefaultClusterAnnotationViewReuseIdentifier"

/// The map's style. Raster tiles have one look, so all of them draw the tile source's tiles.
public enum MKMapType: UInt, Sendable {
    case standard = 0
    case satellite = 1
    case hybrid = 2
    case satelliteFlyover = 3
    case hybridFlyover = 4
    case mutedStandard = 5
}

/// Whether the map follows the user's location.
public enum MKUserTrackingMode: Int, Sendable {
    case none = 0
    case follow = 1
    case followWithHeading = 2
}

/// Where a map looks from. The map has no tilt or rotation, so only the center and distance (or altitude) take
/// effect; `heading` and `pitch` are kept but ignored.
open class MKMapCamera: NSObject, NSCopying, @unchecked Sendable {
    open var centerCoordinate = CLLocationCoordinate2D()
    /// Meters from the eye to the center.
    open var centerCoordinateDistance: CLLocationDistance = 0
    open var heading: CLLocationDirection = 0
    open var pitch: CGFloat = 0
    /// Meters above the ground; with no pitch, the same as the distance.
    open var altitude: CLLocationDistance {
        get { centerCoordinateDistance * cos(Double(pitch) * .pi / 180) }
        set { centerCoordinateDistance = newValue / max(cos(Double(pitch) * .pi / 180), 1e-6) }
    }

    public override init() { super.init() }

    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D,
                            fromEyeCoordinate eyeCoordinate: CLLocationCoordinate2D, eyeAltitude: CLLocationDistance) {
        self.init()
        self.centerCoordinate = centerCoordinate
        let ground = CLLocation._geodesicDistance(centerCoordinate, eyeCoordinate)
        centerCoordinateDistance = (ground * ground + eyeAltitude * eyeAltitude).squareRoot()
        pitch = CGFloat(atan2(ground, eyeAltitude) * 180 / .pi)
    }

    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, fromDistance distance: CLLocationDistance,
                            pitch: CGFloat, heading: CLLocationDirection) {
        self.init()
        self.centerCoordinate = centerCoordinate
        centerCoordinateDistance = distance
        self.pitch = pitch
        self.heading = heading
    }

    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, fromDistance distance: CLLocationDistance,
                            pitch: CGFloat, heading: CLLocationDirection, altitude: CLLocationDistance) {
        self.init(lookingAtCenter: centerCoordinate, fromDistance: distance, pitch: pitch, heading: heading)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        MKMapCamera(lookingAtCenter: centerCoordinate, fromDistance: centerCoordinateDistance, pitch: pitch, heading: heading)
    }

    /// The vertical field of view the camera's distance is measured with: the view's height covers
    /// 2·distance·tan(fov/2) meters of ground.
    static let _verticalFieldOfView = 30.0 * .pi / 180
}

/// A kind of place a map can mark. Raster tiles have their places baked in, so filters are kept but have no
/// effect.
public struct MKPointOfInterestCategory: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let airport = Self("MKPOICategoryAirport")
    public static let amusementPark = Self("MKPOICategoryAmusementPark")
    public static let aquarium = Self("MKPOICategoryAquarium")
    public static let atm = Self("MKPOICategoryATM")
    public static let bakery = Self("MKPOICategoryBakery")
    public static let bank = Self("MKPOICategoryBank")
    public static let beach = Self("MKPOICategoryBeach")
    public static let brewery = Self("MKPOICategoryBrewery")
    public static let cafe = Self("MKPOICategoryCafe")
    public static let campground = Self("MKPOICategoryCampground")
    public static let carRental = Self("MKPOICategoryCarRental")
    public static let evCharger = Self("MKPOICategoryEVCharger")
    public static let fireStation = Self("MKPOICategoryFireStation")
    public static let fitnessCenter = Self("MKPOICategoryFitnessCenter")
    public static let foodMarket = Self("MKPOICategoryFoodMarket")
    public static let gasStation = Self("MKPOICategoryGasStation")
    public static let hospital = Self("MKPOICategoryHospital")
    public static let hotel = Self("MKPOICategoryHotel")
    public static let landmark = Self("MKPOICategoryLandmark")
    public static let laundry = Self("MKPOICategoryLaundry")
    public static let library = Self("MKPOICategoryLibrary")
    public static let marina = Self("MKPOICategoryMarina")
    public static let movieTheater = Self("MKPOICategoryMovieTheater")
    public static let museum = Self("MKPOICategoryMuseum")
    public static let nationalPark = Self("MKPOICategoryNationalPark")
    public static let nightlife = Self("MKPOICategoryNightlife")
    public static let park = Self("MKPOICategoryPark")
    public static let parking = Self("MKPOICategoryParking")
    public static let pharmacy = Self("MKPOICategoryPharmacy")
    public static let police = Self("MKPOICategoryPolice")
    public static let postOffice = Self("MKPOICategoryPostOffice")
    public static let publicTransport = Self("MKPOICategoryPublicTransport")
    public static let restaurant = Self("MKPOICategoryRestaurant")
    public static let restroom = Self("MKPOICategoryRestroom")
    public static let school = Self("MKPOICategorySchool")
    public static let stadium = Self("MKPOICategoryStadium")
    public static let store = Self("MKPOICategoryStore")
    public static let theater = Self("MKPOICategoryTheater")
    public static let university = Self("MKPOICategoryUniversity")
    public static let winery = Self("MKPOICategoryWinery")
    public static let zoo = Self("MKPOICategoryZoo")
    public static let airportTerminal = Self("MKPOICategoryAirportTerminal")
    public static let animalService = Self("MKPOICategoryAnimalService")
    public static let automotiveDealership = Self("MKPOICategoryAutomotiveDealership")
    public static let automotiveRepair = Self("MKPOICategoryAutomotiveRepair")
    public static let baseball = Self("MKPOICategoryBaseball")
    public static let basketball = Self("MKPOICategoryBasketball")
    public static let beauty = Self("MKPOICategoryBeauty")
    public static let bowling = Self("MKPOICategoryBowling")
    public static let castle = Self("MKPOICategoryCastle")
    public static let commercialVehicleDealership = Self("MKPOICategoryCommercialVehicleDealership")
    public static let conventionCenter = Self("MKPOICategoryConventionCenter")
    public static let distillery = Self("MKPOICategoryDistillery")
    public static let fairground = Self("MKPOICategoryFairground")
    public static let fishing = Self("MKPOICategoryFishing")
    public static let fortress = Self("MKPOICategoryFortress")
    public static let goKart = Self("MKPOICategoryGoKart")
    public static let golf = Self("MKPOICategoryGolf")
    public static let hiking = Self("MKPOICategoryHiking")
    public static let informationBooth = Self("MKPOICategoryInformationBooth")
    public static let kayaking = Self("MKPOICategoryKayaking")
    public static let mailbox = Self("MKPOICategoryMailbox")
    public static let miniGolf = Self("MKPOICategoryMiniGolf")
    public static let motorbikeDealership = Self("MKPOICategoryMotorbikeDealership")
    public static let musicVenue = Self("MKPOICategoryMusicVenue")
    public static let nationalMonument = Self("MKPOICategoryNationalMonument")
    public static let picnicArea = Self("MKPOICategoryPicnicArea")
    public static let planetarium = Self("MKPOICategoryPlanetarium")
    public static let rangerStation = Self("MKPOICategoryRangerStation")
    public static let restArea = Self("MKPOICategoryRestArea")
    public static let rockClimbing = Self("MKPOICategoryRockClimbing")
    public static let rvPark = Self("MKPOICategoryRVPark")
    public static let scenicView = Self("MKPOICategoryScenicView")
    public static let skatePark = Self("MKPOICategorySkatePark")
    public static let skating = Self("MKPOICategorySkating")
    public static let skiing = Self("MKPOICategorySkiing")
    public static let soccer = Self("MKPOICategorySoccer")
    public static let spa = Self("MKPOICategorySpa")
    public static let surfing = Self("MKPOICategorySurfing")
    public static let swimming = Self("MKPOICategorySwimming")
    public static let tennis = Self("MKPOICategoryTennis")
    public static let ticketOffice = Self("MKPOICategoryTicketOffice")
    public static let visitorCenter = Self("MKPOICategoryVisitorCenter")
    public static let volleyball = Self("MKPOICategoryVolleyball")
}

/// Which points of interest a map shows (see `MKPointOfInterestCategory`).
public struct MKPointOfInterestFilter: Hashable, Sendable {
    public let includedCategories: Set<MKPointOfInterestCategory>?
    public let excludedCategories: Set<MKPointOfInterestCategory>?

    public init(including categories: [MKPointOfInterestCategory]) {
        includedCategories = Set(categories)
        excludedCategories = nil
    }

    public init(excluding categories: [MKPointOfInterestCategory]) {
        includedCategories = nil
        excludedCategories = Set(categories)
    }

    public static let includingAll = MKPointOfInterestFilter(excluding: [])
    public static let excludingAll = MKPointOfInterestFilter(including: [])

    public func includes(_ category: MKPointOfInterestCategory) -> Bool {
        if let includedCategories { return includedCategories.contains(category) }
        return !(excludedCategories?.contains(category) ?? false)
    }

    public func excludes(_ category: MKPointOfInterestCategory) -> Bool { !includes(category) }
}

/// Android addition: where the map gets the user's location from while `showsUserLocation` is on. Without one,
/// maps use a `CLLocationManager` once the app has location permission; set `MKMapView.userLocationProvider` to
/// use another source.
@preconcurrency @MainActor public protocol MKUserLocationProvider: AnyObject {
    /// Starts sending locations to `update`, on the main thread, until `stopUpdatingLocation(for:)`.
    func startUpdatingLocation(for mapView: MKMapView, update: @escaping @MainActor (CLLocation) -> Void)
    func stopUpdatingLocation(for mapView: MKMapView)
}

// MARK: - Delegate

/// What a map tells its delegate. Every method has a default that does nothing (or returns nil, for views).
@preconcurrency @MainActor public protocol MKMapViewDelegate: NSObjectProtocol {
    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool)
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool)
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView)
    func mapViewWillStartLoadingMap(_ mapView: MKMapView)
    func mapViewDidFinishLoadingMap(_ mapView: MKMapView)
    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: any Error)
    func mapViewWillStartRenderingMap(_ mapView: MKMapView)
    func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool)
    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView?
    func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView])
    func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl)
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView)
    func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView)
    func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation)
    func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation)
    func mapViewWillStartLocatingUser(_ mapView: MKMapView)
    func mapViewDidStopLocatingUser(_ mapView: MKMapView)
    func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation)
    func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: any Error)
    func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool)
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer
    func mapView(_ mapView: MKMapView, didAdd renderers: [MKOverlayRenderer])
    func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView,
                 didChange newState: MKAnnotationView.DragState, fromOldState oldState: MKAnnotationView.DragState)
    func mapView(_ mapView: MKMapView, clusterAnnotationForMemberAnnotations memberAnnotations: [any MKAnnotation]) -> MKClusterAnnotation
    func mapView(_ mapView: MKMapView, selectionAccessoryFor annotation: any MKAnnotation) -> MKSelectionAccessory?
    @available(*, deprecated, message: "Overlay views were replaced by renderers")
    func mapView(_ mapView: MKMapView, didAddOverlayViews overlayViews: [Any])
}

extension MKMapViewDelegate {
    public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {}
    public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {}
    public func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {}
    public func mapViewWillStartLoadingMap(_ mapView: MKMapView) {}
    public func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {}
    public func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: any Error) {}
    public func mapViewWillStartRenderingMap(_ mapView: MKMapView) {}
    public func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {}
    public func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? { nil }
    public func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) {}
    public func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {}
    public func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {}
    public func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {}
    public func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation) {}
    public func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation) {}
    public func mapViewWillStartLocatingUser(_ mapView: MKMapView) {}
    public func mapViewDidStopLocatingUser(_ mapView: MKMapView) {}
    public func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {}
    public func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: any Error) {}
    public func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {}
    public func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        MKOverlayRenderer(overlay: overlay)
    }
    public func mapView(_ mapView: MKMapView, didAdd renderers: [MKOverlayRenderer]) {}
    public func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView,
                        didChange newState: MKAnnotationView.DragState, fromOldState oldState: MKAnnotationView.DragState) {}
    public func mapView(_ mapView: MKMapView, clusterAnnotationForMemberAnnotations memberAnnotations: [any MKAnnotation]) -> MKClusterAnnotation {
        MKClusterAnnotation(memberAnnotations: memberAnnotations)
    }
    public func mapView(_ mapView: MKMapView, selectionAccessoryFor annotation: any MKAnnotation) -> MKSelectionAccessory? { nil }
    public func mapView(_ mapView: MKMapView, didAddOverlayViews overlayViews: [Any]) {}
}

// MARK: - Map view

@preconcurrency @MainActor open class MKMapView: UIView {
    /// Android addition: the tile source new maps (and snapshotters) draw from. OpenStreetMap's by default, whose
    /// servers allow only light use: set your own before making maps in a shipping app.
    nonisolated(unsafe) public static var defaultTileSource: any MKTileSource = MKTileOverlay.openStreetMap
    /// Android addition: where maps get the user's location. With nil (the default), a `CLLocationManager` shared by
    /// every map, used only while the app is authorized to use location.
    public static var userLocationProvider: (any MKUserLocationProvider)?

    open weak var delegate: (any MKMapViewDelegate)?

    /// Android addition: the tiles under everything else. A tile overlay added with `canReplaceMapContent`
    /// takes its place while it's on the map.
    open var tileSource: any MKTileSource = MKMapView.defaultTileSource {
        didSet { _resetTiles() }
    }

    open var mapType: MKMapType = .standard
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    open var showsPointsOfInterest = true
    open var showsBuildings = true
    open var showsTraffic = false
    open var showsCompass = true
    /// Shows an `MKScaleView` in the top leading corner.
    open var showsScale = false {
        didSet {
            guard showsScale != oldValue else { return }
            if showsScale {
                let scale = MKScaleView(mapView: self)
                scale.scaleVisibility = .visible
                addSubview(scale)
                _builtInScale = scale
                setNeedsLayout()
            } else {
                _builtInScale?.removeFromSuperview()
                _builtInScale = nil
            }
        }
    }
    private var _builtInScale: MKScaleView?
    open var isZoomEnabled = true
    open var isScrollEnabled = true
    /// Kept, but the map doesn't rotate.
    open var isRotateEnabled = true
    /// Kept, but the map doesn't tilt.
    open var isPitchEnabled = true
    /// Kept: the map doesn't tilt, so it has no pitch button.
    open var pitchButtonVisibility: MKFeatureVisibility = .adaptive
    /// Kept: there's no built-in tracking button; add an `MKUserTrackingButton` to show one.
    open var showsUserTrackingButton = false
    /// Kept: raster tiles have no selectable features.
    open var selectableMapFeatures: MKMapFeatureOptions = []

    /// The map's look, as a configuration; setting it sets `mapType`, `showsTraffic` and `pointOfInterestFilter`,
    /// which the raster tiles don't change (see `mapType`).
    open var preferredConfiguration: MKMapConfiguration {
        get { _configuration.copy() as! MKMapConfiguration }
        set {
            _configuration = newValue.copy() as! MKMapConfiguration
            newValue._apply(to: self)
        }
    }
    private var _configuration: MKMapConfiguration = MKStandardMapConfiguration()

    /// Where the center may go: the map keeps its center inside the boundary's rect.
    open var cameraBoundary: MKMapView.CameraBoundary? {
        get { _cameraBoundary }
        set { setCameraBoundary(newValue, animated: false) }
    }
    private var _cameraBoundary: MKMapView.CameraBoundary?

    open func setCameraBoundary(_ cameraBoundary: MKMapView.CameraBoundary?, animated: Bool) {
        _cameraBoundary = cameraBoundary.map { $0.copy() as! MKMapView.CameraBoundary }
        guard _scale > 0 else { return }
        _move(center: _center, scale: _scale, animated: animated)
    }

    /// How near and far the camera may be: zooming stops at the range's distances.
    open var cameraZoomRange: MKMapView.CameraZoomRange! {
        get { _cameraZoomRange }
        set { setCameraZoomRange(newValue, animated: false) }
    }
    private var _cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 0)!

    open func setCameraZoomRange(_ cameraZoomRange: MKMapView.CameraZoomRange?, animated: Bool) {
        _cameraZoomRange = (cameraZoomRange?.copy() as? MKMapView.CameraZoomRange) ?? MKMapView.CameraZoomRange(minCenterCoordinateDistance: 0)!
        guard _scale > 0 else { return }
        _move(center: _center, scale: _scale, animated: animated)
    }

    /// Map points per screen point for a camera this far from the center.
    private func _scale(forDistance distance: CLLocationDistance) -> Double {
        let metersHigh = distance * 2 * tan(MKMapCamera._verticalFieldOfView / 2)
        let latitude = _center.coordinate.latitude
        return metersHigh * MKMapPointsPerMeterAtLatitude(latitude) / max(Double(bounds.height), 1)
    }

    // The visible part of the map: its center, and map points per screen point.
    var _center = MKMapPoint(x: _mkWorldSide / 2, y: _mkWorldSide / 2)
    var _scale = 0.0
    /// A rect set before the view had a size, fitted when it gets one.
    private var _pendingFit: (rect: MKMapRect, padding: UIEdgeInsets)?
    private var _animation: CADisplayLink?

    private let _tileView = UIView()
    private let _overlayView = _MKOverlayDrawingView()
    let _annotationContainer = UIView()
    private let _attributionLabel = UILabel()
    private var _tileLayers: [_MKTileKey: CALayer] = [:]
    private var _loadingTiles = Set<_MKTileKey>()
    /// Tiles of the current round of loading (from the first tile asked for to the last answered) that came and
    /// that didn't.
    private var _roundLoaded = 0
    private var _roundFailed = 0
    /// Whether the delegate has been told this round started loading, so a finish or failure always follows a start.
    private var _roundStarted = false
    /// Laying out tiles: tiles a source answers at once end the round after the layout, not one by one.
    private var _layingOutTiles = false
    private var _tileGeneration = 0

    private var _annotations: [any MKAnnotation] = []
    private var _views: [ObjectIdentifier: MKAnnotationView] = [:]
    private var _reusable: [String: [MKAnnotationView]] = [:]
    private var _registered: [String: MKAnnotationView.Type] = [:]
    private var _selected: [any MKAnnotation] = []
    private var _callout: _MKCalloutView?

    private var _overlays: [(overlay: any MKOverlay, level: MKOverlayLevel)] = []
    private var _renderers: [ObjectIdentifier: MKOverlayRenderer] = [:]

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        clipsToBounds = true
        backgroundColor = UIColor(red: 0.93, green: 0.92, blue: 0.89, alpha: 1)
        for v in [_tileView, _overlayView, _annotationContainer] as [UIView] {
            v.frame = bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(v)
        }
        _tileView.isUserInteractionEnabled = false
        _overlayView.isUserInteractionEnabled = false
        _overlayView.backgroundColor = .clear
        _overlayView._mapView = self
        _attributionLabel.font = .systemFont(ofSize: 10)
        _attributionLabel.textColor = UIColor(white: 0.2, alpha: 1)
        _attributionLabel.backgroundColor = UIColor(white: 1, alpha: 0.7)
        _attributionLabel.isUserInteractionEnabled = false
        addSubview(_attributionLabel)
        _setUpGestures()
        _updateAttribution()
    }

    // MARK: Visible region

    /// The part of the map the view shows; it has the view's aspect ratio.
    open var visibleMapRect: MKMapRect {
        get {
            if let (rect, padding) = _pendingFit {
                // Set before the view had a size: the rect asked for, fitted to the size once there is one.
                guard bounds.width > 0, bounds.height > 0 else { return rect }
                let (center, scale) = _fit(rect, padding)
                let w = Double(bounds.width) * scale, h = Double(bounds.height) * scale
                return MKMapRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
            }
            let w = Double(bounds.width) * _scale, h = Double(bounds.height) * _scale
            return MKMapRect(x: _center.x - w / 2, y: _center.y - h / 2, width: w, height: h)
        }
        set { setVisibleMapRect(newValue, animated: false) }
    }

    open func setVisibleMapRect(_ mapRect: MKMapRect, animated animate: Bool) {
        setVisibleMapRect(mapRect, edgePadding: .zero, animated: animate)
    }

    /// Shows at least `mapRect` inside the view's bounds less `insets`.
    open func setVisibleMapRect(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets, animated animate: Bool) {
        guard !mapRect.isNull else { return }
        guard bounds.width > 0, bounds.height > 0 else {
            _pendingFit = (mapRect, insets)
            _center = MKMapPoint(x: mapRect.midX, y: mapRect.midY)
            return
        }
        let (center, scale) = _fit(mapRect, insets)
        _move(center: center, scale: scale, animated: animate)
    }

    /// The rect `setVisibleMapRect` would show for `mapRect`.
    open func mapRectThatFits(_ mapRect: MKMapRect) -> MKMapRect { mapRectThatFits(mapRect, edgePadding: .zero) }

    open func mapRectThatFits(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets) -> MKMapRect {
        guard !mapRect.isNull, bounds.width > 0, bounds.height > 0 else { return mapRect }
        let (center, scale) = _fit(mapRect, insets)
        let w = Double(bounds.width) * scale, h = Double(bounds.height) * scale
        return MKMapRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }

    open var region: MKCoordinateRegion {
        get { MKCoordinateRegion(visibleMapRect) }
        set { setRegion(newValue, animated: false) }
    }

    open func setRegion(_ region: MKCoordinateRegion, animated: Bool) {
        guard CLLocationCoordinate2DIsValid(region.center) else { return }
        setVisibleMapRect(region._mapRectCentered, animated: animated)
    }

    /// The region `setRegion` would show for `region`.
    open func regionThatFits(_ region: MKCoordinateRegion) -> MKCoordinateRegion {
        MKCoordinateRegion(mapRectThatFits(region._mapRectCentered))
    }

    open var centerCoordinate: CLLocationCoordinate2D {
        get { _center.coordinate }
        set { setCenter(newValue, animated: false) }
    }

    open func setCenter(_ coordinate: CLLocationCoordinate2D, animated: Bool) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        _recenter(on: MKMapPoint(coordinate), animated: animated)
    }

    /// Moves the center and keeps the zoom, including one set before the view had a size.
    private func _recenter(on point: MKMapPoint, animated: Bool) {
        if var fit = _pendingFit {
            guard bounds.width > 0, bounds.height > 0 else {
                // Still no size: move the rect waiting to be fitted.
                fit.rect.origin = MKMapPoint(x: point.x - fit.rect.width / 2, y: point.y - fit.rect.height / 2)
                _pendingFit = fit
                _center = point
                return
            }
            _pendingFit = nil
            _scale = _fit(fit.rect, fit.padding).1
        }
        _move(center: point, scale: _scale > 0 ? _scale : _defaultScale, animated: animated)
    }

    /// A camera at the distance that shows the view's height of ground (see `MKMapCamera`).
    open var camera: MKMapCamera {
        get {
            let metersHigh = visibleMapRect.height * MKMetersPerMapPointAtLatitude(centerCoordinate.latitude)
            let distance = metersHigh / (2 * tan(MKMapCamera._verticalFieldOfView / 2))
            return MKMapCamera(lookingAtCenter: centerCoordinate, fromDistance: distance, pitch: 0, heading: 0)
        }
        set { setCamera(newValue, animated: false) }
    }

    open func setCamera(_ camera: MKMapCamera, animated: Bool) {
        guard CLLocationCoordinate2DIsValid(camera.centerCoordinate) else { return }
        let metersHigh = camera.centerCoordinateDistance * 2 * tan(MKMapCamera._verticalFieldOfView / 2)
        let mapPointsHigh = metersHigh * MKMapPointsPerMeterAtLatitude(camera.centerCoordinate.latitude)
        let center = MKMapPoint(camera.centerCoordinate)
        guard bounds.height > 0 else {
            // No size yet: fit the camera's height of ground once there is one.
            setVisibleMapRect(MKMapRect(x: center.x, y: center.y - mapPointsHigh / 2, width: 0, height: mapPointsHigh), animated: false)
            return
        }
        _pendingFit = nil
        _move(center: center, scale: mapPointsHigh / Double(bounds.height), animated: animated)
    }

    /// Shows the annotations, as close as fits.
    open func showAnnotations(_ annotations: [any MKAnnotation], animated: Bool) {
        let rect = annotations.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: MKMapSize())) }
        guard !rect.isNull else { return }
        let padding = UIEdgeInsets(top: 40, left: 30, bottom: 20, right: 30)
        // A single point keeps the zoom.
        if rect.width == 0, rect.height == 0 {
            _recenter(on: rect.origin, animated: animated)
        } else {
            setVisibleMapRect(rect, edgePadding: padding, animated: animated)
        }
    }

    // MARK: Converting

    /// Where a coordinate is in `view`'s coordinates (the copy of the world nearest the center, as the map
    /// repeats east and west).
    open func convert(_ coordinate: CLLocationCoordinate2D, toPointTo view: UIView?) -> CGPoint {
        convert(_viewPoint(MKMapPoint(coordinate)), to: view)
    }

    open func convert(_ point: CGPoint, toCoordinateFrom view: UIView?) -> CLLocationCoordinate2D {
        _mapPoint(convert(point, from: view)).coordinate
    }

    open func convert(_ region: MKCoordinateRegion, toRectTo view: UIView?) -> CGRect {
        let rect = region._mapRect
        let origin = _viewPoint(rect.origin, near: true)
        let local = CGRect(x: origin.x, y: origin.y, width: CGFloat(rect.width / _safeScale), height: CGFloat(rect.height / _safeScale))
        return convert(local, to: view)
    }

    open func convert(_ rect: CGRect, toRegionFrom view: UIView?) -> MKCoordinateRegion {
        let local = convert(rect, from: view)
        let origin = _mapPoint(local.origin, wrap: false)
        return MKCoordinateRegion(MKMapRect(x: origin.x, y: origin.y, width: Double(local.width) * _scale, height: Double(local.height) * _scale))
    }

    private var _safeScale: Double { _scale > 0 ? _scale : 1 }

    /// A map point in this view's coordinates; with `near`, x moves by whole worlds to the copy nearest the center.
    func _viewPoint(_ point: MKMapPoint, near: Bool = true) -> CGPoint {
        var x = point.x
        if near {
            while x - _center.x > _mkWorldSide / 2 { x -= _mkWorldSide }
            while _center.x - x > _mkWorldSide / 2 { x += _mkWorldSide }
        }
        return CGPoint(x: Double(bounds.width) / 2 + (x - _center.x) / _safeScale,
                       y: Double(bounds.height) / 2 + (point.y - _center.y) / _safeScale)
    }

    func _mapPoint(_ point: CGPoint, wrap: Bool = true) -> MKMapPoint {
        var x = _center.x + (Double(point.x) - Double(bounds.width) / 2) * _scale
        if wrap { x = _wrapX(x) }
        return MKMapPoint(x: x, y: _center.y + (Double(point.y) - Double(bounds.height) / 2) * _scale)
    }

    private func _wrapX(_ x: Double) -> Double {
        var r = x.truncatingRemainder(dividingBy: _mkWorldSide)
        if r < 0 { r += _mkWorldSide }
        return r
    }

    // MARK: Moving

    /// The whole world across the view's width.
    private var _defaultScale: Double { _mkWorldSide / max(Double(bounds.width), 256) }
    private var _minScale: Double { 0.5 }  // zoom 21 for 256-point tiles
    private var _maxScale: Double { _mkWorldSide / max(Double(min(bounds.width, bounds.height)), 1) }

    private func _fit(_ rect: MKMapRect, _ insets: UIEdgeInsets) -> (MKMapPoint, Double) {
        let w = max(Double(bounds.width - insets.left - insets.right), 1)
        let h = max(Double(bounds.height - insets.top - insets.bottom), 1)
        let scale = _clampScale(max(rect.width / w, rect.height / h))
        // The rect's center goes to the center of the padded area.
        let dx = Double(insets.left - insets.right) / 2, dy = Double(insets.top - insets.bottom) / 2
        return (MKMapPoint(x: rect.midX - dx * scale, y: rect.midY - dy * scale), scale)
    }

    private func _clampScale(_ scale: Double) -> Double {
        guard scale.isFinite else { return _maxScale }
        var lower = _minScale, upper = max(_maxScale, _minScale)
        if bounds.height > 0 {
            let range = _cameraZoomRange
            if range.minCenterCoordinateDistance > 0 { lower = max(lower, _scale(forDistance: range.minCenterCoordinateDistance)) }
            if range.maxCenterCoordinateDistance.isFinite { upper = min(upper, _scale(forDistance: range.maxCenterCoordinateDistance)) }
            upper = max(upper, lower)
        }
        return min(max(scale, lower), upper)
    }

    /// Keeps the poles from scrolling into view, and x within one world.
    private func _clamp(center: MKMapPoint, scale: Double) -> MKMapPoint {
        var center = center
        if let rect = _cameraBoundary?.mapRect, !rect.isNull {
            center = MKMapPoint(x: min(max(center.x, rect.minX), rect.maxX), y: min(max(center.y, rect.minY), rect.maxY))
        }
        let halfHeight = Double(bounds.height) * scale / 2
        let y = 2 * halfHeight >= _mkWorldSide ? _mkWorldSide / 2 : min(max(center.y, halfHeight), _mkWorldSide - halfHeight)
        return MKMapPoint(x: _wrapX(center.x), y: y)
    }

    private func _move(center: MKMapPoint, scale: Double, animated: Bool) {
        _cancelAnimation()
        let scale = _clampScale(scale)
        let target = _clamp(center: center, scale: scale)
        guard bounds.width > 0, bounds.height > 0 else { _center = target; _scale = scale; return }
        if abs(target.x - _center.x) < 1e-6, abs(target.y - _center.y) < 1e-6, abs(scale - _scale) < 1e-9 { return }
        delegate?.mapView(self, regionWillChangeAnimated: animated)
        guard animated, window != nil, _scale > 0 else {
            _apply(center: target, scale: scale)
            delegate?.mapView(self, regionDidChangeAnimated: animated)
            return
        }
        let from = _center, fromScale = _scale, start = CACurrentMediaTime(), duration = 0.3
        // Move by the shorter way around the world.
        var dx = target.x - from.x
        if dx > _mkWorldSide / 2 { dx -= _mkWorldSide } else if dx < -_mkWorldSide / 2 { dx += _mkWorldSide }
        let link = CADisplayLink { [weak self] link in
            MainActor.assumeIsolated {
                guard let self else { link.invalidate(); return }
                let t = min((CACurrentMediaTime() - start) / duration, 1)
                let e = 1 - (1 - t) * (1 - t) * (1 - t)
                let s = exp(log(fromScale) + (log(scale) - log(fromScale)) * e)
                self._apply(center: MKMapPoint(x: from.x + dx * e, y: from.y + (target.y - from.y) * e), scale: s)
                if t >= 1 {
                    self._cancelAnimation()
                    self.delegate?.mapView(self, regionDidChangeAnimated: true)
                }
            }
        }
        link.add(to: .main, forMode: .common)
        _animation = link
    }

    private func _cancelAnimation() {
        _animation?.invalidate()
        _animation = nil
    }

    func _apply(center: MKMapPoint, scale: Double) {
        _scale = scale
        _center = _clamp(center: center, scale: scale)
        _regionChanged()
    }

    private func _regionChanged() {
        _updateTiles()
        _positionAnnotationViews()
        if !_overlays.isEmpty { _overlayView.setNeedsDisplay() }
        _notifyControls()
        delegate?.mapViewDidChangeVisibleRegion(self)
    }

    /// Controls (scale views, tracking buttons) that follow this map; weakly held.
    private var _controls: [_MKWeakControl] = []

    func _addControl(_ control: any _MKMapControl) {
        _controls.removeAll { $0.control == nil || $0.control === control }
        _controls.append(_MKWeakControl(control))
    }

    func _removeControl(_ control: any _MKMapControl) {
        _controls.removeAll { $0.control == nil || $0.control === control }
    }

    func _notifyControls() {
        for box in _controls { box.control?._mapViewChanged() }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        for v in [_tileView, _overlayView, _annotationContainer] as [UIView] { v.frame = bounds }
        if let scale = _builtInScale {
            let size = scale.sizeThatFits(bounds.size)
            scale.frame = CGRect(x: safeAreaInsets.left + 12, y: safeAreaInsets.top + 12, width: size.width, height: size.height)
        }
        let size = _attributionLabel.sizeThatFits(CGSize(width: bounds.width, height: 20))
        _attributionLabel.frame = CGRect(x: bounds.width - size.width - 6, y: bounds.height - size.height - 2,
                                         width: size.width + 4, height: size.height)
        guard bounds.width > 0, bounds.height > 0 else { return }
        if let (rect, padding) = _pendingFit {
            _pendingFit = nil
            let (center, scale) = _fit(rect, padding)
            _scale = scale
            _center = _clamp(center: center, scale: scale)
        } else if _scale <= 0 {
            _scale = _clampScale(_defaultScale)
            _center = _clamp(center: _center, scale: _scale)
        } else {
            _scale = _clampScale(_scale)
            _center = _clamp(center: _center, scale: _scale)
        }
        _updateTiles()
        _positionAnnotationViews()
        _overlayView.setNeedsDisplay()
    }

    // MARK: Gestures

    private var _panStart: (center: MKMapPoint, point: CGPoint)?
    private var _pinchStart: (scale: Double, anchor: MKMapPoint, point: CGPoint)?

    private func _setUpGestures() {
        let pan = UIPanGestureRecognizer { [weak self] r in
            MainActor.assumeIsolated { self?._pan(r as! UIPanGestureRecognizer) }
        }
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer { [weak self] r in
            MainActor.assumeIsolated { self?._pinch(r as! UIPinchGestureRecognizer) }
        }
        addGestureRecognizer(pinch)
        let doubleTap = UITapGestureRecognizer { [weak self] r in
            MainActor.assumeIsolated { self?._doubleTap(r) }
        }
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let tap = UITapGestureRecognizer { [weak self] r in
            MainActor.assumeIsolated { self?._tap(r) }
        }
        tap.cancelsTouchesInView = false
        // As on iOS, a tap selects only once it can't be the start of a double tap.
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)
    }

    private func _userMoved() {
        if userTrackingMode != .none { setUserTrackingMode(.none, animated: false) }
    }

    private func _pan(_ r: UIPanGestureRecognizer) {
        guard isScrollEnabled else { return }
        switch r.state {
        case .began:
            _cancelAnimation()
            _userMoved()
            _panStart = (_center, r.translation(in: self))
            delegate?.mapView(self, regionWillChangeAnimated: false)
        case .changed:
            guard let start = _panStart else { return }
            let t = r.translation(in: self)
            _apply(center: MKMapPoint(x: start.center.x - Double(t.x - start.point.x) * _scale,
                                      y: start.center.y - Double(t.y - start.point.y) * _scale), scale: _scale)
        case .ended, .cancelled, .failed:
            guard _panStart != nil else { return }
            _panStart = nil
            delegate?.mapView(self, regionDidChangeAnimated: false)
        default: break
        }
    }

    private func _pinch(_ r: UIPinchGestureRecognizer) {
        guard isZoomEnabled else { return }
        switch r.state {
        case .began:
            _cancelAnimation()
            _userMoved()
            let p = r.location(in: self)
            _pinchStart = (_scale, _mapPoint(p, wrap: false), p)
            delegate?.mapView(self, regionWillChangeAnimated: false)
        case .changed:
            guard let start = _pinchStart, r.scale > 0 else { return }
            _zoom(to: start.scale / Double(r.scale), keeping: start.anchor, at: r.location(in: self))
        case .ended, .cancelled, .failed:
            guard _pinchStart != nil else { return }
            _pinchStart = nil
            delegate?.mapView(self, regionDidChangeAnimated: false)
        default: break
        }
    }

    private func _doubleTap(_ r: UIGestureRecognizer) {
        guard isZoomEnabled, r.state == .ended else { return }
        let p = r.location(in: self)
        delegate?.mapView(self, regionWillChangeAnimated: false)
        _zoom(to: _scale / 2, keeping: _mapPoint(p, wrap: false), at: p)
        delegate?.mapView(self, regionDidChangeAnimated: false)
    }

    /// Zooms so the map point `anchor` stays under the view point `point`.
    private func _zoom(to scale: Double, keeping anchor: MKMapPoint, at point: CGPoint) {
        let s = _clampScale(scale)
        let center = MKMapPoint(x: anchor.x - (Double(point.x) - Double(bounds.width) / 2) * s,
                                y: anchor.y - (Double(point.y) - Double(bounds.height) / 2) * s)
        _apply(center: center, scale: s)
    }

    private func _tap(_ r: UIGestureRecognizer) {
        guard r.state == .ended else { return }
        let p = r.location(in: _annotationContainer)
        // Taps in the callout are its own.
        if let callout = _callout, callout.frame.contains(p) { return }
        if let view = _annotationView(at: p), let annotation = view.annotation {
            if !_selected.contains(where: { $0 === annotation }) { selectAnnotation(annotation, animated: true) }
            return
        }
        for annotation in _selected { deselectAnnotation(annotation, animated: true) }
    }

    /// The frontmost shown annotation view whose frame holds the point.
    private func _annotationView(at point: CGPoint) -> MKAnnotationView? {
        for case let view as MKAnnotationView in _annotationContainer.subviews.reversed()
        where !view.isHidden && view.isEnabled && view.alpha > 0.01 && view.frame.contains(point) {
            return view
        }
        return nil
    }

    // MARK: Annotations

    /// The annotations on the map, the user location among them while it's shown and known.
    open var annotations: [any MKAnnotation] {
        _userLocationShown ? _annotations + [userLocation] : _annotations
    }

    open func addAnnotation(_ annotation: any MKAnnotation) { addAnnotations([annotation]) }

    open func addAnnotations(_ annotations: [any MKAnnotation]) {
        for a in annotations where !_annotations.contains(where: { $0 === a }) { _annotations.append(a) }
        _updateAnnotationViews()
    }

    open func removeAnnotation(_ annotation: any MKAnnotation) { removeAnnotations([annotation]) }

    open func removeAnnotations(_ annotations: [any MKAnnotation]) {
        for a in annotations {
            if a === userLocation { continue }
            _annotations.removeAll { $0 === a }
            if _selected.contains(where: { $0 === a }) { deselectAnnotation(a, animated: false) }
            if let view = _views.removeValue(forKey: ObjectIdentifier(a)) { _recycle(view) }
        }
        _resolveCollisions()
    }

    /// The annotations whose coordinates are in the rect.
    open func annotations(in mapRect: MKMapRect) -> Set<AnyHashable> {
        Set(annotations.filter { mapRect.contains(MKMapPoint($0.coordinate)) }.compactMap { $0 as? AnyHashable })
    }

    /// The annotation's view while it's on screen; nil otherwise, or before the view is made.
    open func view(for annotation: any MKAnnotation) -> MKAnnotationView? { _views[ObjectIdentifier(annotation)] }

    open var annotationVisibleRect: CGRect { _annotationContainer.bounds }

    open var selectedAnnotations: [any MKAnnotation] {
        get { _selected }
        set {
            for a in _selected { deselectAnnotation(a, animated: false) }
            if let first = newValue.first { selectAnnotation(first, animated: false) }
        }
    }

    open func register(_ viewClass: AnyClass?, forAnnotationViewWithReuseIdentifier identifier: String) {
        guard let viewClass else { _registered[identifier] = nil; return }
        guard let type = viewClass as? MKAnnotationView.Type else {
            preconditionFailure("MapKit: \(viewClass) registered for \(identifier) isn't an MKAnnotationView subclass")
        }
        _registered[identifier] = type
    }

    /// A view that left the screen, ready for another annotation; nil if there's none.
    open func dequeueReusableAnnotationView(withIdentifier identifier: String) -> MKAnnotationView? {
        guard var pool = _reusable[identifier], !pool.isEmpty else { return nil }
        let view = pool.removeLast()
        _reusable[identifier] = pool
        view.prepareForReuse()
        return view
    }

    /// A reusable view, or a new one of the class registered for the identifier, for the annotation.
    open func dequeueReusableAnnotationView(withIdentifier identifier: String, for annotation: any MKAnnotation) -> MKAnnotationView {
        if let view = dequeueReusableAnnotationView(withIdentifier: identifier) {
            view.annotation = annotation
            return view
        }
        if let type = _registered[identifier] { return type.init(_annotation: annotation, reuseIdentifier: identifier) }
        if identifier == MKMapViewDefaultAnnotationViewReuseIdentifier {
            return MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
        }
        preconditionFailure("MapKit: no view class registered for the identifier \(identifier)")
    }

    open func selectAnnotation(_ annotation: any MKAnnotation, animated: Bool) {
        // As on iOS, an annotation that isn't on the map can't be selected.
        guard annotations.contains(where: { $0 === annotation }) else { return }
        if _selected.contains(where: { $0 === annotation }) { return }
        for other in _selected { deselectAnnotation(other, animated: animated) }
        _selected = [annotation]
        // A selected annotation gets a view even off screen, as on iOS.
        let view = _views[ObjectIdentifier(annotation)] ?? _makeView(for: annotation)
        guard let view else { return }
        view.setSelected(true, animated: animated)
        _positionAnnotationViews()
        if view.canShowCallout, (annotation.title ?? nil) != nil { _showCallout(for: view) }
        delegate?.mapView(self, didSelect: view)
        delegate?.mapView(self, didSelect: annotation)
    }

    open func deselectAnnotation(_ annotation: (any MKAnnotation)?, animated: Bool) {
        guard let annotation, _selected.contains(where: { $0 === annotation }) else { return }
        _selected.removeAll { $0 === annotation }
        _hideCallout()
        if let view = _views[ObjectIdentifier(annotation)] {
            view.setSelected(false, animated: animated)
            delegate?.mapView(self, didDeselect: view)
        }
        delegate?.mapView(self, didDeselect: annotation)
        _updateAnnotationViews()
    }

    /// Makes views for annotations that came on screen and recycles those of annotations that left it.
    func _updateAnnotationViews() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let margin = max(bounds.width, bounds.height) / 4
        let area = bounds.insetBy(dx: -margin, dy: -margin)
        var added: [MKAnnotationView] = []
        for annotation in annotations {
            let key = ObjectIdentifier(annotation)
            let onScreen = area.contains(_viewPoint(MKMapPoint(annotation.coordinate)))
            let selected = _selected.contains { $0 === annotation }
            if onScreen || selected {
                if _views[key] == nil, let view = _makeView(for: annotation) { added.append(view) }
            } else if let view = _views.removeValue(forKey: key) {
                _recycle(view)
            }
        }
        _positionAnnotationViews()
        if !added.isEmpty { delegate?.mapView(self, didAdd: added) }
    }

    private func _makeView(for annotation: any MKAnnotation) -> MKAnnotationView? {
        let view: MKAnnotationView?
        if let fromDelegate = delegate?.mapView(self, viewFor: annotation) {
            view = fromDelegate
        } else if annotation is MKUserLocation {
            view = MKUserLocationView(annotation: annotation, reuseIdentifier: nil)
        } else if let type = _registered[MKMapViewDefaultAnnotationViewReuseIdentifier] {
            view = dequeueReusableAnnotationView(withIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
                ?? type.init(_annotation: annotation, reuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        } else {
            view = dequeueReusableAnnotationView(withIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        }
        guard let view else { return nil }
        if view.annotation == nil || !(view.annotation! === annotation) { view.annotation = annotation }
        view._mapView = self
        view.prepareForDisplay()
        _views[ObjectIdentifier(annotation)] = view
        _annotationContainer.addSubview(view)
        return view
    }

    private func _recycle(_ view: MKAnnotationView) {
        view.removeFromSuperview()
        if view.isSelected { view.setSelected(false, animated: false) }
        view._mapView = nil
        if let id = view.reuseIdentifier { _reusable[id, default: []].append(view) }
    }

    func _positionAnnotationViews() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let area = bounds.insetBy(dx: -max(bounds.width, bounds.height) / 2, dy: -max(bounds.width, bounds.height) / 2)
        var leftScreen = false
        for (_, view) in _views {
            guard let annotation = view.annotation else { continue }
            let p = _viewPoint(MKMapPoint(annotation.coordinate))
            view.center = CGPoint(x: p.x + view.centerOffset.x, y: p.y + view.centerOffset.y)
            if !area.contains(p), !view.isSelected { leftScreen = true }
        }
        if let callout = _callout, let view = callout._annotationView { callout._position(above: view) }
        _orderAnnotationViews()
        _resolveCollisions()
        // Views far off screen go back to the pool; ones coming on screen are made.
        if leftScreen || _views.count < annotations.count { _updateAnnotationViewsIfIdle() }
    }

    private var _updatingViews = false
    private func _updateAnnotationViewsIfIdle() {
        guard !_updatingViews else { return }
        _updatingViews = true
        _updateAnnotationViews()
        _updatingViews = false
    }

    /// Stacks the views by z-priority (the selected one by its selected z-priority), then by latitude, south on top.
    func _orderAnnotationViews() {
        let views = _annotationContainer.subviews.compactMap { $0 as? MKAnnotationView }
        let sorted = views.sorted { a, b in
            let za = a.isSelected ? a.selectedZPriority : a.zPriority, zb = b.isSelected ? b.selectedZPriority : b.zPriority
            if za != zb { return za < zb }
            return a.center.y < b.center.y
        }
        guard sorted.map(ObjectIdentifier.init) != views.map(ObjectIdentifier.init) else { return }
        for v in sorted { _annotationContainer.bringSubviewToFront(v) }
        if let callout = _callout { _annotationContainer.bringSubviewToFront(callout) }
    }

    /// Hides views that overlap one of higher display priority, unless they're required or selected.
    func _resolveCollisions() {
        let views = _annotationContainer.subviews.compactMap { $0 as? MKAnnotationView }
        let ranked = views.sorted { a, b in
            if a.isSelected != b.isSelected { return a.isSelected }
            return a.displayPriority > b.displayPriority
        }
        var shown: [MKAnnotationView] = []
        for view in ranked {
            let collides = view.displayPriority < .required && !view.isSelected && view.collisionMode != .none
                && shown.contains { other in other.collisionMode != .none && _overlap(view, other) }
            view._collisionHidden = collides
            if !collides { shown.append(view) }
        }
    }

    private func _overlap(_ a: MKAnnotationView, _ b: MKAnnotationView) -> Bool {
        if a.collisionMode == .circle || b.collisionMode == .circle {
            let ra = min(a.frame.width, a.frame.height) / 2, rb = min(b.frame.width, b.frame.height) / 2
            let dx = a.frame.midX - b.frame.midX, dy = a.frame.midY - b.frame.midY
            return (dx * dx + dy * dy).squareRoot() < ra + rb
        }
        return a.frame.intersects(b.frame)
    }

    // MARK: Callouts

    private func _showCallout(for view: MKAnnotationView) {
        _hideCallout()
        let callout = _MKCalloutView(annotationView: view)
        callout._accessoryTapped = { [weak self, weak view] control in
            guard let self, let view else { return }
            self.delegate?.mapView(self, annotationView: view, calloutAccessoryControlTapped: control)
        }
        _annotationContainer.addSubview(callout)
        callout._position(above: view)
        _callout = callout
    }

    private func _hideCallout() {
        _callout?.removeFromSuperview()
        _callout = nil
    }

    // MARK: User location

    /// The annotation for the user's location; its `location` is nil until the provider sends one.
    public let userLocation = MKUserLocation()

    open var showsUserLocation = false {
        didSet {
            guard showsUserLocation != oldValue else { return }
            if showsUserLocation { _startLocating() } else { _stopLocating() }
        }
    }

    open var isUserLocationVisible: Bool {
        guard showsUserLocation, let location = userLocation.location else { return false }
        return visibleMapRect.contains(MKMapPoint(location.coordinate))
    }

    private var _userLocationShown: Bool { showsUserLocation && userLocation.location != nil }

    open var userTrackingMode: MKUserTrackingMode {
        get { _trackingMode }
        set { setUserTrackingMode(newValue, animated: false) }
    }
    private var _trackingMode: MKUserTrackingMode = .none

    /// Following turns `showsUserLocation` on and centers the map on each new location.
    open func setUserTrackingMode(_ mode: MKUserTrackingMode, animated: Bool) {
        guard mode != _trackingMode else { return }
        _trackingMode = mode
        if mode != .none { showsUserLocation = true }
        _notifyControls()
        delegate?.mapView(self, didChange: mode, animated: animated)
        if mode != .none, let location = userLocation.location { setCenter(location.coordinate, animated: animated) }
    }

    /// Location updates stop while the map is off screen (out of a window) and resume when it's back, as on iOS.
    open override func didMoveToWindow() {
        super.didMoveToWindow()
        guard showsUserLocation else { return }
        if window == nil { _pauseLocating() } else if !userLocation._updating { _startLocating() }
    }

    isolated deinit {
        if userLocation._updating { _locationProvider?.stopUpdatingLocation(for: self) }
    }

    /// The provider updates were started with, so they're stopped there even if the static changes.
    private weak var _locationProvider: (any MKUserLocationProvider)?

    private func _pauseLocating() {
        guard userLocation._updating else { return }
        _locationProvider?.stopUpdatingLocation(for: self)
        _locationProvider = nil
        userLocation._updating = false
        delegate?.mapViewDidStopLocatingUser(self)
    }

    private func _startLocating() {
        guard let provider = MKMapView.userLocationProvider ?? LocationManagerUserLocationProvider.ifAuthorized() else { return }
        _locationProvider = provider
        userLocation._updating = true
        delegate?.mapViewWillStartLocatingUser(self)
        provider.startUpdatingLocation(for: self) { [weak self] location in self?.updateUserLocation(location) }
    }

    private func _stopLocating() {
        let had = _userLocationShown
        _pauseLocating()
        if had, let view = _views.removeValue(forKey: ObjectIdentifier(userLocation)) {
            if _selected.contains(where: { $0 === userLocation }) { deselectAnnotation(userLocation, animated: false) }
            view.removeFromSuperview()
        }
    }

    /// Android addition: takes a new user location, as `userLocationProvider` does. Call it yourself to drive the
    /// map without a provider; it's ignored while `showsUserLocation` is off.
    open func updateUserLocation(_ location: CLLocation) {
        guard showsUserLocation else { return }
        userLocation._location = location
        delegate?.mapView(self, didUpdate: userLocation)
        if _trackingMode != .none { setCenter(location.coordinate, animated: window != nil) }
        _updateAnnotationViews()
    }

    // MARK: Overlays

    open var overlays: [any MKOverlay] { _overlays.map(\.overlay) }

    open func overlays(in level: MKOverlayLevel) -> [any MKOverlay] { _overlays.filter { $0.level == level }.map(\.overlay) }

    open func addOverlay(_ overlay: any MKOverlay) { addOverlay(overlay, level: .aboveLabels) }

    open func addOverlay(_ overlay: any MKOverlay, level: MKOverlayLevel) { addOverlays([overlay], level: level) }

    open func addOverlays(_ overlays: [any MKOverlay]) { addOverlays(overlays, level: .aboveLabels) }

    open func addOverlays(_ overlays: [any MKOverlay], level: MKOverlayLevel) {
        var renderers: [MKOverlayRenderer] = []
        for overlay in overlays where !_overlays.contains(where: { $0.overlay === overlay }) {
            _overlays.append((overlay, level))
            if overlay is MKTileOverlay && overlay.canReplaceMapContent { _resetTiles(); continue }
            if let renderer = _makeRenderer(overlay) { renderers.append(renderer) }
        }
        _overlayView.setNeedsDisplay()
        if !renderers.isEmpty { delegate?.mapView(self, didAdd: renderers) }
    }

    open func insertOverlay(_ overlay: any MKOverlay, at index: Int) {
        insertOverlay(overlay, at: index, level: .aboveLabels)
    }

    open func insertOverlay(_ overlay: any MKOverlay, at index: Int, level: MKOverlayLevel) {
        guard !_overlays.contains(where: { $0.overlay === overlay }) else { return }
        _overlays.insert((overlay, level), at: min(max(index, 0), _overlays.count))
        if overlay is MKTileOverlay && overlay.canReplaceMapContent { _resetTiles() } else if let r = _makeRenderer(overlay) {
            delegate?.mapView(self, didAdd: [r])
        }
        _overlayView.setNeedsDisplay()
    }

    /// Adds the overlay just above `sibling`, at its level.
    open func insertOverlay(_ overlay: any MKOverlay, above sibling: any MKOverlay) {
        guard let index = _overlays.firstIndex(where: { $0.overlay === sibling }) else { return addOverlay(overlay) }
        insertOverlay(overlay, at: index + 1, level: _overlays[index].level)
    }

    /// Adds the overlay just below `sibling`, at its level.
    open func insertOverlay(_ overlay: any MKOverlay, below sibling: any MKOverlay) {
        guard let index = _overlays.firstIndex(where: { $0.overlay === sibling }) else { return addOverlay(overlay) }
        insertOverlay(overlay, at: index, level: _overlays[index].level)
    }

    /// Swaps two overlays' places in the drawing order.
    open func exchangeOverlay(_ overlay1: any MKOverlay, with overlay2: any MKOverlay) {
        guard let first = _overlays.firstIndex(where: { $0.overlay === overlay1 }),
              let second = _overlays.firstIndex(where: { $0.overlay === overlay2 }) else { return }
        exchangeOverlay(at: first, withOverlayAt: second)
    }

    /// Swaps the overlays at two indexes of `overlays`; each takes the other's level.
    open func exchangeOverlay(at index1: Int, withOverlayAt index2: Int) {
        guard _overlays.indices.contains(index1), _overlays.indices.contains(index2), index1 != index2 else { return }
        let first = _overlays[index1], second = _overlays[index2]
        _overlays[index1] = (second.overlay, first.level)
        _overlays[index2] = (first.overlay, second.level)
        _overlayView.setNeedsDisplay()
    }

    open func removeOverlay(_ overlay: any MKOverlay) { removeOverlays([overlay]) }

    open func removeOverlays(_ overlays: [any MKOverlay]) {
        for overlay in overlays {
            let replacedTiles = overlay is MKTileOverlay && overlay.canReplaceMapContent
            _overlays.removeAll { $0.overlay === overlay }
            _renderers[ObjectIdentifier(overlay)] = nil
            if replacedTiles { _resetTiles() }
        }
        _overlayView.setNeedsDisplay()
    }

    /// The overlay's renderer while it's on the map.
    open func renderer(for overlay: any MKOverlay) -> MKOverlayRenderer? { _renderers[ObjectIdentifier(overlay)] }

    private func _makeRenderer(_ overlay: any MKOverlay) -> MKOverlayRenderer? {
        let renderer = delegate?.mapView(self, rendererFor: overlay) ?? MKOverlayRenderer(overlay: overlay)
        renderer._host = _overlayView
        _renderers[ObjectIdentifier(overlay)] = renderer
        return renderer
    }

    /// Draws the overlays' renderers, in order, over the tiles.
    fileprivate func _drawOverlays(in ctx: CGContext) {
        let visible = visibleMapRect
        let zoomScale = CGFloat(1 / _safeScale)
        for level in [MKOverlayLevel.aboveRoads, .aboveLabels] {
            for (overlay, l) in _overlays where l == level {
                guard let renderer = _renderers[ObjectIdentifier(overlay)] else { continue }
                let box = overlay.boundingMapRect
                // Each copy of the world the view shows.
                for shift in [-_mkWorldSide, 0, _mkWorldSide] {
                    let rect = visible.offsetBy(dx: -shift, dy: 0)
                    guard overlay.intersects(rect), renderer.canDraw(rect, zoomScale: zoomScale) else { continue }
                    let origin = _viewPoint(MKMapPoint(x: box.minX + shift, y: box.minY), near: false)
                    ctx.saveGState()
                    ctx.translateBy(x: origin.x, y: origin.y)
                    ctx.scaleBy(x: zoomScale, y: zoomScale)
                    renderer.draw(rect.intersection(box), zoomScale: zoomScale, in: ctx)
                    ctx.restoreGState()
                }
            }
        }
    }

    // MARK: Tiles

    /// The tiles drawn under everything: the last tile overlay that replaces map content, else `tileSource`.
    var _baseTileSource: any MKTileSource {
        for (overlay, _) in _overlays.reversed() {
            if let tiles = overlay as? MKTileOverlay, tiles.canReplaceMapContent { return tiles }
        }
        return tileSource
    }

    private func _resetTiles() {
        for (_, layer) in _tileLayers { layer.removeFromSuperlayer() }
        _tileLayers = [:]
        _loadingTiles = []
        _tileGeneration += 1
        _updateAttribution()
        _updateTiles()
    }

    private func _updateAttribution() {
        let text = _baseTileSource.attribution
        _attributionLabel.text = text.map { " \($0) " }
        _attributionLabel.isHidden = text == nil
        setNeedsLayout()
    }

    /// The zoom level whose tiles are drawn now.
    var _tileZoom: Int { _MKTiles.zoom(mapPointsPerPoint: _safeScale, source: _baseTileSource) }

    /// Lays out a layer per visible tile, filling each from the cache (or a cached tile from a lower zoom, scaled)
    /// and loading the rest.
    func _updateTiles() {
        guard bounds.width > 0, bounds.height > 0, _scale > 0 else { return }
        let source = _baseTileSource
        let zoom = _tileZoom
        let visible = visibleMapRect
        let scale = window?.screen.scale ?? traitCollection.displayScale
        var wanted = Set<_MKTileKey>()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let wasLoading = !_loadingTiles.isEmpty
        if !wasLoading { (_roundLoaded, _roundFailed) = (0, 0) }
        _layingOutTiles = true
        for (column, row) in _MKTiles.tiles(covering: visible, zoom: zoom) {
            let key = _MKTileKey(column: column, row: row, zoom: zoom)
            wanted.insert(key)
            let tileRect = _MKTiles.mapRect(column: column, row: row, zoom: zoom)
            let origin = _viewPoint(tileRect.origin, near: false)
            let frame = CGRect(x: origin.x, y: origin.y, width: CGFloat(tileRect.width / _scale), height: CGFloat(tileRect.height / _scale))
            if let layer = _tileLayers[key] {
                layer.frame = frame
                continue
            }
            let layer = CALayer()
            layer.frame = frame
            layer.contentsGravity = .resize
            _tileLayers[key] = layer
            _tileView.layer.addSublayer(layer)
            let path = _MKTiles.path(column: column, row: row, zoom: zoom, scale: scale)
            if let image = source.cachedTileImage(at: path) {
                layer.contents = image
            } else {
                if let (image, part) = _MKTiles.fallback(for: path, source: source) {
                    layer.contents = image
                    layer.contentsRect = part
                }
                _load(key, path, from: source)
            }
        }
        for (key, layer) in _tileLayers where !wanted.contains(key) {
            layer.removeFromSuperlayer()
            _tileLayers[key] = nil
        }
        _layingOutTiles = false
        CATransaction.commit()
        // Tiles that answered at once still make a round, which starts before it finishes or fails.
        if !_roundStarted, !_loadingTiles.isEmpty || _roundLoaded + _roundFailed > 0 {
            _roundStarted = true
            delegate?.mapViewWillStartLoadingMap(self)
        }
        if _loadingTiles.isEmpty, _roundLoaded + _roundFailed > 0 { _endTileRound() }
    }

    private func _load(_ key: _MKTileKey, _ path: MKTileOverlayPath, from source: any MKTileSource) {
        guard !_loadingTiles.contains(key) else { return }
        _loadingTiles.insert(key)
        let generation = _tileGeneration
        let map = _MKWeak(self)
        // A source that answers at once (a cached tile) is answered here; a later answer comes on the main queue.
        let sync = _MKSynchronousAnswer()
        source.loadTileImage(at: path) { image in
            guard !sync.take(image) else { return }
            let tile = _MKSendable(image)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { map.value?._tileLoaded(key, tile.value, generation: generation) }
            }
        }
        if let answer = sync.close() { _tileLoaded(key, answer, generation: generation) }
    }

    private func _tileLoaded(_ key: _MKTileKey, _ image: CGImage?, generation: Int) {
        guard generation == _tileGeneration, _loadingTiles.remove(key) != nil else { return }
        if let image, let layer = _tileLayers[key] {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = image
            layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            CATransaction.commit()
        }
        if image == nil { _roundFailed += 1 } else { _roundLoaded += 1 }
        if _loadingTiles.isEmpty, !_layingOutTiles { _endTileRound() }
    }

    /// Every tile asked for has been answered.
    private func _endTileRound() {
        // Reset before telling the delegate, which may move the map and so start (and count) a round of its own.
        let (loaded, failed) = (_roundLoaded, _roundFailed)
        (_roundLoaded, _roundFailed, _roundStarted) = (0, 0, false)
        // A source answers nil both for a tile it doesn't have and for one it couldn't load: a round in which no
        // tile came is a failure (no network, a server that refuses), one with some missing isn't fully rendered.
        if loaded == 0, failed > 0 {
            delegate?.mapViewDidFailLoadingMap(self, withError: MKError(.serverFailure))
            delegate?.mapViewDidFinishRenderingMap(self, fullyRendered: false)
        } else {
            delegate?.mapViewDidFinishLoadingMap(self)
            delegate?.mapViewDidFinishRenderingMap(self, fullyRendered: failed == 0)
        }
    }

    /// Android addition: whether tiles are still loading.
    open var isLoadingTiles: Bool { !_loadingTiles.isEmpty }

    /// The visible tile layers' frames by tile, for tests.
    var _tileFrames: [_MKTileKey: CGRect] { _tileLayers.mapValues(\.frame) }
    var _tileContents: [_MKTileKey: Any?] { _tileLayers.mapValues(\.contents) }
}

/// Catches an answer a callback gives before the call that takes it returns.
final class _MKSynchronousAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var open = true
    private var answer: CGImage??

    /// Keeps the answer and returns true while the call is still running; false after.
    func take(_ image: CGImage?) -> Bool {
        lock.withLock {
            guard open else { return false }
            answer = .some(image)
            return true
        }
    }

    /// Ends the call: the answer if one came during it.
    func close() -> CGImage?? {
        lock.withLock {
            open = false
            return answer
        }
    }
}

/// A weak reference to hand across threads; only read on the thread that owns the object.
final class _MKWeak<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

/// A value (a tile image) handed to the main thread; nothing changes it after.
struct _MKSendable<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

struct _MKTileKey: Hashable, Sendable {
    var column: Int
    var row: Int
    var zoom: Int
}

extension MKAnnotationView {
    /// Hidden by the map because a view of higher display priority overlaps it; kept apart from `isHidden`,
    /// which is the app's.
    var _collisionHidden: Bool {
        get { layer.opacity == 0 && _collisionAlpha != nil }
        set {
            if newValue, _collisionAlpha == nil {
                _collisionAlpha = layer.opacity
                layer.opacity = 0
            } else if !newValue, let alpha = _collisionAlpha {
                layer.opacity = alpha
                _collisionAlpha = nil
            }
        }
    }
}

/// Draws the map's overlays.
@MainActor final class _MKOverlayDrawingView: UIView {
    weak var _mapView: MKMapView?

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        _mapView?._drawOverlays(in: ctx)
    }
}

/// The bubble over a selected annotation that can show a callout: its title and subtitle, between the left and
/// right accessory views, with the detail accessory under them.
@MainActor final class _MKCalloutView: UIView {
    weak var _annotationView: MKAnnotationView?
    var _accessoryTapped: ((UIControl) -> Void)?
    private let _title = UILabel()
    private let _subtitle = UILabel()

    init(annotationView: MKAnnotationView) {
        _annotationView = annotationView
        super.init(frame: .zero)
        backgroundColor = .systemBackground
        layer.cornerRadius = 10
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
        _title.font = .systemFont(ofSize: 16, weight: .semibold)
        _title.textColor = .label
        _subtitle.font = .systemFont(ofSize: 13)
        _subtitle.textColor = .secondaryLabel
        _title.text = annotationView.annotation?.title ?? nil
        _subtitle.text = annotationView.annotation?.subtitle ?? nil
        addSubview(_title)
        addSubview(_subtitle)
        for case let accessory? in [annotationView.leftCalloutAccessoryView, annotationView.rightCalloutAccessoryView,
                                    annotationView.detailCalloutAccessoryView] {
            addSubview(accessory)
            if let control = accessory as? UIControl {
                control.addAction(UIAction { [weak self, weak control] _ in
                    guard let control else { return }
                    MainActor.assumeIsolated { self?._accessoryTapped?(control) }
                }, for: .touchUpInside)
            }
        }
        _layout()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func _layout() {
        guard let view = _annotationView else { return }
        let pad: CGFloat = 10
        let left = view.leftCalloutAccessoryView, right = view.rightCalloutAccessoryView, detail = view.detailCalloutAccessoryView
        let leftSize = left.map { $0.bounds.size == .zero ? $0.sizeThatFits(CGSize(width: 44, height: 44)) : $0.bounds.size } ?? .zero
        let rightSize = right.map { $0.bounds.size == .zero ? $0.sizeThatFits(CGSize(width: 44, height: 44)) : $0.bounds.size } ?? .zero
        let titleSize = _title.sizeThatFits(CGSize(width: 220, height: 40))
        let subtitleSize = (_subtitle.text?.isEmpty ?? true) ? .zero : _subtitle.sizeThatFits(CGSize(width: 220, height: 40))
        let detailSize = detail.map { $0.bounds.size == .zero ? $0.systemLayoutSizeFitting(CGSize(width: 220, height: 200)) : $0.bounds.size } ?? .zero
        let textWidth = min(max(titleSize.width, subtitleSize.width, detailSize.width), 220)
        let textHeight = titleSize.height + subtitleSize.height
        let rowHeight = max(textHeight, leftSize.height, rightSize.height)
        var x = pad
        if let left {
            left.frame = CGRect(x: x, y: pad + (rowHeight - leftSize.height) / 2, width: leftSize.width, height: leftSize.height)
            x += leftSize.width + 8
        }
        _title.frame = CGRect(x: x, y: pad + (rowHeight - textHeight) / 2, width: textWidth, height: titleSize.height)
        _subtitle.frame = CGRect(x: x, y: _title.frame.maxY, width: textWidth, height: subtitleSize.height)
        x += textWidth
        if let right {
            x += 8
            right.frame = CGRect(x: x, y: pad + (rowHeight - rightSize.height) / 2, width: rightSize.width, height: rightSize.height)
            x += rightSize.width
        }
        var height = pad + rowHeight + pad
        if let detail {
            detail.frame = CGRect(x: pad, y: height - pad / 2, width: max(detailSize.width, x - pad), height: detailSize.height)
            height = detail.frame.maxY + pad
        }
        bounds.size = CGSize(width: x + pad, height: height)
    }

    func _position(above view: MKAnnotationView) {
        center = CGPoint(x: view.frame.midX + view.calloutOffset.x,
                         y: view.frame.minY - bounds.height / 2 - 6 + view.calloutOffset.y)
    }
}
