import Foundation
import MapKit

// Code written the way iOS apps write it, which has to compile unchanged against this MapKit, with a plain (not
// @testable) import. Most of it only has to compile; SourceCompatibilityTests runs a little of it. (No `import
// Testing` here: with it, the compiler looks for Swift Testing's CoreGraphics overlay, which Linux lacks.)

// Apps outside this package write `@retroactive` here; inside it, Swift 6 rejects the attribute.
extension MKMapPoint: Equatable {
    public static func == (lhs: MKMapPoint, rhs: MKMapPoint) -> Bool { lhs.x == rhs.x && lhs.y == rhs.y }
}

extension CLLocationCoordinate2D: Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}

final class Pin: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    var title: String?
    init(_ coordinate: CLLocationCoordinate2D, title: String? = nil) {
        self.coordinate = coordinate
        self.title = title
    }
}

/// An annotation that declares neither title nor subtitle.
final class BarePin: NSObject, MKAnnotation {
    var coordinate = CLLocationCoordinate2D(latitude: 1, longitude: 1)
}

protocol LabeledAnnotation: MKAnnotation {
    var label: String { get }
}

/// A round view drawn by the app, raised while selected.
final class RingAnnotationView: MKAnnotationView {
    static let identifier = "ring"
    private var lastAnnotationChange = Date.distantPast

    override var annotation: MKAnnotation? {
        didSet { lastAnnotationChange = Date() }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        bounds.size = CGSize(width: 24, height: 24)
        collisionMode = .circle
        displayPriority = .defaultLow
        zPriority = MKAnnotationViewZPriority(rawValue: 5)
        centerOffset.y = -12
    }

    required init?(coder aDecoder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        backgroundColor = nil
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        zPriority = selected ? .max : .defaultUnselected
        super.setSelected(selected, animated: animated)
    }
}

final class GenericMarkerView<Content: UIView>: MKAnnotationView {
    var content: Content?
    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
    }
    required init?(coder: NSCoder) { nil }
}

final class TintedMarker: MKMarkerAnnotationView {
    override func prepareForDisplay() {
        super.prepareForDisplay()
        markerTintColor = .systemPurple
        glyphText = "1"
        glyphTintColor = .white
        displayPriority = .required
        animatesWhenAdded = false
    }
}

final class StubUserLocation: MKUserLocation {
    let fixed: CLLocationCoordinate2D
    init(_ fixed: CLLocationCoordinate2D) {
        self.fixed = fixed
        super.init()
    }
    override var coordinate: CLLocationCoordinate2D { fixed }
    override var location: CLLocation? { CLLocation(latitude: fixed.latitude, longitude: fixed.longitude) }
}

final class SamplePlacemark: CLPlacemark {
    override var locality: String? { "Town" }
    override var isoCountryCode: String? { "ZZ" }
    override var name: String? { "Somewhere" }
}

/// Keeps every handler it's given instead of rendering.
final class HeldSnapshotter: MKMapSnapshotter {
    private(set) var heldHandlers: [(MKMapSnapshotter.Snapshot?, Error?) -> Void] = []
    override func start(completionHandler: @escaping (MKMapSnapshotter.Snapshot?, Error?) -> Void) {
        heldHandlers.append(completionHandler)
    }
}

final class FixedSnapshot: MKMapSnapshotter.Snapshot {
    override var image: UIImage { UIImage() }
    override func point(for coordinate: CLLocationCoordinate2D) -> CGPoint { CGPoint(x: 5, y: 6) }
}

extension MKMapSnapshotter {
    func renderedPicture() async throws -> UIImage {
        try await start().image
    }

    func originPoint(on queue: DispatchQueue, report: @escaping @Sendable (CGPoint?) -> Void) {
        start(with: queue) { snapshot, _ in
            report(snapshot.map { $0.point(for: CLLocationCoordinate2D()) })
        }
    }
}

extension MKMapView {
    func zoomLevel() -> Double? {
        guard bounds.width > 0 else { return nil }
        return log2(360 * Double(bounds.width) / 256 / region.span.longitudeDelta)
    }

    func fit(_ coordinates: [CLLocationCoordinate2D], padding: UIEdgeInsets, animated: Bool) {
        let rect = coordinates.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize())) }
        setVisibleMapRect(rect, edgePadding: padding, animated: animated)
    }
}

extension MKCoordinateRegion {
    var upperRightCorner: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: center.latitude + span.latitudeDelta / 2, longitude: center.longitude + span.longitudeDelta / 2)
    }
}

