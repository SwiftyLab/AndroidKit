import Foundation
@testable import MetricKit
import Testing

@Suite struct MetricPayloadSerializationTests {
    @Test func diskAndExitCountsSurviveJSONExport() throws {
        let writes = Measurement(value: 4096, unit: UnitInformationStorage.bytes)
        let disk = MXDiskIOMetric(writes: writes)
        #expect(disk.cumulativeLogicalWrites == writes && disk.dictionaryRepresentation()["cumulativeLogicalWrites"] != nil)
        let usage = MXDiskSpaceUsageMetric()
        usage.totalDataFileSize = writes
        usage.totalBinaryFileCount = 2
        usage.totalDataFileCount = 3
        let files = usage.dictionaryRepresentation()
        #expect(files["totalDataFileSize"] != nil)
        #expect(files["totalBinaryFileCount"] as? Int == 2)
        #expect(files["totalDataFileCount"] as? Int == 3)
        let exits = MXAppExitMetric()
        exits.foregroundExitData.cumulativeNormalAppExitCount = 5
        exits.backgroundExitData.cumulativeMemoryPressureExitCount = 4
        let counts = try #require(try JSONSerialization.jsonObject(with: exits.jsonRepresentation()) as? [String: [String: Int]])
        #expect(counts["foregroundExitData"]?["cumulativeNormalAppExitCount"] == 5)
        #expect(counts["backgroundExitData"]?["cumulativeMemoryPressureExitCount"] == 4)
        #expect(counts["backgroundExitData"]?["cumulativeNormalAppExitCount"] == 0)
    }

    @Test func histogramsAndAveragesKeepUnitsAndBucketOrder() throws {
        let one = Measurement(value: 1, unit: UnitDuration.seconds)
        let two = Measurement(value: 2, unit: UnitDuration.seconds)
        let average = AverageStatistics(average: one, count: 3, standardDeviation: 0.2)
        let encoded = try JSONEncoder().encode(average)
        #expect(try JSONDecoder().decode(AverageStatistics<UnitDuration>.self, from: encoded) == average)
        let histogram = Histogram<UnitDuration>(buckets: [
            .init(lowerBound: .init(value: 0, unit: .seconds), upperBound: one, count: 2),
            .init(lowerBound: one, upperBound: two, count: 1),
        ])
        let legacy = MXHistogram(histogram)
        let buckets = try #require(legacy.bucketEnumerator.allObjects as? [MXHistogramBucket<UnitDuration>])
        #expect(buckets.map(\.bucketCount) == [2, 1])
        #expect(buckets.map(\.bucketEnd) == [one, two])
        #expect(legacy.dictionary["histogramNumBuckets"] as? Int == 2)
    }
}
