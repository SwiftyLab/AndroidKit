// Hardware keyboard shortcuts: `keyboardShortcut` on buttons, and the scene's `commands`, as UIKit key commands.
// A button's shortcut is a key command of the hosting controller it's shown in; a scene's commands go in UIKit's main
// menu. Either way Ctrl (or Meta) stands in for Command, and holding it lists the shortcuts, as on iPadOS.
import UIKit

extension View {
    /// Presses the buttons inside when `key` is typed with `modifiers` on a hardware keyboard.
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View {
        keyboardShortcut(KeyboardShortcut(key, modifiers: modifiers))
    }

    /// Presses the buttons inside when the shortcut's keys are typed.
    public func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View {
        transformEnvironment(\._keyboardShortcut) { $0 = shortcut }
    }

    /// Presses the buttons inside when the shortcut's keys are typed; nil takes a shortcut set outside away.
    public func keyboardShortcut(_ shortcut: KeyboardShortcut?) -> some View {
        transformEnvironment(\._keyboardShortcut) { $0 = shortcut }
    }

    /// As `keyboardShortcut(_:modifiers:)`. Android keyboards aren't remapped, so the localization changes nothing.
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: KeyboardShortcut.Localization) -> some View {
        keyboardShortcut(KeyboardShortcut(key, modifiers: modifiers, localization: localization))
    }
}

extension KeyEquivalent {
    /// The key as UIKit key commands name it.
    var _keyCommandInput: String {
        switch character {
        case "\u{1B}": return UIKeyCommand.inputEscape
        case "\u{F700}": return UIKeyCommand.inputUpArrow
        case "\u{F701}": return UIKeyCommand.inputDownArrow
        case "\u{F702}": return UIKeyCommand.inputLeftArrow
        case "\u{F703}": return UIKeyCommand.inputRightArrow
        case "\u{8}": return UIKeyCommand.inputDelete
        case "\u{F728}": return "\u{7F}"
        case "\u{F729}": return UIKeyCommand.inputHome
        case "\u{F72B}": return UIKeyCommand.inputEnd
        case "\u{F72C}": return UIKeyCommand.inputPageUp
        case "\u{F72D}": return UIKeyCommand.inputPageDown
        default: return String(character).lowercased()
        }
    }
}

extension EventModifiers {
    var _keyModifierFlags: UIKeyModifierFlags {
        var flags: UIKeyModifierFlags = []
        if contains(.capsLock) { flags.insert(.alphaShift) }
        if contains(.shift) { flags.insert(.shift) }
        if contains(.control) { flags.insert(.control) }
        if contains(.option) { flags.insert(.alternate) }
        if contains(.command) { flags.insert(.command) }
        if contains(.numericPad) { flags.insert(.numericPad) }
        return flags
    }
}

extension KeyboardShortcut {
    /// A key command for the shortcut that runs `perform`, titled for the shortcuts list.
    @MainActor func _keyCommand(title: String?, perform: @escaping @MainActor () -> Void) -> UIKeyCommand {
        let command = UIKeyCommand(title: title ?? "", action: Selector("_swiftUIKeyboardShortcut:"), input: key._keyCommandInput,
                                   modifierFlags: modifiers._keyModifierFlags, discoverabilityTitle: title)
        // Return and Escape shortcuts (the default and cancel actions) work while a field edits, as on iOS.
        if key == .return || key == .escape { command.wantsPriorityOverSystemBehavior = true }
        command._perform = perform
        return command
    }
}

// MARK: Buttons

extension ButtonNode {
    /// Keeps the button's key command in its host in step with the environment's shortcut.
    func updateKeyCommand(_ button: any _ButtonProtocol) {
        guard let shortcut = environment.keyboardShortcut, let host else {
            host?.setKeyCommand(nil, for: self)
            return
        }
        let title = ViewInspection.text(in: button.anyLabel, environment: environment)
        let command = shortcut._keyCommand(title: title) { [weak self] in self?.performShortcut() }
        command.attributes = environment.isEnabled ? [] : .disabled
        host.setKeyCommand(command, for: self)
    }
}

extension ViewHost {
    /// The key commands of the graph's buttons, in the order they were first shown.
    var keyCommands: [UIKeyCommand] { keyCommandOrder.compactMap { keyCommandsByNode[$0] } }

    /// Sets (or, with nil, removes) the key command of `node`'s button.
    func setKeyCommand(_ command: UIKeyCommand?, for node: ViewNode) {
        let id = ObjectIdentifier(node)
        if let command {
            if keyCommandsByNode[id] == nil { keyCommandOrder.append(id) }
            keyCommandsByNode[id] = command
        } else if keyCommandsByNode.removeValue(forKey: id) != nil {
            keyCommandOrder.removeAll { $0 == id }
        }
    }
}

// MARK: Scene commands

/// One item of a scene's commands: a button (with its shortcut, if it has one) or a menu of them.
struct _CommandItem {
    var title: String
    var image: UIImage?
    var shortcut: KeyboardShortcut?
    var isEnabled: Bool
    var action: (@MainActor () -> Void)?
    var children: [_CommandItem] = []

    /// The item as a main menu element: a key command for a button with a shortcut, an action for one without.
    @MainActor var element: UIMenuElement {
        if action == nil { return UIMenu(title: title, image: image, children: children.map(\.element)) }
        let run = action ?? {}
        if let shortcut {
            let command = shortcut._keyCommand(title: title, perform: run)
            command.image = image
            if !isEnabled { command.attributes = .disabled }
            return command
        }
        return UIAction(title: title, image: image, attributes: isEnabled ? [] : .disabled) { _ in run() }
    }
}

