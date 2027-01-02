import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ContainerRestorationJourneyTests {
        private final class PreviewProvider: NSObject, UIViewControllerPreviewingDelegate {
            func previewingContext(_ context: any UIViewControllerPreviewing, commit controller: UIViewController) {}
            func previewingContext(_ context: any UIViewControllerPreviewing, viewControllerForLocation point: CGPoint) -> UIViewController? { nil }
        }

        private final class Pane: UIViewController {
            var forwardedSize: CGSize?
            var forwardedTraits: UITraitCollection?
            override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
                forwardedSize = size
            }
            override func willTransition(to traits: UITraitCollection, with coordinator: any UIViewControllerTransitionCoordinator) {
                forwardedTraits = traits
            }
        }

        @Test func restoringTabAndSplitContainersRetainsTheSelectedNavigationStack() throws {
            let coder = NSCoder()
            let tabs = try #require(UITabBarController(coder: coder))
            let root = UIViewController()
            let nav = UINavigationController(rootViewController: root)
            let feed = UITab(title: "News", image: nil, identifier: "news") { _ in nav }
            let group = UITabGroup(title: "Saved", image: nil, identifier: "saved") { _ in UIViewController() }
            #expect(UITabGroup().children.isEmpty && UITab().title.isEmpty)
            tabs.tabs = [feed, group]
            tabs.selectedTab = feed
            tabs.loadViewIfNeeded()
            let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in }
            feed.image = image
            #expect(feed.title == "News" && feed.image === image)
            #expect(tabs.selectedViewController === nav)
            let sidebar = tabs.sidebar
            sidebar.reconfigureItem(for: feed)
            sidebar.scroll(to: .tab(feed), animated: false)
            #expect(!sidebar.isAvailable && tabs.selectedTab === feed)
            let bar = try #require(UITabBar(coder: coder))
            let item = UITabBarItem(title: group.title, image: nil, tag: 1)
            item.scrollEdgeAppearance = UITabBarAppearance()
            bar.items = [item]
            bar.beginCustomizingItems([item])
            #expect(!bar.isCustomizing && bar.endCustomizing(animated: false))
            #expect(bar.items?.first?.scrollEdgeAppearance != nil)
            let split = try #require(UISplitViewController(coder: coder))
            #expect(UISplitViewController.DisplayMode.allVisible == .oneBesideSecondary)
            #expect(UISplitViewController.DisplayMode.primaryHidden == .secondaryOnly)
            #expect(UISplitViewController.DisplayMode.primaryOverlay == .oneOverSecondary)
            let detail = UIViewController()
            nav.collapseSecondaryViewController(detail, for: split)
            #expect(nav.topViewController === detail)
            let separated = nav.separateSecondaryViewController(for: split)
            #expect(separated === detail && nav.topViewController === root)
            #expect(tabs.selectedViewController === nav)
        }

        @Test func childReceivesContainerSizeAndAppearanceBeforeRestorationFinishes() {
            let parent = UIViewController(), pane = Pane()
            parent.addChild(pane)
            parent.view.addSubview(pane.view)
            pane.didMove(toParent: parent)
            parent.focusGroupIdentifier = "feed"
            parent.restoresFocusAfterTransition = false
            #expect(!pane.isMovingToParent && parent.contains(pane))
            #expect(parent.focusItemContainer === parent.view && parent.focusGroupIdentifier == "feed")
            #expect(!parent.restoresFocusAfterTransition)
            let transition = _TransitionContext(container: parent.view, from: parent, to: pane,
                                                fromView: parent.view, toView: pane.view, animated: false,
                                                style: .custom, animator: nil, interactor: nil)
            let size = CGSize(width: 500, height: 320)
            let traits = UITraitCollection(horizontalSizeClass: .compact)
            parent.viewWillTransition(to: size, with: transition)
            parent.willTransition(to: traits, with: transition)
            parent.preferredContentSizeDidChange(forChildContentContainer: pane)
            parent.systemLayoutFittingSizeDidChange(forChildContentContainer: pane)
            parent.updateViewConstraints()
            #expect(pane.forwardedSize == size && pane.forwardedTraits === traits)
            parent.modalPresentationStyle = .formSheet
            parent.modalPresentationCapturesStatusBarAppearance = true
            parent.automaticallyAdjustsScrollViewInsets = false
            parent.interactionActivityTrackingBaseName = "Reading"
            #expect(parent.disablesAutomaticKeyboardDismissal && parent.modalPresentationCapturesStatusBarAppearance)
            #expect(!parent.automaticallyAdjustsScrollViewInsets && !parent.performsActionsWhilePresentingModally)
            let state = NSCoder()
            parent.encodeRestorableState(with: state)
            parent.decodeRestorableState(with: state)
            parent.applicationFinishedRestoringState()
            #expect(parent.interactionActivityTrackingBaseName == "Reading")
            let action = Selector("closeReader:")
            #expect(!parent.canPerformUnwindSegueAction(action, from: pane, withSender: pane))
            #expect(parent.forUnwindSegueAction(action, from: pane, withSender: nil) == nil)
            let preview = PreviewProvider()
            let context = parent.registerForPreviewing(with: preview, sourceView: pane.view)
            #expect(context.sourceView === pane.view)
            parent.unregisterForPreviewing(withContext: context)
            let accessory = parent.registerSceneAccessory(UISceneAccessory())
            #expect(!accessory.isAvailable)
            parent.unregisterSceneAccessory(accessory)
            parent.contentUnavailableConfiguration = UIContentUnavailableConfiguration.empty()
            #expect(parent.contentUnavailableConfiguration != nil)
            parent.contentUnavailableConfiguration = nil
            #expect(parent.contentUnavailableConfiguration == nil && pane.parent === parent)
        }

        @Test func orientationAndPointerPreferencesStayUnlockedAcrossRotation() {
            let controller = UIViewController()
            let before = controller.interfaceOrientation
            let preferred = controller.preferredInterfaceOrientationForPresentation
            #expect(controller.shouldAutorotate && controller.shouldAutomaticallyForwardRotationMethods())
            controller.willRotate(to: preferred, duration: 0)
            controller.willAnimateRotation(to: preferred, duration: 0)
            controller.didRotate(from: before)
            UIViewController.attemptRotationToDeviceOrientation()
            controller.setNeedsUpdateOfPrefersInterfaceOrientationLocked()
            controller.setNeedsUpdateOfPrefersPointerLocked()
            controller.setNeedsUpdateOfVerticalBarConfiguration()
            #expect(controller.rotatingHeaderView() == nil && controller.rotatingFooterView() == nil)
            #expect(controller.childForInterfaceOrientationLock == nil && !controller.prefersInterfaceOrientationLocked)
            #expect(controller.childViewControllerForPointerLock == nil && !controller.prefersPointerLocked)
            #expect(controller.childForPreferredVerticalBarBehavior == nil && controller.preferredVerticalBarBehavior == .automatic)
        }

        @Test func searchControllerRestoresTheStackedSearchBarAndFadesInTheOverlay() throws {
            let search = try #require(UISearchController(coder: NSCoder()))
            let initial = UISearchController(nibName: nil, bundle: nil)
            #expect(search.searchBarPlacement == .stacked && initial.searchBarPlacement == .stacked)
            search.dimsBackgroundDuringPresentation = false
            search.showsSearchResultsController = true
            #expect(!search.obscuresBackgroundDuringPresentation && !search.dimsBackgroundDuringPresentation)
            #expect(search.showsSearchResultsController && search.searchSuggestions?.isEmpty != false)
            let container = UIView()
            let context = _TransitionContext(container: container, from: initial, to: search,
                                             fromView: initial.view, toView: search.view, animated: false,
                                             style: .custom, animator: search, interactor: nil)
            #expect(search.transitionDuration(using: context) == 0.25)
            UIView.performWithoutAnimation { search.animateTransition(using: context) }
            #expect(search.view.superview === container && search.view.alpha == 1 && initial.view.alpha == 0)
        }
    }
}
