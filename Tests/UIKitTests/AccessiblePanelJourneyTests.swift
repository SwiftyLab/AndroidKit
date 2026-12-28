import Foundation
import Symbols
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AccessiblePanelJourneyTests {
        private enum Scale: UITraitDefinition { static var defaultValue: CGFloat? { nil } }
        private enum Score: UITraitDefinition { static var defaultValue: Double { 0 } }
        private enum Limit: UITraitDefinition { static var defaultValue: Double? { nil } }
        private enum Page: UITraitDefinition { static var defaultValue: Int { 0 } }
        private enum Selection: UITraitDefinition { static var defaultValue: Int? { nil } }
        private enum Weight: UITraitDefinition { static var defaultValue: UIFont.Weight { .regular } }
        private enum Rate: UITraitDefinition {
            enum Speed: Double { case normal = 1, fast = 2 }
            static var defaultValue: Speed { .normal }
        }

        @Test func controllerAndViewCanSubscribeAndRemoveLocalOverrides() {
            let controller = UIViewController()
            let panel = UIView()
            controller.view = panel
            let traits: [UITrait] = [Page.self]
            let local = panel.registerForTraitChanges(traits, action: "update:")
            let external = panel.registerForTraitChanges(traits, target: controller, action: "refresh:")
            let first = controller.registerForTraitChanges(traits, action: "refresh:")
            let second = controller.registerForTraitChanges(traits, target: panel, action: "update:")
            var pages: [Int] = []
            let observing = controller.registerForTraitChanges(traits) { (source: UIViewController, _) in
                pages.append(source.traitCollection[Page.self])
            }
            panel.unregisterForTraitChanges(local)
            panel.unregisterForTraitChanges(external)
            controller.unregisterForTraitChanges(first)
            controller.unregisterForTraitChanges(second)
            var overrides = controller.traitOverrides
            overrides[Scale.self] = 2
            overrides[Score.self] = 4.5
            overrides[Limit.self] = 5
            overrides[Page.self] = 1
            overrides[Selection.self] = 2
            overrides[Rate.self] = .fast
            overrides[Weight.self] = .bold
            controller.traitOverrides = overrides
            controller.updateTraitsIfNeeded()
            #expect(overrides[Scale.self] == 2 && overrides[Score.self] == 4.5 && overrides[Limit.self] == 5)
            #expect(overrides[Selection.self] == 2 && overrides[Page.self] == 1)
            #expect(overrides[Rate.self] == .fast && overrides[Weight.self] == .bold)
            controller.unregisterForTraitChanges(observing)
            let observed = pages
            controller.traitOverrides[Page.self] = 2
            controller.updateTraitsIfNeeded()
            #expect(pages == observed && controller.traitOverrides[Page.self] == 2)
        }

        @Test func accessibilityActionsUseConvertedWindowGeometryAndLiveExpansionState() throws {
            let host = try #require(UIWindow(coder: NSCoder()))
            host.frame = CGRect(x: 8, y: 16, width: 300, height: 600)
            let target = UIWindow(frame: CGRect(x: 30, y: 20, width: 300, height: 600))
            let frame = CGRect(x: 100, y: 40, width: 60, height: 40)
            let converted = target.convert(frame, from: host)
            let point = target.convert(frame.origin, from: host)
            #expect(point == converted.origin && host.convert(converted, from: target) == frame)
            let row = UIView(frame: converted)
            target.addSubview(row)
            let path = UIBezierPath(rect: converted)
            row.accessibilityPath = path
            row.accessibilityActivationPoint = point
            row.accessibilityLanguage = "en-US"
            row.accessibilityRespondsToUserInteraction = true
            row.accessibilityNavigationStyle = .combined
            row.accessibilityContainerType = .list
            row.accessibilityTextualContext = .messaging
            row.accessibilityExpandedStatus = .collapsed
            row.accessibilityExpandedStatusBlock = { .expanded }
            #expect(row.accessibilityExpandedStatus == .expanded && row.accessibilityExpandedStatusBlock?() == .expanded)
            row.accessibilityExpandedStatusBlock = nil
            row.observeValue(forKeyPath: "accessibilityExpandedStatus", of: row, change: nil, context: nil)
            #expect(row.accessibilityExpandedStatus == .collapsed && row.accessibilityPath === path)
            #expect(row.accessibilityActivationPoint == point && row.accessibilityLanguage == "en-US")
            #expect(row.accessibilityNavigationStyle == .combined && row.accessibilityRespondsToUserInteraction)
            #expect(row.accessibilityContainerType == .list && row.accessibilityTextualContext == .messaging)
        }

        @Test func scrollingMaintainsIndependentEdgeAndIndicatorSettings() throws {
            let backdrop = try #require(UIBackgroundExtensionView(coder: NSCoder()))
            let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 120))
            backdrop.addSubview(scroll)
            scroll.contentSize = CGSize(width: 500, height: 120)
            scroll.leftEdgeEffect.style = .soft
            scroll.rightEdgeEffect.style = .hard
            #expect(scroll.leftEdgeEffect.style == .soft && scroll.rightEdgeEffect.style == .hard)
            let insets = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
            scroll.scrollIndicatorInsets = insets
            scroll.withScrollIndicatorsShown { scroll.contentOffset.x = 70 }
            #expect(scroll.contentOffset.x == 70 && scroll.scrollIndicatorInsets == insets)
            #expect(scroll.visibleSize == scroll.bounds.size && scroll.bounces && !scroll.isZoomAnimating)
            let stepper = UIStepper(frame: CGRect(x: 0, y: 0, width: 96, height: 36))
            stepper.autorepeat = false
            stepper.value = 5
            let touch = UITouch()
            touch.view = stepper
            touch._location = CGPoint(x: 72, y: 12)
            #expect(stepper.beginTracking(touch, with: nil))
            let pressed = stepper.value
            touch._location.x = 200
            #expect(stepper.continueTracking(touch, with: nil))
            touch._location.x = 72
            #expect(stepper.continueTracking(touch, with: nil))
            stepper.endTracking(touch, with: nil)
            #expect(pressed != 5 && pressed == stepper.value)
        }

        @Test func archivedEffectsCanBeReplacedWithoutLosingTheContent() throws {
            let coder = NSCoder()
            let surface = try #require(UIVisualEffectView(coder: coder))
            let caption = UILabel()
            surface.contentView.addSubview(caption)
            let effects: [UIVisualEffect?] = [
                UIVisualEffect(coder: coder), UIBlurEffect(coder: coder), UIVibrancyEffect(coder: coder),
                UIGlassEffect(coder: coder), UIVibrancyEffect(), UIVibrancyEffect(blurEffect: UIBlurEffect()),
                UIVibrancyEffect(blurEffect: UIBlurEffect(), style: .secondaryLabel)
            ]
            for effect in effects {
                let next = try #require(effect)
                surface.effect = next
                #expect(surface.effect === next && caption.superview === surface.contentView)
            }
            let base = try #require(UIMotionEffect(coder: coder))
            let tilt = try #require(UIInterpolatingMotionEffect(coder: coder))
            #expect(tilt.type == UIInterpolatingMotionEffect().type && base.keyPathsAndRelativeValues(forViewerOffset: .zero) == nil)
            UIView.beginAnimations("reveal", context: nil)
            UIView.setAnimationDelegate(surface)
            UIView.setAnimationWillStart("begin:")
            UIView.setAnimationDidStop("end:")
            UIView.setAnimationDuration(0)
            UIView.setAnimationStart(Date())
            UIView.setAnimationDelay(0)
            UIView.setAnimationCurve(.easeInOut)
            UIView.setAnimationRepeatCount(0)
            UIView.setAnimationRepeatAutoreverses(false)
            UIView.setAnimationBeginsFromCurrentState(true)
            UIView.setAnimationTransition(.flipFromLeft, for: surface, cache: false)
            surface.anchorPoint = CGPoint(x: 0, y: 0.5)
            UIView.commitAnimations()
            #expect(surface.anchorPoint == CGPoint(x: 0, y: 0.5))
            surface.layer.removeAllAnimations()
        }

        @Test func symbolCompletionIdentifiesTheSourceAndHighlightedImage() {
            let small = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 12)).image { _ in }
            let large = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 30)).image { _ in }
            let view = UIImageView(image: small, highlightedImage: small)
            view.highlightedImage = large
            view.isHighlighted = true
            #expect(view.sizeThatFits(.zero) == large.size && view.imageDynamicRange == .standard)
            func play(_ effect: some DiscreteSymbolEffect & SymbolEffect) {
                var completed = false
                view.addSymbolEffect(effect, animated: false) { result in
                    completed = result.sender === view && result.effect is BounceSymbolEffect && result.isFinished
                }
                #expect(completed)
                view.removeSymbolEffect(ofType: effect, animated: false)
            }
            play(BounceSymbolEffect.bounce)
            view.setSymbolImage(large, contentTransition: .replace)
            #expect(view.image === large && UISymbolContentTransition(coder: NSCoder()) == nil)
            #expect(NSDataAsset().data.isEmpty)
        }
    }
}
