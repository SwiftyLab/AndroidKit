// lint-allow: description: AnySubscriber's description is the name iOS gives it.
import Combine
import Foundation
import Testing

@Suite struct TerminalEventTests {
    private func verifyFailure<P: Publisher>(_ pipeline: P, source: PassthroughSubject<Int, TestError>,
                                             partial: [P.Output] = []) where P.Output: Equatable {
        let observer = RecordingSubscriber<P.Output, P.Failure>()
        pipeline.subscribe(observer)
        source.send(2)
        source.send(4)
        source.send(completion: .failure(.failed))
        source.send(completion: .finished)
        #expect(observer.values == partial)
        #expect(observer.completions.count == 1)
        guard case .failure(let error)? = observer.completions.first else {
            Issue.record("Expected the upstream error")
            return
        }
        #expect((error as? TestError) == .failed)
    }

    @Test func partialReductionsAreNotEmittedAfterUpstreamFailure() {
        func check<P: Publisher>(_ make: (PassthroughSubject<Int, TestError>) -> P) where P.Output: Equatable {
            let source = PassthroughSubject<Int, TestError>()
            verifyFailure(make(source), source: source)
        }
        check { $0.count() }
        check { $0.max() }
        check { $0.tryMin(by: <) }
        check { $0.reduce(0, +) }
        check { $0.tryReduce(0, +) }
        check { $0.last() }
        check { $0.last(where: { $0 > 0 }) }
        check { $0.tryLast(where: { $0 > 0 }) }
        check { $0.first(where: { $0 > 10 }) }
        check { $0.tryFirst(where: { $0 > 10 }) }
        check { $0.contains(11) }
        check { $0.contains(where: { $0 > 10 }) }
        check { $0.tryContains(where: { $0 > 10 }) }
        check { $0.allSatisfy { $0 > 0 } }
        check { $0.tryAllSatisfy { $0 > 0 } }
        let empty = PassthroughSubject<Int, TestError>()
        let first = RecordingSubscriber<Int, TestError>()
        empty.first().subscribe(first)
        empty.send(completion: .failure(.other))
        #expect(first.events == [.subscription, .completion(.failure(.other))])
    }

    @Test func transformsForwardValuesBeforeTheOriginalError() {
        let mapping = PassthroughSubject<Int, TestError>()
        verifyFailure(mapping.tryCompactMap { $0 == 2 ? nil : $0 }, source: mapping, partial: [4])
        let unique = PassthroughSubject<Int, TestError>()
        verifyFailure(unique.tryRemoveDuplicates(by: ==), source: unique, partial: [2, 4])
        let limited = PassthroughSubject<Int, TestError>()
        verifyFailure(limited.tryPrefix(while: { $0 < 6 }), source: limited, partial: [2, 4])
        let source = PassthroughSubject<Int, TestError>()
        verifyFailure(source.flatMap { Just($0 * 3) }, source: source, partial: [6, 12])
    }

    @Test func oneValueShortcutsPreserveAbsenceAndTypedFailures() {
        let missing: Int? = nil
        let present: Int? = 7
        #expect(missing.publisher.collect().output == [])
        #expect(present.publisher.collect().output == [7])
        #expect(present.publisher.contains(7).output == true)
        #expect(missing.publisher.contains(7).output == nil)
        let success = Result<Int, TestError>.success(99)
        let failure = Result<Int, TestError>.failure(.other)
        #expect(success.publisher.count().result == .success(1))
        #expect(failure.publisher.count().result == .failure(.other))
        guard case .failure(let error) = failure.publisher.tryMax(by: <).result else {
            Issue.record("Erasing a failure must not convert it into a value")
            return
        }
        #expect((error as? TestError) == .other)
    }

    @Test func aSubjectSubscriberAndAnAnonymousSubscriberKeepTheirRoles() {
        let subject = PassthroughSubject<Int, Never>()
        let target = AnySubscriber(subject)
        let observed = RecordingSubscriber<Int, Never>()
        subject.subscribe(observed)
        let source = PassthroughSubject<Int, Never>()
        var inspected: [Int] = []
        source.breakpoint(receiveOutput: { inspected.append($0); return false }).subscribe(target)
        source.send(5)
        source.send(completion: .finished)
        #expect(inspected == [5] && observed.values == [5])
        #expect(observed.completions == [.finished])
        let anonymous = AnySubscriber<Int, Never>()
        #expect(anonymous.description == "Anonymous AnySubscriber")
        #expect(anonymous.receive(3) == .none)
    }

    @Test func terminalEventDuringAnAsyncRequestIsDeliveredOnlyOnce() async {
        let upstream = PassthroughSubject<Int, TestError>()
        var iterator = upstream.handleEvents(receiveRequest: { _ in
            upstream.send(completion: .failure(.other))
        }).values.makeAsyncIterator()
        do {
            _ = try await iterator.next()
            Issue.record("A waiting iterator must receive the failure")
        } catch {
            #expect((error as? TestError) == .other)
        }
        do {
            let next = try await iterator.next()
            #expect(next == nil)
        } catch {
            Issue.record("The terminal error was delivered twice")
        }
    }
}
