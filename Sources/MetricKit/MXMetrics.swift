// The metric classes of MXMetricPayload, MetricKit's older API. `MXMetricPayload(report:)` fills those Android
// measures from a `MetricReport`; the others stay nil.

import Foundation

/// Average pixel luminance, as the older API's unit.
open class MXUnitAveragePixelLuminance: Dimension, @unchecked Sendable {
    private static let aplUnit = MXUnitAveragePixelLuminance(symbol: "apl", converter: UnitConverterLinear(coefficient: 1))

    /// Percent of the display's full brightness.
    open class var apl: MXUnitAveragePixelLuminance { aplUnit }

    open override class func baseUnit() -> Self {
        // `Self` here is this class or a subclass made with `init(symbol:converter:)`.
        (self.apl as? Self) ?? Self(symbol: "apl", converter: UnitConverterLinear(coefficient: 1))
    }
}

/// Cellular signal strength, as the older API's unit.
open class MXUnitSignalBars: Dimension, @unchecked Sendable {
    private static let barsUnit = MXUnitSignalBars(symbol: "bars", converter: UnitConverterLinear(coefficient: 1))

    /// One bar of signal.
    open class var bars: MXUnitSignalBars { barsUnit }

    open override class func baseUnit() -> Self {
        (self.bars as? Self) ?? Self(symbol: "bars", converter: UnitConverterLinear(coefficient: 1))
    }
}

/// One bucket of an `MXHistogram`.
open class MXHistogramBucket<UnitType>: NSObject, @unchecked Sendable where UnitType: Unit {
    open internal(set) var bucketStart: Measurement<UnitType>
    open internal(set) var bucketEnd: Measurement<UnitType>
    open internal(set) var bucketCount: Int

    init(bucketStart: Measurement<UnitType>, bucketEnd: Measurement<UnitType>, bucketCount: Int) {
        self.bucketStart = bucketStart
        self.bucketEnd = bucketEnd
        self.bucketCount = bucketCount
        super.init()
    }
}

/// Values counted in ranges.
open class MXHistogram<UnitType>: NSObject, @unchecked Sendable where UnitType: Unit {
    let buckets: [MXHistogramBucket<UnitType>]

    init(buckets: [MXHistogramBucket<UnitType>] = []) {
        self.buckets = buckets
        super.init()
    }

    open var totalBucketCount: Int { buckets.count }

    /// The buckets (`MXHistogramBucket`), lowest first.
    open var bucketEnumerator: NSEnumerator { NSArray(array: buckets).objectEnumerator() }

    var dictionary: [String: Any] {
        ["histogramNumBuckets": buckets.count,
         "histogramValue": Dictionary(uniqueKeysWithValues: buckets.enumerated().map { index, bucket in
             ("\(index)", ["bucketStart": "\(bucket.bucketStart)", "bucketEnd": "\(bucket.bucketEnd)",
                           "bucketCount": bucket.bucketCount] as [String: Any])
         })]
    }
}

extension MXHistogram where UnitType: Dimension {
    convenience init(_ histogram: Histogram<UnitType>) {
        self.init(buckets: histogram.buckets.map {
            MXHistogramBucket(bucketStart: $0.lowerBound, bucketEnd: $0.upperBound, bucketCount: $0.count)
        })
    }
}

/// An average with its sample count and spread.
open class MXAverage<UnitType>: NSObject, @unchecked Sendable where UnitType: Unit {
    open internal(set) var averageMeasurement: Measurement<UnitType>
    open internal(set) var sampleCount: Int
    open internal(set) var standardDeviation: Double

    init(averageMeasurement: Measurement<UnitType>, sampleCount: Int, standardDeviation: Double) {
        self.averageMeasurement = averageMeasurement
        self.sampleCount = sampleCount
        self.standardDeviation = standardDeviation
        super.init()
    }
}

/// What every metric class shares.
open class MXMetric: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    var dictionary: [String: Any] { [:] }

    open func jsonRepresentation() -> Data { metricJSON(dictionary) }
    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

