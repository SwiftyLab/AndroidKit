// List, Section and Form: rows in a scroll view, with separators, section headers and footers.
import UIKit

/// How a list looks.
public protocol ListStyle {}
public struct PlainListStyle: ListStyle { public init() {} }
public struct GroupedListStyle: ListStyle { public init() {} }
public struct InsetGroupedListStyle: ListStyle { public init() {} }
public struct InsetListStyle: ListStyle { public init() {} }
public struct SidebarListStyle: ListStyle { public init() {} }
public struct DefaultListStyle: ListStyle { public init() {} }
extension ListStyle where Self == PlainListStyle { public static var plain: PlainListStyle { .init() } }
extension ListStyle where Self == GroupedListStyle { public static var grouped: GroupedListStyle { .init() } }
extension ListStyle where Self == InsetGroupedListStyle { public static var insetGrouped: InsetGroupedListStyle { .init() } }
extension ListStyle where Self == InsetListStyle { public static var inset: InsetListStyle { .init() } }
extension ListStyle where Self == SidebarListStyle { public static var sidebar: SidebarListStyle { .init() } }
extension ListStyle where Self == DefaultListStyle { public static var automatic: DefaultListStyle { .init() } }

enum _ListGroupedKey: EnvironmentKey { static var defaultValue: Bool { true } }

extension EnvironmentValues {
    var listIsGrouped: Bool {
        get { self[_ListGroupedKey.self] }
        set { self[_ListGroupedKey.self] = newValue }
    }
}

extension View {
    /// The style of lists inside: plain lists have no section backgrounds.
    public func listStyle<S: ListStyle>(_ style: S) -> some View {
        environment(\.listIsGrouped, !(style is PlainListStyle))
    }

    /// The insets of this row in a list.
    public func listRowInsets(_ insets: EdgeInsets?) -> some View { layoutValue(key: _ListRowInsetsKey.self, value: insets) }

    /// The insets of this row in a list on `edges`, leaving its other edges as they are; nil gives those edges the
    /// default inset.
    public func listRowInsets(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        modifier(_ListRowEdgeInsetsModifier(edges: edges, length: length))
    }

    /// The background of this row in a list. AndroidKit uses it when it's a color.
    public func listRowBackground<V: View>(_ view: V?) -> some View { layoutValue(key: _ListRowBackgroundKey.self, value: view.map { $0 as any View }) }

    /// Whether this row in a list has separators.
    public func listRowSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: _ListRowSeparatorKey.self, value: visibility)
    }

    /// The color of this row's separators in a list; nil keeps the list's.
    public func listRowSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: _ListRowSeparatorTintKey.self, value: color)
    }

    /// Accepted: AndroidKit's lists draw no lines above and below sections to hide.
    public func listSectionSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View { self }

    /// The space between the rows of the lists inside; each row is then drawn apart, with its own corners in a
    /// grouped list and no separators. Nil keeps the list's own.
    public func listRowSpacing(_ spacing: CGFloat?) -> some View { environment(\._listRowSpacing, spacing) }

    /// The space after the sections inside (or after this section), in a grouped list.
    public func listSectionSpacing(_ spacing: CGFloat) -> some View { environment(\._listSectionSpacing, spacing) }

    /// How prominent the headers of the sections inside are: `.increased` draws them larger, in the primary color.
    public func headerProminence(_ prominence: Prominence) -> some View { environment(\.headerProminence, prominence) }
}

enum _ListRowSeparatorTintKey: LayoutValueKey { static let defaultValue: Color? = nil }
enum _ListRowSpacingKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }
enum _ListSectionSpacingKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }

extension EnvironmentValues {
    var _listRowSpacing: CGFloat? {
        get { self[_ListRowSpacingKey.self] }
        set { self[_ListRowSpacingKey.self] = newValue }
    }

    var _listSectionSpacing: CGFloat? {
        get { self[_ListSectionSpacingKey.self] }
        set { self[_ListSectionSpacingKey.self] = newValue }
    }
}

extension VerticalEdge {
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let top = Set(rawValue: 1)
        public static let bottom = Set(rawValue: 2)
        public static let all: Set = [.top, .bottom]
    }
}

