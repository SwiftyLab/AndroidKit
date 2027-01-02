// Visual modifiers: backgrounds and overlays, opacity, clipping, shadows, transforms, hit testing and the
// environment modifiers for text and colors.
import UIKit

// MARK: Backgrounds and overlays

struct _SecondaryModifier: ViewModifier, _PrimitiveModifier {
    let view: any View
    let alignment: Alignment
    let isOverlay: Bool
    typealias Body = Never
    func makeNode() -> ViewNode { SecondaryNode() }
}

/// A view behind or in front of another, sized to it.
@MainActor final class SecondaryNode: ModifierNode<_SecondaryModifier> {
    var secondary: ViewNode?

    override var children: [ViewNode] { [child, secondary].compactMap { $0 } }

    override func didUpdateContent() {
        secondary = reconcile(secondary, with: modifier.view)
    }

    private func placeSecondary(in rect: CGRect, container: UIView) {
        guard let secondary else { return }
        let size = secondary.sizeThatFits(ProposedViewSize(rect.size))
        let origin = aligned(size, in: rect, alignment: modifier.alignment, child: secondary)
        secondary.place(in: CGRect(origin: origin, size: size), proposal: ProposedViewSize(rect.size), container: container)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        if !modifier.isOverlay { placeSecondary(in: rect, container: container) }
        child?.place(in: rect, proposal: proposal, container: container)
        if modifier.isOverlay { placeSecondary(in: rect, container: container) }
    }
}

nonisolated extension View {
    /// Puts `content` behind this view, sized to it and aligned.
    public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        modifier(_SecondaryModifier(view: content(), alignment: alignment, isOverlay: false))
    }

    /// Puts `background` behind this view (deprecated on iOS).
    @_disfavoredOverload
    public func background<V: View>(_ background: V, alignment: Alignment = .center) -> some View {
        modifier(_SecondaryModifier(view: background, alignment: alignment, isOverlay: false))
    }

    /// Fills the space behind this view with `style`.
    public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_SecondaryModifier(view: Rectangle().fill(style), alignment: .center, isOverlay: false))
    }

    /// Fills the space behind this view with the background style.
    public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        background(BackgroundStyle(), ignoresSafeAreaEdges: edges)
    }

    /// Fills `shape` behind this view with `style`.
    public func background<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_SecondaryModifier(view: shape.fill(style, style: fillStyle), alignment: .center, isOverlay: false))
    }

    /// Fills `shape` behind this view with the background style.
    public func background<T: Shape>(in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        background(BackgroundStyle(), in: shape, fillStyle: fillStyle)
    }

    /// Puts `content` in front of this view, sized to it and aligned.
    public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        modifier(_SecondaryModifier(view: content(), alignment: alignment, isOverlay: true))
    }

    /// Puts `overlay` in front of this view (deprecated on iOS).
    @_disfavoredOverload
    public func overlay<V: View>(_ overlay: V, alignment: Alignment = .center) -> some View {
        modifier(_SecondaryModifier(view: overlay, alignment: alignment, isOverlay: true))
    }

    /// Covers this view with `style`.
    public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_SecondaryModifier(view: Rectangle().fill(style), alignment: .center, isOverlay: true))
    }

    /// Covers this view with `shape` filled with `style`.
    public func overlay<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_SecondaryModifier(view: shape.fill(style, style: fillStyle), alignment: .center, isOverlay: true))
    }

    /// Draws a border of `content` around this view.
    public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1) -> some View {
        overlay(Rectangle().strokeBorder(content, lineWidth: width))
    }
}

// MARK: Layer effects

/// A change to the wrapper view's layer.
struct _LayerEffectModifier: ViewModifier, _PrimitiveModifier {
    enum Effect {
        case opacity(Double)
        case hidden
        case cornerRadius(CGFloat, antialiased: Bool)
        case clipped
        case clipShape(AnyShape, FillStyle)
        case mask(any View, Alignment)
        case shadow(color: Color, radius: CGFloat, x: CGFloat, y: CGFloat)
        case scale(CGSize, UnitPoint)
        case rotation(Angle, UnitPoint)
        /// A transform in the view's own coordinates, about an anchor.
        case affine(CGAffineTransform, UnitPoint)
        case hitTesting(Bool)
        case contentShape
        case zIndex(Double)
        case none
    }

    let effect: Effect
    typealias Body = Never
    func makeNode() -> ViewNode { LayerEffectNode() }
}

@MainActor final class LayerEffectNode: EffectNode<_LayerEffectModifier> {
    private var maskNode: ViewNode?
    private let maskHost = _SwiftUIContainerView()

