// The MKMapView behind SwiftUI's `Map`: it applies the camera position, keeps the annotations and overlays in
// step with the content, hosts annotations' SwiftUI views, and reports camera changes.
import SwiftUI

struct _MapViewRepresentable: UIViewRepresentable {
    let position: Binding<MapCameraPosition>
    let bounds: MapCameraBounds?
    let interactionModes: MapInteractionModes
    let selection: _MapSelection?
    let elements: [_MapElement]
    let showsUserLocation: Bool

    func makeCoordinator() -> _MapCoordinator { _MapCoordinator() }

    func makeUIView(context: Context) -> _SwiftUIMapView {
        let view = _SwiftUIMapView(frame: .zero)
        view.delegate = context.coordinator
        view._coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: _SwiftUIMapView, context: Context) {
        context.coordinator.update(view, with: self, environment: context.environment)
    }

    static func dismantleUIView(_ view: _SwiftUIMapView, coordinator: _MapCoordinator) {
        view.showsUserLocation = false
        coordinator.readers.forEach { $0.mapView = nil }
        coordinator.dismantle(view)
    }
}

/// The map view of a SwiftUI `Map`: it reports camera changes that come from laying out, too.
final class _SwiftUIMapView: MKMapView {
    weak var _coordinator: _MapCoordinator?

    override func layoutSubviews() {
        super.layoutSubviews()
        _coordinator?.mapDidLayOut(self)
    }
}

/// The MKAnnotation of an annotation, a marker or an overlay from the content.
final class _MapContentAnnotation: NSObject, MKAnnotation {
    var element: _MapElement
    /// The SwiftUI view an `Annotation` shows, once it's made.
    var hostedView: _MapHostingAnnotationView?

    init(_ element: _MapElement) { self.element = element }

    var coordinate: CLLocationCoordinate2D { element.coordinate ?? kCLLocationCoordinate2DInvalid }

    var title: String? {
        switch element.kind {
        case .annotation(_, _, _, let title): return title
        case .marker(_, let title, _, _, _): return title
        default: return nil
        }
    }
}

/// An annotation view showing a SwiftUI view, with the view's anchor at the coordinate.
final class _MapHostingAnnotationView: MKAnnotationView {
    let controller: _MapAnnotationHostingController
    var anchor: UnitPoint = .center

    init(annotation: (any MKAnnotation)?, content: AnyView) {
        controller = _MapAnnotationHostingController(rootView: content)
        super.init(annotation: annotation, reuseIdentifier: nil)
        controller.safeAreaRegions = []
        controller.view.backgroundColor = .clear
        backgroundColor = .clear
        addSubview(controller.view)
        // As on iOS, SwiftUI annotations don't hide each other when they overlap.
        displayPriority = .required
        collisionMode = .none
        controller.sizeDidChange = { [weak self] in self?.resize() }
        resize()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    required convenience init(_annotation annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        self.init(annotation: annotation, content: AnyView(EmptyView()))
    }

    func setContent(_ content: AnyView, anchor: UnitPoint) {
        controller.rootView = content
        self.anchor = anchor
        resize()
    }

    /// Sizes the view to its content's ideal size, and offsets it so the anchor is at the coordinate.
    func resize() {
        let size = controller.sizeThatFits(in: .zero)
        if bounds.size != size { bounds = CGRect(origin: .zero, size: size) }
        controller.view.frame = bounds
        controller.view.setNeedsLayout()
        let offset = CGPoint(x: (0.5 - anchor.x) * size.width, y: (0.5 - anchor.y) * size.height)
        if centerOffset != offset { centerOffset = offset }
    }

    /// Touches that miss the content's views go to the map, as on iOS.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self || hit === controller.view ? nil : hit
    }
}

/// A hosting controller that tells its annotation view when its content's size changes.
final class _MapAnnotationHostingController: UIHostingController<AnyView> {
    var sizeDidChange: (() -> Void)?

    override init(rootView: AnyView) {
        super.init(rootView: rootView)
        sizingOptions = [.preferredContentSize]
    }

    @MainActor required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var preferredContentSize: CGSize {
        didSet { if preferredContentSize != oldValue { sizeDidChange?() } }
    }
}

