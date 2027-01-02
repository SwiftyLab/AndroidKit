import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import Compositor
import Rasterizer
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// UIKit's accessibility elements, as TalkBack and other Android accessibility services see them.
//
// The informal protocol (`isAccessibilityElement`, `accessibilityLabel`, …) is declared on UIResponder (iOS
// puts it on NSObject, whose extensions Swift can't override). This file holds its defaults, the tree
// builder and the actions. After each committed frame, while an accessibility service is reading the app,
// `_AccessibilityTree` walks the windows the way VoiceOver does and hands the platform an immutable
// `AccessibilityTree` snapshot; the platform answers the services from it and sends their actions back here.

/// The values set through the informal protocol; nil until one is set.
final class _AccessibilityStorage {
    var values: [String: Any] = [:]
}

// MARK: - Storage and defaults

extension UIResponder {
    /// A value set for `key`, or what its `…Block` returns when one is set.
    func _ax<T>(_ key: String) -> T? {
        guard let values = _axStorage?.values else { return nil }
        if let block = values[key + "Block"] {
            if let b = block as? () -> T { return b() }
            if let b = block as? () -> T? { return b() }
        }
        return values[key] as? T
    }

    func _axSet(_ key: String, _ value: Any?) {
        let storage = _axStorage ?? _AccessibilityStorage()
        _axStorage = storage
        storage.values[key] = value
        _AccessibilityTree.setNeedsUpdate()
    }

    /// Labels with text, controls, text inputs, and image views given a label are elements by default. So are
    /// table and collection view cells and section headers that hold text and no controls: like VoiceOver,
    /// TalkBack reads such a row as one element, its labels joined.
    var _axDefaultIsElement: Bool {
        guard let view = self as? UIView else { return false }
        switch view {
        case let label as UILabel: return !(label.text ?? "").isEmpty
        case is UIControl, is UIKeyInput: return true
        case is UIImageView: return (_ax("label") as String?) != nil
        case is UITableViewCell, is UICollectionViewCell: return view._axCombinesContents
        case let header as UITableViewHeaderFooterView: return !header._isFooter && view._axCombinesContents
        case let header as UICollectionReusableView: return header._axIsSectionHeader && view._axCombinesContents
        default: return false
        }
    }

