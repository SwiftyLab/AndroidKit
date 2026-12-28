import Foundation
import QuartzCore
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor private final class PropertyTraceView: UIView {
    var didUpdate: () -> Void = {}
    override func updateProperties() { didUpdate() }
}

private struct InsetTileProvider: UIShapeProvider {
    let inset: CGFloat
    func resolve(in context: UIShape.ResolutionContext) -> UIShape.Resolved {
        context.contentShape.inset(by: inset)
    }
}

extension SharedStateTests {
    @MainActor @Suite struct HierarchyViewEdgeTests {
        @Test func pendingPropertyChangesAreCoalescedAndApplyInHierarchyOrder() {
            let card = PropertyTraceView()
            let panel = PropertyTraceView()
            let label = PropertyTraceView()
            card.addSubview(panel)
            panel.addSubview(label)
            card.layoutIfNeeded()
            var order: [String] = []
            card.didUpdate = { order.append("card") }
            panel.didUpdate = { order.append("panel") }
            label.didUpdate = { order.append("label") }
            for view in [label, panel, card, label, card] { view.setNeedsUpdateProperties() }
            _PropertyUpdates.flush()
            #expect(order == ["card", "panel", "label"])
            _PropertyUpdates.flush()
            #expect(order.count == 3)
            panel.setNeedsUpdateProperties()
            _PropertyUpdates.flush()
            #expect(order == ["card", "panel", "label", "panel"])
        }

