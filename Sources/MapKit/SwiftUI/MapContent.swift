// Map content for SwiftUI's `Map`: annotations, markers, the user's location and overlays, built with
// `MapContentBuilder`. `Map` turns the content into MKMapView annotations and overlays.
import SwiftUI

/// Something shown on a `Map`: an annotation, a marker, the user's location, an overlay, or content made of those.
///
/// Write your own as a struct whose `body` is other map content. AndroidKit's own kinds have a `body` of type
/// `Never` and are turned into the map view's annotations and overlays.
@MainActor @preconcurrency
public protocol MapContent {
    associatedtype Body: MapContent
    @MapContentBuilder @MainActor @preconcurrency var body: Self.Body { get }
}

extension Never: MapContent {}

extension MapContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) is primitive map content and has no body") }
}

/// Map content that turns itself into map elements, rather than having a body.
@MainActor protocol _PrimitiveMapContent {
    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext)
}

/// No content.
public struct EmptyMapContent: MapContent, _PrimitiveMapContent {
    public init() {}
    public typealias Body = Never
    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {}
}

/// Several pieces of content, as a builder makes from several statements.
public struct TupleMapContent<T>: MapContent, _PrimitiveMapContent {
    public var value: T
    let children: [any MapContent]

    public init(_ value: T) {
        self.value = value
        children = Mirror(reflecting: value).children.compactMap { $0.value as? any MapContent }
    }

    init(_ value: T, children: [any MapContent]) {
        self.value = value
        self.children = children
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        for (index, child) in children.enumerated() { _resolveMapContent(child, into: &elements, context: context.child(index)) }
    }
}

/// One of two pieces of content, as a builder makes from `if`–`else` and `switch`.
public struct _ConditionalMapContent<TrueContent: MapContent, FalseContent: MapContent>: MapContent, _PrimitiveMapContent {
    enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }

    let storage: Storage
    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        switch storage {
        case .trueContent(let content): _resolveMapContent(content, into: &elements, context: context.child("T"))
        case .falseContent(let content): _resolveMapContent(content, into: &elements, context: context.child("F"))
        }
    }
}

extension Optional: MapContent where Wrapped: MapContent {
    public typealias Body = Never
}

extension Optional: _PrimitiveMapContent where Wrapped: MapContent {
    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        if let content = self { _resolveMapContent(content, into: &elements, context: context.child("some")) }
    }
}

/// Map content whose type is hidden.
public struct AnyMapContent: MapContent, _PrimitiveMapContent {
    let base: any MapContent
    public init<Content: MapContent>(_ base: Content) { self.base = (base as? AnyMapContent)?.base ?? base }
    public typealias Body = Never
    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        _resolveMapContent(base, into: &elements, context: context.child(ObjectIdentifier(type(of: base))))
    }
}

/// Map content made from a collection, such as `ForEach`.
public protocol DynamicMapContent: MapContent {
    associatedtype Data: Collection
    var data: Self.Data { get }
}

extension ForEach: MapContent where Content: MapContent {
    public typealias Body = Never
}

extension ForEach: DynamicMapContent where Content: MapContent {}

extension ForEach: _PrimitiveMapContent where Content: MapContent {
    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        for element in data {
            _resolveMapContent(content(element), into: &elements, context: context.child(AnyHashable(_id(of: element))))
        }
    }
}

extension ForEach where Content: MapContent {
    /// Map content for each element of a collection of `Identifiable` elements.
    public init(_ data: Data, @MapContentBuilder content: @escaping (Data.Element) -> Content)
    where ID == Data.Element.ID, Data.Element: Identifiable {
        self.init(_data: data, id: { $0.id }, content: content)
    }

    /// Map content for each element, identified by the key path `id`.
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @MapContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(_data: data, id: { $0[keyPath: id] }, content: content)
    }

    /// Map content for each number in a range that doesn't change.
    public init(_ data: Range<Int>, @MapContentBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int {
        self.init(_data: data, id: { $0 }, content: content)
    }
}

/// Builds map content from the statements of a closure: `if`, `switch`, `ForEach` and `#available` all work.
@resultBuilder
public enum MapContentBuilder {
    public static func buildExpression<Content: MapContent>(_ content: Content) -> Content { content }

    public static func buildBlock() -> EmptyMapContent { EmptyMapContent() }

    public static func buildBlock<Content: MapContent>(_ content: Content) -> Content { content }

    @_disfavoredOverload
    public static func buildBlock<each Content: MapContent>(_ content: repeat each Content) -> TupleMapContent<(repeat each Content)> {
        var children: [any MapContent] = []
        repeat children.append(each content)
        return TupleMapContent((repeat each content), children: children)
    }

