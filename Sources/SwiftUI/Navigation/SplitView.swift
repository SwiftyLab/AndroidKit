// NavigationSplitView: columns side by side in a regular-width window, collapsed into one navigation stack in a
// compact one, as an iPhone shows it. Also the older navigation links that push through a tag and a selection.
import UIKit

/// Which columns of a split view show.
public struct NavigationSplitViewVisibility: Equatable, Codable, Sendable {
    let raw: Int
    public static var detailOnly: NavigationSplitViewVisibility { NavigationSplitViewVisibility(raw: 1) }
    public static var doubleColumn: NavigationSplitViewVisibility { NavigationSplitViewVisibility(raw: 2) }
    public static var all: NavigationSplitViewVisibility { NavigationSplitViewVisibility(raw: 3) }
    public static var automatic: NavigationSplitViewVisibility { NavigationSplitViewVisibility(raw: 0) }

    public static func == (lhs: NavigationSplitViewVisibility, rhs: NavigationSplitViewVisibility) -> Bool { lhs.raw == rhs.raw }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(["automatic", "detailOnly", "doubleColumn", "all"][raw])
    }

    public init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        raw = ["automatic", "detailOnly", "doubleColumn", "all"].firstIndex(of: name) ?? 0
    }

    init(raw: Int) { self.raw = raw }
}

/// A column of a split view.
public struct NavigationSplitViewColumn: Hashable, Sendable {
    let raw: Int
    public static var sidebar: NavigationSplitViewColumn { NavigationSplitViewColumn(raw: 0) }
    public static var content: NavigationSplitViewColumn { NavigationSplitViewColumn(raw: 1) }
    public static var detail: NavigationSplitViewColumn { NavigationSplitViewColumn(raw: 2) }

    public static func == (a: NavigationSplitViewColumn, b: NavigationSplitViewColumn) -> Bool { a.raw == b.raw }
    public func hash(into hasher: inout Hasher) { hasher.combine(raw) }
}

/// The look of a split view: how the columns share a regular-width window.
@MainActor @preconcurrency
public protocol NavigationSplitViewStyle {
    associatedtype Body: View
    typealias Configuration = NavigationSplitViewStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a split view style lays out.
public struct NavigationSplitViewStyleConfiguration {
    let content: AnyView
}

/// The split view's own look: `.balanced` on Android.
@MainActor @preconcurrency
public struct AutomaticNavigationSplitViewStyle: NavigationSplitViewStyle {
    @MainActor @preconcurrency public init() {}
    @MainActor @preconcurrency public func makeBody(configuration: AutomaticNavigationSplitViewStyle.Configuration) -> some View { configuration.content }
}

/// Columns that share the window's width, narrowing the detail to fit the sidebar.
@MainActor @preconcurrency
public struct BalancedNavigationSplitViewStyle: NavigationSplitViewStyle {
    @MainActor @preconcurrency public init() {}
    @MainActor @preconcurrency public func makeBody(configuration: BalancedNavigationSplitViewStyle.Configuration) -> some View { configuration.content }
}

/// A detail column that keeps the window's width, with the sidebar over it.
@MainActor @preconcurrency
public struct ProminentDetailNavigationSplitViewStyle: NavigationSplitViewStyle {
    @MainActor @preconcurrency public init() {}
    @MainActor @preconcurrency public func makeBody(configuration: ProminentDetailNavigationSplitViewStyle.Configuration) -> some View { configuration.content }
}

extension NavigationSplitViewStyle where Self == AutomaticNavigationSplitViewStyle {
    @MainActor @preconcurrency public static var automatic: AutomaticNavigationSplitViewStyle { AutomaticNavigationSplitViewStyle() }
}

extension NavigationSplitViewStyle where Self == BalancedNavigationSplitViewStyle {
    @MainActor @preconcurrency public static var balanced: BalancedNavigationSplitViewStyle { BalancedNavigationSplitViewStyle() }
}

extension NavigationSplitViewStyle where Self == ProminentDetailNavigationSplitViewStyle {
    @MainActor @preconcurrency public static var prominentDetail: ProminentDetailNavigationSplitViewStyle { ProminentDetailNavigationSplitViewStyle() }
}

enum _NavigationSplitViewProminentKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    var navigationSplitViewProminentDetail: Bool {
        get { self[_NavigationSplitViewProminentKey.self] }
        set { self[_NavigationSplitViewProminentKey.self] = newValue }
    }
}

extension View {
    /// The look of the split views inside.
    public func navigationSplitViewStyle<S>(_ style: S) -> some View where S: NavigationSplitViewStyle {
        environment(\.navigationSplitViewProminentDetail, S.self == ProminentDetailNavigationSplitViewStyle.self)
    }

    /// The width of the split view column this view is the root of, in a regular-width window.
    public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View {
        preference(key: _NavigationSplitViewColumnWidthKey.self, value: width)
    }

