import Foundation
import UIKitPlatform

/// Hears that a subscriber's carrier token changed. Android never changes it: there are no carrier tokens.
public protocol CTSubscriberDelegate: AnyObject {
    func subscriberTokenRefreshed(_ subscriber: CTSubscriber)
}

/// The name iOS posted before `CTSubscriberDelegate` when the carrier token changed.
@available(*, deprecated, message: "Use CTSubscriberDelegate")
public let CTSubscriberTokenRefreshed = "CTSubscriberTokenRefreshed"

/// A SIM's subscription. Android apps see the default data SIM only, so there's one, under the key the
/// per-service dictionaries of `CTTelephonyNetworkInfo` use.
open class CTSubscriber: NSObject, @unchecked Sendable {
    private let source: (any TelephonyService)?

    init(source: (any TelephonyService)?) {
        self.source = source
        super.init()
    }

    /// The service's identifier, as in `CTTelephonyNetworkInfo.dataServiceIdentifier`.
    open var identifier: String { CTTelephonyNetworkInfo.serviceKey }

    /// Whether a ready SIM is in (`TelephonyManager.getSimState()` is `SIM_STATE_READY`). A locked SIM reads as
    /// not inserted.
    open var isSIMInserted: Bool { source?.cellularProvider() != nil }

    /// Always nil: carrier tokens are for carrier apps with Apple's carrier entitlement.
    open var carrierToken: Data? { nil }

    open weak var delegate: (any CTSubscriberDelegate)?

    /// Returns false: there's no carrier token to refresh.
    open func refreshCarrierToken() -> Bool { false }
}

/// The device's subscribers.
open class CTSubscriberInfo: NSObject, @unchecked Sendable {
    /// The default data SIM's subscriber (Android apps see that one only).
    open class func subscribers() -> [CTSubscriber] { [CTSubscriber(source: NetworkServices.telephony)] }

    @available(*, deprecated, message: "Use subscribers()")
    open class func subscriber() -> CTSubscriber { CTSubscriber(source: NetworkServices.telephony) }
}
