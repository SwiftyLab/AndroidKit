import Foundation
import UIKitPlatform

/// Called with the app's cellular data state when it changes.
public typealias CellularDataRestrictionDidUpdateNotifier = (CTCellularDataRestrictedState) -> Void

/// Whether the app may use cellular data.
public enum CTCellularDataRestrictedState: UInt, Sendable {
    case restrictedStateUnknown = 0
    case restricted = 1
    case notRestricted = 2
}

/// The app's cellular data state. On Android it's Data Saver's: `restricted` while Data Saver restricts the app's
/// data (`RESTRICT_BACKGROUND_STATUS_ENABLED`), `notRestricted` otherwise, and `restrictedStateUnknown` until the
/// system has reported the network (or without `ACCESS_NETWORK_STATE`).
open class CTCellularData: NSObject, @unchecked Sendable {
    private let connectivity: (any ConnectivityService)?
    private let lock = NSLock()
    private var token: Int?
    private var lastState: CTCellularDataRestrictedState

    /// Called on the main queue: once soon after it's set, with the state then, and after every change.
    open var cellularDataRestrictionDidUpdateNotifier: CellularDataRestrictionDidUpdateNotifier? {
        didSet {
            guard cellularDataRestrictionDidUpdateNotifier != nil else { return }
            let state = restrictedState
            DispatchQueue.main.async { [weak self] in self?.notify(state, force: true) }
        }
    }

    open var restrictedState: CTCellularDataRestrictedState { Self.state(connectivity?.currentPath()) }

    public override init() {
        connectivity = NetworkServices.connectivity
        lastState = Self.state(connectivity?.currentPath())
        super.init()
        observe()
    }

    init(connectivity: (any ConnectivityService)?) {
        self.connectivity = connectivity
        lastState = Self.state(connectivity?.currentPath())
        super.init()
        observe()
    }

    deinit {
        if let token { connectivity?.removeObserver(token) }
    }

    private func observe() {
        token = connectivity?.addObserver { [weak self] path in
            let state = Self.state(path)
            DispatchQueue.main.async { self?.notify(state, force: false) }
        }
    }

    private func notify(_ state: CTCellularDataRestrictedState, force: Bool) {
        let changed = lock.withLock { () -> Bool in
            defer { lastState = state }
            return lastState != state
        }
        if changed || force { cellularDataRestrictionDidUpdateNotifier?(state) }
    }

    static func state(_ path: NetworkPathSnapshot?) -> CTCellularDataRestrictedState {
        guard let path else { return .restrictedStateUnknown }
        return path.isConstrained ? .restricted : .notRestricted
    }
}

/// A CoreTelephony error: its domain (`kCTErrorDomain…`) and code.
public struct CTError: Sendable {
    public var domain: Int32
    public var error: Int32

    public init() {
        domain = 0
        error = 0
    }

    public init(domain: Int32, error: Int32) {
        self.domain = domain
        self.error = error
    }
}

/// No error.
public var kCTErrorDomainNoError: Int { 0 }
/// A POSIX `errno` code.
public var kCTErrorDomainPOSIX: Int { 1 }
/// A Mach error code.
public var kCTErrorDomainMach: Int { 2 }

/// The `CTCall.callState` values.
@available(*, deprecated, message: "Use CallKit")
public let CTCallStateDialing = "CTCallStateDialing"
@available(*, deprecated, message: "Use CallKit")
public let CTCallStateIncoming = "CTCallStateIncoming"
@available(*, deprecated, message: "Use CallKit")
public let CTCallStateConnected = "CTCallStateConnected"
@available(*, deprecated, message: "Use CallKit")
public let CTCallStateDisconnected = "CTCallStateDisconnected"
