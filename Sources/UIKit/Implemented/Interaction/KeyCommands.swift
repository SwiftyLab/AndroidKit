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
import UIKitPlatform

// Hardware keyboard shortcuts: UIKeyCommand matching up the responder chain, the modifier keys held down
// (UIEvent.modifierFlags, UIGestureRecognizer.modifierFlags), and Tab moving between text fields.
// Android keyboards have no Command key: Ctrl (or Meta, if the keyboard has one) stands in for it.

@MainActor enum _KeyCommandRouter {
    /// The modifier keys held down, from the last hardware key event.
    static var modifierFlags: UIKeyModifierFlags = []
    /// Keys whose press a key command (or Tab) took, so their release is swallowed too.
    private static var swallowed: Set<Int32> = []
    /// Commands view controllers added with `addKeyCommand(_:)`.
    static var added: [ObjectIdentifier: (owner: Weak, commands: [UIKeyCommand])] = [:]

    final class Weak { weak var value: UIResponder?; init(_ v: UIResponder) { value = v } }

    static let tab: Int32 = 61

    /// Android key codes → the `UIKeyCommand.input…` strings of keys that type nothing.
    static let specialInputs: [Int32: String] = {
        var map: [Int32: String] = [
            19: UIKeyCommand.inputUpArrow, 20: UIKeyCommand.inputDownArrow, 21: UIKeyCommand.inputLeftArrow,
            22: UIKeyCommand.inputRightArrow, 111: UIKeyCommand.inputEscape, 67: UIKeyCommand.inputDelete,
            122: UIKeyCommand.inputHome, 123: UIKeyCommand.inputEnd, 92: UIKeyCommand.inputPageUp,
            93: UIKeyCommand.inputPageDown, 66: "\r", 160: "\r", 61: "\t", 62: " ", 112: "\u{7F}",
        ]
        for i in 0..<12 { map[131 + Int32(i)] = "UIKeyInputF\(i + 1)" }
        return map
    }()

    /// Text editing keys a text input handles itself unless a command wants priority: editing and
    /// navigation keys, typing, and the text shortcuts. Escape and the function keys type nothing, so their
    /// commands still run.
    private static func isSystemTextKey(_ code: Int32, flags: UIKeyModifierFlags, input: String) -> Bool {
        if [19, 20, 21, 22, 67, 112, 66, 160, 122, 123, 92, 93, 61, 62].contains(code) { return true }
        if specialInputs[code] != nil { return false }
        if flags.isDisjoint(with: [.command, .control]) { return true } // typing
        return ["a", "c", "v", "x", "z", "y"].contains(input.lowercased())
    }

    /// Updates the held modifiers, and performs a key command for a hardware key press. Returns whether the
    /// key was taken (its release then is too).
    static func handle(_ key: PlatformKey) -> Bool {
        modifierFlags = _KeyCodes.modifierFlags(meta: key.modifiers, code: key.code)
        if !key.isFromSoftKeyboard { _ShortcutsOverlay.keyEvent(code: key.code, isDown: key.isDown, repeatCount: key.repeatCount, flags: modifierFlags) }
        guard key.isDown else { return swallowed.remove(key.code) != nil }
        guard key.repeatCount == 0 else {
            // A held shortcut (or Tab) repeats, as on iOS, unless the command says it doesn't.
            guard swallowed.contains(key.code) else { return false }
            if !perform(key, repeating: true) { _ = moveFocus(key) }
            return true
        }
        if perform(key) || moveFocus(key) {
            swallowed.insert(key.code)
            return true
        }
        return false
    }

    /// Where key commands are looked for first: the first responder, or the key window's frontmost view
    /// controller: the top presented one, and in it the deepest child on screen (a navigation controller's
    /// top view controller), so its parents' commands follow through the responder chain.
    static func chainStart() -> UIResponder? {
        if let first = UIResponder._firstResponder { return first }
        guard let window = UIApplication._shared?.keyWindow else { return nil }
        guard var vc = window.rootViewController else { return window }
        while let presented = vc.presentedViewController { vc = presented }
        while let child = vc.children.last(where: { $0.viewIfLoaded?.window != nil }) { vc = child }
        return vc
    }

    static func commands(of responder: UIResponder) -> [UIKeyCommand] {
        (responder.keyCommands ?? []) + (added[ObjectIdentifier(responder)].flatMap { $0.owner.value === responder ? $0.commands : nil } ?? [])
    }

    static func matches(_ command: UIKeyCommand, input: String, characters: String, flags: UIKeyModifierFlags) -> Bool {
        guard let wanted = command.input else { return false }
        let significant: UIKeyModifierFlags = [.command, .shift, .alternate, .control]
        var pressed = flags.intersection(significant)
        let required = command.modifierFlags.intersection(significant)
        // Ctrl stands in for Command on Android keyboards.
        if required.contains(.command), !required.contains(.control), pressed.contains(.control), !pressed.contains(.command) {
            pressed.remove(.control)
            pressed.insert(.command)
        }
        // A letter matches either case: Shift is in the flags.
        let sameKey = wanted == input || wanted == characters || (wanted.count == 1 && wanted.lowercased() == input.lowercased())
        return sameKey && pressed == required
    }

