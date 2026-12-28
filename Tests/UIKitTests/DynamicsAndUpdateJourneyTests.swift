import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DynamicsAndUpdateJourneyTests {
        @Test func childForcesStartAndStopWithTheParent() {
            let item = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            let gravity = UIGravityBehavior()
            gravity.addItem(item)
            gravity.angle = 0
            gravity.magnitude = 2
            #expect(gravity.gravityDirection == CGVector(dx: 2, dy: 0))
            gravity.setAngle(.pi / 2, magnitude: 1)
            #expect(abs(gravity.angle - .pi / 2) < 0.001 && gravity.magnitude == 1)
            let push = UIPushBehavior()
            push.addItem(item)
            push.setAngle(0, magnitude: 1)
            push.magnitude = 2
            push.angle = .pi / 4
            #expect(abs(push.magnitude - 2) < 0.001 && abs(push.angle - .pi / 4) < 0.001)
            let offset = UIOffset(horizontal: 3, vertical: 2)
            push.setTargetOffsetFromCenter(offset, for: item)
            #expect(push.mode == .continuous && push.targetOffsetFromCenter(for: item) == offset)
            #expect(push.items.first === gravity.items.first)
            let rotation = UIDynamicItemBehavior()
            rotation.addItem(item)
            let parent = UIDynamicBehavior()
            parent.addChildBehavior(gravity)
            parent.addChildBehavior(push)
            parent.addChildBehavior(rotation)
            let animator = UIDynamicAnimator()
            defer { animator.removeAllBehaviors() }
            animator.addBehavior(parent)
            rotation.addAngularVelocity(3, for: item)
            #expect(rotation.angularVelocity(for: item) == 3)
            #expect(animator.behaviors.first === parent && push.dynamicAnimator === animator)
            animator._step(1.0 / 60)
            #expect(item.center.x > 5 && item.center.y > 5)
            #expect(animator.items(in: item.frame).first === item)
            parent.removeChildBehavior(push)
            #expect(push.dynamicAnimator == nil)
            animator.removeBehavior(parent)
            rotation.removeItem(item)
            push.removeItem(item)
            #expect(rotation.items.isEmpty && push.items.isEmpty && animator.behaviors.isEmpty)
        }

        @Test func rotatingAndTranslatingAGroupPreservesSpacing() {
            let left = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            let right = UIView(frame: CGRect(x: 20, y: 0, width: 10, height: 10))
            let pair = UIDynamicItemGroup(items: [left, right])
            #expect(UIDynamicItemGroup().items.isEmpty && pair.items.count == 2)
            #expect(pair.bounds.size == CGSize(width: 30, height: 10))
            #expect(pair.collisionBoundsType == .rectangle && pair.collisionBoundingPath.bounds == pair.bounds)
            pair.center = CGPoint(x: 50, y: 50)
            #expect(left.center.x == 40 && right.center.x == 60)
            pair.transform = CGAffineTransform(rotationAngle: .pi / 2)
            #expect(abs(pair.transform.b - 1) < 0.001 && abs(pair.center.x - 50) < 0.001)
            #expect(abs(left.center.y - 40) < 0.001 && abs(right.center.y - 60) < 0.001)
            let anchor = pair.center
            let axis = CGVector(dx: 1, dy: 0)
            let attachments: [UIAttachmentBehavior] = [
                .init(item: left, attachedTo: right),
                .fixedAttachment(with: left, attachedTo: right, attachmentAnchor: anchor),
                .pinAttachment(with: left, attachedTo: right, attachmentAnchor: anchor),
                .limitAttachment(with: left, offsetFromCenter: .zero, attachedTo: right, offsetFromCenter: .zero),
                .slidingAttachment(with: left, attachedTo: right, attachmentAnchor: anchor, axisOfTranslation: axis)
            ]
            for joint in attachments {
                #expect(joint.attachedBehaviorType == .items && joint.items.count == 2)
            }
            let slider = UIAttachmentBehavior.slidingAttachment(with: pair, attachmentAnchor: anchor, axisOfTranslation: axis)
            #expect(slider.attachedBehaviorType == .anchor && slider.items.first === pair)
            #expect(UIAttachmentBehavior().items.isEmpty && UISnapBehavior().snapPoint == .zero)
        }

        @Test func replaceCollisionEdgesAndConstrainFieldRegions() {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 30))
            let collision = UICollisionBehavior()
            collision.addItem(view)
            collision.setTranslatesReferenceBoundsIntoBoundary(with: .init(top: 1, left: 1, bottom: 1, right: 1))
            #expect(collision.translatesReferenceBoundsIntoBoundary && collision.items.first === view)
            let edge = "edge" as NSString
            collision.addBoundary(withIdentifier: edge, from: .zero, to: view.center)
            #expect(collision.boundary(withIdentifier: edge)?.currentPoint == view.center)
            let replacement = UIBezierPath(rect: view.bounds)
            collision.addBoundary(withIdentifier: edge, for: replacement)
            #expect(collision.boundaryIdentifiers?.count == 1 && collision.boundary(withIdentifier: edge) === replacement)
            collision.removeBoundary(withIdentifier: edge)
            #expect(collision.boundary(withIdentifier: edge) == nil)
            collision.addBoundary(withIdentifier: edge, for: replacement)
            collision.removeAllBoundaries()
            collision.removeItem(view)
            #expect(collision.boundaryIdentifiers == nil && collision.items.isEmpty)
            let inner = UIRegion(radius: 2)
            let outer = UIRegion(radius: 10)
            let ring = outer.byDifference(from: inner)
            #expect(!ring.contains(.zero) && ring.contains(CGPoint(x: 5, y: 0)))
            #expect(!ring.byIntersection(with: inner).contains(.zero))
            #expect(UIRegion(coder: NSCoder())?.contains(.zero) == true)
            let noise = UIFieldBehavior.noiseField(smoothness: 0.2, animationSpeed: 3)
            let turbulence = UIFieldBehavior.turbulenceField(smoothness: 0.2, animationSpeed: 3)
            #expect(noise.smoothness == turbulence.smoothness && turbulence.animationSpeed == 3)
            let field = UIFieldBehavior.field { _, _, _, _, _, _ in CGVector(dx: 1, dy: 0) }
            field.region = ring
            field.addItem(view)
            #expect(field.items.first === view)
            field.removeItem(view)
            #expect(field.items.isEmpty)
        }

        @Test func collectionAnimatorHasNoAttributesWithoutAttachedItems() {
            let animator = UIDynamicAnimator(collectionViewLayout: UICollectionViewFlowLayout())
            let index = IndexPath(item: 0, section: 0)
            #expect(animator.layoutAttributesForCell(at: index) == nil)
            #expect(animator.layoutAttributesForDecorationView(ofKind: "background", at: index) == nil)
            #expect(animator.layoutAttributesForSupplementaryView(ofKind: "header", at: index) == nil)
        }

        private final class Target: SelectorPerforming {
            var calls: [Selector] = []
            func perform(_ selector: Selector, with object: Any?) {
                if object is UIUpdateInfo { calls.append(selector) }
            }
        }

        @Test func frameCallbacksRunInPhaseOrderWithOneUpdateContext() {
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let view = UIView()
            let phases: [UIUpdateActionPhase] = [
                .beforeEventDispatch, .afterEventDispatch, .beforeLowLatencyEventDispatch,
                .afterLowLatencyEventDispatch, .beforeCADisplayLinkDispatch, .afterCADisplayLinkDispatch,
                .beforeCATransactionCommit, .afterCATransactionCommit, .beforeLowLatencyCATransactionCommit,
                .afterLowLatencyCATransactionCommit, .afterUpdateScheduled, .afterUpdateComplete
            ]
            var order: [Int] = []
            let target = Target()
            let link = UIUpdateLink(windowScene: scene) { source, info in
                #expect(source.currentUpdateInfo() === info && UIUpdateInfo.current(for: scene) === info)
                #expect(UIUpdateInfo.current(for: view) === info)
                #expect(info.completionDeadlineTime == info.estimatedPresentationTime)
                #expect(!info.isImmediatePresentationExpected && !info.isLowLatencyEventDispatchConfirmed)
                #expect(!info.isPerformingLowLatencyPhases)
            }
            for (index, phase) in phases.enumerated().reversed() {
                link.addAction(to: phase) { _, _ in order.append(index) }
            }
            link.addAction(target: target, selector: "tick:")
            link.addAction(to: .afterUpdateComplete, target: target, selector: "end:")
            link.isEnabled = true
            CADisplayLink._tick(timestamp: CACurrentMediaTime(), duration: 1.0 / 60)
            link.isEnabled = false
            #expect(order == Array(phases.indices))
            #expect(target.calls == ["tick:", "end:"])
            #expect(link.currentUpdateInfo() == nil && UIUpdateInfo.current(for: scene) == nil)
            let idle: [UIUpdateLink] = [.init(), .init(view: view), .init(windowScene: scene),
                .init(windowScene: scene, actionTarget: target, selector: "tick:"),
                .init(view: view, actionTarget: target, selector: "tick:")]
            #expect(idle.allSatisfy { !$0.isEnabled && $0.currentUpdateInfo() == nil })
        }
    }
}