public enum Prominence: Hashable, Sendable { case standard, increased }

enum _ListRowInsetsKey: LayoutValueKey { static let defaultValue: EdgeInsets? = nil }

/// The row insets set edge by edge, by `listRowInsets(_:_:)`: per edge, nil when unset, and `.some(nil)` for the
/// default inset.
struct _ListRowEdgeInsets {
    var top: CGFloat??
    var leading: CGFloat??
    var bottom: CGFloat??
    var trailing: CGFloat??

    func applied(to insets: EdgeInsets, defaults: EdgeInsets) -> EdgeInsets {
        var result = insets
        if let top { result.top = top ?? defaults.top }
        if let leading { result.leading = leading ?? defaults.leading }
        if let bottom { result.bottom = bottom ?? defaults.bottom }
        if let trailing { result.trailing = trailing ?? defaults.trailing }
        return result
    }
}

struct _ListRowEdgeInsetsModifier: ViewModifier, _PrimitiveModifier {
    let edges: Edge.Set
    let length: CGFloat?
    typealias Body = Never
    func makeNode() -> ViewNode { ListRowEdgeInsetsNode() }
}

/// Adds its edges to those set inside it, so `.listRowInsets(.vertical, 0).listRowInsets(.leading, 8)` sets three.
@MainActor final class ListRowEdgeInsetsNode: ModifierNode<_ListRowEdgeInsetsModifier> {
    override func layoutValue(_ key: ObjectIdentifier) -> Any? {
        let inner = child?.layoutValue(key)
        guard key == ObjectIdentifier(_ListRowEdgeInsets.self) else { return inner }
        var insets = inner as? _ListRowEdgeInsets ?? _ListRowEdgeInsets()
        let length: CGFloat?? = .some(modifier.length)
        if modifier.edges.contains(.top) { insets.top = length }
        if modifier.edges.contains(.leading) { insets.leading = length }
        if modifier.edges.contains(.bottom) { insets.bottom = length }
        if modifier.edges.contains(.trailing) { insets.trailing = length }
        return insets
    }
}
enum _ListRowBackgroundKey: LayoutValueKey { nonisolated(unsafe) static let defaultValue: (any View)? = nil }
enum _ListRowSeparatorKey: LayoutValueKey { static let defaultValue: Visibility = .automatic }

/// Rows, optionally in sections, in a scroll view.
public struct List<SelectionValue: Hashable, Content: View>: View {
    let content: Content
    @Environment(\.listIsGrouped) private var grouped

    public init(@ViewBuilder content: () -> Content) where SelectionValue == Never { self.content = content() }

    /// A list whose rows can be selected. AndroidKit doesn't track the selection.
    public init(selection: Binding<SelectionValue?>?, @ViewBuilder content: () -> Content) { self.content = content() }

    public init(selection: Binding<Set<SelectionValue>>?, @ViewBuilder content: () -> Content) { self.content = content() }

    @Environment(\._editModeBinding) private var editModeBinding
    @Environment(\.scrollContentBackgroundVisible) private var showsBackground
    @State private var ownEditMode = EditMode.inactive

    public var body: some View {
        let editMode = editModeBinding ?? $ownEditMode
        // `scrollContentBackground(.hidden)` leaves out the list's background, so what's behind it shows.
        ScrollView {
            _ListRows(content: content, grouped: grouped)
        }
        .background(showsBackground ? Color(uiColor: grouped ? .systemGroupedBackground : .systemBackground) : Color.clear)
        .environment(\._editModeBinding, editMode)
    }
}

extension List {
    // The data forms are disfavored so that a binding to a collection (itself a collection of bindings) picks the
    // binding forms, as on iOS.
    @_disfavoredOverload
    public init<Data: RandomAccessCollection, RowContent: View>(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable, SelectionValue == Never {
        content = ForEach(data, content: rowContent)
    }

    public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent>, SelectionValue == Never {
        content = ForEach(data, id: id, content: rowContent)
    }

    public init<RowContent: View>(_ data: Range<Int>, @ViewBuilder rowContent: @escaping (Int) -> RowContent)
    where Content == ForEach<Range<Int>, Int, RowContent>, SelectionValue == Never {
        content = ForEach(data, content: rowContent)
    }
}

/// A form: a grouped list of controls.
public struct Form<Content: View>: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        _StyledBody(configuration: FormStyleConfiguration(content: .init(view: content))) { AutomaticFormStyle().makeBody(configuration: $0) }
    }
}

