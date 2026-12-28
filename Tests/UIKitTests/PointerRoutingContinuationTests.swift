import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PointerRoutingContinuationTests {
        private final class TransparentWindow: UIWindow {
            override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        }

        @Test func aPointerWithNoHitViewStaysWithItsOriginalWindowAfterMovingOutside() {
            let window = TransparentWindow(frame: CGRect(x: 10, y: 20, width: 140, height: 180))
            window.isHidden = false
            defer { window.isHidden = true }
            let router = _TouchRouter()
            let begin = PlatformTouch(id: 4, phase: .began, x: 40, y: 76, timestamp: 1)
            let end = PlatformTouch(id: 4, phase: .ended, x: 600, y: 120, timestamp: 2)
            var routed = [UITouch]()
            for sample in [begin, end] {
                router.handle([sample], windows: [window], scale: 2) { event in
                    guard let pointer = event.allTouches?.first else { return }
                    routed.append(pointer)
                    #expect(pointer.window === window && pointer.view == nil)
                    window.sendEvent(event)
                }
            }
            #expect(routed.count == 2 && routed.first === routed.last)
            #expect(routed.last?.phase == .ended)
            #expect(routed.last?.previousLocation(in: nil) == CGPoint(x: 10, y: 18))
            #expect(routed.last?.location(in: nil) == CGPoint(x: 290, y: 40))
        }

        private final class ProtectedScrollView: UIScrollView {
            var allow = false
            var recipients = [UIView]()
            override func touchesShouldBegin(_ touches: Set<UITouch>, with event: UIEvent?, in view: UIView) -> Bool {
                recipients.append(view)
                return allow
            }
        }

        private final class Card: UIView {
            var began = 0
            var ended = 0
            override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { began += touches.count }
            override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { ended += touches.count }
        }

        @Test func scrollVetoSuppressesTheEntireTouchSequenceAndAllowsTheNextTap() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
            window.isHidden = false
            defer { window.isHidden = true }
            let scroller = ProtectedScrollView(frame: window.bounds)
            scroller.delaysContentTouches = false
            let card = Card(frame: CGRect(x: 16, y: 26, width: 110, height: 80))
            window.addSubview(scroller)
            scroller.addSubview(card)
            window.layoutIfNeeded()
            let router = _TouchRouter()
            func tap(_ id: Int) {
                let start = PlatformTouch(id: id, phase: .began, x: 60, y: 60, timestamp: Double(id))
                let end = PlatformTouch(id: id, phase: .ended, x: 60, y: 60, timestamp: Double(id) + 0.1)
                for sample in [start, end] {
                    router.handle([sample], windows: [window], scale: 1) { window.sendEvent($0) }
                }
            }
            tap(1)
            #expect(scroller.recipients.first === card)
            #expect(card.began == 0 && card.ended == 0)
            scroller.allow = true
            tap(2)
            #expect(card.began == 1 && card.ended == 1)
        }

        @Test func overlappingBottomElementsUseTheDeepestExtentWhenScrolling() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 360))
            let scroll = UIScrollView(frame: window.bounds)
            scroll.contentSize = CGSize(width: 240, height: 900)
            window.addSubview(scroll)
            let elements = [CGFloat(32), 68].map { height in
                let overlay = UIView(frame: CGRect(x: 0, y: window.bounds.height - height, width: 240, height: height))
                window.addSubview(overlay)
                let edge = UIScrollEdgeElementContainerInteraction()
                edge.scrollView = scroll
                overlay.addInteraction(edge)
                return overlay
            }
            func bottom() -> CGFloat? {
                _ScrollEdgeEffects.extents(for: scroll).first { $0.0 == .bottom }?.1
            }
            #expect(bottom() == 68)
            scroll.contentOffset.y = 180
            #expect(bottom() == 68)
            elements.last?.isHidden = true
            #expect(bottom() == 32)
            elements.first?.removeFromSuperview()
            #expect(bottom() == nil)
        }

        @Test func aDragActivatesTheInnermostSpringTargetAndResetsWhenMovingAway() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 380))
            window.isHidden = false
            defer { window.isHidden = true }
            let group = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 220))
            let card = UIView(frame: CGRect(x: 20, y: 24, width: 120, height: 60))
            window.addSubview(group)
            group.addSubview(card)
            var activations = 0
            let outer = UISpringLoadedInteraction { _, _ in activations += 1 }
            let inner = UISpringLoadedInteraction()
            group.addInteraction(outer)
            card.addInteraction(inner)
            let source = UIDragInteraction()
            let session = _DragSession(interaction: source, window: window, location: card.center)
            let loading = session.springLoading
            defer { loading.reset() }
            loading.update(session: session)
            #expect(loading.interaction === inner && !card.subviews.isEmpty)
            loading.activate()
            #expect(activations == 0)
            session.windowLocation = CGPoint(x: 130, y: 170)
            loading.update(session: session)
            #expect(loading.interaction === outer)
            loading.activate()
            loading.activate()
            #expect(activations == 1)
            session.windowLocation = CGPoint(x: 270, y: 350)
            loading.update(session: session)
            #expect(loading.interaction == nil)
            withExtendedLifetime(source) {}
        }
    }
}
