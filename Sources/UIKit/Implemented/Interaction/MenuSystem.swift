import Foundation
import UIKitPlatform
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

// The menu systems. There's no menu bar on Android, but the main menu is built as on iPadOS: the skeleton of
// standard menus, then `buildMenu(with:)` on the app and its delegate (and the build handler from
// `setBuildConfiguration`). Its key commands are performed from a hardware keyboard, and listed with the
// responder chain's in the shortcuts overlay shown while Ctrl or Meta is held down.

@preconcurrency @MainActor open class UIMenuSystem: NSObject {
    open class var context: UIMenuSystem { UIContextMenuSystem.shared }
    open class var main: UIMenuSystem { UIMainMenuSystem.shared }

    var _needsRebuild = true
    var _menu: UIMenu?

    override init() { super.init() }

    open func setNeedsRebuild() {
        _needsRebuild = true
        _menu = nil
    }

    /// Commands are validated each time they're shown or performed, so there's nothing cached to drop.
    open func setNeedsRevalidate() {}

    /// The built menu, rebuilt when it's been marked as needing it.
    func _builtMenu() -> UIMenu {
        if let _menu, !_needsRebuild { return _menu }
        let builder = _MenuBuilder(system: self, root: _skeleton())
        _build(with: builder)
        _menu = builder.root
        _needsRebuild = false
        return builder.root
    }

    func _skeleton() -> UIMenu { UIMenu(title: "", identifier: .root, options: [], children: []) }

    func _build(with builder: _MenuBuilder) {}
}

extension UIMenuSystem {
    public enum ElementGroupPreference: Int, Sendable {
        case automatic = 0
        case included = 2
        case removed = 1
    }

    @preconcurrency @MainActor open class FindElementGroupConfiguration: NSObject {
        open var style: UIMenuSystem.FindElementGroupConfiguration.Style = .automatic
    }
}

extension UIMenuSystem.FindElementGroupConfiguration {
    public enum Style: Int, Sendable {
        case automatic = 0
        case editableText = 3
        case nonEditableText = 2
        case search = 1
    }
}

@preconcurrency @MainActor open class UIMainMenuSystem: UIMenuSystem {
    private static let _shared = UIMainMenuSystem()
    open class var shared: UIMainMenuSystem { _shared }

    var _configuration = Configuration()
    var _buildHandler: ((any UIMenuBuilder) -> Void)?
    /// Builders that add to the main menu whatever the app's own build does, by owner: SwiftUI's scene commands.
    package var _additionalBuilders: [(owner: ObjectIdentifier, build: @MainActor (any UIMenuBuilder) -> Void)] = [] {
        didSet { setNeedsRebuild() }
    }

    public func setBuildConfiguration(_ configuration: UIMainMenuSystem.Configuration, buildHandler: ((any UIMenuBuilder) -> Void)? = nil) {
        _configuration = configuration
        _buildHandler = buildHandler
        setNeedsRebuild()
    }

    override func _skeleton() -> UIMenu {
        func menu(_ title: String, _ id: UIMenu.Identifier, _ children: [UIMenuElement] = []) -> UIMenu {
            UIMenu(title: title, identifier: id, options: [], children: children)
        }
        let name = MainBundle.infoValue("CFBundleName") as? String ?? "App"
        var file: [UIMenuElement] = []
        if _configuration.newScenePreference == .included { file.append(menu("", .newScene)) }
        if _configuration.documentPreference == .included { file.append(menu("", .document)) }
        if _configuration.printingPreference == .included { file.append(menu("", .print)) }
        var edit: [UIMenuElement] = [menu("", .undoRedo), menu("", .standardEdit)]
        if _configuration.findingPreference != .removed { edit.append(menu("Find", .find)) }
        var view: [UIMenuElement] = []
        if _configuration.toolbarPreference == .included { view.append(menu("", .toolbar)) }
        if _configuration.sidebarPreference == .included { view.append(menu("", .sidebar)) }
        var top: [UIMenuElement] = [
            menu(name, .application, [menu("", .about), menu("", .preferences), menu("", .services), menu("", .hide), menu("", .quit)]),
            menu("File", .file, file + [menu("", .close)]),
            menu("Edit", .edit, edit),
        ]
        if _configuration.textFormattingPreference != .removed { top.append(menu("Format", .format, [menu("Font", .font), menu("Text", .text)])) }
        top.append(menu("View", .view, view + [menu("", .fullscreen)]))
        top.append(menu("Window", .window, [menu("", .minimizeAndZoom), menu("", .bringAllToFront)]))
        top.append(menu("Help", .help))
        return UIMenu(title: "", identifier: .root, options: [], children: top)
    }