    override var children: [ViewNode] { [child, maskNode].compactMap { $0 } }

    override func didUpdateContent() {
        if case let .mask(view, _) = modifier.effect {
            maskNode = reconcile(maskNode, with: view)
        } else if let maskNode {
            maskNode.unmount()
            self.maskNode = nil
        }
    }

    override func applyEffect(to view: _SwiftUIContainerView) {
        let bounds = view.bounds
        switch modifier.effect {
        case .opacity(let opacity):
            view.alpha = CGFloat(max(0, min(1, opacity)))
        case .hidden:
            view.isHidden = true
        case .cornerRadius(let radius, _):
            view.layer.cornerRadius = radius
            view.clipsToBounds = true
        case .clipped:
            view.clipsToBounds = true
        case .clipShape(let shape, let fill):
            let mask = (view.layer.mask as? CAShapeLayer) ?? CAShapeLayer()
            // The compositor clips to a mask's frame and corner radius, not its path: a shape that is a rounded
            // rectangle (a circle, a capsule) gets that frame and radius, so it clips exactly.
            let rounded = shape.roundedRectOf(bounds)
            let frame = rounded?.rect ?? bounds
            mask.frame = frame
            mask.cornerRadius = rounded?.radius ?? 0
            mask.path = shape.path(in: bounds).applying(CGAffineTransform(translationX: -frame.minX, y: -frame.minY)).cgPath
            mask.fillRule = fill.isEOFilled ? .evenOdd : .nonZero
            if view.layer.mask !== mask { view.layer.mask = mask }
        case .mask(_, let alignment):
            guard let maskNode else { break }
            let size = maskNode.sizeThatFits(ProposedViewSize(bounds.size))
            let origin = aligned(size, in: bounds, alignment: alignment, child: maskNode)
            maskHost.frame = bounds
            host?.resetCursor(for: maskHost)
            maskNode.place(in: CGRect(origin: origin, size: size), proposal: ProposedViewSize(bounds.size), container: maskHost)
            maskHost.layoutIfNeeded()
            if view.mask !== maskHost { view.mask = maskHost }
        case let .shadow(color, radius, x, y):
            let resolved = color.resolved(in: environment)
            view.layer.shadowColor = resolved.cgColor
            view.layer.shadowOpacity = 1
            view.layer.shadowRadius = radius
            view.layer.shadowOffset = CGSize(width: x, height: y)
        case let .scale(scale, anchor):
            view.transform = transform(about: anchor, in: bounds, CGAffineTransform(scaleX: scale.width, y: scale.height))
        case let .rotation(angle, anchor):
            view.transform = transform(about: anchor, in: bounds, CGAffineTransform(rotationAngle: CGFloat(angle.radians)))
        case let .affine(affine, anchor):
            view.transform = transform(about: anchor, in: bounds, affine)
        case .hitTesting(let enabled):
            view.isUserInteractionEnabled = enabled
        case .contentShape:
            view.catchesTouches = true
        case .zIndex(let z):
            view.layer.zPosition = CGFloat(z)
        case .none:
            break
        }
    }

    /// `transform` applied about `anchor` of a view centered on its bounds.
    private func transform(about anchor: UnitPoint, in bounds: CGRect, _ transform: CGAffineTransform) -> CGAffineTransform {
        let dx = (anchor.x - 0.5) * bounds.width, dy = (anchor.y - 0.5) * bounds.height
        return CGAffineTransform(translationX: dx, y: dy).concatenating(transform).concatenating(CGAffineTransform(translationX: -dx, y: -dy))
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        // Set the frame without a transform, then apply it.
        if case .scale = modifier.effect { wrapper.transform = .identity }
        if case .rotation = modifier.effect { wrapper.transform = .identity }
        if case .affine = modifier.effect { wrapper.transform = .identity }
        super.placeContent(in: rect, proposal: proposal, container: container)
    }
}

