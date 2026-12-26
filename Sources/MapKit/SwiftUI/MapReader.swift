// MapReader and MapProxy, the map's view modifiers (style, controls, camera changes), and the map control views.
import SwiftUI

/// Gives its content a proxy for converting between the coordinates of the `Map` inside it and points on screen.
public struct MapReader<Content: View>: View {
    let content: (MapProxy) -> Content
    @State private var storage = _MapReaderStorage()

    public init(@ViewBuilder content: @escaping (MapProxy) -> Content) { self.content = content }

    public var body: some View {
        content(MapProxy(storage: storage)).environment(\._mapReader, storage)
    }
}

/// The map a reader's proxy converts with: the `Map` inside the reader that was shown last.
final class _MapReaderStorage: @unchecked Sendable {
    weak var mapView: MKMapView?
}

/// Converts between a `Map`'s coordinates and points, and makes cameras that frame places, for a `MapReader`'s
/// content. Before the map is on screen, conversions return nil.
public struct MapProxy {
    let storage: _MapReaderStorage

    /// The point for a coordinate in `space`: the map's own coordinates (`.local`) or the window's (`.global`).
    /// Named spaces aren't resolved: they return nil.
    public func convert(_ coordinate: CLLocationCoordinate2D, to space: some CoordinateSpaceProtocol) -> CGPoint? {
        let space = space.coordinateSpace
        // The map is read on the main thread only: elsewhere there's nothing to convert with.
        guard _onMainActor else { return nil }
        return MainActor.assumeIsolated {
            guard let mapView = storage.mapView, mapView.bounds.width > 0, CLLocationCoordinate2DIsValid(coordinate) else { return nil }
            let local = mapView.convert(coordinate, toPointTo: mapView)
            switch space {
            case .local: return local
            case .global: return mapView.window.map { mapView.convert(local, to: $0) }
            case .named: return nil
            }
        }
    }

    /// The coordinate at a point in `space`.
    public func convert(_ point: CGPoint, from space: some CoordinateSpaceProtocol) -> CLLocationCoordinate2D? {
        let space = space.coordinateSpace
        // The map is read on the main thread only: elsewhere there's nothing to convert with.
        guard _onMainActor else { return nil }
        return MainActor.assumeIsolated {
            guard let mapView = storage.mapView, mapView.bounds.width > 0 else { return nil }
            switch space {
            case .local: return mapView.convert(point, toCoordinateFrom: mapView)
            case .global: return mapView.window.map { mapView.convert(point, toCoordinateFrom: $0) }
            case .named: return nil
            }
        }
    }

    /// A camera that shows the whole region in the map.
    public func camera(framing region: MKCoordinateRegion) -> MapCamera { camera(framing: MKMapRect(region: region)) }

    /// A camera that shows the whole rect in the map.
    public func camera(framing rect: MKMapRect) -> MapCamera {
        // Off the main thread the map isn't read, and the camera frames the rect as it is.
        guard _onMainActor else { return MapCamera(framing: rect) }
        return MainActor.assumeIsolated {
            MapCamera(framing: storage.mapView?.mapRectThatFits(rect) ?? rect)
        }
    }

    /// A camera that shows a map item's place, about a kilometer across.
    public func camera(framing item: MKMapItem, allowPitch: Bool = true) -> MapCamera {
        camera(framing: MKCoordinateRegion(center: item.placemark.coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000))
    }
}

/// Whether the main actor is running the caller: it runs on the main queue, which in tests isn't always the main
/// thread.
private var _onMainActor: Bool { Thread.isMainThread || DispatchQueue.getSpecific(key: _mainQueueKey) == true }

nonisolated(unsafe) private let _mainQueueKey: DispatchSpecificKey<Bool> = {
    let key = DispatchSpecificKey<Bool>()
    DispatchQueue.main.setSpecific(key: key, value: true)
    return key
}()

// MARK: Modifiers

/// An `onMapCameraChange` action.
struct _MapCameraChangeHandler {
    let frequency: MapCameraUpdateFrequency
    let action: (MapCameraUpdateContext) -> Void
}

/// The control views a `mapControls` closure lists.
struct _MapControlSet {
    let types: Set<ObjectIdentifier>
    func contains(_ type: Any.Type) -> Bool { types.contains(ObjectIdentifier(type)) }
}

private struct _MapStyleKey: EnvironmentKey { static let defaultValue = MapStyle.standard }
private struct _MapCameraChangeKey: EnvironmentKey { static let defaultValue: [_MapCameraChangeHandler] = [] }
private struct _MapControlsKey: EnvironmentKey { static let defaultValue: _MapControlSet? = nil }
private struct _MapControlVisibilityKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private struct _MapReaderKey: EnvironmentKey { static let defaultValue: _MapReaderStorage? = nil }
private struct _MapFeatureSelectionKey: EnvironmentKey { static let defaultValue: ((MapFeature) -> Bool)? = nil }

