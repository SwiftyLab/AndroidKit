// Foundation's UndoManager, which swift-corelibs-foundation lacks: undo and redo stacks of groups of
// registered actions. Registering by selector only works for targets adopting `SelectorPerforming`, and
// `prepare(withInvocationTarget:)` (an NSInvocation proxy) has no Android equivalent and is unavailable there; use
// `registerUndo(withTarget:handler:)`.
import Foundation

extension NSNotification.Name {
    public static let NSUndoManagerCheckpoint = NSNotification.Name("NSUndoManagerCheckpointNotification")
    public static let NSUndoManagerWillUndoChange = NSNotification.Name("NSUndoManagerWillUndoChangeNotification")
    public static let NSUndoManagerWillRedoChange = NSNotification.Name("NSUndoManagerWillRedoChangeNotification")
    public static let NSUndoManagerDidUndoChange = NSNotification.Name("NSUndoManagerDidUndoChangeNotification")
    public static let NSUndoManagerDidRedoChange = NSNotification.Name("NSUndoManagerDidRedoChangeNotification")
    public static let NSUndoManagerDidOpenUndoGroup = NSNotification.Name("NSUndoManagerDidOpenUndoGroupNotification")
    public static let NSUndoManagerDidCloseUndoGroup = NSNotification.Name("NSUndoManagerDidCloseUndoGroupNotification")
    public static let NSUndoManagerWillCloseUndoGroup = NSNotification.Name("NSUndoManagerWillCloseUndoGroupNotification")
}

/// The value of `NSUndoManagerGroupIsDiscardableKey` in a close-group notification's user info.
public let NSUndoManagerGroupIsDiscardableKey = "NSUndoManagerGroupIsDiscardableKey"
public let NSUndoCloseGroupingRunLoopOrdering: Int = 350000

open class UndoManager: NSObject, @unchecked Sendable {
    final class Action {
        weak var target: AnyObject?
        let run: (AnyObject) -> Void
        init(target: AnyObject, run: @escaping (AnyObject) -> Void) {
            self.target = target
            self.run = run
        }
    }

    final class Group {
        /// Actions and nested groups in the order they were registered (undone in reverse).
        var items: [Item] = []
        var actionName = ""
        var isDiscardable = false
        var isEmpty: Bool { items.isEmpty }
    }

    enum Item {
        case action(Action)
        case group(Group)
    }

    private var undoStack: [Group] = []
    private var redoStack: [Group] = []
    /// Open groups, innermost last.
    private var open: [Group] = []
    private var disableCount = 0
    private var autoGroupOpen = false
    private enum Mode { case normal, undoing, redoing }
    private var mode = Mode.normal

    public override init() { super.init() }

    // MARK: Grouping

    /// Whether registering outside a group opens one that closes at the end of the current main-queue turn.
    open var groupsByEvent = true
    open var groupingLevel: Int { open.count }
    /// How many top-level groups the undo stack keeps (0: unlimited).
    open var levelsOfUndo = 0 {
        didSet { trim() }
    }
    open var runLoopModes: [RunLoop.Mode] = [.default]

    open func beginUndoGrouping() {
        if open.isEmpty { NotificationCenter.default.post(name: .NSUndoManagerCheckpoint, object: self) }
        open.append(Group())
        NotificationCenter.default.post(name: .NSUndoManagerDidOpenUndoGroup, object: self)
    }

    open func endUndoGrouping() {
        precondition(!open.isEmpty, "endUndoGrouping called with no open undo group")
        let discardable = open.last?.isDiscardable ?? false
        NotificationCenter.default.post(name: .NSUndoManagerWillCloseUndoGroup, object: self,
                                        userInfo: [NSUndoManagerGroupIsDiscardableKey: discardable])
        let group = open.removeLast()
        if let parent = open.last {
            if !group.isEmpty {
                parent.items.append(.group(group))
                if parent.actionName.isEmpty { parent.actionName = group.actionName }
            }
        } else if !group.isEmpty {
            switch mode {
            case .undoing: redoStack.append(group)
            case .redoing: undoStack.append(group)
            case .normal:
                undoStack.append(group)
                redoStack.removeAll()
                trim()
            }
        }
        NotificationCenter.default.post(name: .NSUndoManagerDidCloseUndoGroup, object: self)
    }

    private func trim() {
        if levelsOfUndo > 0, undoStack.count > levelsOfUndo { undoStack.removeFirst(undoStack.count - levelsOfUndo) }
    }

    // MARK: Registering

    open func disableUndoRegistration() { disableCount += 1 }
    open func enableUndoRegistration() {
        precondition(disableCount > 0, "enableUndoRegistration called more often than disableUndoRegistration")
        disableCount -= 1
    }
    open var isUndoRegistrationEnabled: Bool { disableCount == 0 }

    /// Registers `handler` to run on `target` when the current group is undone. The target is held weakly.
    open func registerUndo<TargetType: AnyObject>(withTarget target: TargetType, handler: @escaping @Sendable (TargetType) -> Void) {
        register(Action(target: target) { handler($0 as! TargetType) })
    }

    /// Registers a selector to perform on `target` with `anObject`; the target must adopt `SelectorPerforming`.
    open func registerUndo(withTarget target: Any, selector: Selector, object anObject: Any?) {
        guard let object = target as AnyObject? else { return }
        register(Action(target: object) { t in (t as? SelectorPerforming)?.perform(selector, with: anObject) })
    }