    /// A label's text, a button's title, a text field's placeholder; an element view without one reads the
    /// labels of what it contains, joined with commas.
    var _axDefaultLabel: String? {
        guard let view = self as? UIView else { return nil }
        switch view {
        case let label as UILabel: return label.text.flatMap { $0.isEmpty ? nil : $0 }
        case let button as UIButton:
            if let title = button.currentTitle, !title.isEmpty { return title }
        // A read-only text view reads as static text: its text is its label.
        case let textView as UITextView where !textView.isEditable:
            return textView.text.flatMap { $0.isEmpty ? nil : $0 }
        case is UITextField, is UITextView: return nil // The placeholder is the hint; the text is the value.
        default: break
        }
        guard isAccessibilityElement else { return nil }
        let parts = view.subviews.compactMap { $0._axDescendantLabel }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var _axDescendantLabel: String? {
        guard let view = self as? UIView, !view.isHidden, view.alpha >= 0.01, !view.accessibilityElementsHidden else { return nil }
        if view.isAccessibilityElement || view is UILabel {
            return view.accessibilityLabel.flatMap { $0.isEmpty ? nil : $0 }
        }
        let parts = view.subviews.compactMap { $0._axDescendantLabel }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// A switch's state ("1" or "0"), a slider's percentage, a text field's text.
    var _axDefaultValue: String? {
        switch self {
        case let toggle as UISwitch: return toggle.isOn ? "1" : "0"
        case let slider as UISlider:
            let range = slider.maximumValue - slider.minimumValue
            let fraction = range > 0 ? (slider.value - slider.minimumValue) / range : 0
            return "\(Int((fraction * 100).rounded()))%"
        case let field as UITextField:
            // Secure text reads as its length, not its characters.
            guard field.isSecureTextEntry, let text = field.text else { return field.text }
            return String(repeating: "\u{2022}", count: text.count)
        case let text as UITextView: return text.isEditable ? text.text : nil
        default: return nil
        }
    }

    var _axDefaultTraits: UIAccessibilityTraits {
        var traits: UIAccessibilityTraits = []
        if let control = self as? UIControl {
            if !control.isEnabled { traits.insert(.notEnabled) }
            if control.isSelected { traits.insert(.selected) }
        }
        switch self {
        case is UISwitch: traits.formUnion([.button, .toggleButton])
        case is UISlider: traits.insert(.adjustable)
        case is UIButton: traits.insert(.button)
        case let label as UILabel:
            traits.insert(.staticText)
            if label.superview is UINavigationBar { traits.insert(.header) }
        case is UIImageView: traits.insert(.image)
        case let textView as UITextView where !textView.isEditable: traits.insert(.staticText)
        case let cell as UITableViewCell:
            if cell.isSelected || cell.accessoryType == .checkmark { traits.insert(.selected) }
        case let cell as UICollectionViewCell:
            if cell.isSelected || cell._axShowsCheckmark { traits.insert(.selected) }
        case let header as UITableViewHeaderFooterView:
            if !header._isFooter { traits.insert(.header) }
        case let header as UICollectionReusableView:
            if header._axIsSectionHeader { traits.insert(.header) }
        default: break
        }
        return traits
    }

    /// A view's bounds in screen coordinates; zero for anything else.
    var _axDefaultFrame: CGRect {
        guard let view = self as? UIView, let window = view.window else { return .zero }
        let rect = view.convert(view.bounds, to: nil)
        return rect.offsetBy(dx: window.frame.minX, dy: window.frame.minY)
    }

    /// Whether the receiver is a text input that can be edited (a read-only text view isn't).
    var _axIsEditableTextInput: Bool {
        guard self is UIView, self is UIKeyInput else { return false }
        return (self as? UITextView)?.isEditable ?? true
    }

    /// Controls, editable text inputs, cells of a list that lets them be selected, elements with an
    /// interactive trait, and views with a tap gesture recognizer respond to a double tap. A recognizer counts
    /// on the view itself or on an ancestor below the view controller's root view and any scroll view: one on
    /// the root (often there to dismiss the keyboard) doesn't make every label on the screen a button.
    var _axDefaultRespondsToUserInteraction: Bool {
        if self is UIControl || _axIsEditableTextInput { return true }
        if let cell = self as? UITableViewCell, let table = cell._axAncestor(UITableView.self), table._accessibilityCanSelect(cell) { return true }
        if let cell = self as? UICollectionViewCell, let grid = cell._axAncestor(UICollectionView.self), grid._accessibilityCanSelect(cell) { return true }
        if !accessibilityTraits.isDisjoint(with: [.button, .link, .adjustable, .toggleButton, .keyboardKey]) { return true }
        var view = self as? UIView
        var isSelf = true
        while let v = view {
            if !isSelf, v.next is UIViewController || v is UIScrollView || v is UIWindow { break }
            if v.gestureRecognizers?.contains(where: { $0 is UITapGestureRecognizer && $0.isEnabled }) == true { return true }
            if v.next is UIViewController { break }
            view = v.superview
            isSelf = false
        }
        return false
    }

    /// The nearest ancestor of a type (a cell's table or collection view).
    func _axAncestor<T: UIView>(_ type: T.Type) -> T? {
        var view = (self as? UIView)?.superview
        while let v = view {
            if let match = v as? T { return match }
            view = v.superview
        }
        return nil
    }

    /// The frontmost element at a point in the receiver's coordinates (screen coordinates for non-views);
    /// among elements of the same view (a container's `accessibilityElements`), the smallest.
    func _axHitTest(_ point: CGPoint) -> Any? {
        let screenPoint: CGPoint
        if let view = self as? UIView {
            guard let window = view.window else { return nil }
            let p = view.convert(point, to: nil)
            screenPoint = CGPoint(x: p.x + window.frame.minX, y: p.y + window.frame.minY)
        } else {
            screenPoint = point
        }
        func area(_ r: UIResponder) -> CGFloat { r.accessibilityFrame.width * r.accessibilityFrame.height }
        return _AccessibilityTree.elements(in: self)
            .filter { $0.object.accessibilityFrame.contains(screenPoint) }
            .min { $0.depth != $1.depth ? $0.depth > $1.depth : area($0.object) < area($1.object) }?.object
    }
}

extension UIView {
    /// Whether the view reads as one element made of the text inside it: it holds some text, and no
    /// controls, text inputs, scroll views, other interactive elements, or views the app made elements of
    /// their own (a content view given `isAccessibilityElement`), which keep their own focus, label and
    /// identifier, as on iOS.
    var _axCombinesContents: Bool {
        func interactive(_ v: UIView) -> Bool {
            for s in v.subviews where !s.isHidden && s.alpha >= 0.01 && !s.accessibilityElementsHidden {
                // A list cell's decorative accessories (a disclosure chevron, a checkmark) are part of the row.
                if let accessory = s as? _UICellAccessoryView, !accessory.isAccessibilityElement { continue }
                if s is UIControl || s is UIKeyInput || s is UIScrollView { return true }
                if !(s is UILabel), s.isAccessibilityElement,
                   !s.accessibilityTraits.isDisjoint(with: [.button, .link, .adjustable, .toggleButton]) { return true }
                // Labels and labelled images are elements by default and read as part of the row; any other
                // view is one because the app said so.
                if !(s is UILabel), !(s is UIImageView), s.isAccessibilityElement { return true }
                if interactive(s) { return true }
            }
            return false
        }
        return !interactive(self) && subviews.contains { $0._axDescendantLabel != nil }
    }
}

extension UICollectionReusableView {
    /// A section header supplementary view (not a cell).
    var _axIsSectionHeader: Bool { !(self is UICollectionViewCell) && _elementKind == UICollectionView.elementKindSectionHeader }
}

// MARK: - Accessibility elements and custom actions

/// An element that isn't a view, which a container lists in `accessibilityElements`.
@preconcurrency @MainActor open class UIAccessibilityElement: UIResponder, UIAccessibilityIdentification {
    public init(accessibilityContainer container: Any) {
        accessibilityContainer = container as AnyObject
        super.init()
    }

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    /// The view (or element) that lists this element.
    open weak var accessibilityContainer: AnyObject?
    open var accessibilityIdentifier: String? { didSet { _AccessibilityTree.setNeedsUpdate() } }

    /// The frame in the container's coordinates; when set, it follows the container as it moves.
    open var accessibilityFrameInContainerSpace: CGRect = .zero {
        // Containers often set it again from their `accessibilityElements` getter, which the tree builder
        // reads: an unchanged frame mustn't ask for another tree, or the builder would never rest.
        didSet { if accessibilityFrameInContainerSpace != oldValue { _AccessibilityTree.setNeedsUpdate() } }
    }

    open override var accessibilityFrame: CGRect {
        get {
            if let frame: CGRect = _ax("frame") { return frame }
            guard accessibilityFrameInContainerSpace != .zero else { return .zero }
            var container = accessibilityContainer
            while let element = container as? UIAccessibilityElement { container = element.accessibilityContainer }
            guard let view = container as? UIView else { return .zero }
            return UIAccessibility.convertToScreenCoordinates(accessibilityFrameInContainerSpace, in: view)
        }
        set { super.accessibilityFrame = newValue }
    }

    /// True by default: an element exists to be read.
    open override var isAccessibilityElement: Bool { get { _ax("isElement") ?? true } set { super.isAccessibilityElement = newValue } }
    open override var accessibilityLabel: String? { get { super.accessibilityLabel } set { super.accessibilityLabel = newValue } }
    open override var accessibilityHint: String? { get { super.accessibilityHint } set { super.accessibilityHint = newValue } }
    open override var accessibilityValue: String? { get { super.accessibilityValue } set { super.accessibilityValue = newValue } }
    open override var accessibilityTraits: UIAccessibilityTraits { get { super.accessibilityTraits } set { super.accessibilityTraits = newValue } }

    // MARK: @generated stubs begin UIAccessibilityElement
    // MARK: @generated stubs end
}

/// An action a screen reader offers for an element besides activating it (TalkBack lists them in its
/// actions menu).
@preconcurrency @MainActor open class UIAccessibilityCustomAction: NSObject {
    public typealias Handler = (UIAccessibilityCustomAction) -> Bool

    nonisolated public static let editCategory: String = "UIAccessibilityCustomActionCategoryEdit"

    open var name: String
    open var attributedName: NSAttributedString {
        get { NSAttributedString(string: name) }
        set { name = newValue.string }
    }
    open var image: UIImage?
    open var actionHandler: UIAccessibilityCustomAction.Handler?
    open weak var target: AnyObject?
    /// Called on a target that adopts `SelectorPerforming` (there's no ObjC runtime).
    open var selector: Selector
    open var category: String?

    public override init() {
        name = ""
        selector = Selector("")
        super.init()
    }

    public init(name: String, actionHandler: @escaping UIAccessibilityCustomAction.Handler) {
        self.name = name
        self.actionHandler = actionHandler
        selector = Selector("")
        super.init()
    }

    public convenience init(name: String, image: UIImage?, actionHandler: @escaping UIAccessibilityCustomAction.Handler) {
        self.init(name: name, actionHandler: actionHandler)
        self.image = image
    }

    public convenience init(attributedName: NSAttributedString, actionHandler: @escaping UIAccessibilityCustomAction.Handler) {
        self.init(name: attributedName.string, actionHandler: actionHandler)
    }

    public convenience init(attributedName: NSAttributedString, image: UIImage?, actionHandler: @escaping UIAccessibilityCustomAction.Handler) {
        self.init(name: attributedName.string, image: image, actionHandler: actionHandler)
    }

    public init(name: String, target: Any?, selector: Selector) {
        self.name = name
        self.target = target as AnyObject?
        self.selector = selector
        super.init()
    }

    public convenience init(name: String, image: UIImage?, target: Any?, selector: Selector) {
        self.init(name: name, target: target, selector: selector)
        self.image = image
    }

    public convenience init(attributedName: NSAttributedString, target: Any?, selector: Selector) {
        self.init(name: attributedName.string, target: target, selector: selector)
    }

    public convenience init(attributedName: NSAttributedString, image: UIImage?, target: Any?, selector: Selector) {
        self.init(name: attributedName.string, image: image, target: target, selector: selector)
    }

    /// Runs the handler, or sends the selector to the target.
    @discardableResult
    func _perform() -> Bool {
        if let actionHandler { return actionHandler(self) }
        guard let performer = target as? SelectorPerforming else { return false }
        performer.perform(selector, with: self)
        return true
    }

    // MARK: @generated stubs begin UIAccessibilityCustomAction
    // MARK: @generated stubs end
}

// MARK: - The tree

/// Builds the platform's `AccessibilityTree` from the windows, keeps element IDs stable, and runs what the
/// accessibility services ask for.
@MainActor final class _AccessibilityTree: AccessibilityTreeClient {
    static let shared = _AccessibilityTree()

    private final class Entry {
        weak var object: UIResponder?
        let id: Int32
        /// For a list's cell: the row it stands for. The ID belongs to the row, not to the cell, which the
        /// list hands to another row when it reuses it.
        var row: RowKey?
        init(_ object: UIResponder, _ id: Int32) { self.object = object; self.id = id }
    }

    /// A row or item of a table or collection view.
    private struct RowKey: Hashable {
        var list: ObjectIdentifier
        var indexPath: IndexPath
    }

    private var entriesByObject: [ObjectIdentifier: Entry] = [:]
    private var entries: [Int32: Entry] = [:]
    private var entriesByRow: [RowKey: Entry] = [:]
    private var nextID: Int32 = 1
    /// The tree last handed to the platform.
    private(set) var tree = AccessibilityTree()
    private var published = false
    private(set) var updateScheduled = false
    /// The element the screen reader has focused, and its node.
    private(set) weak var focusedObject: UIResponder?
    private var focusedID: Int32?

    /// Notifications waiting for the next tree, so a new screen's elements exist when focus moves there.
    private enum Pending { case screenChanged(Any?), layoutChanged(Any?), scrolled(UIScrollView), activated(Int32) }
    private var pending: [Pending] = []

    private var service: (any AccessibilityService)? { Platforms.current?.accessibility }

    /// Rebuilds the tree soon (at the latest after the current main queue turn), for changes that don't
    /// draw anything, like a new label.
    static func setNeedsUpdate() { shared.scheduleUpdate() }

    func scheduleUpdate() {
        guard !updateScheduled, let service, service.exposesElements else { return }
        updateScheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.updateScheduled = false
                self.update()
            }
        }
    }

