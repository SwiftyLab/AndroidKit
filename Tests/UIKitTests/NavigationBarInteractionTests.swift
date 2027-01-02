import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct NavigationBarInteractionTests {
        @Test func toolbarRendersSystemButtonsAndAdaptsTheirBadgeGeometry() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 710))
            window.isHidden = false
            defer { window.isHidden = true }
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 40, width: 420, height: 50))
            window.addSubview(toolbar)
            let groups: [[UIBarButtonItem.SystemItem]] = [
                [.refresh, .action, .compose, .reply],
                [.organize, .bookmarks, .search, .camera, .trash],
                [.play, .pause, .rewind, .fastForward],
                [.undo, .redo, .pageCurl, .writingTools]
            ]
            for group in groups {
                let items = group.map { UIBarButtonItem(barButtonSystemItem: $0, target: nil, action: nil) }
                toolbar.setItems(items, animated: false)
                window.layoutIfNeeded()
                for item in items {
                    let button = try #require(item._view as? _BarButton)
                    let glyph = try #require(button.image(for: .normal))
                    #expect(glyph.size.width > 0 && glyph.size.height > 0)
                    #expect(button._isImageItem && button.isDescendant(of: toolbar))
                }
            }
            let item = try #require(toolbar.items?.first)
            let button = try #require(item._view as? _BarButton)
            item.badge = .count(18)
            button.layoutIfNeeded()
            let badge = try #require(button._badgeView)
            #expect(badge.text == "18" && !badge.isDot)
            let wide = badge.bounds.width
            item.badge = .indicator()
            button.layoutIfNeeded()
            #expect(badge.isDot && badge.bounds.width < wide && badge.bounds.width == badge.bounds.height)
            var status = UIBarButtonItem.Badge.string("Ready")
            status.backgroundColor = .blue
            status.foregroundColor = .white
            status.font = .boldSystemFont(ofSize: 11)
            item.badge = status
            button.layoutIfNeeded()
            #expect(item.badge == status && badge.text == "Ready")
            #expect(badge.backgroundColor == .blue && badge.layer.cornerRadius == badge.bounds.height / 2)
            item.badge = .count(0)
            #expect(button._badgeView == nil && badge.superview == nil)
        }

        private final class Renamer: NSObject, UINavigationItemRenameDelegate {
            var endings: [String] = []
            func navigationItem(_ navigationItem: UINavigationItem, didEndRenamingWith title: String) { endings.append(title) }
        }

        @Test func titleTapStartsRenameAndLosingFocusRestoresTheCurrentTitle() throws {
            useTestFonts()
            let root = UIViewController()
            let delegate = Renamer()
            root.navigationItem.title = "Schedule"
            root.navigationItem.renameDelegate = delegate
            let navigation = UINavigationController(rootViewController: root)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 720))
            window.rootViewController = navigation
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            let label = UILabel(frame: CGRect(x: 90, y: 5, width: 180, height: 34))
            label.text = "Schedule"
            navigation.navigationBar.addSubview(label)
            _NavigationItemRename.attach(to: label, item: root.navigationItem)
            let tap = try #require(label.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
            tap.state = .ended
            let field = try #require(navigation.navigationBar.subviews.compactMap { $0 as? _RenameField }.first)
            #expect(field.isFirstResponder && field.text == "Schedule" && label.isHidden)
            field.text = "Unsaved changes"
            _ = field.resignFirstResponder()
            #expect(root.navigationItem.title == "Schedule" && delegate.endings == ["Schedule"])
            #expect(field.superview == nil && !label.isHidden)
        }

        private final class Preview: UIViewController {
            var commands: [String] = []
            override var previewActionItems: [any UIPreviewActionItem] {
                let selected = UIPreviewAction(title: "Pinned", style: .selected) { action, controller in
                    (controller as? Preview)?.commands.append(action.title)
                }
                let remove = UIPreviewAction(title: "Remove", style: .destructive) { action, controller in
                    (controller as? Preview)?.commands.append(action.title)
                }
                return [selected, UIPreviewActionGroup(title: "Edit", style: .default, actions: [remove])]
            }
        }

        private final class PreviewHost: UIViewController, UIViewControllerPreviewingDelegate {
            let detail = Preview()
            var opened: UIViewController?
            func previewingContext(_ previewingContext: any UIViewControllerPreviewing, viewControllerForLocation location: CGPoint) -> UIViewController? {
                location.x > 0 ? detail : nil
            }
            func previewingContext(_ previewingContext: any UIViewControllerPreviewing, commit viewControllerToCommit: UIViewController) {
                opened = viewControllerToCommit
            }
        }

        @Test func previewActionsAndCommitAreRoutedToThePeekedController() throws {
            let host = PreviewHost()
            let context = host.registerForPreviewing(with: host, sourceView: host.view)
            defer { host.unregisterForPreviewing(withContext: context) }
            let interaction = try #require(host.view.interactions.compactMap { $0 as? UIContextMenuInteraction }.first)
            #expect(!context.previewingGestureRecognizerForFailureRelationship.isEnabled)
            let delegate = try #require(interaction.delegate)
            let location = CGPoint(x: 10, y: 30)
            let config = try #require(delegate.contextMenuInteraction(interaction, configurationForMenuAtLocation: location))
            #expect(config._previewProvider?() === host.detail)
            let menu = try #require(config._actionProvider?([]))
            let pin = try #require(menu.children.first as? UIAction)
            let group = try #require(menu.children.last as? UIMenu)
            let remove = try #require(group.children.first as? UIAction)
            #expect(pin.state == .on && remove.attributes.contains(.destructive))
            pin._perform(sender: host)
            remove._perform(sender: host)
            #expect(host.detail.commands == ["Pinned", "Remove"])
            let animator = _ContextMenuAnimator(previewViewController: host.detail)
            delegate.contextMenuInteraction(interaction, willPerformPreviewActionForMenuWith: config, animator: animator)
            #expect(animator.preferredCommitStyle == .pop && host.opened == nil)
            animator.runCompletions()
            #expect(host.opened === host.detail)
        }
    }
}