    override func _build(with builder: _MenuBuilder) {
        if let app = UIApplication._shared {
            app.buildMenu(with: builder)
            if let delegate = app.delegate as? UIResponder { delegate.buildMenu(with: builder) }
        }
        _buildHandler?(builder)
        for additional in _additionalBuilders { additional.build(builder) }
    }

    /// The main menu's key commands, in menu order.
    package func _keyCommands() -> [UIKeyCommand] {
        var found: [UIKeyCommand] = []
        func visit(_ element: UIMenuElement) {
            if let k = element as? UIKeyCommand { found.append(k) }
            if let m = element as? UIMenu { m.children.forEach(visit) }
        }
        visit(_builtMenu())
        return found
    }
}

extension UIMainMenuSystem {
    @preconcurrency @MainActor open class Configuration: NSObject {
        open var documentPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var findingConfiguration = UIMenuSystem.FindElementGroupConfiguration()
        open var findingPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var inspectorPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var newScenePreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var printingPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var sidebarPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var textFormattingPreference: UIMenuSystem.ElementGroupPreference = .automatic
        open var toolbarPreference: UIMenuSystem.ElementGroupPreference = .automatic
    }
}

/// Context menus are built by their interactions' delegates each time they're shown; this system has no
/// menu of its own to rebuild.
@preconcurrency @MainActor open class UIContextMenuSystem: UIMenuSystem {
    private static let _shared = UIContextMenuSystem()
    open class var shared: UIContextMenuSystem { _shared }
}

// MARK: - The builder

/// Edits a menu tree: menus are immutable, so each edit rebuilds the path down to the changed menu.
@MainActor final class _MenuBuilder: UIMenuBuilder {
    let system: UIMenuSystem
    private(set) var root: UIMenu

    init(system: UIMenuSystem, root: UIMenu) {
        self.system = system
        self.root = root
    }

    // MARK: Finding

    private func find<T: UIMenuElement>(_ type: T.Type, in menu: UIMenu, where match: (T) -> Bool) -> T? {
        for child in menu.children {
            if let t = child as? T, match(t) { return t }
            if let m = child as? UIMenu, let found = find(type, in: m, where: match) { return found }
        }
        return nil
    }

    func action(for identifier: UIAction.Identifier) -> UIAction? { find(UIAction.self, in: root) { $0.identifier == identifier } }

    func menu(for identifier: UIMenu.Identifier) -> UIMenu? {
        root.identifier == identifier ? root : find(UIMenu.self, in: root) { $0.identifier == identifier }
    }

    func command(matching action: Selector, propertyList: Any?) -> UICommand? {
        find(UICommand.self, in: root) { $0.action == action && _samePropertyList($0.propertyList, propertyList) }
    }

    // MARK: Editing

    /// Rebuilds the tree, letting `edit` rewrite each menu's children (it returns nil to leave them).
    private func rewrite(_ edit: (UIMenu, [UIMenuElement]) -> [UIMenuElement]?) {
        func visit(_ menu: UIMenu) -> UIMenu {
            var changed = false
            var children = menu.children.map { child -> UIMenuElement in
                guard let m = child as? UIMenu else { return child }
                let n = visit(m)
                if n !== m { changed = true }
                return n
            }
            if let edited = edit(menu, children) { children = edited; changed = true }
            return changed ? menu.replacingChildren(children) : menu
        }
        root = visit(root)
    }