    public static func buildIf<Content: MapContent>(_ content: Content?) -> Content? { content }

    public static func buildOptional<Content: MapContent>(_ content: Content?) -> Content? { content }

    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(first: TrueContent) -> _ConditionalMapContent<TrueContent, FalseContent> {
        _ConditionalMapContent(storage: .trueContent(first))
    }

    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(second: FalseContent) -> _ConditionalMapContent<TrueContent, FalseContent> {
        _ConditionalMapContent(storage: .falseContent(second))
    }

    public static func buildLimitedAvailability(_ content: any MapContent) -> AnyMapContent { AnyMapContent(_erased: content) }
}

extension AnyMapContent {
    init(_erased content: any MapContent) { base = (content as? AnyMapContent)?.base ?? content }
}

// MARK: Annotations and markers

/// A SwiftUI view on the map at a coordinate, with its `anchor` point there.
public struct Annotation<Label: View, Content: View>: MapContent, _PrimitiveMapContent {
    let coordinate: CLLocationCoordinate2D
    let anchor: UnitPoint
    let content: Content
    let label: Label
    let title: Text?

    public init(coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.coordinate = coordinate
        self.anchor = anchor
        self.content = content()
        self.label = label()
        title = nil
    }

    /// `accessoryAnchor` is kept: AndroidKit shows no selection accessories.
    public init(coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, accessoryAnchor: UnitPoint,
                @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(coordinate: coordinate, anchor: anchor, content: content, label: label)
    }

    public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center,
                @ViewBuilder content: () -> Content) where Label == Text {
        self.coordinate = coordinate
        self.anchor = anchor
        self.content = content()
        label = Text(titleKey)
        title = label
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center,
                                   @ViewBuilder content: () -> Content) where Label == Text {
        self.coordinate = coordinate
        self.anchor = anchor
        self.content = content()
        label = Text(title)
        self.title = label
    }

    public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, accessoryAnchor: UnitPoint,
                @ViewBuilder content: () -> Content) where Label == Text {
        self.init(titleKey, coordinate: coordinate, anchor: anchor, content: content)
    }

    /// An annotation at a map item's place, titled with its name.
    public init(item: MKMapItem, anchor: UnitPoint = .center, accessoryAnchor: UnitPoint = .center, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(item.name ?? "", coordinate: item.placemark.coordinate, anchor: anchor, content: content)
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        elements.append(context.element(.annotation(coordinate: coordinate, anchor: anchor, content: AnyView(content), title: title?._plainString)))
    }
}

/// A balloon marker at a coordinate, with a title and a monogram or image in it.
public struct Marker<Label: View>: MapContent, _PrimitiveMapContent {
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let systemImage: String?
    let image: String?
    let monogram: String?

    /// A marker labeled with a view; AndroidKit's markers show the label's title only when it's a `Text`.
    public init(coordinate: CLLocationCoordinate2D, @ViewBuilder label: () -> Label) {
        self.coordinate = coordinate
        title = (label() as? Text)?._plainString
        systemImage = nil
        image = nil
        monogram = nil
    }

    public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D) where Label == Text {
        self.coordinate = coordinate
        title = Text(titleKey)._plainString
        systemImage = nil
        image = nil
        monogram = nil
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, coordinate: CLLocationCoordinate2D) where Label == Text {
        self.coordinate = coordinate
        self.title = String(title)
        systemImage = nil
        image = nil
        monogram = nil
    }

    public init(_ titleKey: LocalizedStringKey, monogram: Text, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Text> {
        self.coordinate = coordinate
        title = Text(titleKey)._plainString
        systemImage = nil
        image = nil
        self.monogram = monogram._plainString
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.coordinate = coordinate
        title = Text(titleKey)._plainString
        self.systemImage = systemImage
        image = nil
        monogram = nil
    }

    public init(_ titleKey: LocalizedStringKey, image: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.coordinate = coordinate
        title = Text(titleKey)._plainString
        systemImage = nil
        self.image = image
        monogram = nil
    }

    /// A marker at a map item's place, titled with its name.
    public init(item: MKMapItem) where Label == Text {
        self.init(item.name ?? "", coordinate: item.placemark.coordinate)
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        elements.append(context.element(.marker(coordinate: coordinate, title: title, systemImage: systemImage, image: image, monogram: monogram)))
    }
}

/// The user's location and heading, for a `UserAnnotation`'s content.
public struct UserLocation {
    public var location: CLLocation?
    public var heading: CLHeading?
}

