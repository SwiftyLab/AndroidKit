import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// Alerts, menus, sheets, popovers and pickers in themes: Material's arrangements, sizes and colors, what the app sets in
/// them, and changes of the theme while they show.
@MainActor @Suite struct ThemeOverlaysTests {
    private static let traits = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = .material }

    private func color(_ path: KeyPath<UITheme.Colors, UITheme.Color>) -> UIColor { UITheme.StyleColor(path).resolved(with: Self.traits) }
    private func resolved(_ color: UIColor?) -> UIColor? { color?.resolvedColor(with: Self.traits) }

    /// Runs `body` with a visible window, with the app in `theme` and the light appearance.
    private func withWindow(_ theme: UITheme = .material, _ body: @MainActor (UIWindow, UIViewController) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), root = UIViewController()
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window, root)
    }

    private func change(to theme: UITheme, in window: UIWindow) {
        UITheme.current = theme
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
    }

    private func all<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        view.subviews.flatMap { (($0 as? V).map { [$0] } ?? []) + all(type, in: $0) }
    }

    // MARK: Alerts

    @Test func alertIsMaterialsDialog() throws {
        try withWindow { window, root in
            let alert = UIAlertController(title: "Title", message: "Message", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Delete", style: .destructive))
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            root.present(alert, animated: false)
            window.layoutIfNeeded()
            let view = try #require(alert._alertView), group = try #require(view.subviews.first)
            #expect(view.frame.width == 280 && group.layer.cornerRadius == 28)
            #expect(resolved(group.backgroundColor) == color(\.surfaceContainerHigh))
            let title = try #require(all(UILabel.self, in: view).first { $0.text == "Title" })
            #expect(title.frame.origin == CGPoint(x: 24, y: 24) && title.textAlignment == .natural && title.font.pointSize == 24)
            let buttons = all(_AlertActionButton.self, in: view).sorted { $0.frame.minX < $1.frame.minX }
            #expect(buttons.map(\.action.title) == ["Cancel", "Delete"])
            #expect(buttons[0].frame.minY == buttons[1].frame.minY && buttons[1].frame.maxX == 256)
            #expect(buttons[1].frame.minX - buttons[0].frame.maxX == 8)
            #expect(resolved(buttons[0].label.textColor) == color(\.primary) && resolved(buttons[1].label.textColor) == color(\.error))

            change(to: .iOS, in: window)
            #expect(view.frame.width == 270 && group.layer.cornerRadius == 14 && title.textAlignment == .center)
            change(to: .material, in: window)
            #expect(view.frame.width == 280 && title.textAlignment == .natural)
            alert.dismiss(animated: false)
        }
    }

    @Test func wideActionsStackWithCancelLast() throws {
        try withWindow { window, root in
            let alert = UIAlertController(title: nil, message: "Message", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            let preferred = UIAlertAction(title: "Replace every one of the documents", style: .default)
            alert.addAction(preferred)
            alert.addAction(UIAlertAction(title: "Keep both", style: .default))
            alert.preferredAction = preferred
            root.present(alert, animated: false)
            window.layoutIfNeeded()
            let buttons = all(_AlertActionButton.self, in: alert.view).sorted { $0.frame.minY < $1.frame.minY }
            #expect(buttons.map(\.action.title) == ["Replace every one of the documents", "Keep both", "Cancel"])
            #expect(buttons.allSatisfy { $0.frame.maxX == alert.view.bounds.width - 24 && $0.frame.height == 48 })
            #expect(buttons[0].label.font == UIFont.systemFont(ofSize: 14, weight: .bold))
            alert.dismiss(animated: false)
        }
    }

    @Test(arguments: 0...6) func anyNumberOfActionsFits(_ count: Int) throws {
        let long = String(repeating: "A long sentence that wraps. ", count: 80)
        for text in [nil, "Short", long] as [String?] {
            for style in [UIAlertController.Style.alert, .actionSheet] {
                for size in [CGSize(width: 400, height: 800), CGSize(width: 640, height: 320)] {
                    for category in [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge] {
                        try withWindow { window, root in
                            window.frame.size = size
                            let saved = UITraitCollection.current
                            defer { UITraitCollection.current = saved }
                            window.traitOverrides.preferredContentSizeCategory = category
                            _TraitChanges.updateAll(fallback: nil)
                            let alert = UIAlertController(title: text, message: text, preferredStyle: style)
                            for i in 0..<count {
                                alert.addAction(UIAlertAction(title: i == 2 ? long : "Action \(i)", style: i == 0 ? .cancel : .default))
                            }
                            root.present(alert, animated: false)
                            window.layoutIfNeeded()
                            let view = try #require(alert._alertView), buttons = all(_AlertActionButton.self, in: view)
                            #expect(window.bounds.union(view.frame) == window.bounds, "\(view.frame) in \(size)")
                            #expect(buttons.count == count)
                            for button in buttons {
                                let content = try #require(button.superview as? UIScrollView).contentSize
                                #expect(CGRect(origin: .zero, size: content).union(button.frame).size == content)
                                #expect(button.frame.height >= ceil(button.label.font.lineHeight))
                                #expect(buttons.allSatisfy { $0 === button || !$0.frame.insetBy(dx: 1, dy: 1).intersects(button.frame) })
                            }
                            alert.dismiss(animated: false)
                        }
                    }
                }
            }
        }
    }

    @Test func actionsWithoutTextsKeepTheDialogsPadding() throws {
        try withWindow { window, root in
            let alert = UIAlertController(title: nil, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            root.present(alert, animated: false)
            window.layoutIfNeeded()
            let view = try #require(alert._alertView), button = try #require(all(_AlertActionButton.self, in: view).first)
            #expect(view.frame.height == 96 && button.convert(button.bounds, to: view).minY == 24)
            alert.dismiss(animated: false)
        }
    }

    @Test func scrimAndBackCancelOnlyWhatTheyDoInUIKit() throws {
        for style in [UIAlertController.Style.alert, .actionSheet] {
            try withWindow { window, root in
                var chosen: [String] = []
                let alert = UIAlertController(title: "Title", message: nil, preferredStyle: style)
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in chosen.append("Cancel") })
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in chosen.append("OK") })
                root.present(alert, animated: false)
                window.layoutIfNeeded()
                let dimming = try #require(all(_DimmingView.self, in: window).first)
                #expect(abs(dimming.alpha - 0.32) < 0.001)
                dimming.onTap?()
                #expect((alert._chosenAction?.title == "Cancel") == (style == .actionSheet))
                if style == .alert { alert._performCancel(); #expect(alert._chosenAction?.title == "Cancel") }
                #expect(!chosen.contains("OK"))
                alert.dismiss(animated: false)
            }
        }
    }

    @Test func alertFieldsAreOutlined() throws {
        try withWindow { window, root in
            let alert = UIAlertController(title: "Sign in", message: nil, preferredStyle: .alert)
            alert.addTextField()
            alert.addTextField { $0.backgroundColor = .yellow }
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            root.present(alert, animated: false)
            window.layoutIfNeeded()
            let fields = try #require(alert.textFields)
            #expect(fields[0].borderStyle == .roundedRect && fields[0].backgroundColor == nil && fields[0].frame.height == 56)
            #expect(fields[0].frame.width == 280 && fields[1].backgroundColor == .yellow)
            change(to: .iOS, in: window)
            #expect(fields[0].layer.borderWidth == 0.5)
            #expect(fields[0].borderStyle == .none && fields[0].layer.cornerRadius == 7 && fields[0].backgroundColor != nil)
            #expect(fields[1].backgroundColor == .yellow && fields[0].frame.height < 40)
            alert.dismiss(animated: false)
        }
    }

    @Test func alertFieldsStayAboveTheKeyboard() throws {
        try withWindow { window, root in
            defer { _KeyboardFrames.height = 0 }
            let alert = UIAlertController(title: "Sign in", message: "Message", preferredStyle: .alert)
            for _ in 0..<4 { alert.addTextField() }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            root.present(alert, animated: false)
            _KeyboardFrames.height = 450
            alert.view.superview?.setNeedsLayout()
            window.layoutIfNeeded()
            let view = try #require(alert._alertView), buttons = all(_AlertActionButton.self, in: view)
            #expect(view.frame.maxY <= 340 && view.frame.minY >= 10)
            #expect(buttons.allSatisfy { view.bounds.maxY - $0.convert($0.bounds, to: view).maxY == 24 })
            let scroll = try #require(alert.textFields?.first?.superview as? UIScrollView)
            #expect(scroll.contentSize.height > scroll.bounds.height && scroll.bounds.height > 200)
            alert.dismiss(animated: false)
        }
    }

    @Test func actionSheetIsABottomSheet() throws {
        try withWindow { window, root in
            let sheet = UIAlertController(title: "Photo", message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            sheet.addAction(UIAlertAction(title: "Share", style: .default))
            root.present(sheet, animated: false)
            window.layoutIfNeeded()
            guard sheet._presentationStyle != .popover else { return }
            let view = try #require(sheet._alertView), group = try #require(view.subviews.first)
            #expect(view.frame.maxY == 800 && view.frame.width == 400)
            #expect(group.layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner])
            let rows = all(_AlertActionButton.self, in: view).sorted { $0.frame.minY < $1.frame.minY }
            #expect(rows.map(\.action.title) == ["Share", "Cancel"] && rows.map(\.frame.height) == [56, 56])
            rows.forEach { $0.layoutIfNeeded() }
            #expect(rows.map(\.label.frame.minX) == [16, 16])
            sheet.dismiss(animated: false)
        }
    }

    // MARK: Menus

    @Test func menuHasMaterialsRows() throws {
        try withWindow { window, _ in
            let image = UIImage(systemName: "star") ?? UIImage()
            let menu = UIMenu(children: [
                UIAction(title: "Star", image: image, state: .on) { _ in },
                UIMenu(options: .displayInline, children: [UIAction(title: "Delete", attributes: .destructive) { _ in }]),
            ])
            let shown = _MenuPresentation(menu: menu, in: window, sourceRect: CGRect(x: 20, y: 100, width: 80, height: 40), preview: nil, dims: false)
            shown.present(in: window)
            defer { shown.dismiss(animated: false) }
            let panel = try #require(shown.panel), rows = all(_MenuRowView.self, in: panel)
            #expect(panel.layer.cornerRadius == 4 && resolved(panel.backgroundColor) == color(\.surfaceContainer))
            #expect(panel.frame.width >= 112 && panel.frame.width <= 280)
            #expect(rows.map(\.frame.height) == [48, 48] && rows[0].frame.minY == 8 && rows[1].frame.minY == 73)
            rows.forEach { $0.layoutIfNeeded() }
            #expect(rows[0].imageView?.frame.minX == 12 && rows[0].titleLabel.frame.minX == 48)
            #expect(rows[0].trailingGlyph?.glyph == .checkmark && rows[0].leadingGlyph == nil && rows[1].titleLabel.frame.minX == 12)
            #expect(resolved(rows[1].titleLabel.textColor) == color(\.error))

            change(to: .iOS, in: window)
            #expect(panel.frame.width == 250 && panel.layer.cornerRadius == 13)
            #expect(all(_MenuRowView.self, in: panel).first?.leadingGlyph?.glyph == .checkmark)
        }
    }

    @Test func longAndNestedMenusStayOnScreen() throws {
        for theme in [UITheme.material, .iOS] {
            try withWindow(theme) { window, _ in
                for rect in [CGRect(x: 0, y: 0, width: 30, height: 30), CGRect(x: 380, y: 780, width: 20, height: 20), CGRect(x: 0, y: 390, width: 400, height: 20)] {
                    let inner = UIMenu(title: "Inner", children: (0..<30).map { i in UIAction(title: "A rather long title for inner element \(i)") { _ in } })
                    let middle = UIMenu(title: "Middle", children: [inner])
                    let menu = UIMenu(children: [middle] + (0..<30).map { i in UIAction(title: "\(i)", attributes: i == 1 ? .disabled : []) { _ in } })
                    let shown = _MenuPresentation(menu: menu, in: window, sourceRect: rect, preview: nil, dims: false)
                    shown.present(in: window)
                    let panel = try #require(shown.panel)
                    @MainActor func check() {
                        shown.layoutMenu()
                        let frame = panel.convert(panel.bounds, to: window)
                        #expect(window.bounds.union(frame.insetBy(dx: 1, dy: 1)) == window.bounds, "\(frame)")
                        let rows = all(_MenuRowView.self, in: panel)
                        #expect(rows.allSatisfy { $0.frame.width == panel.bounds.width && $0.frame.maxY <= panel.contentHeight })
                    }
                    panel.transform = .identity
                    check()
                    panel.toggle(middle); check()
                    panel.toggle(inner); check()
                    change(to: theme == .iOS ? .material : .iOS, in: window); check()
                    panel.collapse(); check()
                    panel.collapse(); check()
                    change(to: theme, in: window)
                    shown.dismiss(animated: false)
                }
            }
        }
    }

    @Test func editMenuHasNoArrow() throws {
        withWindow { window, _ in
            let menu = UIMenu(children: [UIAction(title: "Copy") { _ in }, UIAction(title: "Paste") { _ in }])
            let bar = _EditMenuView(menu: menu, target: CGRect(x: 150, y: 300, width: 100, height: 20), in: window)
            bar.present()
            #expect(bar.bounds.height == 48)
            change(to: .iOS, in: window)
            #expect(bar.bounds.height == 46)
            bar.dismiss(animated: false)
        }
    }

    // MARK: Sheets and popovers

    @Test func sheetHasMaterialsCornersUnlessTheAppSetsThem() throws {
        try withWindow { window, root in
            let vc = UIViewController()
            vc.modalPresentationStyle = .pageSheet
            vc.sheetPresentationController?.prefersGrabberVisible = true
            root.present(vc, animated: false)
            window.layoutIfNeeded()
            let sheet = try #require(vc.sheetPresentationController), wrapper = try #require(sheet.presentedView as? _SheetWrapperView)
            #expect(wrapper._radius == 28 && resolved(wrapper.clip.backgroundColor) == color(\.surfaceContainerLow))
            let grabber = try #require(all(_SheetGrabberView.self, in: wrapper).first)
            #expect(grabber.frame.size == CGSize(width: 32, height: 4))
            change(to: .iOS, in: window)
            #expect(wrapper._radius == 38 && wrapper.clip.backgroundColor == nil && grabber.frame.size == CGSize(width: 36, height: 5))
            change(to: .material, in: window)
            sheet.preferredCornerRadius = 40
            window.layoutIfNeeded()
            #expect(wrapper._radius == 40)
            vc.dismiss(animated: false)
        }
    }

    @Test func popoverHasNoArrowAndKeepsTheAppsColor() throws {
        try withWindow { window, root in
            let vc = UIViewController(), adapts = KeepsPopover()
            vc.modalPresentationStyle = .popover
            vc.preferredContentSize = CGSize(width: 200, height: 100)
            let popover = try #require(vc.popoverPresentationController)
            popover.delegate = adapts
            popover.sourceView = root.view
            popover.sourceRect = CGRect(x: 100, y: 100, width: 50, height: 50)
            root.present(vc, animated: false)
            window.layoutIfNeeded()
            let view = try #require(popover.presentedView as? _PopoverView)
            #expect(view.arrow.isHidden && view.bubble.layer.cornerRadius == 12 && popover.arrowDirection == .up)
            #expect(view.frame.minY + view.bubble.frame.minY == 154)
            #expect(resolved(view.bubble.backgroundColor) == color(\.surfaceContainer))
            popover.backgroundColor = .red
            window.layoutIfNeeded()
            #expect(view.bubble.backgroundColor == .red)
            change(to: .iOS, in: window)
            #expect(!view.arrow.isHidden && view.bubble.layer.cornerRadius == 13)
            vc.dismiss(animated: false)
        }
    }

    private final class KeepsPopover: NSObject, UIPopoverPresentationControllerDelegate {
        func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }
    }

    // MARK: Pickers

    @Test func compactDatePickerIsAChip() throws {
        try withWindow { window, root in
            let picker = UIDatePicker()
            picker.datePickerMode = .date
            picker.preferredDatePickerStyle = .compact
            picker.frame = CGRect(x: 20, y: 100, width: 300, height: 40)
            root.view.addSubview(picker)
            window.layoutIfNeeded()
            let chip = try #require(all(_DatePickerPill.self, in: picker).first)
            #expect(chip.frame.height == 32 && chip.layer.cornerRadius == 8 && chip.layer.borderWidth == 1)
            change(to: .iOS, in: window)
            #expect(chip.frame.height == 34 && chip.layer.cornerRadius == 6 && chip.layer.borderWidth == 0)
        }
    }

    @Test func searchTokensAreInputChips() throws {
        try withWindow { window, root in
            let field = UISearchTextField(frame: CGRect(x: 20, y: 100, width: 300, height: 56))
            field.tokens = [UISearchToken(icon: nil, text: "Photos")]
            root.view.addSubview(field)
            window.layoutIfNeeded()
            let token = try #require(all(_SearchTokenView.self, in: field).first)
            #expect(token.frame.height == 32 && token.layer.borderWidth == 1)
            field.tokenBackgroundColor = .red
            #expect(token.layer.borderWidth == 0 && token.backgroundColor == UIColor.red.withAlphaComponent(0.2))
            change(to: .iOS, in: window)
            #expect(token.frame.height == 26 && token.layer.cornerRadius == 6)
        }
    }

    @Test func fontPickerLaysOutForANewTheme() throws {
        try withWindow(.iOS) { window, root in
            let picker = UIFontPickerViewController()
            picker.modalPresentationStyle = .fullScreen
            root.present(picker, animated: false)
            window.layoutIfNeeded()
            let search = try #require(all(UISearchBar.self, in: picker.view).first)
            #expect(search.frame.height == 44)
            change(to: .material, in: window)
            #expect(search.frame.height == 56)
            picker.dismiss(animated: false)
        }
    }

    @Test func themeFilesChangeOverlays() throws {
        let json = #"{"base": "material", "controls": {"menu": {"corner": "large"}, "sheet": {"grabber": "primary"}, "alert": {"dialog": {"padding": 20}}}}"#
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(json.utf8))
        #expect(theme.controls.menu.corner == .large && theme.controls.menu.rowHeight == 48)
        #expect(theme.controls.sheet.grabber == .init(\.primary) && theme.controls.alert.dialog?.padding == 20)
    }
}
}
