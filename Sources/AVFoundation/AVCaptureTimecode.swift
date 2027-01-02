import Foundation
import CoreMedia

/// An SMPTE timecode: hours, minutes, seconds and frames at a frame duration.
public struct AVCaptureTimecode: @unchecked Sendable {
    /// Where timecodes come from.
    public enum SourceType: Int, @unchecked Sendable {
        /// Counted from frames since capture started.
        case frameCount = 0
        /// The device's clock.
        case realTimeClock = 1
        /// An external timecode device.
        case external = 2
    }

    /// A timecode source.
    open class Source: NSObject, @unchecked Sendable {
        private let _name: String
        private let _type: SourceType
        private let _uuid: UUID

        init(displayName: String, type: SourceType, uuid: UUID = UUID()) {
            _name = displayName
            _type = type
            _uuid = uuid
            super.init()
        }

        open var displayName: String { _name }
        open var type: AVCaptureTimecode.SourceType { _type }
        open var uuid: UUID { _uuid }
    }

    public var hours: UInt8
    public var minutes: UInt8
    public var seconds: UInt8
    public var frames: UInt8
    public var userBits: UInt32
    public var frameDuration: CMTime
    public var sourceType: AVCaptureTimecode.SourceType

    public init() {
        hours = 0
        minutes = 0
        seconds = 0
        frames = 0
        userBits = 0
        frameDuration = .invalid
        sourceType = .frameCount
    }

    public init(hours: UInt8, minutes: UInt8, seconds: UInt8, frames: UInt8, userBits: UInt32, frameDuration: CMTime,
                sourceType: AVCaptureTimecode.SourceType) {
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
        self.frames = frames
        self.userBits = userBits
        self.frameDuration = frameDuration
        self.sourceType = sourceType
    }

    /// Whole frames per second at the frame duration (30 for 29.97).
    var _framesPerSecond: Int64 {
        guard frameDuration.isNumeric, frameDuration.seconds > 0 else { return 30 }
        return max(1, Int64((1 / frameDuration.seconds).rounded()))
    }

    var _totalFrames: Int64 {
        let fps = _framesPerSecond
        return ((Int64(hours) * 60 + Int64(minutes)) * 60 + Int64(seconds)) * fps + Int64(frames)
    }

    init(totalFrames: Int64, like other: AVCaptureTimecode) {
        let fps = other._framesPerSecond
        let day = 24 * 3600 * fps
        var n = totalFrames % day
        if n < 0 { n += day }
        self.init(hours: UInt8(n / (3600 * fps)), minutes: UInt8(n / (60 * fps) % 60), seconds: UInt8(n / fps % 60),
                  frames: UInt8(n % fps), userBits: other.userBits, frameDuration: other.frameDuration, sourceType: other.sourceType)
    }

    /// The timecode some frames later (or earlier, for a negative count), wrapping at 24 hours.
    public static func advanced(_ timecode: AVCaptureTimecode, by framesToAdd: Int64) -> AVCaptureTimecode {
        AVCaptureTimecode(totalFrames: timecode._totalFrames + framesToAdd, like: timecode)
    }
}

extension AVCaptureTimecode: Equatable {
    public static func == (a: AVCaptureTimecode, b: AVCaptureTimecode) -> Bool {
        a.hours == b.hours && a.minutes == b.minutes && a.seconds == b.seconds && a.frames == b.frames && a.userBits == b.userBits
            && a.frameDuration == b.frameDuration && a.sourceType == b.sourceType
    }
}

/// What a timecode generator tells its delegate.
public protocol AVCaptureTimecodeGeneratorDelegate: NSObjectProtocol {
    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, transitionedTo synchronizationStatus: AVCaptureTimecodeGenerator.SynchronizationStatus,
                           for source: AVCaptureTimecode.Source)
    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, didReceiveUpdate timecode: AVCaptureTimecode, from source: AVCaptureTimecode.Source)
    func timecodeGenerator(_ generator: AVCaptureTimecodeGenerator, didUpdateAvailableSources availableSources: [AVCaptureTimecode.Source])
}

/// Makes timecodes from a frame count or the device's clock. Android has no external timecode sources, so
/// `availableSources` holds only those two.
open class AVCaptureTimecodeGenerator: NSObject, @unchecked Sendable {
    public enum SynchronizationStatus: Int, @unchecked Sendable {
        case unknown = 0, sourceSelected = 1, synchronizing = 2, synchronized = 3, timedOut = 4, sourceUnavailable = 5
        case sourceUnsupported = 6, notRequired = 7
    }

    private static let frameCount = AVCaptureTimecode.Source(displayName: "Frame Count", type: .frameCount,
                                                             uuid: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
    private static let clock = AVCaptureTimecode.Source(displayName: "Real Time Clock", type: .realTimeClock,
                                                        uuid: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)

    open class var frameCountSource: AVCaptureTimecode.Source { frameCount }
    open class var realTimeClockSource: AVCaptureTimecode.Source { clock }

    private let lock = NSLock()
    private var _source: AVCaptureTimecode.Source = AVCaptureTimecodeGenerator.frameCount
    private weak var _delegate: (any AVCaptureTimecodeGeneratorDelegate)?
    private var _queue: DispatchQueue?

    public override init() { super.init() }

    open var availableSources: [AVCaptureTimecode.Source] { [Self.frameCount, Self.clock] }
    open var currentSource: AVCaptureTimecode.Source { lock.withLock { _source } }
    open var delegate: (any AVCaptureTimecodeGeneratorDelegate)? { lock.withLock { _delegate } }
    open var delegateCallbackQueue: DispatchQueue? { lock.withLock { _queue } }
    open var synchronizationTimeout: TimeInterval = 5
    open var timecodeAlignmentOffset: TimeInterval = 0
    open var timecodeFrameDuration: CMTime = CMTime(value: 1, timescale: 30)

    open func setDelegate(_ delegate: (any AVCaptureTimecodeGeneratorDelegate)?, queue callbackQueue: DispatchQueue?) {
        lock.withLock {
            _delegate = delegate
            _queue = callbackQueue
        }
    }

    /// Switches to the source; the frame count and the clock need no synchronization.
    open func startSynchronization(source: AVCaptureTimecode.Source) {
        let known = availableSources.contains { $0.uuid == source.uuid }
        lock.withLock { if known { _source = source } }
        let status: SynchronizationStatus = known ? .notRequired : .sourceUnavailable
        guard let delegate, let queue = delegateCallbackQueue else { return }
        queue.async { delegate.timecodeGenerator(self, transitionedTo: status, for: source) }
    }

    /// The timecode to start from: zero for the frame count, the time of day for the clock.
    open func generateInitialTimecode() -> AVCaptureTimecode {
        let source = currentSource
        var timecode = AVCaptureTimecode(hours: 0, minutes: 0, seconds: 0, frames: 0, userBits: 0, frameDuration: timecodeFrameDuration,
                                         sourceType: source.type)
        if source.type == .realTimeClock {
            let now = Date().timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT()) + timecodeAlignmentOffset
            let day = now.truncatingRemainder(dividingBy: 86400)
            timecode = .advanced(timecode, by: Int64(day * Double(timecode._framesPerSecond)))
        }
        return timecode
    }
}