private func describe<U>(_ value: Measurement<U>?) -> String? { value.map { "\($0)" } }

/// CPU time and instructions.
open class MXCPUMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeCPUTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeCPUInstructions: Measurement<Unit> = Measurement(value: 0, unit: Unit(symbol: "kiloinstructions"))

    convenience init(cpuTime: Measurement<UnitDuration>) {
        self.init()
        cumulativeCPUTime = cpuTime
    }

    override var dictionary: [String: Any] { ["cumulativeCPUTime": "\(cumulativeCPUTime)"] }
}

/// GPU time.
open class MXGPUMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeGPUTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
}

/// Time at each cellular signal strength.
open class MXCellularConditionMetric: MXMetric, @unchecked Sendable {
    open internal(set) var histogrammedCellularConditionTime = MXHistogram<MXUnitSignalBars>()
}

/// Time in the foreground and background.
open class MXAppRunTimeMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeForegroundTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeBackgroundTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeBackgroundAudioTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeBackgroundLocationTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
}

/// Time location services ran at each accuracy.
open class MXLocationActivityMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeBestAccuracyTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeBestAccuracyForNavigationTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeNearestTenMetersAccuracyTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeHundredMetersAccuracyTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeKilometerAccuracyTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var cumulativeThreeKilometersAccuracyTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
}

/// Bytes moved over Wi-Fi and cellular.
open class MXNetworkTransferMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeWifiUpload: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var cumulativeWifiDownload: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var cumulativeCellularUpload: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var cumulativeCellularDownload: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
}

/// Launch and resume times.
open class MXAppLaunchMetric: MXMetric, @unchecked Sendable {
    open internal(set) var histogrammedTimeToFirstDraw = MXHistogram<UnitDuration>()
    open internal(set) var histogrammedApplicationResumeTime = MXHistogram<UnitDuration>()
    open internal(set) var histogrammedOptimizedTimeToFirstDraw = MXHistogram<UnitDuration>()
    open internal(set) var histogrammedExtendedLaunch = MXHistogram<UnitDuration>()

    override var dictionary: [String: Any] { ["histogrammedExtendedLaunch": histogrammedExtendedLaunch.dictionary] }
}

/// Hang times.
open class MXAppResponsivenessMetric: MXMetric, @unchecked Sendable {
    open internal(set) var histogrammedApplicationHangTime = MXHistogram<UnitDuration>()
}

/// Bytes written.
open class MXDiskIOMetric: MXMetric, @unchecked Sendable {
    open internal(set) var cumulativeLogicalWrites: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)

    convenience init(writes: Measurement<UnitInformationStorage>) {
        self.init()
        cumulativeLogicalWrites = writes
    }

    override var dictionary: [String: Any] { ["cumulativeLogicalWrites": "\(cumulativeLogicalWrites)"] }
}

/// Peak and suspended memory.
open class MXMemoryMetric: MXMetric, @unchecked Sendable {
    open internal(set) var peakMemoryUsage: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var averageSuspendedMemory = MXAverage<UnitInformationStorage>(
        averageMeasurement: Measurement(value: 0, unit: .bytes), sampleCount: 0, standardDeviation: 0)

    convenience init(peak: Measurement<UnitInformationStorage>) {
        self.init()
        peakMemoryUsage = peak
    }

    override var dictionary: [String: Any] { ["peakMemoryUsage": "\(peakMemoryUsage)"] }
}

/// Display luminance.
open class MXDisplayMetric: MXMetric, @unchecked Sendable {
    open internal(set) var averagePixelLuminance: MXAverage<MXUnitAveragePixelLuminance>?
}

/// Scroll and animation hitches.
open class MXAnimationMetric: MXMetric, @unchecked Sendable {
    open internal(set) var scrollHitchTimeRatio: Measurement<Unit> = Measurement(value: 0, unit: Unit(symbol: "ms per s"))
    open internal(set) var hitchTimeRatio: Measurement<Unit> = Measurement(value: 0, unit: Unit(symbol: "ms per s"))
}

