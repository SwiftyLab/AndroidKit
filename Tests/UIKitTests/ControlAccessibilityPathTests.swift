import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ControlAccessibilityPathTests {
        @Test func stepperHalvesExposeCustomLabelsButRespectBoundsAndDirection() throws {
            let stepper = UIStepper(frame: CGRect(x: 0, y: 0, width: 100, height: 34))
            stepper.semanticContentAttribute = .forceLeftToRight
            stepper.maximumValue = 2
            stepper.value = 1
            let elements = try #require(stepper.accessibilityElements as? [UIAccessibilityElement])
            let plus = try #require(elements.first { $0.accessibilityLabel == "Increment" })
            let minus = try #require(elements.first { $0.accessibilityLabel == "Decrement" })
            #expect(plus.accessibilityFrameInContainerSpace.midX > minus.accessibilityFrameInContainerSpace.midX)
            plus.accessibilityLabel = "Add guest"
            plus.accessibilityValue = "One guest"
            plus.accessibilityTraits = [.selected]
            #expect(plus.accessibilityLabel == "Add guest" && plus.accessibilityValue == "One guest")
            #expect(plus.accessibilityTraits.contains(.selected) && plus.accessibilityTraits.contains(.button))
            #expect(plus.accessibilityActivate())
            #expect(stepper.value == 2 && plus.accessibilityTraits.contains(.notEnabled))
            #expect(!plus.accessibilityActivate())
            plus.accessibilityValue = nil
            #expect(plus.accessibilityValue == "2")
            stepper.semanticContentAttribute = .forceRightToLeft
            _ = stepper.accessibilityElements
            #expect(plus.accessibilityFrameInContainerSpace.midX < minus.accessibilityFrameInContainerSpace.midX)
            #expect(minus.accessibilityActivate())
            #expect(stepper.value == 1 && !plus.accessibilityTraits.contains(.notEnabled))
        }

        private final class CustomRows: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
            var selected: [Int] = []
            func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
            func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 3 }
            func pickerView(_ pickerView: UIPickerView, viewForRow row: Int, forComponent component: Int,
                            reusing view: UIView?) -> UIView {
                let item = view ?? UIView()
                item.accessibilityLabel = row == 0 ? "Patio" : row == 1 ? "Garden" : nil
                return item
            }
            func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
                selected.append(row)
            }
        }

        @Test func wheelUsesCustomRowLabelsAndFallsBackToPositionForUnlabelledRows() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 720))
            window.isHidden = false
            defer { window.isHidden = true }
            let rows = CustomRows()
            let picker = UIPickerView(frame: CGRect(x: 0, y: 200, width: 360, height: 216))
            picker.dataSource = rows
            picker.delegate = rows
            window.addSubview(picker)
            window.layoutIfNeeded()
            let wheel = try #require(picker._wheels.first)
            #expect(wheel.accessibilityValue == "Patio, 1 of 3")
            wheel.accessibilityIncrement()
            #expect(wheel.accessibilityValue == "Garden, 2 of 3")
            _TraitChanges.visit(window, nil)
            window.traitOverrides.theme = .material
            _TraitChanges.visit(window, nil)
            window.traitOverrides.theme = .iOSCompatible
            _TraitChanges.visit(window, nil)
            window.layoutIfNeeded()
            wheel.accessibilityIncrement()
            #expect(wheel.accessibilityValue == "3 of 3")
            #expect(rows.selected == [1, 2] && picker.selectedRow(inComponent: 0) == 2)
        }

        @Test func searchScopesAndIconsRetainAccessibilityAcrossAppearanceChanges() throws {
            useTestFonts()
            let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 360, height: 124))
            bar.scopeButtonTitles = ["All", "Available"]
            bar.setShowsScope(true, animated: true)
            bar.showsSearchResultsButton = true
            bar.isSearchResultsButtonSelected = true
            bar.layoutIfNeeded()
            let scope = try #require(bar.subviews.compactMap { $0 as? _SearchScopeBar }.first)
            scope.isAccessibilityElement = true
            scope.accessibilityElements = []
            #expect(!scope.isAccessibilityElement)
            let selected = try #require(scope.accessibilityElements?.last as? UIAccessibilityElement)
            #expect(selected.accessibilityLabel == "Available" && selected.accessibilityActivate())
            #expect(bar.selectedScopeButtonIndex == 1)
            let button = try #require(bar.searchTextField.rightView as? _SearchIconButton)
            let glyph = button.glyphView
            glyph.tintColor = .orange
            #expect(glyph.tintColor == .orange)
            #expect(glyph.sizeThatFits(.zero) == glyph.intrinsicContentSize)
            #expect(bar.positionAdjustment(for: .bookmark) == .zero)
            _TraitChanges.visit(bar, nil)
            bar.overrideUserInterfaceStyle = .dark
            _TraitChanges.visit(bar, nil)
            bar.overrideUserInterfaceStyle = .light
            _TraitChanges.visit(bar, nil)
            #expect(button.isSelected && bar.selectedScopeButtonIndex == 1)
        }

        @Test func tappingTheDimmingViewDismissesAnEmptySearch() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 740))
            window.isHidden = false
            let search = UISearchController(searchResultsController: UIViewController())
            search.searchBar.frame = CGRect(x: 0, y: 80, width: 390, height: 56)
            window.addSubview(search.searchBar)
            defer {
                search.isActive = false
                search.searchBar.resignFirstResponder()
                window.isHidden = true
            }
            search.isActive = true
            window.layoutIfNeeded()
            #expect(search.isActive && !search.showsSearchResultsController)
            let tap = try #require(search.view.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
            tap.state = .ended
            #expect(!search.isActive)
        }

        @Test func eachMaterialUsesTheSameBlurGeometryForBothColorSchemes() {
            let materials: [(UIBlurEffect.Style, UIBlurEffect.Style, UIBlurEffect.Style, CGFloat)] = [
                (.systemUltraThinMaterial, .systemUltraThinMaterialLight, .systemUltraThinMaterialDark, 16),
                (.systemThinMaterial, .systemThinMaterialLight, .systemThinMaterialDark, 20),
                (.systemThickMaterial, .systemThickMaterialLight, .systemThickMaterialDark, 28),
                (.systemChromeMaterial, .systemChromeMaterialLight, .systemChromeMaterialDark, 24)
            ]
            let panel = UIVisualEffectView(effect: nil)
            let content = UIView()
            panel.contentView.addSubview(content)
            for (adaptive, light, dark, radius) in materials {
                for useDark in [true, false] {
                    panel.overrideUserInterfaceStyle = useDark ? .dark : .light
                    let blur = UIBlurEffect(style: adaptive)
                    panel.effect = blur
                    let expected = UIBlurEffect(style: useDark ? dark : light)._material(dark: !useDark)
                    let actual = blur._material(dark: useDark)
                    #expect(actual.radius == radius && actual.radius == expected.radius)
                    #expect(actual.saturation == expected.saturation && actual.tint._isClose(to: expected.tint))
                    #expect(content.superview === panel.contentView)
                }
            }
            panel.effect = nil
            #expect(panel.layer._backdropBlurRadius == 0 && panel.layer._backdropSaturation == 1)
        }
    }
}

