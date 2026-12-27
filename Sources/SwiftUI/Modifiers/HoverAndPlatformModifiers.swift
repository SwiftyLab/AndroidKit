// Hover effects, and modifiers for input and layouts Android doesn't have (split arrangements, accessibility drag
// points and the like), accepted so code that uses them builds and runs; and the find navigator, section actions
// and tab bar accessory. Each says what it does here; docs/frameworks/swiftui.md lists the differences.
import UIKit

// MARK: Hover effects

/// How a view reacts to a pointer hovering over it. AndroidKit shows no hover effects: the value is kept only.
public struct HoverEffect: Sendable {
    let raw: Int

    public static var automatic: HoverEffect { HoverEffect(raw: 0) }
    public static var highlight: HoverEffect { HoverEffect(raw: 1) }
    public static var lift: HoverEffect { HoverEffect(raw: 2) }

    /// A custom effect: kept as a custom one, which AndroidKit doesn't draw either.
    public init<E: CustomHoverEffect>(_ effect: E) { raw = 3 }

    init(raw: Int) { self.raw = raw }
}

extension HoverEffect {
    public typealias Body = Never
}

nonisolated extension View {
    /// Accepted; AndroidKit draws no hover effect.
    public func hoverEffect(_ effect: HoverEffect = .automatic) -> some View { self }
    public func hoverEffect(_ effect: HoverEffect = .automatic, isEnabled: Bool = true) -> some View { self }
    public func hoverEffect(_ effect: some CustomHoverEffect, isEnabled: Bool = true) -> some View { self }
    public func hoverEffectDisabled(_ disabled: Bool = true) -> some View { self }
    public func defaultHoverEffect(_ effect: HoverEffect?) -> some View { self }
    public func defaultHoverEffect(_ effect: some CustomHoverEffect) -> some View { self }

    // MARK: Input and layouts Android doesn't have

    /// Draws text inside smaller when `scale` is `.secondary`, in the same line height, as iOS does.
    public func textScale(_ scale: Text.Scale, isEnabled: Bool = true) -> some View {
        transformEnvironment(\._textScale) { if isEnabled { $0 = scale } }
    }

    /// Shows the find navigator of the text editors inside while `isPresented` is true, and sets it false when the
    /// navigator closes.
    public func findNavigator(isPresented: Binding<Bool>) -> some View {
        transformEnvironment(\._findNavigatorPresented) { $0 = isPresented }
    }

    /// Accepted; the search field doesn't report its selection.
    public func searchSelection(_ selection: Binding<TextSelection?>) -> some View { self }

    /// Actions for the section this modifies, shown at the trailing end of its header.
    public func sectionActions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let actions = AnyView(content())
        return transformEnvironment(\._sectionActions) { $0 = actions }
    }

    /// Accepted; there are no split arrangements on Android.
    public func splitArrangementFixedLayoutSize(horizontal: Bool = true, vertical: Bool = true) -> some View { self }
    public func splitArrangementLayoutRatio(_ ratio: CGFloat?) -> some View { self }
    public func splitArrangementLayoutRatio(minHorizontal: CGFloat? = nil, idealHorizontal: CGFloat? = nil, maxHorizontal: CGFloat? = nil,
                                            minVertical: CGFloat? = nil, idealVertical: CGFloat? = nil,
                                            maxVertical: CGFloat? = nil) -> some View { self }
    public func splitArrangementLayoutSize(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                                           minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil,
                                           maxHeight: CGFloat? = nil) -> some View { self }
    public func overlayArrangementEdge(_ edge: HorizontalEdge?) -> some View { self }
    public func overlayArrangementEdge(_ edge: VerticalEdge?) -> some View { self }

    /// Accepted; AndroidKit's containers have square corners, so there's no corner to keep clear of.
    public func containerCornerOffset(_ edges: Edge.Set, sizeToFit: Bool = false) -> some View { self }

    /// Content shown above the tab bar of the tab view this modifies, as iOS 26 does, in a capsule. The content reads
    /// `.expanded` from `tabViewBottomAccessoryPlacement` (the bar doesn't minimize here).
    public func tabViewBottomAccessory<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        tabViewBottomAccessory(isEnabled: true, content: content)
    }

    /// The bottom accessory, shown only while `isEnabled`.
    public func tabViewBottomAccessory<Content: View>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View {
        let accessory = _TabViewBottomAccessory(content: AnyView(content()), isEnabled: isEnabled)
        return transformEnvironment(\._tabViewBottomAccessory) { $0 = accessory }
    }

    // MARK: Accessibility AndroidKit's accessibility tree doesn't carry

    /// Accepted; TalkBack has no direct touch areas.
    public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> some View { self }

    /// Accepted; TalkBack has no drag and drop points.
    public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource) -> some View { self }
    public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey) -> some View { self }
    public func accessibilityDragPoint(_ point: UnitPoint, description: Text) -> some View { self }
    public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> some View { self }
    public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> some View { self }
    public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> some View { self }
    public func accessibilityDragPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> some View { self }
    public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: Text) -> some View { self }
    public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> some View { self }
    public func accessibilityDropPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> some View { self }
    public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> some View { self }

    /// Accepted; the element keeps the interactivity its traits give it.
    public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool, isEnabled: Bool) -> some View { self }

    /// Accepted; TalkBack reads a label and its content as separate elements.
    public func accessibilityLabeledPair<ID: Hashable>(role: AccessibilityLabeledPairRole, id: ID, in namespace: Namespace.ID) -> some View { self }

    /// Accepted; TalkBack moves through elements in reading order.
    public func accessibilityLinkedGroup<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { self }

    /// Accepted; TalkBack starts on the screen's first element.
    public func accessibilityDefaultFocus<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, _ value: Value) -> some View { self }
}

// MARK: Environment values

struct _TabViewBottomAccessoryPlacementKey: EnvironmentKey {
    static var defaultValue: TabViewBottomAccessoryPlacement? { nil }
}

/// What `tabViewBottomAccessory` gives the tab view inside.
struct _TabViewBottomAccessory {
    let content: AnyView
    let isEnabled: Bool
}

enum _TabViewBottomAccessoryKey: EnvironmentKey { static var defaultValue: _TabViewBottomAccessory? { nil } }

extension EnvironmentValues {
    /// The action that starts renaming the view inside, if `renameAction(_:)` set one.
    public var rename: RenameAction? { _renameAction }

    /// In a tab view's bottom accessory, where it shows: `.expanded`, above the bar (the bar doesn't minimize here,
    /// so it's never `.inline`). Nil elsewhere.
    public var tabViewBottomAccessoryPlacement: TabViewBottomAccessoryPlacement? {
        self[_TabViewBottomAccessoryPlacementKey.self]
    }

    var _tabViewBottomAccessory: _TabViewBottomAccessory? {
        get { self[_TabViewBottomAccessoryKey.self] }
        set { self[_TabViewBottomAccessoryKey.self] = newValue }
    }
}
