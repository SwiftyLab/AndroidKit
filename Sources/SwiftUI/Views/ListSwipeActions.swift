// Swipe actions on list rows: the buttons of `swipeActions(edge:allowsFullSwipe:content:)`, and the Delete action of
// rows with `onDelete`, revealed by swiping the row sideways with UIKit's swipe controller, as a table's rows are.
import UIKit

/// One `swipeActions` modifier: its buttons, whether a full swipe runs the first, and who hears it open and close.
struct _SwipeActionsSpec {
    let content: any View
    let allowsFullSwipe: Bool
    let onPresentationChanged: ((Bool) -> Void)?
}

/// The `swipeActions` modifiers on a row's leading edge (the layout value a row gives its list).
enum _LeadingSwipeActions {}
/// The `swipeActions` modifiers on a row's trailing edge.
enum _TrailingSwipeActions {}

/// The Delete a row of `onDelete` offers as its trailing swipe action when it has none of its own.
enum _DefaultDeleteSwipeKey: LayoutValueKey { static let defaultValue: _RowDelete? = nil }

struct _RowDelete: @unchecked Sendable {
    let run: @MainActor () -> Void
}
/// Whether `deleteDisabled(true)` took a row's Delete away.
enum _DeleteDisabledKey: LayoutValueKey { static let defaultValue = false }
/// Whether `moveDisabled(true)` took a row's move buttons away.
enum _MoveDisabledKey: LayoutValueKey { static let defaultValue = false }

struct _SwipeActionsModifier: ViewModifier, _PrimitiveModifier {
    let edge: HorizontalEdge
    let spec: _SwipeActionsSpec
    typealias Body = Never
    func makeNode() -> ViewNode { SwipeActionsNode() }
}

/// Adds its actions to those of the modifiers inside, for the same edge.
@MainActor final class SwipeActionsNode: ModifierNode<_SwipeActionsModifier> {
    override func layoutValue(_ key: ObjectIdentifier) -> Any? {
        let inner = child?.layoutValue(key)
        let mine = ObjectIdentifier(modifier.edge == .leading ? _LeadingSwipeActions.self : _TrailingSwipeActions.self)
        guard key == mine else { return inner }
        return (inner as? [_SwipeActionsSpec] ?? []) + [modifier.spec]
    }
}

extension View {
    /// Buttons revealed by swiping this list row from `edge`: red for a destructive role, otherwise gray or the
    /// button's `tint`. A swipe far enough across runs the first button when `allowsFullSwipe` is true.
    public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
        modifier(_SwipeActionsModifier(edge: edge, spec: _SwipeActionsSpec(content: content(), allowsFullSwipe: allowsFullSwipe,
                                                                             onPresentationChanged: nil)))
    }

    /// As `swipeActions(edge:allowsFullSwipe:content:)`, calling `onPresentationChanged` with true when the actions
    /// are revealed and false when the row closes again.
    public func swipeActions(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> some View,
                             onPresentationChanged: @escaping (Bool) -> Void) -> some View {
        modifier(_SwipeActionsModifier(edge: edge, spec: _SwipeActionsSpec(content: content(), allowsFullSwipe: allowsFullSwipe,
                                                                             onPresentationChanged: onPresentationChanged)))
    }

    /// Whether this row of an `onDelete` list can be deleted: a disabled row has no Delete to swipe to, and no delete
    /// button in edit mode.
    public func deleteDisabled(_ isDisabled: Bool) -> some View { layoutValue(key: _DeleteDisabledKey.self, value: isDisabled) }

    /// Whether this row of an `onMove` list can be moved: a disabled row has no move buttons in edit mode.
    public func moveDisabled(_ isDisabled: Bool) -> some View { layoutValue(key: _MoveDisabledKey.self, value: isDisabled) }
}

extension ViewInspection {
    /// The environment `view`'s own environment modifiers (`tint`, `disabled`, …) give it, from `base`.
    static func environment(of view: any View, in base: EnvironmentValues) -> EnvironmentValues {
        var environment = base
        var view = view
        while let modified = view as? any _AnyModifiedContent, let content = modified._anyContent as? any View {
            (modified._anyModifier as? _EnvironmentModifier)?.transform(&environment)
            if let disabled = modified._anyModifier as? _DisabledModifier, disabled.disabled { environment.isEnabled = false }
            view = content
        }
        return environment
    }

