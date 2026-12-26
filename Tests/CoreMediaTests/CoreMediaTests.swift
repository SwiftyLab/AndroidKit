import Testing
import Foundation
import CoreMedia

@Suite struct CMTimeTests {
    @Test func makingAndSeconds() {
        let t = CMTime(value: 3, timescale: 2)
        #expect(t.seconds == 1.5)
        #expect(t.isValid && t.isNumeric && !t.isIndefinite)
        #expect(CMTimeMake(value: 10, timescale: 4) == CMTime(value: 5, timescale: 2))
        #expect(CMTime(seconds: 2.5, preferredTimescale: 600).value == 1500)
        #expect(CMTimeGetSeconds(CMTimeMakeWithSeconds(0.25, preferredTimescale: 1000)) == 0.25)
        #expect(CMTime.zero.seconds == 0)
        #expect(!CMTime.invalid.isValid)
        #expect(CMTime.indefinite.isIndefinite)
        #expect(CMTime.indefinite.seconds.isNaN)
        #expect(CMTime.positiveInfinity.seconds == .infinity)
        #expect(CMTIME_IS_INDEFINITE(.indefinite))
        #expect(CMTIME_IS_NUMERIC(CMTime(value: 1, timescale: 1)))
    }

    @Test func comparingAcrossTimescales() {
        let a = CMTime(value: 1, timescale: 3), b = CMTime(value: 333, timescale: 1000)
        #expect(a > b)
        #expect(CMTimeCompare(a, b) == 1)
        #expect(CMTime(value: 2, timescale: 4) == CMTime(value: 1, timescale: 2))
        #expect(CMTime(value: 2, timescale: 4).hashValue == CMTime(value: 1, timescale: 2).hashValue)
        #expect(CMTime.negativeInfinity < .zero)
        #expect(CMTime.positiveInfinity > CMTime(value: .max, timescale: 1))
        #expect([CMTime(value: 3, timescale: 1), .zero, CMTime(value: 1, timescale: 2)].sorted() == [.zero, CMTime(value: 1, timescale: 2), CMTime(value: 3, timescale: 1)])
        #expect(CMTimeMaximum(a, b) == a)
        #expect(CMTimeMinimum(a, b) == b)
        // Very large values compare without overflowing.
        #expect(CMTime(value: .max, timescale: 1) > CMTime(value: .max, timescale: 2))
    }

    @Test func arithmetic() {
        let sum = CMTime(value: 1, timescale: 2) + CMTime(value: 1, timescale: 3)
        #expect(sum == CMTime(value: 5, timescale: 6))
        #expect(CMTimeSubtract(CMTime(value: 1, timescale: 1), CMTime(value: 1, timescale: 4)) == CMTime(value: 3, timescale: 4))
        #expect(CMTimeMultiply(CMTime(value: 3, timescale: 10), multiplier: 4) == CMTime(value: 6, timescale: 5))
        #expect(CMTimeMultiplyByFloat64(CMTime(value: 600, timescale: 600), multiplier: 2.5).seconds == 2.5)
        // The timescale stays, so a coarse one rounds.
        #expect(CMTimeMultiplyByFloat64(CMTime(value: 1, timescale: 1), multiplier: 2.5) == CMTime(value: 3, timescale: 1))
        #expect((CMTime.positiveInfinity + CMTime(value: 1, timescale: 1)).seconds == .infinity)
        #expect(!(CMTime.invalid + .zero).isValid)
        #expect(CMTimeConvertScale(CMTime(value: 1, timescale: 3), timescale: 1000, method: .roundHalfAwayFromZero).value == 333)
        #expect(CMTimeAbsoluteValue(CMTime(value: -4, timescale: 1)) == CMTime(value: 4, timescale: 1))
    }

    @Test func codingRoundTrips() throws {
        let t = CMTime(value: 1234, timescale: 600)
        let back = try JSONDecoder().decode(CMTime.self, from: JSONEncoder().encode(t))
        #expect(back == t)
        #expect(back.timescale == 600)
    }
}

@Suite struct CMTimeRangeTests {
    @Test func rangesContainIntersectAndUnion() {
        let a = CMTimeRange(start: CMTime(value: 1, timescale: 1), duration: CMTime(value: 4, timescale: 1))
        #expect(a.end == CMTime(value: 5, timescale: 1))
        #expect(a.containsTime(CMTime(value: 1, timescale: 1)))
        #expect(!a.containsTime(CMTime(value: 5, timescale: 1)))
        let b = CMTimeRange(start: CMTime(value: 3, timescale: 1), end: CMTime(value: 8, timescale: 1))
        #expect(a.intersection(b) == CMTimeRange(start: CMTime(value: 3, timescale: 1), end: CMTime(value: 5, timescale: 1)))
        #expect(a.union(b) == CMTimeRange(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 8, timescale: 1)))
        #expect(a.containsTimeRange(CMTimeRange(start: CMTime(value: 2, timescale: 1), duration: CMTime(value: 1, timescale: 1))))
        #expect(CMTimeRange.zero.isEmpty)
        #expect(!CMTimeRange.invalid.isValid)
    }
}
