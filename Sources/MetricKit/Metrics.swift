// The value types of MetricKit's Swift API: the metrics a `MetricReport` carries, their units and statistics.
// All are plain Codable values; MetricManager.swift says which ones Android fills in.

import Foundation

// MARK: Units

/// Average pixel luminance, in APL (percent of the display's full brightness).
public final class AveragePixelLuminance: Dimension, @unchecked Sendable {
    /// The unit everything converts through: APL itself.
    static let apl = AveragePixelLuminance(symbol: "apl", converter: UnitConverterLinear(coefficient: 1))

    public override static func baseUnit() -> AveragePixelLuminance { apl }
}

/// Time spent hitching per unit of time spent animating, in milliseconds per second.
public final class HitchTimeRatio: Dimension, @unchecked Sendable {
    /// Milliseconds of hitch per second of animation.
    static let millisecondsPerSecond = HitchTimeRatio(symbol: "ms per s", converter: UnitConverterLinear(coefficient: 1))

    public override static func baseUnit() -> HitchTimeRatio { millisecondsPerSecond }
}

/// Cellular signal strength, in bars.
public final class SignalBars: Dimension, @unchecked Sendable {
    /// One bar of signal.
    static let bars = SignalBars(symbol: "bars", converter: UnitConverterLinear(coefficient: 1))

    public override static func baseUnit() -> SignalBars { bars }
}

// MARK: Statistics

/// An average with its sample count and spread.
public struct AverageStatistics<DimensionType>: Sendable, Codable, Hashable where DimensionType: Dimension {
    public let average: Measurement<DimensionType>
    public let count: Int
    public let standardDeviation: Double?

    init(average: Measurement<DimensionType>, count: Int, standardDeviation: Double? = nil) {
        self.average = average
        self.count = count
        self.standardDeviation = standardDeviation
    }
}

/// Values counted in ranges.
public struct Histogram<DimensionType>: Sendable, Codable, Hashable where DimensionType: Dimension {
    /// One range and how many values fell in it.
    public struct Bucket: Sendable, Codable, Hashable {
        public let lowerBound: Measurement<DimensionType>
        public let upperBound: Measurement<DimensionType>
        public let count: Int

        init(lowerBound: Measurement<DimensionType>, upperBound: Measurement<DimensionType>, count: Int) {
            self.lowerBound = lowerBound
            self.upperBound = upperBound
            self.count = count
        }
    }

    public let buckets: [Histogram<DimensionType>.Bucket]

    init(buckets: [Histogram<DimensionType>.Bucket]) { self.buckets = buckets }
}

extension Histogram where DimensionType == UnitDuration {
    /// Durations counted in buckets of `width` seconds, starting at 0. Empty buckets are left out.
    init(durations: [TimeInterval], width: TimeInterval) {
        var counts: [Int: Int] = [:]
        for duration in durations { counts[Int(max(0, duration) / width), default: 0] += 1 }
        buckets = counts.keys.sorted().map { index in
            Bucket(lowerBound: Measurement(value: Double(index) * width, unit: .seconds),
                   upperBound: Measurement(value: Double(index + 1) * width, unit: .seconds), count: counts[index]!)
        }
    }
}

// MARK: Metric groups

/// A family of metrics, as a report's results are grouped.
public struct MetricGroup: RawRepresentable, Sendable, Codable, Hashable {
    public typealias RawValue = String
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public static let animation = MetricGroup(rawValue: "animation")
    public static let appLaunch = MetricGroup(rawValue: "appLaunch")
    public static let appRuntime = MetricGroup(rawValue: "appRuntime")
    public static let appTermination = MetricGroup(rawValue: "appTermination")
    public static let applicationResponsiveness = MetricGroup(rawValue: "applicationResponsiveness")
    public static let cellularCondition = MetricGroup(rawValue: "cellularCondition")
    public static let cpu = MetricGroup(rawValue: "cpu")
    public static let diskIO = MetricGroup(rawValue: "diskIO")
    public static let diskSpaceUsage = MetricGroup(rawValue: "diskSpaceUsage")
    public static let display = MetricGroup(rawValue: "display")
    public static let frameStatistics = MetricGroup(rawValue: "frameStatistics")
    public static let gpu = MetricGroup(rawValue: "gpu")
    public static let locationActivity = MetricGroup(rawValue: "locationActivity")
    public static let memory = MetricGroup(rawValue: "memory")
    public static let networkTransfer = MetricGroup(rawValue: "networkTransfer")
    public static let signpost = MetricGroup(rawValue: "signpost")
}