nonisolated extension View {
    private func layerEffect(_ effect: _LayerEffectModifier.Effect) -> ModifiedContent<Self, _LayerEffectModifier> {
        modifier(_LayerEffectModifier(effect: effect))
    }

    /// Draws the view at `opacity`, from 0 (invisible) to 1.
    public func opacity(_ opacity: Double) -> some View { layerEffect(.opacity(opacity)) }

    /// Hides the view; it still takes its space.
    public func hidden() -> some View { layerEffect(.hidden) }

    /// Rounds the view's corners, clipping its content.
    public func cornerRadius(_ radius: CGFloat, antialiased: Bool = true) -> some View { layerEffect(.cornerRadius(radius, antialiased: antialiased)) }

    /// Clips the view's content to its frame.
    public func clipped(antialiased: Bool = false) -> some View { layerEffect(.clipped) }

    /// Clips the view's content to `shape`.
    public func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View {
        layerEffect(.clipShape(AnyShape(shape), style))
    }

    /// Masks the view with the opacity of `mask`.
    public func mask<Mask: View>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> Mask) -> some View {
        layerEffect(.mask(mask(), alignment))
    }

    /// Masks the view with the opacity of `mask` (deprecated on iOS).
    @_disfavoredOverload
    public func mask<Mask: View>(_ mask: Mask) -> some View { layerEffect(.mask(mask, .center)) }

    /// Draws a shadow behind the view's content.
    public func shadow(color: Color = Color(.sRGB, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        layerEffect(.shadow(color: color, radius: radius, x: x, y: y))
    }

    /// Scales the view's drawing without changing its layout.
    public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some View { layerEffect(.scale(scale, anchor)) }

    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: s, height: s), anchor: anchor) }

    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View {
        scaleEffect(CGSize(width: x, height: y), anchor: anchor)
    }

    /// Rotates the view's drawing without changing its layout.
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { layerEffect(.rotation(angle, anchor)) }

    /// Transforms the view's drawing, in its own coordinates (from its top-leading corner), without changing its
    /// layout.
    public func transformEffect(_ transform: CGAffineTransform) -> some View { layerEffect(.affine(transform, .topLeading)) }

    /// Transforms the view's drawing by a projection. Android draws its affine part: perspective is dropped.
    public func projectionEffect(_ transform: ProjectionTransform) -> some View {
        layerEffect(.affine(CGAffineTransform(a: transform.m11, b: transform.m12, c: transform.m21, d: transform.m22,
                                              tx: transform.m31, ty: transform.m32), .topLeading))
    }

    /// Rotates the view's drawing about an axis in 3D. Android draws the rotated view flattened onto the screen,
    /// without perspective, so a turn about x or y shrinks it along the other axis.
    public func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center,
                                 anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View {
        layerEffect(.affine(_flattenedRotation(angle, axis: axis), anchor))
    }

    /// Whether the view takes touches.
    public func allowsHitTesting(_ enabled: Bool) -> some View { layerEffect(.hitTesting(enabled)) }

    /// Makes the whole frame take touches, not only what's drawn. AndroidKit uses the frame whatever the shape.
    public func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View { layerEffect(.contentShape) }

    /// Makes the whole frame take touches of a kind.
    public func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View { layerEffect(.contentShape) }

    /// The order the view is drawn in among its siblings.
    public func zIndex(_ value: Double) -> some View { layerEffect(.zIndex(value)) }

    /// Blends the view with what's behind it on iOS. Android draws it normally.
    public func blendMode(_ blendMode: BlendMode) -> some View { self }
}

/// The x and y rows and columns of the rotation by `angle` about `axis`: the rotated plane seen straight on.
func _flattenedRotation(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat)) -> CGAffineTransform {
    let length = (axis.x * axis.x + axis.y * axis.y + axis.z * axis.z).squareRoot()
    guard length > 0 else { return .identity }
    let x = axis.x / length, y = axis.y / length, z = axis.z / length
    let c = CGFloat(cos(angle.radians)), s = CGFloat(sin(angle.radians)), t = 1 - c
    // The rotation matrix's upper-left 2×2, for row vectors (x, y) as CGAffineTransform takes them.
    return CGAffineTransform(a: t * x * x + c, b: t * x * y + s * z, c: t * x * y - s * z, d: t * y * y + c, tx: 0, ty: 0)
}

/// Kinds of content shape. AndroidKit hit-tests the frame for each.
public struct ContentShapeKinds: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let interaction = ContentShapeKinds(rawValue: 1)
    public static let dragPreview = ContentShapeKinds(rawValue: 2)
    public static let contextMenuPreview = ContentShapeKinds(rawValue: 4)
    public static let hoverEffect = ContentShapeKinds(rawValue: 8)
    public static let accessibility = ContentShapeKinds(rawValue: 16)
}

public enum ColorRenderingMode: Hashable, Sendable { case nonLinear, linear, extendedLinear }

public enum BlendMode: Hashable, Sendable {
    case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight
    case difference, exclusion, hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter
}

// MARK: Environment modifiers for text, color and controls