/// The user's location: AndroidKit's blue dot, or your view, which follows the user.
///
/// The map shows the user's location only while its content has a `UserAnnotation`.
public struct UserAnnotation<Content: View>: MapContent, _PrimitiveMapContent {
    let anchor: UnitPoint
    let content: ((UserLocation) -> Content)?

    /// The standard dot.
    public init() where Content == DefaultUserAnnotationContent {
        anchor = .center
        content = nil
    }

    /// Nothing drawn: the location is tracked but not shown.
    @_disfavoredOverload
    public init(anchor: UnitPoint = .center) where Content == EmptyView {
        self.anchor = anchor
        content = { _ in EmptyView() }
    }

    public init(anchor: UnitPoint = .center, @ViewBuilder content: @escaping () -> Content) {
        self.anchor = anchor
        self.content = { _ in content() }
    }

    public init(anchor: UnitPoint = .center, @ViewBuilder content: @escaping (UserLocation) -> Content) {
        self.anchor = anchor
        self.content = content
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        let content = self.content
        elements.append(context.element(.user(anchor: anchor, content: content.map { content in { AnyView(content($0)) } })))
    }
}

/// The standard look of the user's location: the map view's own dot.
public struct DefaultUserAnnotationContent: View {
    public var body: some View {
        Circle().fill(Color.blue).frame(width: 16, height: 16)
    }
}

// MARK: Overlays

/// A circle on the map, as an overlay.
public struct MapCircle: MapContent, _PrimitiveMapContent {
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance

    public init(center coordinate: CLLocationCoordinate2D, radius: CLLocationDistance) {
        center = coordinate
        self.radius = radius
    }

    public init(mapRect: MKMapRect) { self.init(MKCircle(mapRect: mapRect)) }

    public init(_ circle: MKCircle) { self.init(center: circle.coordinate, radius: circle.radius) }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        elements.append(context.element(.circle(center: center, radius: radius)))
    }
}

/// A line through points on the map, as an overlay.
public struct MapPolyline: MapContent, _PrimitiveMapContent {
    /// How the line goes from point to point. AndroidKit draws both kinds straight.
    public struct ContourStyle: Sendable {
        let geodesic: Bool
        public static var straight: ContourStyle { ContourStyle(geodesic: false) }
        public static var geodesic: ContourStyle { ContourStyle(geodesic: true) }
    }

    let points: [MKMapPoint]

    public init(coordinates: [CLLocationCoordinate2D], contourStyle: ContourStyle = .straight) {
        points = coordinates.map(MKMapPoint.init)
    }

    public init(points: [MKMapPoint], contourStyle: ContourStyle = .straight) { self.points = points }

    public init(_ polyline: MKPolyline) {
        points = Array(UnsafeBufferPointer(start: polyline.points(), count: polyline.pointCount))
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        elements.append(context.element(.polyline(points)))
    }
}

/// A closed shape on the map, as an overlay.
public struct MapPolygon: MapContent, _PrimitiveMapContent {
    let points: [MKMapPoint]

    public init(coordinates: [CLLocationCoordinate2D]) { points = coordinates.map(MKMapPoint.init) }

    public init(points: [MKMapPoint]) { self.points = points }

    public init(_ polygon: MKPolygon) {
        points = Array(UnsafeBufferPointer(start: polygon.points(), count: polygon.pointCount))
    }

    public typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        elements.append(context.element(.polygon(points)))
    }
}

// MARK: Modifiers

/// Map content with a change to how it's shown or identified.
struct _ModifiedMapContent<Content: MapContent>: MapContent, _PrimitiveMapContent {
    let content: Content
    let change: (inout _MapElement) -> Void
    typealias Body = Never

    func _resolve(into elements: inout [_MapElement], context: _MapResolveContext) {
        let start = elements.count
        _resolveMapContent(content, into: &elements, context: context)
        for index in start..<elements.count { change(&elements[index]) }
    }
}

extension MapContent {
    private func _modified(_ change: @escaping (inout _MapElement) -> Void) -> _ModifiedMapContent<Self> {
        _ModifiedMapContent(content: self, change: change)
    }

    /// The value a `Map`'s selection is set to when this content is selected.
    public func tag<V: Hashable>(_ tag: V) -> some MapContent { _modified { $0.tag = AnyHashable(tag) } }

    /// The color of markers and the stroke of overlays.
    public func tint(_ tint: Color?) -> some MapContent { _modified { $0.style.tint = tint.map(UIColor.init) } }

    /// The overlay's stroke.
    public func stroke(_ content: some ShapeStyle, lineWidth: CGFloat = 1) -> some MapContent {
        let color = _mapColor(content)
        return _modified { $0.style.stroke = color ?? $0.style.stroke ?? .systemBlue; $0.style.lineWidth = lineWidth }
    }