    /// Rebuilds the tree, if a service reads it, and gives it to the platform when it changed; then sends
    /// the notifications posted since. UIKit calls it after each committed frame.
    func update() {
        guard let service else { return }
        if service.treeClient == nil {
            // A new service (e.g. after Android recreated the activity) has no tree and nothing focused yet.
            service.treeClient = self
            published = false
            dropFocus()
        } else if service.treeClient !== self {
            // Something else drives this service's tree: leave it, and publish again once it's handed back.
            published = false
            pending = []
            return
        }
        guard service.exposesElements else {
            published = false
            pending = []
            dropFocus()
            return
        }
        let new = build(windows: UIApplication._shared?.windows.filter { !$0.isHidden } ?? [], scale: UIScreen.main.scale)
        if new != tree || !published {
            tree = new
            published = true
            service.update(new)
            // The focused element left the screen: the platform dropped its focus too.
            if let focusedID, new[focusedID] == nil { dropFocus() }
        }
        // The focused row's cell was reused (the tree may look the same): the focus stays on the row, now
        // shown by this cell.
        if let focusedID, let object = object(for: focusedID), object !== focusedObject { focusedObject = object }
        let events = pending
        pending = []
        for event in events {
            switch event {
            case .screenChanged(let argument):
                service.send(.screenChanged(title: screenTitle()))
                if let id = focusTarget(argument) { service.send(.focus(id)) }
            case .layoutChanged(let argument):
                service.send(.contentChanged)
                if argument != nil, let id = focusTarget(argument) { service.send(.focus(id)) }
            case .scrolled(let scrollView):
                if let id = id(of: scrollView) { service.send(.scrolled(id)) }
            case .activated(let id):
                if new[id] != nil { service.send(.clicked(id)) }
            }
        }
    }

    /// Queues a notification for after the next tree, when a service reads it.
    /// Forgets the screen reader's focus, telling the element and removing the ring.
    private func dropFocus() {
        let focused = focusedObject
        focusedObject = nil
        focusedID = nil
        guard let focused else { return }
        focused.accessibilityElementDidLoseFocus()
        Platforms.current?.requestFrame()
    }

    func post(_ notification: UIAccessibility.Notification, argument: Any?) {
        guard let service, service.exposesElements else { return }
        switch notification {
        case .screenChanged: pending.append(.screenChanged(argument))
        case .layoutChanged: pending.append(.layoutChanged(argument))
        default: return
        }
        scheduleUpdate()
    }

