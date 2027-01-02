import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LayoutAndEventJourneyTests {
        @Test func installingAndRemovingAGuideChangesItsCoordinateSpace() throws {
            let owner = UIView(frame: CGRect(x: 0, y: 0, width: 160, height: 120))
            let guide = try #require(UILayoutGuide(coder: NSCoder()))
            guide.identifier = "caption"
            guide.owningView = owner
            #expect(owner.layoutGuides.contains(guide) && !guide.hasAmbiguousLayout)
            let width = guide.widthAnchor.constraint(equalTo: owner.widthAnchor, multiplier: 0.5, constant: 4)
            let constraints = [
                guide.leadingAnchor.constraint(equalToSystemSpacingAfter: owner.leadingAnchor, multiplier: 1),
                guide.topAnchor.constraint(equalTo: owner.topAnchor, constant: 12),
                guide.heightAnchor.constraint(equalToConstant: 24), width
            ]
            NSLayoutConstraint.activate(constraints)
            owner.layoutIfNeeded()
            #expect(guide.frame(in: owner) == guide.layoutFrame)
            #expect(abs(guide.layoutFrame.width - 84) < 0.001)
            #expect(width.firstItem === guide && width.firstAttribute == .width && width.secondItem === owner)
            #expect(NSLayoutConstraint().secondAnchor == nil)
            let horizontal = guide.constraintsAffectingLayout(for: .horizontal)
            #expect(horizontal.contains(width))
            let gap = owner.leadingAnchor.anchorWithOffset(to: guide.leadingAnchor)
            #expect(gap.constraint(lessThanOrEqualToConstant: 40).relation == .lessThanOrEqual)
            let lower = [
                guide.leftAnchor.constraint(greaterThanOrEqualTo: owner.leftAnchor, constant: 0),
                guide.leftAnchor.constraint(greaterThanOrEqualToSystemSpacingAfter: owner.leftAnchor, multiplier: 1),
                guide.topAnchor.constraint(greaterThanOrEqualToSystemSpacingBelow: owner.topAnchor, multiplier: 1),
                guide.widthAnchor.constraint(greaterThanOrEqualTo: owner.widthAnchor, multiplier: 0.4),
                guide.widthAnchor.constraint(greaterThanOrEqualTo: owner.widthAnchor, multiplier: 0.4, constant: 3)
            ]
            let upper = [
                guide.rightAnchor.constraint(lessThanOrEqualTo: owner.rightAnchor, constant: 0),
                guide.rightAnchor.constraint(lessThanOrEqualToSystemSpacingAfter: owner.leftAnchor, multiplier: 10),
                guide.topAnchor.constraint(lessThanOrEqualToSystemSpacingBelow: owner.topAnchor, multiplier: 2),
                guide.widthAnchor.constraint(lessThanOrEqualTo: owner.widthAnchor, multiplier: 0.9, constant: 1)
            ]
            #expect(lower.allSatisfy { $0.relation == .greaterThanOrEqual })
            #expect(upper.allSatisfy { $0.relation == .lessThanOrEqual })
            NSLayoutConstraint.deactivate(constraints)
            guide.owningView = nil
            #expect(guide.frame(in: owner) == nil)
            #expect(NSLayoutAnchor<AnyObject>(coder: NSCoder()) == nil)
        }

        @Test func stackExposesArrangedBaselinesAndAdjustedPriorities() {
            let first = UILabel()
            let last = UILabel()
            let stack = UIStackView(arrangedSubviews: [first, last])
            stack.axis = .vertical
            #expect(stack.forFirstBaselineLayout === first && stack.forLastBaselineLayout === last)
            var priority = UILayoutPriority.defaultHigh
            priority -= 1
            #expect(priority < .defaultHigh && UILayoutPriority.defaultHigh - priority == 1)
            priority += 2
            #expect(priority == 1 + UILayoutPriority.defaultHigh)
            #expect(UIView.layoutFittingExpandedSize.width > UIView.layoutFittingCompressedSize.width)
        }

        @Test func pointerHistoryAndGestureFiltering() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 160))
            let view = UIView(frame: window.bounds)
            window.addSubview(view)
            let recognizer = try #require(UIGestureRecognizer(coder: NSCoder()))
            view.addGestureRecognizer(recognizer)
            let touch = UITouch()
            touch.view = view
            touch.window = window
            touch.type = .indirectPointer
            touch._location = CGPoint(x: 40, y: 20)
            touch._previousLocation = CGPoint(x: 24, y: 10)
            touch._gestureRecognizers = [recognizer]
            let event = UIEvent()
            event._touches = [touch]
            #expect(event.type == .touches && event.subtype == .none && event.buttonMask == .primary)
            #expect(event.modifierFlags == _KeyCommandRouter.modifierFlags)
            #expect(event.touches(for: window) == [touch] && event.touches(for: view) == [touch])
            #expect(event.touches(for: recognizer) == [touch] && touch.gestureRecognizers?.first === recognizer)
            #expect(event.coalescedTouches(for: touch) == [touch] && event.predictedTouches(for: touch) == [])
            #expect(touch.preciseLocation(in: view) == touch._location)
            #expect(touch.precisePreviousLocation(in: view) == touch.previousLocation(in: nil))
            #expect(touch.maximumPossibleForce == 1 && touch.majorRadiusTolerance > 0 && touch.rollAngle == 0)
            #expect(touch.estimatedProperties.isEmpty && touch.estimatedPropertiesExpectingUpdates.isEmpty)
            #expect(touch.estimationUpdateIndex == nil)
            recognizer.touchesBegan([touch], with: event)
            recognizer.touchesEstimatedPropertiesUpdated([touch])
            recognizer.ignore(touch, for: event)
            recognizer.touchesEnded([touch], with: event)
            recognizer.removeTarget(nil, action: nil)
            #expect(recognizer.numberOfTouches == 0 && recognizer.location(ofTouch: 0, in: view) == .zero)
            #expect(recognizer.buttonMask.isEmpty && UIGestureRecognizer.State.recognized == .ended)
            let swipe = UISwipeGestureRecognizer()
            swipe.touchesEnded([touch], with: event)
            #expect(swipe.state != .recognized)
        }

        @Test func keyPressAndHoverCapabilities() {
            let hover = UIHoverGestureRecognizer()
            #expect(hover.zOffset == 0 && hover.rollAngle == 0 && hover.altitudeAngle == .pi / 2)
            #expect(hover.azimuthAngle(in: nil) == 0 && hover.azimuthUnitVector(in: nil) == CGVector(dx: 1, dy: 0))
            let press = UIPress(phase: .began, type: .select, timestamp: 1, key: UIKey(), responder: nil, window: nil)
            let event = UIPressesEvent()
            event._presses = [press]
            event._modifierFlags = .shift
            #expect(press.force == 1 && press.gestureRecognizers == nil && UIKey(coder: NSCoder()) == nil)
            #expect(event.type == .presses && event.allPresses == [press] && event.modifierFlags == .shift)
            hover.pressesBegan([press], with: event)
            hover.pressesChanged([press], with: event)
            hover.ignore(press, for: event)
            hover.pressesEnded([press], with: event)
            hover.pressesCancelled([press], with: event)
            #expect(event.presses(for: hover).isEmpty)
            let pinch = UIPinchGestureRecognizer()
            pinch.scale = 2
            let rotation = UIRotationGestureRecognizer()
            rotation.rotation = 1
            #expect(pinch.scale == 2 && rotation.rotation == 1 && rotation.velocity == 0)
        }

        @Test func timingCurvesAreCopiedWithoutStartingAnAnimator() throws {
            let spring = UISpringTimingParameters(duration: 1, bounce: 0.2)
            let impulse = CGVector(dx: 1, dy: 2)
            let moving = UISpringTimingParameters(duration: 1, bounce: 0.1, initialVelocity: impulse)
            #expect(moving.initialVelocity == impulse && spring.initialVelocity == .zero)
            #expect(spring.cubicTimingParameters == nil && spring.copy(with: nil) as? UISpringTimingParameters === spring)
            #expect(UISpringTimingParameters().initialVelocity == .zero && UISpringTimingParameters(coder: NSCoder()) != nil)
            let curve = try #require(UICubicTimingParameters(coder: NSCoder()))
            #expect((curve.copy(with: nil) as? UICubicTimingParameters)?.animationCurve == curve.animationCurve)
            let animator = UIViewPropertyAnimator(duration: 2, controlPoint1: curve.controlPoint1, controlPoint2: curve.controlPoint2)
            #expect(animator.duration == 2 && animator.delay == 0 && !animator.isReversed)
            #expect(animator.fractionComplete == 0 && UIViewPropertyAnimator().state == .inactive)
        }
    }
}
