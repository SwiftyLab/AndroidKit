import Foundation
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PointerHoverAndPreviewTests {
        @MainActor private final class PointerEvents: NSObject, UIPointerInteractionDelegate, UIToolTipInteractionDelegate {
            var states: [String] = []
            func pointerInteraction(_ interaction: UIPointerInteraction, willEnter region: UIPointerRegion,
                                    animator: any UIPointerInteractionAnimating) {
                animator.addAnimations { self.states.append("enter") }
                animator.addCompletion { if $0 { self.states.append("entered") } }
            }
            func pointerInteraction(_ interaction: UIPointerInteraction, willExit region: UIPointerRegion,
                                    animator: any UIPointerInteractionAnimating) {
                animator.addAnimations { self.states.append("exit") }
                animator.addCompletion { if $0 { self.states.append("exited") } }
            }
            func toolTipInteraction(_ interaction: UIToolTipInteraction, configurationAt point: CGPoint) -> UIToolTipConfiguration? {
                UIToolTipConfiguration(toolTip: "Open item", in: CGRect(x: 0, y: 0, width: 90, height: 32))
            }
        }

        @Test func platformHoverAnchorsTipsAboveTheBottomEdgeAndWheelEventsScrollTheContainer() throws {
            useTestFonts()
            let old = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            let host = _AppHost(app: app, platform: HeadlessPlatform())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
            window.makeKeyAndVisible()
            let router = _HoverRouter.shared
            router._reset()
            defer {
                router._reset()
                window.isHidden = true
                UIApplication._shared = old
            }
            let scroll = UIScrollView(frame: window.bounds)
            scroll.contentSize = CGSize(width: 320, height: 800)
            window.addSubview(scroll)
            let tile = UIView(frame: CGRect(x: 10, y: 360, width: 90, height: 32))
            let image = UIImageView(frame: tile.bounds)
            image.image = UIImage(systemName: "plus")
            tile.addSubview(image)
            scroll.addSubview(tile)
            let log = PointerEvents()
            tile.addInteraction(UIPointerInteraction(delegate: log))
            let tips = UIToolTipInteraction()
            tips.delegate = log
            tile.addInteraction(tips)
            window.layoutIfNeeded()
            let scale = UIScreen.main.scale
            let x = Float(42 * scale), y = Float(376 * scale)
            host.platformHover(PlatformHover(phase: .entered, x: x, y: y, timestamp: 1))
            tile.hoverStyle = UIHoverStyle(effect: .automatic, shape: .capsule)
            router.showToolTip()
            let tip = try #require(router.toolTipView)
            #expect(tip.text == "Open item" && tip.frame.maxY <= tile.frame.minY)
            #expect(log.states == ["enter", "entered"])
            host.platformHover(PlatformHover(phase: .exited, x: x, y: y, timestamp: 2))
            #expect(log.states == ["enter", "entered", "exit", "exited"])
            #expect(router.toolTipView == nil)
            #expect(host.platformScroll(PlatformScroll(x: x, y: y, vertical: -1, timestamp: 3)))
            #expect(scroll.contentOffset.y == 64)
            #expect(host.platformScroll(PlatformScroll(x: x, y: y, vertical: 1, timestamp: 4)))
            #expect(scroll.contentOffset == .zero)
        }

        @MainActor private final class Preview: NSObject, UIContextMenuInteractionDelegate {
            let page = UIViewController()
            var events: [String] = []

            func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                        configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
                UIContextMenuConfiguration(identifier: nil, previewProvider: { self.page }) { _ in
                    UIMenu(title: "", children: [UIAction(title: "Open") { _ in self.events.append("action") }])
                }
            }
            func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                        animator: (any UIContextMenuInteractionAnimating)?) {
                animator?.addAnimations { self.events.append("display") }
            }
            func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                        willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                                        animator: any UIContextMenuInteractionCommitAnimating) {
                if animator.previewViewController === page { events.append("commit") }
                animator.addAnimations { self.events.append("open") }
                animator.addCompletion { self.events.append("done") }
            }
            func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
                                        animator: (any UIContextMenuInteractionAnimating)?) {
                animator?.addAnimations { self.events.append("end") }
                animator?.addCompletion { self.events.append("removed") }
            }
        }

        @Test func previewTapCommitsTheProvidedControllerAfterDismissingTheMenu() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.isHidden = false
            defer {
                _ = _MenuPresentation.dismissAll(in: window, animated: false)
                window.isHidden = true
            }
            let card = UIView(frame: CGRect(x: 20, y: 50, width: 220, height: 90))
            window.addSubview(card)
            let delegate = Preview()
            let menu = UIContextMenuInteraction(delegate: delegate)
            card.addInteraction(menu)
            #expect(menu._presentWithoutTouch(asControlMenu: false))
            let presentation = try #require(menu._presentation)
            #expect(presentation.preview?.view === delegate.page.view)
            #expect(presentation.preview?.size == CGSize(width: 368, height: 350))
            #expect(!menu._presentWithoutTouch(asControlMenu: false))
            let now = CACurrentMediaTime()
            CALayer._advanceAnimations(to: now + 1)
            presentation.previewTapped?()
            CALayer._advanceAnimations(to: now + 2)
            #expect(delegate.events == ["display", "commit", "end", "removed", "open", "done"])
            #expect(menu._presentation == nil)
            #expect(!_MenuPresentation.active.contains { $0 === presentation })
        }
    }
}
