import Foundation
import UIKitPlatform

/// A SIM's operator. On Android the values come from `TelephonyManager` (`getSimOperatorName`,
/// `getSimOperator`, `getSimCountryIso`), which need no permission.
open class CTCarrier: NSObject, @unchecked Sendable {
    open private(set) var carrierName: String?
    open private(set) var mobileCountryCode: String?
    open private(set) var mobileNetworkCode: String?
    open private(set) var isoCountryCode: String?
    /// Android doesn't restrict VoIP per carrier.
    open private(set) var allowsVOIP: Bool = true

    init(_ details: CellularProviderDetails) {
        carrierName = details.carrierName
        mobileCountryCode = details.mobileCountryCode
        mobileNetworkCode = details.mobileNetworkCode
        isoCountryCode = details.isoCountryCode
        super.init()
    }
}

/// The current radio access technologies, as `CTRadioAccessTechnology…` strings.
public let CTRadioAccessTechnologyGPRS = "CTRadioAccessTechnologyGPRS"
public let CTRadioAccessTechnologyEdge = "CTRadioAccessTechnologyEdge"
public let CTRadioAccessTechnologyWCDMA = "CTRadioAccessTechnologyWCDMA"
public let CTRadioAccessTechnologyHSDPA = "CTRadioAccessTechnologyHSDPA"
public let CTRadioAccessTechnologyHSUPA = "CTRadioAccessTechnologyHSUPA"
public let CTRadioAccessTechnologyCDMA1x = "CTRadioAccessTechnologyCDMA1x"
public let CTRadioAccessTechnologyCDMAEVDORev0 = "CTRadioAccessTechnologyCDMAEVDORev0"
public let CTRadioAccessTechnologyCDMAEVDORevA = "CTRadioAccessTechnologyCDMAEVDORevA"
public let CTRadioAccessTechnologyCDMAEVDORevB = "CTRadioAccessTechnologyCDMAEVDORevB"
public let CTRadioAccessTechnologyeHRPD = "CTRadioAccessTechnologyeHRPD"
public let CTRadioAccessTechnologyLTE = "CTRadioAccessTechnologyLTE"
public let CTRadioAccessTechnologyNRNSA = "CTRadioAccessTechnologyNRNSA"
public let CTRadioAccessTechnologyNR = "CTRadioAccessTechnologyNR"

/// The device's cellular service. Android apps see the default data SIM only, so the per-service dictionaries
/// have one entry, under `"0000000100000001"` (the key iOS gives the first SIM).
open class CTTelephonyNetworkInfo: NSObject, @unchecked Sendable {
    /// The key of the one service in the per-service dictionaries.
    static let serviceKey = "0000000100000001"

    /// The service the info reads; tests replace it.
    let source: (any TelephonyService)?

    public override init() {
        source = NetworkServices.telephony
        super.init()
        _TelephonyWatcher.startIfNeeded()?.add(self)
    }

    init(source: (any TelephonyService)?) {
        self.source = source
        super.init()
    }

    /// The identifier of the service that carries data, when there's a SIM.
    open var dataServiceIdentifier: String? { source?.cellularProvider() == nil ? nil : Self.serviceKey }

    open var serviceSubscriberCellularProviders: [String: CTCarrier]? {
        guard let details = source?.cellularProvider() else { return nil }
        return [Self.serviceKey: CTCarrier(details)]
    }

    @available(*, deprecated, renamed: "serviceSubscriberCellularProviders")
    open var subscriberCellularProvider: CTCarrier? { serviceSubscriberCellularProviders?[Self.serviceKey] }

    /// The data network's technology. Android reports it only with the `READ_PHONE_STATE` permission;
    /// without it, nil.
    open var serviceCurrentRadioAccessTechnology: [String: String]? {
        guard let type = source?.dataNetworkType(), let technology = Self.radioAccessTechnology(networkType: type) else { return nil }
        return [Self.serviceKey: technology]
    }

