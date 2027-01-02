import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ViewInvalidationJourneyTests {
        private final class Badge: UIButton {
            var updates = [String]()
            override func setNeedsUpdateConfiguration() { updates.append("configuration") }
            override func setNeedsUpdateConstraints() { updates.append("constraints") }
            override func invalidateIntrinsicContentSize() { updates.append("size") }
            override func setNeedsUpdateProperties() { updates.append("properties") }
            override func setNeedsDisplay() { updates.append("display") }
            override func setNeedsLayout() { updates.append("layout") }
        }

        @Test func changingBadgeContentSchedulesOnlyRequestedUpdates() {
            let badge = Badge()
            badge.updates.removeAll()
            let requests: [any UIViewInvalidating] = [
                UIView.Invalidations.Configuration.configuration, UIView.Invalidations.Constraints.constraints,
                UIView.Invalidations.IntrinsicContentSize.intrinsicContentSize, UIView.Invalidations.Properties.properties,
                UIView.Invalidations.Display.display, UIView.Invalidations.Layout.layout
            ]
            for request in requests { request.invalidate(view: badge) }
            #expect(badge.updates == ["configuration", "constraints", "size", "properties", "display", "layout"])
            badge.updates.removeAll()
            func request<T: UIViewInvalidating>(_ update: T) { update.invalidate(view: badge) }
            request(.configuration)
            request(.properties)
            request(.intrinsicContentSize)
            request(.constraints)
            #expect(badge.updates == ["configuration", "properties", "size", "constraints"])
        }

        @Test func placingATrailingBadgeUsesDirectionalInsetsAndReleasesItsConstraints() {
            let parent = UIView(frame: CGRect(x: 0, y: 0, width: 260, height: 80))
            parent.semanticContentAttribute = .forceRightToLeft
            parent.layoutMargins = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 16)
            let direction = UIView.userInterfaceLayoutDirection(for: parent.semanticContentAttribute)
            #expect(direction == .rightToLeft)
            #expect(UIView.userInterfaceLayoutDirection(for: .playback, relativeTo: direction) == .leftToRight)
            let insets = parent.directionalEdgeInsets(for: .margins())
            #expect(insets.leading == 16 && insets.trailing == 8)
            #expect(parent.layoutGuide(for: .readableContent()) === parent.readableContentGuide)
            let leading = parent.edgeInsets(for: .bar(onEdge: NSDirectionalRectEdge.leading))
            #expect(leading == parent.edgeInsets(for: .bar(onEdge: UIRectEdge.right)))
            let child = UIView()
            child.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(child)
            let width = child.widthAnchor.constraint(equalToConstant: 96)
            let rest = [child.heightAnchor.constraint(equalToConstant: 22),
                        child.leftAnchor.constraint(equalTo: parent.leftAnchor, constant: insets.trailing),
                        child.topAnchor.constraint(equalTo: parent.topAnchor, constant: 10)]
            parent.addConstraints([width] + rest)
            parent.layoutIfNeeded()
            #expect(child.frame == CGRect(x: 8, y: 10, width: 96, height: 22))
            #expect(child.constraintsAffectingLayout(for: .horizontal).contains { $0 === width })
            #expect(!child.hasAmbiguousLayout)
            child.exerciseAmbiguityInLayout()
            #expect(child.forBaselineLayout() === child.forLastBaselineLayout)
            let baseline = child.lastBaselineAnchor.constraint(equalTo: parent.lastBaselineAnchor)
            #expect(!baseline.isActive)
            #expect(child.collisionBoundingPath.bounds.size == child.bounds.size)
            #expect(child.coordinateSpace.bounds == child.bounds)
            child.transform3D = CATransform3DMakeTranslation(3, 5, 0)
            #expect(child.transform3D.m41 == 3 && child.transform3D.m42 == 5)
            parent.removeConstraint(width)
            parent.removeConstraints(rest)
            #expect(!width.isActive && rest.allSatisfy { !$0.isActive })
        }

        @Test func accessibilityAndFocusSettingsSurviveLayout() {
            let host = UIView()
            host.minimumContentSizeCategory = .small
            let child = UIView()
            host.addSubview(child)
            child.maximumContentSizeCategory = .large
            #expect(child.maximumContentSizeCategory == .large && host.minimumContentSizeCategory == .small)
            let summary = child.appliedContentSizeCategoryLimitsDescription
            #expect(summary.contains(UIContentSizeCategory.small.rawValue) && summary.contains(UIContentSizeCategory.large.rawValue))
            child.largeContentTitle = "Next"
            let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
            child.largeContentImage = image
            child.largeContentImageInsets = UIEdgeInsets(top: 1, left: 2, bottom: 1, right: 2)
            child.scalesLargeContentImage = true
            child.accessibilityIgnoresInvertColors = true
            child.clearsContextBeforeDrawing = false
            child.focusGroupPriority = .prioritized
            child.setNeedsFocusUpdate()
            child.updateFocusIfNeeded()
            #expect(child.focusGroupPriority == .prioritized && child.focusItemContainer === child)
            #expect(child.focusItems(in: child.bounds).isEmpty)
            let gesture = UITapGestureRecognizer(target: nil, action: nil)
            child.gestureRecognizers = [gesture]
            #expect(gesture.view === child)
            child.gestureRecognizers = nil
            #expect(gesture.view == nil)
            child.encodeRestorableState(with: NSCoder())
            child.decodeRestorableState(with: NSCoder())
            child.layoutIfNeeded()
            #expect(child.largeContentTitle == "Next" && child.largeContentImage === image)
            #expect(child.scalesLargeContentImage && child.largeContentImageInsets.right == 2)
            #expect(child.accessibilityIgnoresInvertColors && !child.clearsContextBeforeDrawing)
        }
    }
}