/// Rows with an optional header and footer.
public struct Section<Parent, Content, Footer> {
    let header: Parent
    let content: Content
    let footer: Footer
    /// Whether the rows show, for a section that can be collapsed.
    var isExpanded: Binding<Bool>? = nil
}

extension Section: View, _PrimitiveView where Parent: View, Content: View, Footer: View {
    public typealias Body = Never
    func _makeNode() -> ViewNode { SectionNode() }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }

    public init(header: Parent, footer: Footer, @ViewBuilder content: () -> Content) {
        self.header = header
        self.content = content()
        self.footer = footer
    }
}

extension Section where Parent == EmptyView, Content: View, Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content) { self.init(header: EmptyView(), content: content(), footer: EmptyView()) }
}

extension Section where Parent: View, Content: View, Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) {
        self.init(header: header(), content: content(), footer: EmptyView())
    }

    public init(header: Parent, @ViewBuilder content: () -> Content) { self.init(header: header, content: content(), footer: EmptyView()) }
}

extension Section where Parent == EmptyView, Content: View, Footer: View {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(header: EmptyView(), content: content(), footer: footer())
    }

    public init(footer: Footer, @ViewBuilder content: () -> Content) { self.init(header: EmptyView(), content: content(), footer: footer) }
}

extension Section where Parent == Text, Content: View, Footer == EmptyView {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(header: Text(titleKey), content: content(), footer: EmptyView())
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(header: Text(title), content: content(), footer: EmptyView())
    }
}

protocol _SectionProtocol {
    var parts: (header: any View, content: any View, footer: any View) { get }
}

extension Section: _SectionProtocol where Parent: View, Content: View, Footer: View {
    var parts: (header: any View, content: any View, footer: any View) {
        guard let isExpanded else { return (header, content, footer) }
        let toggle = Button { isExpanded.wrappedValue.toggle() } label: {
            HStack {
                header
                Spacer(minLength: 0)
                Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right").foregroundStyle(.tint)
            }
        }
        .buttonStyle(.plain)
        return (toggle, isExpanded.wrappedValue ? content : EmptyView(), footer)
    }
}

/// A section's header with the actions `sectionActions` gave it at its trailing end.
struct _SectionHeaderWithActions: View {
    let header: AnyView
    let actions: AnyView

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            header
            Spacer(minLength: 0)
            actions
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
        }
    }
}

enum _SectionActionsKey: EnvironmentKey { static var defaultValue: AnyView? { nil } }

extension EnvironmentValues {
    /// The actions `sectionActions(content:)` gives the next section inside.
    var _sectionActions: AnyView? {
        get { self[_SectionActionsKey.self] }
        set { self[_SectionActionsKey.self] = newValue }
    }
}

/// A section: its header, rows and footer, stacked; a list lays them out as list sections.
@MainActor final class SectionNode: ViewNode {
    var header: ViewNode?
    var content: ViewNode?
    var footer: ViewNode?

    override var children: [ViewNode] { [header, content, footer].compactMap { $0 } }

    override func update(_ view: any View) {
        let parts = (view as! any _SectionProtocol).parts
        // `sectionActions` set around the section: shown at the trailing end of its header, in the tint, as iOS
        // does. The sections inside don't get them.
        let actions = environment._sectionActions
        var inner = environment
        if actions != nil { inner._sectionActions = nil }
        var headerEnv = inner
        headerEnv.font = environment.font ?? .footnote
        headerEnv.foregroundStyle = AnyShapeStyle(Color.secondary)
        var headerOnlyEnv = headerEnv
        // A theme's own section headers (Material's: 14 points medium, in primary over grouped rows), as UIKit's lists have.
        let traits = environment.traitCollection
        if let style = traits.theme._control(\.list).header {
            headerOnlyEnv.font = environment.font ?? Font(style.title._font)
            let color = environment.listIsGrouped ? style.groupedColor : style.plainColor
            headerOnlyEnv.foregroundStyle = AnyShapeStyle(Color(uiColor: color.resolved(with: traits)))
        }
        if environment.headerProminence == .increased {
            // Increased prominence: a larger header, in the primary color.
            headerOnlyEnv.font = environment.font ?? Font.title3.weight(.semibold)
            headerOnlyEnv.foregroundStyle = AnyShapeStyle(Color.primary)
        }
        var headerView = parts.header
        if let actions {
            headerView = _SectionHeaderWithActions(header: AnyView(parts.header), actions: actions)
        }
        header = reconcile(header, with: headerView, environment: headerOnlyEnv)
        content = reconcile(content, with: parts.content, environment: inner)
        footer = reconcile(footer, with: parts.footer, environment: headerEnv)
    }

