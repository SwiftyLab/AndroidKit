import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A platform accessibility service that reads the tree, as TalkBack's bridge does.
private final class TreeService: AccessibilityService {
    var exposesElements = true
    weak var treeClient: (any AccessibilityTreeClient)?
    var trees: [AccessibilityTree] = []
    var events: [AccessibilityEvent] = []
    var announced: [String] = []
    func currentSettings() -> AccessibilitySettings { AccessibilitySettings() }
    func announce(_ text: String) { announced.append(text) }
    func update(_ tree: AccessibilityTree) { trees.append(tree) }
    func send(_ event: AccessibilityEvent) { events.append(event) }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AccessibilityTreeTests {
    let builder = _AccessibilityTree.shared

    func window() -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        return window
    }

    func label(_ text: String, _ frame: CGRect) -> UILabel {
        let label = UILabel(frame: frame)
        label.text = text
        return label
    }

    func tree(_ windows: UIWindow..., scale: CGFloat = 1) -> AccessibilityTree {
        builder.build(windows: windows, scale: scale)
    }

    func labels(_ tree: AccessibilityTree) -> [String] {
        tree.ordered.filter(\.isFocusable).compactMap(\.label)
    }

    // MARK: Defaults

    @Test func elementDefaults() {
        let text = label("Hello", .zero)
        #expect(text.isAccessibilityElement)
        #expect(text.accessibilityLabel == "Hello")
        #expect(text.accessibilityTraits == .staticText)
        #expect(!UILabel().isAccessibilityElement)

        let button = UIButton(type: .system)
        button.setTitle("Go", for: .normal)
        #expect(button.isAccessibilityElement)
        #expect(button.accessibilityLabel == "Go")
        #expect(button.accessibilityTraits == .button)
        button.isEnabled = false
        #expect(button.accessibilityTraits == [.button, .notEnabled])
        button.isEnabled = true
        button.isSelected = true
        #expect(button.accessibilityTraits.contains(.selected))

        let image = UIImageView()
        #expect(!image.isAccessibilityElement)
        #expect(image.accessibilityTraits == .image)
        image.accessibilityLabel = "Badge"
        #expect(image.isAccessibilityElement)

        let plain = UIView()
        #expect(!plain.isAccessibilityElement)
        #expect(plain.accessibilityLabel == nil)
        #expect(plain.accessibilityTraits == [])

        // Set values win, and nil restores the default.
        text.accessibilityLabel = "Greeting"
        #expect(text.accessibilityLabel == "Greeting")
        text.accessibilityLabel = nil
        #expect(text.accessibilityLabel == "Hello")
        text.accessibilityLabelBlock = { "From a block" }
        #expect(text.accessibilityLabel == "From a block")
    }

    @Test func anElementViewReadsTheLabelsInside() {
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        card.addSubview(label("Title", CGRect(x: 0, y: 0, width: 200, height: 20)))
        card.addSubview(label("Subtitle", CGRect(x: 0, y: 30, width: 200, height: 20)))
        card.isAccessibilityElement = true
        #expect(card.accessibilityLabel == "Title, Subtitle")
    }

    @Test func nodesMapTraitsToRoles() {
        let w = window()
        let header = label("Header", CGRect(x: 0, y: 0, width: 100, height: 20))
        header.accessibilityTraits = [.staticText, .header]
        let button = UIButton(frame: CGRect(x: 0, y: 40, width: 100, height: 40))
        button.setTitle("Save", for: .normal)
        button.isEnabled = false
        let adjustable = UIView(frame: CGRect(x: 0, y: 100, width: 100, height: 40))
        adjustable.isAccessibilityElement = true
        adjustable.accessibilityLabel = "Volume"
        adjustable.accessibilityValue = "50%"
        adjustable.accessibilityTraits = .adjustable
        let toggle = UIView(frame: CGRect(x: 0, y: 160, width: 100, height: 40))
        toggle.isAccessibilityElement = true
        toggle.accessibilityLabel = "Wi-Fi"
        toggle.accessibilityValue = "1"
        toggle.accessibilityTraits = [.button, .toggleButton]
        toggle.accessibilityIdentifier = "wifi"
        toggle.accessibilityHint = "Turns Wi-Fi on or off"
        for v in [header, button, adjustable, toggle] { w.addSubview(v) }

        let nodes = tree(w).ordered
        #expect(nodes.map(\.role) == [.staticText, .button, .adjustable, .toggle])
        #expect(nodes[0].isHeader && !nodes[0].isClickable)
        #expect(!nodes[1].isEnabled && !nodes[1].isClickable)
        #expect(nodes[2].value == "50%" && nodes[2].canScrollForward && nodes[2].canScrollBackward)
        #expect(nodes[3].isChecked && nodes[3].isClickable)
        #expect(nodes[3].identifier == "wifi")
        #expect(nodes[3].hint == "Turns Wi-Fi on or off")
    }

