import CoreMedia
import Dispatch
import Foundation
import Testing

@Suite struct PlaybackClockJourneyTests {
    private let one = CMTime(value: 1, timescale: 1)

    @Test func hostClockConversionsAndSharedIdentity() throws {
        let clock = CMClockGetHostTimeClock()
        let copy = CMClock(referencing: clock)
        #expect(CMClockGetTypeID() == CMClock.typeID)
        #expect(Set([copy, clock, CMClock.hostTimeClock]).count == 1)
        let stamp = CMClockGetTime(clock)
        let units = CMClockConvertHostTimeToSystemUnits(stamp)
        #expect(CMClockMakeHostTimeFromSystemUnits(units) == stamp)
        #expect(CMClock.convertSystemUnitsToHostTime(units) == stamp)
        let pair = try clock.anchorTime()
        #expect(pair.anchorTime == pair.referenceTime)
        var left = CMTime.invalid, right = CMTime.invalid
        #expect(CMClockGetAnchorTime(clock, clockTimeOut: &left, referenceClockTimeOut: &right) == noErr)
        #expect(left.isNumeric && left == right)
        #expect(!CMClockMightDrift(clock, otherClock: copy))
        #expect(!clock.implementsPreferredStartTimePattern && clock.nextPreferredStartTimePattern() == nil)
        let pattern = CMClock.StartTimePattern(clockStartTime: left, hostClockStartTime: right, deltaBetweenPreferredStartTimes: one)
        #expect(pattern.clockStartTime == pattern.hostClockStartTime && pattern.deltaBetweenPreferredStartTimes == one)
        CMClockInvalidate(copy)
        #expect(CMClockGetTime(copy).isNumeric)
    }

    @Test func changingClockSourcesKeepsStoppedPositionAndRejectsSelfReference() throws {
        let clock = CMClock.hostTimeClock
        var root: CMTimebase?, derived: CMTimebase?
        #expect(CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: clock, timebaseOut: &root) == noErr)
        let parent = try #require(root)
        #expect(CMTimebaseCreateWithSourceTimebase(allocator: nil, sourceTimebase: parent, timebaseOut: &derived) == noErr)
        let child = try #require(derived)
        #expect(CMTimebase.typeID == CMTimebaseGetTypeID())
        #expect(Set([parent, child, CMTimebase(referencing: child)]).count == 2)
        #expect(CMTimebaseCopySource(child) as? CMTimebase == parent)
        #expect(CMTimebaseCopySourceTimebase(child) == parent && CMTimebaseCopySourceClock(parent) == clock)
        #expect(CMTimebaseCopyUltimateSourceClock(child) == clock)
        #expect(CMTimebaseSetTime(child, time: one) == noErr)
        #expect(CMTimebaseSetSourceClock(child, clock) == noErr)
        #expect(child.sourceClock == clock && child.sourceTimebase == nil)
        #expect(CMTimebaseSetSourceTimebase(child, parent) == noErr)
        #expect(CMTimebaseSetSourceTimebase(child, child) == kCMTimebaseError_InvalidParameter)
        #expect(child.source as? CMTimebase == parent && child.time == one)
        child.source = clock
        #expect(child.sourceClock == clock && child.time == one)
        child.master = parent
        #expect(child.master as? CMTimebase == parent)
        #expect(child.masterTimebase == parent && parent.masterClock == clock)
        #expect(child.ultimateMasterClock == clock)
    }

    @Test func legacyClockLinksMatchTheCurrentAccessors() throws {
        let clock = CMClock.hostTimeClock
        let base = try CMTimebase(masterClock: clock)
        let track = try CMTimebase(masterTimebase: base)
        var root: CMTimebase?, child: CMTimebase?
        #expect(CMTimebaseCreateWithMasterClock(allocator: nil, masterClock: clock, timebaseOut: &root) == noErr)
        let parent = try #require(root)
        #expect(CMTimebaseCreateWithMasterTimebase(allocator: nil, masterTimebase: parent, timebaseOut: &child) == noErr)
        let playback = try #require(child)
        #expect(CMTimebaseGetMaster(playback) as? CMTimebase == parent)
        #expect(CMTimebaseGetMasterTimebase(playback) == parent && CMTimebaseGetMasterClock(parent) == clock)
        #expect(CMTimebaseGetUltimateMasterClock(playback) == clock)
        #expect(CMTimebaseSetMasterClock(playback, clock) == noErr)
        #expect(CMTimebaseCopyMasterClock(playback) == clock)
        #expect(CMTimebaseSetMasterTimebase(playback, track) == noErr)
        #expect(CMTimebaseCopyMasterTimebase(playback) == track)
        #expect(CMTimebaseCopyMaster(playback) as? CMTimebase == track)
        #expect(CMTimebaseCopyUltimateMasterClock(playback) == clock)
        CMTimebaseSetAnchorTime(playback, timebaseTime: one, immediateMasterTime: .zero)
        #expect(CMTimebaseGetTime(playback) == one)
        CMTimebaseSetRateAndAnchorTime(playback, rate: 2, anchorTime: one, immediateMasterTime: .zero)
        try track.setTime(one)
        #expect(playback.time == one * Int32(3))
    }