    var stackItems: [ViewNode] { (header?.layoutItems ?? []) + (content?.layoutItems ?? []) + (footer?.layoutItems ?? []) }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        StackAlgorithm(axis: .vertical, spacing: nil, alignment: HorizontalAlignment.leading.key).size(proposal, stackItems)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        StackAlgorithm(axis: .vertical, spacing: nil, alignment: HorizontalAlignment.leading.key).place(in: rect, stackItems, container: container)
    }
}

/// A list's rows: sections and rows laid out in a column with insets and separators.
struct _ListRows<Content: View>: View, _PrimitiveView {
    let content: Content
    let grouped: Bool
    typealias Body = Never
    func _makeNode() -> ViewNode { ListRowsNode() }
}

protocol _ListRowsProtocol {
    var anyContent: any View { get }
    var isGrouped: Bool { get }
}

extension _ListRows: _ListRowsProtocol {
    var anyContent: any View { content }
    var isGrouped: Bool { grouped }
}

@MainActor final class ListRowsNode: SingleChildNode, _ListSwipeSource {
    private var grouped = true
    /// Views the list draws itself: row backgrounds and separators, reused in order.
    private var decorations: [_ShapeHostView] = []
    private var used = 0
    /// The views rows with swipe actions are placed in, reused in order, so a swipe moves the row and its background.
    private var swipeViews: [_SwipeRowView] = []
    private var usedSwipe = 0

    var swipeRows: [_SwipeRowView] { Array(swipeViews.prefix(usedSwipe)) }
    var isEditingRows: Bool { environment._isEditing }

    /// The view a row with swipe actions (or an `onDelete` row's Delete) is placed in, or nil for a row without any.
    private func swipeView(for node: ViewNode, container: UIView) -> _SwipeRowView? {
        let leading = node.layoutValue(ObjectIdentifier(_LeadingSwipeActions.self)) as? [_SwipeActionsSpec] ?? []
        let trailing = node.layoutValue(ObjectIdentifier(_TrailingSwipeActions.self)) as? [_SwipeActionsSpec] ?? []
        let disabled = node.layoutValue(ObjectIdentifier(_DeleteDisabledKey.self)) as? Bool ?? false
        let delete = disabled ? nil : node.layoutValue(ObjectIdentifier(_DefaultDeleteSwipeKey.self)) as? _RowDelete
        guard !leading.isEmpty || !trailing.isEmpty || delete != nil,
              let scroll = container.superview as? _ScrollHostView, scroll.contentHost === container else { return nil }
        scroll.enableSwipes(for: self)
        if usedSwipe == swipeViews.count { swipeViews.append(_SwipeRowView()) }
        let view = swipeViews[usedSwipe]
        usedSwipe += 1
        view.leading = leading
        view.trailing = trailing
        view.delete = delete?.run
        view.environment = node.environment
        return view
    }

    private enum Entry {
        case header(ViewNode)
        case row(ViewNode, last: Bool, first: Bool)
        case footer(ViewNode)
        /// The space after a section: its own `listSectionSpacing`, or nil for the list's.
        case gap(CGFloat?)
    }

    override func update(_ view: any View) {
        let rows = view as! any _ListRowsProtocol
        grouped = rows.isGrouped
        child = reconcile(child, with: rows.anyContent)
    }

