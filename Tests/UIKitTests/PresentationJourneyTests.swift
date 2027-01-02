import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct PresentationJourneyTests {
    @Test func zoomDismissalRecoversWhenTheSourceThumbnailDisappears() async {
        let library = UIViewController(), detail = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = library
        window.isHidden = false
        defer { window.isHidden = true }
        let thumbnail = UIView(frame: CGRect(x: 24, y: 160, width: 80, height: 80))
        library.view.addSubview(thumbnail)
        window.layoutIfNeeded()
        detail.modalPresentationStyle = .overFullScreen
        detail.view.layer.cornerRadius = 6
        detail.view.clipsToBounds = false
        let options = UIViewController.Transition.ZoomOptions()
        options.dimmingColor = .black
        var alignments = 0, requests = 0
        options.alignmentRectProvider = { [weak detail] context in
            #expect(context.sourceView === thumbnail && context.zoomedViewController === detail)
            alignments += 1
            return thumbnail.frame
        }
        detail.preferredTransition = .zoom(options: options, sourceViewProvider: { [weak detail] context in
            #expect(context.sourceViewController === library && context.zoomedViewController === detail)
            requests += 1
            return thumbnail
        })
        await withCheckedContinuation { done in
            UIView.performWithoutAnimation {
                library.present(detail, animated: true) { done.resume() }
            }
        }
        #expect(alignments == 1 && requests == 1)
        #expect(detail.view.transform == .identity && !detail.view.clipsToBounds)
        thumbnail.removeFromSuperview()
        await withCheckedContinuation { done in
            UIView.performWithoutAnimation {
                detail.dismiss(animated: true) { done.resume() }
            }
        }
        #expect(alignments == 1 && requests == 2)
        #expect(library.presentedViewController == nil && detail.view.window == nil)
        #expect(detail.view.transform == .identity && detail.view.alpha == 1)
        #expect(detail.view.layer.cornerRadius == 6 && !detail.view.clipsToBounds)
        detail.preferredTransition = nil
        #expect(detail.transitioningDelegate == nil)
    }

    @Test func replacingASplitPaneWithABottomOverlayRespectsPreferredSizes() {
        let container = UIArrangementViewController()
        container.view.frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let editor = UIViewController(), inspector = UIViewController()
        inspector.preferredContentSize = CGSize(width: 500, height: 260)
        container.setViewController(editor, for: .primary)
        container.setViewController(inspector, for: .secondary)
        var split = UISplitArrangement.split.axes(.horizontal)
        var main = split.defaultViewProperties
        main.width.preferred = .fractional(0.6)
        main.layoutPriority = 2
        split.setViewProperties(main, for: .primary)
        var side = split.defaultViewProperties
        side.width.preferred = .intrinsic
        side.layoutPriority = 1
        split.setViewProperties(side, for: .secondary)
        container.updateArrangement(split)
        #expect(editor.view.frame.width == 600 && inspector.view.frame.width == 400)
        #expect(inspector.view.frame.minX == editor.view.frame.maxX)
        var overlay = UIOverlayArrangement.overlay.axes(.vertical)
        var panel = overlay.defaultViewProperties
        panel.edge = .bottom
        overlay.setViewProperties(panel, for: .secondary)
        container.updateArrangement(overlay)
        #expect(editor.view.frame == container.view.bounds)
        #expect(inspector.view.frame == CGRect(x: 0, y: 540, width: 1000, height: 260))
        #expect(container.state(for: .secondary)?.splitAxis == .vertical)
        let palette = UIViewController()
        palette.preferredContentSize = CGSize(width: 100, height: 180)
        container.setViewController(palette, for: .secondary, animated: true)
        #expect(inspector.parent == nil && inspector.view.superview == nil)
        #expect(palette.view.frame.minY == 620 && palette.arrangementViewController === container)
        container.setViewController(nil, for: .secondary)
        #expect(container.state(for: .secondary) == nil && palette.parent == nil)
    }

    @Test func searchResultsRemainBelowTheBarWhenTheSafeAreaChanges() {
        useTestFonts()
        let results = UITableViewController(style: .plain)
        let search = UISearchController(searchResultsController: results)
        let container = UISearchContainerViewController(searchController: search)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = container
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        #expect(container.searchController === search && results.parent === container)
        #expect(search.searchBar.window === window && results.view.window === window)
        #expect(results.view.frame.minY == search.searchBar.frame.maxY)
        container.additionalSafeAreaInsets.top = 32
        container.view.setNeedsLayout()
        window.layoutIfNeeded()
        #expect(search.searchBar.frame.minY == container.view.safeAreaInsets.top)
        #expect(results.view.frame.minY == search.searchBar.frame.maxY && results.view.frame.maxY == 800)
        let display = UISearchDisplayController(searchBar: UISearchBar(), contentsController: results)
        display.displaysSearchBarInNavigationBar = true
        #expect(display.searchContentsController === results)
        #expect(display.navigationItem?.titleView === display.searchBar)
        display.displaysSearchBarInNavigationBar = false
        #expect(display.navigationItem == nil && results.navigationItem.titleView == nil)
    }

    @Test func memoryWarningTraversesHiddenTabsStacksAndPresentedControllersOnce() {
        final class Screen: UIViewController {
            var warnings = 0
            override func didReceiveMemoryWarning() { warnings += 1 }
        }
        let old = UIApplication._shared
        let application = UIApplication()
        UIApplication._shared = application
        let root = Screen(), detail = Screen(), hidden = Screen(), modal = Screen()
        let nav = UINavigationController(rootViewController: root)
        nav.pushViewController(detail, animated: false)
        let tabs = UITabBarController()
        tabs.viewControllers = [nav, hidden]
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        defer {
            window.isHidden = true
            UIApplication._shared = old
        }
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        modal.preferredTransition = .crossDissolve
        #expect(modal.modalTransitionStyle == .crossDissolve)
        detail.present(modal, animated: false)
        UIViewController._broadcastMemoryWarning()
        #expect([root, detail, hidden, modal].map(\.warnings) == [1, 1, 1, 1])
        modal.dismiss(animated: false)
        UIViewController._broadcastMemoryWarning()
        #expect([root, detail, hidden, modal].map(\.warnings) == [2, 2, 2, 1])
    }

    @Test func viewLoadingPropertiesAndLegacyLayoutGuidesFollowContainment() {
        final class Card: UIViewController {
            @ViewLoading var heading: UILabel
            @ViewLoading var expanded = false
            var loads = 0
            override func viewDidLoad() {
                super.viewDidLoad()
                loads += 1
                heading = UILabel()
                view.addSubview(heading)
            }
        }
        let card = Card()
        #expect(!card.isViewLoaded)
        card.heading.text = "Preview"
        card.expanded = true
        #expect(card.isViewLoaded && card.loads == 1 && card.expanded)
        let nav = UINavigationController(rootViewController: card)
        let tabs = UITabBarController()
        tabs.viewControllers = [nav]
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = tabs
        window.isHidden = false
        defer { window.isHidden = true }
        let top = card.topLayoutGuide
        let bottom = card.bottomLayoutGuide
        let panel = UIView()
        panel.translatesAutoresizingMaskIntoConstraints = false
        card.view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: top.bottomAnchor),
            panel.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            panel.leadingAnchor.constraint(equalTo: card.view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: card.view.trailingAnchor),
        ])
        window.layoutIfNeeded()
        #expect(top.length == card.view.safeAreaInsets.top && bottom.length == card.view.safeAreaInsets.bottom)
        #expect(panel.frame.minY == top.length && panel.frame.maxY == card.view.bounds.height - bottom.length)
        tabs.isTabBarHidden = true
        nav.setNavigationBarHidden(true, animated: false)
        window.layoutIfNeeded()
        #expect(card.topLayoutGuide.length == 0 && card.bottomLayoutGuide.length == 0)
        #expect(panel.frame == card.view.bounds)
    }
}
}