    /// The width of the split view column this view is the root of: AndroidKit uses the ideal width.
    public func navigationSplitViewColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View {
        preference(key: _NavigationSplitViewColumnWidthKey.self, value: Swift.min(Swift.max(ideal, min ?? ideal), max ?? ideal))
    }
}

struct _NavigationSplitViewColumnWidthKey: PreferenceKey {
    static var defaultValue: CGFloat? { nil }
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// Two or three columns: a sidebar, an optional content column, and the detail.
///
/// In a compact-width window (a phone), the columns collapse into one navigation stack whose root is the
/// `preferredCompactColumn` (the sidebar, unless it says otherwise, or the detail when `columnVisibility` is
/// `.detailOnly`); links in it push as in a `NavigationStack`. In a regular-width window the visible columns sit
/// side by side, each a navigation stack of its own.
nonisolated public struct NavigationSplitView<Sidebar, Content, Detail>: View where Sidebar: View, Content: View, Detail: View {
    let sidebar: Sidebar
    let content: Content?
    let detail: Detail
    let columnVisibility: Binding<NavigationSplitViewVisibility>?
    let preferredCompactColumn: Binding<NavigationSplitViewColumn>?

    nonisolated init(sidebar: Sidebar, content: Content?, detail: Detail, columnVisibility: Binding<NavigationSplitViewVisibility>?,
                     preferredCompactColumn: Binding<NavigationSplitViewColumn>?) {
        self.sidebar = sidebar
        self.content = content
        self.detail = detail
        self.columnVisibility = columnVisibility
        self.preferredCompactColumn = preferredCompactColumn
    }

    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar: sidebar(), content: content(), detail: detail(), columnVisibility: nil, preferredCompactColumn: nil)
    }

    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar: sidebar(), content: content(), detail: detail(), columnVisibility: columnVisibility, preferredCompactColumn: nil)
    }

    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(sidebar: sidebar(), content: nil, detail: detail(), columnVisibility: nil, preferredCompactColumn: nil)
    }

    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(sidebar: sidebar(), content: nil, detail: detail(), columnVisibility: columnVisibility, preferredCompactColumn: nil)
    }

    nonisolated public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar: sidebar(), content: content(), detail: detail(), columnVisibility: nil, preferredCompactColumn: preferredCompactColumn)
    }

    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>,
                            @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar: sidebar(), content: content(), detail: detail(), columnVisibility: columnVisibility,
                  preferredCompactColumn: preferredCompactColumn)
    }

    nonisolated public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(sidebar: sidebar(), content: nil, detail: detail(), columnVisibility: nil, preferredCompactColumn: preferredCompactColumn)
    }

    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>,
                            @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(sidebar: sidebar(), content: nil, detail: detail(), columnVisibility: columnVisibility,
                  preferredCompactColumn: preferredCompactColumn)
    }

    @MainActor public var body: some View {
        _NavigationSplitViewBody(sidebar: AnyView(sidebar), content: content.map { AnyView($0) }, detail: AnyView(detail),
                                 columnVisibility: columnVisibility, preferredCompactColumn: preferredCompactColumn)
    }
}

/// The split view's layout, which depends on the size class.
struct _NavigationSplitViewBody: View {
    let sidebar: AnyView
    let content: AnyView?
    let detail: AnyView
    let columnVisibility: Binding<NavigationSplitViewVisibility>?
    let preferredCompactColumn: Binding<NavigationSplitViewColumn>?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var sidebarWidth: CGFloat?
    @State private var contentWidth: CGFloat?

    /// The column a compact split view shows at the root of its stack.
    var compactRoot: NavigationSplitViewColumn {
        if let column = preferredCompactColumn?.wrappedValue { return column }
        if columnVisibility?.wrappedValue == .detailOnly { return .detail }
        return .sidebar
    }

    var body: some View {
        if sizeClass == .regular {
            let visibility = columnVisibility?.wrappedValue ?? .automatic
            HStack(spacing: 0) {
                if visibility != .detailOnly {
                    NavigationStack { sidebar }
                        .onPreferenceChange(_NavigationSplitViewColumnWidthKey.self) { sidebarWidth = $0 }
                        .frame(width: sidebarWidth ?? 320)
                    Divider()
                }
                if let content, visibility == .all || visibility == .automatic {
                    NavigationStack { content }
                        .onPreferenceChange(_NavigationSplitViewColumnWidthKey.self) { contentWidth = $0 }
                        .frame(width: contentWidth ?? 320)
                    Divider()
                }
                NavigationStack { detail }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            switch compactRoot {
            case .detail: NavigationStack { detail }
            case .content where content != nil: NavigationStack { content! }
            default: NavigationStack { sidebar }
            }
        }
    }
}

// MARK: Older navigation views and links

/// Columns of navigation views, as in a split view: AndroidKit shows a stack.
@available(*, deprecated, message: "replace styled NavigationView with NavigationSplitView")
public struct ColumnNavigationViewStyle: NavigationViewStyle {}

/// Two columns of navigation views: AndroidKit shows a stack.
@available(*, deprecated, message: "replace styled NavigationView with NavigationSplitView")
public struct DoubleColumnNavigationViewStyle: NavigationViewStyle {
    public init() {}
}

@available(*, deprecated, message: "replace styled NavigationView with NavigationSplitView")
extension NavigationViewStyle where Self == ColumnNavigationViewStyle {
    public static var columns: ColumnNavigationViewStyle { ColumnNavigationViewStyle() }
}

extension NavigationLink {
    /// Whether the link's destination shows in the detail column of a split view: in a stack it's pushed either way.
    public func isDetailLink(_ isDetailLink: Bool) -> some View { self }