    func didScroll(_ scrollView: UIScrollView) {
        guard let service, service.exposesElements else { return }
        pending.append(.scrolled(scrollView))
        scheduleUpdate()
    }

    /// What a new screen is called: its first visible heading (a navigation bar's title is one), else the
    /// title of the view controller on top.
    private func screenTitle() -> String? {
        if let header = tree.ordered.first(where: { $0.isHeader && $0.isVisible }), let label = header.label, !label.isEmpty {
            return label
        }
        let window = UIApplication._shared?.windows.last { !$0.isHidden && $0.isKeyWindow }
        var top = window?.rootViewController
        while true {
            if let presented = top?.presentedViewController { top = presented }
            else if let navigation = top as? UINavigationController, let next = navigation.topViewController { top = next }
            else { break }
        }
        let title = top?.navigationItem.title ?? top?.title
        return title?.isEmpty == false ? title : nil
    }

    /// The node to focus for a screen or layout change: the argument's element, the first element inside it,
    /// or the first element on screen.
    private func focusTarget(_ argument: Any?) -> Int32? {
        let ordered = tree.ordered.filter { $0.isFocusable }
        // Not a row that scrolled under a bar, while there's anything else.
        let bars = visibleBars()
        func isCovered(_ node: AccessibilityNode) -> Bool {
            guard let view = entries[node.id]?.object as? UIView else { return false }
            let frame = view.accessibilityFrame
            return bars.contains { $0.covered.contains(CGPoint(x: frame.midX, y: frame.midY)) && !view.isDescendant(of: $0.bar) }
        }
        if let object = argument as? UIResponder {
            if let id = id(of: object), tree[id]?.isFocusable == true { return id }
            if let view = object as? UIView {
                let inside = ordered.filter { (entries[$0.id]?.object as? UIView)?.isDescendant(of: view) == true }
                if let node = inside.first(where: { $0.isVisible && !isCovered($0) }) ?? inside.first { return node.id }
            }
        }
        return (ordered.first { $0.isVisible && !isCovered($0) } ?? ordered.first(where: \.isVisible) ?? ordered.first)?.id
    }

    /// The navigation bars, toolbars and tab bars on screen, which list content scrolls under, with what each
    /// covers: a bar by a screen edge's safe area fills that too.
    private func visibleBars() -> [(bar: UIView, covered: CGRect)] {
        var result: [(bar: UIView, covered: CGRect)] = []
        func visit(_ view: UIView, _ window: UIWindow) {
            guard !view.isHidden, view.alpha >= 0.01 else { return }
            if view is UINavigationBar || view is UIToolbar || view is UITabBar {
                var frame = view.accessibilityFrame
                let screen = window.accessibilityFrame, safe = window.safeAreaInsets
                if frame.minY <= screen.minY + safe.top + 1 { frame = CGRect(x: frame.minX, y: screen.minY, width: frame.width, height: frame.maxY - screen.minY) }
                if frame.maxY >= screen.maxY - safe.bottom - 1 { frame.size.height = screen.maxY - frame.minY }
                result.append((view, frame))
                return
            }
            if view is UITableView || view is UICollectionView { return }
            for s in view.subviews { visit(s, window) }
        }
        for window in UIApplication._shared?.windows ?? [] { visit(window, window) }
        return result
    }

    // MARK: IDs

    func id(of object: UIResponder) -> Int32? {
        guard let entry = entriesByObject[ObjectIdentifier(object)], entry.object === object else { return nil }
        return entry.id
    }

    func object(for id: Int32) -> UIResponder? { entries[id]?.object }

    private func makeID(_ object: UIResponder) -> Int32 {
        let existing = entriesByObject[ObjectIdentifier(object)].flatMap { $0.object === object ? $0 : nil }
        if let row = rowKey(object) {
            if let existing, existing.row == row { return existing.id }
            // The cell stands for another row than before (or none): it leaves its old row's entry, which
            // the row's next cell takes over.
            if let existing { existing.object = nil }
            if let entry = entriesByRow[row] {
                if let previous = entry.object, previous !== object, entriesByObject[ObjectIdentifier(previous)] === entry {
                    entriesByObject[ObjectIdentifier(previous)] = nil
                }
                entry.object = object
                entriesByObject[ObjectIdentifier(object)] = entry
                return entry.id
            }
            let entry = newEntry(object)
            entry.row = row
            entriesByRow[row] = entry
            return entry.id
        }
        if let existing {
            guard let row = existing.row else { return existing.id }
            // A cell no longer in a list: it leaves its row.
            existing.object = nil
            entriesByRow[row] = nil
        }
        return newEntry(object).id
    }

    private func newEntry(_ object: UIResponder) -> Entry {
        let entry = Entry(object, nextID)
        nextID = nextID == Int32.max ? 1 : nextID + 1
        entriesByObject[ObjectIdentifier(object)] = entry
        entries[entry.id] = entry
        return entry
    }

    /// The row a table or collection view cell shows; nil for anything else.
    private func rowKey(_ object: UIResponder) -> RowKey? {
        if let cell = object as? UITableViewCell, let table = cell._axAncestor(UITableView.self), let ip = table.indexPath(for: cell) {
            return RowKey(list: ObjectIdentifier(table), indexPath: ip)
        }
        if let cell = object as? UICollectionViewCell, let grid = cell._axAncestor(UICollectionView.self), let ip = grid.indexPath(for: cell) {
            return RowKey(list: ObjectIdentifier(grid), indexPath: ip)
        }
        return nil
    }

    /// Forgets the elements that were deallocated, and rows whose cell went to another row or left.
    private func prune() {
        for (key, entry) in entriesByObject where entry.object.map(ObjectIdentifier.init) != key {
            entriesByObject[key] = nil
        }
        for (id, entry) in entries where entry.object == nil {
            entries[id] = nil
            if let row = entry.row, entriesByRow[row] === entry { entriesByRow[row] = nil }
        }
    }

    // MARK: Building

    /// One stop or group in reading order: groups (and containers) are sorted as a unit.
    private struct Item {
        var ids: [Int32]
        var key: CGRect
    }

    private var nodes: [Int32: AccessibilityNode] = [:]
    private var scale: CGFloat = 1
    /// Paint order: each view collected gets the next number, so later (frontmost) views get larger ones.
    private var depth: Int32 = 0