/// Where a command group goes: the menu it's in, and whether it goes before, after or instead of the group.
struct _CommandPlacement {
    enum Mode { case before, after, replacing }
    let group: CommandGroupPlacement
    let mode: Mode

    /// The name of the group it's placed by.
    var name: String { group.name }

    /// The main menu the group is in.
    var menu: UIMenu.Identifier {
        switch group.name {
        case "appInfo", "appSettings", "systemServices", "appVisibility", "appTermination": return .application
        case "newItem", "saveItem", "importExport", "printItem": return .file
        case "undoRedo", "pasteboard", "textEditing": return .edit
        case "textFormatting": return .format
        case "toolbar", "sidebar": return .view
        case "windowSize", "windowArrangement": return .window
        default: return .help
        }
    }
}

/// Commands with their content read: what a scene's `commands` adds to the main menu.
@MainActor enum _CommandsReader {
    /// Adds `commands` to the menu `builder` builds: menus of their own before the Window menu, groups in theirs.
    static func build(_ commands: any Commands, into builder: any UIMenuBuilder) {
        for part in parts(of: commands) {
            switch part {
            case .menu(let name, let items):
                let menu = UIMenu(title: name, children: items.map(\.element))
                if builder.menu(for: .window) != nil {
                    builder.insertSibling(menu, beforeMenu: .window)
                } else {
                    builder.insertChild(menu, atEndOfMenu: .root)
                }
            case .group(let placement, let items):
                let group = UIMenu(title: "", options: .displayInline, children: items.map(\.element))
                if placement.mode == .before {
                    builder.insertChild(group, atStartOfMenu: placement.menu)
                } else {
                    builder.insertChild(group, atEndOfMenu: placement.menu)
                }
            }
        }
    }

    enum Part {
        case menu(String, [_CommandItem])
        case group(_CommandPlacement, [_CommandItem])
    }

    /// The menus and groups of `commands`, in order, with builders, conditions and custom commands' bodies opened.
    static func parts(of commands: any Commands) -> [Part] {
        if let tuple = commands as? _TupleCommands { return tuple.commands.flatMap(parts(of:)) }
        if let menu = commands as? any _CommandMenuProtocol {
            return [.menu(menu.name.plainString(in: EnvironmentValues()), items(in: menu.anyContent))]
        }
        if let group = commands as? any _CommandGroupProtocol { return [.group(group.anyPlacement, items(in: group.anyContent))] }
        if let wrapped = commands as? any _CommandsWrapper { return wrapped.wrapped.map(parts(of:)) ?? [] }
        return open(commands)
    }

    private static func open<C: Commands>(_ commands: C) -> [Part] {
        guard C.Body.self != Never.self else { return [] }
        return parts(of: commands.body)
    }

    /// The buttons (and menus of buttons) in a command's content, with the shortcuts and state their modifiers give.
    static func items(in content: any View, environment: EnvironmentValues = EnvironmentValues()) -> [_CommandItem] {
        ViewInspection.flatten(content).compactMap { view in
            let env = ViewInspection.environment(of: view, in: environment)
            let bare = ViewInspection.unmodified(view)
            if let button = bare as? any _ButtonProtocol {
                return _CommandItem(title: ViewInspection.text(in: button.anyLabel, environment: env) ?? "",
                                    image: ViewInspection.image(in: button.anyLabel, environment: env),
                                    shortcut: env.keyboardShortcut, isEnabled: env.isEnabled, action: button.anyAction)
            }
            if let menu = bare as? any _MenuProtocol {
                return _CommandItem(title: ViewInspection.text(in: menu.anyLabel, environment: env) ?? "", image: nil, shortcut: nil,
                                    isEnabled: env.isEnabled, action: nil, children: items(in: menu.anyContent, environment: env))
            }
            return nil
        }
    }
}

protocol _CommandMenuProtocol {
    var name: Text { get }
    var anyContent: any View { get }
}

extension CommandMenu: _CommandMenuProtocol {
    var anyContent: any View { content }
}

protocol _CommandGroupProtocol {
    var anyPlacement: _CommandPlacement { get }
    var anyContent: any View { get }
}

extension CommandGroup: _CommandGroupProtocol {
    var anyPlacement: _CommandPlacement { placement }
    var anyContent: any View { content }
}

/// Optional and conditional commands: the commands they hold now.
protocol _CommandsWrapper {
    var wrapped: (any Commands)? { get }
}

extension Optional: _CommandsWrapper where Wrapped: Commands {
    var wrapped: (any Commands)? { self.map { $0 as any Commands } }
}

extension _ConditionalContent: _CommandsWrapper where TrueContent: Commands, FalseContent: Commands {
    var wrapped: (any Commands)? {
        switch storage {
        case .trueContent(let content): return content
        case .falseContent(let content): return content
        }
    }
}

/// Puts a scene's commands in the main menu while the scene's window shows.
struct _SceneCommandsModifier: ViewModifier, _PrimitiveModifier {
    let commands: any Commands
    typealias Body = Never
    func makeNode() -> ViewNode { SceneCommandsNode() }
}

@MainActor final class SceneCommandsNode: ModifierNode<_SceneCommandsModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        let commands = modifier.commands
        let system = UIMainMenuSystem.shared
        let id = ObjectIdentifier(self)
        system._additionalBuilders.removeAll { $0.owner == id }
        system._additionalBuilders.append((owner: id, build: { builder in _CommandsReader.build(commands, into: builder) }))
    }

    override func didUnmount() {
        let id = ObjectIdentifier(self)
        UIMainMenuSystem.shared._additionalBuilders.removeAll { $0.owner == id }
    }
}