    @available(*, deprecated, renamed: "serviceCurrentRadioAccessTechnology")
    open var currentRadioAccessTechnology: String? { serviceCurrentRadioAccessTechnology?[Self.serviceKey] }

    /// Hears that the data service changed. With one SIM it never does on Android.
    open weak var delegate: (any CTTelephonyNetworkInfoDelegate)?

    /// Called on the main queue with the service's identifier when its carrier changes (a SIM swapped, put in or
    /// taken out), as seen when the network changes.
    open var serviceSubscriberCellularProvidersDidUpdateNotifier: ((String) -> Void)?
    @available(*, deprecated, renamed: "serviceSubscriberCellularProvidersDidUpdateNotifier")
    open var subscriberCellularProviderDidUpdateNotifier: ((CTCarrier) -> Void)? {
        get { _deprecatedProviderNotifier }
        set { _deprecatedProviderNotifier = newValue }
    }
    var _deprecatedProviderNotifier: ((CTCarrier) -> Void)?

    /// An Android `TelephonyManager.NETWORK_TYPE_*` as a `CTRadioAccessTechnology…` string.
    static func radioAccessTechnology(networkType: Int32) -> String? {
        switch networkType {
        case 1: CTRadioAccessTechnologyGPRS
        case 2: CTRadioAccessTechnologyEdge
        case 3, 15: CTRadioAccessTechnologyWCDMA  // UMTS, HSPA+
        case 8, 10: CTRadioAccessTechnologyHSDPA  // HSDPA, HSPA
        case 9: CTRadioAccessTechnologyHSUPA
        case 4, 7: CTRadioAccessTechnologyCDMA1x  // CDMA, 1xRTT
        case 5: CTRadioAccessTechnologyCDMAEVDORev0
        case 6: CTRadioAccessTechnologyCDMAEVDORevA
        case 12: CTRadioAccessTechnologyCDMAEVDORevB
        case 14: CTRadioAccessTechnologyeHRPD
        case 13, 19: CTRadioAccessTechnologyLTE  // LTE, LTE_CA
        case 20: CTRadioAccessTechnologyNR
        default: nil
        }
    }
}

/// Hears about the device's cellular services. Every method is optional.
public protocol CTTelephonyNetworkInfoDelegate: NSObjectProtocol {
    func dataServiceIdentifierDidChange(_ identifier: String)
}

extension CTTelephonyNetworkInfoDelegate {
    public func dataServiceIdentifierDidChange(_ identifier: String) {}
}

extension NSNotification.Name {
    /// Posted with the service's identifier as the object when its radio access technology changes.
    public static let CTServiceRadioAccessTechnologyDidChange = NSNotification.Name("CTServiceRadioAccessTechnologyDidChangeNotification")
    @available(*, deprecated, renamed: "CTServiceRadioAccessTechnologyDidChange")
    public static let CTRadioAccessTechnologyDidChange = NSNotification.Name("CTRadioAccessTechnologyDidChangeNotification")
}

extension CTTelephonyNetworkInfo {
    /// The typed form of `CTServiceRadioAccessTechnologyDidChange`.
    public struct RadioAccessTechnologyDidChangeMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = String
        /// The service whose technology changed.
        public var serviceIdentifier: String

        init(serviceIdentifier: String) {
            self.serviceIdentifier = serviceIdentifier
        }

        public static var name: Notification.Name { .CTServiceRadioAccessTechnologyDidChange }

        public static func makeMessage(_ notification: Notification) -> CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage? {
            guard notification.name == name, let identifier = notification.object as? String else { return nil }
            return Self(serviceIdentifier: identifier)
        }

        public static func makeNotification(_ message: CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage) -> Notification {
            Notification(name: name, object: message.serviceIdentifier)
        }
    }
}

