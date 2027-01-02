// Navigation titles and toolbars: set on the navigation item of the hosting controller the view is in.
import UIKit

/// Changes the navigation item, navigation controller or tab bar controller of the controller the view is in.
struct _NavigationItemModifier: ViewModifier, _PrimitiveModifier {
    let apply: @MainActor (UIViewController) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { NavigationItemNode() }
}

@MainActor final class NavigationItemNode: ModifierNode<_NavigationItemModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        if let controller = viewController { modifier.apply(controller) }
        host?.afterLayout { [weak self] in
            guard let self, self.isMounted, let controller = self.viewController else { return }
            self.modifier.apply(controller)
        }
    }
}

extension View {
    func _navigationItem(_ apply: @escaping @MainActor (UIViewController) -> Void) -> some View {
        modifier(_NavigationItemModifier(apply: apply))
    }

    /// The title of the screen this view is in, shown in the navigation bar.
    public func navigationTitle(_ title: Text) -> some View {
        _navigationItem { $0.navigationItem.title = title.plainString(in: EnvironmentValues()) }
    }

    public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View { navigationTitle(Text(titleKey)) }

    @_disfavoredOverload
    public func navigationTitle<S: StringProtocol>(_ title: S) -> some View { navigationTitle(Text(title)) }

    /// An editable title: AndroidKit shows it without editing.
    public func navigationTitle(_ title: Binding<String>) -> some View { navigationTitle(Text(title.wrappedValue)) }

    /// The subtitle of the screen this view is in, shown under the title in the navigation bar.
    public func navigationSubtitle(_ subtitle: Text) -> some View {
        _navigationItem { $0.navigationItem.subtitle = subtitle.plainString(in: EnvironmentValues()) }
    }

    public func navigationSubtitle(_ subtitleKey: LocalizedStringKey) -> some View { navigationSubtitle(Text(subtitleKey)) }

    @_disfavoredOverload
    public func navigationSubtitle<S: StringProtocol>(_ subtitle: S) -> some View { navigationSubtitle(Text(subtitle)) }

    /// How the navigation bar shows the title.
    public func navigationBarTitleDisplayMode(_ displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        _navigationItem { controller in
            controller.navigationItem.largeTitleDisplayMode = switch displayMode {
            case .automatic: .automatic
            case .inline: .never
            case .large: .always
            }
        }
    }

    public func toolbarTitleDisplayMode(_ mode: ToolbarTitleDisplayMode) -> some View {
        navigationBarTitleDisplayMode(mode == .inline ? .inline : mode == .large ? .large : .automatic)
    }

    /// Hides the navigation bar while this screen shows.
    public func navigationBarHidden(_ hidden: Bool) -> some View {
        _navigationItem { $0.navigationController?.setNavigationBarHidden(hidden, animated: false) }
    }

    /// Hides the back button.
    public func navigationBarBackButtonHidden(_ hidesBackButton: Bool = true) -> some View {
        _navigationItem { $0.navigationItem.hidesBackButton = hidesBackButton }
    }

    /// Shows or hides bars while this screen shows.
    public func toolbar(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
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

    /// The background of bars while this screen shows: the navigation bar (for `.automatic` too), the tab bar or
    /// the bottom toolbar. A color fills the bar; other styles fill it with their color, a material its blur.
    public func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> some View {
        environmentReader { environment in
            _navigationItem { controller in
                let color = AnyShapeStyle(style)._resolve(in: environment).color
                let material = style is Material
                _BarAppearances.change(bars, of: controller) { appearance in
                    if material {
                        appearance.configureWithDefaultBackground()
                    } else {
                        appearance.configureWithOpaqueBackground()
                        appearance.backgroundColor = color
                    }
                }
            }
        }
    }

    /// Whether bars draw their background while this screen shows: `.visible` draws it even where iOS leaves the
    /// navigation bar clear at the top of a scroll view, `.hidden` leaves the bar transparent.
    public func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        _navigationItem { controller in _BarAppearances.setBackground(visibility, bars, of: controller) }
    }