    // MARK: Order

    @Test func readingOrderIsTopToBottomThenLeftToRight() {
        let w = window()
        // Added out of order; "Right" sits a little lower than "Left" but on the same row.
        w.addSubview(label("Bottom", CGRect(x: 0, y: 300, width: 100, height: 30)))
        w.addSubview(label("Right", CGRect(x: 200, y: 104, width: 100, height: 30)))
        w.addSubview(label("Left", CGRect(x: 0, y: 100, width: 100, height: 30)))
        w.addSubview(label("Top", CGRect(x: 150, y: 10, width: 100, height: 30)))
        #expect(labels(tree(w)) == ["Top", "Left", "Right", "Bottom"])
    }

    @Test func accessibilityElementsAndGroupsKeepTheirOrder() {
        let w = window()
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        let a = label("A", CGRect(x: 0, y: 0, width: 100, height: 30))
        let b = label("B", CGRect(x: 0, y: 100, width: 100, height: 30))
        container.addSubview(a)
        container.addSubview(b)
        container.accessibilityElements = [b, a]
        w.addSubview(container)
        #expect(labels(tree(w)) == ["B", "A"])

        // A group is read as a unit: its column comes before the label beside it.
        let w2 = window()
        let column = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 400))
        column.shouldGroupAccessibilityChildren = true
        column.addSubview(label("One", CGRect(x: 0, y: 0, width: 100, height: 30)))
        column.addSubview(label("Two", CGRect(x: 0, y: 300, width: 100, height: 30)))
        w2.addSubview(column)
        w2.addSubview(label("Beside", CGRect(x: 200, y: 100, width: 100, height: 30)))
        #expect(labels(tree(w2)) == ["One", "Two", "Beside"])
    }

    // MARK: Hidden and modal

    @Test func hiddenAndModalViewsHideElements() {
        let w = window()
        let hidden = label("Hidden", CGRect(x: 0, y: 0, width: 100, height: 30))
        hidden.isHidden = true
        let transparent = label("Transparent", CGRect(x: 0, y: 40, width: 100, height: 30))
        transparent.alpha = 0
        let box = UIView(frame: CGRect(x: 0, y: 80, width: 300, height: 100))
        box.addSubview(label("Inside", CGRect(x: 0, y: 0, width: 100, height: 30)))
        box.accessibilityElementsHidden = true
        let shown = label("Shown", CGRect(x: 0, y: 200, width: 100, height: 30))
        for v in [hidden, transparent, box, shown] { w.addSubview(v) }
        #expect(labels(tree(w)) == ["Shown"])

        let dialog = UIView(frame: CGRect(x: 0, y: 300, width: 300, height: 100))
        dialog.addSubview(label("Dialog", CGRect(x: 0, y: 0, width: 100, height: 30)))
        dialog.accessibilityViewIsModal = true
        w.addSubview(dialog)
        #expect(labels(tree(w)) == ["Dialog"])
    }

    // MARK: Containers and frames

    @Test func customElementsFollowTheirContainer() {
        let w = window()
        let chart = UIView(frame: CGRect(x: 50, y: 100, width: 200, height: 100))
        let bar1 = UIAccessibilityElement(accessibilityContainer: chart)
        bar1.accessibilityLabel = "January"
        bar1.accessibilityValue = "10"
        bar1.accessibilityFrameInContainerSpace = CGRect(x: 0, y: 0, width: 50, height: 100)
        let bar2 = UIAccessibilityElement(accessibilityContainer: chart)
        bar2.accessibilityLabel = "February"
        bar2.accessibilityFrameInContainerSpace = CGRect(x: 60, y: 50, width: 50, height: 50)
        chart.accessibilityElements = [bar1, bar2]
        w.addSubview(chart)
        #expect(bar1.isAccessibilityElement)
        #expect(bar1.accessibilityFrame == CGRect(x: 50, y: 100, width: 50, height: 100))
        #expect(chart.accessibilityElementCount() == 2)
        #expect(chart.index(ofAccessibilityElement: bar2) == 1)
        #expect(chart.accessibilityElement(at: 1) as AnyObject === bar2)

        let t = tree(w, scale: 3)
        let nodes = t.ordered
        #expect(nodes.map(\.label) == ["January", "February"])
        #expect(nodes[0].frame == SIMD4(150, 300, 150, 300))
        #expect(nodes[1].frame == SIMD4(330, 450, 150, 150))
        #expect(nodes[0].value == "10")
        chart.frame.origin.x = 0
        #expect(tree(w, scale: 3).ordered[0].frame == SIMD4(0, 300, 150, 300))
    }

    @Test func framesArePixelsAndClippedElementsAreInvisible() {
        let w = window()
        let a = label("A", CGRect(x: 10.5, y: 20.25, width: 100, height: 30))
        let off = label("Off", CGRect(x: 10, y: 2000, width: 100, height: 30))
        w.addSubview(a)
        w.addSubview(off)
        let nodes = tree(w, scale: 2).ordered
        #expect(nodes[0].frame == SIMD4(21, 40, 200, 61))
        #expect(nodes[0].isVisible)
        #expect(!nodes[1].isVisible)
    }

    @Test func scrollViewsAreContainers() {
        let w = window()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        scroll.contentSize = CGSize(width: 400, height: 1200)
        for i in 0..<4 { scroll.addSubview(label("Row \(i)", CGRect(x: 0, y: CGFloat(i) * 300, width: 200, height: 40))) }
        w.addSubview(scroll)
        w.addSubview(label("Footer", CGRect(x: 0, y: 500, width: 200, height: 40)))
        let t = tree(w)
        #expect(t.roots.count == 2)
        let container = t[t.roots[0]]!
        #expect(container.role == .scrollView && !container.isFocusable)
        #expect(container.canScrollForward && !container.canScrollBackward)
        #expect(container.children.compactMap { t[$0]?.label } == ["Row 0", "Row 1", "Row 2", "Row 3"])
        #expect(container.children.allSatisfy { t[$0]?.parent == container.id })
        // Rows scrolled out of view are in the tree but not visible.
        #expect(container.children.map { t[$0]!.isVisible } == [true, true, false, false])
        #expect(t[t.roots[1]]?.label == "Footer")

        // Scrolling forward from a row pages the scroll view and announces where it is.
        let service = TreeService()
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityActions.perform(.scrollForward, on: scroll.subviews[0])
        #expect(scroll.contentOffset.y == 400)
        #expect(service.announced == ["Page 2 of 3"])
        let after = tree(w)
        let moved = after[after.roots[0]]!
        #expect(moved.canScrollForward && moved.canScrollBackward)
        _AccessibilityActions.perform(.scrollForward, on: scroll)
        _AccessibilityActions.perform(.scrollForward, on: scroll)
        #expect(scroll.contentOffset.y == 800)
        _AccessibilityActions.perform(.scrollBackward, on: scroll)
        #expect(scroll.contentOffset.y == 400)

        // A scroll shorter than a page that reaches the end is on the last page.
        let short = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        short.contentSize = CGSize(width: 400, height: 460)
        w.addSubview(short)
        service.announced = []
        _AccessibilityActions.perform(.scrollForward, on: short)
        #expect(short.contentOffset.y == 60)
        #expect(service.announced == ["Page 2 of 2"])
    }

    // MARK: IDs

    @Test func idsAreStableAcrossRebuilds() {
        let w = window()
        let a = label("A", CGRect(x: 0, y: 0, width: 100, height: 30))
        let b = label("B", CGRect(x: 0, y: 40, width: 100, height: 30))
        w.addSubview(a)
        w.addSubview(b)
        let first = tree(w)
        b.removeFromSuperview()
        w.insertSubview(b, at: 0)
        b.text = "B2"
        let c = label("C", CGRect(x: 0, y: 80, width: 100, height: 30))
        w.addSubview(c)
        let second = tree(w)
        #expect(builder.id(of: a) == first.roots[0])
        #expect(builder.id(of: b) == first.roots[1])
        #expect(second.roots.prefix(2) == first.roots[...])
        #expect(second[second.roots[1]]?.label == "B2")
        #expect(!first.roots.contains(second.roots[2]))
        #expect(builder.object(for: second.roots[2]) === c)
        #expect(tree(w) == second)
    }

    // MARK: Actions

    @Test func activatingRunsTheControlsAction() {
        var taps = 0
        let button = UIButton(type: .system)
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        _AccessibilityActions.perform(.activate, on: button)
        #expect(taps == 1)
        button.isEnabled = false
        _AccessibilityActions.perform(.activate, on: button)
        #expect(taps == 1)

        final class Custom: UIView {
            var activated = 0
            override func accessibilityActivate() -> Bool { activated += 1; return true }
        }
        let custom = Custom()
        _AccessibilityActions.perform(.activate, on: custom)
        #expect(custom.activated == 1)

        var ran: [String] = []
        let view = UIView()
        view.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Delete") { ran.append($0.name); return true },
            UIAccessibilityCustomAction(name: "Share") { ran.append($0.name); return true },
        ]
        _AccessibilityActions.perform(.custom(1), on: view)
        _AccessibilityActions.perform(.custom(5), on: view)
        #expect(ran == ["Share"])
        view.isAccessibilityElement = true
        view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        let w = window()
        w.addSubview(view)
        #expect(tree(w).ordered[0].customActions == ["Delete", "Share"])

        var steps = 0
        let stepper = UIView()
        stepper.accessibilityTraits = .adjustable
        stepper.accessibilityIncrementBlock = { steps += 1 }
        stepper.accessibilityDecrementBlock = { steps -= 10 }
        _AccessibilityActions.perform(.scrollForward, on: stepper)
        _AccessibilityActions.perform(.increment, on: stepper)
        _AccessibilityActions.perform(.scrollBackward, on: stepper)
        #expect(steps == -8)
    }

    @Test func setTextReplacesAKeyInputsText() {
        final class Field: UIView, UIKeyInput {
            var text = "old"
            var hasText: Bool { !text.isEmpty }
            func insertText(_ s: String) { text += s }
            func deleteBackward() { _ = text.popLast() }
        }
        let field = Field(frame: CGRect(x: 0, y: 0, width: 100, height: 30))
        #expect(field.isAccessibilityElement)
        _AccessibilityActions.perform(.setText("new"), on: field)
        #expect(field.text == "new")
        let w = window()
        w.addSubview(field)
        let node = tree(w).ordered[0]
        #expect(node.role == .textField && node.isEditable && node.isClickable)
    }

    // MARK: Publishing, notifications and focus

    @Test func updatesGoToTheServiceWhenTheTreeChanges() {
        let service = TreeService()
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        let savedApp = UIApplication._shared
        let app = UIApplication()
        UIApplication._shared = app
        defer { UIApplication._shared = savedApp }
        let w = window()
        let first = label("First", CGRect(x: 0, y: 100, width: 100, height: 30))
        let second = label("Second", CGRect(x: 0, y: 200, width: 100, height: 30))
        w.addSubview(first)
        w.addSubview(second)

        builder.update()
        #expect(service.treeClient === builder)
        #expect(service.trees.count == 1)
        #expect(labels(service.trees[0]) == ["First", "Second"])
        builder.update()
        #expect(service.trees.count == 1)
        first.text = "Changed"
        builder.update()
        #expect(service.trees.count == 2)

        // A new screen: the event, then focus on the first element (or the argument).
        service.events = []
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        builder.update()
        #expect(service.events == [.screenChanged(title: nil), .focus(builder.id(of: first)!)])
        // A heading names the screen, for the screen reader to announce.
        first.accessibilityTraits = .header
        service.events = []
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        builder.update()
        #expect(service.events == [.screenChanged(title: "Changed"), .focus(builder.id(of: first)!)])
        first.accessibilityTraits = .staticText
        service.events = []
        UIAccessibility.post(notification: .layoutChanged, argument: second)
        builder.update()
        #expect(service.events == [.contentChanged, .focus(builder.id(of: second)!)])

        // Focus doesn't start on what scrolled under a bar, with or without a view to look in.
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 80, width: 400, height: 60))
        w.addSubview(bar)
        for argument in [nil, w] as [UIView?] {
            service.events = []
            UIAccessibility.post(notification: .screenChanged, argument: argument)
            builder.update()
            #expect(service.events.last == .focus(builder.id(of: second)!))
        }
        bar.removeFromSuperview()

        // Focus moves reach the elements.
        final class Watcher: UILabel {
            var log: [String] = []
            override func accessibilityElementDidBecomeFocused() { log.append("focused") }
            override func accessibilityElementDidLoseFocus() { log.append("lost") }
        }
        let watcher = Watcher(frame: CGRect(x: 0, y: 300, width: 100, height: 30))
        watcher.text = "Watched"
        w.addSubview(watcher)
        builder.update()
        let id = builder.id(of: watcher)!
        builder.accessibilityFocusDidChange(to: id, from: nil)
        #expect(watcher.accessibilityElementIsFocused())
        #expect(UIAccessibility.focusedElement(using: nil) as AnyObject === watcher)
        builder.accessibilityFocusDidChange(to: builder.id(of: first), from: id)
        #expect(watcher.log == ["focused", "lost"])
        #expect(!watcher.accessibilityElementIsFocused())

        // Actions arrive by ID.
        var taps = 0
        let button = UIButton(frame: CGRect(x: 0, y: 400, width: 100, height: 40))
        button.setTitle("Tap", for: .normal)
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        w.addSubview(button)
        builder.update()
        builder.accessibilityPerform(.activate, on: builder.id(of: button)!)
        #expect(taps == 1)

        // Nothing reads the tree: nothing is built or queued.
        service.exposesElements = false
        let count = service.trees.count
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        builder.update()
        #expect(service.trees.count == count)
        service.events = []
        service.exposesElements = true
        builder.update()
        #expect(service.events.isEmpty)

        // A new service (Android recreated the activity) gets the current tree even though it didn't change.
        let next = TreeService()
        platform.accessibility = next
        builder.update()
        #expect(next.treeClient === builder)
        #expect(next.trees.count == 1)
        #expect(labels(next.trees[0]) == labels(service.trees.last!))
        builder.update()
        #expect(next.trees.count == 1)
        w.isHidden = true
    }

    @Test func aFrameLeavesATreeAnotherClientOwns() {
        final class OtherReader: AccessibilityTreeClient {
            var stateChanges = 0
            func accessibilityPerform(_ action: AccessibilityAction, on id: Int32) {}
            func accessibilityFocusDidChange(to id: Int32?, from old: Int32?) {}
            func accessibilityStateDidChange() { stateChanges += 1 }
        }
        let service = TreeService()
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        let savedApp = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { UIApplication._shared = savedApp }
        let w = window()
        w.addSubview(label("Title", CGRect(x: 0, y: 100, width: 100, height: 30)))
        builder.update()
        #expect(service.trees.count == 1)

        let other = OtherReader()
        service.treeClient = other
        builder.update()
        #expect(service.treeClient === other)
        #expect(service.trees.count == 1)
        service.treeClient?.accessibilityStateDidChange()
        #expect(other.stateChanges == 1)

        // Handed back, UIKit publishes its tree again even though it didn't change.
        service.treeClient = builder
        builder.update()
        #expect(service.trees.count == 2)
        #expect(labels(service.trees[1]) == ["Title"])
        w.isHidden = true
    }

    @Test func treeHitTestingFindsTheSmallestElement() {
        let w = window()
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        card.isAccessibilityElement = true
        card.accessibilityLabel = "Card"
        let inner = UIView(frame: CGRect(x: 50, y: 50, width: 300, height: 300))
        let button = UIButton(frame: CGRect(x: 100, y: 100, width: 50, height: 50))
        button.setTitle("Small", for: .normal)
        inner.addSubview(button)
        w.addSubview(card)
        w.addSubview(inner)
        let t = tree(w, scale: 2)
        #expect(t.hitTest(x: 20, y: 20).flatMap { t[$0]?.label } == "Card")
        #expect(t.hitTest(x: 320, y: 320).flatMap { t[$0]?.label } == "Small")
        #expect(t.hitTest(x: 790, y: 1590) == nil)
        #expect(w.accessibilityHitTest(CGPoint(x: 160, y: 160), event: nil) as AnyObject === button)
        #expect(w.accessibilityHitTest(CGPoint(x: 10, y: 10), event: nil) as AnyObject === card)
    }

    @Test func treeStoreTracksFocus() {
        let store = AccessibilityTreeStore()
        let tree = AccessibilityTree(roots: [1, 2], nodes: [1: AccessibilityNode(id: 1), 2: AccessibilityNode(id: 2)])
        #expect(store.replace(with: tree))
        #expect(!store.replace(with: tree))
        let moved = store.setFocus(2)
        #expect(moved.changed && moved.old == nil)
        #expect(store.setFocus(2).changed == false)
        // The focused node goes away: the focus goes with it.
        store.replace(with: AccessibilityTree(roots: [1], nodes: [1: AccessibilityNode(id: 1)]))
        #expect(store.focused == nil)
    }
}
}