/// Keeps a map view in step with its `Map`.
@MainActor final class _MapCoordinator: NSObject, MKMapViewDelegate {
    private var representable: _MapViewRepresentable?
    private var environment = EnvironmentValues()
    private var annotations: [[AnyHashable]: _MapContentAnnotation] = [:]
    private var overlays: [[AnyHashable]: (overlay: any MKOverlay, element: _MapElement)] = [:]
    private var overlayStyles: [ObjectIdentifier: _MapElement.Style] = [:]
    private var userElement: _MapElement?
    private var userView: _MapHostingAnnotationView?
    private var lastApplied: MapCameraPosition?
    private var applying = false
    private var lastReported: (end: MKMapRect?, continuous: MKMapRect?) = (nil, nil)
    /// The map readers whose proxies convert with this map.
    var readers: [_MapReaderStorage] = []

    func update(_ mapView: _SwiftUIMapView, with representable: _MapViewRepresentable, environment: EnvironmentValues) {
        self.representable = representable
        self.environment = environment
        if let reader = environment._mapReader, !readers.contains(where: { $0 === reader }) { readers.append(reader) }
        for reader in readers { reader.mapView = mapView }

        let style = environment._mapStyle
        mapView.mapType = style.mapType
        mapView.pointOfInterestFilter = style.pointsOfInterest.filter
        mapView.showsPointsOfInterest = style.pointsOfInterest.filter != .excludingAll
        mapView.showsTraffic = style.showsTraffic
        mapView.isScrollEnabled = representable.interactionModes.contains(.pan)
        mapView.isZoomEnabled = representable.interactionModes.contains(.zoom)
        mapView.isRotateEnabled = representable.interactionModes.contains(.rotate)
        mapView.isPitchEnabled = representable.interactionModes.contains(.pitch)
        if let controls = environment._mapControls {
            mapView.showsCompass = controls.contains(MapCompass.self)
            mapView.showsScale = controls.contains(MapScaleView.self)
        }
        if environment._mapControlVisibility == .hidden {
            mapView.showsCompass = false
            mapView.showsScale = false
        }

        let contentChanged = updateContent(mapView, representable.elements)

        let position = representable.position.wrappedValue
        if position != lastApplied {
            lastApplied = position
            apply(position, to: mapView)
        } else if contentChanged, case .automatic = position.storage {
            // As on iOS, an automatic position keeps framing the content until the user moves the map.
            apply(position, to: mapView)
        }
        updateSelection(mapView)
    }

    // MARK: Content

    /// Takes the content off a map that's going away, breaking the cycles between annotations and their views.
    func dismantle(_ mapView: MKMapView) {
        mapView.removeAnnotations(Array(annotations.values))
        for annotation in annotations.values {
            annotation.hostedView?.annotation = nil
            annotation.hostedView = nil
        }
        annotations = [:]
        userView = nil
    }

    /// Brings the map's annotations and overlays in step with the content; returns whether any were added, removed
    /// or moved.
    @discardableResult
    private func updateContent(_ mapView: MKMapView, _ elements: [_MapElement]) -> Bool {
        var changed = false
        var seen = Set<[AnyHashable]>()
        var added: [any MKAnnotation] = []
        var user: _MapElement?
        var seenOverlays = Set<[AnyHashable]>()
        for element in elements {
            switch element.kind {
            case .user:
                user = element
            case .circle, .polyline, .polygon:
                guard seenOverlays.insert(element.id).inserted else { continue }
                if updateOverlay(element, in: mapView) { changed = true }
            case .annotation, .marker:
                guard seen.insert(element.id).inserted else { continue }
                if let existing = annotations[element.id] {
                    let moved = existing.coordinate.latitude != element.coordinate?.latitude || existing.coordinate.longitude != element.coordinate?.longitude
                    existing.element = element
                    if case .annotation(_, let anchor, let content, _) = element.kind, let view = existing.hostedView {
                        view.setContent(hostedContent(content), anchor: anchor)
                    } else if case .marker = element.kind, let view = mapView.view(for: existing) as? MKMarkerAnnotationView {
                        configure(view, for: existing)
                    }
                    if moved { changed = true; mapView._updateAnnotationViews() }
                } else {
                    let annotation = _MapContentAnnotation(element)
                    annotations[element.id] = annotation
                    added.append(annotation)
                }
            }
        }
        let removed = annotations.filter { !seen.contains($0.key) }
        for (id, _) in removed { annotations[id] = nil }
        if !removed.isEmpty {
            mapView.removeAnnotations(removed.map(\.value))
            // The annotation and its hosted view hold each other: break the cycle so both, and the view's
            // hosting controller, go.
            for annotation in removed.values {
                annotation.hostedView?.annotation = nil
                annotation.hostedView = nil
            }
        }
        if !added.isEmpty { mapView.addAnnotations(added) }
        changed = changed || !removed.isEmpty || !added.isEmpty
        for (id, entry) in overlays where !seenOverlays.contains(id) {
            changed = true
            mapView.removeOverlay(entry.overlay)
            overlayStyles[ObjectIdentifier(entry.overlay)] = nil
            overlays[id] = nil
        }

        userElement = user
        mapView.showsUserLocation = user != nil || representable?.showsUserLocation == true || lastApplied?.followsUserLocation == true
        if let user, case .user(let anchor, let content) = user.kind, let content {
            let view = mapView.userLocation
            let location = UserLocation(location: view.location, heading: nil)
            userView?.setContent(hostedContent(content(location)), anchor: anchor)
        }
        return changed
    }