    /// The tree for these windows (back to front), with frames in pixels at `scale`.
    func build(windows: [UIWindow], scale: CGFloat) -> AccessibilityTree {
        prune()
        nodes = [:]
        listShapes = [:]
        defer { listShapes = [:] }
        self.scale = scale
        depth = 0
        let screen = UIScreen.main.bounds
        var roots: [Int32] = []
        for window in windows {
            roots += Self.order(collect(window, parent: AccessibilityTree.rootID, clip: screen.union(window.frame), depth: depth), fixed: false)
        }
        let result = AccessibilityTree(roots: roots, nodes: nodes)
        nodes = [:]
        return result
    }

    /// The elements inside a view or container, in reading order, with their paint order (for hit testing).
    static func elements(in object: UIResponder) -> [(object: UIResponder, depth: Int32)] {
        let builder = _AccessibilityTree.shared
        let saved = builder.nodes, savedDepth = builder.depth
        builder.depth = 0
        let items = builder.collect(object, parent: AccessibilityTree.rootID, clip: .infinite, depth: 0)
        let ids = order(items, fixed: false)
        var result: [(UIResponder, Int32)] = []
        func walk(_ ids: [Int32]) {
            for id in ids {
                if let node = builder.nodes[id] {
                    if node.isFocusable, let object = builder.object(for: id) { result.append((object, node.depth)) }
                    walk(node.children)
                }
            }
        }
        walk(ids)
        builder.nodes = saved
        builder.depth = savedDepth
        return result
    }

    private func collect(_ object: Any, parent: Int32, clip: CGRect, depth parentDepth: Int32 = 0) -> [Item] {
        guard let responder = object as? UIResponder else { return [] }
        let view = responder as? UIView
        if let view, view.isHidden || view.alpha < 0.01 { return [] }
        if responder.accessibilityElementsHidden { return [] }
        // Elements that aren't views (a container's `accessibilityElements`) sit at their container's depth.
        var depth = parentDepth
        if view != nil {
            self.depth += 1
            depth = self.depth
        }
        if responder.isAccessibilityElement {
            let node = element(responder, parent: parent, clip: clip, depth: depth)
            nodes[node.id] = node
            var items = [Item(ids: [node.id], key: responder.accessibilityFrame)]
            // A text field is an element, and so are the controls inside it.
            for view in (responder as? UITextField)?._axControls ?? [] { items += collect(view, parent: parent, clip: clip, depth: depth) }
            return items
        }

        var children: [Any]
        var fixed = true
        if let elements = responder.accessibilityElements {
            children = elements
        } else if case let count = responder.accessibilityElementCount(), count > 0 {
            children = (0..<count).compactMap { responder.accessibilityElement(at: $0) }
        } else if let view {
            fixed = false
            let visible = view.subviews.filter { !$0.isHidden && $0.alpha >= 0.01 }
            // A modal view hides its siblings.
            if let modal = visible.last(where: \.accessibilityViewIsModal) { children = [modal] } else { children = visible }
        } else {
            children = []
        }

        let frame = responder.accessibilityFrame
        var childClip = clip
        let scrollView = responder as? UIScrollView
        if let view, view.clipsToBounds || scrollView != nil { childClip = clip.intersection(frame) }
        let containerID = scrollView.map { makeID($0) }
        // A list cell whose contents are its elements is a node holding them when the app gave it an
        // identifier, so UI tests still find the row by it (XCUITest lists such a cell, with its elements
        // inside, too).
        let cellID = scrollView == nil ? view.flatMap { Self.isIdentifiedCell($0) ? makeID($0) : nil } : nil
        var items: [Item] = []
        for child in children { items += collect(child, parent: containerID ?? cellID ?? parent, clip: childClip, depth: depth) }
        let ids = Self.order(items, fixed: fixed)
        guard !ids.isEmpty else { return [] }

        if let scrollView, let containerID {
            nodes[containerID] = container(scrollView, id: containerID, parent: parent, children: ids, clip: clip, depth: depth)
            return [Item(ids: [containerID], key: frame)]
        }
        if let view, let cellID {
            nodes[cellID] = AccessibilityNode(
                id: cellID, parent: parent, children: ids, role: .view, identifier: view.accessibilityIdentifier,
                frame: pixels(frame), isVisible: Self.isVisible(frame, in: clip), isFocusable: false,
                isSelected: view.accessibilityTraits.contains(.selected), collectionItemInfo: collectionItemInfo(view), depth: depth)
            return [Item(ids: [cellID], key: frame)]
        }
        if fixed || responder.shouldGroupAccessibilityChildren {
            let key = frame == .zero ? items.map(\.key).reduce(CGRect.null) { $0.union($1) } : frame
            return [Item(ids: ids, key: key)]
        }
        return items
    }

    private static func isIdentifiedCell(_ view: UIView) -> Bool {
        (view is UITableViewCell || view is UICollectionViewCell) && !(view.accessibilityIdentifier ?? "").isEmpty
    }

    /// Reading order: as listed for `accessibilityElements`, else top to bottom and, within a row, left to right.
    private static func order(_ items: [Item], fixed: Bool) -> [Int32] {
        guard !fixed else { return items.flatMap(\.ids) }
        let sorted = items.enumerated().sorted { a, b in
            let ka = a.element.key, kb = b.element.key
            let overlap = min(ka.maxY, kb.maxY) - max(ka.minY, kb.minY)
            let sameRow = overlap > min(ka.height, kb.height) / 2
            if !sameRow, ka.minY != kb.minY { return ka.minY < kb.minY }
            if ka.minX != kb.minX { return ka.minX < kb.minX }
            return a.offset < b.offset
        }
        return sorted.flatMap(\.element.ids)
    }

    private func pixels(_ rect: CGRect) -> SIMD4<Int32> {
        guard !rect.isNull, !rect.isInfinite, rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite
        else { return .zero }
        func clamp(_ v: CGFloat) -> Int32 { Int32(max(-1e9, min(1e9, v))) }
        let x = clamp((rect.minX * scale).rounded(.down)), y = clamp((rect.minY * scale).rounded(.down))
        let r = clamp((rect.maxX * scale).rounded(.up)), b = clamp((rect.maxY * scale).rounded(.up))
        return SIMD4(x, y, max(0, r - x), max(0, b - y))
    }

