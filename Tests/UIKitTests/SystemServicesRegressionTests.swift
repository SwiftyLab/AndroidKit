import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class Bars: SystemBarsService {
    var log: [String] = []
    func setStatusBarHidden(_ hidden: Bool) { log.append("status:\(hidden)") }
    func setNavigationBarHidden(_ hidden: Bool) { log.append("nav:\(hidden)") }
    func setSystemGestureExclusion(left: Bool, right: Bool) { log.append("exclude:\(left),\(right)") }
    func playInputClick() {}
}

@MainActor private final class Immersive: UIViewController {
    var immersive = true
    override var prefersStatusBarHidden: Bool { immersive }
    override var prefersHomeIndicatorAutoHidden: Bool { immersive }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { immersive ? [.left, .right] : [] }
}

/// A controller that performs selectors, and can refuse or disable them.
@MainActor private final class Commander: UIViewController, SelectorPerforming {
    var performed: [String] = []
    var validated: [String] = []
    var refuses = false
    var attributes: UIMenuElement.Attributes = []
    func perform(_ selector: Selector, with sender: Any?) { performed.append(selector.name) }
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { !refuses && action == "save:" }
    override func validate(_ command: UICommand) {
        validated.append(command.title)
        command.attributes = attributes
    }
}

@MainActor private final class CommandApp: UIApplication {
    override func buildMenu(with builder: any UIMenuBuilder) {
        let save = UIKeyCommand(title: "Save", action: "save:", input: "s", modifierFlags: .command)
        builder.insertChild(UIMenu(title: "", identifier: UIMenu.Identifier("late.save"), options: .displayInline, children: [save]), atStartOfMenu: .file)
    }
}

extension SharedStateTests {
/// Regression tests for the system bars, printing, spelling, Back, typing attributes and menu commands.
@MainActor @Suite(.serialized) struct SystemServicesRegressionTests {
    private static var windows: [UIWindow] = []

    init() { useTestFonts() }

    private func window(_ root: UIViewController? = nil, key: Bool = false) -> UIWindow {
        for w in Self.windows { w.isHidden = true }
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.rootViewController = root
        if key { w.makeKeyAndVisible() } else { w.isHidden = false }
        w.layoutIfNeeded()
        Self.windows = [w]
        return w
    }

    private func withHost(_ app: UIApplication? = nil, _ body: @MainActor (_AppHost) throws -> Void) rethrows {
        let app = app ?? UIApplication(), saved = UIApplication._shared
        UIApplication._shared = app
        // Other suites can leave one.
        _ = UIResponder._firstResponder?.resignFirstResponder()
        UIResponder._firstResponder = nil
        defer {
            _ = UIResponder._firstResponder?.resignFirstResponder()
            for w in Self.windows { w.isHidden = true }
            UIApplication._shared = saved
        }
        try body(_AppHost(app: app, platform: Platforms.current!))
    }

    /// The system's Back, then the animations it starts, to their ends: tests have no frames for those, and a menu
    /// left closing would show up in other suites.
    private func back(_ host: _AppHost) -> Bool {
        let handled = host.platformBack()
        endAnimations()
        return handled
    }

    private func endAnimations() {
        for _ in 0..<3 {
            CALayer._advanceAnimations(to: CACurrentMediaTime() + 10)
            CATransaction._runCompletions()
        }
    }

    private func textView(_ text: String) -> UITextView {
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        tv.font = .systemFont(ofSize: 16)
        tv.text = text
        return tv
    }

    // MARK: System bars after the activity is recreated

    @Test func aRecreatedActivityHidesTheBarsAgain() {
        let bars = Bars()
        SystemBarsServices.override = bars
        _SystemBars._reset()
        defer { SystemBarsServices.override = nil; _SystemBars._reset() }
        withHost { host in
            let root = Immersive()
            _ = window(root, key: true)
            _SystemBars.update()
            #expect(bars.log == ["status:true", "nav:true", "exclude:true,true"])
            bars.log = []
            _SystemBars.update()
            #expect(bars.log.isEmpty)
            // What attaching to a new activity calls.
            host.platformSettingsDidChange()
            _SystemBars.update()
            #expect(bars.log == ["status:true", "nav:true", "exclude:true,true"])
            bars.log = []
            _SystemBars.update()
            #expect(bars.log.isEmpty)
        }
    }