    /// The content with the map's environment, so it sees the same values as the views around the map.
    private func hostedContent(_ content: AnyView) -> AnyView { AnyView(content.environment(\.self, environment)) }

    /// Adds or restyles an overlay; returns whether its shape is new.
    private func updateOverlay(_ element: _MapElement, in mapView: MKMapView) -> Bool {
        if let existing = overlays[element.id], _sameGeometry(existing.element.kind, element.kind) {
            overlays[element.id]?.element = element
            overlayStyles[ObjectIdentifier(existing.overlay)] = element.style
            if let renderer = mapView.renderer(for: existing.overlay) as? MKOverlayPathRenderer { style(renderer, element.style, element.kind) }
            return false
        }
        if let existing = overlays[element.id] {
            mapView.removeOverlay(existing.overlay)
            overlayStyles[ObjectIdentifier(existing.overlay)] = nil
        }
        let overlay: any MKOverlay
        switch element.kind {
        case .circle(let center, let radius): overlay = MKCircle(center: center, radius: radius)
        case .polyline(var points): overlay = MKPolyline(points: &points, count: points.count)
        case .polygon(var points): overlay = MKPolygon(points: &points, count: points.count)
        default: return false
        }
        overlays[element.id] = (overlay, element)
        overlayStyles[ObjectIdentifier(overlay)] = element.style
        mapView.addOverlay(overlay, level: element.style.level)
        return true
    }

    private func style(_ renderer: MKOverlayPathRenderer, _ style: _MapElement.Style, _ kind: _MapElement.Kind) {
        let isLine: Bool
        if case .polyline = kind { isLine = true } else { isLine = false }
        // As on iOS, a shape with no style is filled with the tint (blue by default); a line is stroked with it.
        let tint = style.tint ?? .systemBlue
        renderer.fillColor = isLine ? nil : (style.fill ?? (style.stroke == nil ? tint : nil))
        renderer.strokeColor = style.stroke ?? (isLine ? (style.fill ?? tint) : nil)
        renderer.lineWidth = style.lineWidth ?? (renderer.strokeColor == nil ? 0 : 1)
    }

    // MARK: Camera position

