@testable import Accessibility
import Foundation
import Testing

@Suite struct ChartPointCopyTests {
    private final class SnapshotPoint: AXDataPoint {
        override func copy(with zone: NSZone? = nil) -> Any {
            NSAttributedString(string: label ?? "")
        }
    }

    @Test func seriesCopyRetainsThePointWhenItsCopyIsOnlyATextSnapshot() throws {
        let snapshot = SnapshotPoint(x: AXDataPointValue(.category("Cove")), y: AXDataPointValue(.number(12)),
                                     additionalValues: [], label: NSAttributedString(string: "Cove at noon"))
        let regular = AXDataPoint(x: "Ridge", y: 9, label: "Ridge at noon")
        let original = AXDataSeriesDescriptor(name: "Visitors", isContinuous: false, dataPoints: [snapshot, regular])
        let clone = try #require(original.copy(with: nil) as? AXDataSeriesDescriptor)
        #expect(clone !== original)
        #expect(clone.dataPoints.map(\.label) == ["Cove at noon", "Ridge at noon"])
        #expect(clone.dataPoints.first === snapshot)
        let independent = try #require(clone.dataPoints.last)
        #expect(independent !== regular)
        independent.label = "Ridge at sunset"
        #expect(regular.label == "Ridge at noon")
    }
}
