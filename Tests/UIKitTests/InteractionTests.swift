import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class Simultaneous: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

@MainActor private final class RefuseTouches: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { false }
}

@MainActor private final class ContextMenuDelegate: NSObject, UIContextMenuInteractionDelegate {
    var events: [String] = []
    var chosen: [String] = []
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        events.append("configuration")
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [unowned self] _ in
            UIMenu(title: "", children: [
                UIAction(title: "Share") { _ in self.chosen.append("Share") },
                UIAction(title: "Delete", attributes: .destructive) { _ in self.chosen.append("Delete") },
            ])
        }
    }
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        events.append("willDisplay")
    }
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        events.append("willEnd")
    }
}

@MainActor private final class EditMenuDelegate: NSObject, UIEditMenuInteractionDelegate {
    var events: [String] = []
    var suggested: [String] = []
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        suggested = suggestedActions.map(\.title)
        return UIMenu(children: [UIAction(title: "Reply") { _ in self.events.append("Reply") }])
    }
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willPresentMenuFor configuration: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {
        events.append("willPresent")
    }
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {
        events.append("willDismiss")
    }
}

@MainActor private final class ShortcutController: UIViewController, SelectorPerforming {
    var performed: [String] = []
    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: "s", modifierFlags: .command, action: "save:"),
         UIKeyCommand(input: "k", modifierFlags: [], action: "plainK:")]
    }
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
}

@MainActor private final class FocusView: UIView {
    override var canBecomeFirstResponder: Bool { true }
}

@MainActor private final class ListSource: NSObject, UITableViewDataSource, UITableViewDelegate {
    var asked: [IndexPath] = []
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 5 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = "Row \(indexPath.row)"
        return cell
    }
    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        asked.append(indexPath)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UIAction(title: "Pin") { _ in }])
        }
    }
}

@MainActor private final class ChildShortcuts: UIViewController, SelectorPerforming {
    var performed: [String] = []
    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: "n", modifierFlags: .command, action: "newItem:"),
         UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: "close:")]
    }
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
}

@MainActor private final class CommandHost: UIViewController, SelectorPerforming, UIContextMenuInteractionDelegate {
    var performed: [String] = []
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == "archive:" || super.canPerformAction(action, withSender: sender)
    }
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UICommand(title: "Archive", action: "archive:")])
        }
    }
}

