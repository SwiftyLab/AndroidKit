import Foundation

// The accessibility tree UIKit exposes to the platform's accessibility services (TalkBack, Switch Access,
// uiautomator). UIKit builds an immutable snapshot of its elements on the main thread after each committed
// frame; the platform answers the services from the snapshot and sends their actions back to UIKit.

/// One node of the tree: an accessibility element, or a container (a scroll view) holding elements.
/// Frames are window pixels.
public struct AccessibilityNode: Equatable, Sendable {
    /// What the node is, which picks the platform's widget class (Android: `android.widget.Button`, …).
    public enum Role: String, Sendable {
        case view, staticText, button, link, image, textField, adjustable, toggle, scrollView, horizontalScrollView
        /// A table (or another one-column list) and a grid (a collection view): scroll views whose children
        /// are rows or items.
        case list, grid
    }

    /// A list's or grid's size, for "in list, 12 items" (Android's `CollectionInfo`).
    public struct CollectionInfo: Equatable, Sendable {
        public var rowCount: Int32
        public var columnCount: Int32
        public init(rowCount: Int32, columnCount: Int32) {
            self.rowCount = rowCount
            self.columnCount = columnCount
        }
    }

    /// Where a row or item sits in its list or grid (Android's `CollectionItemInfo`).
    public struct CollectionItemInfo: Equatable, Sendable {
        public var row: Int32
        public var column: Int32
        public var isHeading: Bool
        public init(row: Int32, column: Int32 = 0, isHeading: Bool = false) {
            self.row = row
            self.column = column
            self.isHeading = isHeading
        }
    }

    /// Whether the role scrolls its children (a scroll view, list or grid).
    public var isScrollContainer: Bool {
        role == .scrollView || role == .horizontalScrollView || role == .list || role == .grid
    }

    /// Stable while the element lives. Never `AccessibilityTree.rootID`.
    public var id: Int32
    /// The containing node, or `AccessibilityTree.rootID` for a top-level one.
    public var parent: Int32
    /// In reading order.
    public var children: [Int32]
    public var role: Role
    public var label: String?
    public var value: String?
    public var hint: String?
    /// `accessibilityIdentifier`, for UI tests (Android's view ID resource name).
    public var identifier: String?
    /// A BCP 47 language tag.
    public var language: String?
    /// x, y, width, height in window pixels.
    public var frame: SIMD4<Int32>
    /// On screen and not clipped away by a scroll view.
    public var isVisible: Bool
    /// A screen reader stops on it (an element); containers are false.
    public var isFocusable: Bool
    public var isEnabled: Bool
    public var isSelected: Bool
    public var isHeader: Bool
    /// For toggles: whether it's on.
    public var isChecked: Bool
    public var isClickable: Bool
    public var isEditable: Bool
    public var canScrollForward: Bool
    public var canScrollBackward: Bool
    /// The names of the element's custom actions, in order: `AccessibilityAction.custom(index)`.
    public var customActions: [String]
    /// A text field's placeholder, shown while it's empty (Android's hint text).
    public var placeholder: String?
    /// Secure text entry: the value is bullets.
    public var isPassword: Bool
    /// The element has the keyboard focus (a text input that is first responder).
    public var isInputFocused: Bool
    /// For lists and grids.
    public var collectionInfo: CollectionInfo?
    /// For their rows and items.
    public var collectionItemInfo: CollectionItemInfo?
    /// Paint order: a node drawn over another has a larger depth. Elements that aren't views share their
    /// container view's depth.
    public var depth: Int32