/// How foreground processes ended.
open class MXForegroundExitData: NSObject, @unchecked Sendable {
    open internal(set) var cumulativeNormalAppExitCount = 0
    open internal(set) var cumulativeMemoryResourceLimitExitCount = 0
    open internal(set) var cumulativeBadAccessExitCount = 0
    open internal(set) var cumulativeAbnormalExitCount = 0
    open internal(set) var cumulativeIllegalInstructionExitCount = 0
    open internal(set) var cumulativeAppWatchdogExitCount = 0

    override init() { super.init() }

    convenience init(_ metric: ForegroundTerminationMetric) {
        self.init()
        cumulativeNormalAppExitCount = metric.normalTerminationCount
        cumulativeMemoryResourceLimitExitCount = metric.memoryLimitTerminationCount
        cumulativeBadAccessExitCount = metric.badAccessTerminationCount
        cumulativeAbnormalExitCount = metric.abnormalTerminationCount
        cumulativeIllegalInstructionExitCount = metric.illegalInstructionTerminationCount
        cumulativeAppWatchdogExitCount = metric.watchdogTerminationCount
    }

    var dictionary: [String: Any] {
        ["cumulativeNormalAppExitCount": cumulativeNormalAppExitCount,
         "cumulativeMemoryResourceLimitExitCount": cumulativeMemoryResourceLimitExitCount,
         "cumulativeBadAccessExitCount": cumulativeBadAccessExitCount,
         "cumulativeAbnormalExitCount": cumulativeAbnormalExitCount,
         "cumulativeIllegalInstructionExitCount": cumulativeIllegalInstructionExitCount,
         "cumulativeAppWatchdogExitCount": cumulativeAppWatchdogExitCount]
    }
}

/// How background processes ended.
open class MXBackgroundExitData: NSObject, @unchecked Sendable {
    open internal(set) var cumulativeNormalAppExitCount = 0
    open internal(set) var cumulativeMemoryResourceLimitExitCount = 0
    open internal(set) var cumulativeCPUResourceLimitExitCount = 0
    open internal(set) var cumulativeMemoryPressureExitCount = 0
    open internal(set) var cumulativeBadAccessExitCount = 0
    open internal(set) var cumulativeAbnormalExitCount = 0
    open internal(set) var cumulativeIllegalInstructionExitCount = 0
    open internal(set) var cumulativeAppWatchdogExitCount = 0
    open internal(set) var cumulativeSuspendedWithLockedFileExitCount = 0
    open internal(set) var cumulativeBackgroundTaskAssertionTimeoutExitCount = 0

    override init() { super.init() }

    convenience init(_ metric: BackgroundTerminationMetric) {
        self.init()
        cumulativeNormalAppExitCount = metric.normalTerminationCount
        cumulativeMemoryResourceLimitExitCount = metric.memoryLimitTerminationCount
        cumulativeCPUResourceLimitExitCount = metric.highCPUTerminationCount
        cumulativeMemoryPressureExitCount = metric.systemPressureTerminationCount
        cumulativeBadAccessExitCount = metric.badAccessTerminationCount
        cumulativeAbnormalExitCount = metric.abnormalTerminationCount
        cumulativeIllegalInstructionExitCount = metric.illegalInstructionTerminationCount
        cumulativeAppWatchdogExitCount = metric.watchdogTerminationCount
        cumulativeSuspendedWithLockedFileExitCount = metric.fileLockTerminationCount
        cumulativeBackgroundTaskAssertionTimeoutExitCount = metric.taskTimeoutTerminationCount
    }

