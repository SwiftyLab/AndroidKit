import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ContainerSceneFlowTests {
        private func withWindow(_ body: (UIWindow) async throws -> Void) async rethrows {
            useTestFonts()
            let previous = UIApplication._shared
            let animations = UIView.areAnimationsEnabled
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 700))
            window.traitOverrides.horizontalSizeClass = .regular
            window.makeKeyAndVisible()
            defer {
                window.rootViewController?.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIView.setAnimationsEnabled(animations)
                UIApplication._shared = previous
            }
            try await body(window)
        }

        private final class NoQueryBar: UISearchBar {
            override var text: String? {
                get { searchTextField.text.flatMap { $0.isEmpty ? nil : $0 } }
                set { searchTextField.text = newValue }
            }
        }

        private final class Search: UISearchController {
            let input = NoQueryBar(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
            override var searchBar: UISearchBar { input }
        }

        @Test func activatingWithoutAQueryDoesNotCoverContentUntilSearchTextArrives() async {
            await withWindow { window in
                let root = UIViewController()
                window.rootViewController = root
                let results = UIViewController()
                let search = Search(searchResultsController: results)
                search.obscuresBackgroundDuringPresentation = false
                root.view.addSubview(search.searchBar)
                window.layoutIfNeeded()
                search.isActive = true
                #expect(search.searchBar.text == nil)
                #expect(!search.showsSearchResultsController)
                #expect(search.view.superview === window && !search.view.isUserInteractionEnabled)
                search.isActive = false
                search.searchBar.text = "Museum"
                search.isActive = true
                #expect(search.showsSearchResultsController)
                #expect(results.view.superview === search.view && search.view.isUserInteractionEnabled)
                search.isActive = false
                #expect(results.view.superview == nil)
            }
        }

        private final class DefaultBehavior: UISplitViewControllerDelegate {}
        private final class KeepDetail: UISplitViewControllerDelegate {
            var taps = 0
            func targetDisplayModeForAction(in svc: UISplitViewController) -> UISplitViewController.DisplayMode {
                taps += 1
                return .secondaryOnly
            }
        }

        @Test func aModeDelegateCanPinTheCurrentColumnAndRestoreDefaultToggling() async {
            await withWindow { window in
                let split = UISplitViewController(style: .doubleColumn)
                split.preferredDisplayMode = .secondaryOnly
                split.preferredSplitBehavior = .tile
                let detail = UIViewController()
                split.viewControllers = [UIViewController(), detail]
                window.rootViewController = split
                window.layoutIfNeeded()
                let button = split.displayModeButtonItem
                let pin = KeepDetail()
                split.delegate = pin
                for _ in 0..<2 { button.primaryAction?._perform(sender: button) }
                #expect(pin.taps == 2)
                #expect(split.displayMode == .secondaryOnly && !split.isShowing(.primary))
                let defaults = DefaultBehavior()
                split.delegate = defaults
                withExtendedLifetime(defaults) { button.primaryAction?._perform(sender: button) }
                #expect(split.isShowing(.primary) && split.isShowing(.secondary))
                #expect(split.viewController(for: .secondary) === detail)
            }
        }

        @Test func aVisibleToolbarTracksTheTopControllerAndScrollSnappingSurvivesALayoutInvalidation() async throws {
            try await withWindow { window in
                let index = UIViewController()
                index.title = "Public art"
                let list = UIScrollView()
                list.contentSize = CGSize(width: 1024, height: 1800)
                index.view = list
                let nav = UINavigationController(rootViewController: index)
                nav.navigationBar.prefersLargeTitles = true
                nav.setToolbarHidden(false, animated: false)
                window.rootViewController = nav
                window.layoutIfNeeded()
                nav.view.layoutIfNeeded()
                let height = try #require(nav.navigationBar._geometry?.largeFull)
                try #require(height > 4)
                let rest = -list.adjustedContentInset.top
                var target = CGPoint(x: 0, y: rest + height * 0.75)
                nav.navigationBar._geometry = nil
                nav._trackedScrollViewWillEndDragging(list, targetContentOffset: &target)
                #expect(abs(target.y - rest - height) < 0.5)
                let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
                index.setToolbarItems([add], animated: true)
                #expect(nav.toolbar.items?.first === add)
                let detail = UIViewController()
                let share = UIBarButtonItem(barButtonSystemItem: .action, target: nil, action: nil)
                detail.toolbarItems = [share]
                nav.pushViewController(detail, animated: true)
                await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
                #expect(nav.toolbar.items?.first === share)
                nav.popViewController(animated: true)
                await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
                #expect(nav.toolbar.items?.first === add)
            }
        }

        private final class Archive: UIActivity {
            override var activityTitle: String? { "Archive" }
            override func canPerform(withActivityItems activityItems: [Any]) -> Bool { !activityItems.isEmpty }
        }

        @Test func sharingAnImageAloneOffersCopyButAnOpaqueObjectDoesNot() async throws {
            let icon = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in
                UIColor.systemGreen.setFill()
                UIRectFill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
            for item: Any in [icon, NSObject()] {
                try await withWindow { window in
                    let root = UIViewController()
                    window.rootViewController = root
                    let share = UIActivityViewController(activityItems: [item], applicationActivities: [Archive()])
                    root.present(share, animated: false)
                    share._transitionCoordinator?.completeTransition(true)
                    let sheet = try #require(share.presentedViewController as? UIAlertController)
                    sheet._transitionCoordinator?.completeTransition(true)
                    let titles = sheet.actions.compactMap(\.title)
                    #expect(titles.contains("Archive"))
                    #expect(titles.contains("Copy") == (item is UIImage))
                }
            }
        }

        @Test func aPopoverFromADetachedAnchorUsesTheFrontmostWindow() async throws {
            try await withWindow { window in
                let root = UIViewController()
                window.rootViewController = root
                let anchor = UIView(frame: CGRect(x: 20, y: 20, width: 50, height: 40))
                let detail = UIViewController()
                let popover = UIPopoverController(contentViewController: detail)
                popover.present(from: anchor.bounds, in: anchor, permittedArrowDirections: .down, animated: false)
                let current = try #require(detail.popoverPresentationController)
                #expect(current.sourceView === anchor && current.sourceRect == anchor.bounds)
                #expect(root.presentedViewController === detail && popover.isPopoverVisible)
                popover.dismiss(animated: false)
                #expect(!popover.isPopoverVisible)
                detail.modalPresentationStyle = .overCurrentContext
                root.present(detail, animated: false)
                #expect(root.presentedViewController === detail)
                #expect(popover.isPopoverVisible && popover.arrowDirection == .unknown)
                popover.dismiss(animated: false)
                #expect(root.presentedViewController == nil)
            }
        }
    }
}