    public init(id: Int32, parent: Int32 = AccessibilityTree.rootID, children: [Int32] = [], role: Role = .view,
                label: String? = nil, value: String? = nil, hint: String? = nil, identifier: String? = nil,
                language: String? = nil, frame: SIMD4<Int32> = .zero, isVisible: Bool = true, isFocusable: Bool = true,
                isEnabled: Bool = true, isSelected: Bool = false, isHeader: Bool = false, isChecked: Bool = false,
                isClickable: Bool = false, isEditable: Bool = false, canScrollForward: Bool = false,
                canScrollBackward: Bool = false, customActions: [String] = [], placeholder: String? = nil,
                isPassword: Bool = false, isInputFocused: Bool = false, collectionInfo: CollectionInfo? = nil,
                collectionItemInfo: CollectionItemInfo? = nil, depth: Int32 = 0) {
        self.id = id
        self.parent = parent
        self.children = children
        self.role = role
        self.label = label
        self.value = value
        self.hint = hint
        self.identifier = identifier
        self.language = language
        self.frame = frame
        self.isVisible = isVisible
        self.isFocusable = isFocusable
        self.isEnabled = isEnabled
        self.isSelected = isSelected
        self.isHeader = isHeader
        self.isChecked = isChecked
        self.isClickable = isClickable
        self.isEditable = isEditable
        self.canScrollForward = canScrollForward
        self.canScrollBackward = canScrollBackward
        self.customActions = customActions
        self.placeholder = placeholder
        self.isPassword = isPassword
        self.isInputFocused = isInputFocused
        self.collectionInfo = collectionInfo
        self.collectionItemInfo = collectionItemInfo
        self.depth = depth
    }

    /// Whether a point in window pixels is inside the frame.
    public func contains(x: Float, y: Float) -> Bool {
        x >= Float(frame.x) && y >= Float(frame.y) && x < Float(frame.x + frame.z) && y < Float(frame.y + frame.w)
    }
}

/// A snapshot of every node, made on the main thread and safe to read anywhere.
public struct AccessibilityTree: Equatable, Sendable {
    /// The window itself (Android's `HOST_VIEW_ID`).
    public static let rootID: Int32 = -1

    /// The top-level nodes in reading order.
    public var roots: [Int32]
    public var nodes: [Int32: AccessibilityNode]

    public init(roots: [Int32] = [], nodes: [Int32: AccessibilityNode] = [:]) {
        self.roots = roots
        self.nodes = nodes
    }

    public subscript(id: Int32) -> AccessibilityNode? { nodes[id] }

    /// The children of a node, or of the window for `rootID`.
    public func children(of id: Int32) -> [Int32] {
        id == Self.rootID ? roots : nodes[id]?.children ?? []
    }

    /// Every node in reading order (depth first).
    public var ordered: [AccessibilityNode] {
        var result: [AccessibilityNode] = []
        func walk(_ ids: [Int32]) {
            for id in ids {
                guard let node = nodes[id] else { continue }
                result.append(node)
                walk(node.children)
            }
        }
        walk(roots)
        return result
    }

    /// The element under a point in window pixels, as touch exploration finds it: the frontmost visible
    /// focusable node there (the smallest, among nodes at the same depth), else the frontmost visible
    /// container. Nil over empty space.
    public func hitTest(x: Float, y: Float) -> Int32? {
        var best: (id: Int32, focusable: Bool, depth: Int32, area: Int64)?
        for node in nodes.values where node.isVisible && node.contains(x: x, y: y) {
            let area = Int64(node.frame.z) * Int64(node.frame.w)
            if let b = best {
                if b.focusable != node.isFocusable {
                    if b.focusable { continue }
                } else if b.depth != node.depth {
                    if node.depth < b.depth { continue }
                } else if area > b.area || (area == b.area && node.id > b.id) {
                    continue
                }
            }
            best = (node.id, node.isFocusable, node.depth, area)
        }
        return best?.id
    }
}

/// How a node changed between two trees, for the per-node events platforms send (Android's
/// `TYPE_VIEW_TEXT_CHANGED`, state-description content changes and `TYPE_VIEW_FOCUSED`).
public enum AccessibilityNodeChange: Equatable, Sendable {
    /// An editable node's text changed: `removed` UTF-16 units at `from` became `added` ones.
    case text(id: Int32, before: String, from: Int, removed: Int, added: Int)
    /// A node's value, selection or checked state changed.
    case state(Int32)
    /// A node took the keyboard focus.
    case inputFocus(Int32)
}

