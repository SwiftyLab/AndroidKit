import Foundation
@testable import CoreTelephony
import Testing
import UIKitPlatform

final class FakeCallState: CallStateService, @unchecked Sendable {
    private let lock = NSLock()
    private var state: PhoneCallState?
    private var observers: [Int: @Sendable (PhoneCallState) -> Void] = [:]
    private(set) var removed: [Int] = []

    init(_ state: PhoneCallState?) { self.state = state }

    func currentCallState() -> PhoneCallState? { lock.withLock { state } }

    func addObserver(_ handler: @escaping @Sendable (PhoneCallState) -> Void) -> Int? {
        lock.withLock {
            guard state != nil else { return nil }
            observers[observers.count + 1] = handler
            return observers.count
        }
    }

    func removeObserver(_ token: Int) { lock.withLock { removed.append(token) } }

    func change(to next: PhoneCallState) {
        let handlers = lock.withLock { () -> [@Sendable (PhoneCallState) -> Void] in
            state = next
            return Array(observers.values)
        }
        for handler in handlers { handler(next) }
    }
}

@Suite(.serialized) struct CallCenterTests {
    @Test func anIncomingCallRingsConnectsAndEnds() throws {
        let phone = FakeCallState(.idle)
        NetworkServices.callStateOverride = phone
        defer { NetworkServices.callStateOverride = nil }
        let center = CTCallCenter()
        #expect(center.currentCalls == nil)
        let events = Inbox<CTCall>()
        center.callEventHandler = { events.put($0) }

        phone.change(to: .ringing)
        let incoming = try #require(events.wait { $0.callState == CTCallStateIncoming })
        #expect(center.currentCalls?.count == 1)
        phone.change(to: .offHook)
        let connected = try #require(events.wait { $0.callState == CTCallStateConnected })
        #expect(connected.callID == incoming.callID)
        #expect(center.currentCalls?.first?.callState == CTCallStateConnected)
        phone.change(to: .idle)
        let ended = try #require(events.wait { $0.callState == CTCallStateDisconnected })
        #expect(ended.callID == incoming.callID)
        #expect(center.currentCalls == nil)
    }

    @Test func anOutgoingCallDialsThenConnects() {
        var calls: [CTCall] = []
        let events = CTCallCenter.events(from: .idle, to: .offHook, calls: &calls)
        #expect(events.map(\.callState) == [CTCallStateDialing, CTCallStateConnected])
        #expect(Set(events.map(\.callID)).count == 1)
        #expect(calls.map(\.callState) == [CTCallStateConnected])
        // A second call rings while the first goes on (call waiting), then both end.
        let waiting = CTCallCenter.events(from: .offHook, to: .ringing, calls: &calls)
        #expect(waiting.map(\.callState) == [CTCallStateIncoming])
        #expect(calls.count == 2)
        let ended = CTCallCenter.events(from: .ringing, to: .idle, calls: &calls)
        #expect(ended.map(\.callState) == [CTCallStateDisconnected, CTCallStateDisconnected])
        #expect(calls.isEmpty)
    }

    @Test func aCallGoingOnAtStartIsCurrent() {
        NetworkServices.callStateOverride = FakeCallState(.offHook)
        defer { NetworkServices.callStateOverride = nil }
        #expect(CTCallCenter().currentCalls?.first?.callState == CTCallStateConnected)
        NetworkServices.callStateOverride = FakeCallState(nil)
        #expect(CTCallCenter().currentCalls == nil)
        NetworkServices.callStateOverride = nil
        #expect(CTCallCenter().currentCalls == nil)
    }
}