    /// Splices `elements` next to (or instead of) the first child matching `match`, wherever it is.
    private func splice(_ elements: [UIMenuElement], at match: @escaping (UIMenuElement) -> Bool, mode: _SpliceMode) {
        var done = false
        rewrite { _, children in
            guard !done, let i = children.firstIndex(where: match) else { return nil }
            done = true
            var out = children
            switch mode {
            case .before: out.insert(contentsOf: elements, at: i)
            case .after: out.insert(contentsOf: elements, at: i + 1)
            case .replace: out.replaceSubrange(i...i, with: elements)
            }
            return out
        }
    }

    private enum _SpliceMode { case before, after, replace }

    private func editChildren(of identifier: UIMenu.Identifier, _ edit: @escaping ([UIMenuElement]) -> [UIMenuElement]) {
        rewrite { menu, children in menu.identifier == identifier ? edit(children) : nil }
    }

    private static func isMenu(_ id: UIMenu.Identifier) -> (UIMenuElement) -> Bool { { ($0 as? UIMenu)?.identifier == id } }
    private static func isAction(_ id: UIAction.Identifier) -> (UIMenuElement) -> Bool { { ($0 as? UIAction)?.identifier == id } }

    func insertChild(_ childMenu: UIMenu, atEndOfMenu parentIdentifier: UIMenu.Identifier) { editChildren(of: parentIdentifier) { $0 + [childMenu] } }
    func insertChild(_ childMenu: UIMenu, atStartOfMenu parentIdentifier: UIMenu.Identifier) { editChildren(of: parentIdentifier) { [childMenu] + $0 } }
    func insertElements(_ insertedElements: [UIMenuElement], afterAction siblingIdentifier: UIAction.Identifier) { splice(insertedElements, at: Self.isAction(siblingIdentifier), mode: .after) }
    func insertElements(_ insertedElements: [UIMenuElement], afterMenu siblingIdentifier: UIMenu.Identifier) { splice(insertedElements, at: Self.isMenu(siblingIdentifier), mode: .after) }
    func insertElements(_ childElements: [UIMenuElement], atEndOfMenu parentIdentifier: UIMenu.Identifier) { editChildren(of: parentIdentifier) { $0 + childElements } }
    func insertElements(_ childElements: [UIMenuElement], atStartOfMenu parentIdentifier: UIMenu.Identifier) { editChildren(of: parentIdentifier) { childElements + $0 } }
    func insertElements(_ insertedElements: [UIMenuElement], beforeAction siblingIdentifier: UIAction.Identifier) { splice(insertedElements, at: Self.isAction(siblingIdentifier), mode: .before) }
    func insertElements(_ insertedElements: [UIMenuElement], beforeMenu siblingIdentifier: UIMenu.Identifier) { splice(insertedElements, at: Self.isMenu(siblingIdentifier), mode: .before) }
    func insertSibling(_ siblingMenu: UIMenu, afterMenu siblingIdentifier: UIMenu.Identifier) { splice([siblingMenu], at: Self.isMenu(siblingIdentifier), mode: .after) }
    func insertSibling(_ siblingMenu: UIMenu, beforeMenu siblingIdentifier: UIMenu.Identifier) { splice([siblingMenu], at: Self.isMenu(siblingIdentifier), mode: .before) }
    func remove(action removedIdentifier: UIAction.Identifier) { splice([], at: Self.isAction(removedIdentifier), mode: .replace) }
    func remove(menu removedIdentifier: UIMenu.Identifier) { splice([], at: Self.isMenu(removedIdentifier), mode: .replace) }
    func replace(action replacedIdentifier: UIAction.Identifier, with replacementElements: [UIMenuElement]) { splice(replacementElements, at: Self.isAction(replacedIdentifier), mode: .replace) }
    func replace(menu replacedIdentifier: UIMenu.Identifier, with replacementElements: [UIMenuElement]) { splice(replacementElements, at: Self.isMenu(replacedIdentifier), mode: .replace) }
    func replace(menu replacedIdentifier: UIMenu.Identifier, with replacementMenu: UIMenu) {
        if root.identifier == replacedIdentifier { root = replacementMenu; return }
        splice([replacementMenu], at: Self.isMenu(replacedIdentifier), mode: .replace)
    }
    func replaceChildren(ofMenu parentIdentifier: UIMenu.Identifier, from childrenBlock: ([UIMenuElement]) -> [UIMenuElement]) {
        withoutActuallyEscaping(childrenBlock) { block in editChildren(of: parentIdentifier) { block($0) } }
    }