    private var entries: [Entry] {
        var entries: [Entry] = []
        var loose: [ViewNode] = []
        func flushLoose() {
            for (i, row) in loose.enumerated() { entries.append(.row(row, last: i == loose.count - 1, first: i == 0)) }
            if !loose.isEmpty { entries.append(.gap(nil)) }
            loose.removeAll()
        }
        for item in child?.layoutItems ?? [] {
            if let section = item as? SectionNode {
                flushLoose()
                for header in section.header?.layoutItems ?? [] { entries.append(.header(header)) }
                let rows = section.content?.layoutItems ?? []
                for (i, row) in rows.enumerated() { entries.append(.row(row, last: i == rows.count - 1, first: i == 0)) }
                for footer in section.footer?.layoutItems ?? [] { entries.append(.footer(footer)) }
                entries.append(.gap(section.environment._listSectionSpacing))
            } else {
                loose.append(item)
            }
        }
        flushLoose()
        return entries
    }

    private var sideInset: CGFloat { grouped ? 16 : 0 }

    /// The theme's list style.
    private var listStyle: UITheme.Controls.List { environment.traitCollection.theme._control(\.list) }

    /// The gap after each row but a section's last, where the theme makes each grouped row a container of its own
    /// (Material's segmented lists), and draws no lines in its place.
    private var segmentGap: CGFloat {
        if let spacing = rowSpacing { return spacing }
        let style = listStyle
        guard grouped, let segments = style.segments, !style.showsSeparators else { return 0 }
        return segments.gap
    }

    /// The space `listRowSpacing` puts between rows, which then stand apart.
    private var rowSpacing: CGFloat? {
        guard let spacing = environment._listRowSpacing, spacing > 0 else { return nil }
        return spacing
    }

    private func insets(_ row: ViewNode) -> EdgeInsets {
        let defaults = EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
        let value = row.layoutValue(ObjectIdentifier(_ListRowInsetsKey.self)) as? EdgeInsets ?? defaults
        guard let edges = row.layoutValue(ObjectIdentifier(_ListRowEdgeInsets.self)) as? _ListRowEdgeInsets else {
            return value
        }
        return edges.applied(to: value, defaults: defaults)
    }

    private func height(_ entry: Entry, width: CGFloat) -> CGFloat {
        switch entry {
        case .header(let node), .footer(let node):
            return node.sizeThatFits(ProposedViewSize(width: max(0, width - sideInset * 2 - 32), height: nil)).height + 14
        case .row(let node, let last, _):
            return rowHeight(node, width: width) + (last ? 0 : segmentGap)
        case .gap(let spacing):
            return grouped ? spacing ?? environment._listSectionSpacing ?? 20 : 0
        }
    }

