import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct MenuListEdgeTests {
        @MainActor private final class PreviewDelegate: NSObject, UITableViewDelegate {
            var tapped: IndexPath?
            var events: [String] = []

            func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath,
                           point: CGPoint) -> UIContextMenuConfiguration? {
                tapped = indexPath
                return UIContextMenuConfiguration(identifier: nil, previewProvider: {
                    self.events.append("fallback")
                    return UIViewController()
                }) { _ in
                    UIMenu(children: [UIAction(title: "Details") { _ in self.events.append("action") }])
                }
            }

            func tableView(_ tableView: UITableView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
                guard let tapped, let cell = tableView.cellForRow(at: tapped) else { return nil }
                let parameters = UIPreviewParameters()
                parameters.visiblePath = UIBezierPath(rect: cell.bounds)
                return UITargetedPreview(view: cell, parameters: parameters)
            }

            func tableView(_ tableView: UITableView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                           animator: any UIContextMenuInteractionCommitAnimating) {
                #expect(animator.previewViewController == nil)
                events.append("commit")
                animator.addCompletion { self.events.append("finished") }
            }
        }

        @Test func tappingALiftedRowPreviewCommitsThroughTheTableDelegate() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 680))
            window.isHidden = false
            defer {
                _ = _MenuPresentation.dismissAll(in: window, animated: false)
                window.isHidden = true
            }
            let table = UITableView(frame: CGRect(x: 0, y: 100, width: 380, height: 150), style: .plain)
            let model = EditableTableModel(["First", "Second", "Third"])
            let delegate = PreviewDelegate()
            table.rowHeight = 50
            table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
            table.dataSource = model
            table.delegate = delegate
            window.addSubview(table)
            window.layoutIfNeeded()
            let row = IndexPath(row: 1, section: 0)
            let cell = try #require(table.cellForRow(at: row))
            let interaction = try #require(table.contextMenuInteraction)
            #expect(interaction._presentWithoutTouch(asControlMenu: false))
            #expect(delegate.tapped == row)
            let presentation = try #require(interaction._presentation)
            let now = CACurrentMediaTime()
            CALayer._advanceAnimations(to: now + 1)
            let preview = try #require(presentation.preview)
            #expect(preview.cornerRadius == 13 && preview.hiddenSource === cell)
            let detail = preview.view
            let touch = UITouch(id: ScrollTouchDriver.newID())
            touch.window = window
            touch.view = presentation
            touch._location = detail.convert(CGPoint(x: detail.bounds.midX, y: detail.bounds.midY), to: window)
            presentation.touchesBegan([touch], with: nil)
            presentation.touchesEnded([touch], with: nil)
            CALayer._advanceAnimations(to: now + 2)
            #expect(delegate.events == ["commit", "finished"])
            #expect(interaction._presentation == nil)
        }

        @Test func shortcutsAndNestedMenuEntriesSurviveRebuildingASelectionMenu() throws {
            useTestFonts()
            let host = UIViewController()
            let command = UIKeyCommand(input: "m", modifierFlags: .command, action: "move:")
            host.addKeyCommand(command)
            host.addKeyCommand(command)
            #expect(_KeyCommandRouter.commands(of: host).filter { $0 === command }.count == 1)
            host.removeKeyCommand(command)
            #expect(!_KeyCommandRouter.commands(of: host).contains { $0 === command })

            let action = UIAction(title: "Marked", state: .on) { _ in }
            let parent = UIMenu(title: "Items", children: [action])
            let root = UIMenu(children: [parent])
            let builder = _MenuBuilder(system: UIMenuSystem(), root: root)
            let nested = UIMenu(title: "Move to", children: [command])
            builder.insertChild(nested, atEndOfMenu: parent.identifier)
            let menu = try #require(builder.menu(for: parent.identifier))
            #expect(menu.children.map(\.title) == ["Marked", "Move to"])
            #expect(parent.children.count == 1)
            let preferences = UIMenuDisplayPreferences()
            preferences.maximumNumberOfTitleLines = 3
            menu.displayPreferences = preferences
            let panel = _MenuPanelView(menu: menu)
            let rows = panel.scrollView.subviews.flatMap(\.subviews).compactMap { $0 as? _MenuRowView }
            let marked = try #require(rows.first { $0.titleLabel.text == "Marked" })
            #expect(marked.titleLabel.numberOfLines == 3)
            let mark = try #require(marked.leadingGlyph ?? marked.trailingGlyph)
            mark.frame = CGRect(x: 0, y: 0, width: 18, height: 18)
            let image = UIGraphicsImageRenderer(size: mark.bounds.size).image { _ in mark.draw(mark.bounds) }
            #expect(image.cgImage?.bitmap.pixels.contains(where: { $0 != 0 }) == true)
        }

        private final class Tile: UIView {
            override var canBecomeFocused: Bool { true }
        }

        @Test func movingFocusWithinAVisibleBandFinishesAnimationsOnlyOnce() async throws {
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
            let first = Tile(frame: CGRect(x: 8, y: 10, width: 90, height: 40))
            let second = Tile(frame: CGRect(x: 8, y: 90, width: 90, height: 40))
            host.addSubview(first)
            host.addSubview(second)
            let visible = host.focusItems(in: CGRect(x: 0, y: 80, width: 320, height: 80))
            #expect(visible.count == 1 && visible.first === second)
            _ = try #require(UIFocusDebugger.checkFocusability(for: second) as? NSObject)

            var events: [String] = []
            let coordinator = UIFocusAnimationCoordinator()
            coordinator.addCoordinatedAnimations(nil) { events.append("ready") }
            coordinator._run()
            coordinator.addCoordinatedFocusingAnimations({ _ in events.append("enter") }, completion: { events.append("done") })
            coordinator.addCoordinatedUnfocusingAnimations({ _ in events.append("leave") })
            UIView.performWithoutAnimation { coordinator._run() }
            coordinator._run()
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(events == ["ready", "leave", "enter", "done"])
        }
    }
}
