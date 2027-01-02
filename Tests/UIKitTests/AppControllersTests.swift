import Testing
import Foundation
import UIKitPlatform
@testable import UIKit

@MainActor private final class FakeBars: SystemBarsService {
    var log: [String] = []
    func setStatusBarHidden(_ hidden: Bool) { log.append("status:\(hidden)") }
    func setNavigationBarHidden(_ hidden: Bool) { log.append("nav:\(hidden)") }
    func setSystemGestureExclusion(left: Bool, right: Bool) { log.append("exclude:\(left),\(right)") }
    func playInputClick() { log.append("click") }
}

@MainActor private final class BarsController: UIViewController {
    var hidesStatusBar = false
    var hidesHome = false
    var edges: UIRectEdge = []
    override var prefersStatusBarHidden: Bool { hidesStatusBar }
    override var prefersHomeIndicatorAutoHidden: Bool { hidesHome }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { edges }
}

/// A controller that records the segues it prepares and the unwind actions it performs.
@MainActor private final class SegueController: UIViewController, SelectorPerforming {
    var prepared: [String] = []
    var unwound: [Selector] = []
    var refuse = false
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        prepared.append("\(segue.identifier ?? "-")->\(type(of: segue.destination))")
    }
    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool { !refuse }
    func perform(_ selector: Selector, with sender: Any?) { unwound.append(selector) }
}

@MainActor private final class Detail: UIViewController {}

@MainActor private final class PickerDelegate: NSObject, UIColorPickerViewControllerDelegate {
    var log: [String] = []
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        log.append("select:\(continuously)")
    }
    func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) { log.append("didSelectColor") }
    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) { log.append("finish") }
}

@MainActor private final class CloudDelegate: NSObject, UICloudSharingControllerDelegate {
    var errors: [NSError] = []
    func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: any Error) { errors.append(error as NSError) }
    func itemTitle(for csc: UICloudSharingController) -> String? { "Item" }
}

@MainActor private final class VideoDelegate: NSObject, UIVideoEditorControllerDelegate, UINavigationControllerDelegate {
    var errors: [NSError] = []
    func videoEditorController(_ editor: UIVideoEditorController, didFailWithError error: any Error) { errors.append(error as NSError) }
}

/// A popover background with a fat arrow.
private final class FatArrowBackground: UIPopoverBackgroundView {
    override class func arrowBase() -> CGFloat { 40 }
    override class func arrowHeight() -> CGFloat { 20 }
    override class func contentViewInsets() -> UIEdgeInsets { UIEdgeInsets(top: 4, left: 4, bottom: 4, right: 4) }
}

@MainActor private final class MenuApp: UIApplication {
    var built = 0
    override func buildMenu(with builder: any UIMenuBuilder) {
        built += 1
        let save = UIKeyCommand(title: "Save", action: "save:", input: "s", modifierFlags: .command)
        builder.insertChild(UIMenu(title: "", identifier: UIMenu.Identifier("test.save"), options: .displayInline, children: [save]), atStartOfMenu: .file)
        builder.remove(menu: .help)
    }
}

/// Records the rename delegate calls.
@MainActor private final class RenameDelegate: NSObject, UINavigationItemRenameDelegate {
    var ended: [String] = []
    func navigationItem(_ navigationItem: UINavigationItem, didEndRenamingWith title: String) { ended.append(title) }
}

/// A peeking controller that previews nothing.
@MainActor private final class PeekingController: UIViewController, UIViewControllerPreviewingDelegate {
    func previewingContext(_ previewingContext: any UIViewControllerPreviewing, viewControllerForLocation location: CGPoint) -> UIViewController? { nil }
    func previewingContext(_ previewingContext: any UIViewControllerPreviewing, commit viewControllerToCommit: UIViewController) {}
}

/// Configures a popover segue's presentation in `prepare(for:sender:)`, as apps do to keep a popover on a phone.
@MainActor private final class PopoverSource: UIViewController, UIPopoverPresentationControllerDelegate {
    var segueType: String?
    let anchor = UIView(frame: CGRect(x: 10, y: 300, width: 40, height: 40))
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        segueType = "\(type(of: segue))"
        segue.destination.popoverPresentationController?.delegate = self
        segue.destination.popoverPresentationController?.sourceView = anchor
    }
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }
}

