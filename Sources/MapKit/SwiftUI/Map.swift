// SwiftUI's `Map`: an MKMapView in SwiftUI, with its content as annotations and overlays, and its camera position
// in a binding.
import SwiftUI

/// A map, with SwiftUI content on it.
///
///     Map(position: $position) {
///         ForEach(places) { place in
///             Annotation(coordinate: place.coordinate, anchor: .bottom) { Pin(place) } label: { EmptyView() }
///         }
///         UserAnnotation()
///     }
///     .mapStyle(.standard(emphasis: .muted))
///     .onMapCameraChange { context in visibleRect = context.rect }
///
/// AndroidKit shows it with an `MKMapView`; annotations' views are SwiftUI views hosted in annotation views.
public struct Map<Content: View>: View {
    let position: Binding<MapCameraPosition>?
    let initialPosition: MapCameraPosition
    let bounds: MapCameraBounds?
    let interactionModes: MapInteractionModes
    let selection: _MapSelection?
    let content: any MapContent
    let showsUserLocation: Bool
    @State private var ownedPosition: MapCameraPosition

    init(position: Binding<MapCameraPosition>?, initialPosition: MapCameraPosition = .automatic, bounds: MapCameraBounds?,
         interactionModes: MapInteractionModes, selection: _MapSelection?, content: any MapContent, showsUserLocation: Bool = false) {
        self.position = position
        self.initialPosition = initialPosition
        self.bounds = bounds
        self.interactionModes = interactionModes
        self.selection = selection
        self.content = content
        self.showsUserLocation = showsUserLocation
        _ownedPosition = State(wrappedValue: initialPosition)
    }

    public var body: some View {
        _MapViewRepresentable(
            position: position ?? $ownedPosition,
            bounds: bounds,
            interactionModes: interactionModes,
            selection: selection,
            elements: _mapElements(of: content),
            showsUserLocation: showsUserLocation)
    }
}

/// The type of a `Map`'s content: map content and a selection type.
public struct MapContentView<SelectionValue: Hashable, Content: MapContent>: View {
    public typealias Body = Never
    public var body: Never { fatalError("MapContentView is shown by its Map") }
}

extension Map {
    public init(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil)
    where Content == MapContentView<Never, EmptyMapContent> {
        self.init(position: nil, bounds: bounds, interactionModes: interactionModes, selection: nil, content: EmptyMapContent())
    }

    public init<C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil,
                               @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(position: nil, bounds: bounds, interactionModes: interactionModes, selection: nil, content: content())
    }

    public init(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all,
                scope: Namespace.ID? = nil) where Content == MapContentView<Never, EmptyMapContent> {
        self.init(position: nil, initialPosition: initialPosition, bounds: bounds, interactionModes: interactionModes, selection: nil,
                  content: EmptyMapContent())
    }

    public init<C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all,
                               scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(position: nil, initialPosition: initialPosition, bounds: bounds, interactionModes: interactionModes, selection: nil,
                  content: content())
    }

    public init(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all,
                scope: Namespace.ID? = nil) where Content == MapContentView<Never, EmptyMapContent> {
        self.init(position: position, bounds: bounds, interactionModes: interactionModes, selection: nil, content: EmptyMapContent())
    }

    public init<C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all,
                               scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(position: position, bounds: bounds, interactionModes: interactionModes, selection: nil, content: content())
    }

    /// A map whose `selection` is set to the tag of the annotation or marker the user taps, and nil when they tap
    /// the map elsewhere.
    @_disfavoredOverload
    public init<SelectedValue: Hashable, C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all,
                                                       selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil,
                                                       @MapContentBuilder content: () -> C) where Content == MapContentView<SelectedValue, C> {
        self.init(position: nil, bounds: bounds, interactionModes: interactionModes, selection: _MapSelection(selection), content: content())
    }

    @_disfavoredOverload
    public init<SelectedValue: Hashable, C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil,
                                                       interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>,
                                                       scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C)
    where Content == MapContentView<SelectedValue, C> {
        self.init(position: nil, initialPosition: initialPosition, bounds: bounds, interactionModes: interactionModes,
                  selection: _MapSelection(selection), content: content())
    }

    @_disfavoredOverload
    public init<SelectedValue: Hashable, C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil,
                                                       interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>,
                                                       scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C)
    where Content == MapContentView<SelectedValue, C> {
        self.init(position: position, bounds: bounds, interactionModes: interactionModes, selection: _MapSelection(selection), content: content())
    }
}

/// A selection binding with its value type erased.
struct _MapSelection {
    let get: () -> AnyHashable?
    let set: (AnyHashable?) -> Void

    init<Value: Hashable>(_ binding: Binding<Value?>) {
        get = { binding.wrappedValue.map(AnyHashable.init) }
        set = { binding.wrappedValue = $0?.base as? Value }
    }
}

// MARK: Deprecated initializers

/// The type of a deprecated `Map`'s content.
public struct _DefaultMapContent: View {
    public typealias Body = Never
    public var body: Never { fatalError("_DefaultMapContent is shown by its Map") }
}

/// The type of a deprecated `Map`'s content, with annotation items.
public struct _DefaultAnnotatedMapContent<Items: RandomAccessCollection>: View where Items.Element: Identifiable {
    public typealias Body = Never
    public var body: Never { fatalError("_DefaultAnnotatedMapContent is shown by its Map") }
}

/// An annotation of the deprecated `Map(coordinateRegion:annotationItems:annotationContent:)`.
public protocol MapAnnotationProtocol {
    var _annotationData: _MapAnnotationData { get }
}

/// What a deprecated annotation shows.
public struct _MapAnnotationData {
    let make: @MainActor (_MapResolveContext) -> _MapElement
}