    /// The value a `layoutValue(key:value:)` in `view`'s own modifiers gives `key`.
    static func layoutValue<K: LayoutValueKey>(_ key: K.Type, in view: any View) -> K.Value? {
        var view = view
        while let modified = view as? any _AnyModifiedContent, let content = modified._anyContent as? any View {
            if let layout = modified._anyModifier as? _LayoutValueModifier, layout.key == ObjectIdentifier(key) { return layout.value as? K.Value }
            view = content
        }
        return nil
    }

    /// The buttons in `view` as swipe actions: title (or, for a label with an icon, the icon alone, as iOS shows it),
    /// destructive style for the destructive role, and the button's tint as its color.
    static func contextualActions(in view: any View, environment: EnvironmentValues) -> [UIContextualAction] {
        flatten(view).compactMap { view -> UIContextualAction? in
            let env = ViewInspection.environment(of: view, in: environment)
            guard let button = unmodified(view) as? any _ButtonProtocol, env.isEnabled else { return nil }
            let title = text(in: button.anyLabel, environment: env)
            let image = ViewInspection.image(in: button.anyLabel, environment: env)
            let run = button.anyAction
            let action = UIContextualAction(style: button.anyRole == .destructive ? .destructive : .normal,
                                            title: image == nil ? title : nil) { _, _, done in
                run()
                done(true)
            }
            action.image = image?.withRenderingMode(.alwaysTemplate)
            action.accessibilityLabel = title
            if let tint = env.tint { action.backgroundColor = tint._resolve(in: env).color }
            return action
        }
    }
}

/// A list row that can be swiped: its background and content, moved together by the swipe.
@MainActor final class _SwipeRowView: _SwiftUIContainerView {
    /// The row's actions, read when a swipe starts.
    var leading: [_SwipeActionsSpec] = []
    var trailing: [_SwipeActionsSpec] = []
    var delete: (@MainActor () -> Void)?
    var environment = EnvironmentValues()

    func configuration(leading: Bool) -> UISwipeActionsConfiguration? {
        let specs = leading ? self.leading : trailing
        if specs.isEmpty {
            // Rows of `onDelete` have Delete at their trailing edge, as on iOS, unless they have actions of their own.
            guard !leading, let delete else { return nil }
            let action = UIContextualAction(style: .destructive, title: "Delete") { _, _, done in
                delete()
                done(true)
            }
            return UISwipeActionsConfiguration(actions: [action])
        }
        let actions = specs.flatMap { ViewInspection.contextualActions(in: $0.content, environment: environment) }
        guard !actions.isEmpty else { return nil }
        let configuration = UISwipeActionsConfiguration(actions: actions)
        configuration.performsFirstActionWithFullSwipe = specs.allSatisfy(\.allowsFullSwipe)
        return configuration
    }

    func presentationChanged(_ shown: Bool, leading: Bool) {
        for spec in leading ? self.leading : trailing { spec.onPresentationChanged?(shown) }
    }

    /// Which edge's actions show now.
    var openLeading: Bool?
}

/// The list's rows a swipe can move, for the scroll view that the swipe controller watches.
@MainActor protocol _ListSwipeSource: AnyObject {
    /// The swipeable rows, top to bottom.
    var swipeRows: [_SwipeRowView] { get }
    var isEditingRows: Bool { get }
}

extension _ScrollHostView: _UISwipeActionsOwner {
    package func _swipeConfiguration(at indexPath: IndexPath, leading: Bool) -> UISwipeActionsConfiguration? {
        guard let source = swipeSource, !source.isEditingRows, indexPath.row < source.swipeRows.count else { return nil }
        let row = source.swipeRows[indexPath.row]
        let configuration = row.configuration(leading: leading)
        if configuration != nil { row.openLeading = leading }
        return configuration
    }

    package func _swipeIndexPath(at point: CGPoint) -> IndexPath? {
        guard let rows = swipeSource?.swipeRows else { return nil }
        for (index, row) in rows.enumerated() where row.window != nil {
            let displacement = swipeController?.displacement(for: row) ?? 0
            if row.convert(row.bounds, to: self).offsetBy(dx: -displacement, dy: 0).contains(point) { return IndexPath(row: index, section: 0) }
        }
        return nil
    }

    package func _swipeCell(at indexPath: IndexPath) -> UIView? {
        guard let rows = swipeSource?.swipeRows, indexPath.row < rows.count else { return nil }
        return rows[indexPath.row]
    }

    package func _swipeStateDidChange(_ cell: UIView, swiped: Bool) {
        guard let row = cell as? _SwipeRowView, let leading = row.openLeading else { return }
        if !swiped { row.openLeading = nil }
        row.presentationChanged(swiped, leading: leading)
        if !swiped { setNeedsLayout() }
    }
}