/// A data source with one row per search.
@MainActor private final class OneRowSource: NSObject, UITableViewDataSource {
    var asked = 0
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { asked += 1; return 1 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AppControllersTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    /// A visible window filling the screen, with `root`. Only tests with their own `UIApplication` make it key,
    /// so the other suites' windows keep their state.
    private func window(_ root: UIViewController, key: Bool = false) -> UIWindow {
        // Windows from earlier tests go away (views hold their window weakly, so they're kept alive here).
        for old in Self.kept { old.isHidden = true }
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        if key { w.makeKeyAndVisible() } else { w.isHidden = false }
        w.layoutIfNeeded()
        return w
    }

    private func withApp<T>(_ app: UIApplication? = nil, _ body: (UIApplication) throws -> T) rethrows -> T {
        let app = app ?? UIApplication()
        let saved = UIApplication._shared
        UIApplication._shared = app
        defer { UIApplication._shared = saved }
        return try body(app)
    }

    // MARK: System bars

    @Test func statusBarHomeIndicatorAndEdgePreferencesReachTheSystemBars() {
        let bars = FakeBars()
        SystemBarsServices.override = bars
        defer { SystemBarsServices.override = nil; _SystemBars._reset() }
        _SystemBars._reset()
        withApp { _ in
            let root = BarsController()
            _ = window(root, key: true)
            _SystemBars.update()
            #expect(bars.log == ["status:false", "nav:false"])
            bars.log = []
            _SystemBars.update()
            #expect(bars.log.isEmpty)

            root.hidesStatusBar = true
            root.setNeedsStatusBarAppearanceUpdate()
            #expect(bars.log == ["status:true"])
            #expect(_SystemBars.current.statusBarHidden)

            bars.log = []
            root.hidesHome = true
            root.edges = [.left, .bottom]
            root.setNeedsUpdateOfHomeIndicatorAutoHidden()
            root.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
            #expect(bars.log == ["nav:true", "exclude:true,false"], "\(bars.log)")
        }
    }

    @Test func aFullScreenPresentationOwnsTheStatusBarButASheetDoesNot() {
        let bars = FakeBars()
        SystemBarsServices.override = bars
        defer { SystemBarsServices.override = nil; _SystemBars._reset() }
        _SystemBars._reset()
        withApp { _ in
            let root = BarsController()
            let w = window(root, key: true)
            let sheet = BarsController()
            sheet.hidesStatusBar = true
            root.present(sheet, animated: false)
            #expect(_SystemBars.appearanceController(in: w) === root)
            _SystemBars.update()
            #expect(_SystemBars.current.statusBarHidden == false)
            sheet.dismiss(animated: false)

            let cover = BarsController()
            cover.hidesStatusBar = true
            cover.modalPresentationStyle = .fullScreen
            root.present(cover, animated: false)
            _SystemBars.update()
            #expect(_SystemBars.current.statusBarHidden)
            cover.dismiss(animated: false)
        }
    }

    @Test func inputClicksPlayOnlyForAnInputViewThatEnablesThem() {
        final class ClickingInput: UIView, UIInputViewAudioFeedback {
            var enableInputClicksWhenVisible: Bool { true }
        }
        let bars = FakeBars()
        SystemBarsServices.override = bars
        defer { SystemBarsServices.override = nil }
        let root = UIViewController()
        let w = window(root)
        let field = UITextField(frame: CGRect(x: 0, y: 100, width: 200, height: 40))
        w.addSubview(field)
        field.becomeFirstResponder()
        UIDevice.current.playInputClick()
        #expect(bars.log.isEmpty)
        field.inputView = ClickingInput(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        UIDevice.current.playInputClick()
        #expect(bars.log == ["click"])
        field.resignFirstResponder()
    }

    // MARK: Storyboards and segues

    @Test func registeredStoryboardsInstantiateScenesAndRunSegues() {
        UIStoryboard.register(name: "Test", initialViewControllerIdentifier: "list") { board in
            board.viewController("list") { SegueController() }
            board.viewController("detail") { Detail() }
            board.segue("show", from: "list", to: "detail", kind: .show)
            board.segue("modal", from: "list", to: "detail", kind: .present(.fullScreen, .coverVertical))
        }
        defer { UIStoryboard.unregister(name: "Test") }
        #expect(UIStoryboard.isRegistered(name: "Test"))
        #expect(!UIStoryboard.isRegistered(name: "Missing"))

        let board = UIStoryboard(name: "Test", bundle: nil)
        let list = board.instantiateInitialViewController() as! SegueController
        #expect(list.storyboard === board)
        let detail: Detail = board.instantiateViewController(identifier: "detail")
        #expect(detail.storyboard === board)

        let nav = UINavigationController(rootViewController: list)
        _ = window(nav)
        list.performSegue(withIdentifier: "show", sender: nil)
        #expect(list.prepared == ["show->Detail"])
        #expect(nav.viewControllers.count == 2)
        #expect(nav.topViewController is Detail)

        _ = nav.popViewController(animated: false)
        list.performSegue(withIdentifier: "modal", sender: nil)
        #expect(list.presentedViewController is Detail)
        #expect(list.presentedViewController?.modalPresentationStyle == .fullScreen)
        list.presentedViewController?.dismiss(animated: false)
    }

    @Test func codeRegisteredSeguesAndUnwinding() {
        let list = SegueController()
        let nav = UINavigationController(rootViewController: list)
        _ = window(nav)
        var made: Detail?
        list.registerSegue(withIdentifier: "push", kind: .show) {
            let d = Detail()
            made = d
            return d
        }
        list.performSegue(withIdentifier: "push", sender: nil)
        guard let detail = made else { Issue.record("no destination"); return }
        #expect(nav.topViewController === detail)

        detail.registerUnwindSegue(withIdentifier: "back", action: "unwindToList:")
        detail.performSegue(withIdentifier: "back", sender: nil)
        #expect(list.unwound == ["unwindToList:"])
        #expect(nav.viewControllers.count == 1)

        // A custom segue runs its own perform handler.
        var ran = false
        let segue = UIStoryboardSegue(identifier: "x", source: list, destination: Detail()) { ran = true }
        segue.perform()
        #expect(ran)
        #expect(list.shouldPerformSegue(withIdentifier: "push", sender: nil))
    }

    // MARK: Popovers

    @Test func popoverControllerPresentsAsAPopoverWithACustomBackground() {
        let root = UIViewController()
        let w = window(root)
        let content = UIViewController()
        content.preferredContentSize = CGSize(width: 200, height: 120)
        let popover = UIPopoverController(contentViewController: content)
        popover.backgroundViewClass = FatArrowBackground.self
        #expect(!popover.isPopoverVisible)
        // Wide enough that the popover doesn't adapt to a sheet.
        content.popoverPresentationController?.delegate = nil
        popover.present(from: CGRect(x: 100, y: 200, width: 40, height: 40), in: root.view, permittedArrowDirections: .any, animated: false)
        #expect(popover.isPopoverVisible)
        #expect(content.presentingViewController === root)
        #expect(content.modalPresentationStyle == .popover)
        #expect(content.popoverPresentationController?.popoverBackgroundViewClass == FatArrowBackground.self)
        w.layoutIfNeeded()
        var found: FatArrowBackground?
        func find(_ v: UIView) { if let b = v as? FatArrowBackground { found = b }; v.subviews.forEach(find) }
        find(w)
        #expect(found != nil)
        popover.dismiss(animated: false)
        #expect(!popover.isPopoverVisible)
        #expect(UIPopoverBackgroundView.wantsDefaultContentAppearance)
    }

    // MARK: Presentation controllers

    @Test func presentationControllerTraitOverridesAndRegistrations() {
        let root = UIViewController()
        _ = window(root)
        let shown = UIViewController()
        root.present(shown, animated: false)
        guard let pc = shown.presentationController else { Issue.record("no presentation controller"); return }
        var calls = 0
        pc.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (_: UIPresentationController, _: UITraitCollection) in calls += 1 }
        pc.traitOverrides.userInterfaceStyle = .dark
        #expect(pc.traitCollection.userInterfaceStyle == .dark)
        shown.dismiss(animated: false)
        _ = calls
    }

    // MARK: Bar button items

    @Test func badgesAndVisibilityPriorities() {
        let item = UIBarButtonItem(title: "Inbox", style: .plain, target: nil, action: nil)
        item.badge = .count(3)
        #expect(item.badge?.stringValue == "3")
        item.badge = .indicator()
        #expect(item.badge?.stringValue == nil)
        var badge = UIBarButtonItem.Badge.string("New")
        badge.backgroundColor = .systemBlue
        #expect(badge != .string("New"))
        #expect(UIBarButtonItem.Badge.count(0)._isVisible == false)

        let high = UIBarButtonItemVisibilityPriority(higherThan: .init(rawValue: 0))
        let low = UIBarButtonItemVisibilityPriority(lowerThan: .init(rawValue: 0))
        #expect(low < high)
        #expect(UIBarMetrics.landscapePhone == .compact)
        #expect(UIBarStyle.blackOpaque == .black)
    }

    @Test func barItemAppearanceProxiesStyleItemsWithoutTheirOwn() {
        let pink = UIColor(red: 1, green: 0.2, blue: 0.5, alpha: 1)
        let proxy = UIBarButtonItem.appearance()
        proxy.tintColor = pink
        defer { proxy.tintColor = nil }
        let item = UIBarButtonItem(title: "Go", style: .plain, target: nil, action: nil)
        #expect(item._appearanceTintColor === pink, "\(String(describing: item._appearanceTintColor)) \(_BarItemAppearance.entries.count) \(String(describing: proxy.tintColor))")
        #expect(UIBarButtonItem.appearance() === proxy)
    }

    // MARK: Color picker

    @Test func colorPickerReportsPicksAndFinishing() {
        let root = UIViewController()
        _ = window(root)
        let picker = UIColorPickerViewController()
        let delegate = PickerDelegate()
        picker.delegate = delegate
        picker.selectedColor = .red
        root.present(picker, animated: false)
        #expect(picker.title == "Colors")
        #expect(picker.sheetPresentationController?.detents.count == 2)
        picker._userSelected(.blue, continuously: true)
        picker._userSelected(.green, continuously: false)
        #expect(picker.selectedColor == .green)
        #expect(delegate.log == ["select:true", "select:false", "didSelectColor"])
        // Dismissed (as a swipe down does), it finishes once.
        picker.dismiss(animated: false)
        #expect(root.presentedViewController == nil)
        #expect(delegate.log.last == "finish")
        #expect(delegate.log.filter { $0 == "finish" }.count == 1)

        // Closed while not presented, it finishes at once.
        let unpresented = UIColorPickerViewController()
        let other = PickerDelegate()
        unpresented.delegate = other
        unpresented._close()
        #expect(other.log == ["finish"])
    }

    @Test func colorWellPresentsThePickerAndSendsValueChanged() {
        let root = UIViewController()
        _ = window(root)
        let well = UIColorWell(frame: CGRect(x: 20, y: 120, width: 44, height: 44))
        root.view.addSubview(well)
        var changes = 0
        well.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        well.sendActions(for: .touchUpInside)
        guard let picker = root.presentedViewController as? UIColorPickerViewController else {
            Issue.record("no picker"); return
        }
        picker._userSelected(.orange, continuously: false)
        #expect(well.selectedColor == .orange)
        #expect(changes == 1)
        picker.dismiss(animated: false)
    }

    // MARK: Arrangements

    @Test func splitArrangementSideBySideThenCollapsesWhenNarrow() {
        let container = UIArrangementViewController()
        let primary = UIViewController(), secondary = UIViewController()
        container.setViewController(primary, for: .primary)
        container.setViewController(secondary, for: .secondary)
        #expect(container.placement(for: secondary) == .secondary)
        #expect(primary.arrangementViewController === container)

        container.view.frame = CGRect(x: 0, y: 0, width: 1000, height: 700)
        container.view.layoutIfNeeded()
        #expect(container.state(for: .secondary)?.isHidden == false)
        #expect(container.state(for: .primary)?.splitAxis == .horizontal)
        #expect(primary.view.frame.width + secondary.view.frame.width == 1000)

        var split = UISplitArrangement.split.axes(.horizontal)
        var props = split.defaultViewProperties
        props.width.preferred = .absolute(300)
        split.setViewProperties(props, for: .primary)
        container.updateArrangement(split)
        #expect(primary.view.frame.width == 300, "\(primary.view.frame) \(secondary.view.frame)")
        #expect(secondary.view.frame.minX == 300)

        // Too narrow for both: the lower priority (secondary) view is hidden.
        container.view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        container.view.layoutIfNeeded()
        #expect(container.state(for: .secondary)?.isHidden == true)
        #expect(primary.view.frame.width == 400)

        // Overlay: the secondary covers the trailing edge, above the primary.
        container.updateArrangement(UIOverlayArrangement.overlay)
        #expect(container.state(for: .secondary)?.zIndex == 1)
        #expect(secondary.view.frame.maxX == 400)
        #expect(primary.view.frame == container.view.bounds)

        container.setViewController(nil, for: .secondary)
        #expect(container.viewController(for: .secondary) == nil)
        #expect(secondary.parent == nil)
    }

    // MARK: Menus

    @Test func mainMenuIsBuiltFromTheAppAndPerformsItsKeyCommands() {
        let app = MenuApp()
        withApp(app) { _ in
            UIMainMenuSystem.shared.setNeedsRebuild()
            let menu = UIMainMenuSystem.shared._builtMenu()
            #expect(app.built == 1)
            #expect(menu.children.contains { ($0 as? UIMenu)?.identifier == .file })
            #expect(!menu.children.contains { ($0 as? UIMenu)?.identifier == .help })
            let commands = UIMainMenuSystem.shared._keyCommands()
            #expect(commands.map(\.title) == ["Save"])
            _ = UIMainMenuSystem.shared._builtMenu()
            #expect(app.built == 1)
            UIMenuSystem.main.setNeedsRebuild()
            _ = UIMainMenuSystem.shared._builtMenu()
            #expect(app.built == 2)
            #expect(UIMenuSystem.context === UIContextMenuSystem.shared)
            UIMainMenuSystem.shared.setNeedsRebuild()
        }
    }

    @Test func menuBuilderEditsByCommandAndIdentifier() {
        let copy = UICommand(title: "Copy", action: "copy:")
        let paste = UICommand(title: "Paste", action: "paste:")
        let root = UIMenu(title: "", identifier: .root, children: [UIMenu(title: "Edit", identifier: .edit, children: [copy, paste])])
        let builder = _MenuBuilder(system: UIMenuSystem.main, root: root)
        #expect(builder.command(for: "copy:") === copy)
        let cut = UICommand(title: "Cut", action: "cut:")
        builder.insertElements([cut], beforeCommand: "copy:")
        #expect(builder.menu(for: .edit)?.children.map(\.title) == ["Cut", "Copy", "Paste"])
        builder.remove(command: "paste:")
        builder.replace(command: "copy:", with: [UICommand(title: "Duplicate", action: "duplicate:")])
        #expect(builder.menu(for: .edit)?.children.map(\.title) == ["Cut", "Duplicate"])
        builder.replaceChildren(ofMenu: .edit) { $0.reversed() }
        #expect(builder.menu(for: .edit)?.children.map(\.title) == ["Duplicate", "Cut"])
    }

    @Test func shortcutsOverlayDeduplicatesCommandsWhoseInputBecomesUnavailable() {
        final class TransientShortcut: UIKeyCommand {
            private var available = true
            override var input: String? {
                defer { available = false }
                return available ? super.input : nil
            }
        }
        withApp { _ in
            let root = UIViewController()
            _ = window(root, key: true)
            let a = TransientShortcut(title: "Earlier", action: "earlier:", input: "a", modifierFlags: .command)
            let b = TransientShortcut(title: "Later", action: "later:", input: "b", modifierFlags: .command)
            root.addKeyCommand(a)
            root.addKeyCommand(b)
            let shortcuts = _ShortcutsOverlay.commands().filter { $0 === a || $0 === b }
            #expect(shortcuts.count == 1)
            #expect(_ShortcutsOverlay.commands().allSatisfy { $0 !== a && $0 !== b })
        }
    }

    @Test func shortcutsOverlayListsDiscoverableCommands() {
        final class Shortcuts: UIViewController {
            override var keyCommands: [UIKeyCommand]? {
                [UIKeyCommand(title: "Find", action: "find:", input: "f", modifierFlags: .command),
                 UIKeyCommand(input: "x", modifierFlags: .command, action: "untitled:")]
            }
        }
        withApp { _ in
            let root = Shortcuts()
            _ = window(root, key: true)
            let titles = _ShortcutsOverlay.commands().map { $0.discoverabilityTitle ?? $0.title }
            #expect(titles.contains("Find"))
            #expect(!titles.contains(""))
            #expect(_ShortcutsOverlay.shortcutText(UIKeyCommand(title: "Find", action: "find:", input: "f", modifierFlags: [.command, .shift])) == "\u{2303}\u{21E7}F")
            _ShortcutsOverlay.show()
            #expect(_ShortcutsOverlay.view?.superview != nil)
            _ShortcutsOverlay.keyEvent(code: 29, isDown: true, repeatCount: 0, flags: [.control])
            #expect(_ShortcutsOverlay.view == nil)
        }
    }

    // MARK: Scenes and unavailable services

    @Test func sceneRequestsReportThatOnlyOneSceneIsSupported() {
        withApp { app in
            var errors: [NSError] = []
            app.activateSceneSession(for: UISceneSessionActivationRequest()) { errors.append($0 as NSError) }
            #expect(errors.first?.domain == UISceneErrorDomain)
            #expect(errors.first?.code == UISceneError.Code.multipleScenesNotSupported.rawValue)
            #expect(UISceneSessionActivationRequest() == UISceneSessionActivationRequest())
            #expect(UIWindowScenePlacement.self == UIWindowScenePlacement.self)
            #expect(UISceneAccessoryRegistration().isAvailable == false)
            #expect(UISceneWindowingBehaviors().isClosable)
        }
        #expect(UI_USER_INTERFACE_IDIOM() == UIDevice.current.userInterfaceIdiom)
        #expect(UIApplicationOpenNotificationSettingsURLString == UIApplication.openNotificationSettingsURLString)
    }

    @Test func cloudSharingAndVideoEditingFailAsWithoutTheService() {
        let root = UIViewController()
        _ = window(root)
        let sharing = UICloudSharingController()
        let cloud = CloudDelegate()
        sharing.delegate = cloud
        root.present(sharing, animated: false)
        #expect(cloud.errors.first?.domain == "CKErrorDomain")
        #expect(cloud.errors.first?.code == 9)
        #expect(root.presentedViewController == nil)

        #expect(!UIVideoEditorController.canEditVideo(atPath: "/tmp/x.mov"))
        let editor = UIVideoEditorController()
        let video = VideoDelegate()
        editor.delegate = video
        root.present(editor, animated: false)
        #expect(video.errors.first?.code == 3328)
        editor.dismiss(animated: false)

        let interaction = UIPreviewInteraction(view: UIView())
        #expect(interaction.location(in: nil) == .zero)
    }

    @Test func searchDisplayControllerShowsResultsWhileActive() {
        let contents = UIViewController()
        let nav = UINavigationController(rootViewController: contents)
        _ = window(nav)
        let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
        contents.view.addSubview(bar)
        let display = UISearchDisplayController(searchBar: bar, contentsController: contents)
        #expect(contents.searchDisplayController === display)
        #expect(!display.isActive)
        display.setActive(true, animated: false)
        #expect(display.isActive)
        display.setActive(false, animated: false)
        #expect(!display.isActive)
    }

    @Test func viewControllerLegacyAndNewerMembersDoNotTrap() {
        let vc = UIViewController(nibName: "Nib", bundle: nil)
        #expect(vc.nibName == "Nib")
        #expect(vc.storyboard == nil)
        #expect(vc.preferredStatusBarUpdateAnimation == .fade)
        #expect(!vc.prefersHomeIndicatorAutoHidden)
        #expect(vc.previewActionItems.isEmpty)
        #expect(vc.extensionContext == nil)
        vc.didReceiveMemoryWarning()
        vc.setNeedsUpdateProperties()
        vc.updatePropertiesIfNeeded()
        vc.preferredTransition = .zoom(sourceViewProvider: { _ in nil })
        #expect(vc.preferredTransition != nil)
        let margins = vc.systemMinimumLayoutMargins
        #expect(margins.leading >= 16)
    }

    // MARK: Regressions

    @Test func previewingDoesNotKeepItsDelegateAlive() {
        weak var gone: PeekingController?
        do {
            let vc = PeekingController()
            gone = vc
            let context = vc.registerForPreviewing(with: vc, sourceView: vc.view)
            #expect(context.delegate === vc)
        }
        #expect(gone == nil, "registerForPreviewing(with: self, ...) must not leak the view controller")
    }

    @Test func popoverSeguesKeepWhatPrepareConfigures() {
        let source = PopoverSource()
        let w = window(source)
        source.view.addSubview(source.anchor)
        source.registerSegue(withIdentifier: "pop", kind: .popover) { Detail() }
        source.performSegue(withIdentifier: "pop", sender: nil)
        #expect(source.segueType == "UIStoryboardSegue")
        let popover = source.presentedViewController?.popoverPresentationController
        #expect(source.presentedViewController is Detail)
        #expect(popover?.delegate === source)
        #expect(popover?.sourceView === source.anchor)
        w.layoutIfNeeded()
        source.presentedViewController?.dismiss(animated: false)
    }

    @Test func renamingANavigationItemTitle() {
        let vc = UIViewController()
        vc.title = "Draft"
        let nav = UINavigationController(rootViewController: vc)
        let w = window(nav)
        func titleLabel() -> UILabel? {
            var found: UILabel?
            func visit(_ v: UIView) {
                if found == nil, let l = v as? UILabel, l.text == "Draft" || l.attributedText?.string == "Draft", !l.isHidden { found = l }
                v.subviews.forEach(visit)
            }
            visit(nav.navigationBar)
            return found
        }
        #expect(titleLabel()?.isUserInteractionEnabled == false)
        // Set after the bar shows the title: the title becomes tappable.
        let delegate = RenameDelegate()
        vc.navigationItem.renameDelegate = delegate
        w.layoutIfNeeded()
        guard let label = titleLabel() else { Issue.record("no title label"); return }
        #expect(label.isUserInteractionEnabled)
        _NavigationItemRename.begin(vc.navigationItem, over: label)
        var field: UITextField?
        func findField(_ v: UIView) { if let f = v as? _RenameField { field = f }; v.subviews.forEach(findField) }
        findField(nav.navigationBar)
        guard let field else { Issue.record("no rename field"); return }
        #expect(field.text == "Draft")
        field.text = "Final"
        _ = field.delegate?.textFieldShouldReturn(field)
        #expect(vc.navigationItem.title == "Final")
        #expect(delegate.ended == ["Final"])
        #expect(field.superview == nil)
    }

    @Test func searchDisplayControllerShowsAndHidesItsResultsTable() {
        let contents = UIViewController()
        let nav = UINavigationController(rootViewController: contents)
        _ = window(nav)
        let bar = UISearchBar(frame: CGRect(x: 0, y: 100, width: 320, height: 56))
        contents.view.addSubview(bar)
        let display = UISearchDisplayController(searchBar: bar, contentsController: contents)
        let source = OneRowSource()
        display.searchResultsDataSource = source
        display.setActive(true, animated: false)
        #expect(bar.showsCancelButton)
        let table = display.searchResultsTableView
        #expect(table.superview == nil)
        bar.text = "abc"
        bar.searchTextField.sendActions(for: .editingChanged)
        #expect(table.superview === contents.view)
        #expect(!table.isHidden)
        #expect(abs(table.frame.minY - bar.frame.maxY) < 0.5, "the results go below the search bar")
        table.layoutIfNeeded()
        #expect(source.asked > 0)
        display.setActive(false, animated: false)
        #expect(table.superview == nil)
        #expect(!bar.showsCancelButton)
    }
}
}