extension AccessibilityTree {
    /// What changed in the nodes both trees have, in this tree's reading order.
    public func changes(from old: AccessibilityTree) -> [AccessibilityNodeChange] {
        var result: [AccessibilityNodeChange] = []
        for node in ordered {
            guard let before = old.nodes[node.id] else { continue }
            if node.isEditable && before.isEditable {
                let a = Array((before.value ?? "").utf16), b = Array((node.value ?? "").utf16)
                if a != b {
                    var prefix = 0
                    while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
                    var suffix = 0
                    while suffix < a.count - prefix, suffix < b.count - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
                    result.append(.text(id: node.id, before: before.value ?? "", from: prefix,
                                        removed: a.count - prefix - suffix, added: b.count - prefix - suffix))
                }
            } else if node.value != before.value || node.isSelected != before.isSelected || node.isChecked != before.isChecked {
                result.append(.state(node.id))
            }
            if node.isInputFocused && !before.isInputFocused { result.append(.inputFocus(node.id)) }
        }
        return result
    }

    /// The node with the keyboard focus, if any.
    public var inputFocused: Int32? { ordered.first(where: \.isInputFocused)?.id }
}

/// What an accessibility service asks an element to do.
public enum AccessibilityAction: Equatable, Sendable {
    /// Double tap: `accessibilityActivate()`, else the control's action or a tap at the activation point.
    case activate
    case increment, decrement
    /// Scroll a page (or adjust an adjustable element).
    case scrollForward, scrollBackward
    /// `accessibilityPerformEscape()`.
    case escape
    /// The element's custom action at this index.
    case custom(Int)
    /// Replace an editable element's text.
    case setText(String)
    /// Give the element the keyboard focus (a text input becomes first responder, showing the keyboard), or
    /// take it away.
    case focus, clearFocus
}

/// What UIKit tells the accessibility services about.
public enum AccessibilityEvent: Equatable, Sendable {
    /// The window's contents changed (`UIAccessibility.Notification.layoutChanged`, or a new tree).
    case contentChanged
    /// A new screen (`.screenChanged`), with its title (its first heading, or its view controller's title)
    /// for the screen reader to announce.
    case screenChanged(title: String?)
    /// Move the screen reader's focus to this node.
    case focus(Int32)
    /// A scroll view scrolled (`.pageScrolled`).
    case scrolled(Int32)
    /// The node was activated (a double tap), sent once the tree shows what that did.
    case clicked(Int32)
}

/// UIKit's side of the tree: the platform calls these on the main thread.
public protocol AccessibilityTreeClient: AnyObject {
    /// An accessibility service asked an element for an action.
    func accessibilityPerform(_ action: AccessibilityAction, on id: Int32)
    /// The screen reader's focus moved (nil: nothing focused).
    func accessibilityFocusDidChange(to id: Int32?, from old: Int32?)
    /// Accessibility services started or stopped (`AccessibilityService.exposesElements` or the settings changed).
    func accessibilityStateDidChange()
}

extension AccessibilityService {
    public var exposesElements: Bool { false }
    public var treeClient: (any AccessibilityTreeClient)? { get { nil } set {} }
    public func update(_ tree: AccessibilityTree) {}
    public func send(_ event: AccessibilityEvent) {}
}

/// The latest tree and the screen reader's focus, behind a lock, for platforms whose accessibility
/// callbacks may come from another thread.
public final class AccessibilityTreeStore: @unchecked Sendable {
    private let lock = NSLock()
    private var _tree = AccessibilityTree()
    private var _focused: Int32?

    public init() {}

    public var tree: AccessibilityTree {
        lock.lock(); defer { lock.unlock() }
        return _tree
    }

    /// The node the screen reader has focused, if it's still in the tree.
    public var focused: Int32? {
        lock.lock(); defer { lock.unlock() }
        return _focused
    }

    /// Replaces the tree; returns whether it changed. Focus on a node that's gone is dropped.
    @discardableResult
    public func replace(with tree: AccessibilityTree) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard tree != _tree else { return false }
        _tree = tree
        if let f = _focused, tree.nodes[f] == nil { _focused = nil }
        return true
    }

    /// Moves the focus; returns the node that had it, or nil when the focus didn't change.
    public func setFocus(_ id: Int32?) -> (changed: Bool, old: Int32?) {
        lock.lock(); defer { lock.unlock() }
        guard id != _focused else { return (false, _focused) }
        let old = _focused
        _focused = id
        return (true, old)
    }

    public func node(_ id: Int32) -> AccessibilityNode? {
        lock.lock(); defer { lock.unlock() }
        return _tree.nodes[id]
    }
}
