// More toolbar API: placements, item modifiers, title and overflow menus, and bar behaviors.
// AndroidKit's bars don't minimize, customize or stack vertically, so those behaviors are kept as values only.
import UIKit

extension ToolbarItemPlacement {
    /// The title spot of the navigation bar.
    public static var title: ToolbarItemPlacement { .principal }
    /// The large title spot: AndroidKit shows it in the title spot.
    public static let largeTitle = ToolbarItemPlacement(slot: .principal)
    /// The subtitle spot: AndroidKit shows it in the title spot.
    public static let subtitle = ToolbarItemPlacement(slot: .principal)
    /// The large subtitle spot: AndroidKit shows it in the title spot.
    public static let largeSubtitle = ToolbarItemPlacement(slot: .principal)
    /// The trailing end of the navigation bar, kept there when the bar shrinks.
    public static let topBarPinnedTrailing = ToolbarItemPlacement(slot: .trailing)
}

extension ToolbarPlacement {
    /// The status bar.
    public static var statusBar: ToolbarPlacement { ToolbarPlacement(kind: .statusBar) }
}

extension ToolbarItem where ID: Hashable {
    /// The item's identifier.
    public var id: ID { identifier }
}

extension ToolbarItem {
    @available(*, deprecated, message: "Use defaultCustomization(_:options:) instead.")
    public init(id: String, placement: ToolbarItemPlacement = .automatic, showsByDefault: Bool, @ViewBuilder content: () -> Content) where ID == String {
        self.init(id: id, placement: placement, content: content)
    }
}

// MARK: - Item modifiers

extension ToolbarContent {
    /// Hides the items when `hidden` is true.
    public func hidden(_ hidden: Bool = true) -> some ToolbarContent {
        _ToolbarList(items: hidden ? [] : _ToolbarList.items(of: self))
    }

    /// Which items stay when the bar runs out of room: AndroidKit shows them all.
    public func visibilityPriority(_ priority: ToolbarItemVisibilityPriority) -> some ToolbarContent { self }

    /// How items lay out in a vertical toolbar: AndroidKit's toolbars are horizontal.
    public func axisBehavior(_ behavior: ToolbarItemAxisBehavior) -> some ToolbarContent { self }

    /// Removes the margins around the items: AndroidKit's items have none.
    public func contentMarginsRemoved(_ removed: Bool = true) -> some ToolbarContent { self }

    /// Names the items as the source of a zoom transition: AndroidKit pushes with its usual transition.
    public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some ToolbarContent { self }
}

extension CustomizableToolbarContent {
    /// Hides the items when `hidden` is true.
    public func hidden(_ hidden: Bool = true) -> some CustomizableToolbarContent {
        _ToolbarList(items: hidden ? [] : _ToolbarList.items(of: self))
    }

    /// Which items stay when the bar runs out of room: AndroidKit shows them all.
    public func visibilityPriority(_ priority: ToolbarItemVisibilityPriority) -> some CustomizableToolbarContent { self }

    public func axisBehavior(_ behavior: ToolbarItemAxisBehavior) -> some CustomizableToolbarContent { self }
    public func contentMarginsRemoved(_ removed: Bool = true) -> some CustomizableToolbarContent { self }
    public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some CustomizableToolbarContent { self }

    /// How people can customize the items: AndroidKit's toolbars can't be customized.
    public func customizationBehavior(_ behavior: ToolbarCustomizationBehavior) -> some CustomizableToolbarContent { self }

    /// Whether the items show before people customize the toolbar. Hidden items are left out.
    public func defaultCustomization(_ defaultVisibility: Visibility = .automatic, options: ToolbarCustomizationOptions = []) -> some CustomizableToolbarContent {
        _ToolbarList(items: defaultVisibility == .hidden ? [] : _ToolbarList.items(of: self))
    }

    @available(*, deprecated, message: "Use defaultCustomization(_:options:) instead.")
    public func defaultCustomization() -> some CustomizableToolbarContent { self }
}

// MARK: - Item kinds

/// A toolbar item the system makes, such as the search field or sidebar button.
public struct ToolbarDefaultItemKind: Sendable {
    let raw: Int
    public static let search = ToolbarDefaultItemKind(raw: 0)
    public static let sidebarToggle = ToolbarDefaultItemKind(raw: 1)
    public static let title = ToolbarDefaultItemKind(raw: 2)
}

/// Puts a system item somewhere in the toolbar. The system makes these items itself, so AndroidKit adds nothing.
nonisolated public struct DefaultToolbarItem: ToolbarContent {
    let kind: ToolbarDefaultItemKind
    let placement: ToolbarItemPlacement

    public init(kind: ToolbarDefaultItemKind, placement: ToolbarItemPlacement = .automatic) {
        self.kind = kind
        self.placement = placement
    }

    @MainActor public var body: some ToolbarContent { _ToolbarList(items: []) }
}

/// A menu that opens from the navigation title.
nonisolated public struct ToolbarTitleMenu<Content: View>: CustomizableToolbarContent {
    let content: Content

    public init() where Content == EmptyView { content = EmptyView() }
    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    @MainActor public var body: some CustomizableToolbarContent {
        _ToolbarList(items: [_ToolbarItemSpec(placement: .principal, view: AnyView(_ToolbarTitleMenuView(content: content)))])
    }
}