nonisolated extension View {
    /// The font for text inside.
    public func font(_ font: Font?) -> some View { environment(\.font, font) }

    /// The weight of text inside.
    public func fontWeight(_ weight: Font.Weight?) -> some View {
        transformEnvironment(\.font) { font in if let weight { font = (font ?? .body).weight(weight) } }
    }

    /// Bold text inside.
    public func bold(_ isActive: Bool = true) -> some View {
        transformEnvironment(\.font) { font in if isActive { font = (font ?? .body).bold() } }
    }

    /// Italic text inside.
    public func italic(_ isActive: Bool = true) -> some View {
        transformEnvironment(\.font) { font in if isActive { font = (font ?? .body).italic() } }
    }

    public func fontDesign(_ design: Font.Design?) -> some View {
        transformEnvironment(\.font) { font in if design == .monospaced { font = (font ?? .body).monospaced() } }
    }

    public func fontWidth(_ width: Font.Width?) -> some View { self }

    public func monospacedDigit() -> some View { transformEnvironment(\.font) { $0 = ($0 ?? .body).monospacedDigit() } }

    public func monospaced(_ isActive: Bool = true) -> some View {
        transformEnvironment(\.font) { font in if isActive { font = (font ?? .body).monospaced() } }
    }

    /// The color of text and shapes inside.
    public func foregroundColor(_ color: Color?) -> some View {
        modifier(_EnvironmentModifier { $0.foregroundStyle = color.map { AnyShapeStyle($0) } })
    }

    /// The style of text and shapes inside.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier { $0.foregroundStyle = AnyShapeStyle(style) })
    }

    /// Primary and secondary styles; AndroidKit uses the primary.
    public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View { foregroundStyle(primary) }

    public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(_ primary: S1, _ secondary: S2, _ tertiary: S3) -> some View {
        foregroundStyle(primary)
    }

    /// The tint of controls and links inside.
    public func tint<S: ShapeStyle>(_ tint: S?) -> some View {
        modifier(_EnvironmentModifier { $0.tint = tint.map { AnyShapeStyle($0) } })
    }

    public func tint(_ tint: Color?) -> some View {
        modifier(_EnvironmentModifier { $0.tint = tint.map { AnyShapeStyle($0) } })
    }

    /// The accent color (deprecated on iOS): the tint.
    public func accentColor(_ accentColor: Color?) -> some View { tint(accentColor) }

    public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier { $0.backgroundStyle = AnyShapeStyle(style) })
    }

    public func multilineTextAlignment(_ alignment: TextAlignment) -> some View { environment(\.multilineTextAlignment, alignment) }

    public func lineLimit(_ number: Int?) -> some View { environment(\.lineLimit, number) }

    /// A line limit; AndroidKit uses the range's upper bound, or none.
    public func lineLimit(_ limit: ClosedRange<Int>) -> some View { environment(\.lineLimit, limit.upperBound) }

    public func lineLimit(_ limit: PartialRangeThrough<Int>) -> some View { environment(\.lineLimit, limit.upperBound) }

    public func lineLimit(_ limit: PartialRangeFrom<Int>) -> some View { environment(\.lineLimit, nil) }

    public func lineLimit(_ limit: Int, reservesSpace: Bool) -> some View { environment(\.lineLimit, limit) }

    public func truncationMode(_ mode: Text.TruncationMode) -> some View { environment(\.truncationMode, mode) }

    public func minimumScaleFactor(_ factor: CGFloat) -> some View { environment(\.minimumScaleFactor, factor) }

    public func lineSpacing(_ lineSpacing: CGFloat) -> some View { environment(\.lineSpacing, lineSpacing) }

    public func textCase(_ textCase: Text.Case?) -> some View { environment(\.textCase, textCase) }

    /// The kerning of the text inside, as `Text.kerning(_:)` sets it on one text.
    public func kerning(_ kerning: CGFloat) -> some View { _addingTextModifier(.kerning(kerning)) }

    /// The tracking of the text inside.
    public func tracking(_ tracking: CGFloat) -> some View { _addingTextModifier(.tracking(tracking)) }

    /// Raises (or, negative, lowers) the text inside from its baseline.
    public func baselineOffset(_ baselineOffset: CGFloat) -> some View { _addingTextModifier(.baselineOffset(baselineOffset)) }

    /// Underlines the text inside, in `color` or the text's own. Android draws every pattern solid.
    public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        _addingTextModifier(.underline(isActive, color))
    }

    /// Strikes the text inside through, in `color` or the text's own. Android draws every pattern solid.
    public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        _addingTextModifier(.strikethrough(isActive, color))
    }

    /// Adds a style change to the text inside, after those set outside, as a text's own modifiers go.
    func _addingTextModifier(_ modifier: Text.Modifier) -> some View {
        transformEnvironment(\._textModifiers) { $0.append(modifier) }
    }

    /// Lets the text inside squeeze its letters together before it truncates.
    public func allowsTightening(_ flag: Bool) -> some View { environment(\.allowsTightening, flag) }

    /// Whether the text inside can be copied: with `.enabled`, a long press shows a menu with Copy, as on iOS.
    public func textSelection<S: TextSelectability>(_ selectability: S) -> some View {
        transformEnvironment(\._textSelectable) { $0 = S.allowsSelection }
    }

    public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { environment(\.dynamicTypeSize, size) }

    /// Keeps the text size in `range`.
    public func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        transformEnvironment(\.dynamicTypeSize) { size in
            let all = DynamicTypeSize.allCases
            let allowed = all.filter { range.contains($0) }
            if let first = allowed.first, let last = allowed.last { size = min(max(size, first), last) }
        }
    }

    public func preferredColorScheme(_ colorScheme: ColorScheme?) -> some View {
        modifier(_EnvironmentModifier { if let colorScheme { $0.colorScheme = colorScheme } })
    }

    /// Sets the color scheme of the views inside (the older name of `environment(\.colorScheme, _:)`).
    @available(*, deprecated, message: "use preferredColorScheme(_:) or environment(\\.colorScheme, _:)")
    public func colorScheme(_ colorScheme: ColorScheme) -> some View { environment(\.colorScheme, colorScheme) }

    /// Mirrors the view horizontally when `enabled` and the layout direction is right to left, as for an arrow
    /// that points the way the text runs.
    public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View {
        environmentReader { environment in
            self.scaleEffect(x: enabled && environment.layoutDirection == .rightToLeft ? -1 : 1, y: 1)
        }
    }

    public func imageScale(_ scale: Image.Scale) -> some View { environment(\.imageScale, scale) }

    public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View { self }

    public func symbolVariant(_ variant: SymbolVariants) -> some View { self }

    public func redacted(reason: RedactionReasons) -> some View { environment(\.redactionReasons, reason) }

    public func unredacted() -> some View { environment(\.redactionReasons, []) }

    public func controlSize(_ size: ControlSize) -> some View { environment(\.controlSize, size) }

    /// Disables controls inside.
    public func disabled(_ disabled: Bool) -> some View {
        modifier(_DisabledModifier(disabled: disabled))
    }

    public func privacySensitive(_ sensitive: Bool = true) -> some View { self }
}