    @Test func barsAskedForAsSettingsChangeComeBack() {
        let bars = Bars()
        SystemBarsServices.override = bars
        _SystemBars._reset()
        defer { SystemBarsServices.override = nil; _SystemBars._reset() }
        withHost { host in
            let root = Immersive()
            _ = window(root, key: true)
            _SystemBars.update()
            bars.log = []
            // The same activity gets focus back, and the app stops being immersive before the next frame.
            host.platformSettingsDidChange()
            root.immersive = false
            _SystemBars.update()
            #expect(bars.log == ["status:false", "nav:false", "exclude:false,false"])
            // With nothing hidden, focus changes send nothing.
            bars.log = []
            host.platformSettingsDidChange()
            _SystemBars.update()
            #expect(bars.log.isEmpty)
        }
    }

    // MARK: Printing

    /// The leftmost and rightmost columns with ink on a text view's first printed page.
    private func printedInk(_ tv: UITextView) -> ClosedRange<Int>? {
        let formatter = tv.viewPrintFormatter()
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        #expect(formatter.pageCount == 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: renderer.paperRect.size, format: format).image { _ in
            renderer.drawPage(at: 0, in: renderer.printableRect)
        }
        guard let bitmap = image.cgImage?.bitmap else { return nil }
        let columns = (0..<bitmap.width).filter { x in (0..<bitmap.height).contains { bitmap.pixels[($0 * bitmap.width + x) * 4 + 3] > 40 } }
        guard let first = columns.first, let last = columns.last else { return nil }
        return first...last
    }

    @Test func aPrintedTextViewKeepsItsAlignment() throws {
        let tv = textView("Short\nlines")
        let page = UIPrintPaper.default.printableRect
        let left = try #require(printedInk(tv))
        #expect(CGFloat(left.lowerBound) < page.minX + 10)
        tv.textAlignment = .right
        let right = try #require(printedInk(tv))
        #expect(CGFloat(right.upperBound) > page.maxX - 10 && CGFloat(right.lowerBound) > page.midX)
        tv.textAlignment = .center
        let center = try #require(printedInk(tv))
        #expect(abs(CGFloat(center.lowerBound + center.upperBound) / 2 - page.midX) < 6)
        // A paragraph's own alignment wins.
        tv.selectedRange = NSRange(location: 0, length: 11)
        _TextFormatting.apply(.textAlignment(.left), to: tv, styles: [])
        let own = try #require(printedInk(tv))
        #expect(CGFloat(own.upperBound) < page.midX)
    }

    // MARK: Spelling

    @Test func misspellingUnderlinesFollowTheLayout() throws {
        TextServices.override = HeadlessTextServices(dictionary: ["hello", "world"])
        _SpellChecking.cache = [:]
        defer { TextServices.override = nil; _SpellChecking.cache = [:] }
        let w = window()
        let tv = textView("hello wrold world")
        w.addSubview(tv)
        tv.becomeFirstResponder()
        defer { tv.resignFirstResponder() }
        tv.selectedRange = NSRange(location: 0, length: 0)
        _TextSpelling.checkNow(tv._editor)
        let word = NSRange(location: 6, length: 5)
        func checkUnderline(_ when: String) throws -> CGRect {
            let lines = tv._editor.caretView.superview?.subviews.compactMap { $0 as? _SpellingUnderlineView } ?? []
            #expect(lines.count == 1)
            let frame = try #require(lines.first?.frame), rect = try #require(tv._editor.selectionRects(for: word).first)
            #expect(abs(frame.minX - rect.minX) < 0.5 && abs(frame.width - rect.width) < 0.5 && abs(frame.maxY - rect.maxY) < 0.5, "\(when)")
            return frame
        }
        let first = try checkUnderline("at first")
        tv.textAlignment = .right
        let aligned = try checkUnderline("aligned right")
        #expect(aligned.minX > first.minX + 50)
        tv.textAlignment = .natural
        tv.font = .systemFont(ofSize: 24)
        let bigger = try checkUnderline("in a bigger font")
        #expect(bigger.width > first.width + 5)
        tv.textContainer.lineFragmentPadding = 40
        tv.layoutIfNeeded()
        let padded = try checkUnderline("with more padding")
        #expect(padded.minX > bigger.minX + 30)
    }