/// The title of the screen with a chevron; tapping it opens the menu.
struct _ToolbarTitleMenuView<Content: View>: View {
    let content: Content

    var body: some View {
        Menu {
            content
        } label: {
            HStack(spacing: 4) {
                _NavigationTitleText()
                Image(systemName: "chevron.down")
            }
        }
    }
}

/// A label showing the navigation title of the screen it is on.
struct _NavigationTitleText: UIViewRepresentable {
    func makeUIView(context: Context) -> _NavigationTitleLabel { _NavigationTitleLabel() }
    func updateUIView(_ label: _NavigationTitleLabel, context: Context) { label.refresh() }
}

final class _NavigationTitleLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .boldSystemFont(ofSize: 17)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refresh()
    }

    func refresh() {
        let old = text
        var responder: UIResponder? = next
        while let current = responder {
            if let navigation = current as? UINavigationController {
                text = navigation.topViewController?.navigationItem.title
                break
            }
            if let controller = current as? UIViewController {
                text = controller.navigationItem.title
                break
            }
            responder = current.next
        }
        invalidateIntrinsicContentSize()
        guard text != old else { return }
        // The bar item sized the toolbar's view before the label could find the title: size it again.
        var view = superview
        while let current = view, !(current is _UIHostingView<AnyView>) { view = current.superview }
        guard let host = view as? _UIHostingView<AnyView> else { return }
        host.host.invalidateLayout()
        let size = host.sizeThatFits(.zero)
        if host.bounds.size != size {
            host.bounds.size = size
            host.superview?.setNeedsLayout()
        }
    }
}

/// The items of the overflow menu at the trailing end of the bar.
nonisolated public struct ToolbarOverflowMenu<Content: View>: CustomizableToolbarContent {
    let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    @MainActor public var body: some CustomizableToolbarContent {
        _ToolbarList(items: [_ToolbarItemSpec(placement: .topBarTrailing, view: AnyView(
            Menu { content } label: { Image(systemName: "ellipsis.circle") }
        ))])
    }
}

/// The content of a toolbar item group that has a label: AndroidKit shows the items.
nonisolated public struct LabeledToolbarItemGroupContent<Content: View, Label: View>: View {
    let content: Content
    let label: Label

    @MainActor public var body: some View { content }
}

extension ToolbarItemGroup {
    /// A group with a label, which the bar shows in place of the items when it is short of room.
    public init<C: View, L: View>(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == LabeledToolbarItemGroupContent<C, L> {
        self.init(placement: placement, content: { LabeledToolbarItemGroupContent(content: content(), label: label()) })
    }
}

// MARK: - Behaviors

/// How important an item is to keep when the bar runs out of room.
public struct ToolbarItemVisibilityPriority: Comparable, Hashable, Sendable {
    let value: Double
    public static let automatic = ToolbarItemVisibilityPriority(value: 0)
    public static let low = ToolbarItemVisibilityPriority(value: -100)
    public static let high = ToolbarItemVisibilityPriority(value: 100)

    /// Just above another priority.
    public init(higherThan other: ToolbarItemVisibilityPriority) { value = other.value + 1 }
    /// Just below another priority.
    public init(lowerThan other: ToolbarItemVisibilityPriority) { value = other.value - 1 }
    init(value: Double) { self.value = value }

    public static func < (lhs: ToolbarItemVisibilityPriority, rhs: ToolbarItemVisibilityPriority) -> Bool { lhs.value < rhs.value }
}

/// How an item lays out in a vertical toolbar.
public struct ToolbarItemAxisBehavior: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarItemAxisBehavior(raw: 0)
    public static let horizontalOnly = ToolbarItemAxisBehavior(raw: 1)
    public static let verticalPreferred = ToolbarItemAxisBehavior(raw: 2)
}

/// How people can change a customizable item.
public struct ToolbarCustomizationBehavior: Sendable {
    let raw: Int
    public static var `default`: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(raw: 0) }
    public static var reorderable: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(raw: 1) }
    public static var disabled: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(raw: 2) }
}

/// Options for how a customizable item starts out.
public struct ToolbarCustomizationOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static var alwaysAvailable: ToolbarCustomizationOptions { ToolbarCustomizationOptions(rawValue: 1) }
}

/// Whether bars shrink as content scrolls.
public struct ToolbarMinimizationBehavior: Hashable, Sendable {
    let raw: Int
    public static var automatic: ToolbarMinimizationBehavior { ToolbarMinimizationBehavior(raw: 0) }
    public static let never = ToolbarMinimizationBehavior(raw: 1)
    public static let onScrollDown = ToolbarMinimizationBehavior(raw: 2)
    public static let onScrollUp = ToolbarMinimizationBehavior(raw: 3)
}

/// When shrunk bars grow back.
public struct ToolbarMinimizationRestoration: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarMinimizationRestoration(raw: 0)
    public static let atScrollEdge = ToolbarMinimizationRestoration(raw: 1)
}

