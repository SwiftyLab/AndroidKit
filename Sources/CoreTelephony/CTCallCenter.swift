import Foundation
import UIKitPlatform

/// A phone call, as `CTCallCenter` reports it.
open class CTCall: NSObject, @unchecked Sendable {
    private let identifier: String
    private let state: String

    init(callID: String, callState: String) {
        identifier = callID
        state = callState
        super.init()
    }

    /// A unique identifier, the same in every event of the call.
    open var callID: String { identifier }
    /// One of the `CTCallState…` strings.
    open var callState: String { state }

    open override var hash: Int { identifier.hashValue }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CTCall else { return false }
        return other.identifier == identifier && other.state == state
    }

    open override var description: String { "CTCall (\(identifier)) \(state)" }
}

/// The cellular calls going on, and their events. On Android they come from `TelephonyManager`'s call state
/// (idle, ringing, off the hook), which the app may read with `READ_PHONE_STATE`; calls are made up from its
/// changes (see docs/frameworks/system-frameworks.md).
open class CTCallCenter: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [CTCall] = []
    private var handler: ((CTCall) -> Void)?
    private var observation: (service: any CallStateService, token: Int)?
    private var lastState: PhoneCallState = .idle

    public override init() {
        super.init()
        guard let service = NetworkServices.callState else { return }
        if let state = service.currentCallState() {
            lastState = state
            switch state {
            case .idle: break
            case .ringing: calls = [CTCall(callID: Self.newID(), callState: CTCallStateIncoming)]
            case .offHook: calls = [CTCall(callID: Self.newID(), callState: CTCallStateConnected)]
            }
        }
        if let token = service.addObserver({ [weak self] state in self?.changed(to: state) }) {
            observation = (service, token)
        }
    }

    deinit {
        if let observation { observation.service.removeObserver(observation.token) }
    }

    /// Called on a global queue with each call's events: incoming, dialing, connected and disconnected.
    open var callEventHandler: ((CTCall) -> Void)? {
        get { lock.withLock { handler } }
        set { lock.withLock { handler = newValue } }
    }

    /// The calls going on; nil when there are none.
    open var currentCalls: Set<CTCall>? {
        lock.withLock { calls.isEmpty ? nil : Set(calls) }
    }

    private static func newID() -> String { UUID().uuidString }

    /// Turns a change of the phone's state into the events of its calls.
    func changed(to state: PhoneCallState) {
        let (events, handler) = lock.withLock { () -> ([CTCall], ((CTCall) -> Void)?) in
            let events = Self.events(from: lastState, to: state, calls: &calls)
            lastState = state
            return (events, self.handler)
        }
        guard let handler, !events.isEmpty else { return }
        nonisolated(unsafe) let deliver = handler
        DispatchQueue.global().async {
            for event in events { deliver(event) }
        }
    }

    /// The events a change of the phone's state means, given the calls going on (which it updates).
    static func events(from old: PhoneCallState, to new: PhoneCallState, calls: inout [CTCall]) -> [CTCall] {
        var events: [CTCall] = []
        func replace(_ call: CTCall, with state: String) {
            let next = CTCall(callID: call.callID, callState: state)
            if let index = calls.firstIndex(where: { $0.callID == call.callID }) { calls[index] = next }
            events.append(next)
        }
        switch (old, new) {
        case (_, .ringing) where !calls.contains(where: { $0.callState == CTCallStateIncoming }):
            // A new call rings; any going on stays.
            let call = CTCall(callID: newID(), callState: CTCallStateIncoming)
            calls.append(call)
            events.append(call)
        case (.ringing, .offHook):
            // The ringing call was answered; with another call going on, that one may have ended, which Android
            // doesn't say.
            for call in calls where call.callState == CTCallStateIncoming { replace(call, with: CTCallStateConnected) }
        case (.idle, .offHook):
            // An outgoing call: Android doesn't say when the other side answers, so it's reported dialing and then
            // connected.
            let call = CTCall(callID: newID(), callState: CTCallStateDialing)
            calls.append(call)
            events.append(call)
            replace(call, with: CTCallStateConnected)
        case (_, .idle):
            for call in calls { events.append(CTCall(callID: call.callID, callState: CTCallStateDisconnected)) }
            calls.removeAll()
        default:
            break
        }
        return events
    }
}
