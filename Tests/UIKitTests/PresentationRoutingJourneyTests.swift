import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PresentationRoutingJourneyTests {
        @Test func presentationForwardsSizeAndFocusToItsPresentedChild() {
            let presentation = UIPresentationController()
            let child = presentation.presentedViewController
            let size = CGSize(width: 420, height: 640)
            let styles = [UITraitUserInterfaceStyle.self]
            let local = presentation.registerForTraitChanges(styles, action: "update:")
            let external = presentation.registerForTraitChanges(styles, target: child, action: "refresh:")
            presentation.unregisterForTraitChanges(local)
            presentation.unregisterForTraitChanges(external)
            #expect(presentation.shouldPresentInFullscreen && presentation.adaptivePresentationStyle == .none)
            #expect(presentation.size(forChildContentContainer: child, withParentContainerSize: size) == size)
            presentation.systemLayoutFittingSizeDidChange(forChildContentContainer: child)
            let transition = _TransitionContext(sizeTransitionIn: UIWindow())
            let coordinator: any UIViewControllerTransitionCoordinator = transition
            presentation.willTransition(to: UITraitCollection(userInterfaceStyle: .dark), with: coordinator)
            #expect(coordinator.animate(alongsideTransition: { _ in child.preferredContentSize = size }))
            let interaction = UIPercentDrivenInteractiveTransition()
            interaction.pause()
            #expect(presentation.focusItemContainer == nil && presentation.parentFocusEnvironment === child)
            #expect(presentation.preferredFocusEnvironments.first === child && presentation.contains(presentation))
            let context = UIFocusUpdateContext()
            presentation.setNeedsFocusUpdate()
            #expect(presentation.shouldUpdateFocus(in: context))
            presentation.didUpdateFocus(in: context, with: UIFocusAnimationCoordinator())
            presentation.updateFocusIfNeeded()
        }

        @Test func sceneAndPopoverShareTheSameDestinationAndAnchor() throws {
            let name = "JourneyStationRoutes"
            UIStoryboard.register(name: name, initialViewControllerIdentifier: "board") { definition in
                definition.viewController("board") { UIViewController() }
                definition.viewController("map") { UIViewController() }
                definition.segue("showMap", from: "board", to: "map")
                definition.unwindSegue("back", from: "map", action: "returnToBoard:")
            }
            defer { UIStoryboard.unregister(name: name) }
            let storyboard = UIStoryboard(name: name, bundle: nil)
            let initial: UIViewController? = storyboard.instantiateInitialViewController(creator: { UIViewController(coder: $0) })
            let board = try #require(initial)
            let map = storyboard.instantiateViewController(withIdentifier: "map")
            #expect(UIStoryboard().instantiateInitialViewController() == nil && UIStoryboardSegue().identifier == nil)
            IBRuntime.disableAutomaticScrollViewInsets(board)
            let item = UIBarButtonItem(title: "Map", style: .plain, target: nil, action: nil)
            let tap = UITapGestureRecognizer()
            IBRuntime.connectSegue(item, key: "showMap", from: board)
            IBRuntime.connectSegue(tap, key: "showMap", from: board)
            #expect(item.target != nil && item.action != nil)
            var performed = false
            let segue = UIStoryboardPopoverSegue(identifier: "location", source: board, destination: map) { performed = true }
            #expect(segue.popoverController.contentViewController === map)
            segue.perform()
            #expect(performed && segue.popoverController === segue.popoverController)
            let popover = UIPopoverController()
            popover.contentViewController = map
            #expect(popover.contentViewController === map)
            let anchor = try #require(UIPopoverBackgroundView(coder: NSCoder()))
            anchor.frame = CGRect(x: 12, y: 16, width: 24, height: 28)
            board.view.addSubview(anchor)
            let source: any UIPopoverPresentationControllerSourceItem = anchor
            #expect(source.frame(in: board.view) == anchor.frame)
            let scroll = UIScrollView()
            board.setContentScrollView(scroll)
            #expect(board.contentScrollView(for: .top) === scroll && board.contentScrollView(for: .bottom) === scroll)
            let styles: [UIViewController.Transition] = [.coverVertical, .flipHorizontal, .partialCurl,
                                                        .zoom(sourceBarButtonItemProvider: { _ in item })]
            for style in styles {
                map.preferredTransition = style
                #expect(map.preferredTransition === style)
            }
            let context = UIViewController.Transition.ZoomOptions.InteractionContext(
                location: anchor.center, velocity: CGVector(dx: 3, dy: 5), willBegin: true
            )
            #expect(context.location == anchor.center && context.velocity.dy == 5 && context.willBegin)
        }

        @Test func archivedContainersRebuildTheirSearchAndLayoutChildren() throws {
            let coder = NSCoder()
            let arrangement = try #require(UIArrangementViewController(coder: coder))
            let search = try #require(UISearchContainerViewController(coder: coder))
            let other = UISearchContainerViewController(nibName: nil, bundle: nil)
            #expect(search.searchController !== other.searchController)
            let pages = UIPageViewController(nibName: nil, bundle: nil)
            arrangement.setViewController(search, for: .primary)
            arrangement.setViewController(pages, for: .secondary)
            arrangement.updateArrangement(.overlay)
            #expect(arrangement.viewController(for: .primary) === search)
            arrangement.updateArrangement(.split)
            #expect(arrangement.viewController(for: .secondary) === pages)
            let display = UISearchDisplayController()
            display.isActive = false
            #expect(!display.isActive)
            #expect(UINavigationController().interactiveContentPopGestureRecognizer == nil)
            let colors = try #require(UIColorPickerViewController(coder: coder))
            #expect(colors.selectedColor == .white)
            let bar = UITabBarAppearance(coder: coder)
            let item = UITabBarItemAppearance(coder: coder)
            item.focused.iconColor = .red
            bar.inlineLayoutAppearance = item
            #expect(bar.inlineLayoutAppearance.focused.iconColor == .red)
            item.configureWithDefault(for: .inline)
            #expect(item.focused.iconColor == UITabBarItemAppearance().focused.iconColor)
        }

        @Test func destructiveActionsPreserveIndicesAcrossAnchorChanges() throws {
            let coder = NSCoder()
            let alert = try #require(UIAlertView(coder: coder))
            alert.title = "Remove ticket?"
            let index = alert.addButton(withTitle: "Keep")
            alert.dismiss(withClickedButtonIndex: index, animated: false)
            #expect(alert.title == "Remove ticket?" && !alert.isVisible)
            let empty = try #require(UIActionSheet(coder: coder))
            #expect(empty.numberOfButtons == 0)
            let sheet = UIActionSheet(title: "Ticket", delegate: nil, cancelButtonTitle: "Keep", destructiveButtonTitle: "Remove")
            sheet.title = alert.title
            #expect(sheet.title == alert.title && sheet.numberOfButtons == 2)
            #expect(sheet.buttonTitle(at: sheet.destructiveButtonIndex) == "Remove")
            #expect(sheet.buttonTitle(at: sheet.cancelButtonIndex) == "Keep" && sheet.buttonTitle(at: 2) == nil)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let tab = UITabBar(), toolbar = UIToolbar()
            window.addSubview(tab)
            window.addSubview(toolbar)
            sheet.show(from: tab)
            sheet.show(from: toolbar)
            sheet.show(from: toolbar.bounds, in: toolbar, animated: false)
            #expect(!sheet.isVisible)
            if _topPresentingController() == nil {
                sheet.show(from: UIBarButtonItem(), animated: false)
            }
            sheet.dismiss(withClickedButtonIndex: sheet.cancelButtonIndex, animated: false)
            #expect(!sheet.isVisible)
        }

        @Test func previewRoutesToTheSelectedControllerWithoutSubmittingAttribution() throws {
            let url = try #require(URL(string: "https://example.org/departures"))
            let link = UIEventAttribution(sourceIdentifier: 7, destinationURL: url, sourceDescription: "Ticket", purchaser: "Metro")
            #expect(link.sourceIdentifier == 7 && link.destinationURL == url && link.reportEndpoint == nil)
            #expect(link.purchaser == "Metro" && UIEventAttribution().sourceIdentifier == 0)
            let preview = UIPreviewAction(title: link.sourceDescription, style: .default) { action, target in
                target.title = action.title
            }
            let group = UIPreviewActionGroup(title: link.purchaser, style: .default, actions: [preview])
            let target = try #require(UICloudSharingController(coder: NSCoder()))
            preview.handler(preview, target)
            #expect(target.title == "Ticket" && group.title == "Metro")
            let interaction = UIPreviewInteraction(view: target.view)
            interaction.cancel()
            #expect(interaction.view === target.view && UIPreviewInteraction().view == nil)
        }
    }
}