    @Test func mediaTimelineRescalesAndFreezesAgainstAStoppedSource() throws {
        let clock = CMClock.hostTimeClock
        let source = try CMTimebase(sourceClock: clock)
        let track = try CMTimebase(sourceTimebase: source)
        try source.setAnchorTime(one, referenceTime: clock.time)
        #expect(CMTimebaseSetAnchorTime(track, timebaseTime: .zero, immediateSourceTime: one) == noErr)
        #expect(CMTimebaseSetRate(track, rate: 2) == noErr)
        try source.setTime(one + one)
        #expect(CMTimebaseGetTime(track) == one + one)
        #expect(CMTimebaseGetRate(track) == 2 && CMTimebaseGetEffectiveRate(track) == 0)
        #expect(CMSyncGetTime(track) == track.timeAndRate.time)
        let scaled = CMTimebaseGetTimeWithTimeScale(track, timescale: 600, method: .default)
        #expect(scaled.value == 1200 && scaled == track.time(withTimescale: 30, rounding: .default))
        var time = CMTime.invalid, reference = CMTime.invalid, rate = 0.0
        #expect(CMTimebaseGetTimeAndRate(track, timeOut: &time, rateOut: &rate) == noErr)
        #expect(rate == 2 && time == scaled)
        try track.notificationBarrier()
        #expect(CMTimebaseNotificationBarrier(track) == noErr)
        let anchor = clock.time
        #expect(CMTimebaseSetRateAndAnchorTime(source, rate: 0.5, anchorTime: one, immediateSourceTime: anchor) == noErr)
        #expect(clock.convertTime(anchor, to: source) == one)
        #expect(clock.rate(relativeTo: source) == 2)
        #expect(try clock.rateAndAnchorTime(relativeTo: source).rate == 2)
        #expect(try track.rateAndAnchorTime(relativeTo: clock).rate == 1)
        #expect(CMSyncGetRelativeRate(track, relativeTo: clock) == 1)
        let status = CMSyncGetRelativeRateAndAnchorTime(track, relativeTo: clock, relativeRateOut: &rate,
            anchorTimeOut: &time, relativeToAnchorTimeOut: &reference)
        #expect(status == noErr && rate == 1 && reference.isNumeric && time.isNumeric)
        #expect(!CMSyncMightDrift(track, clock) && !clock.mightDrift(relativeTo: track))
        #expect(!track.mightDrift(relativeTo: source))
    }

    @Test func removedTimersCannotBeRescheduledThroughTheTimebase() throws {
        let track = try CMTimebase(sourceClock: .hostTimeClock)
        let timer = Timer(timeInterval: 60, repeats: false) { _ in }
        defer { timer.invalidate() }
        try track.addTimer(timer, on: .current)
        // Foundation can clamp distantFuture when converting it to a run-loop timer date.
        let suspended = timer.fireDate
        try track.setTimerNextFireTime(timer, fireTime: one)
        #expect(timer.fireDate == suspended)
        try track.setTimerToFireImmediately(timer)
        #expect(timer.fireDate < suspended)
        try track.removeTimer(timer)
        #expect(throws: (any Error).self) { try track.setTimerToFireImmediately(timer) }
        let source = DispatchSource.makeTimerSource(queue: .global())
        source.activate()
        defer { source.cancel() }
        let dispatch = try #require(source as? DispatchSource)
        #expect(CMTimebaseAddTimerDispatchSource(track, timerSource: dispatch) == noErr)
        #expect(CMTimebaseSetTimerDispatchSourceToFireImmediately(track, timerSource: dispatch) == noErr)
        #expect(CMTimebaseRemoveTimerDispatchSource(track, timerSource: dispatch) == noErr)
        #expect(CMTimebaseSetTimerDispatchSourceToFireImmediately(track, timerSource: dispatch) != noErr)
    }

    @Test func trimmedClipMapsToASlowerTimeline() throws {
        let epoch = CMTimeMakeWithEpoch(value: 30, timescale: 30, epoch: 4)
        #expect(CMTIME_IS_VALID(epoch) && epoch.epoch == 4 && CMTIME_IS_INVALID(.invalid))
        #expect(CMTIME_IS_POSITIVE_INFINITY(.positiveInfinity) && CMTIME_IS_NEGATIVE_INFINITY(.negativeInfinity))
        #expect(!CMTIME_HAS_BEEN_ROUNDED(epoch))
        var duration = one
        duration += one
        duration *= Int32(3)
        duration *= 0.5
        duration -= one
        #expect(duration == Int32(2) * one && -duration + duration == .zero)
        #expect(2.0 * duration == duration * 2.0)
        #expect(CMTimeMultiplyByRatio(duration, multiplier: 1, divisor: 2) == one)
        let clip = CMTimeRangeMake(start: one, duration: duration)
        let output = CMTimeRangeFromTimeToTime(start: .zero, end: duration * 2.0)
        #expect(CMTimeRangeGetEnd(clip) == one + duration)
        #expect(CMTimeRangeContainsTime(clip, time: one) && CMTimeRangeContainsTimeRange(output, otherRange: clip))
        #expect(CMTimeRangeEqual(CMTimeRangeGetIntersection(clip, otherRange: output), clip))
        #expect(Set([output, CMTimeRangeGetUnion(output, otherRange: clip)]).count == 1)
        #expect(CMTIMERANGE_IS_INDEFINITE(CMTimeRange(start: .zero, duration: .indefinite)))
        let mapping = CMTimeMappingMake(source: clip, target: output)
        #expect(CMTimeMappingCopyDescription(allocator: nil, mapping: mapping) != nil)
        CMTimeShow(duration)
        CMTimeRangeShow(clip)
        CMTimeMappingShow(mapping)
    }
}