extension SharedStateTests {
    @MainActor @Suite struct ControllerAppearancePathTests {
        private final class FontObserver: NSObject, UIFontPickerViewControllerDelegate {
            var cancelled: [ObjectIdentifier] = []
            var picked = 0
            func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) {
                cancelled.append(ObjectIdentifier(viewController))
            }
            func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
                picked += 1
            }
        }

        @Test func standaloneAndEmbeddedFontPickersRouteCancelToTheirOwnDelegate() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 750))
            let observer = FontObserver()
            let config = UIFontPickerViewController.Configuration()
            config.includeFaces = true
            let standalone = UIFontPickerViewController(configuration: config)
            standalone.delegate = observer
            window.rootViewController = standalone
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            let table = try #require(standalone.view.subviews.compactMap { $0 as? UITableView }.first)
            #expect(table.numberOfRows(inSection: 0) == standalone._rowTitles.count)
            if !standalone._rowTitles.isEmpty {
                let first = standalone.tableView(table, cellForRowAt: IndexPath(row: 0, section: 0))
                #expect(first.textLabel?.text?.isEmpty == false && first.textLabel?.font != nil)
            }
            let cancel = try #require(standalone.view.subviews.flatMap { $0.subviews }.compactMap { $0 as? UIButton }
                .first { $0.currentTitle == "Cancel" })
            cancel.sendActions(for: .touchUpInside)
            let embedded = UIFontPickerViewController()
            embedded.delegate = observer
            let navigation = UINavigationController(rootViewController: embedded)
            window.rootViewController = navigation
            window.layoutIfNeeded()
            let item = try #require(embedded.navigationItem.leftBarButtonItem)
            try #require(item.primaryAction != nil)
            item._fire()
            #expect(observer.cancelled == [ObjectIdentifier(standalone), ObjectIdentifier(embedded)])
            #expect(observer.picked == 0 && embedded.selectedFontDescriptor == nil)
        }

        @Test func poppingAnOverflowStackBackToMoreRestoresTheBorrowedControllers() async throws {
            useTestFonts()
            let tabs = UITabBarController()
            let first = UIViewController()
            let second = UIViewController()
            let history = UINavigationController(rootViewController: first)
            history.pushViewController(second, animated: false)
            let pages = (0..<9).map { index in
                let page = UIViewController()
                page.title = "Page \(index)"
                return page
            }
            tabs.viewControllers = pages + [history]
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            window.rootViewController = tabs
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            let more = tabs.moreNavigationController
            let overflow = try #require(more.viewControllers.first)
            tabs.selectedViewController = history
            window.layoutIfNeeded()
            #expect(history.viewControllers.isEmpty && more.topViewController === second)
            _ = more.popToRootViewController(animated: false)
            window.layoutIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(more.topViewController === overflow && more.viewControllers.count == 1)
            #expect(tabs.selectedViewController === more && tabs.selectedIndex == NSNotFound)
            #expect(history.viewControllers == [first, second])
            tabs.selectedIndex = 0
            #expect(tabs.selectedViewController === pages.first)
        }

        @Test func copiedTabAppearancesKeepTheIndicatorOnTheSelectedItem() throws {
            useTestFonts()
            let tabBar = UITabBar(frame: CGRect(x: 0, y: 0, width: 360, height: 60))
            tabBar.traitOverrides.theme = .iOSCompatible
            let first = UITabBarItem(title: "Day", image: nil, tag: 1)
            let second = UITabBarItem(title: "Week", image: nil, tag: 2)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 3)).image { _ in }
            let style = UITabBarAppearance()
            style.selectionIndicatorImage = image
            style.shadowImage = image
            first.standardAppearance = style
            second.standardAppearance = style
            let edited = try #require(first.standardAppearance)
            #expect(edited !== style && edited !== second.standardAppearance)
            tabBar.items = [first, second]
            tabBar.selectedItem = first
            edited.backgroundColor = .blue
            tabBar.layoutIfNeeded()
            #expect(first.standardAppearance?.backgroundColor == .blue)
            #expect(second.standardAppearance?.backgroundColor != .blue)
            #expect(tabBar.selectedItem === first)
            tabBar.selectedItem = second
            tabBar.layoutIfNeeded()
            #expect(tabBar.selectedItem === second)
            #expect(tabBar._effectiveAppearance.selectionIndicatorImage === image)
            tabBar._atScrollEdge = true
            second.scrollEdgeAppearance = style
            second.scrollEdgeAppearance?.backgroundColor = .orange
            #expect(tabBar._effectiveAppearance.backgroundColor == .orange)
            tabBar._atScrollEdge = false
            #expect(tabBar._effectiveAppearance.backgroundColor != .orange)
        }
    }
}
