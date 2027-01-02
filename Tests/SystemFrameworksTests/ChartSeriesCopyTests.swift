@testable import Accessibility
import Foundation
import Testing

@Suite struct ChartSeriesCopyTests {
    private final class ExternalSeries: AXDataSeriesDescriptor {
        override func copy(with zone: NSZone? = nil) -> Any { NSNull() }
    }

    @Test func aChartKeepsAnExternalSeriesThatCannotBeCopiedAndClonesStandardSeries() throws {
        let point = AXDataPoint(x: "Noon", y: 6, additionalValues: [.number(17), .category("Blue")], label: "Arrivals")
        let external = ExternalSeries(name: "Imported", isContinuous: false, dataPoints: [point])
        let local = AXDataSeriesDescriptor(name: "Local", isContinuous: false, dataPoints: [point])
        let axis = AXCategoricalDataAxisDescriptor(title: "Hour", categoryOrder: ["Noon"])
        let original = AXChartDescriptor(title: "Trips", summary: nil, xAxis: axis, yAxis: nil, series: [external, local])
        let snapshot = try #require(original.copy() as? AXChartDescriptor)
        #expect(snapshot.series.first === external)
        #expect(snapshot.series.last !== local)
        let copied = try #require(snapshot.series.last?.dataPoints.first)
        #expect(copied !== point)
        #expect(copied.additionalValues == [AXDataPointValue(.number(17)), AXDataPointValue(.category("Blue"))])
        point.label = "Changed"
        #expect(copied.label == "Arrivals")
    }
}
