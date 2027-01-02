import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DynamicBehaviorInteractionTests {
        private final class Ball: UIView {
            override var collisionBoundsType: UIDynamicItemCollisionBoundsType { .ellipse }
        }

        @Test func removingAForcePreservesBodiesStillOwnedByOtherBehaviors() {
            let left = Ball(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
            let right = Ball(frame: CGRect(x: 20, y: 0, width: 24, height: 24))
            let target = UIView(frame: CGRect(x: 100, y: 60, width: 20, height: 20))
            let items = [left, right]
            let animator = UIDynamicAnimator()
            defer { animator.removeAllBehaviors() }
            let collisions = UICollisionBehavior(items: items)
            let properties = UIDynamicItemBehavior(items: items)
            let tether = UIAttachmentBehavior(item: left, attachedTo: right)
            let spring = UISnapBehavior(item: target, snapTo: target.center)
            let gust = UIFieldBehavior.noiseField(smoothness: 0.5, animationSpeed: 1)
            gust.region = UIRegion(radius: 100).byIntersection(with: UIRegion(size: CGSize(width: 150, height: 150)))
            gust.strength = 0.01
            gust.addItem(left)
            gust.addItem(right)
            let push = UIPushBehavior(items: [left], mode: .continuous)
            push.pushDirection = CGVector(dx: 0.01, dy: 0)
            let gravity = UIGravityBehavior(items: items)
            let group = UIDynamicBehavior()
            for behavior in [collisions, properties, tether, gust, push] as [UIDynamicBehavior] {
                group.addChildBehavior(behavior)
            }
            animator.addBehavior(group)
            animator.addBehavior(spring)
            animator.addBehavior(gravity)
            animator._step(1.0 / 120)
            animator.removeBehavior(gravity)
            let bounds = CGRect(x: -100, y: -100, width: 500, height: 500)
            #expect(animator.items(in: bounds).count == 3)
            animator.removeBehavior(spring)
            #expect(animator.items(in: bounds).count == 2)
            #expect(animator.items(in: bounds).allSatisfy { $0 === left || $0 === right })
            animator.removeBehavior(group)
            #expect(properties.linearVelocity(for: left) == .zero && properties.angularVelocity(for: right) == 0)
            #expect(animator.items(in: bounds).isEmpty)
        }

        @Test func twoBodySpringConservesTheMidpointAndConvertsToARigidLink() {
            let left = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
            let right = UIView(frame: CGRect(x: 100, y: 0, width: 20, height: 20))
            let spring = UIAttachmentBehavior(item: left, offsetFromCenter: UIOffset(horizontal: 2, vertical: 0),
                                              attachedTo: right, offsetFromCenter: UIOffset(horizontal: -2, vertical: 0))
            #expect(spring.length == 96)
            spring.length = 64
            spring.frequency = 2
            spring.damping = 0.7
            let animator = UIDynamicAnimator()
            defer { animator.removeAllBehaviors() }
            animator.addBehavior(spring)
            animator._step(1.0 / 12)
            #expect(left.center.x > 10 && right.center.x < 110)
            #expect(abs((left.center.x + right.center.x) / 2 - 60) < 0.01)
            spring.frequency = 0
            animator._step(0.5)
            #expect(abs(right.center.x - left.center.x - 68) < 1)
        }

        @Test func aContinuousPushKeepsAnAnchoredAnimatorAwakeUntilDeactivated() {
            let item = UIView(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
            let properties = UIDynamicItemBehavior(items: [item])
            properties.isAnchored = true
            let push = UIPushBehavior(items: [item], mode: .continuous)
            push.pushDirection = CGVector(dx: 1, dy: 0)
            let animator = UIDynamicAnimator()
            defer { animator.removeAllBehaviors() }
            animator.addBehavior(properties)
            animator.addBehavior(push)
            for _ in 0..<24 { animator._step(1.0 / 60) }
            #expect(animator.isRunning && item.center == CGPoint(x: 12, y: 12))
            push.active = false
            for _ in 0..<24 { animator._step(1.0 / 60) }
            #expect(!animator.isRunning)
        }

        @Test func combinedTiltEffectsAddAtTheSameKeyPath() {
            let horizontal = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
            let vertical = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongVerticalAxis)
            for effect in [horizontal, vertical] {
                effect.minimumRelativeValue = -10
                effect.maximumRelativeValue = 10
            }
            let group = UIMotionEffectGroup()
            group.motionEffects = [horizontal, vertical]
            let values = group.keyPathsAndRelativeValues(forViewerOffset: UIOffset(horizontal: 0.5, vertical: 1))
            #expect(values?["center.x"] as? CGFloat == 15)
            let balanced = group.keyPathsAndRelativeValues(forViewerOffset: UIOffset(horizontal: -1, vertical: 1))
            #expect(balanced?["center.x"] as? CGFloat == 0)
        }
    }
}