    /// A link pushed while `selection` is `tag`, which tapping it sets.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init<V>(destination: Destination, tag: V, selection: Binding<V?>, @ViewBuilder label: () -> Label) where V: Hashable {
        self.init(destination: destination, isActive: _NavigationTagBinding.make(tag: tag, selection: selection), label: label)
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init(isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.init(destination: destination(), isActive: isActive, label: label)
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init<V>(tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) where V: Hashable {
        self.init(destination: destination(), isActive: _NavigationTagBinding.make(tag: tag, selection: selection), label: label)
    }
}

extension NavigationLink where Label == Text {
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init(_ titleKey: LocalizedStringKey, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) {
        self.init(destination: destination(), isActive: isActive) { Text(titleKey) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    @_disfavoredOverload
    public init<S>(_ title: S, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) where S: StringProtocol {
        self.init(destination: destination(), isActive: isActive) { Text(title) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init<V>(_ titleKey: LocalizedStringKey, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) where V: Hashable {
        self.init(destination: destination(), isActive: _NavigationTagBinding.make(tag: tag, selection: selection)) { Text(titleKey) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    @_disfavoredOverload
    public init<S, V>(_ title: S, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) where S: StringProtocol, V: Hashable {
        self.init(destination: destination(), isActive: _NavigationTagBinding.make(tag: tag, selection: selection)) { Text(title) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init(_ titleKey: LocalizedStringKey, destination: Destination, isActive: Binding<Bool>) {
        self.init(destination: destination, isActive: isActive) { Text(titleKey) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    @_disfavoredOverload
    public init<S>(_ title: S, destination: Destination, isActive: Binding<Bool>) where S: StringProtocol {
        self.init(destination: destination, isActive: isActive) { Text(title) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    public init<V>(_ titleKey: LocalizedStringKey, destination: Destination, tag: V, selection: Binding<V?>) where V: Hashable {
        self.init(destination: destination, isActive: _NavigationTagBinding.make(tag: tag, selection: selection)) { Text(titleKey) }
    }

    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:), inside a NavigationStack or NavigationSplitView")
    @_disfavoredOverload
    public init<S, V>(_ title: S, destination: Destination, tag: V, selection: Binding<V?>) where S: StringProtocol, V: Hashable {
        self.init(destination: destination, isActive: _NavigationTagBinding.make(tag: tag, selection: selection)) { Text(title) }
    }
}

enum _NavigationTagBinding {
    /// True while `selection` is `tag`; setting it selects the tag, clearing it clears the selection if it's the tag.
    static func make<V: Hashable>(tag: V, selection: Binding<V?>) -> Binding<Bool> {
        Binding(get: { selection.wrappedValue == tag }, set: { active in
            if active {
                selection.wrappedValue = tag
            } else if selection.wrappedValue == tag {
                selection.wrappedValue = nil
            }
        })
    }
}

extension View {
    /// The title of the screen this view is in.
    @available(*, deprecated, renamed: "navigationTitle(_:)")
    public func navigationBarTitle(_ title: Text) -> some View { navigationTitle(title) }

    @available(*, deprecated, renamed: "navigationTitle(_:)")
    public func navigationBarTitle(_ titleKey: LocalizedStringKey) -> some View { navigationTitle(titleKey) }

    @available(*, deprecated, renamed: "navigationTitle(_:)")
    @_disfavoredOverload
    public func navigationBarTitle<S>(_ title: S) -> some View where S: StringProtocol { navigationTitle(title) }

    /// The title of the screen this view is in, and how the navigation bar shows it.
    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    public func navigationBarTitle(_ title: Text, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(displayMode)
    }

    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    public func navigationBarTitle(_ titleKey: LocalizedStringKey, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        navigationTitle(titleKey).navigationBarTitleDisplayMode(displayMode)
    }

    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    @_disfavoredOverload
    public func navigationBarTitle<S>(_ title: S, displayMode: NavigationBarItem.TitleDisplayMode) -> some View where S: StringProtocol {
        navigationTitle(title).navigationBarTitleDisplayMode(displayMode)
    }
}