/// Whether the safe area follows bars as they shrink.
public struct ToolbarMinimizationSafeAreaAdjustment: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarMinimizationSafeAreaAdjustment(raw: 0)
    public static let enabled = ToolbarMinimizationSafeAreaAdjustment(raw: 1)
    public static let disabled = ToolbarMinimizationSafeAreaAdjustment(raw: 2)
}

/// Whether a toolbar can stand on a vertical edge.
public struct ToolbarVerticalBehavior: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarVerticalBehavior(raw: 0)
    public static let disabled = ToolbarVerticalBehavior(raw: 1)
}

/// What a vertical toolbar gives up first when it is short of room.
public struct ToolbarVerticalCompressionBehavior: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarVerticalCompressionBehavior(raw: 0)
    public static let prefersTabBar = ToolbarVerticalCompressionBehavior(raw: 1)
    public static let prefersToolbarItems = ToolbarVerticalCompressionBehavior(raw: 2)
}

/// Whether a view's toolbar items join the screen's toolbar or stay with the view.
public struct ToolbarContainerBehavior: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarContainerBehavior(raw: 0)
    public static let local = ToolbarContainerBehavior(raw: 1)
}

/// Where content toolbar items go.
public struct ContentToolbarPlacement: Hashable, Sendable {
    let raw: Int
    /// The bottom of a tab view's sidebar.
    public static let tabViewSidebar = ContentToolbarPlacement(raw: 0)
}

extension EnvironmentValues {
    /// The vertical edge a toolbar stands on. AndroidKit's toolbars are horizontal, so it is nil.
    public var toolbarVerticalEdge: HorizontalEdge? { nil }
}

// MARK: - View modifiers

extension View {
    /// Toolbar items people could customize: AndroidKit shows them in order.
    public func toolbar<Content: CustomizableToolbarContent>(id: String, @ToolbarContentBuilder content: () -> Content) -> some View {
        modifier(_ToolbarModifier(items: _ToolbarList.items(of: content())))
    }

    /// Removes a system item. AndroidKit adds none, so there is nothing to remove.
    public func toolbar(removing defaultItemKind: ToolbarDefaultItemKind?) -> some View { self }

    /// Shows or hides bars while this screen shows.
    public func toolbarVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        _navigationItem { controller in
            let hidden = visibility == .hidden
            for bar in bars {
                switch bar.kind {
                case .navigationBar, .automatic: controller.navigationController?.setNavigationBarHidden(hidden, animated: false)
                case .tabBar: controller.tabBarController?.tabBar.isHidden = hidden
                case .bottomBar: controller.navigationController?.setToolbarHidden(hidden, animated: false)
                case .statusBar: (controller as? _HostingSystemBarsOwner)?._systemBars.statusBarHidden = hidden
                }
            }
        }
    }

    /// Whether bars draw their background while this screen shows, as `toolbarBackground(_:for:)` with a visibility.
    public func toolbarBackgroundVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        _navigationItem { controller in _BarAppearances.setBackground(visibility, bars, of: controller) }
    }

    /// A menu that opens from the navigation title.
    public func toolbarTitleMenu<C: View>(@ViewBuilder content: () -> C) -> some View {
        let menu = content()
        return toolbar { ToolbarTitleMenu { menu } }
    }

    /// Items for the overflow menu at the trailing end of the bar.
    public func toolbarOverflowMenu<C: View>(@ViewBuilder content: () -> C) -> some View {
        let menu = content()
        return toolbar { ToolbarOverflowMenu { menu } }
    }

    /// Items for a tab view's sidebar: AndroidKit's tab views have no sidebar.
    public func contentToolbar<Content: View>(for placement: ContentToolbarPlacement, @ViewBuilder content: () -> Content) -> some View { self }
    /// Items for a tab view's sidebar: AndroidKit's tab views have no sidebar.
    public func contentToolbar<Content: ToolbarContent>(for placement: ContentToolbarPlacement, @ToolbarContentBuilder content: () -> Content) -> some View { self }

    /// Whether the view's toolbar items join the screen's toolbar: they always do in AndroidKit.
    public func toolbarContainerBehavior(_ behavior: ToolbarContainerBehavior) -> some View { self }
    /// Whether bars shrink as content scrolls: AndroidKit's bars keep their size.
    public func toolbarMinimizationBehavior(_ behavior: ToolbarMinimizationBehavior, for bars: ToolbarPlacement...) -> some View { self }
    public func toolbarMinimizationRestoration(_ restoration: ToolbarMinimizationRestoration, for bars: ToolbarPlacement...) -> some View { self }
    public func toolbarMinimizationSafeAreaAdjustment(_ adjustment: ToolbarMinimizationSafeAreaAdjustment, for bars: ToolbarPlacement...) -> some View { self }
    /// Whether a toolbar can stand on a vertical edge: AndroidKit's toolbars are horizontal.
    public func toolbarVerticalBehavior(_ behavior: ToolbarVerticalBehavior) -> some View { self }
    public func toolbarVerticalCompressionBehavior(_ behavior: ToolbarVerticalCompressionBehavior) -> some View { self }
}