extension SharedStateTests.DynamicBehaviorInteractionTests {
    @Test func aSpringWithAFixedAnchorPullsTheOnlyBodyBackWithoutChangingItsHeight() {
        let animator = UIDynamicAnimator()
        defer { animator.removeAllBehaviors() }
        let vacant = UISnapBehavior()
        animator.addBehavior(vacant)
        #expect(animator.items(in: CGRect(x: 0, y: 0, width: 300, height: 300)).isEmpty)
        let item = UIView(frame: CGRect(x: 120, y: 10, width: 20, height: 20))
        let anchor = CGPoint(x: 30, y: 20)
        let spring = UIAttachmentBehavior(item: item, attachedToAnchor: anchor)
        #expect(spring.length == 100)
        spring.length = 40
        spring.frequency = 2
        spring.damping = 0.8
        animator.addBehavior(spring)
        let start = item.center
        for _ in 0..<6 { animator._step(1.0 / 120) }
        #expect(item.center.x < start.x && item.center.x > anchor.x)
        #expect(abs(item.center.y - start.y) < 0.001)
        #expect(spring.anchorPoint == anchor && spring.items.count == 1)
        animator.removeBehavior(spring)
        #expect(animator.items(in: CGRect(x: 0, y: 0, width: 300, height: 300)).isEmpty)
    }

    private final class Contacts: NSObject, UICollisionBehaviorDelegate {
        var began = [String]()
        var ended = [String]()
        func collisionBehavior(_ behavior: UICollisionBehavior, beganContactFor item: any UIDynamicItem,
                               withBoundaryIdentifier identifier: (any NSCopying)?, at p: CGPoint) {
            if let name = identifier as? NSString { began.append(name as String) }
        }
        func collisionBehavior(_ behavior: UICollisionBehavior, endedContactFor item: any UIDynamicItem,
                               withBoundaryIdentifier identifier: (any NSCopying)?) {
            if let name = identifier as? NSString { ended.append(name as String) }
        }
    }

    @Test func aNamedBoundaryReportsOnlyTheBeginningAndEndOfContact() {
        let animator = UIDynamicAnimator()
        defer { animator.removeAllBehaviors() }
        let ball = Ball(frame: CGRect(x: 60, y: 30, width: 20, height: 20))
        let collision = UICollisionBehavior(items: [ball])
        let contacts = Contacts()
        collision.collisionDelegate = contacts
        collision.addBoundary(withIdentifier: "floor" as NSString, from: CGPoint(x: 0, y: 50), to: CGPoint(x: 150, y: 50))
        animator.addBehavior(collision)
        collision._reportContacts(animator)
        collision._reportContacts(animator)
        #expect(contacts.began == ["floor"] && contacts.ended.isEmpty)
        ball.center.y = 15
        animator.updateItem(usingCurrentState: ball)
        collision._reportContacts(animator)
        collision._reportContacts(animator)
        #expect(contacts.ended == contacts.began)
    }
}
