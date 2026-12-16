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

// UIResponderStandardEditActions: the edit menu's Cut, Copy, Paste, Select, Select All and Delete, and the
// keyboard shortcuts that send them. Android has no ObjC runtime to call a method by its selector, so these
// selectors map to UIResponder's overridable methods here.

@MainActor enum _StandardEditAction {
    static let cut: Selector = "cut:"
    static let copy: Selector = "copy:"
    static let paste: Selector = "paste:"
    static let select: Selector = "select:"
    static let selectAll: Selector = "selectAll:"
    static let delete: Selector = "delete:"

    /// In the order iOS's edit menu shows them. Delete is a Mac (and hardware keyboard) action; the touch
    /// edit menu leaves it out.
    static let menuOrder: [(Selector, String)] = [
        (cut, "Cut"), (copy, "Copy"), (paste, "Paste"), (select, "Select"), (selectAll, "Select All"),
    ]

    static func isStandard(_ action: Selector) -> Bool {
        [cut, copy, paste, select, selectAll, delete].contains(action)
    }

    /// Calls the responder's method for a standard edit action; false for any other selector.
    @discardableResult
    static func perform(_ action: Selector, on responder: UIResponder, sender: Any?) -> Bool {
        switch action {
        case cut: responder.cut(sender)
        case copy: responder.copy(sender)
        case paste: responder.paste(sender)
        case select: responder.select(sender)
        case selectAll: responder.selectAll(sender)
        case delete: responder.delete(sender)
        default: return _TextFormatting.perform(action, on: responder, sender: sender)
        }
        return true
    }

    /// The edit menu's suggested actions from a responder: the standard edit actions its responder chain can
    /// perform, as commands in an inline menu (`UIMenu.Identifier.standardEdit`).
    static func suggestedMenu(for responder: UIResponder) -> UIMenu {
        var commands: [UIMenuElement] = []
        for (action, title) in menuOrder where responder.target(forAction: action, withSender: nil) != nil {
            commands.append(UICommand(title: title, action: action))
        }
        commands += UIMenuController._customCommands(for: responder)
        return UIMenu(title: "", identifier: .standardEdit, options: .displayInline, children: commands)
    }

    /// Whether a text control can perform a standard edit action now.
    static func textCanPerform(_ action: Selector, editor: _TextEditor, isSecure: Bool) -> Bool? {
        let selected = editor.selection.length > 0
        switch action {
        case cut: return editor.isEditable && selected && !isSecure
        case copy: return selected && !isSecure
        case paste: return editor.isEditable && UIPasteboard.general.hasStrings
        case select: return !selected && editor.length > 0 && !isSecure
        case selectAll: return editor.length > 0 && editor.selection.length < editor.length
        case delete: return editor.isEditable && selected
        default: return nil
        }
    }
}

extension UIApplication {
    /// `UIApplication.shared.sendAction(_:to:from:for:)`, also before an app object exists (in tests): the
    /// action goes to the target, or up the responder chain from the sender or the first responder.
    @discardableResult
    static func _sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
        if let app = _shared { return app.sendAction(action, to: target, from: sender, for: nil) }
        let start: UIResponder? = (sender as? UIResponder) ?? UIResponder._firstResponder
        guard let receiver = target ?? start?.target(forAction: action, withSender: sender) else { return false }
        if let performer = receiver as? SelectorPerforming {
            performer.perform(action, with: sender)
            return true
        }
        if let responder = receiver as? UIResponder { return _StandardEditAction.perform(action, on: responder, sender: sender) }
        return false
    }
}
