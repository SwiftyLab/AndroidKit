@testable import CoreMedia
import Testing

@Suite struct ExternalTimeSourceTests {
    /// Models a media device whose clock reports two ticks per host tick.
    private final class DeviceClock: _SyncNode {
        let _effectiveRate = 2.0
        func _time(atHost host: CMTime) -> CMTime {
            CMTimeMultiplyByFloat64(host, multiplier: _effectiveRate)
        }
        func _hostTime(at time: CMTime) -> CMTime {
            CMTimeMultiplyByFloat64(time, multiplier: 1 / _effectiveRate)
        }
    }

    @Test func nestedTimebaseFallsBackToHostClockAndPreservesDeviceRate() throws {
        let host = CMClock.hostTimeClock
        let device = CMTimebase(source: DeviceClock())
        let playback = try CMTimebase(sourceTimebase: device)
        try device.setRateAndAnchorTime(rate: 1, anchorTime: .zero, referenceTime: .zero)
        try playback.setRateAndAnchorTime(rate: 0.5, anchorTime: .zero, referenceTime: .zero)
        #expect(device.sourceClock == nil)
        #expect(playback.sourceTimebase == device)
        #expect(playback.ultimateSourceClock == host)
        #expect(device.effectiveRate == 2)
        #expect(playback.effectiveRate == 1)
        let position = CMTime(value: 1200, timescale: 600)
        let doubled = CMTime(value: 2400, timescale: 600)
        #expect(host.convertTime(position, to: device) == doubled)
        #expect(host.convertTime(position, to: playback) == position)
        #expect(playback.convertTime(position, to: host) == position)

        device.source = host
        #expect(device.sourceClock == host)
        #expect(playback.effectiveRate == 0.5)
        #expect(playback.ultimateSourceClock == host)
    }
}