    // MARK: Services of a dead activity

    @Test func servicesAreMadeAgainForANewActivityAtTheSameAddress() {
        final class Service {}
        let memory = UnsafeMutableRawPointer.allocate(byteCount: 16, alignment: 8)
        defer { memory.deallocate() }
        let cache = PerActivityCache<Service?>(), other = PerActivityCache<Service?>(), missing = PerActivityCache<Service?>()
        let first = cache.service(for: memory) { Service() }
        weak let dead = first
        #expect(cache.service(for: memory) { Service() } === first)
        let another = other.service(for: memory) { Service() }
        // That there's no service is remembered too.
        #expect(missing.service(for: memory) { nil } == nil)
        #expect(missing.service(for: memory) { Issue.record("asked again"); return nil } == nil)
        #expect(dead != nil)
        PerActivityCaches.activityDestroyed()
        #expect(cache.service(for: memory) { Service() } !== first)
        #expect(other.service(for: memory) { Service() } !== another)
        #expect(missing.service(for: memory) { Service() } != nil)
        #expect(cache.service(for: memory + 8) { Service() } !== cache.service(for: memory) { Service() })
    }

    // MARK: Back, pressed in a web page

    /// A touched web view's window has the key focus, so Back reaches it and not the app.
    @Test func backPressedInAWebViewGoesBackInTheApp() throws {
        let service = FakeWebViews()
        DocumentServicesOverride.webViews = service
        defer { DocumentServicesOverride.webViews = nil }
        try withHost { host in
            let saved = _AppHost.current
            _AppHost.current = host
            defer { _AppHost.current = saved }
            let root = UINavigationController(rootViewController: UIViewController())
            _ = window(root, key: true)
            let page = UIViewController()
            root.pushViewController(page, animated: false)
            let web = UIWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            page.view.addSubview(web)
            web.loadHTMLString("<p>x</p>", baseURL: nil)
            let handle = try #require(service.made.first)
            #expect(handle.goBackInApp?() == true)
            endAnimations()
            #expect(root.viewControllers.count == 1)
            #expect(handle.goBackInApp?() == false)
            web.removeFromSuperview()
        }
    }

    // MARK: Back, over the find bar

    @Test func backClosesWhatsAboveTheFindBarFirst() throws {
        withHost { host in
            let root = UIViewController()
            let w = window(root, key: true)
            let tv = textView("one two one")
            root.view.addSubview(tv)
            tv.isFindInteractionEnabled = true
            let find = tv.findInteraction!
            find.searchText = "one"
            find.presentFindNavigator(showingReplace: false)
            #expect(find.isFindNavigatorVisible)

            // A presented controller.
            let sheet = UIViewController()
            root.present(sheet, animated: false)
            #expect(back(host))
            #expect(root.presentedViewController == nil)
            #expect(find.isFindNavigatorVisible)

            // A picker's pop-up.
            let popover = _PickerPopover.present(UIView(), size: CGSize(width: 100, height: 100), from: tv) {}
            #expect(popover != nil && _PickerPopover.current === popover)
            #expect(back(host))
            #expect(popover?.window == nil)
            #expect(find.isFindNavigatorVisible)

            // A menu.
            let button = UIButton(type: .system)
            button.frame = CGRect(x: 0, y: 320, width: 80, height: 40)
            button.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
            button.showsMenuAsPrimaryAction = true
            root.view.addSubview(button)
            #expect(button._presentMenuAsPrimaryAction())
            #expect(_MenuPresentation.active.contains { !$0.isDismissing })
            #expect(back(host))
            #expect(find.isFindNavigatorVisible)
            #expect(_MenuPresentation.active.isEmpty)

            // Then the find bar, then nothing.
            #expect(back(host))
            #expect(!find.isFindNavigatorVisible)
            #expect(!back(host))
            _ = w
        }
    }