    /// The color scheme of bars while this screen shows: their titles and buttons take the scheme's colors, over the
    /// background `toolbarBackground` gives them.
    public func toolbarColorScheme(_ colorScheme: ColorScheme?, for bars: ToolbarPlacement...) -> some View {
        _navigationItem { controller in
            let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : colorScheme == .light ? .light : .unspecified
            let label = style == .unspecified ? UIColor.label : UIColor.label.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            _BarAppearances.change(bars, of: controller) { appearance in
                if let bar = appearance as? UINavigationBarAppearance {
                    bar.titleTextAttributes[.foregroundColor] = label
                    bar.largeTitleTextAttributes[.foregroundColor] = label
                }
            }
            if bars.isEmpty || bars.contains(where: { $0.kind == .navigationBar || $0.kind == .automatic }) {
                controller.navigationController?.navigationBar.overrideUserInterfaceStyle = style
            }
        }
    }
    public func toolbarRole(_ role: ToolbarRole) -> some View { self }
    public func navigationBarItems<L: View, T: View>(leading: L, trailing: T) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) { leading }
            ToolbarItem(placement: .topBarTrailing) { trailing }
        }
    }
    public func navigationBarItems<T: View>(trailing: T) -> some View {
        toolbar { ToolbarItem(placement: .topBarTrailing) { trailing } }
    }
    public func navigationBarItems<L: View>(leading: L) -> some View {
        toolbar { ToolbarItem(placement: .topBarLeading) { leading } }
    }

    /// Items for the navigation bar or toolbar of the screen this view is in.
    public func toolbar<Content: ToolbarContent>(@ToolbarContentBuilder content: () -> Content) -> some View {
        modifier(_ToolbarModifier(items: _ToolbarList.items(of: content())))
    }

    /// Views for the trailing end of the navigation bar.
    public func toolbar<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        modifier(_ToolbarModifier(items: [_ToolbarItemSpec(placement: .automatic, view: AnyView(content()))]))
    }
}

public enum NavigationBarItem {
    public enum TitleDisplayMode: Sendable { case automatic, inline, large }
}

public struct ToolbarTitleDisplayMode: Equatable, Sendable {
    let raw: Int
    public static let automatic = ToolbarTitleDisplayMode(raw: 0)
    public static let inline = ToolbarTitleDisplayMode(raw: 1)
    public static let large = ToolbarTitleDisplayMode(raw: 2)
    public static let inlineLarge = ToolbarTitleDisplayMode(raw: 3)
}

public struct ToolbarRole: Sendable {
    let raw: Int
    public static let automatic = ToolbarRole(raw: 0)
    public static let navigationStack = ToolbarRole(raw: 1)
    public static let browser = ToolbarRole(raw: 2)
    public static let editor = ToolbarRole(raw: 3)
}

/// A bar a toolbar modifier changes.
public struct ToolbarPlacement: Sendable {
    enum Kind: Sendable { case automatic, navigationBar, tabBar, bottomBar, statusBar }
    let kind: Kind
    public static let automatic = ToolbarPlacement(kind: .automatic)
    public static let navigationBar = ToolbarPlacement(kind: .navigationBar)
    public static let tabBar = ToolbarPlacement(kind: .tabBar)
    public static let bottomBar = ToolbarPlacement(kind: .bottomBar)
}

/// Where a toolbar item goes.
public struct ToolbarItemPlacement: Sendable, Equatable {
    enum Slot: Sendable { case leading, trailing, principal, bottom, none }
    let slot: Slot
    public static let automatic = ToolbarItemPlacement(slot: .trailing)
    public static let topBarLeading = ToolbarItemPlacement(slot: .leading)
    public static let topBarTrailing = ToolbarItemPlacement(slot: .trailing)
    public static let navigationBarLeading = ToolbarItemPlacement(slot: .leading)
    public static let navigationBarTrailing = ToolbarItemPlacement(slot: .trailing)
    public static let principal = ToolbarItemPlacement(slot: .principal)
    public static let primaryAction = ToolbarItemPlacement(slot: .trailing)
    public static let secondaryAction = ToolbarItemPlacement(slot: .trailing)
    public static let confirmationAction = ToolbarItemPlacement(slot: .trailing)
    public static let cancellationAction = ToolbarItemPlacement(slot: .leading)
    public static let destructiveAction = ToolbarItemPlacement(slot: .trailing)
    public static let navigation = ToolbarItemPlacement(slot: .leading)
    public static let bottomBar = ToolbarItemPlacement(slot: .bottom)
    public static let status = ToolbarItemPlacement(slot: .bottom)
    /// Above the keyboard: AndroidKit doesn't show these.
    public static let keyboard = ToolbarItemPlacement(slot: .none)
}

struct _ToolbarItemSpec {
    let placement: ToolbarItemPlacement
    let view: AnyView
}

/// Items for a toolbar.
@MainActor @preconcurrency
public protocol ToolbarContent {
    associatedtype Body: ToolbarContent
    @ToolbarContentBuilder var body: Body { get }
}

/// Toolbar items people can rearrange: AndroidKit shows them in order.
public protocol CustomizableToolbarContent: ToolbarContent where Body: CustomizableToolbarContent {}

extension Never: ToolbarContent, CustomizableToolbarContent {}