// MARK: Metrics

/// How long the app took to come back from the background.
public struct ApplicationResumeTimeMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<UnitDuration>
}

/// How the app's background processes ended.
public struct BackgroundTerminationMetric: Sendable, Codable, Hashable {
    public let abnormalTerminationCount: Int
    public let badAccessTerminationCount: Int
    public let fileLockTerminationCount: Int
    public let highCPUTerminationCount: Int
    public let illegalInstructionTerminationCount: Int
    public let memoryLimitTerminationCount: Int
    public let normalTerminationCount: Int
    public let systemPressureTerminationCount: Int
    public let taskTimeoutTerminationCount: Int
    public let watchdogTerminationCount: Int
}

/// How the app's foreground processes ended.
public struct ForegroundTerminationMetric: Sendable, Codable, Hashable {
    public let abnormalTerminationCount: Int
    public let badAccessTerminationCount: Int
    public let illegalInstructionTerminationCount: Int
    public let memoryLimitTerminationCount: Int
    public let normalTerminationCount: Int
    public let watchdogTerminationCount: Int
}

/// CPU instructions retired.
public struct CPUInstructionsCountMetric: Sendable, Codable, Hashable {
    public let value: Int
}

/// CPU time used.
public struct CPUTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// Time spent at each cellular signal strength.
public struct CellularConditionTimeMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<SignalBars>
}

/// How long launches took, including the launch tasks the app tracked.
public struct ExtendedLaunchMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<UnitDuration>
}

/// GPU time used.
public struct GPUTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// How long the main thread stopped responding.
public struct HangTimeMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<UnitDuration>
}

/// Frames that were late during animations and scrolling.
public struct HitchTimeMetric: Sendable, Codable, Hashable {
    public let ratio: Measurement<HitchTimeRatio>
    public let totalAnimationTime: Measurement<UnitDuration>
    public let totalHitchTime: Measurement<UnitDuration>
}

/// Time location services ran at each accuracy.
public struct LocationActivityTimeMetric: Sendable, Codable, Hashable {
    public let bestAccuracy: Measurement<UnitDuration>
    public let bestAccuracyForNavigation: Measurement<UnitDuration>
    public let oneHundredMeter: Measurement<UnitDuration>
    public let oneKilometer: Measurement<UnitDuration>
    public let reducedAccuracy: Measurement<UnitDuration>
    public let tenMeters: Measurement<UnitDuration>
    public let threeKilometers: Measurement<UnitDuration>
}

/// Bytes the app asked to write.
public struct LogicalDiskWritesMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// The frame rate of one Metal layer.
public struct MetalFrameRateMetric: Sendable, Codable, Hashable {
    public let activeDrawingDuration: Measurement<UnitDuration>
    public let frameCount: Int
    public let framesPerSecond: Measurement<UnitFrequency>
    public let layerName: String
}

/// Time to the first frame of launches the system prepared ahead.
public struct OptimizedTimeToFirstDrawMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<UnitDuration>
}

/// The most memory the app used.
public struct PeakMemoryMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// How bright the app's pixels were.
public struct PixelLuminanceMetric: Sendable, Codable, Hashable {
    public let value: AverageStatistics<AveragePixelLuminance>
}

/// What the intervals of one signpost cost.
public struct SignpostIntervalMetric: Sendable, Codable, Hashable {
    public let averageMemory: AverageStatistics<UnitInformationStorage>?
    public let cpuTime: Measurement<UnitDuration>?
    public let hitchTimeRatio: Measurement<HitchTimeRatio>?
    public let logicalWrites: Measurement<UnitInformationStorage>?
    public let signpostCategory: String
    public let signpostDuration: Histogram<UnitDuration>
    public let signpostName: String
    public let totalAnimationTime: Measurement<UnitDuration>?
    public let totalCount: Int
    public let totalHitchTime: Measurement<UnitDuration>?
}

/// Memory the app kept while suspended.
public struct SuspendedMemoryMetric: Sendable, Codable, Hashable {
    public let value: AverageStatistics<UnitInformationStorage>
}

/// Time to the first frame of launches.
public struct TimeToFirstDrawMetric: Sendable, Codable, Hashable {
    public let histogram: Histogram<UnitDuration>
}