    private func apply(_ position: MapCameraPosition, to mapView: MKMapView) {
        applying = true
        defer { applying = false }
        if mapView.userTrackingMode != .none, !position.followsUserLocation { mapView.setUserTrackingMode(.none, animated: false) }
        switch position.storage {
        case .automatic:
            let rect = contentRect()
            if rect.isNull { return }
            if rect.width == 0, rect.height == 0 {
                mapView.setCenter(MKMapPoint(x: rect.midX, y: rect.midY).coordinate, animated: false)
            } else {
                mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 40, left: 30, bottom: 40, right: 30), animated: false)
            }
        case .region(let region): mapView.setRegion(region, animated: false)
        case .rect(let rect): mapView.setVisibleMapRect(rect, animated: false)
        case .camera(let camera): mapView.setCamera(camera.mkCamera, animated: false)
        case .item(let item, _):
            mapView.setRegion(MKCoordinateRegion(center: item.placemark.coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000), animated: false)
        case .userLocation(_, let fallback):
            mapView.showsUserLocation = true
            if let location = mapView.userLocation.location {
                mapView.setCenter(location.coordinate, animated: false)
            } else {
                applying = false
                apply(fallback.position, to: mapView)
                applying = true
            }
            mapView.setUserTrackingMode(.follow, animated: false)
        case .user:
            break
        }
        // Bounds limit the zoom.
        if let bounds = representable?.bounds {
            let distance = mapView.camera.centerCoordinateDistance
            if let minimum = bounds.minimumDistance, distance < minimum {
                let camera = mapView.camera
                camera.centerCoordinateDistance = minimum
                mapView.setCamera(camera, animated: false)
            } else if let maximum = bounds.maximumDistance, distance > maximum {
                let camera = mapView.camera
                camera.centerCoordinateDistance = maximum
                mapView.setCamera(camera, animated: false)
            }
        }
    }

    /// The rect around every annotation, marker and overlay.
    private func contentRect() -> MKMapRect {
        var rect = MKMapRect.null
        for annotation in annotations.values {
            rect = rect.union(MKMapRect(origin: MKMapPoint(annotation.coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        for entry in overlays.values { rect = rect.union(entry.overlay.boundingMapRect) }
        return rect
    }

    /// Whether the user is moving the map with a gesture now, or just stopped (a pan or pinch that ends, is
    /// cancelled or fails after it began still moved the map).
    private func userIsInteracting(_ mapView: MKMapView) -> Bool {
        (mapView.gestureRecognizers ?? []).contains { [.began, .changed, .ended, .cancelled, .failed].contains($0.state) }
    }

    /// Sets the position binding to where the user moved the map.
    private func userMoved(_ mapView: MKMapView) {
        guard let representable else { return }
        let position = MapCameraPosition.positionedByUser(MapCamera(mapView.camera), region: mapView.region)
        lastApplied = position
        representable.position.wrappedValue = position
        // A binding that turns positions into something else (the deprecated region binding) reads back changed.
        lastApplied = representable.position.wrappedValue
    }

    // MARK: Camera changes

    func mapDidLayOut(_ mapView: MKMapView) {
        guard mapView.bounds.width > 0, mapView.bounds.height > 0 else { return }
        report(mapView, ended: true)
    }

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) { report(mapView, ended: false) }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        if !applying, userIsInteracting(mapView) { userMoved(mapView) }
        report(mapView, ended: true)
    }

    func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
        // The user moving the map stops it following them.
        if mode == .none, !applying, lastApplied?.followsUserLocation == true { userMoved(mapView) }
    }

    /// Calls the `onMapCameraChange` actions that want this change, once per visible rect.
    private func report(_ mapView: MKMapView, ended: Bool) {
        let rect = mapView.visibleMapRect
        let handlers = environment._mapCameraChangeHandlers
        let continuous = rect != lastReported.continuous
        let end = ended && rect != lastReported.end
        guard continuous || end else { return }
        lastReported.continuous = rect
        if ended { lastReported.end = rect }
        guard !handlers.isEmpty else { return }
        let context = MapCameraUpdateContext(camera: MapCamera(mapView.camera), region: mapView.region, rect: rect)
        for handler in handlers where (handler.frequency.continuous && continuous) || (!handler.frequency.continuous && end) {
            handler.action(context)
        }
    }

    // MARK: Annotation views

    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        if annotation is MKUserLocation {
            // Located only to follow the user, with no UserAnnotation: nothing is drawn.
            guard let user = userElement else { return _MapHostingAnnotationView(annotation: annotation, content: AnyView(EmptyView())) }
            guard case .user(let anchor, let content) = user.kind, let content else { return nil }
            let location = UserLocation(location: mapView.userLocation.location, heading: nil)
            let view = userView ?? _MapHostingAnnotationView(annotation: annotation, content: AnyView(EmptyView()))
            userView = view
            view.setContent(hostedContent(content(location)), anchor: anchor)
            return view
        }
        guard let annotation = annotation as? _MapContentAnnotation else { return nil }
        switch annotation.element.kind {
        case .annotation(_, let anchor, let content, _):
            let view = annotation.hostedView ?? _MapHostingAnnotationView(annotation: annotation, content: AnyView(EmptyView()))
            annotation.hostedView = view
            view.setContent(hostedContent(content), anchor: anchor)
            return view
        case .marker:
            let identifier = "AndroidKit.SwiftUIMarker"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            view.annotation = annotation
            configure(view, for: annotation)
            return view
        default:
            return nil
        }
    }

    private func configure(_ view: MKMarkerAnnotationView, for annotation: _MapContentAnnotation) {
        guard case .marker(_, _, let systemImage, let image, let monogram) = annotation.element.kind else { return }
        view.markerTintColor = annotation.element.style.tint ?? annotation.element.style.fill
        view.glyphText = monogram
        view.glyphImage = systemImage.flatMap { UIImage(systemName: $0) } ?? image.flatMap { UIImage(named: $0) }
        view.titleVisibility = annotation.element.style.titleVisibility == .hidden ? .hidden : .adaptive
    }

    func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
        if let user = userElement, case .user(let anchor, let content) = user.kind, let content, let userView {
            userView.setContent(hostedContent(content(UserLocation(location: userLocation.location, heading: nil))), anchor: anchor)
        }
        // Following the user: the first location replaces the fallback.
        if lastApplied?.followsUserLocation == true, mapView.userTrackingMode == .none, let location = userLocation.location {
            applying = true
            mapView.setCenter(location.coordinate, animated: false)
            mapView.setUserTrackingMode(.follow, animated: false)
            applying = false
        }
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        let style = overlayStyles[ObjectIdentifier(overlay)] ?? _MapElement.Style()
        let renderer: MKOverlayPathRenderer
        let kind: _MapElement.Kind
        switch overlay {
        case let circle as MKCircle: renderer = MKCircleRenderer(circle: circle); kind = .circle(center: circle.coordinate, radius: circle.radius)
        case let line as MKPolyline: renderer = MKPolylineRenderer(polyline: line); kind = .polyline([])
        case let polygon as MKPolygon: renderer = MKPolygonRenderer(polygon: polygon); kind = .polygon([])
        default: return MKOverlayRenderer(overlay: overlay)
        }
        self.style(renderer, style, kind)
        return renderer
    }

    // MARK: Selection

    private var selecting = false

    private func updateSelection(_ mapView: MKMapView) {
        guard let selection = representable?.selection else { return }
        let wanted = selection.get()
        let current = (mapView.selectedAnnotations.first as? _MapContentAnnotation)?.element.tag
        guard wanted != current else { return }
        selecting = true
        defer { selecting = false }
        if let wanted, let annotation = annotations.values.first(where: { $0.element.tag == wanted }) {
            mapView.selectAnnotation(annotation, animated: false)
        } else {
            for annotation in mapView.selectedAnnotations { mapView.deselectAnnotation(annotation, animated: false) }
        }
    }

    func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation) {
        guard !selecting else { return }
        // Without a selection binding, or a tag, content can't be selected, as on iOS.
        guard let selection = representable?.selection, let tag = (annotation as? _MapContentAnnotation)?.element.tag else {
            selecting = true
            mapView.deselectAnnotation(annotation, animated: false)
            selecting = false
            return
        }
        if selection.get() != tag { selection.set(tag) }
    }

    func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation) {
        guard !selecting, let selection = representable?.selection, mapView.selectedAnnotations.isEmpty else { return }
        if selection.get() != nil { selection.set(nil) }
    }
}

/// Whether two overlays have the same shape and place.
private func _sameGeometry(_ a: _MapElement.Kind, _ b: _MapElement.Kind) -> Bool {
    switch (a, b) {
    case (.circle(let c1, let r1), .circle(let c2, let r2)): return c1.latitude == c2.latitude && c1.longitude == c2.longitude && r1 == r2
    case (.polyline(let p1), .polyline(let p2)), (.polygon(let p1), .polygon(let p2)):
        return p1.count == p2.count && zip(p1, p2).allSatisfy { $0.x == $1.x && $0.y == $1.y }
    default: return false
    }
}