extension ToolbarContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

/// Toolbar items made by a builder, already collected.
public struct _ToolbarList: ToolbarContent, CustomizableToolbarContent {
    let items: [_ToolbarItemSpec]
    public typealias Body = Never

    static func items<C: ToolbarContent>(of content: C) -> [_ToolbarItemSpec] {
        if let list = content as? _ToolbarList { return list.items }
        if let item = content as? any _ToolbarItemProtocol { return item.specs }
        return items(of: content.body)
    }
}

protocol _ToolbarItemProtocol {
    var specs: [_ToolbarItemSpec] { get }
}

/// One item in a toolbar.
public struct ToolbarItem<ID, Content: View>: ToolbarContent, CustomizableToolbarContent, _ToolbarItemProtocol {
    let placement: ToolbarItemPlacement
    let content: Content
    let identifier: ID
    public typealias Body = Never

    public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) where ID == () {
        self.placement = placement
        self.content = content()
        self.identifier = ()
    }

    public init(id: String, placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) where ID == String {
        self.placement = placement
        self.content = content()
        self.identifier = id
    }

    var specs: [_ToolbarItemSpec] { [_ToolbarItemSpec(placement: placement, view: AnyView(content))] }
}

/// Several items in a toolbar, each view its own item.
public struct ToolbarItemGroup<Content: View>: ToolbarContent, _ToolbarItemProtocol {
    let placement: ToolbarItemPlacement
    let content: Content
    public typealias Body = Never

    public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.content = content()
    }

    var specs: [_ToolbarItemSpec] {
        MainActor.assumeIsolated { ViewInspection.flatten(content).map { _ToolbarItemSpec(placement: placement, view: AnyView(any: $0)) } }
    }
}

extension ToolbarContent {
    /// Whether the item shares the glass background of the items next to it on iOS 26. AndroidKit's toolbar items
    /// have no shared background.
    public func sharedBackgroundVisibility(_ visibility: Visibility) -> Self { self }
}

@resultBuilder
public enum ToolbarContentBuilder {
    public static func buildExpression<C: ToolbarContent>(_ content: C) -> _ToolbarList { _ToolbarList(items: _ToolbarList.items(of: content)) }
    public static func buildBlock(_ lists: _ToolbarList...) -> _ToolbarList { _ToolbarList(items: lists.flatMap(\.items)) }
    public static func buildOptional(_ list: _ToolbarList?) -> _ToolbarList { list ?? _ToolbarList(items: []) }
    public static func buildEither(first: _ToolbarList) -> _ToolbarList { first }
    public static func buildEither(second: _ToolbarList) -> _ToolbarList { second }
    public static func buildArray(_ lists: [_ToolbarList]) -> _ToolbarList { _ToolbarList(items: lists.flatMap(\.items)) }
    public static func buildLimitedAvailability(_ list: _ToolbarList) -> _ToolbarList { list }
}

struct _ToolbarModifier: ViewModifier, _PrimitiveModifier {
    let items: [_ToolbarItemSpec]
    typealias Body = Never
    func makeNode() -> ViewNode { ToolbarNode() }
}

/// Shows toolbar items as bar button items with SwiftUI content, kept up to date as the view updates.
///
/// Every `toolbar` modifier on a screen adds its items: a screen with a title menu, its own buttons and an
/// overflow menu shows all of them. Inner modifiers' items come first on each side.
@MainActor final class ToolbarNode: ModifierNode<_ToolbarModifier> {
    override var isTransparent: Bool { true }
    private var views: [_UIHostingView<AnyView>] = []
    private var slots: [ToolbarItemPlacement.Slot] = []
    private weak var appliedController: UIViewController?

    private struct Entry {
        weak var node: ToolbarNode?
    }

    /// The toolbar nodes that have put items on each controller's bars.
    private static var nodesByController: [ObjectIdentifier: [Entry]] = [:]

    override func didUpdateContent() {
        let items = modifier.items.filter { $0.placement.slot != .none }
        while views.count > items.count { views.removeLast() }
        for (index, item) in items.enumerated() {
            if index < views.count {
                views[index].inheritedEnvironment = environment
                views[index].rootView = item.view
                views[index].environmentDidChange()
            } else {
                let view = _UIHostingView(rootView: item.view)
                view.inheritedEnvironment = environment
                view.environmentDidChange()
                views.append(view)
            }
            let size = views[index].sizeThatFits(.zero)
            views[index].bounds.size = size
        }
        slots = items.map(\.placement.slot)
        if let controller = viewController { apply(to: controller) }
        host?.afterLayout { [weak self] in
            guard let self, self.isMounted, let controller = self.viewController else { return }
            self.apply(to: controller)
        }
    }