    /// Finds the first matching command up the responder chain and sends its action.
    static func perform(_ key: PlatformKey, repeating: Bool = false) -> Bool {
        let flags = _KeyCodes.modifierFlags(meta: key.modifiers, code: key.code)
        let input = specialInputs[key.code] ?? key.charactersIgnoringModifiers
        guard !input.isEmpty else { return false }
        let first = UIResponder._firstResponder
        let textFirst = first is any UIKeyInput
        let formats = (first as? any _FormattableText).map { _TextFormatting.isKey(key.code, modifiers: key.modifiers, on: $0) } ?? false
        let systemKey = textFirst && (formats || isSystemTextKey(key.code, flags: flags, input: input))
        var responder = chainStart()
        while let r = responder {
            for command in commands(of: r) where matches(command, input: input, characters: key.characters, flags: flags) {
                if systemKey, !command.wantsPriorityOverSystemBehavior { continue }
                if repeating, command.repeatBehavior == .nonRepeatable { continue }
                if validating(command, by: r, { send(command, from: r) }) { return true }
            }
            responder = r.next
        }
        // Then the main menu's commands, sent up the chain.
        if !systemKey, let start = chainStart() {
            for command in UIMainMenuSystem.shared._keyCommands() where matches(command, input: input, characters: key.characters, flags: flags) {
                if repeating, command.repeatBehavior == .nonRepeatable { continue }
                if validating(command, by: menuValidator(of: command, from: start), { send(command, from: start) }) { return true }
            }
        }
        return false
    }

    /// The responder that validates a main menu command: the one its action would go to, from `start`.
    static func menuValidator(of command: UICommand, from start: UIResponder) -> UIResponder {
        start.target(forAction: command.action, withSender: command) as? UIResponder ?? start
    }

    /// Runs `body` if `responder` leaves the command enabled. Commands outlive this use of them, so the
    /// attributes and state validating gave this one don't stay for the next.
    static func validating(_ command: UICommand, by responder: UIResponder?, _ body: () -> Bool) -> Bool {
        let attributes = command.attributes, state = command.state
        defer { (command.attributes, command.state) = (attributes, state) }
        responder?.validate(command)
        return command.attributes.isDisjoint(with: [.disabled, .hidden]) && body()
    }

    /// Sends a command's action to the first responder from `responder` that can perform it.
    @discardableResult
    static func send(_ command: UICommand, from responder: UIResponder) -> Bool {
        if let perform = (command as? UIKeyCommand)?._perform {
            perform()
            return true
        }
        let action = command.action
        let found: Any? = responder.target(forAction: action, withSender: command)
        // `canPerformAction` says no to the standard edit actions unless it's overridden, but a responder that
        // performs selectors can have a command for one.
        let performsStandard = responder is SelectorPerforming && _StandardEditAction.isStandard(action)
        guard let target = found ?? (performsStandard ? responder : nil) else { return false }
        return UIApplication._sendAction(action, to: target, from: command)
    }

    // MARK: Tab

    /// Tab and Shift+Tab in a text field go to the next text field in its focus group, in reading order; past
    /// the last, to the next focus group, or (with no other group) to the group's other focusable views; and
    /// around to the first field when there's nothing else. Keyboard focus goes along.
    static func moveFocus(_ key: PlatformKey) -> Bool {
        guard key.code == tab, let field = UIResponder._firstResponder as? UITextField, let window = field.window else { return false }
        let flags = _KeyCodes.modifierFlags(meta: key.modifiers, code: key.code)
        guard flags.isDisjoint(with: [.command, .control, .alternate]) else { return false }
        let forward = !flags.contains(.shift)
        let fields = textFields(in: window)
        guard let index = fields.firstIndex(where: { $0 === field }) else { return true }
        let group = _FocusEngine.groupIdentifier(of: field)
        let ahead = forward ? Array(fields[(index + 1)...]) : fields[..<index].reversed()
        if let next = ahead.first(where: { _FocusEngine.groupIdentifier(of: $0) == group }) {
            go(to: next, forward: forward)
        } else if !_FocusEngine.leave(field, forward: forward), fields.count > 1 {
            go(to: fields[(index + (forward ? 1 : -1) + fields.count) % fields.count], forward: forward)
        }
        return true
    }

    private static func go(to field: UITextField, forward: Bool) {
        if _FocusEngine.isFocusable(field) {
            _FocusEngine.engage()
            _ = _FocusEngine.update(to: field, heading: forward ? .next : .previous)
        }
        if !field.isFirstResponder { field.becomeFirstResponder() }
    }

    /// The window's visible, enabled text fields, top to bottom then left to right.
    static func textFields(in window: UIWindow) -> [UITextField] {
        var found: [(UITextField, CGRect)] = []
        func visit(_ view: UIView) {
            guard !view.isHidden, view.alpha > 0.01, view.isUserInteractionEnabled else { return }
            if let field = view as? UITextField {
                if field.isEnabled, field.canBecomeFirstResponder { found.append((field, field.convert(field.bounds, to: window))) }
                return
            }
            for sub in view.subviews { visit(sub) }
        }
        visit(window)
        return found.sorted { a, b in
            abs(a.1.minY - b.1.minY) > 4 ? a.1.minY < b.1.minY : a.1.minX < b.1.minX
        }.map(\.0)
    }
}

extension UIViewController {
    /// Adds a keyboard shortcut this view controller performs while it's in the responder chain.
    public func addKeyCommand(_ keyCommand: UIKeyCommand) {
        let id = ObjectIdentifier(self)
        _KeyCommandRouter.added = _KeyCommandRouter.added.filter { $0.value.owner.value != nil }
        var entry = _KeyCommandRouter.added[id] ?? (_KeyCommandRouter.Weak(self), [])
        if !entry.commands.contains(where: { $0 === keyCommand }) { entry.commands.append(keyCommand) }
        _KeyCommandRouter.added[id] = entry
    }

    public func removeKeyCommand(_ keyCommand: UIKeyCommand) {
        let id = ObjectIdentifier(self)
        _KeyCommandRouter.added[id]?.commands.removeAll { $0 === keyCommand }
    }
}