        @Test func replacingTrackedConstraintsPreservesSharedRulesAndRetiresRemovedRules() {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 260))
            let guide = UITrackingLayoutGuide()
            root.addLayoutGuide(guide)
            let badge = UIView()
            badge.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(badge)
            let bottom = guide.bottomAnchor.constraint(equalTo: root.bottomAnchor)
            NSLayoutConstraint.activate([
                guide.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                guide.widthAnchor.constraint(equalToConstant: 80),
                guide.heightAnchor.constraint(equalToConstant: 40), bottom,
                badge.topAnchor.constraint(equalTo: root.topAnchor),
                badge.leadingAnchor.constraint(equalTo: root.leadingAnchor)
            ])
            root.layoutIfNeeded()
            let near = badge.widthAnchor.constraint(equalToConstant: 32)
            let away = badge.widthAnchor.constraint(equalToConstant: 72)
            let height = badge.heightAnchor.constraint(equalToConstant: 26)
            let edges: NSDirectionalRectEdge = [.bottom, .leading]
            #expect(guide.constraints(activeWhenNearEdge: edges).isEmpty)
            guide.setConstraints([near, height], activeWhenNearEdge: edges)
            guide.setConstraints([away], activeWhenAwayFrom: edges)
            root.layoutIfNeeded()
            #expect(near.isActive && height.isActive && !away.isActive)
            let replacement = badge.widthAnchor.constraint(equalToConstant: 36)
            guide.setConstraints([replacement, height], activeWhenNearEdge: edges)
            root.layoutIfNeeded()
            #expect(replacement.isActive && height.isActive && !near.isActive)
            #expect(badge.bounds.size == CGSize(width: 36, height: 26))
            bottom.constant = -48
            root.layoutIfNeeded()
            #expect(!replacement.isActive && !height.isActive && away.isActive)
            let expanded = badge.widthAnchor.constraint(equalToConstant: 112)
            guide.setConstraints([expanded], activeWhenAwayFrom: edges)
            root.layoutIfNeeded()
            #expect(expanded.isActive && !away.isActive)
            #expect(badge.bounds.width == 112)
            guide.removeAllTrackedConstraints()
            #expect(!expanded.isActive && guide.constraints(activeWhenAwayFrom: edges).isEmpty)
        }

        @Test func aCapsuleAndItsInsetResolveTheMinimumAndMaximumRadiiAtDifferentSizes() {
            let card = UIView(frame: CGRect(x: 0, y: 0, width: 180, height: 80))
            card.layer.cornerRadius = 18
            card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMaxYCorner]
            #expect(card.cornerConfiguration == .corners(radius: 18))
            #expect(card.effectiveRadius(corner: .topLeft) == 18)
            #expect(card.effectiveRadius(corner: .topRight) == 0 && card.effectiveRadius(corner: .bottomLeft) == 0)
            let badge = UIView(frame: card.bounds.insetBy(dx: 12, dy: 12))
            card.addSubview(badge)
            let concentric = UICornerRadius.containerConcentric(minimum: 6)
            badge.cornerConfiguration = .uniformCorners(radius: concentric)
            let pill = UICornerConfiguration.capsule(maximumRadius: 24)
            card.cornerConfiguration = pill
            card.layoutIfNeeded()
            #expect(card.effectiveRadius(corner: .topLeft) == 24)
            #expect(badge.effectiveRadius(corner: .topLeft) == 12)
            badge.frame = card.bounds.insetBy(dx: 20, dy: 20)
            #expect(badge.effectiveRadius(corner: .topRight) == 6)
            card.cornerConfiguration = .capsule()
            #expect(card.effectiveRadius(corner: .topLeft) == 40)
            #expect(badge.effectiveRadius(corner: .bottomLeft) == 20)
        }

        @Test func independentShapeProvidersAndPathsCompareByTheirGeometry() {
            let area = CGRect(x: 2, y: 3, width: 80, height: 40)
            let first = UIShape(InsetTileProvider(inset: 4))
            let same = UIShape(InsetTileProvider(inset: 4))
            let wider = UIShape(InsetTileProvider(inset: 2))
            #expect(first == same && first != wider)
            let fixed = UIShape.fixedRect(area, cornerRadius: 7, maskedCorners: .topLeft)
            #expect(fixed == UIShape.fixedRect(area, cornerRadius: 7, maskedCorners: .topLeft))
            #expect(fixed != UIShape.fixedRect(area, cornerRadius: 7, maskedCorners: .bottomRight))
            let lhs = UIShape.path(UIBezierPath(rect: area))
            let rhs = UIShape.path(UIBezierPath(rect: area))
            #expect(lhs == rhs)
            let context = UIShape.ResolutionContext(_contentRect: area)
            let path = lhs.resolve(in: context)
            #expect(path == rhs.resolve(in: context))
            #expect(first.resolve(in: context).boundingRect == area.insetBy(dx: 4, dy: 4))
        }

        @Test func twoTiltsContributeToOneShadowOffsetWithoutChangingItsModelValue() {
            let card = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
            #expect(card.motionEffects.isEmpty)
            let oldOffset = _MotionEffects.viewerOffset
            defer {
                card.motionEffects = []
                _MotionEffects.apply(viewerOffset: oldOffset)
            }
            let horizontal = UIInterpolatingMotionEffect(keyPath: "layer.shadowOffset", type: .tiltAlongHorizontalAxis)
            horizontal.minimumRelativeValue = CGSize(width: -8, height: 0)
            horizontal.maximumRelativeValue = CGSize(width: 8, height: 0)
            let vertical = UIInterpolatingMotionEffect(keyPath: "shadowOffset", type: .tiltAlongVerticalAxis)
            vertical.minimumRelativeValue = CGSize(width: 0, height: -6)
            vertical.maximumRelativeValue = CGSize(width: 0, height: 6)
            card.addMotionEffect(horizontal)
            card.addMotionEffect(vertical)
            card.addMotionEffect(horizontal)
            #expect(card.motionEffects.count == 2)
            let original = card.layer.shadowOffset
            let tilt = UIOffset(horizontal: 0.5, vertical: -1)
            #expect(horizontal.keyPathsAndRelativeValues(forViewerOffset: tilt)?["layer.shadowOffset"] as? CGSize
                    == CGSize(width: 4, height: 0))
            _MotionEffects.apply(viewerOffset: tilt)
            let expected = UIAccessibility.isReduceMotionEnabled ? CGSize.zero : CGSize(width: 4, height: -6)
            #expect(card.layer._motionOffsets?["shadowOffset"] as? CGSize == expected)
            #expect(card.layer.shadowOffset == original)
            card.removeMotionEffect(horizontal)
            #expect(card.layer._motionOffsets?["shadowOffset"] as? CGSize == CGSize(width: 0, height: expected.height))
            card.removeMotionEffect(vertical)
            #expect(card.layer._motionOffsets == nil)
        }

        @Test func limitingTheTypeSizeLeavesAppearanceAndTheOriginalTraitsAlone() {
            let card = UIView()
            card.minimumContentSizeCategory = .medium
            card.maximumContentSizeCategory = .extraLarge
            let traits = UITraitCollection(traitsFrom: [
                UITraitCollection(preferredContentSizeCategory: .accessibilityLarge),
                UITraitCollection(userInterfaceStyle: .dark)
            ])
            let limited = card._limitingContentSize(traits)
            #expect(limited.userInterfaceStyle == .dark && limited.preferredContentSizeCategory == .extraLarge)
            #expect(traits.preferredContentSizeCategory == .accessibilityLarge)
            let small = UITraitCollection(preferredContentSizeCategory: .small)
            #expect(card._limitingContentSize(small).preferredContentSizeCategory == .medium)
        }
    }
}