@MainActor final class MapScreen: UIViewController, MKMapViewDelegate {
    let mapView = MKMapView(frame: .zero)
    private(set) var outlineShape: MKPolygon?
    var compass: MKCompassButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        mapView.delegate = self
        mapView.mapType = .mutedStandard
        mapView.pointOfInterestFilter = MKPointOfInterestFilter(including: [.landmark, .cafe])
        mapView.showsCompass = false
        mapView.showsScale = false
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.register(RingAnnotationView.self, forAnnotationViewWithReuseIdentifier: RingAnnotationView.identifier)
        mapView.register(GenericMarkerView<UILabel>.self, forAnnotationViewWithReuseIdentifier: "generic")
        mapView.register(TintedMarker.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        let compass = MKCompassButton(mapView: mapView)
        compass.compassVisibility = .adaptive
        self.compass = compass
        view.addSubview(mapView)
    }

    /// Outlines the rect's four corners, replacing the outline drawn before.
    func traceOutline(of rect: MKMapRect) {
        let corners = [MKMapPoint(x: rect.minX, y: rect.minY), MKMapPoint(x: rect.maxX, y: rect.minY),
                       MKMapPoint(x: rect.maxX, y: rect.maxY), MKMapPoint(x: rect.minX, y: rect.maxY)]
        var path = corners.map(\.coordinate)
        let shape = MKPolygon(coordinates: &path, count: path.count)
        let previous = outlineShape
        outlineShape = shape
        mapView.addOverlay(shape, level: .aboveRoads)
        previous.map(mapView.removeOverlay)
    }

    func recenter(on coordinate: CLLocationCoordinate2D) {
        let camera = MKMapCamera(lookingAtCenter: coordinate, fromDistance: mapView.camera.centerCoordinateDistance,
                                 pitch: 0, heading: mapView.camera.heading)
        guard CLLocationCoordinate2DIsValid(camera.centerCoordinate) else { return }
        mapView.setCamera(camera, animated: true)
        switch mapView.userTrackingMode {
        case .none, .follow, .followWithHeading: break
        @unknown default: break
        }
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if annotation is MKUserLocation { return nil }
        if annotation is BarePin {
            return mapView.dequeueReusableAnnotationView(withIdentifier: "generic", for: annotation)
        }
        let view = mapView.dequeueReusableAnnotationView(withIdentifier: RingAnnotationView.identifier, for: annotation)
        view.displayPriority = .required
        return view
    }

    func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) {
        for view in views where view.annotation is MKUserLocation { view.zPriority = .max }
    }

    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {}
    func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {}
    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {}
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {}
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {}
    func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {}
    func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {}

    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        let renderer = MKPolygonRenderer(overlay: overlay)
        renderer.strokeColor = .red
        renderer.lineWidth = 2
        renderer.fillColor = UIColor.red.withAlphaComponent(0.1)
        return renderer
    }
}

/// A place's map item from its location and name, with no address, as apps open a place in maps.
func mapItem(at location: CLLocation, named name: String?) -> MKMapItem {
    MKMapItem(placemark: MKPlacemark(location: location, name: name, postalAddress: nil))
}

/// Reads the address of a map item's placemark in a file that imports only MapKit.
func cityOf(_ item: MKMapItem) -> String? {
    guard let city = item.placemark.postalAddress?.city, !city.isEmpty else { return nil }
    return city
}

func openDirections(to coordinate: CLLocationCoordinate2D, name: String?) {
    let placemark = MKPlacemark(coordinate: coordinate, addressDictionary: ["City": "Somewhere"])
    let mapItem = MKMapItem(placemark: placemark)
    mapItem.name = name
    var launchOptions: [String: Any]?
    launchOptions = [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]
    mapItem.openInMaps(launchOptions: launchOptions)
}

func snapshotOptions(at coordinate: CLLocationCoordinate2D, edge: CLLocationDistance, size: CGSize) -> MKMapSnapshotter.Options {
    let options = MKMapSnapshotter.Options()
    options.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: edge, longitudinalMeters: edge)
    options.size = size
    options.mapType = .standard
    options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
    return options
}

// Not on the main actor: iOS apps may use the map view here in Swift 5, as MapKit's isolation is pre-concurrency.
func centre(_ mapView: MKMapView, on coordinate: CLLocationCoordinate2D, pin: Pin) {
    mapView.setRegion(MKCoordinateRegion(center: coordinate, latitudinalMeters: 500, longitudinalMeters: 500), animated: false)
    mapView.addAnnotation(pin)
    mapView.showsUserLocation = false
}