    private static func isVisible(_ frame: CGRect, in clip: CGRect) -> Bool {
        let visible = frame.intersection(clip)
        return !visible.isNull && visible.width > 0 && visible.height > 0
    }

    private func element(_ r: UIResponder, parent: Int32, clip: CGRect, depth: Int32) -> AccessibilityNode {
        let id = makeID(r)
        let frame = r.accessibilityFrame
        var traits = r.accessibilityTraits
        // A button stays a button when the app sets its traits without `.button` (`[.selected]` for a
        // selected tab), as VoiceOver and XCUITest still treat it.
        if r is UIButton, traits.isDisjoint(with: [.button, .link, .adjustable, .toggleButton, .searchField, .keyboardKey]) {
            traits.insert(.button)
        }
        let label = r._axSpokenLabel.flatMap { $0.isEmpty ? nil : $0 }
        let value = r.accessibilityValue.flatMap { $0.isEmpty ? nil : $0 }
        // A read-only text view is static text, not an edit box.
        let isTextInput = r._axIsEditableTextInput
        let field = r as? UITextField
        let role: AccessibilityNode.Role
        if traits.contains(.adjustable) { role = .adjustable }
        else if traits.contains(.toggleButton) { role = .toggle }
        else if isTextInput || traits.contains(.searchField) { role = .textField }
        else if traits.contains(.button) { role = .button }
        else if traits.contains(.link) { role = .link }
        else if traits.contains(.image) { role = .image }
        else if traits.contains(.staticText) { role = .staticText }
        else { role = .view }
        let enabled = !traits.contains(.notEnabled)
        let identifier = (r as? UIAccessibilityIdentification)?.accessibilityIdentifier ?? r.accessibilityIdentifierBlock?()
        return AccessibilityNode(
            id: id, parent: parent, role: role, label: label, value: value,
            hint: r.accessibilityHint.flatMap { $0.isEmpty ? nil : $0 }, identifier: identifier,
            language: r.accessibilityLanguage ?? r._axSpeechLanguage, frame: pixels(frame), isVisible: Self.isVisible(frame, in: clip),
            isFocusable: true, isEnabled: enabled, isSelected: traits.contains(.selected), isHeader: traits.contains(.header),
            isChecked: role == .toggle && (value == "1" || traits.contains(.selected)),
            isClickable: enabled && (r.accessibilityRespondsToUserInteraction || [.button, .link, .toggle, .textField].contains(role)),
            isEditable: isTextInput && enabled,
            canScrollForward: role == .adjustable && enabled, canScrollBackward: role == .adjustable && enabled,
            customActions: _AccessibilityActions.customActions(of: r).map(\.name),
            placeholder: field?.placeholder.flatMap { $0.isEmpty ? nil : $0 }, isPassword: field?.isSecureTextEntry ?? false,
            isInputFocused: isTextInput && r.isFirstResponder, collectionItemInfo: collectionItemInfo(r), depth: depth)
    }

    // MARK: Lists and grids

    /// A table's rows, or a collection view's items in lines of as many items as its widest visible line
    /// has. A vertical list's lines are rows; a horizontal flow layout's are columns.
    private struct ListShape {
        var horizontal = false
        /// Items in a line (columns of a vertical grid, rows of a horizontal one).
        var across: Int
        /// The lines before each section.
        var linesBefore: [Int]
        var lineCount: Int
    }

    private var listShapes: [ObjectIdentifier: ListShape] = [:]

    private func shape(_ list: UIScrollView) -> ListShape? {
        if let cached = listShapes[ObjectIdentifier(list)] { return cached }
        var counts: [Int]
        var across = 1
        var horizontal = false
        if let table = list as? UITableView {
            counts = (0..<table.numberOfSections).map { table.numberOfRows(inSection: $0) }
        } else if let grid = list as? UICollectionView {
            counts = (0..<grid.numberOfSections).map { grid.numberOfItems(inSection: $0) }
            horizontal = (grid.collectionViewLayout as? UICollectionViewFlowLayout)?.scrollDirection == .horizontal
            // The widest line of visible cells: a row, or a column when the layout scrolls sideways.
            var lines: [Int: [CGFloat: Int]] = [:]
            for cell in grid.visibleCells {
                guard let ip = grid.indexPath(for: cell) else { continue }
                lines[ip.section, default: [:]][(horizontal ? cell.frame.minX : cell.frame.minY).rounded(), default: 0] += 1
            }
            across = max(1, lines.values.flatMap(\.values).max() ?? 1)
        } else {
            return nil
        }
        var before: [Int] = []
        var total = 0
        for count in counts {
            before.append(total)
            total += (count + across - 1) / across
        }
        let result = ListShape(horizontal: horizontal, across: across, linesBefore: before, lineCount: total)
        listShapes[ObjectIdentifier(list)] = result
        return result
    }

    private func collectionItemInfo(_ r: UIResponder) -> AccessibilityNode.CollectionItemInfo? {
        let list: UIScrollView?, indexPath: IndexPath?
        if let cell = r as? UITableViewCell, let table = cell._axAncestor(UITableView.self) {
            list = table
            indexPath = table.indexPath(for: cell)
        } else if let cell = r as? UICollectionViewCell, let grid = cell._axAncestor(UICollectionView.self) {
            list = grid
            indexPath = grid.indexPath(for: cell)
        } else {
            return nil
        }
        guard let list, let indexPath, let shape = shape(list), shape.linesBefore.indices.contains(indexPath.section) else { return nil }
        let index = list is UITableView ? indexPath.row : indexPath.item
        let line = Int32(clamping: shape.linesBefore[indexPath.section] + index / shape.across)
        let position = Int32(clamping: index % shape.across)
        return shape.horizontal ? AccessibilityNode.CollectionItemInfo(row: position, column: line)
                                : AccessibilityNode.CollectionItemInfo(row: line, column: position)
    }

