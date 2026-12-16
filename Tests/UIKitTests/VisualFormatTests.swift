import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
/// `NSLayoutConstraint.constraints(withVisualFormat:options:metrics:views:)`.
@MainActor @Suite struct VisualFormatTests {
    func vfl(_ format: String, _ options: NSLayoutConstraint.FormatOptions = [], metrics: [String: Any]? = nil,
             views: [String: Any]) -> [NSLayoutConstraint] {
        NSLayoutConstraint.constraints(withVisualFormat: format, options: options, metrics: metrics, views: views)
    }

    @Test func rowWithSuperviewEdgesAndSpacing() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let views = ["a": a, "b": b]
        NSLayoutConstraint.activate(vfl("H:|-10-[a(50)]-[b]-(20)-|", views: views))
        NSLayoutConstraint.activate(vfl("V:|-5-[a(30)]", views: views) + vfl("V:|-5-[b(==a)]", views: views))
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 10, y: 5, width: 50, height: 30))
        // Standard spacing between views is 8.
        #expect(b.frame == CGRect(x: 68, y: 5, width: 232, height: 30))
    }

    @Test func constraintsAreNotActivatedAndReadLikeIOS() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let cs = vfl("[a]-12-[b]", views: ["a": a, "b": b])
        #expect(cs.count == 1)
        let c = cs[0]
        #expect(!c.isActive)
        #expect(c.firstItem === b && c.firstAttribute == .leading)
        #expect(c.secondItem === a && c.secondAttribute == .trailing)
        #expect(c.constant == 12 && c.relation == .equal && c.priority == .required)
        // An empty connection is flush; the orientation defaults to horizontal.
        let flush = vfl("[a][b]", views: ["a": a, "b": b])
        #expect(flush.count == 1 && flush[0].constant == 0)
        // Trailing superview: superview.trailing == view.trailing + spacing.
        let trailing = vfl("[b]-4-|", views: ["b": b])
        #expect(trailing[0].firstItem === root && trailing[0].firstAttribute == .trailing)
        #expect(trailing[0].secondItem === b && trailing[0].constant == 4)
    }

    @Test func predicatesRelationsPrioritiesAndMetrics() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let metrics: [String: Any] = ["w": 50, "gap": 6.5, "high": 750]
        let cs = vfl("V:[a(>=w@high,<=200)]-(>=gap@999,<=40)-[b(==a@high)]", metrics: metrics, views: ["a": a, "b": b])
        #expect(cs.count == 5)
        let heights = cs.filter { $0.firstItem === a }
        #expect(heights.count == 2)
        #expect(heights[0].firstAttribute == .height && heights[0].relation == .greaterThanOrEqual)
        #expect(heights[0].constant == 50 && heights[0].priority.rawValue == 750 && heights[0].secondItem == nil)
        #expect(heights[1].relation == .lessThanOrEqual && heights[1].constant == 200 && heights[1].priority == .required)
        let equal = cs.first { $0.firstItem === b && $0.firstAttribute == .height }
        #expect(equal?.secondItem === a && equal?.relation == .equal && equal?.priority.rawValue == 750)
        let spacing = cs.filter { $0.firstAttribute == .top }
        #expect(spacing.count == 2)
        #expect(spacing[0].relation == .greaterThanOrEqual && spacing[0].constant == 6.5 && spacing[0].priority.rawValue == 999)
        #expect(spacing[0].secondAttribute == .bottom)
        #expect(spacing[1].relation == .lessThanOrEqual && spacing[1].constant == 40)
        // Negative constants and a metric as a simple predicate.
        let negative = vfl("H:[a]-(-5)-[b]-gap-|", metrics: metrics, views: ["a": a, "b": b])
        #expect(negative[0].constant == -5)
        #expect(negative[1].constant == 6.5 && negative[1].firstItem === root)
    }

    @Test func standardSpacingToTheSuperviewIsItsMargin() {
        let root = autoLayoutRoot()
        root.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 24)
        let a = autoLayoutChild(of: root)
        NSLayoutConstraint.activate(vfl("H:|-[a]-|", views: ["a": a]) + vfl("V:|-[a]-|", views: ["a": a]))
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 16, y: 10, width: 280, height: 458))
        // An explicit 0 is the edge.
        let edge = vfl("H:|-0-[a]", views: ["a": a])
        #expect(edge[0].secondAttribute == .leading && edge[0].constant == 0)
    }

    @Test func alignmentOptions() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root), c = autoLayoutChild(of: root)
        let views = ["a": a, "b": b, "c": c]
        NSLayoutConstraint.activate(vfl("H:|[a(40)][b(50)][c(60)]", [.alignAllTop, .alignAllBottom], views: views))
        NSLayoutConstraint.activate(vfl("V:|-30-[a(20)]", views: views))
        root.layoutIfNeeded()
        #expect(b.frame == CGRect(x: 40, y: 30, width: 50, height: 20))
        #expect(c.frame == CGRect(x: 90, y: 30, width: 60, height: 20))
        // Two views, one attribute each: one alignment constraint per neighbour pair.
        let centered = vfl("V:[a]-[b]", .alignAllCenterX, views: views)
        #expect(centered.count == 2)
        #expect(centered[1].firstAttribute == .centerX && centered[1].secondAttribute == .centerX)
    }

    @Test func directionsAndBaselines() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let views = ["a": a, "b": b]
        let ltr = vfl("H:|-10-[a]-10-[b]", .directionLeftToRight, views: views)
        #expect(ltr.allSatisfy { [.left, .right].contains($0.firstAttribute) })
        // Right to left: b sits to the left of a.
        NSLayoutConstraint.activate(vfl("H:|-10-[a(30)]-10-[b(40)]", .directionRightToLeft, views: views))
        NSLayoutConstraint.activate(vfl("V:|[a(10)]", views: views) + vfl("V:|[b(10)]", views: views))
        root.layoutIfNeeded()
        #expect(a.frame.minX == 280)  // 320 - 10 - 30
        #expect(b.frame.minX == 230)  // 280 - 10 - 40
        let baseline = vfl("V:[a]-[b]", .spacingBaselineToBaseline, views: views)
        #expect(baseline[0].firstAttribute == .firstBaseline && baseline[0].secondAttribute == .lastBaseline)
    }

    @Test func invalidFormatsLogAndReturnNothing() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root)
        let lone = UIView()
        let bad = ["H:[missing]", "[a", "[a]-", "[a(==)]", "V:[a]-(nope)-[a]", "-[a]", "H:[a]x"]
        for format in bad {
            _AutoLayout.messages = []
            #expect(vfl(format, views: ["a": a]).isEmpty, "\(format)")
            #expect(_AutoLayout.messages.last?.hasPrefix("Unable to parse constraint format") == true, "\(format)")
        }
        // Alignment along the layout's own axis, and | without a superview.
        #expect(vfl("H:[a]", .alignAllLeft, views: ["a": a]).isEmpty)
        #expect(vfl("H:|[v]", views: ["v": lone]).isEmpty)
    }
}
}