/// Whether text can be selected (copied, from a long press's menu).
public protocol TextSelectability {
    /// Whether this choice lets text be selected.
    static var allowsSelection: Bool { get }
}
public struct EnabledTextSelectability: TextSelectability {
    public static var allowsSelection: Bool { true }
}
public struct DisabledTextSelectability: TextSelectability {
    public static var allowsSelection: Bool { false }
}
extension TextSelectability where Self == EnabledTextSelectability { public static var enabled: EnabledTextSelectability { .init() } }
extension TextSelectability where Self == DisabledTextSelectability { public static var disabled: DisabledTextSelectability { .init() } }

/// Symbol variants; AndroidKit's symbols have none.
public struct SymbolVariants: Hashable, Sendable {
    public static let none = SymbolVariants()
    public static let fill = SymbolVariants()
    public static let circle = SymbolVariants()
    public static let square = SymbolVariants()
    public static let rectangle = SymbolVariants()
    public static let slash = SymbolVariants()
    public var fill: SymbolVariants { self }
    public var circle: SymbolVariants { self }
}

struct _DisabledModifier: ViewModifier, _PrimitiveModifier {
    let disabled: Bool
    typealias Body = Never
    func makeNode() -> ViewNode { DisabledNode() }
}

@MainActor final class DisabledNode: EffectNode<_DisabledModifier> {
    override func contentEnvironment() -> EnvironmentValues {
        var environment = environment
        if modifier.disabled { environment.isEnabled = false }
        return environment
    }

    override func applyEffect(to view: _SwiftUIContainerView) {
        view.isUserInteractionEnabled = !modifier.disabled
    }
}

enum _TextModifiersKey: EnvironmentKey { static var defaultValue: [Text.Modifier] { [] } }

extension EnvironmentValues {
    /// The text style changes view modifiers (`underline`, `kerning`, …) give the text inside.
    var _textModifiers: [Text.Modifier] {
        get { self[_TextModifiersKey.self] }
        set { self[_TextModifiersKey.self] = newValue }
    }
}

enum _TextSelectableKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    /// Whether `textSelection(.enabled)` lets the text inside be copied.
    var _textSelectable: Bool {
        get { self[_TextSelectableKey.self] }
        set { self[_TextSelectableKey.self] = newValue }
    }
}