extension EnvironmentValues {
    var _mapStyle: MapStyle {
        get { self[_MapStyleKey.self] }
        set { self[_MapStyleKey.self] = newValue }
    }

    var _mapCameraChangeHandlers: [_MapCameraChangeHandler] {
        get { self[_MapCameraChangeKey.self] }
        set { self[_MapCameraChangeKey.self] = newValue }
    }

    var _mapControls: _MapControlSet? {
        get { self[_MapControlsKey.self] }
        set { self[_MapControlsKey.self] = newValue }
    }

    var _mapControlVisibility: Visibility {
        get { self[_MapControlVisibilityKey.self] }
        set { self[_MapControlVisibilityKey.self] = newValue }
    }

    var _mapReader: _MapReaderStorage? {
        get { self[_MapReaderKey.self] }
        set { self[_MapReaderKey.self] = newValue }
    }

    var _mapFeatureSelectionDisabled: ((MapFeature) -> Bool)? {
        get { self[_MapFeatureSelectionKey.self] }
        set { self[_MapFeatureSelectionKey.self] = newValue }
    }
}

extension View {
    /// How the maps inside look.
    public func mapStyle(_ value: MapStyle) -> some View { environment(\._mapStyle, value) }

    /// Runs `action` when the camera of the maps inside changes: when each change ends, or all the while it moves.
    public func onMapCameraChange(frequency: MapCameraUpdateFrequency = .onEnd, _ action: @escaping (MapCameraUpdateContext) -> Void) -> some View {
        transformEnvironment(\._mapCameraChangeHandlers) { $0.append(_MapCameraChangeHandler(frequency: frequency, action: action)) }
    }

    public func onMapCameraChange(frequency: MapCameraUpdateFrequency = .onEnd, _ action: @escaping () -> Void) -> some View {
        onMapCameraChange(frequency: frequency) { (_: MapCameraUpdateContext) in action() }
    }

    /// The controls the maps inside show: `MapCompass` and `MapScaleView` are shown by the map view; other controls
    /// aren't drawn on AndroidKit. An empty closure shows none.
    public func mapControls(@ViewBuilder _ content: () -> some View) -> some View {
        environment(\._mapControls, _MapControlSet(types: _mapControlTypes(in: content())))
    }

    /// Whether the maps inside show their controls.
    public func mapControlVisibility(_ visibility: Visibility) -> some View { environment(\._mapControlVisibility, visibility) }

    /// Which map features the user can't select. AndroidKit's maps have no selectable features, so this is kept.
    public func mapFeatureSelectionDisabled(_ selectionDisabled: @escaping (MapFeature) -> Bool) -> some View {
        environment(\._mapFeatureSelectionDisabled, selectionDisabled)
    }

    /// Content for a selected map feature. AndroidKit's maps have no selectable features, so it's never shown.
    public func mapFeatureSelectionContent(@MapContentBuilder content: @escaping (MapFeature) -> some MapContent) -> some View { self }

    /// Ties map controls outside a map to it. Kept: AndroidKit draws the map's own controls only.
    public func mapScope(_ scope: Namespace.ID) -> some View { self }
}

/// The types of the control views in `content`, found by looking through its stored values.
func _mapControlTypes(in content: Any) -> Set<ObjectIdentifier> {
    let controls: [Any.Type] = [MapCompass.self, MapScaleView.self, MapUserLocationButton.self, MapPitchToggle.self]
    var found = Set<ObjectIdentifier>()
    func visit(_ value: Any, depth: Int) {
        let type = Swift.type(of: value)
        if controls.contains(where: { $0 == type }) { found.insert(ObjectIdentifier(type)); return }
        guard depth < 12 else { return }
        for child in Mirror(reflecting: value).children { visit(child.value, depth: depth + 1) }
    }
    visit(content, depth: 0)
    return found
}

// MARK: Controls

/// The map's compass, for `mapControls`. AndroidKit's map doesn't rotate, so it shows north up.
public struct MapCompass: View {
    public init(scope: Namespace.ID? = nil) {}
    public var body: some View { EmptyView() }
}

/// The map's scale, for `mapControls`.
public struct MapScaleView: View {
    @_disfavoredOverload public init(anchorEdge: HorizontalEdge = .leading, scope: Namespace.ID? = nil) {}
    public init(alignment: HorizontalAlignment = .leading, scope: Namespace.ID? = nil) {}
    public var body: some View { EmptyView() }
}

/// A button that centers the map on the user, for `mapControls`. AndroidKit doesn't draw it.
public struct MapUserLocationButton: View {
    public init(scope: Namespace.ID? = nil) {}
    public var body: some View { EmptyView() }
}

/// A button that tilts the map, for `mapControls`. AndroidKit's map doesn't tilt, so it isn't drawn.
public struct MapPitchToggle: View {
    public init(scope: Namespace.ID? = nil) {}
    public var body: some View { EmptyView() }
}
