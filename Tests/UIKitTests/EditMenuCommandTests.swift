import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct EditMenuCommandTests {
        private final class Delegate: NSObject, UIEditMenuInteractionDelegate {
            var label = "Favorite"
            var target = CGRect(x: 50, y: 90, width: 30, height: 20)
            var invocations: [String] = []
            func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                                     suggestedActions: [UIMenuElement]) -> UIMenu? {
                let action = UIAction(title: label, attributes: .keepsMenuPresented) { [weak self] action in
                    self?.invocations.append(action.title)
                }
                return UIMenu(children: [action])
            }
            func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
                target
            }
        }

        @Test func editingCommandsCanMoveReloadAndStayOpenUntilEscape() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 700))
            window.isHidden = false
            defer { _MenuPresentation.dismissAll(in: window, animated: false); window.isHidden = true }
            let editor = UIView(frame: window.bounds)
            window.addSubview(editor)
            let delegate = Delegate()
            let interaction = UIEditMenuInteraction(delegate: delegate)
            editor.addInteraction(interaction)
            interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: delegate.target.origin))
            let bar = try #require(_EditMenuView.active.last { !$0.isDismissing })
            #expect(bar.visibleTitles == ["Favorite"])
            let original = bar.frame
            delegate.target.origin.y += 250
            interaction.updateVisibleMenuPosition(animated: true)
            #expect(bar.frame.minY > original.minY)
            delegate.label = "Unfavorite"
            interaction.reloadVisibleMenu()
            #expect(bar.visibleTitles == ["Unfavorite"])
            let bounds = try #require(bar.frameOfItem(titled: delegate.label))
            let touch = UITouch(id: 5)
            touch.window = window
            touch._location = CGPoint(x: bounds.midX, y: bounds.midY)
            let event = UIEvent()
            bar.touchesBegan([touch], with: event)
            bar.touchesMoved([touch], with: event)
            bar.touchesCancelled([touch], with: event)
            #expect(delegate.invocations.isEmpty)
            bar.touchesBegan([touch], with: event)
            bar.touchesEnded([touch], with: event)
            #expect(delegate.invocations == ["Unfavorite"] && !bar.isDismissing)
            #expect(bar.accessibilityPerformEscape() && bar.isDismissing)
            let arrow = try #require(_EditMenuArrowView(coder: NSCoder()))
            arrow.frame = CGRect(x: 0, y: 0, width: 16, height: 8)
            let image = UIGraphicsImageRenderer(size: arrow.bounds.size).image { _ in arrow.draw(arrow.bounds) }
            #expect(image.size == arrow.bounds.size)
        }

        @Test func paletteAndInlineTilesRouteActionsAfterMenuReplacement() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 720))
            window.isHidden = false
            defer { _MenuPresentation.dismissAll(in: window, animated: false); window.isHidden = true }
            var actions: [String] = []
            func command(_ title: String) -> UIAction {
                UIAction(title: title, attributes: .keepsMenuPresented) { action in actions.append(action.title) }
            }
            let amber = command("Amber"), green = command("Green")
            amber.state = .on
            let palette = UIMenu(options: [.displayAsPalette, .singleSelection], children: [amber, green])
            let tile = command("Print")
            tile.image = UIImage(systemName: "plus")
            let inline = UIMenu(options: .displayInline, preferredElementSize: .medium, children: [tile])
            let menu = UIMenu(children: [palette, inline])
            let preview = _MenuPreview(view: UIView(), size: CGSize(width: 120, height: 72), origin: nil,
                                       cornerRadius: 8, backgroundColor: .white, hiddenSource: nil)
            let presentation = _MenuPresentation(menu: menu, in: window, sourceRect: .zero, preview: preview, dims: true)
            presentation.present(in: window)
            presentation.layoutIfNeeded()
            let panel = try #require(presentation.panel)
            let surface = try #require(panel.scrollView.subviews.compactMap { $0 as? _MenuTouchSurface }.first)
            let tiles = surface.subviews.compactMap { $0 as? _MenuTileView }
            let selection = try #require(tiles.first { $0.accessibilityLabel == "Green" })
            #expect(selection.accessibilityActivate())
            #expect(amber.state == .off && green.state == .on && actions == ["Green"])
            presentation.replaceMenu(UIMenu(children: [command("Refresh")]))
            let row = try #require(surface.subviews.compactMap { $0 as? _MenuRowView }.first)
            let touch = UITouch(id: 12)
            touch.window = window
            touch._location = row.convert(CGPoint(x: row.bounds.midX, y: row.bounds.midY), to: window)
            let event = UIEvent()
            surface.touchesBegan([touch], with: event)
            surface.touchesMoved([touch], with: event)
            surface.touchesCancelled([touch], with: event)
            #expect(row.accessibilityActivate() && actions.last == "Refresh")
            presentation.touchesBegan([touch], with: event)
            presentation.touchesCancelled([touch], with: event)
            #expect(!presentation.isDismissing)
            #expect(presentation.accessibilityPerformEscape() && presentation.isDismissing)
        }
    }
}
