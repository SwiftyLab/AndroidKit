import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct HoverGeometryJourneyTests {
        private final class StylusDelegate: NSObject, UIPencilInteractionDelegate {}

        @Test func badgeRadiusPresetsKeepTheirExplicitAndImplicitCorners() {
            let badge = UIView(frame: CGRect(x: 0, y: 0, width: 140, height: 50))
            let radius: UICornerRadius = 8.5
            #expect(radius == .fixed(8.5))
            let presets: [UICornerConfiguration] = [
                .uniformCorners(radius: radius), .uniformTopRadius(radius), .uniformBottomRadius(radius),
                .uniformLeftRadius(radius), .uniformRightRadius(radius),
                .uniformEdges(topRadius: radius, bottomRadius: 2), .uniformEdges(leftRadius: radius, rightRadius: 2)
            ]
            for preset in presets {
                badge.cornerConfiguration = preset
                badge.layoutIfNeeded()
                #expect(badge.cornerConfiguration == preset)
            }
            #expect(Set(presets).count == presets.count)
        }

        @Test func aFixedPreviewKeepsItsGeometryWhenReusedInADifferentContainer() {
            let rect = CGRect(x: 3, y: 7, width: 80, height: 40)
            let shape = UIShape.fixedRect(rect, cornerRadius: 5)
            let first = shape.resolve(in: .init(_contentRect: CGRect(x: 0, y: 0, width: 120, height: 60)))
            let second = first.shape.resolve(in: .init(_contentRect: .zero))
            #expect(first == second && second.boundingRect == rect)
            let inset = second.inset(by: 3)
            #expect(inset.boundingRect == rect.insetBy(dx: 3, dy: 3))
            let path = UIShape.path(inset.path)
            #expect(path.resolve(in: .init(_contentRect: rect)).boundingRect == inset.boundingRect)
            let tip = UIToolTipConfiguration(toolTip: "Details", in: inset.boundingRect)
            #expect(tip.toolTip == "Details" && tip.sourceRect == inset.boundingRect)
        }

        @Test func directionalAccessoriesAndHoverStylesFollowThePreview() {
            let badge = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 44))
            let styles = [UIHoverStyle(shape: .capsule), UIHoverStyle(effect: UIHoverHighlightEffect.highlight),
                          UIHoverStyle(effect: UIHoverLiftEffect.lift), UIHoverStyle(effect: UIHoverAutomaticEffect.automatic),
                          UIHoverStyle(effect: .automatic)]
            for (index, style) in styles.enumerated() {
                badge.hoverStyle = style
                #expect(badge.hoverStyle === style && style._isLift == (index == 2))
            }
            let preview = UITargetedPreview(view: badge, parameters: UIPreviewParameters(), target: UIPreviewTarget())
            let effect = UIPointerEffect.highlight(preview)
            #expect(effect.preview.view === badge)
            let style = UIPointerStyle(effect: effect, shape: UIPointerShape.roundedRect(badge.bounds, radius: 4))
            #expect(style.shape != nil && UIPointerStyle.system().shape == nil)
            let positions: [UIPointerAccessory.Position] = [.top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left, .topLeft]
            style.accessories = positions.map { UIPointerAccessory.arrow($0) }
            #expect(style.accessories.count == 8)
            for (index, position) in positions.enumerated() {
                #expect(abs(position.angle - CGFloat(index) * .pi / 4) < 0.0001)
                #expect(position.offset == UIPointerAccessory.Position.defaultOffset)
            }
        }

        @Test func attachingStylusAndHingeInteractionsKeepsNeutralStateWithoutHardwareEvents() {
            let canvas = UIView()
            let delegate = StylusDelegate()
            let stylus = UIPencilInteraction(delegate: delegate)
            let hinge = UIHingeInteraction()
            canvas.addInteraction(stylus)
            canvas.addInteraction(hinge)
            #expect(stylus.view === canvas && stylus.delegate === delegate && hinge.view === canvas)
            #expect(!UIPencilInteraction.prefersHoverToolPreview)
            let squeeze = UIPencilInteraction.Squeeze()
            let tap = UIPencilInteraction.Tap()
            #expect(squeeze.hoverPose == nil && squeeze.phase == .ended && squeeze.timestamp == 0)
            #expect(tap.hoverPose == nil && tap.timestamp == 0)
            let pose = UIPencilHoverPose()
            #expect(pose.azimuthAngle == 0 && pose.azimuthUnitVector == CGVector(dx: 1, dy: 0))
            #expect(pose.location == .zero && pose.rollAngle == 0 && pose.zOffset == 0)
            #expect(UIHinge().angle == 0 && UIHingeInteraction.Update().hinge == nil)
            canvas.removeInteraction(stylus)
            canvas.removeInteraction(hinge)
            #expect(stylus.view == nil && hinge.view == nil)
        }

        @Test func reversibleOverlayPreferencesKeepTheLevelAndTextStyleInSync() {
            useTestFonts()
            let offset: CGFloat = 0.125
            var level = UIWindow.Level.normal
            var weight = UIFont.Weight.regular
            var width = UIFont.Width.standard
            level += offset
            weight += offset
            width += offset
            #expect(level == offset + UIWindow.Level.normal && level - UIWindow.Level.normal == offset)
            #expect(weight == offset + UIFont.Weight.regular && weight - UIFont.Weight.regular == offset)
            #expect(width == offset + UIFont.Width.standard && width - UIFont.Width.standard == offset)
            level -= offset
            weight -= offset
            width -= offset
            #expect(level == .normal && weight == .regular && width == .standard)
            #expect(weight.symbolWeight() == .regular && UIFont.Weight.bold.symbolWeight() == .bold)
            #expect(UIFont.TextStyle.body.metrics.scaledValue(for: 14) > 0)
        }
    }
}