    private func container(_ scrollView: UIScrollView, id: Int32, parent: Int32, children: [Int32], clip: CGRect, depth: Int32) -> AccessibilityNode {
        let frame = scrollView.accessibilityFrame
        let range = Self.scrollRange(scrollView)
        let horizontal = range.horizontal && !range.vertical
        let offset = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
        let bounds = horizontal ? range.x : range.y
        let scrollable = scrollView.isScrollEnabled && (horizontal ? range.horizontal : range.vertical)
        let listShape = shape(scrollView)
        let role: AccessibilityNode.Role = scrollView is UITableView ? .list : scrollView is UICollectionView ? .grid
            : horizontal ? .horizontalScrollView : .scrollView
        return AccessibilityNode(
            id: id, parent: parent, children: children, role: role,
            label: scrollView.accessibilityLabel, identifier: scrollView.accessibilityIdentifier, frame: pixels(frame),
            isVisible: Self.isVisible(frame, in: clip), isFocusable: false,
            canScrollForward: scrollable && offset < bounds.upperBound - 0.5,
            canScrollBackward: scrollable && offset > bounds.lowerBound + 0.5,
            collectionInfo: listShape.map {
                $0.horizontal ? .init(rowCount: Int32(clamping: $0.across), columnCount: Int32(clamping: $0.lineCount))
                              : .init(rowCount: Int32(clamping: $0.lineCount), columnCount: Int32(clamping: $0.across))
            },
            depth: depth)
    }

    /// The offsets a scroll view can take on each axis, and whether it scrolls on that axis.
    static func scrollRange(_ s: UIScrollView) -> (x: ClosedRange<CGFloat>, y: ClosedRange<CGFloat>, horizontal: Bool, vertical: Bool) {
        let inset = s.adjustedContentInset
        let minX = -inset.left, minY = -inset.top
        let maxX = max(minX, s.contentSize.width + inset.right - s.bounds.width)
        let maxY = max(minY, s.contentSize.height + inset.bottom - s.bounds.height)
        return (minX...maxX, minY...maxY, maxX - minX > 0.5, maxY - minY > 0.5)
    }

    // MARK: Focus ring

    /// The screen reader's focus, drawn over the windows. Android draws it for ordinary views, but not into
    /// a surface native code owns, so UIKit draws it like TalkBack's: a green rounded rectangle.
    func focusRing() -> RenderNode? {
        guard let element = focusedObject, service?.exposesElements == true else { return nil }
        let frame = element.accessibilityFrame
        guard !frame.isNull, frame.width > 0, frame.height > 0 else { return nil }
        let width: CGFloat = 3
        let rect = frame.insetBy(dx: -width, dy: -width)
        var node = RenderNode()
        node.transform = .translation(Float(rect.minX), Float(rect.minY))
        node.bounds = SIMD4(0, 0, Float(rect.width), Float(rect.height))
        node.borderWidth = Float(width)
        node.borderColor = Color(straightR: 0.3, g: 0.69, b: 0.31, a: 1)
        node.cornerRadius = Float(width) * 2
        return node
    }

    // MARK: AccessibilityTreeClient

    nonisolated func accessibilityPerform(_ action: AccessibilityAction, on id: Int32) {
        MainActor.assumeIsolated {
            guard let object = object(for: id) else { return }
            _AccessibilityActions.perform(action, on: object)
            // Like a view's click event, after the tree shows the new state (a checkmark, a switch's value).
            if action == .activate, service?.exposesElements == true { pending.append(.activated(id)) }
            scheduleUpdate()
        }
    }

    nonisolated func accessibilityFocusDidChange(to id: Int32?, from old: Int32?) {
        MainActor.assumeIsolated {
            let previous = focusedObject
            let new = id.flatMap { object(for: $0) }
            focusedObject = new
            focusedID = new == nil ? nil : id
            Platforms.current?.requestFrame()
            if previous !== new { previous?.accessibilityElementDidLoseFocus() }
            guard let new, previous !== new else { return }
            new.accessibilityElementDidBecomeFocused()
            var info: [AnyHashable: Any] = [UIAccessibility.focusedElementUserInfoKey: new,
                                            UIAccessibility.assistiveTechnologyUserInfoKey: UIAccessibility.AssistiveTechnologyIdentifier.notificationVoiceOver]
            if let previous { info[UIAccessibility.unfocusedElementUserInfoKey] = previous }
            NotificationCenter.default.post(name: UIAccessibility.elementFocusedNotification, object: nil, userInfo: info)
        }
    }

    nonisolated func accessibilityStateDidChange() {
        MainActor.assumeIsolated {
            _AccessibilityState.refresh(posting: true)
            published = false
            // Redraw, so the focus ring goes away when the services stop.
            Platforms.current?.requestFrame()
            scheduleUpdate()
        }
    }
}

// MARK: - Actions

/// What a service's actions do, as VoiceOver does them on iOS.
@MainActor enum _AccessibilityActions {
    static func perform(_ action: AccessibilityAction, on element: UIResponder) {
        switch action {
        case .activate: activate(element)
        case .increment: element.accessibilityIncrement()
        case .decrement: element.accessibilityDecrement()
        case .scrollForward, .scrollBackward:
            let forward = action == .scrollForward
            if element.accessibilityTraits.contains(.adjustable) {
                if forward { element.accessibilityIncrement() } else { element.accessibilityDecrement() }
            } else {
                scroll(from: element, forward: forward)
            }
        case .escape: escape(from: element)
        case .custom(let index):
            let actions = customActions(of: element)
            guard actions.indices.contains(index) else { return }
            actions[index]._perform()
        case .setText(let text):
            // UIKit's text controls edit as typing does: the delegate may refuse, and the change notifies.
            if let field = element as? UITextField {
                // One line, as typing and pasting give it.
                guard field.isEnabled else { return }
                let line = UITextField._singleLine(text.replacingOccurrences(of: "\t", with: ""))
                // The input method restarts with the new text, as Android's EditText does for this action.
                if field._editor.replace(NSRange(location: 0, length: field._editor.length), with: line) { field._editor.noteWholeTextReplaced() }
                return
            }
            if let view = element as? UITextView {
                guard view.isEditable else { return }
                if view._editor.replace(NSRange(location: 0, length: view._editor.length), with: text) { view._editor.noteWholeTextReplaced() }
                return
            }
            guard let input = element as? UIKeyInput else { return }
            var guardCount = 100_000
            while input.hasText, guardCount > 0 { input.deleteBackward(); guardCount -= 1 }
            if !text.isEmpty { input.insertText(text) }
        case .focus:
            if element.canBecomeFirstResponder { element.becomeFirstResponder() }
        case .clearFocus:
            if element.isFirstResponder { element.resignFirstResponder() }
        }
    }