    func commandEdit(_ action: Selector, _ propertyList: Any?, _ elements: [UIMenuElement], mode: Int) {
        let match: (UIMenuElement) -> Bool = { e in
            guard let c = e as? UICommand else { return false }
            return c.action == action && _samePropertyList(c.propertyList, propertyList)
        }
        splice(elements, at: match, mode: mode == 0 ? .before : mode == 1 ? .after : .replace)
    }
}

/// Property lists match when both are absent or they print the same.
func _samePropertyList(_ a: Any?, _ b: Any?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case let (a?, b?): return String(describing: a) == String(describing: b)
    default: return false
    }
}

extension UIMenuBuilder {
    /// The command for an action (and property list). Builders other than UIKit's own find nothing.
    public func command(for action: Selector, propertyList: Any? = nil) -> UICommand? {
        (self as? _MenuBuilder)?.command(matching: action, propertyList: propertyList)
    }
    public func insertElements(_ insertedElements: [UIMenuElement], afterCommand siblingAction: Selector, propertyList siblingPropertyList: Any? = nil) {
        (self as? _MenuBuilder)?.commandEdit(siblingAction, siblingPropertyList, insertedElements, mode: 1)
    }
    public func insertElements(_ insertedElements: [UIMenuElement], beforeCommand siblingAction: Selector, propertyList siblingPropertyList: Any? = nil) {
        (self as? _MenuBuilder)?.commandEdit(siblingAction, siblingPropertyList, insertedElements, mode: 0)
    }
    public func remove(command removedAction: Selector, propertyList removedPropertyList: Any? = nil) {
        (self as? _MenuBuilder)?.commandEdit(removedAction, removedPropertyList, [], mode: 2)
    }
    public func replace(command replacedAction: Selector, propertyList replacedPropertyList: Any? = nil, with replacementElements: [UIMenuElement]) {
        (self as? _MenuBuilder)?.commandEdit(replacedAction, replacedPropertyList, replacementElements, mode: 2)
    }
}

// MARK: - The shortcuts overlay

/// Holding Ctrl or Meta (Command's stand-in) for a moment shows the shortcuts available now, as iPadOS does
/// while Command is held: the responder chain's discoverable key commands, then the main menu's. Releasing
/// it, or pressing any other key, hides it.
@MainActor enum _ShortcutsOverlay {
    static var delay: TimeInterval = 0.8
    private static var generation = 0
    private(set) static var view: _ShortcutsOverlayView?

    /// The Ctrl and Meta keys held down now (tracked here: injected events may not carry the meta state).
    private static var held: Set<Int32> = []