/// Time playing audio in the background.
public struct TotalBackgroundAudioTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// Time using location in the background.
public struct TotalBackgroundLocationTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// Time running in the background.
public struct TotalBackgroundTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// Bytes received over cellular.
public struct TotalCellularDownloadMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// Bytes sent over cellular.
public struct TotalCellularUploadMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// The device's storage.
public struct TotalDiskSpaceCapacityMetric: Sendable, Codable, Hashable {
    public let capacity: Measurement<UnitInformationStorage>
    public let spaceUsed: Measurement<UnitInformationStorage>
}

/// How many files the app has.
public struct TotalFileCountMetric: Sendable, Codable, Hashable {
    public let binaryFileCount: Int
    public let dataFileCount: Int
}

/// How much the app's files take.
public struct TotalFileSizeMetric: Sendable, Codable, Hashable {
    public let binaryFileSize: Measurement<UnitInformationStorage>
    public let cacheFolderSize: Measurement<UnitInformationStorage>
    public let cloneSize: Measurement<UnitInformationStorage>
    public let dataFileSize: Measurement<UnitInformationStorage>
}

/// Time running in the foreground.
public struct TotalForegroundTimeMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitDuration>
}

/// Bytes received over Wi-Fi.
public struct TotalWiFiDownloadMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// Bytes sent over Wi-Fi.
public struct TotalWiFiUploadMetric: Sendable, Codable, Hashable {
    public let value: Measurement<UnitInformationStorage>
}

/// One metric of a report.
public enum MetricResult: Sendable, Codable, Hashable {
    case applicationResumeTime(ApplicationResumeTimeMetric)
    case backgroundTermination(BackgroundTerminationMetric)
    case cellularConditionTime(CellularConditionTimeMetric)
    case cpuInstructionsCount(CPUInstructionsCountMetric)
    case cpuTime(CPUTimeMetric)
    case extendedLaunch(ExtendedLaunchMetric)
    case foregroundTermination(ForegroundTerminationMetric)
    case gpuTime(GPUTimeMetric)
    case hangTime(HangTimeMetric)
    case hitchTime(HitchTimeMetric)
    case locationActivityTime(LocationActivityTimeMetric)
    case logicalDiskWrites(LogicalDiskWritesMetric)
    case metalFrameRate(MetalFrameRateMetric)
    case optimizedTimeToFirstDraw(OptimizedTimeToFirstDrawMetric)
    case peakMemory(PeakMemoryMetric)
    case pixelLuminance(PixelLuminanceMetric)
    case signpostInterval(SignpostIntervalMetric)
    case suspendedMemory(SuspendedMemoryMetric)
    case timeToFirstDraw(TimeToFirstDrawMetric)
    case totalBackgroundAudioTime(TotalBackgroundAudioTimeMetric)
    case totalBackgroundLocationTime(TotalBackgroundLocationTimeMetric)
    case totalBackgroundTime(TotalBackgroundTimeMetric)
    case totalCellularDownload(TotalCellularDownloadMetric)
    case totalCellularUpload(TotalCellularUploadMetric)
    case totalDiskSpaceCapacity(TotalDiskSpaceCapacityMetric)
    case totalFileCount(TotalFileCountMetric)
    case totalFileSize(TotalFileSizeMetric)
    case totalForegroundTime(TotalForegroundTimeMetric)
    case totalWiFiDownload(TotalWiFiDownloadMetric)
    case totalWiFiUpload(TotalWiFiUploadMetric)

    /// The family the metric belongs to.
    public var metricGroup: MetricGroup {
        switch self {
        case .hitchTime: return .animation
        case .applicationResumeTime, .extendedLaunch, .optimizedTimeToFirstDraw, .timeToFirstDraw: return .appLaunch
        case .totalBackgroundAudioTime, .totalBackgroundLocationTime, .totalBackgroundTime, .totalForegroundTime:
            return .appRuntime
        case .backgroundTermination, .foregroundTermination: return .appTermination
        case .hangTime: return .applicationResponsiveness
        case .cellularConditionTime: return .cellularCondition
        case .cpuInstructionsCount, .cpuTime: return .cpu
        case .logicalDiskWrites: return .diskIO
        case .totalDiskSpaceCapacity, .totalFileCount, .totalFileSize: return .diskSpaceUsage
        case .pixelLuminance: return .display
        case .metalFrameRate: return .frameStatistics
        case .gpuTime: return .gpu
        case .locationActivityTime: return .locationActivity
        case .peakMemory, .suspendedMemory: return .memory
        case .totalCellularDownload, .totalCellularUpload, .totalWiFiDownload, .totalWiFiUpload: return .networkTransfer
        case .signpostInterval: return .signpost
        }
    }
}