    /// Unavailable on Android: the proxy it returns records the messages sent to it through the Objective-C
    /// runtime's message forwarding, which Android lacks. Returning the target instead would run the undo
    /// action at once, and returning an inert object would silently record nothing. Use
    /// `registerUndo(withTarget:handler:)`. (On Linux, where tests run, it compiles and traps.)
    @available(Android, unavailable, message: "Not available on Android: needs Objective-C message forwarding; use registerUndo(withTarget:handler:)")
    open func prepare(withInvocationTarget target: Any) -> Any {
        fatalError("UndoManager.prepare(withInvocationTarget:) needs Objective-C message forwarding, which Android lacks; use registerUndo(withTarget:handler:)")
    }

    private func register(_ action: Action) {
        guard isUndoRegistrationEnabled else { return }
        if open.isEmpty {
            guard groupsByEvent || mode != .normal else {
                fatalError("UndoManager: registering undo with no open group while groupsByEvent is false")
            }
            beginUndoGrouping()
            autoGroupOpen = true
            if mode == .normal {
                DispatchQueue.main.async { [weak self] in self?.closeAutoGroup() }
            }
        }
        open.last?.items.append(.action(action))
    }

    private func closeAutoGroup() {
        guard autoGroupOpen else { return }
        autoGroupOpen = false
        while !open.isEmpty { endUndoGrouping() }
    }

    // MARK: Undo and redo

    open var canUndo: Bool {
        if let current = open.first, !current.isEmpty { return true }
        return !undoStack.isEmpty
    }
    open var canRedo: Bool {
        NotificationCenter.default.post(name: .NSUndoManagerCheckpoint, object: self)
        return !redoStack.isEmpty
    }
    open var isUndoing: Bool { mode == .undoing }
    open var isRedoing: Bool { mode == .redoing }
    open var undoCount: Int { undoStack.count }
    open var redoCount: Int { redoStack.count }

    /// Closes the event's group, then undoes the last group.
    open func undo() {
        if autoGroupOpen { closeAutoGroup() }
        precondition(open.isEmpty, "undo called with an open undo group; use undoNestedGroup or close it")
        undoNestedGroup()
    }

    /// Undoes the last group (the innermost open group's last child, if a group is open).
    open func undoNestedGroup() {
        guard let group = undoStack.popLast() else { return }
        NotificationCenter.default.post(name: .NSUndoManagerCheckpoint, object: self)
        NotificationCenter.default.post(name: .NSUndoManagerWillUndoChange, object: self)
        run(group, as: .undoing)
        NotificationCenter.default.post(name: .NSUndoManagerDidUndoChange, object: self)
    }

    open func redo() {
        if autoGroupOpen { closeAutoGroup() }
        guard let group = redoStack.popLast() else { return }
        NotificationCenter.default.post(name: .NSUndoManagerCheckpoint, object: self)
        NotificationCenter.default.post(name: .NSUndoManagerWillRedoChange, object: self)
        run(group, as: .redoing)
        NotificationCenter.default.post(name: .NSUndoManagerDidRedoChange, object: self)
    }

    /// Runs a group's actions in reverse inside a new group, which collects what they register (the redo, or
    /// the undo again).
    private func run(_ group: Group, as newMode: Mode) {
        let previous = mode
        mode = newMode
        defer { mode = previous }
        beginUndoGrouping()
        func perform(_ g: Group) {
            for item in g.items.reversed() {
                switch item {
                case .action(let a): if let t = a.target { a.run(t) }
                case .group(let child): perform(child)
                }
            }
        }
        perform(group)
        open.last?.actionName = group.actionName
        endUndoGrouping()
    }

    // MARK: Removing

    open func removeAllActions() {
        undoStack.removeAll()
        redoStack.removeAll()
        open.removeAll()
        autoGroupOpen = false
        disableCount = 0
    }

    open func removeAllActions(withTarget target: Any) {
        let object = target as AnyObject
        func strip(_ g: Group) {
            g.items.removeAll {
                if case .action(let a) = $0 { return a.target === object || a.target == nil }
                return false
            }
            for case .group(let child) in g.items { strip(child) }
        }
        for g in undoStack + redoStack + open { strip(g) }
        undoStack.removeAll { $0.isEmpty }
        redoStack.removeAll { $0.isEmpty }
    }

    // MARK: Names

    open func setActionName(_ actionName: String) {
        if let group = open.last { group.actionName = actionName }
        else if let group = undoStack.last { group.actionName = actionName }
    }

    open var undoActionName: String { (open.last ?? undoStack.last)?.actionName ?? "" }
    open var redoActionName: String { redoStack.last?.actionName ?? "" }

    open func setActionIsDiscardable(_ discardable: Bool) {
        if let group = open.last { group.isDiscardable = discardable }
        else if let group = undoStack.last { group.isDiscardable = discardable }
    }
    open var undoActionIsDiscardable: Bool { undoStack.last?.isDiscardable ?? false }
    open var redoActionIsDiscardable: Bool { redoStack.last?.isDiscardable ?? false }

    open var undoMenuItemTitle: String { undoMenuTitle(forUndoActionName: undoActionName) }
    open var redoMenuItemTitle: String { redoMenuTitle(forUndoActionName: redoActionName) }
    open func undoMenuTitle(forUndoActionName actionName: String) -> String { actionName.isEmpty ? "Undo" : "Undo \(actionName)" }
    open func redoMenuTitle(forUndoActionName actionName: String) -> String { actionName.isEmpty ? "Redo" : "Redo \(actionName)" }
}