extension NotificationCenter.MessageIdentifier
where Self == NotificationCenter.BaseMessageIdentifier<CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage> {
    /// Names `RadioAccessTechnologyDidChangeMessage` for `addObserver(of:for:using:)`. Using it turns on posting
    /// the typed message next to the classic notification.
    public static var radioAccessTechnologyDidChange: NotificationCenter.BaseMessageIdentifier<CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage> {
        _TelephonyWatcher.postsMessages = true
        return .init()
    }
}

/// Watches the SIM's carrier and the data network's technology for the notifiers and notifications. Android tells
/// apps about network changes, not radio ones, so both are read again on every change of the default network.
final class _TelephonyWatcher: @unchecked Sendable {
    private struct WeakInfo {
        weak var info: CTTelephonyNetworkInfo?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var shared: _TelephonyWatcher?
    nonisolated(unsafe) private static var _postsMessages = false

    /// Whether the typed message is posted too: only once an app named it, as Android's Foundation hands typed
    /// messages to catch-all classic observers.
    static var postsMessages: Bool {
        get { lock.withLock { _postsMessages } }
        set { lock.withLock { _postsMessages = newValue } }
    }

    /// The watcher, started the first time both services exist.
    static func startIfNeeded() -> _TelephonyWatcher? {
        lock.withLock {
            if let shared { return shared }
            guard let telephony = NetworkServices.telephony, let connectivity = NetworkServices.connectivity else { return nil }
            let watcher = _TelephonyWatcher(telephony: telephony, connectivity: connectivity)
            shared = watcher
            return watcher
        }
    }

    private let telephony: any TelephonyService
    private let connectivity: any ConnectivityService
    private let lock = NSLock()
    private var token: Int?
    private var infos: [WeakInfo] = []
    private var technology: String?
    private var carrier: CellularProviderDetails?

    init(telephony: any TelephonyService, connectivity: any ConnectivityService) {
        self.telephony = telephony
        self.connectivity = connectivity
        technology = Self.currentTechnology(telephony)
        carrier = telephony.cellularProvider()
        token = connectivity.addObserver { [weak self] _ in
            // Telephony is read on the main thread, after the platform has refreshed it.
            DispatchQueue.main.async { self?.check() }
        }
    }

    deinit {
        if let token { connectivity.removeObserver(token) }
    }

    func add(_ info: CTTelephonyNetworkInfo) {
        lock.withLock {
            infos.removeAll { $0.info == nil }
            infos.append(WeakInfo(info: info))
        }
    }

    private static func currentTechnology(_ telephony: any TelephonyService) -> String? {
        telephony.dataNetworkType().flatMap(CTTelephonyNetworkInfo.radioAccessTechnology(networkType:))
    }

    /// Compares the values with the last ones and reports what changed.
    func check() {
        let newTechnology = Self.currentTechnology(telephony)
        let newCarrier = telephony.cellularProvider()
        let (technologyChanged, carrierChanged, live) = lock.withLock { () -> (Bool, Bool, [CTTelephonyNetworkInfo]) in
            let technologyChanged = newTechnology != technology
            let carrierChanged = newCarrier != carrier
            technology = newTechnology
            carrier = newCarrier
            infos.removeAll { $0.info == nil }
            return (technologyChanged, carrierChanged, infos.compactMap(\.info))
        }
        let key = CTTelephonyNetworkInfo.serviceKey
        if technologyChanged, newTechnology != nil {
            NotificationCenter.default.post(name: .CTServiceRadioAccessTechnologyDidChange, object: key)
            if Self.postsMessages {
                NotificationCenter.default.post(CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage(serviceIdentifier: key))
            }
        }
        if carrierChanged {
            for info in live {
                info.serviceSubscriberCellularProvidersDidUpdateNotifier?(key)
                if let carrier = info.serviceSubscriberCellularProviders?[key] {
                    info._deprecatedProviderNotifier?(carrier)
                }
            }
        }
    }
}