    var dictionary: [String: Any] {
        ["cumulativeNormalAppExitCount": cumulativeNormalAppExitCount,
         "cumulativeMemoryResourceLimitExitCount": cumulativeMemoryResourceLimitExitCount,
         "cumulativeCPUResourceLimitExitCount": cumulativeCPUResourceLimitExitCount,
         "cumulativeMemoryPressureExitCount": cumulativeMemoryPressureExitCount,
         "cumulativeBadAccessExitCount": cumulativeBadAccessExitCount,
         "cumulativeAbnormalExitCount": cumulativeAbnormalExitCount,
         "cumulativeIllegalInstructionExitCount": cumulativeIllegalInstructionExitCount,
         "cumulativeAppWatchdogExitCount": cumulativeAppWatchdogExitCount,
         "cumulativeSuspendedWithLockedFileExitCount": cumulativeSuspendedWithLockedFileExitCount,
         "cumulativeBackgroundTaskAssertionTimeoutExitCount": cumulativeBackgroundTaskAssertionTimeoutExitCount]
    }
}

/// How the app's processes ended, in the foreground and the background.
open class MXAppExitMetric: MXMetric, @unchecked Sendable {
    open internal(set) var foregroundExitData = MXForegroundExitData()
    open internal(set) var backgroundExitData = MXBackgroundExitData()

    override var dictionary: [String: Any] {
        ["foregroundExitData": foregroundExitData.dictionary, "backgroundExitData": backgroundExitData.dictionary]
    }
}

/// Storage and the app's files.
open class MXDiskSpaceUsageMetric: MXMetric, @unchecked Sendable {
    open internal(set) var totalDiskSpaceUsedSize: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var totalDiskSpaceCapacity: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var totalBinaryFileSize: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var totalBinaryFileCount = 0
    open internal(set) var totalDataFileSize: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var totalDataFileCount = 0
    open internal(set) var totalCacheFolderSize: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
    open internal(set) var totalCloneSize: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)

    convenience init(size: TotalFileSizeMetric?, count: TotalFileCountMetric?, capacity: TotalDiskSpaceCapacityMetric?) {
        self.init()
        if let size {
            totalBinaryFileSize = size.binaryFileSize
            totalDataFileSize = size.dataFileSize
            totalCacheFolderSize = size.cacheFolderSize
            totalCloneSize = size.cloneSize
        }
        if let count {
            totalBinaryFileCount = count.binaryFileCount
            totalDataFileCount = count.dataFileCount
        }
        if let capacity {
            totalDiskSpaceCapacity = capacity.capacity
            totalDiskSpaceUsedSize = capacity.spaceUsed
        }
    }

    override var dictionary: [String: Any] {
        ["totalDiskSpaceUsedSize": "\(totalDiskSpaceUsedSize)", "totalDiskSpaceCapacity": "\(totalDiskSpaceCapacity)",
         "totalBinaryFileSize": "\(totalBinaryFileSize)", "totalBinaryFileCount": totalBinaryFileCount,
         "totalDataFileSize": "\(totalDataFileSize)", "totalDataFileCount": totalDataFileCount,
         "totalCacheFolderSize": "\(totalCacheFolderSize)", "totalCloneSize": "\(totalCloneSize)"]
    }
}

/// What a signpost's intervals cost.
open class MXSignpostIntervalData: NSObject, @unchecked Sendable {
    open internal(set) var histogrammedSignpostDuration = MXHistogram<UnitDuration>()
    open internal(set) var cumulativeCPUTime: Measurement<UnitDuration>?
    open internal(set) var averageMemory: MXAverage<UnitInformationStorage>?
    open internal(set) var cumulativeLogicalWrites: Measurement<UnitInformationStorage>?
    open internal(set) var cumulativeHitchTimeRatio: Measurement<Unit>?
}

/// The counts and costs of one signpost.
open class MXSignpostMetric: MXMetric, @unchecked Sendable {
    open internal(set) var signpostName: String = ""
    open internal(set) var signpostCategory: String = ""
    open internal(set) var signpostIntervalData: MXSignpostIntervalData?
    open internal(set) var totalCount: Int = 0

    override var dictionary: [String: Any] {
        ["signpostName": signpostName, "signpostCategory": signpostCategory, "totalCount": totalCount]
    }
}