private func key(_ code: Int32, _ characters: String = "", down: Bool = true, modifiers: UInt32 = 0) -> PlatformKey {
    PlatformKey(code: code, isDown: down, characters: characters, modifiers: modifiers, timestamp: 1)
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct InteractionTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    private func install() {
        Platforms.current = platform
        _Fonts._collection = nil
        _ = UIResponder._firstResponder?.resignFirstResponder()
        _MenuPresentation.dismissAll(animated: false)
        _EditMenuView.dismissAll(animated: false)
        // Dismissal animations finish on frames, which tests don't run.
        for p in _MenuPresentation.active { p.removeFromSuperview() }
        _MenuPresentation.active = []
        for m in _EditMenuView.active { m.removeFromSuperview() }
        _EditMenuView.active = []
        _TextSelectionUI.active?.tearDown()
    }

    private func window() -> (UIWindow, ScrollTouchDriver) {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.isHidden = false
        return (w, ScrollTouchDriver(window: w))
    }

    private func menuRow(_ title: String, in view: UIView) -> _MenuRowView? {
        if let row = view as? _MenuRowView, row.entry.title == title { return row }
        for sub in view.subviews { if let found = menuRow(title, in: sub) { return found } }
        return nil
    }

    private func tapRow(_ title: String, _ w: UIWindow, _ d: ScrollTouchDriver) -> Bool {
        w.layoutIfNeeded()
        guard let row = menuRow(title, in: w) else { return false }
        let f = row.convert(row.bounds, to: w)
        d.time += 1
        d.tap(CGPoint(x: f.midX, y: f.midY))
        return true
    }

    // MARK: Gesture recognizers

    @Test func swipeRecognizesOnlyItsDirection() {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var right = 0, left = 0
        let r = UISwipeGestureRecognizer { g in if g.state == .ended { right += 1 } }
        let l = UISwipeGestureRecognizer { g in if g.state == .ended { left += 1 } }
        l.direction = .left
        view.addGestureRecognizer(r)
        view.addGestureRecognizer(l)
        d.drag(from: CGPoint(x: 80, y: 300), to: CGPoint(x: 300, y: 310), steps: 6, duration: 0.15)
        #expect(right == 1)
        #expect(left == 0)
        d.time += 1
        // Too slow to be a swipe.
        d.drag(from: CGPoint(x: 80, y: 300), to: CGPoint(x: 300, y: 300), steps: 40, duration: 4)
        #expect(right == 1)
    }

    @Test func rotationAndPinchRecognizeTogether() {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        let both = Simultaneous()
        let rotation = UIRotationGestureRecognizer { _ in }
        let pinch = UIPinchGestureRecognizer { _ in }
        rotation.delegate = both
        pinch.delegate = both
        view.addGestureRecognizer(rotation)
        view.addGestureRecognizer(pinch)
        let a = ScrollTouchDriver.newID(), b = ScrollTouchDriver.newID()
        let c = CGPoint(x: 200, y: 400)
        func at(_ angle: CGFloat, _ r: CGFloat) -> [(id: Int, phase: TouchPhase, point: CGPoint)] {
            [(a, .moved, CGPoint(x: c.x + cos(angle) * r, y: c.y + sin(angle) * r)),
             (b, .moved, CGPoint(x: c.x - cos(angle) * r, y: c.y - sin(angle) * r))]
        }
        d.send([(a, .began, CGPoint(x: c.x + 60, y: c.y)), (b, .began, CGPoint(x: c.x - 60, y: c.y))])
        for i in 1...10 {
            d.time += 0.02
            d.send(at(CGFloat(i) * 0.06, 60 + CGFloat(i) * 3))
        }
        #expect(rotation.state == .changed || rotation.state == .began)
        #expect(pinch.state == .changed || pinch.state == .began)
        #expect(abs(rotation.rotation - 0.6) < 0.1)
        #expect(pinch.scale > 1.2)
        d.send([(a, .ended, CGPoint(x: 0, y: 0)), (b, .ended, CGPoint(x: 0, y: 0))])
    }

    @Test func screenEdgePanNeedsToStartAtTheEdge() {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var began = 0
        let edge = UIScreenEdgePanGestureRecognizer { g in if g.state == .began { began += 1 } }
        edge.edges = .left
        view.addGestureRecognizer(edge)
        d.drag(from: CGPoint(x: 150, y: 300), to: CGPoint(x: 300, y: 300))
        #expect(began == 0)
        d.time += 1
        d.drag(from: CGPoint(x: 4, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(began == 1)
        // A side edge's zone reaches past Android's back-gesture zone (24 dp), as the navigation swipe's does.
        d.time += 1
        d.drag(from: CGPoint(x: 36, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(began == 2)
        d.time += 1
        d.drag(from: CGPoint(x: 50, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(began == 2)
    }

    @Test func longPressBeginsAfterTheDurationAndFailsOnMovement() async throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var states: [UIGestureRecognizer.State] = []
        let press = UILongPressGestureRecognizer { g in states.append(g.state) }
        press.minimumPressDuration = 0.2
        view.addGestureRecognizer(press)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        try await Task.sleep(for: .milliseconds(350))
        #expect(states == [.began])
        d.send(id, .moved, CGPoint(x: 130, y: 100))
        d.send(id, .ended, CGPoint(x: 130, y: 100))
        #expect(states == [.began, .changed, .ended])

        // Moving more than allowableMovement before the duration fails it.
        states = []
        let other = ScrollTouchDriver.newID()
        d.time += 1
        d.send(other, .began, CGPoint(x: 100, y: 100))
        d.send(other, .moved, CGPoint(x: 140, y: 100))
        try await Task.sleep(for: .milliseconds(350))
        d.send(other, .ended, CGPoint(x: 140, y: 100))
        #expect(states.isEmpty)
    }

    @Test func singleTapWaitsForTheDoubleTapToFail() async throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var singles = 0, doubles = 0
        let single = UITapGestureRecognizer { _ in singles += 1 }
        let double = UITapGestureRecognizer { _ in doubles += 1 }
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        view.addGestureRecognizer(single)
        view.addGestureRecognizer(double)
        d.tap(CGPoint(x: 100, y: 100))
        #expect(singles == 0)
        try await Task.sleep(for: .milliseconds(500))
        #expect(singles == 1)
        d.time += 1
        d.tap(CGPoint(x: 100, y: 100))
        d.time += 0.1
        d.tap(CGPoint(x: 100, y: 100))
        try await Task.sleep(for: .milliseconds(500))
        #expect(doubles == 1)
        #expect(singles == 1)
    }

    @Test func delegateCanKeepTouchesFromARecognizerAndHoverGetsNone() {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var taps = 0, hovers = 0
        let refuse = RefuseTouches()
        let tap = UITapGestureRecognizer { _ in taps += 1 }
        tap.delegate = refuse
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(UIHoverGestureRecognizer { _ in hovers += 1 })
        d.tap(CGPoint(x: 100, y: 100))
        #expect(taps == 0)
        #expect(hovers == 0)
        tap.delegate = nil
        d.time += 1
        d.tap(CGPoint(x: 100, y: 100))
        #expect(taps == 1)
    }

    // MARK: Menus

    @Test func menusKeepTheirChildrenOptionsAndSelection() {
        install()
        let a = UIAction(title: "A", state: .on) { _ in }
        let b = UIAction(title: "B") { _ in }
        let menu = UIMenu(title: "Sort", options: [.singleSelection], children: [a, b])
        #expect(menu.children.count == 2)
        #expect(menu.options.contains(.singleSelection))
        #expect(menu.selectedElements.map(\.title) == ["A"])
        let replaced = menu.replacingChildren([b])
        #expect(replaced.title == "Sort")
        #expect(replaced.identifier == menu.identifier)
        #expect(replaced.children.map(\.title) == ["B"])
    }

    @Test func deferredElementsCacheUnlessUncached() {
        install()
        var cachedLoads = 0, uncachedLoads = 0
        let cached = UIDeferredMenuElement { done in cachedLoads += 1; done([UIAction(title: "X") { _ in }]) }
        let uncached = UIDeferredMenuElement.uncached { done in uncachedLoads += 1; done([]) }
        var loaded: [String] = []
        for _ in 0..<2 {
            cached._load { loaded = $0.map(\.title) }
            uncached._load { _ in }
        }
        #expect(cachedLoads == 1)
        #expect(uncachedLoads == 2)
        #expect(loaded == ["X"])
    }

    @Test func longPressShowsAContextMenuAndChoosingPerformsTheAction() async throws {
        install()
        let (w, d) = window()
        let card = UIView(frame: CGRect(x: 100, y: 100, width: 200, height: 200))
        w.addSubview(card)
        let delegate = ContextMenuDelegate()
        let interaction = UIContextMenuInteraction(delegate: delegate)
        card.addInteraction(interaction)
        #expect(card.interactions.count == 1)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 200))
        try await Task.sleep(for: .milliseconds(800))
        d.send(id, .ended, CGPoint(x: 200, y: 200))
        #expect(delegate.events == ["configuration", "willDisplay"])
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        #expect(tapRow("Share", w, d))
        #expect(delegate.chosen == ["Share"])
        #expect(delegate.events.last == "willEnd")
        #expect(!_MenuPresentation.active.contains { !$0.isDismissing })
    }

    @Test func buttonMenuOpensOnTouchDownAsPrimaryAction() {
        install()
        let (w, d) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        var chosen: [String] = []
        button.menu = UIMenu(children: [UIAction(title: "Small") { _ in chosen.append("Small") },
                                        UIAction(title: "Large") { _ in chosen.append("Large") }])
        button.showsMenuAsPrimaryAction = true
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 160, y: 120))
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        d.send(id, .ended, CGPoint(x: 160, y: 120))
        #expect(tapRow("Large", w, d))
        #expect(chosen == ["Large"])
    }

    @Test func barButtonItemMenuGoesOnItsButton() {
        install()
        let menu = UIMenu(children: [UIAction(title: "One") { _ in }])
        let item = UIBarButtonItem(title: "More", menu: menu)
        #expect(item.menu === menu)
        let button = item._makeView() as? UIButton
        #expect(button?.menu === menu)
        #expect(button?.showsMenuAsPrimaryAction == true)
    }

    @Test func tableViewRowsAskTheDelegateForAContextMenu() async throws {
        install()
        let (w, d) = window()
        let table = UITableView(frame: w.bounds, style: .plain)
        let source = ListSource()
        table.dataSource = source
        table.delegate = source
        w.addSubview(table)
        table.layoutIfNeeded()
        #expect(table.contextMenuInteraction != nil)
        let id = ScrollTouchDriver.newID()
        let rect = table.rectForRow(at: IndexPath(row: 1, section: 0))
        d.send(id, .began, CGPoint(x: rect.midX, y: rect.midY))
        try await Task.sleep(for: .milliseconds(800))
        d.send(id, .ended, CGPoint(x: rect.midX, y: rect.midY))
        #expect(source.asked.last == IndexPath(row: 1, section: 0))
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        #expect(menuRow("Pin", in: w) != nil)
        _MenuPresentation.dismissAll(animated: false)
    }

    // MARK: Edit actions and edit menus

    @Test func textControlsSayWhichEditActionsTheyCanPerform() {
        install()
        let (w, _) = window()
        let field = UITextField(frame: CGRect(x: 20, y: 100, width: 300, height: 34))
        w.addSubview(field)
        field.text = "hello world"
        #expect(field.becomeFirstResponder())
        field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.position(from: field.beginningOfDocument, offset: 5)!)
        #expect(field.canPerformAction("copy:", withSender: nil))
        #expect(field.canPerformAction("cut:", withSender: nil))
        #expect(!field.canPerformAction("select:", withSender: nil))
        #expect(field.canPerformAction("selectAll:", withSender: nil))
        // sendAction reaches the standard edit actions through the responder chain.
        #expect(UIApplication._sendAction("selectAll:", to: nil, from: nil))
        #expect(field.offset(from: field.beginningOfDocument, to: field.selectedTextRange!.end) == 11)
        field.isSecureTextEntry = true
        #expect(!field.canPerformAction("copy:", withSender: nil))
        // A responder offers the standard edit actions only by overriding canPerformAction.
        #expect(!ShortcutController().canPerformAction("copy:", withSender: nil))
        #expect(ShortcutController().canPerformAction("save:", withSender: nil))
        field.resignFirstResponder()
    }

    @Test func doubleTapSelectsAWordAndShowsTheEditMenuWithHandles() async throws {
        install()
        let (w, d) = window()
        let field = UITextField(frame: CGRect(x: 20, y: 300, width: 300, height: 34))
        field.text = "hello world"
        w.addSubview(field)
        field.layoutIfNeeded()
        d.tap(CGPoint(x: 40, y: 317))
        d.time += 0.1
        d.tap(CGPoint(x: 40, y: 317))
        #expect(field.isFirstResponder)
        let selected = field.selectedTextRange.flatMap { field.text(in: $0) }
        #expect(selected == "hello")
        let menu = try #require(_EditMenuView.active.last)
        #expect(menu.visibleTitles == ["Cut", "Copy", "Select All"] || menu.visibleTitles == ["Cut", "Copy", "Paste", "Select All"])
        let ui = try #require(_TextSelectionUI.active)
        #expect(ui.startHandle.superview === field && ui.endHandle.superview === field)

        // Dragging the end handle extends the selection; the menu comes back on lifting.
        let end = ui.endHandle.convert(ui.endHandle.bounds, to: w)
        let target = field.convert(CGPoint(x: field.bounds.maxX - 10, y: field.bounds.midY), to: w)
        d.time += 1
        d.drag(from: CGPoint(x: end.midX, y: end.midY), to: CGPoint(x: target.x, y: end.midY))
        #expect(field.selectedTextRange.flatMap { field.text(in: $0) } == "hello world")
        let again = try #require(_EditMenuView.active.last { !$0.isDismissing })

        // Choosing Cut cuts.
        let cut = try #require(again.frameOfItem(titled: "Cut"))
        d.time += 1
        d.tap(CGPoint(x: cut.midX, y: cut.midY))
        #expect(field.text == "")
        #expect(UIPasteboard.general.string == "hello world")
        field.resignFirstResponder()
        #expect(_TextSelectionUI.active == nil)
    }

    @Test func editMenuInteractionAsksItsDelegate() async throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: CGRect(x: 50, y: 300, width: 300, height: 100))
        w.addSubview(view)
        let delegate = EditMenuDelegate()
        let interaction = UIEditMenuInteraction(delegate: delegate)
        view.addInteraction(interaction)
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: "x", sourcePoint: CGPoint(x: 150, y: 50)))
        #expect(delegate.events == ["willPresent"])
        let menu = try? #require(_EditMenuView.active.last)
        #expect(menu?.visibleTitles == ["Reply"])
        #expect(interaction.location(in: view) == CGPoint(x: 150, y: 50))
        // A touch elsewhere closes it.
        d.tap(CGPoint(x: 20, y: 700))
        try await Task.sleep(for: .milliseconds(50))
        #expect(delegate.events == ["willPresent", "willDismiss"])
    }

    // MARK: Keyboard

    @Test func keyCommandsRunUpTheResponderChain() {
        install()
        let (w, _) = window()
        let vc = ShortcutController()
        w.rootViewController = vc
        let focus = FocusView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        vc.view.addSubview(focus)
        #expect(focus.becomeFirstResponder())
        let ctrl = KeyCodes.ctrlOn
        // Ctrl stands in for Command.
        #expect(_KeyRouter.handle(key(47, "s", modifiers: ctrl), app: app))
        #expect(_KeyRouter.handle(key(47, "s", down: false, modifiers: ctrl), app: app))
        #expect(vc.performed == ["save:"])
        #expect(_KeyRouter.handle(key(39, "k"), app: app))
        #expect(vc.performed == ["save:", "plainK:"])
        // Commands added with addKeyCommand count too.
        vc.addKeyCommand(UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: "close:"))
        #expect(_KeyRouter.handle(key(111), app: app))
        #expect(vc.performed.last == "close:")
        focus.resignFirstResponder()
    }

    @Test func textInputKeepsItsKeysUnlessTheCommandWantsPriority() {
        install()
        let (w, _) = window()
        let vc = ShortcutController()
        w.rootViewController = vc
        let field = UITextField(frame: CGRect(x: 0, y: 100, width: 200, height: 34))
        vc.view.addSubview(field)
        #expect(field.becomeFirstResponder())
        #expect(_KeyRouter.handle(key(39, "k"), app: app))
        #expect(field.text == "k")
        #expect(vc.performed.isEmpty)
        #expect(_KeyCommandRouter.modifierFlags == [])
        field.resignFirstResponder()
    }

    @Test func tabMovesBetweenTextFields() {
        install()
        let (w, _) = window()
        let first = UITextField(frame: CGRect(x: 0, y: 100, width: 200, height: 34))
        let second = UITextField(frame: CGRect(x: 0, y: 200, width: 200, height: 34))
        w.addSubview(second)
        w.addSubview(first)
        #expect(first.becomeFirstResponder())
        #expect(_KeyRouter.handle(key(61, "\t"), app: app))
        #expect(second.isFirstResponder)
        #expect(_KeyRouter.handle(key(61, "\t", modifiers: KeyCodes.shiftOn), app: app))
        #expect(first.isFirstResponder)
        #expect(first.text == "")
        first.resignFirstResponder()
    }

    // MARK: Haptics

    @Test func feedbackGeneratorsPlayHaptics() {
        install()
        let recorder = RecordingHaptics()
        _Haptics.override = recorder
        defer { _Haptics.override = nil }
        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.prepare()
        impact.impactOccurred()
        impact.impactOccurred(intensity: 3)
        UISelectionFeedbackGenerator().selectionChanged()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #expect(recorder.performed == [.impact(style: 2, intensity: 1), .impact(style: 2, intensity: 1), .selection, .notification(type: 2)])
    }

    // MARK: Routing (responder chain, touch cancellation, selection)

    @Test func longPressAfterATapBeginsOnTheSecondTouch() async throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var states: [UIGestureRecognizer.State] = []
        let press = UILongPressGestureRecognizer { g in states.append(g.state) }
        press.minimumPressDuration = 0.2
        press.numberOfTapsRequired = 1
        view.addGestureRecognizer(press)
        d.tap(CGPoint(x: 100, y: 100))
        #expect(states.isEmpty)
        d.time += 0.1
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        try await Task.sleep(for: .milliseconds(350))
        d.send(id, .ended, CGPoint(x: 100, y: 100))
        #expect(states == [.began, .ended])
    }

    @Test func keyCommandsReachANavigationControllersTopViewController() {
        install()
        // With no first responder, commands are looked for from the key window's view controllers.
        let saved = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = saved }
        let (w, _) = window()
        let child = ChildShortcuts()
        let nav = UINavigationController(rootViewController: child)
        w.rootViewController = nav
        w.makeKeyAndVisible()
        w.layoutIfNeeded()
        #expect(_KeyRouter.handle(key(42, "n", modifiers: KeyCodes.ctrlOn), app: app))
        #expect(child.performed == ["newItem:"])
    }

    @Test func escapeCommandsRunWhileATextFieldEdits() {
        install()
        let (w, _) = window()
        let child = ChildShortcuts()
        w.rootViewController = child
        let field = UITextField(frame: CGRect(x: 0, y: 100, width: 200, height: 34))
        child.view.addSubview(field)
        #expect(field.becomeFirstResponder())
        #expect(_KeyRouter.handle(key(111), app: app))
        #expect(child.performed == ["close:"])
        field.resignFirstResponder()
    }

    @Test func contextMenuCommandsGoUpTheChainFromTheInteractionsView() async throws {
        install()
        let (w, d) = window()
        let host = CommandHost()
        w.rootViewController = host
        let card = UIView(frame: CGRect(x: 100, y: 100, width: 200, height: 200))
        host.view.addSubview(card)
        card.addInteraction(UIContextMenuInteraction(delegate: host))
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 200))
        try await Task.sleep(for: .milliseconds(800))
        d.send(id, .ended, CGPoint(x: 200, y: 200))
        w.layoutIfNeeded()
        let row = try #require(menuRow("Archive", in: w))
        let f = row.convert(row.bounds, to: w)
        d.time += 1
        d.tap(CGPoint(x: f.midX, y: f.midY))
        #expect(host.performed == ["archive:"])
    }

    @Test func buttonWithAMenuStillTapsAndShowsTheMenuOnLongPress() async throws {
        install()
        let (w, d) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        var taps = 0, cancels = 0
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        button.addAction(UIAction { _ in cancels += 1 }, for: .touchCancel)
        button.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
        d.tap(CGPoint(x: 160, y: 120))
        #expect(taps == 1)
        #expect(_MenuPresentation.active.isEmpty)
        d.time += 1
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 160, y: 120))
        try await Task.sleep(for: .milliseconds(800))
        // The button loses the touch as the menu opens, not when the finger lifts.
        #expect(cancels == 1)
        #expect(!button.isHighlighted)
        d.send(id, .ended, CGPoint(x: 160, y: 120))
        #expect(taps == 1)
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
    }

    @Test func singleSelectionMenuTurnsTheChosenElementOn() {
        install()
        let (w, d) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        let a = UIAction(title: "A", state: .on) { _ in }
        let b = UIAction(title: "B") { _ in }
        button.menu = UIMenu(options: .singleSelection, children: [a, b])
        button.showsMenuAsPrimaryAction = true
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 160, y: 120))
        d.send(id, .ended, CGPoint(x: 160, y: 120))
        w.layoutIfNeeded()
        let row = menuRow("B", in: w)!
        let f = row.convert(row.bounds, to: w)
        d.time += 1
        d.tap(CGPoint(x: f.midX, y: f.midY))
        #expect(a.state == .off)
        #expect(b.state == .on)
    }

    @Test func textViewPressAndDragBackwardsKeepsThePressedWord() async throws {
        install()
        let (w, d) = window()
        let text = UITextView(frame: CGRect(x: 20, y: 100, width: 360, height: 200))
        text.text = "alpha beta gamma"
        w.addSubview(text)
        w.layoutIfNeeded()
        let caret = { (offset: Int) -> CGPoint in
            let r = text._editor.caretRect(at: offset)
            return text._editor.caretView.superview!.convert(CGPoint(x: r.minX + 4, y: r.midY), to: w)
        }
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, caret(12))
        try await Task.sleep(for: .milliseconds(600))
        #expect(text.selectedTextRange.flatMap { text.text(in: $0) } == "gamma")
        d.time += 0.1
        d.send(id, .moved, caret(1))
        d.send(id, .ended, caret(1))
        #expect(text.selectedTextRange.flatMap { text.text(in: $0) } == "alpha beta gamma")
        text.resignFirstResponder()
    }

    // MARK: More regressions

    @Test func controlSendsMenuActionTriggeredAsItsMenuOpens() async throws {
        install()
        let (w, d) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        var events: [String] = []
        button.addAction(UIAction { _ in events.append("menu:\(_MenuPresentation.active.count)") }, for: .menuActionTriggered)
        button.addAction(UIAction { _ in events.append("down") }, for: .touchDown)
        button.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
        button.showsMenuAsPrimaryAction = true
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 160, y: 120))
        d.send(id, .ended, CGPoint(x: 160, y: 120))
        // Sent once, before the menu is on screen; the control's own tracking never starts.
        #expect(events == ["menu:0"])
        _MenuPresentation.dismissAll(animated: false)
        // A long press on a control whose menu isn't its primary action sends it too.
        button.showsMenuAsPrimaryAction = false
        d.time += 1
        let hold = ScrollTouchDriver.newID()
        d.send(hold, .began, CGPoint(x: 160, y: 120))
        try await Task.sleep(for: .milliseconds(800))
        d.send(hold, .ended, CGPoint(x: 160, y: 120))
        #expect(events == ["menu:0", "down", "menu:0"])
    }

    @Test func longPressDisabledWhileHeldDoesNotBegin() async throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var states: [UIGestureRecognizer.State] = []
        let long = UILongPressGestureRecognizer { states.append($0.state) }
        long.minimumPressDuration = 0.2
        view.addGestureRecognizer(long)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 200))
        long.isEnabled = false
        try await Task.sleep(for: .milliseconds(500))
        d.send(id, .ended, CGPoint(x: 200, y: 200))
        #expect(states.isEmpty)
        // Enabled again, it recognizes the next press.
        long.isEnabled = true
        d.time += 1
        let next = ScrollTouchDriver.newID()
        d.send(next, .began, CGPoint(x: 200, y: 200))
        try await Task.sleep(for: .milliseconds(500))
        d.send(next, .ended, CGPoint(x: 200, y: 200))
        #expect(states == [.began, .ended])
    }

    @Test func heldShortcutRepeatsUnlessItSaysNot() {
        install()
        let (w, _) = window()
        let vc = ShortcutController()
        w.rootViewController = vc
        let focus = FocusView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        vc.view.addSubview(focus)
        #expect(focus.becomeFirstResponder())
        defer { focus.resignFirstResponder() }
        let once = UIKeyCommand(input: "j", modifierFlags: .command, action: "once:")
        once.repeatBehavior = .nonRepeatable
        vc.addKeyCommand(once)
        let ctrl = KeyCodes.ctrlOn
        func press(_ code: Int32, _ c: String, repeatCount: Int = 0, down: Bool = true) -> Bool {
            _KeyRouter.handle(PlatformKey(code: code, isDown: down, characters: c, modifiers: ctrl, timestamp: 1, repeatCount: repeatCount), app: app)
        }
        #expect(press(47, "s"))
        #expect(press(47, "s", repeatCount: 1))
        #expect(press(47, "s", repeatCount: 2))
        #expect(press(47, "s", down: false))
        #expect(vc.performed == ["save:", "save:", "save:"])
        #expect(press(38, "j"))
        #expect(press(38, "j", repeatCount: 1))
        #expect(press(38, "j", down: false))
        #expect(vc.performed == ["save:", "save:", "save:", "once:"])
    }

    @Test func accessibilityActivationOpensAPrimaryActionMenu() {
        install()
        let (w, _) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        var taps = 0
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        button.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
        // A menu shown on a long press leaves activation to the button's action.
        _AccessibilityActions.activate(button)
        #expect(taps == 1)
        #expect(_MenuPresentation.active.isEmpty)
        // As the primary action, activating shows the menu, as a touch does.
        button.showsMenuAsPrimaryAction = true
        _AccessibilityActions.activate(button)
        #expect(taps == 1)
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        #expect(menuRow("One", in: w) != nil)
    }

    @Test func menuRowsMirrorRightToLeft() {
        install()
        let entry = _MenuEntry(element: UIMenu(title: "More", children: [UIAction(title: "A") { _ in }]), kind: .submenu(UIMenu()), parent: nil)
        let row = _MenuRowView(entry: entry, indented: false, maximumTitleLines: 2)
        row.frame = CGRect(x: 0, y: 0, width: 250, height: 44)
        row.layoutIfNeeded()
        #expect(row.titleLabel.frame.minX == CGFloat(16))
        #expect(row.trailingGlyph?.frame.maxX == CGFloat(234))
        row.semanticContentAttribute = .forceRightToLeft
        row.setNeedsLayout()
        row.layoutIfNeeded()
        #expect(row.titleLabel.frame.maxX == CGFloat(234))
        #expect(row.trailingGlyph?.frame.minX == CGFloat(16))
        #expect(row.trailingGlyph?.glyph == .chevronLeft)
    }

    @Test func previewPortalInsideItsSourceDoesNotRecurse() {
        install()
        // A context menu on a view that contains the menu's own preview (a window) mirrors it once.
        let source = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let inner = UIView(frame: CGRect(x: 10, y: 10, width: 20, height: 20))
        source.addSubview(inner)
        let portal = _PortalView(source: source)
        source.addSubview(portal)
        let node = source.layer._renderNode(at: 0)
        // The source's two sublayers, and in the portal the source again without a nested mirror.
        #expect(node?.children.count == 2)
        #expect(node?.children.last?.children.first?.children.count == 2)
        #expect(node?.children.last?.children.first?.children.last?.children.isEmpty == true)
    }

    @Test func menuPanelExpandsSubmenusAndFillsInDeferredElements() {
        install()
        var finish: (([UIMenuElement]) -> Void)?
        let menu = UIMenu(children: [
            UIAction(title: "Copy") { _ in },
            UIMenu(title: "More", children: [UIAction(title: "Rename") { _ in }]),
            UIDeferredMenuElement { finish = $0 },
            UIAction(title: "Hidden", attributes: .hidden) { _ in },
        ])
        let panel = _MenuPanelView(menu: menu)
        panel.frame = CGRect(x: 0, y: 0, width: 250, height: 400)
        panel.layoutIfNeeded()
        var resized = 0
        panel.onResize = { resized += 1 }
        func titles() -> [String] {
            var found: [(CGFloat, String)] = []
            func visit(_ v: UIView) {
                if let row = v as? _MenuRowView { found.append((row.frame.minY, row.entry.title)) }
                v.subviews.forEach(visit)
            }
            visit(panel)
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
        #expect(titles() == ["Copy", "More", "Loading…"])
        #expect(panel.contentHeight == CGFloat(132))
        // The deferred element's elements replace its loading row when they arrive.
        finish?([UIAction(title: "Late") { _ in }, UIAction(title: "Later") { _ in }])
        #expect(titles() == ["Copy", "More", "Late", "Later"])
        #expect(resized == 1)
        // A submenu expands in place under its own row as a header, and collapses again.
        panel.toggle(menu.children[1] as! UIMenu)
        #expect(titles() == ["More", "Rename"])
        panel.collapse()
        #expect(titles() == ["Copy", "More", "Late", "Later"])
    }

    @Test func contextMenuLiftsAPreviewAndHidesItsSourceUntilItCloses() async throws {
        install()
        let (w, d) = window()
        let card = UIView(frame: CGRect(x: 100, y: 100, width: 200, height: 120))
        w.addSubview(card)
        let delegate = ContextMenuDelegate()
        card.addInteraction(UIContextMenuInteraction(delegate: delegate))
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 160))
        try await Task.sleep(for: .milliseconds(800))
        d.send(id, .ended, CGPoint(x: 200, y: 160))
        let presentation = try #require(_MenuPresentation.active.last)
        // The card is mirrored in the preview and hidden in place meanwhile.
        #expect(presentation.preview?.view is _PortalView)
        #expect(presentation.preview?.size == card.bounds.size)
        #expect(card.layer._isHiddenOutsidePortal)
        #expect((card.interactions.first as? UIContextMenuInteraction)?.menuAppearance == .rich)
        presentation.dismiss(animated: false)
        #expect(!card.layer._isHiddenOutsidePortal)
        #expect(delegate.events == ["configuration", "willDisplay", "willEnd"])
        #expect(_MenuPresentation.active.isEmpty)
    }

    @Test func recognizersTakeOnlyTheirAllowedTouchTypes() {
        install()
        let (w, _) = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        var pencilTaps = 0, anyTaps = 0
        let pencil = UITapGestureRecognizer { _ in pencilTaps += 1 }
        pencil.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        view.addGestureRecognizer(pencil)
        view.addGestureRecognizer(UITapGestureRecognizer { _ in anyTaps += 1 })
        var time: TimeInterval = 5000
        func tap(_ tool: TouchTool) {
            let id = ScrollTouchDriver.newID()
            for phase in [TouchPhase.began, .ended] {
                time += 0.05
                let touch = PlatformTouch(id: id, phase: phase, x: 100, y: 100, timestamp: time, tool: tool)
                _TouchRouter.shared.handle([touch], windows: [w], scale: 1) { w.sendEvent($0) }
            }
            time += 1
        }
        tap(.finger)
        #expect(pencilTaps == 0)
        #expect(anyTaps == 1)
        tap(.stylus)
        #expect(pencilTaps == 1)
    }

    @Test func editMenuPagesWhenItsCommandsDoNotFit() throws {
        install()
        let (w, d) = window()
        let view = UIView(frame: CGRect(x: 50, y: 300, width: 300, height: 100))
        w.addSubview(view)
        let titles = (1...8).map { "Command \($0)" }
        var chosen: [String] = []
        let menu = UIMenu(children: titles.map { t in UIAction(title: t) { _ in chosen.append(t) } })
        let bar = _EditMenuView(menu: menu, target: CGRect(x: 200, y: 300, width: 0, height: 0), in: w)
        bar.present()
        let first = bar.visibleTitles
        #expect(first.count < titles.count && first.first == "Command 1")
        #expect(bar.frame.maxX <= w.bounds.maxX && bar.frame.minX >= 0)
        // The chevron at the trailing end shows the next page.
        d.tap(CGPoint(x: bar.frame.maxX - 10, y: bar.frame.minY + 19))
        let second = bar.visibleTitles
        #expect(second.first == titles[first.count])
        let item = try #require(bar.frameOfItem(titled: second[0]))
        d.time += 1
        d.tap(CGPoint(x: item.midX, y: item.midY))
        #expect(chosen == [second[0]])
    }

    @Test func popUpButtonShowsTheChosenElementWithoutASingleSelectionMenu() {
        install()
        let (w, d) = window()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 120, height: 44)
        w.addSubview(button)
        let sizes = ["Small", "Medium", "Large"].map { UIAction(title: $0) { _ in } }
        button.menu = UIMenu(children: sizes)
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = true
        // A pop-up button always has one element selected: the first until another is chosen.
        #expect(button.currentTitle == "Small")
        #expect(sizes.map(\.state) == [.on, .off, .off])
        d.tap(CGPoint(x: 160, y: 120))
        #expect(tapRow("Large", w, d))
        #expect(button.currentTitle == "Large")
        #expect(sizes.map(\.state) == [.off, .off, .on])
    }
}
}
