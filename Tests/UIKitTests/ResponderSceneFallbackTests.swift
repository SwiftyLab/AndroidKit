import Foundation
import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ResponderSceneFallbackTests {
        private final class Accessory: UIView {
            override class var layerClass: AnyClass { NSObject.self }
        }

        @Test func restoringAViewWithoutSavedGeometryUsesNeutralValues() throws {
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            archive.encode(NSCoder.string(for: CGSize(width: 70, height: 12)), forKey: "size")
            for key in ["frame", "transform", "center", "direction", "insets", "directional", "offset", "minimum"] {
                archive.encode(nil as NSString?, forKey: key)
            }
            archive.finishEncoding()
            let reader = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            reader.requiresSecureCoding = false
            defer { reader.finishDecoding() }
            let view = try #require(Accessory(coder: reader))
            #expect(type(of: view.layer) == CALayer.self)
            #expect(view.layer.delegate === view)
            view.frame = reader.decodeCGRect(forKey: "frame")
            view.transform = reader.decodeCGAffineTransform(forKey: "transform")
            #expect(view.frame == .zero && view.transform == .identity)
            #expect(reader.decodeCGPoint(forKey: "center") == .zero)
            #expect(reader.decodeCGVector(forKey: "direction") == CGVector())
            #expect(reader.decodeUIEdgeInsets(forKey: "insets") == .zero)
            #expect(reader.decodeDirectionalEdgeInsets(forKey: "directional") == .zero)
            #expect(reader.decodeUIOffset(forKey: "offset") == .zero)
            #expect(reader.decodeCGSize(forKey: "minimum") == .zero)
            view.frame.size = reader.decodeCGSize(forKey: "size")
            #expect(view.bounds.size == CGSize(width: 70, height: 12))
        }

        @Test func retainingKeyframesAcrossBoxCleanupPreservesTheirTranslations() {
            let transforms = (0..<80).map { CGAffineTransform(translationX: CGFloat($0), y: -CGFloat($0)) }
            let boxes = transforms.map { NSValue(cgAffineTransform: $0) }
            #expect(boxes.map(\.cgAffineTransformValue) == transforms)
            #expect(UIFloatRange(minimum: -.infinity, maximum: .infinity) == .infinite)
            #expect(!UIFloatRange(minimum: -.infinity, maximum: 80).isInfinite)
        }

        @Test func accessibilityActionsAreInstalledAndRemovedWithTheAccessory() {
            let view = Accessory(frame: CGRect(x: 0, y: 0, width: 40, height: 20))
            #expect(type(of: view.layer) == CALayer.self)
            #expect(view.clearsContextBeforeDrawing && !view.needsUpdateConstraints())
            #expect(!view.scalesLargeContentImage && !view.accessibilityIgnoresInvertColors)
            #expect(view.accessibilityNavigationStyle == .automatic)
            #expect(view.accessibilityContainerType == .none)
            #expect(view.accessibilityExpandedStatus == .unsupported)
            #expect(view.accessibilityDirectTouchOptions.isEmpty)
            #expect(view.accessibilityUserInputLabels == [])
            #expect(view.accessibilityTextInputResponder == nil)
            let child = UIView()
            #expect(view.index(ofAccessibilityElement: child) == NSNotFound)
            view.addSubview(child)
            view.accessibilityElements = [child]
            view.accessibilityUserInputLabels = ["Details"]
            view.accessibilityExpandedStatus = .collapsed
            view.accessibilityExpandedStatusBlock = { .expanded }
            view.accessibilityPerformEscapeBlock = { true }
            view.accessibilityMagicTapBlock = { true }
            let labels: [NSAttributedString] = view.accessibilityAttributedUserInputLabels
            #expect(labels.map(\.string) == ["Details"])
            #expect(view.index(ofAccessibilityElement: child) == 0)
            #expect(view.accessibilityExpandedStatus == .expanded)
            #expect(view.accessibilityPerformEscape() && view.accessibilityPerformMagicTap())
            view.accessibilityExpandedStatusBlock = nil
            view.accessibilityPerformEscapeBlock = nil
            view.accessibilityMagicTapBlock = nil
            #expect(view.accessibilityExpandedStatus == .collapsed)
            #expect(!view.accessibilityPerformEscape() && !view.accessibilityPerformMagicTap())
        }

        private struct Accent { let name: String }
        private enum Tint: UITraitDefinition { static var defaultValue: Accent? { nil } }

        @Test func explicitAbsentCustomTraitsCompareLikeTheImplicitDefault() {
            let empty = UITraitCollection()
            let absent = UITraitCollection(Tint.self, value: nil)
            let supplied = UITraitCollection(Tint.self, value: Accent(name: "indigo"))
            #expect(absent.changedTraits(from: nil).isEmpty)
            #expect(absent == empty)
            #expect(absent.changedTraits(from: supplied).count == 1)
            #expect(supplied.changedTraits(from: absent).count == 1)
            #expect(supplied[Tint.self]?.name == "indigo")
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            #expect(dark.hasDifferentColorAppearance(comparedTo: nil))
            #expect(empty.hasDifferentColorAppearance(comparedTo: dark))
            #expect(!absent.hasDifferentColorAppearance(comparedTo: supplied))
            #expect(!empty.resolvesNaturalAlignmentWithBaseWritingDirection)
        }

        @Test func emptyMotionGroupSkipsUnconfiguredEffectsAndCombinesActiveOnes() {
            let group = UIMotionEffectGroup()
            #expect(group.keyPathsAndRelativeValues(forViewerOffset: .zero) == nil)
            let shift = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
            group.motionEffects = [UIMotionEffect(), shift]
            #expect(group.keyPathsAndRelativeValues(forViewerOffset: .zero) == nil)
            shift.minimumRelativeValue = -8
            shift.maximumRelativeValue = 8
            let offset = UIOffset(horizontal: 0.5, vertical: -1)
            #expect(group.keyPathsAndRelativeValues(forViewerOffset: offset)?["center.x"] as? CGFloat == 4)
            let event = _SubtypedEvent(type: .remoteControl, subtype: .remoteControlPause, timestamp: 10)
            #expect(event.allTouches == nil)
            #expect(_RemoteControl.isMediaKey(127) && !_RemoteControl.isMediaKey(66))
            #expect(_RemoteControl.subtype(for: 127, isDown: true) == event.subtype)
        }

        @Test func clearingAHighlightedImageRestoresTheEmptyIntrinsicSize() {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 16)).image { _ in }
            let plain = UIImageView(image: nil)
            let accessory = UIImageView(image: nil, highlightedImage: image)
            for view in [plain, accessory] {
                #expect(view.frame == .zero)
                #expect(view.sizeThatFits(image.size) == .zero)
                #expect(view.intrinsicContentSize == CGSize(width: -1, height: -1))
            }
            accessory.isHighlighted = true
            #expect(accessory.sizeThatFits(.zero) == image.size)
            accessory.isHighlighted = false
            #expect(accessory.sizeThatFits(image.size) == .zero)
        }
    }
}