    override func didUnmount() {
        super.didUnmount()
        guard let controller = appliedController else { return }
        Self.nodesByController[ObjectIdentifier(controller)]?.removeAll { $0.node == nil || $0.node === self }
        Self.applyAll(to: controller)
    }

    private func apply(to controller: UIViewController) {
        if let previous = appliedController, previous !== controller {
            Self.nodesByController[ObjectIdentifier(previous)]?.removeAll { $0.node == nil || $0.node === self }
        }
        appliedController = controller
        let key = ObjectIdentifier(controller)
        var entries = Self.nodesByController[key] ?? []
        if !entries.contains(where: { $0.node === self }) { entries.append(Entry(node: self)) }
        Self.nodesByController[key] = entries
        Self.applyAll(to: controller)
    }

    /// Sets `controller`'s bar items from every toolbar node on it.
    private static func applyAll(to controller: UIViewController) {
        let key = ObjectIdentifier(controller)
        let nodes = (nodesByController[key] ?? []).compactMap(\.node)
            .filter { $0.isMounted && $0.appliedController === controller }
            .sorted { $0.depth > $1.depth }
        nodesByController[key] = nodes.isEmpty ? nil : nodes.map { Entry(node: $0) }
        nodesByController = nodesByController.filter { !$0.value.isEmpty }
        let navigationItem = controller.navigationItem
        var leading: [UIView] = [], trailing: [UIView] = [], bottom: [UIView] = []
        var principal: UIView?
        for node in nodes {
            for (slot, view) in zip(node.slots, node.views) {
                switch slot {
                case .leading: leading.append(view)
                case .trailing: trailing.append(view)
                case .bottom: bottom.append(view)
                case .principal: if principal == nil { principal = view }
                case .none: break
                }
            }
        }
        if navigationItem.leftBarButtonItems?.map(\.customView).elementsEqualIdentity(leading.map(Optional.some)) != true {
            navigationItem.leftBarButtonItems = leading.isEmpty ? nil : leading.map { UIBarButtonItem(customView: $0) }
        }
        if navigationItem.rightBarButtonItems?.map(\.customView).elementsEqualIdentity(trailing.map(Optional.some)) != true {
            navigationItem.rightBarButtonItems = trailing.isEmpty ? nil : trailing.reversed().map { UIBarButtonItem(customView: $0) }
        }
        if let principal { navigationItem.titleView = principal }
        if !bottom.isEmpty { controller.toolbarItems = bottom.map { UIBarButtonItem(customView: $0) } }
    }
}

extension Array where Element == UIView? {
    fileprivate func elementsEqualIdentity(_ other: [UIView?]) -> Bool {
        count == other.count && Set(compactMap { $0.map(ObjectIdentifier.init) }) == Set(other.compactMap { $0.map(ObjectIdentifier.init) })
    }
}

/// The appearances of the bars a screen's toolbar modifiers restyle: the navigation item's own, so other screens keep
/// theirs, and the tab bar's and bottom toolbar's.
@MainActor enum _BarAppearances {
    static func change(_ bars: [ToolbarPlacement], of controller: UIViewController, _ change: (UIBarAppearance) -> Void) {
        let kinds = bars.isEmpty ? [ToolbarPlacement.Kind.automatic] : bars.map(\.kind)
        if kinds.contains(where: { $0 == .navigationBar || $0 == .automatic }) {
            let item = controller.navigationItem
            let standard = item.standardAppearance ?? UINavigationBarAppearance()
            change(standard)
            item.standardAppearance = standard
            let edge = item.scrollEdgeAppearance ?? UINavigationBarAppearance(barAppearance: standard)
            change(edge)
            item.scrollEdgeAppearance = edge
            item.compactAppearance = standard
        }
        if kinds.contains(.tabBar), let bar = controller.tabBarController?.tabBar {
            let appearance = bar.standardAppearance
            change(appearance)
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance
        }
        if kinds.contains(.bottomBar), let bar = controller.navigationController?.toolbar {
            let appearance = bar.standardAppearance
            change(appearance)
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance
        }
    }

    static func setBackground(_ visibility: Visibility, _ bars: [ToolbarPlacement], of controller: UIViewController) {
        switch visibility {
        case .hidden:
            change(bars, of: controller) { $0.configureWithTransparentBackground() }
        case .visible:
            // The bar's background at the scroll edge too.
            change(bars, of: controller) { appearance in
                if appearance.backgroundColor == nil, appearance.backgroundEffect == nil { appearance.configureWithDefaultBackground() }
            }
        default:
            break
        }
    }
}