    public func stroke(lineWidth: CGFloat = 1) -> some MapContent { _modified { $0.style.lineWidth = lineWidth } }

    public func stroke(_ content: some ShapeStyle, style: StrokeStyle) -> some MapContent {
        let color = _mapColor(content)
        return _modified { $0.style.stroke = color ?? $0.style.stroke ?? .systemBlue; $0.style.lineWidth = style.lineWidth }
    }

    public func strokeStyle(style: StrokeStyle) -> some MapContent { _modified { $0.style.lineWidth = style.lineWidth } }

    /// The overlay's fill, or the marker's color.
    public func foregroundStyle(_ content: some ShapeStyle) -> some MapContent {
        let color = _mapColor(content)
        return _modified { $0.style.fill = color }
    }

    /// Where overlays go relative to the map's labels. AndroidKit's tiles have their labels drawn in, so both levels
    /// draw above them.
    public func mapOverlayLevel(level: MKOverlayLevel) -> some MapContent { _modified { $0.style.level = level } }

    /// Whether annotation and marker titles show. Kept: AndroidKit shows marker titles as MKMarkerAnnotationView
    /// does, and annotations' titles not at all.
    public func annotationTitles(_ visibility: Visibility) -> some MapContent { _modified { $0.style.titleVisibility = visibility } }

    /// Whether annotation and marker subtitles show. Kept, as nothing here has a subtitle.
    public func annotationSubtitles(_ visibility: Visibility) -> some MapContent { self }
}

/// A UIKit color for a shape style that's a `Color`; nil for other styles (gradients and the like).
func _mapColor(_ style: some ShapeStyle) -> UIColor? {
    if let color = style as? Color { return UIColor(color) }
    if let any = style as? AnyShapeStyle, let color = Mirror(reflecting: any).descendant("base") as? Color { return UIColor(color) }
    return nil
}

// MARK: Resolving

/// One thing on the map, resolved from map content.
struct _MapElement {
    enum Kind {
        case annotation(coordinate: CLLocationCoordinate2D, anchor: UnitPoint, content: AnyView, title: String?)
        case marker(coordinate: CLLocationCoordinate2D, title: String?, systemImage: String?, image: String?, monogram: String?)
        case user(anchor: UnitPoint, content: ((UserLocation) -> AnyView)?)
        case circle(center: CLLocationCoordinate2D, radius: CLLocationDistance)
        case polyline([MKMapPoint])
        case polygon([MKMapPoint])
    }

    struct Style {
        var tint: UIColor?
        var stroke: UIColor?
        var lineWidth: CGFloat?
        var fill: UIColor?
        var level: MKOverlayLevel = .aboveRoads
        var titleVisibility: Visibility = .automatic
    }

    /// Where the element is in the content: the path of tuple indexes, branches and `ForEach` ids to it.
    let id: [AnyHashable]
    var kind: Kind
    var tag: AnyHashable?
    var style = Style()

    /// The coordinate of an annotation or marker.
    var coordinate: CLLocationCoordinate2D? {
        switch kind {
        case .annotation(let coordinate, _, _, _), .marker(let coordinate, _, _, _, _): coordinate
        default: nil
        }
    }

    /// The map rect an overlay covers.
    var boundingMapRect: MKMapRect? {
        switch kind {
        case .circle(let center, let radius): MKCircle(center: center, radius: radius).boundingMapRect
        case .polyline(let points), .polygon(let points):
            points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
        default: nil
        }
    }
}

/// Where in the content an element is being resolved.
struct _MapResolveContext {
    var path: [AnyHashable] = []

    func child(_ component: some Hashable) -> _MapResolveContext {
        var context = self
        context.path.append(AnyHashable(component))
        return context
    }

    func element(_ kind: _MapElement.Kind) -> _MapElement { _MapElement(id: path, kind: kind) }
}

/// Resolves any map content into elements: primitive content itself, other content through its body.
@MainActor func _resolveMapContent(_ content: any MapContent, into elements: inout [_MapElement], context: _MapResolveContext) {
    if let primitive = content as? any _PrimitiveMapContent {
        primitive._resolve(into: &elements, context: context)
    } else {
        _resolveMapContent(content.body, into: &elements, context: context.child(ObjectIdentifier(type(of: content))))
    }
}

/// The elements of a piece of map content.
@MainActor func _mapElements(of content: any MapContent) -> [_MapElement] {
    var elements: [_MapElement] = []
    _resolveMapContent(content, into: &elements, context: _MapResolveContext())
    return elements
}
