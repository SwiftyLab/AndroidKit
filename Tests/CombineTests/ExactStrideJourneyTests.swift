import Combine
import Foundation
import Testing

@Suite struct ExactStrideJourneyTests {
    @Test func integralDelaysMustFitTheSchedulerRepresentation() {
        typealias Immediate = ImmediateScheduler.SchedulerTimeType.Stride
        typealias Queue = OperationQueue.SchedulerTimeType.Stride
        typealias Loop = RunLoop.SchedulerTimeType.Stride
        #expect(Immediate(exactly: Int16(-5))?.magnitude == -5)
        #expect(Queue(exactly: UInt8(3)) == .seconds(3))
        #expect(Loop(exactly: Int64(120)) == .seconds(120))
        #expect(Immediate(exactly: UInt64.max) == nil)
        #expect(Queue(exactly: UInt64.max) == nil)
        #expect(Loop(exactly: UInt64.max) == nil)
    }
}