    /// The element's custom actions, its rotors' (AccessibilityRotors.swift), then "Show Menu" when it (or the view it's part of) has a context menu
    /// interaction: TalkBack has no long press to open one, so it's in the actions menu, as VoiceOver offers it.
    static func customActions(of element: UIResponder) -> [UIAccessibilityCustomAction] {
        let own = (element.accessibilityCustomActions ?? []) + rotorActions(of: element)
        guard let interaction = contextMenuInteraction(for: element) else { return own }
        let asControlMenu = interaction.view is UIControl
        return own + [UIAccessibilityCustomAction(name: "Show Menu") { [weak interaction] _ in
            interaction?._presentWithoutTouch(asControlMenu: asControlMenu) ?? false
        }]
    }

    /// The context menu interaction on the element's view, or on an ancestor it's the only element of (a label
    /// on a card with the interaction). A control whose menu is its primary action already opens it on
    /// activation.
    static func contextMenuInteraction(for element: UIResponder) -> UIContextMenuInteraction? {
        var current = element as? UIView
        while let view = current, !(view is UIWindow), !(view is UIScrollView) {
            if view !== element, view.isAccessibilityElement { return nil }
            if let interaction = view.interactions.lazy.compactMap({ $0 as? UIContextMenuInteraction }).first {
                if let control = view as? UIControl, control.showsMenuAsPrimaryAction { return nil }
                // A control's own menu interaction is there only while it has a menu.
                if let control = view as? UIControl, control._controlMenu == nil, (interaction.delegate as AnyObject?) === control { return nil }
                return interaction
            }
            current = view.superview
        }
        return nil
    }

    /// `accessibilityActivate()`; if that declines: a button's action, a text input taking focus, or a tap
    /// at the activation point (which reaches gesture recognizers and other controls).
    static func activate(_ element: UIResponder) {
        if element.accessibilityActivate() { return }
        // A control whose menu is its primary action shows it (Interaction/UIContextMenuInteraction.swift).
        if let control = element as? UIControl, control._presentMenuAsPrimaryAction() { return }
        if let button = element as? UIButton {
            guard button.isEnabled else { return }
            button.sendActions(for: .touchUpInside)
            button.sendActions(for: .primaryActionTriggered)
            return
        }
        if element is UIKeyInput, element.canBecomeFirstResponder {
            element.becomeFirstResponder()
            return
        }
        // A row selects through the list's delegate, as a tap does.
        if let cell = element as? UITableViewCell, let table = cell._axAncestor(UITableView.self), table._accessibilitySelect(cell) { return }
        if let cell = element as? UICollectionViewCell, let grid = cell._axAncestor(UICollectionView.self), grid._accessibilitySelect(cell) { return }
        tap(at: element.accessibilityActivationPoint)
    }

    /// The identifier synthetic touches use, out of the range Android's pointer IDs take.
    static let syntheticTouchID = 0x7FFF_0000

    /// A tap at a point in screen coordinates, delivered like a finger's.
    static func tap(at point: CGPoint) {
        guard let host = _AppHost.current else { return }
        let scale = Float(UIScreen.main.scale)
        let x = Float(point.x) * scale, y = Float(point.y) * scale
        let now = host.platform.now()
        host.platformTouches([PlatformTouch(id: syntheticTouchID, phase: .began, x: x, y: y, timestamp: now)])
        host.platformTouches([PlatformTouch(id: syntheticTouchID, phase: .ended, x: x, y: y, timestamp: now + 0.05)])
    }

    /// Scrolls the nearest scroll view by a page: its `accessibilityScroll(_:)` first, which gets the swipe's
    /// direction as on iOS (`.up` shows what's below, `.left` what's to the right).
    @discardableResult
    static func scroll(from element: UIResponder, forward: Bool) -> Bool {
        var current: UIResponder? = element
        while let r = current {
            if let scrollView = r as? UIScrollView {
                let range = _AccessibilityTree.scrollRange(scrollView)
                let horizontal = range.horizontal && !range.vertical
                let direction: UIAccessibilityScrollDirection = horizontal ? (forward ? .left : .right) : (forward ? .up : .down)
                if scrollView.accessibilityScroll(direction) { return true }
                if pageScroll(scrollView, forward: forward) { return true }
            } else if r.accessibilityScroll(forward ? .next : .previous) {
                return true
            }
            current = (r as? UIView)?.superview ?? (r as? UIAccessibilityElement)?.accessibilityContainer as? UIResponder
        }
        return false
    }

    /// Moves a scroll view by a page and announces where it is ("Page 2 of 5", or its accessibility
    /// delegate's scroll status).
    static func pageScroll(_ s: UIScrollView, forward: Bool) -> Bool {
        let range = _AccessibilityTree.scrollRange(s)
        let horizontal = range.horizontal && !range.vertical
        guard s.isScrollEnabled, horizontal ? range.horizontal : range.vertical else { return false }
        let inset = s.adjustedContentInset
        let page = horizontal ? s.bounds.width - inset.left - inset.right : s.bounds.height - inset.top - inset.bottom
        guard page > 0 else { return false }
        var offset = s.contentOffset
        if horizontal {
            offset.x = min(max(offset.x + (forward ? page : -page), range.x.lowerBound), range.x.upperBound)
        } else {
            offset.y = min(max(offset.y + (forward ? page : -page), range.y.lowerBound), range.y.upperBound)
        }
        guard offset != s.contentOffset else { return false }
        s.setContentOffset(offset, animated: false)
        let status: String
        if let delegate = s.delegate as? UIScrollViewAccessibilityDelegate, let custom = delegate.accessibilityScrollStatus(for: s) {
            status = custom
        } else {
            let position = horizontal ? offset.x - range.x.lowerBound : offset.y - range.y.lowerBound
            let length = horizontal ? range.x.upperBound - range.x.lowerBound : range.y.upperBound - range.y.lowerBound
            let pages = Int((length / page).rounded(.up)) + 1
            // At the end it's the last page, even when the last scroll was shorter than a page.
            let current = position >= length - 0.5 ? pages : min(pages, Int((position / page).rounded()) + 1)
            status = "Page \(current) of \(pages)"
        }
        _AccessibilityTree.shared.didScroll(s)
        UIAccessibility.post(notification: .pageScrolled, argument: status)
        return true
    }

    /// Asks the element and then each next responder to escape; if none does, goes back as the system
    /// back gesture does.
    static func escape(from element: UIResponder) {
        var current: UIResponder? = element
        while let r = current {
            if r.accessibilityPerformEscape() { return }
            current = r.next
        }
        _ = _AppHost.current?.platformBack()
    }
}