    /// Called for each hardware key event, after the modifier flags are updated.
    static func keyEvent(code: Int32, isDown: Bool, repeatCount: Int, flags: UIKeyModifierFlags) {
        let isCommandKey = [113, 114, 117, 118].contains(code) // Ctrl left/right, Meta left/right
        guard isCommandKey else {
            // Any other key (a shortcut being typed, or Shift) cancels and hides it.
            generation += 1
            if isDown { held.removeAll() }
            hide()
            return
        }
        guard isDown else {
            held.remove(code)
            if held.isEmpty { generation += 1; hide() }
            return
        }
        guard repeatCount == 0, flags.isDisjoint(with: [.shift, .alternate]) else { return }
        held.insert(code)
        generation += 1
        let g = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                if g == generation, !held.isEmpty { show() }
            }
        }
    }

    /// The commands the overlay lists: titled, not hidden or disabled, the chain's first.
    static func commands() -> [UIKeyCommand] {
        var list: [UIKeyCommand] = []
        var seen = Set<String>()
        func add(_ command: UIKeyCommand, validatingWith responder: UIResponder?) {
            guard _KeyCommandRouter.validating(command, by: responder, { true }) else { return }
            let title = command.discoverabilityTitle ?? command.title
            guard !title.isEmpty, command.input != nil else { return }
            let key = "\(command.input ?? "")|\(command.modifierFlags.rawValue)"
            if seen.insert(key).inserted { list.append(command) }
        }
        var responder = _KeyCommandRouter.chainStart()
        while let r = responder {
            for c in _KeyCommandRouter.commands(of: r) { add(c, validatingWith: r) }
            responder = r.next
        }
        let start = _KeyCommandRouter.chainStart()
        for c in UIMainMenuSystem.shared._keyCommands() {
            add(c, validatingWith: start.map { _KeyCommandRouter.menuValidator(of: c, from: $0) })
        }
        return list
    }

    static func show() {
        guard view == nil, let window = UIApplication._shared?.keyWindow else { return }
        let items = commands()
        guard !items.isEmpty else { return }
        let overlay = _ShortcutsOverlayView(commands: items)
        overlay.frame = window.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(overlay)
        overlay.setNeedsLayout()
        overlay.layoutIfNeeded()
        view = overlay
        overlay.alpha = 0
        UIView.animate(withDuration: 0.15) { overlay.alpha = 1 }
    }

    static func hide() {
        guard let overlay = view else { return }
        view = nil
        overlay.removeFromSuperview()
    }

    /// The symbols for a command's modifier keys and input, as iPadOS writes them (in its order: Control,
    /// Option, Shift).
    static func shortcutText(_ command: UIKeyCommand) -> String {
        var s = ""
        let f = command.modifierFlags
        // Ctrl (or Meta) stands in for Command on Android keyboards, so Command shows as the Control key.
        if f.contains(.control) || f.contains(.command) { s += "\u{2303}" }
        if f.contains(.alternate) { s += "\u{2325}" }
        if f.contains(.shift) { s += "\u{21E7}" }
        let input = command.input ?? ""
        let names: [String: String] = [
            UIKeyCommand.inputUpArrow: "\u{2191}", UIKeyCommand.inputDownArrow: "\u{2193}",
            UIKeyCommand.inputLeftArrow: "\u{2190}", UIKeyCommand.inputRightArrow: "\u{2192}",
            UIKeyCommand.inputEscape: "esc", UIKeyCommand.inputDelete: "\u{232B}", "\r": "\u{21A9}", "\t": "\u{21E5}", " ": "Space",
        ]
        return s + (names[input] ?? input.uppercased())
    }
}

@MainActor final class _ShortcutsOverlayView: UIView {
    init(commands: [UIKeyCommand]) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let panel = UIView()
        panel.backgroundColor = .systemBackground
        panel.layer.cornerRadius = 16
        panel.layer.shadowOpacity = 0.25
        panel.layer.shadowRadius = 20
        addSubview(panel)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        for c in commands.prefix(20) {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 24
            let title = UILabel()
            title.text = c.discoverabilityTitle ?? c.title
            title.font = .systemFont(ofSize: 15)
            let keys = UILabel()
            keys.text = _ShortcutsOverlay.shortcutText(c)
            keys.font = .systemFont(ofSize: 15, weight: .medium)
            keys.textColor = .secondaryLabel
            keys.textAlignment = .right
            keys.setContentHuggingPriority(.required, for: .horizontal)
            row.addArrangedSubview(title)
            row.addArrangedSubview(keys)
            stack.addArrangedSubview(row)
        }
        panel.addSubview(stack)
        self.panel = panel
        self.stack = stack
        accessibilityViewIsModal = false
    }

    private var panel: UIView?
    private var stack: UIStackView?

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let panel, let stack else { return }
        let maxWidth = min(bounds.width - 48, 520)
        let size = stack.systemLayoutSizeFitting(CGSize(width: maxWidth - 40, height: UIView.layoutFittingCompressedSize.height))
        let w = min(maxWidth, max(280, size.width + 40)), h = min(bounds.height - 48, size.height + 40)
        panel.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        stack.frame = panel.bounds.insetBy(dx: 20, dy: 20)
    }
}
