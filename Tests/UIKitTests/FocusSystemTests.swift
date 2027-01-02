import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A view the keyboard can focus, recording its focus updates.
private final class Tile: UIView {
    var allowsUpdate = true
    var updates: [(previous: UIView?, next: UIView?, heading: UIFocusHeading)] = []
    override var canBecomeFocused: Bool { true }
    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { allowsUpdate }
    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        updates.append((context.previouslyFocusedView, context.nextFocusedView, context.focusHeading))
    }
}

private final class FocusButton: UIButton {
    override var canBecomeFocused: Bool { true }
}

private final class PreferringController: UIViewController {
    var preferred: [any UIFocusEnvironment] = []
    override var preferredFocusEnvironments: [any UIFocusEnvironment] { preferred }
}

private final class FocusListDelegate: NSObject, UITableViewDataSource, UITableViewDelegate {
    var contexts: [(IndexPath?, IndexPath?)] = []
    var selected: [IndexPath] = []
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 5 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = "Row \(indexPath.row)"
        return cell
    }
    func tableView(_ tableView: UITableView, didUpdateFocusIn context: UITableViewFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        contexts.append((context.previouslyFocusedIndexPath, context.nextFocusedIndexPath))
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { selected.append(indexPath) }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct FocusSystemTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    nonisolated(unsafe) static var savedApp: UIApplication?
    static let tab: Int32 = 61, up: Int32 = 19, down: Int32 = 20, left: Int32 = 21, right: Int32 = 22, enter: Int32 = 66

    private func key(_ code: Int32, shift: Bool = false) -> Bool {
        let modifiers = shift ? KeyCodes.shiftOn : 0
        let handled = _KeyRouter.handle(PlatformKey(code: code, isDown: true, characters: "", modifiers: modifiers, timestamp: 1), app: app)
        _ = _KeyRouter.handle(PlatformKey(code: code, isDown: false, characters: "", modifiers: modifiers, timestamp: 1), app: app)
        return handled
    }

    /// A key window showing a view controller with a 3 × 3 grid of tiles. The app holds its windows weakly, as
    /// on iOS, so each test keeps the window.
    private func grid() -> (UIWindow, PreferringController, [Tile]) {
        Platforms.current = platform
        // The engine searches the app's key window; each test puts the previous app back.
        Self.savedApp = UIApplication._shared
        UIApplication._shared = app
        _FocusEngine.reset()
        _ = UIResponder._firstResponder?.resignFirstResponder()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let vc = PreferringController()
        window.rootViewController = vc
        window.makeKeyAndVisible()
        var tiles: [Tile] = []
        for row in 0..<3 {
            for column in 0..<3 {
                let tile = Tile(frame: CGRect(x: 20 + column * 120, y: 100 + row * 120, width: 100, height: 100))
                tile.accessibilityLabel = "\(row * 3 + column)"
                vc.view.addSubview(tile)
                tiles.append(tile)
            }
        }
        window.layoutIfNeeded()
        return (window, vc, tiles)
    }

    @Test func nothingHasFocusUntilTheKeyboardMovesIt() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        #expect(UIFocusSystem.focusSystem(for: vc)?.focusedItem == nil)
        // Programmatic updates wait for the keyboard, as on an iPad without one.
        vc.setNeedsFocusUpdate()
        vc.updateFocusIfNeeded()
        #expect(_FocusEngine.focusedItem == nil)
        #expect(key(Self.tab))
        #expect(tiles[0].isFocused)
        #expect(UIFocusSystem.focusSystem(for: vc)?.focusedItem === tiles[0])
        #expect(UIScreen.main.focusedView === tiles[0])
        #expect((tiles[0] as any UIFocusItem).isFocused)
        // A view outside any window has no focus system.
        #expect(UIFocusSystem.focusSystem(for: UIView()) == nil)
        #expect(UIFocusSystem(for: UIView()) == nil)
    }

    @Test func arrowsMoveToTheNearestItemInTheirDirection() {
        let (window, _, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        _ = key(Self.tab)
        #expect(key(Self.right))
        #expect(tiles[1].isFocused)
        #expect(key(Self.down))
        #expect(tiles[4].isFocused)
        #expect(key(Self.left))
        #expect(tiles[3].isFocused)
        #expect(key(Self.up))
        #expect(tiles[0].isFocused)

        var failures = 0
        let token = NotificationCenter.default.addObserver(forName: UIFocusSystem.movementDidFailNotification, object: nil, queue: nil) { _ in failures += 1 }
        defer { NotificationCenter.default.removeObserver(token) }
        _ = key(Self.left)
        #expect(tiles[0].isFocused)
        #expect(failures == 1)
    }

    @Test func updatesAskAndTellTheEnvironments() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        _ = key(Self.tab)
        _ = key(Self.right)
        #expect(tiles[1].updates.last?.previous === tiles[0])
        #expect(tiles[1].updates.last?.next === tiles[1])
        #expect(tiles[1].updates.last?.heading == .right)
        #expect(tiles[0].updates.count == 2) // gained, then lost focus
        // Any environment around either item can refuse.
        tiles[2].allowsUpdate = false
        _ = key(Self.right)
        #expect(tiles[1].isFocused)
        tiles[2].allowsUpdate = true
        // The notification carries the context, and the typed message follows it.
        var contexts: [UIFocusUpdateContext] = []
        let token = NotificationCenter.default.addObserver(forName: UIFocusSystem.didUpdateNotification, object: nil, queue: nil) { note in
            MainActor.assumeIsolated {
                if let c = note.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext { contexts.append(c) }
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        var messages: [UIFocusSystem.DidUpdateMessage] = []
        let typed = NotificationCenter.default.addObserver(of: UIFocusSystem.self, for: .didUpdate) { messages.append($0) }
        defer { NotificationCenter.default.removeObserver(typed) }
        _ = key(Self.right)
        #expect(contexts.last?.nextFocusedItem === tiles[2])
        #expect(messages.last?.updateContext?.nextFocusedView === tiles[2])
        #expect(messages.last?.focusSystem === _FocusEngine.system)
        #expect(vc.view.contains(tiles[2]))
        #expect(!tiles[2].contains(vc.view))
    }

    @Test func tabMovesBetweenGroupsAndArrowsStayInOne() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        let left = UIView(frame: CGRect(x: 0, y: 500, width: 200, height: 100)), right = UIView(frame: CGRect(x: 200, y: 500, width: 200, height: 100))
        left.focusGroupIdentifier = "left"
        right.focusGroupIdentifier = "right"
        let a = Tile(frame: CGRect(x: 10, y: 10, width: 80, height: 80)), b = Tile(frame: CGRect(x: 10, y: 10, width: 80, height: 80))
        left.addSubview(a)
        right.addSubview(b)
        vc.view.addSubview(left)
        vc.view.addSubview(right)
        for t in tiles { t.removeFromSuperview() }
        _ = key(Self.tab)
        #expect(a.isFocused)
        #expect(_FocusEngine.groupIdentifier(of: a) == "left")
        // b is to the right, but in another group.
        _ = key(Self.right)
        #expect(a.isFocused)
        _ = key(Self.tab)
        #expect(b.isFocused)
        _ = key(Self.tab, shift: true)
        #expect(a.isFocused)
        let report = UIFocusDebugger.focusGroups(for: vc).description
        #expect(report.contains("left") && report.contains("right"))
    }

    /// Each scroll view is its own group, by identity: two of the same type and frame (as a screen's pages
    /// can be) stay apart, and a scroll view keeps its group when its frame changes.
    @Test func scrollViewsAreGroupsByIdentity() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        for t in tiles { t.removeFromSuperview() }
        let first = UIScrollView(frame: CGRect(x: 0, y: 100, width: 400, height: 200))
        let second = UIScrollView(frame: CGRect(x: 0, y: 100, width: 400, height: 200))
        let a = Tile(frame: CGRect(x: 10, y: 10, width: 80, height: 80)), b = Tile(frame: CGRect(x: 10, y: 10, width: 80, height: 80))
        first.addSubview(a)
        second.addSubview(b)
        let holder = UIView(frame: CGRect(x: 0, y: 400, width: 400, height: 300))
        holder.addSubview(second)
        vc.view.addSubview(first)
        vc.view.addSubview(holder)
        #expect(_FocusEngine.groupIdentifier(of: a) != _FocusEngine.groupIdentifier(of: b))
        let before = _FocusEngine.groupIdentifier(of: a)
        first.frame = CGRect(x: 0, y: 120, width: 380, height: 180)
        #expect(_FocusEngine.groupIdentifier(of: a) == before)
        _ = key(Self.tab)
        let focusedFirst = a.isFocused
        _ = key(Self.tab)
        #expect(focusedFirst ? b.isFocused : a.isFocused)
    }

    @Test func focusGuidesRedirect() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        // An empty spot right of tile 6 leads to tile 2.
        tiles[7].removeFromSuperview()
        tiles[8].removeFromSuperview()
        let guide = UIFocusGuide()
        vc.view.addLayoutGuide(guide)
        guide._solvedFrame = CGRect(x: 140, y: 340, width: 100, height: 100)
        guide.preferredFocusEnvironments = [tiles[2]]
        _ = key(Self.tab)
        _ = key(Self.down)
        _ = key(Self.down)
        #expect(tiles[6].isFocused)
        _ = key(Self.right)
        #expect(tiles[2].isFocused)
        // Disabled, the guide is skipped: right from tile 6 goes to the nearest tile that way.
        guide.isEnabled = false
        _FocusEngine.update(to: tiles[6], heading: [])
        _ = key(Self.right)
        #expect(tiles[4].isFocused)
    }

    @Test func programmaticUpdatesUseThePreferredEnvironments() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        _ = key(Self.tab)
        vc.preferred = [tiles[5]]
        vc.setNeedsFocusUpdate()
        vc.updateFocusIfNeeded()
        #expect(tiles[5].isFocused)
        // requestFocusUpdate moves focus into an environment that doesn't hold it.
        _FocusEngine.system.requestFocusUpdate(to: tiles[8])
        _FocusEngine.system.updateFocusIfNeeded()
        #expect(tiles[8].isFocused)
        let simulated = UIFocusDebugger.simulateFocusUpdateRequest(from: vc).description
        #expect(simulated.contains("Result"))
        #expect(UIFocusDebugger.preferredFocusEnvironments(for: vc).description.contains("Tile"))
    }

    @Test func hiddenViewsLoseFocusAndTheDebuggerSaysWhy() {
        let (window, _, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        _ = key(Self.tab)
        tiles[0].isHidden = true
        #expect(_FocusEngine.focusedItem == nil)
        #expect(UIFocusDebugger.checkFocusability(for: tiles[0]).description.contains("hidden"))
        #expect(UIFocusDebugger.checkFocusability(for: UIView()).description.contains("canBecomeFocused is false"))
        #expect(UIFocusDebugger.checkFocusability(for: tiles[1]).description.contains("can become focused"))
        #expect(UIFocusDebugger.help().description.contains("status()"))
        #expect(UIFocusDebugger.status().description.contains("Focused item"))
    }

    @Test func theFocusedItemHasAHalo() {
        let (window, _, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        #expect(_FocusEngine.halo() == nil)
        _ = key(Self.tab)
        let halo = try? #require(_FocusEngine.halo())
        // Outside the tile, by the ring's width and gap.
        #expect(halo?.frame == CGRect(x: 20, y: 100, width: 100, height: 100).insetBy(dx: -4.5, dy: -4.5))
        #expect(_FocusEngine.haloNode() != nil)
        tiles[0].focusEffect = nil
        #expect(_FocusEngine.halo() == nil)
        let effect = UIFocusHaloEffect(roundedRect: CGRect(x: 10, y: 10, width: 80, height: 80), cornerRadius: 12, curve: .continuous)
        effect.position = .inside
        tiles[0].focusEffect = effect
        let inside = try? #require(_FocusEngine.halo())
        #expect(inside?.frame == CGRect(x: 30, y: 110, width: 80, height: 80).insetBy(dx: 1.5, dy: 1.5))
        #expect(inside?.cornerRadius == 10.5)
    }

    @Test func selectKeysActivateTheFocusedItem() {
        let (window, vc, tiles) = grid()
        defer { withExtendedLifetime(window) {}; UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        for t in tiles { t.removeFromSuperview() }
        let button = FocusButton(type: .system)
        button.frame = CGRect(x: 20, y: 100, width: 100, height: 44)
        var taps = 0
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        vc.view.addSubview(button)
        #expect(!key(Self.enter))
        _ = key(Self.tab)
        #expect(button.isFocused)
        #expect(key(Self.enter))
        #expect(taps == 1)
    }

    @Test func listsFocusRowsAndSelectionCanFollow() {
        let (window, vc, tiles) = grid()
        defer { UIApplication._shared = Self.savedApp; _FocusEngine.reset() }
        for t in tiles { t.removeFromSuperview() }
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), style: .plain)
        let delegate = FocusListDelegate()
        table.dataSource = delegate
        table.delegate = delegate
        vc.view.addSubview(table)
        window.layoutIfNeeded()
        // Rows can't be focused until the table allows it.
        _ = key(Self.tab)
        #expect(_FocusEngine.focusedItem == nil)
        table.allowsFocus = true
        table.selectionFollowsFocus = true
        _ = key(Self.tab)
        let first = table.cellForRow(at: IndexPath(row: 0, section: 0))
        #expect(first?.isFocused == true)
        _ = key(Self.down)
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 0))?.isFocused == true)
        #expect(delegate.contexts.last?.0 == IndexPath(row: 0, section: 0))
        #expect(delegate.contexts.last?.1 == IndexPath(row: 1, section: 0))
        #expect(delegate.selected.contains(IndexPath(row: 1, section: 0)))
    }
}
}
