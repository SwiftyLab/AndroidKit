// Context menus: a long press (or a secondary click) on the view shows its menu items in UIKit's context menu, with
// the preview, when there is one, above them.
import UIKit

/// A context menu's items, for `contextMenu(_:)`.
public struct ContextMenu<MenuItems> where MenuItems: View {
    let menuItems: MenuItems

    public init(@ContentBuilder menuItems: () -> MenuItems) { self.menuItems = menuItems() }
}

extension View {
    /// Shows `menuItems` (buttons, menus, sections and dividers) in a menu when the view is long-pressed.
    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View {
        modifier(_ContextMenuModifier(menuItems: menuItems(), preview: nil))
    }

    /// As `contextMenu(menuItems:)`, showing `preview` above the menu in place of the view.
    public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View {
        modifier(_ContextMenuModifier(menuItems: menuItems(), preview: AnyView(preview())))
    }

    /// The items of `contextMenu` in a menu when the view is long-pressed; nil shows none.
    public func contextMenu<MenuItems: View>(_ contextMenu: ContextMenu<MenuItems>?) -> some View {
        modifier(_ContextMenuModifier(menuItems: contextMenu?.menuItems, preview: nil))
    }
}

struct _ContextMenuModifier: ViewModifier, _PrimitiveModifier {
    let menuItems: (any View)?
    let preview: AnyView?
    typealias Body = Never
    func makeNode() -> ViewNode { ContextMenuNode() }
}

/// Adds a context menu interaction to the view that wraps the content while there are items to show.
@MainActor final class ContextMenuNode: EffectNode<_ContextMenuModifier> {
    private let delegate = _ContextMenuDelegate()
    private var interaction: UIContextMenuInteraction?

    override func applyEffect(to view: _SwiftUIContainerView) {
        let environment = self.environment
        guard let items = modifier.menuItems, environment.isEnabled else {
            if let interaction { view.removeInteraction(interaction) }
            interaction = nil
            return
        }
        // Made when the menu opens, so it shows the items as they are then.
        delegate.menu = { makeMenu("", items, environment: environment) }
        delegate.preview = modifier.preview.map { preview in { UIHostingController(rootView: preview.environment(\.self, environment)) } }
        if interaction == nil {
            let made = UIContextMenuInteraction(delegate: delegate)
            view.addInteraction(made)
            interaction = made
        }
    }
}

@MainActor final class _ContextMenuDelegate: NSObject, UIContextMenuInteractionDelegate {
    var menu: (@MainActor () -> UIMenu)?
    var preview: (@MainActor () -> UIViewController)?

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard let menu = menu?(), !menu.children.isEmpty else { return nil }
        let preview = self.preview
        return UIContextMenuConfiguration(identifier: nil, previewProvider: preview.map { make in { MainActor.assumeIsolated { make() } } }, actionProvider: { _ in menu })
    }
}
