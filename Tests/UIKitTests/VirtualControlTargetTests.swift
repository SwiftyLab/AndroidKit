import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct VirtualControlTargetTests {
        @Test func smallerVirtualTargetWinsOverItsOverlappingSibling() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
            window.isHidden = false
            defer { window.isHidden = true }
            let chart = UIView(frame: CGRect(x: 12, y: 20, width: 200, height: 120))
            window.addSubview(chart)
            let chartArea = UIAccessibilityElement(accessibilityContainer: chart)
            chartArea.accessibilityLabel = "Total"
            chartArea.accessibilityFrameInContainerSpace = chart.bounds
            let point = UIAccessibilityElement(accessibilityContainer: chart)
            point.accessibilityLabel = "March"
            point.accessibilityFrameInContainerSpace = CGRect(x: 30, y: 20, width: 20, height: 20)
            chart.accessibilityElements = [chartArea, point]
            #expect(chart.accessibilityHitTest(CGPoint(x: 40, y: 30), event: nil) as AnyObject === point)
            #expect(chart.accessibilityHitTest(CGPoint(x: 160, y: 30), event: nil) as AnyObject === chartArea)
        }

        @Test func segmentedChoicePreservesCustomTraitsAndEscapesThroughItsParent() throws {
            let parent = UIView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
            let control = UISegmentedControl(items: ["Week", "Month"])
            control.frame = parent.bounds
            parent.addSubview(control)
            let month = try #require(control.accessibilityElements?.last as? UIAccessibilityElement)
            month.accessibilityLabel = "By month"
            month.accessibilityValue = "Four weeks"
            month.accessibilityTraits = .header
            #expect(month.accessibilityActivate() && control.selectedSegmentIndex == 1)
            #expect(month.accessibilityLabel == "By month" && month.accessibilityValue == "Four weeks")
            #expect(month.accessibilityTraits.contains([.header, .selected]))
            var events: [String] = []
            control.accessibilityPerformEscapeBlock = { events.append("control"); return false }
            parent.accessibilityPerformEscapeBlock = { events.append("parent"); return true }
            _AccessibilityActions.perform(.escape, on: control)
            #expect(events == ["control", "parent"])
        }
    }
}