/// A SwiftUI view at a coordinate, for the deprecated `Map` initializers; prefer `Annotation`.
public struct MapAnnotation<Content: View>: MapAnnotationProtocol {
    let coordinate: CLLocationCoordinate2D
    let anchorPoint: CGPoint
    let content: Content

    public init(coordinate: CLLocationCoordinate2D, anchorPoint: CGPoint = CGPoint(x: 0.5, y: 0.5), @ViewBuilder content: () -> Content) {
        self.coordinate = coordinate
        self.anchorPoint = anchorPoint
        self.content = content()
    }

    public var _annotationData: _MapAnnotationData {
        let coordinate = coordinate, anchor = UnitPoint(x: anchorPoint.x, y: anchorPoint.y), content = content
        return _MapAnnotationData { $0.element(.annotation(coordinate: coordinate, anchor: anchor, content: AnyView(content), title: nil)) }
    }
}

/// A balloon marker, for the deprecated `Map` initializers; prefer `Marker`.
public struct MapMarker: MapAnnotationProtocol {
    let coordinate: CLLocationCoordinate2D
    let tint: Color?

    public init(coordinate: CLLocationCoordinate2D, tint: Color? = nil) {
        self.coordinate = coordinate
        self.tint = tint
    }

    public var _annotationData: _MapAnnotationData {
        let coordinate = coordinate, tint = tint
        return _MapAnnotationData { context in
            var element = context.element(.marker(coordinate: coordinate, title: nil, systemImage: nil, image: nil, monogram: nil))
            element.style.tint = tint.map(UIColor.init)
            return element
        }
    }
}

/// A pin, for the deprecated `Map` initializers; AndroidKit draws it as a marker.
public struct MapPin: MapAnnotationProtocol {
    let marker: MapMarker
    public init(coordinate: CLLocationCoordinate2D, tint: Color? = nil) { marker = MapMarker(coordinate: coordinate, tint: tint) }
    public var _annotationData: _MapAnnotationData { marker._annotationData }
}

/// The annotations of a deprecated `Map`, as map content.
struct _AnnotationItemsContent<Items: RandomAccessCollection, Annotation: MapAnnotationProtocol>: MapContent, _PrimitiveMapContent
where Items.Element: Identifiable {
    let items: Items
    let annotation: (Items.Element) -> Annotation
    typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        for item in items { elements.append(annotation(item)._annotationData.make(context.child(AnyHashable(item.id)))) }
    }
}

extension MapCameraPosition {
    /// A binding to a region, as a binding to a position: the user moving the map sets the region.
    @MainActor static func binding(region: Binding<MKCoordinateRegion>) -> Binding<MapCameraPosition> {
        Binding(get: { .region(region.wrappedValue) }, set: { position in
            if let new = position.region ?? position.userRegion { region.wrappedValue = new }
        })
    }

    /// A binding to a map rect, as a binding to a position: the user moving the map sets the rect.
    @MainActor static func binding(mapRect: Binding<MKMapRect>) -> Binding<MapCameraPosition> {
        Binding(get: { .rect(mapRect.wrappedValue) }, set: { position in
            if let rect = position.rect { mapRect.wrappedValue = rect } else if let region = position.userRegion {
                mapRect.wrappedValue = MKMapRect(region: region)
            }
        })
    }
}

extension Map {
    /// A map of a region, which the user moving the map changes. Deprecated on iOS: use `Map(position:)`.
    public init(coordinateRegion: Binding<MKCoordinateRegion>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false,
                userTrackingMode: Binding<MapUserTrackingMode>? = nil) where Content == _DefaultMapContent {
        self.init(position: MapCameraPosition.binding(region: coordinateRegion), bounds: nil, interactionModes: interactionModes, selection: nil,
                  content: EmptyMapContent(), showsUserLocation: showsUserLocation)
    }

    public init(mapRect: Binding<MKMapRect>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false,
                userTrackingMode: Binding<MapUserTrackingMode>? = nil) where Content == _DefaultMapContent {
        self.init(position: MapCameraPosition.binding(mapRect: mapRect), bounds: nil, interactionModes: interactionModes, selection: nil,
                  content: EmptyMapContent(), showsUserLocation: showsUserLocation)
    }

    public init<Items, Annotation>(coordinateRegion: Binding<MKCoordinateRegion>, interactionModes: MapInteractionModes = .all,
                                   showsUserLocation: Bool = false, userTrackingMode: Binding<MapUserTrackingMode>? = nil, annotationItems: Items,
                                   annotationContent: @escaping (Items.Element) -> Annotation)
    where Content == _DefaultAnnotatedMapContent<Items>, Items: RandomAccessCollection, Annotation: MapAnnotationProtocol, Items.Element: Identifiable {
        self.init(position: MapCameraPosition.binding(region: coordinateRegion), bounds: nil, interactionModes: interactionModes, selection: nil,
                  content: _AnnotationItemsContent(items: annotationItems, annotation: annotationContent), showsUserLocation: showsUserLocation)
    }

    public init<Items, Annotation>(mapRect: Binding<MKMapRect>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false,
                                   userTrackingMode: Binding<MapUserTrackingMode>? = nil, annotationItems: Items,
                                   annotationContent: @escaping (Items.Element) -> Annotation)
    where Content == _DefaultAnnotatedMapContent<Items>, Items: RandomAccessCollection, Annotation: MapAnnotationProtocol, Items.Element: Identifiable {
        self.init(position: MapCameraPosition.binding(mapRect: mapRect), bounds: nil, interactionModes: interactionModes, selection: nil,
                  content: _AnnotationItemsContent(items: annotationItems, annotation: annotationContent), showsUserLocation: showsUserLocation)
    }
}
