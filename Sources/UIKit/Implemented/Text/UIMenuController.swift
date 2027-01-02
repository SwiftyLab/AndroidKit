import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// The deprecated edit menu API, shown with the same menu bar as UIEditMenuInteraction. Its custom items join
// the text controls' edit menus too, as on iOS. Without ObjC, an item's action reaches a responder that adopts
// SelectorPerforming (the default `canPerformAction(_:withSender:)` offers every action to those).

/// A custom item in the edit menu.
@preconcurrency @MainActor open class UIMenuItem: NSObject {
    open var title: String
    open var action: Selector

    public init(title: String, action: Selector) {
        self.title = title
        self.action = action
        super.init()
    }

    public override init() {
        title = ""
        action = Selector("")
        super.init()
    }

    // MARK: @generated stubs begin UIMenuItem
    // MARK: @generated stubs end
}

/// The edit menu, shown over a target rect in a view.
@preconcurrency @MainActor open class UIMenuController: NSObject {
    private static let _shared = UIMenuController()
    open class var shared: UIMenuController { _shared }

    open var menuItems: [UIMenuItem]?
    open var arrowDirection: UIMenuController.ArrowDirection = .default
    private weak var targetView: UIView?
    private var targetRect: CGRect = .zero
    private var menuView: _EditMenuView?

    /// The menu's frame in the screen's coordinates, or zero while it's hidden.
    open var menuFrame: CGRect {
        guard let menuView, !menuView.isDismissing, menuView.window != nil else { return .zero }
        return menuView.convert(menuView.bounds, to: nil)
    }

    open var isMenuVisible: Bool {
        get { menuView.map { !$0.isDismissing } ?? false }
        set { setMenuVisible(newValue, animated: false) }
    }

    open func setTargetRect(_ targetRect: CGRect, in targetView: UIView) {
        self.targetRect = targetRect
        self.targetView = targetView
    }

    open func setMenuVisible(_ menuVisible: Bool, animated: Bool) {
        if menuVisible {
            guard let targetView else { return }
            showMenu(from: targetView, rect: targetRect)
        } else {
            menuView?.dismiss(animated: animated)
        }
    }

    /// Shows the actions the first responder can perform, standard edit actions first, then `menuItems`.
    open func showMenu(from targetView: UIView, rect targetRect: CGRect) {
        setTargetRect(targetRect, in: targetView)
        guard let window = targetView.window else { return }
        let responder: UIResponder = UIResponder._firstResponder ?? targetView
        let menu = Self._menu(for: responder, sender: self)
        guard !_EditMenuView.leaves(of: menu).isEmpty else { return }
        if let old = menuView { old.didDismiss = nil; old.dismiss(animated: false) }
        let center = NotificationCenter.default
        center.post(name: Self.willShowMenuNotification, object: self)
        let arrow: UIEditMenuArrowDirection = switch arrowDirection {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        default: .automatic
        }
        let view = _EditMenuView(menu: menu, target: targetView.convert(targetRect, to: window), in: window, preferredArrow: arrow)
        view.responderView = responder
        view.sender = self
        view.willDismiss = { [weak self] in
            guard let self else { return }
            NotificationCenter.default.post(name: Self.willHideMenuNotification, object: self)
        }
        view.didDismiss = { [weak self, weak view] in
            guard let self, self.menuView === view else { return }
            self.menuView = nil
            NotificationCenter.default.post(name: Self.didHideMenuNotification, object: self)
        }
        menuView = view
        view.present()
        center.post(name: Self.didShowMenuNotification, object: self)
        center.post(name: Self.menuFrameDidChangeNotification, object: self)
    }

    open func hideMenu() { menuView?.dismiss(animated: true) }

    open func hideMenu(from targetView: UIView) { hideMenu() }

    /// Shows the menu again with the actions the responders can perform now.
    open func update() {
        guard isMenuVisible, let targetView else { return }
        showMenu(from: targetView, rect: targetRect)
    }

    /// The standard edit actions and custom items `responder` can perform.
    static func _menu(for responder: UIResponder, sender: Any?) -> UIMenu {
        _StandardEditAction.suggestedMenu(for: responder)
    }

    /// The custom items' commands the responder chain from `responder` can perform.
    static func _customCommands(for responder: UIResponder) -> [UIMenuElement] {
        (_shared.menuItems ?? []).compactMap { item in
            responder.target(forAction: item.action, withSender: _shared) != nil ? UICommand(title: item.title, action: item.action) : nil
        }
    }

    // MARK: @generated stubs begin UIMenuController
    nonisolated public static let didHideMenuNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIMenuControllerDidHideMenuNotification")
    nonisolated public static let didShowMenuNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIMenuControllerDidShowMenuNotification")
    nonisolated public static let menuFrameDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIMenuControllerMenuFrameDidChangeNotification")
    nonisolated public static let willHideMenuNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIMenuControllerWillHideMenuNotification")
    nonisolated public static let willShowMenuNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIMenuControllerWillShowMenuNotification")
    // MARK: @generated stubs end
}