    private func rowHeight(_ node: ViewNode, width: CGFloat) -> CGFloat {
        let i = insets(node)
        let inner = node.sizeThatFits(ProposedViewSize(width: max(0, width - sideInset * 2 - i.horizontal), height: nil))
        return max(environment.defaultMinListRowHeight, inner.height + i.vertical)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : 320 } ?? 320
        return CGSize(width: width, height: entries.reduce(0) { $0 + height($1, width: width) })
    }

    /// A row's background with `top` corners and `bottom` ones: one view where they're the same, else a view for each
    /// half, as a layer has one radius.
    private func drawRowBackground(_ container: UIView, _ frame: CGRect, _ color: UIColor, top: CGFloat, bottom: CGFloat) {
        let topCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        let bottomCorners: CACornerMask = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        if top == bottom {
            decoration(container, frame, color, radius: top, corners: top > 0 ? topCorners.union(bottomCorners) : [])
            return
        }
        let half = (frame.height / 2).rounded(.down)
        decoration(container, CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: half), color,
                   radius: top, corners: top > 0 ? topCorners : [])
        decoration(container, CGRect(x: frame.minX, y: frame.minY + half, width: frame.width, height: frame.height - half), color,
                   radius: bottom, corners: bottom > 0 ? bottomCorners : [])
    }

    private func decoration(_ container: UIView, _ rect: CGRect, _ color: UIColor, radius: CGFloat = 0, corners: CACornerMask = []) {
        if used == decorations.count { decorations.append(_ShapeHostView()) }
        let view = decorations[used]
        used += 1
        view.backgroundColor = color
        let radius = corners.isEmpty ? 0 : radius
        if view.layer.cornerRadius != radius { view.layer.cornerRadius = radius }
        if view.layer.maskedCorners != corners, !corners.isEmpty { view.layer.maskedCorners = corners }
        attach(view, to: container, rect: rect)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        used = 0
        usedSwipe = 0
        let scroll = container.superview as? _ScrollHostView
        if environment._isEditing, scroll?.swipeController?.isOpen == true { scroll?.swipeController?.close(animated: false) }
        var y = rect.minY
        let traits = environment.traitCollection
        let rowBackground = (grouped ? UIColor.secondarySystemGroupedBackground : UIColor.systemBackground).resolvedColor(with: traits)
        let separator = UIColor.separator.resolvedColor(with: traits)
        let x = rect.minX + sideInset, width = rect.width - sideInset * 2
        let style = listStyle, gap = segmentGap, theme = traits.theme
        for entry in entries {
            let h = height(entry, width: rect.width)
            switch entry {
            case .header(let node), .footer(let node):
                let size = node.sizeThatFits(ProposedViewSize(width: width - 32, height: nil))
                node.place(in: CGRect(x: x + 16, y: y + 8, width: size.width, height: size.height), proposal: ProposedViewSize(width: width - 32, height: nil), container: container)
            case .row(let node, let last, let first):
                var background = rowBackground
                if let custom = node.layoutValue(ObjectIdentifier(_ListRowBackgroundKey.self)) as? (any View)?, let color = custom as? Color {
                    background = color.resolved(in: environment)
                }
                let h = h - (last ? 0 : gap)
                // An inset grouped section has the theme's corners at its ends, and a segmented one each row's own between.
                let frame = CGRect(x: x, y: y, width: width, height: h)
                let outer = grouped ? theme.shapes.radius(style.groupCorner, for: frame.size) : 0
                let inner = !grouped || gap <= 0 ? 0 : rowSpacing != nil ? outer
                    : style.segments.map { theme.shapes.radius($0.corner, for: frame.size) } ?? 0
                // A row with swipe actions goes in a view of its own, which the swipe moves with its background.
                var rowContainer = container
                var origin = CGPoint.zero
                if let swipe = swipeView(for: node, container: container) {
                    let dx = scroll?.swipeController?.displacement(for: swipe) ?? 0
                    attach(swipe, to: container, rect: frame.offsetBy(dx: dx, dy: 0))
                    host?.resetCursor(for: swipe)
                    rowContainer = swipe
                    origin = frame.origin
                }
                drawRowBackground(rowContainer, frame.offsetBy(dx: -origin.x, dy: -origin.y), background,
                                  top: first ? outer : inner, bottom: last ? outer : inner)
                let i = insets(node)
                let innerWidth = max(0, width - i.horizontal)
                let size = node.sizeThatFits(ProposedViewSize(width: innerWidth, height: nil))
                let rowY = y + i.top + max(0, (h - i.vertical - size.height) / 2)
                node.place(in: CGRect(x: x + i.leading - origin.x, y: rowY - origin.y, width: min(size.width, innerWidth), height: size.height),
                           proposal: ProposedViewSize(width: innerWidth, height: nil), container: rowContainer)
                // Lines where the theme draws them, or the app asks for them.
                let visibility = node.layoutValue(ObjectIdentifier(_ListRowSeparatorKey.self)) as? Visibility ?? .automatic
                let shows = visibility == .visible || visibility == .automatic && style.showsSeparators && rowSpacing == nil
                if !last, shows {
                    let thickness = 1 / max(environment.displayScale, 1)
                    var color = separator
                    if let tint = node.layoutValue(ObjectIdentifier(_ListRowSeparatorTintKey.self)) as? Color { color = tint.resolved(in: environment) }
                    decoration(container, CGRect(x: x + i.leading, y: y + h - thickness, width: width - i.leading, height: thickness), color)
                }
            case .gap:
                break
            }
            y += h
        }
        for view in decorations[used...] { view.removeFromSuperview() }
        for view in swipeViews[usedSwipe...] { view.removeFromSuperview() }
    }

    override func removeViews() {
        for view in decorations { view.removeFromSuperview() }
        for view in swipeViews { view.removeFromSuperview() }
    }
    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
}