    // MARK: Typing attributes

    @Test func typingAttributesFollowTheSelection() {
        let special = UIColor(red: 0.5, green: 0.25, blue: 0.125, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: special]
        func isSpecial(_ attributes: [NSAttributedString.Key: Any]?) -> Bool {
            (attributes?[.foregroundColor] as? UIColor).map { _TextFormatting.sameColor($0, special) } ?? false
        }
        let w = window()
        let tv = textView("one two")
        w.addSubview(tv)
        tv.selectedRange = NSRange(location: 3, length: 0)
        tv.typingAttributes = attributes
        #expect(isSpecial(tv.typingAttributes))
        tv.selectedRange = NSRange(location: 5, length: 0)
        #expect(!isSpecial(tv.typingAttributes))
        tv.insertText("x")
        #expect(!isSpecial(tv.textStorage.attributes(at: 5, effectiveRange: nil)))
        // Empty text has nothing to take after, so it keeps them.
        tv.text = ""
        tv.typingAttributes = attributes
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.insertText("r")
        #expect(isSpecial(tv.textStorage.attributes(at: 0, effectiveRange: nil)))

        let field = UITextField(frame: CGRect(x: 0, y: 400, width: 200, height: 40))
        w.addSubview(field)
        field.text = "one two"
        field.becomeFirstResponder()
        defer { field.resignFirstResponder() }
        field.typingAttributes = attributes
        #expect(isSpecial(field.typingAttributes))
        field._editor.setSelection(NSRange(location: 2, length: 0))
        #expect(!isSpecial(field.typingAttributes))
    }

    // MARK: Main menu commands

    @Test func mainMenuCommandsAreValidatedBeforeTheyRun() {
        withHost(CommandApp()) { _ in
            let commander = Commander()
            _ = window(commander, key: true)
            UIMainMenuSystem.shared.setNeedsRebuild()
            defer { UIMainMenuSystem.shared.setNeedsRebuild() }
            @MainActor func press() -> Bool {
                _KeyCommandRouter.perform(PlatformKey(code: 47, isDown: true, characters: "s", modifiers: KeyCodes.ctrlOn, timestamp: 1))
            }
            commander.attributes = .disabled
            #expect(!press())
            #expect(commander.performed.isEmpty && commander.validated == ["Save"])
            #expect(!_ShortcutsOverlay.commands().contains { $0.title == "Save" })
            commander.attributes = .hidden
            #expect(!press())
            commander.attributes = []
            commander.refuses = true
            #expect(!press())
            #expect(commander.performed.isEmpty)
            commander.refuses = false
            #expect(press())
            #expect(commander.performed == ["save:"])
            #expect(_ShortcutsOverlay.commands().contains { $0.title == "Save" })
        }
    }

    // MARK: The find bar's observer

    @Test func aTextViewTakesItsFindBarAndObserversWithIt() {
        let w = window()
        weak var gone: UITextView?
        weak var interaction: UIFindInteraction?
        func useAndRemove() {
            let tv = textView("one two one")
            w.addSubview(tv)
            tv.isFindInteractionEnabled = true
            tv.findInteraction?.searchText = "one"
            tv.findInteraction?.presentFindNavigator(showingReplace: false)
            #expect(_FindNavigator.current != nil)
            // Each change searches again, once.
            tv.selectedRange = NSRange(location: 11, length: 0)
            tv.insertText(" one")
            #expect(tv.findInteraction?.activeFindSession?.resultCount == 3)
            (gone, interaction) = (tv, tv.findInteraction)
            tv.removeFromSuperview()
        }
        useAndRemove()
        #expect(_FindNavigator.current == nil)
        #expect(gone == nil && interaction == nil)
        // Nothing is left listening.
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: nil)
        NotificationCenter.default.post(name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
    }
}
}
