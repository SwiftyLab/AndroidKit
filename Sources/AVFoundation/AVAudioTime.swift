// AVFAudio's times: a host time (here nanoseconds of the monotonic clock, so one host tick is a nanosecond) and a
// sample time at a rate, either or both. Pure Swift.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

open class AVAudioTime: NSObject, @unchecked Sendable {
    public let isHostTimeValid: Bool
    public let hostTime: UInt64
    public let isSampleTimeValid: Bool
    public let sampleTime: AVAudioFramePosition
    public let sampleRate: Double

    public init(hostTime: UInt64) {
        isHostTimeValid = true
        self.hostTime = hostTime
        isSampleTimeValid = false
        sampleTime = 0
        sampleRate = 0
        super.init()
    }

    public init(sampleTime: AVAudioFramePosition, atRate sampleRate: Double) {
        isHostTimeValid = false
        hostTime = 0
        isSampleTimeValid = true
        self.sampleTime = sampleTime
        self.sampleRate = sampleRate
        super.init()
    }

    public init(hostTime: UInt64, sampleTime: AVAudioFramePosition, atRate sampleRate: Double) {
        isHostTimeValid = true
        self.hostTime = hostTime
        isSampleTimeValid = true
        self.sampleTime = sampleTime
        self.sampleRate = sampleRate
        super.init()
    }

    public init(audioTimeStamp ts: UnsafePointer<AudioTimeStamp>, sampleRate: Double) {
        let t = ts.pointee
        isHostTimeValid = t.mFlags.contains(.hostTimeValid)
        hostTime = t.mHostTime
        isSampleTimeValid = t.mFlags.contains(.sampleTimeValid)
        sampleTime = AVAudioFramePosition(t.mSampleTime)
        self.sampleRate = sampleRate
        super.init()
    }

    open var audioTimeStamp: AudioTimeStamp {
        var flags: AudioTimeStampFlags = []
        if isHostTimeValid { flags.insert(.hostTimeValid) }
        if isSampleTimeValid { flags.insert(.sampleTimeValid) }
        return AudioTimeStamp(mSampleTime: Float64(sampleTime), mHostTime: hostTime, mRateScalar: 1, mWordClockTime: 0,
                              mSMPTETime: SMPTETime(), mFlags: flags, mReserved: 0)
    }

    /// This time with what it lacks worked out from `anchorTime`, which has both host and sample times.
    open func extrapolateTime(fromAnchor anchorTime: AVAudioTime) -> AVAudioTime? {
        guard anchorTime.isHostTimeValid, anchorTime.isSampleTimeValid, anchorTime.sampleRate > 0 else { return nil }
        let rate = isSampleTimeValid && sampleRate > 0 ? sampleRate : anchorTime.sampleRate
        if isHostTimeValid && isSampleTimeValid { return self }
        if isSampleTimeValid {
            let seconds = Double(sampleTime) / rate - Double(anchorTime.sampleTime) / anchorTime.sampleRate
            let host = Int64(anchorTime.hostTime) + Int64(seconds * 1e9)
            return AVAudioTime(hostTime: UInt64(max(host, 0)), sampleTime: sampleTime, atRate: rate)
        }
        if isHostTimeValid {
            let seconds = (Double(hostTime) - Double(anchorTime.hostTime)) / 1e9
            let sample = anchorTime.sampleTime + AVAudioFramePosition((seconds * rate).rounded())
            return AVAudioTime(hostTime: hostTime, sampleTime: sample, atRate: rate)
        }
        return nil
    }

    open class func hostTime(forSeconds seconds: TimeInterval) -> UInt64 { UInt64(max(seconds, 0) * 1e9) }
    open class func seconds(forHostTime hostTime: UInt64) -> TimeInterval { Double(hostTime) / 1e9 }

    /// The host clock now.
    static var now: UInt64 { DispatchTime.now().uptimeNanoseconds }
}
