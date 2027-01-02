import Foundation
import UIKitPlatform

/// What a cellular plan's SIM is for.
public enum CTCellularPlanCapability: Int, Sendable {
    case dataOnly = 0
    case dataAndVoice = 1
}

/// How adding a cellular plan ended.
public enum CTCellularPlanProvisioningAddPlanResult: UInt, Sendable {
    case unknown = 0
    case fail = 1
    case success = 2
    case cancel = 3
}

/// Whether the app may ask about a phone number's plan.
public enum CTCellularPlanStatusAuthorization: Int, Sendable {
    case notAuthorized = 0
    case authorized = 1
    case restricted = 2
    case notSupported = 3
}

/// Whether a plan can be had for a phone number.
public enum CTCellularPlanStatusAvailability: Int, Sendable {
    case unavailable = 0
    case available = 1
}

/// How sure an availability hint is.
public enum CTCellularPlanStatusAvailabilityConfidence: Int, Sendable {
    case low = 0
    case high = 1
}

/// The state of a phone number moving between devices.
public enum CTQuickSwitchState: Int, Sendable {
    case failed = 0
    case notEnrolled = 1
    case active = 2
    case passive = 3
}

/// Where to download an eSIM profile from, and what identifies it.
open class CTCellularPlanProvisioningRequest: NSObject, NSSecureCoding, @unchecked Sendable {
    /// The SM-DP+ server's address.
    open var address: String = ""
    open var matchingID: String?
    open var oid: String?
    open var confirmationCode: String?
    open var iccid: String?
    open var eid: String?

    public override init() {
        super.init()
    }

    public class var supportsSecureCoding: Bool { true }

    public required init?(coder: NSCoder) {
        address = coder._string("address") ?? ""
        matchingID = coder._string("matchingID")
        oid = coder._string("oid")
        confirmationCode = coder._string("confirmationCode")
        iccid = coder._string("iccid")
        eid = coder._string("eid")
        super.init()
    }

    public func encode(with coder: NSCoder) {
        coder.encode(address as NSString, forKey: "address")
        for (key, value) in [("matchingID", matchingID), ("oid", oid), ("confirmationCode", confirmationCode), ("iccid", iccid), ("eid", eid)] {
            if let value { coder.encode(value as NSString, forKey: key) }
        }
    }
}

/// What the app says about a plan it adds: the SIM it replaces, what it's for, where it works and until when.
open class CTCellularPlanProperties: NSObject, NSSecureCoding, @unchecked Sendable {
    open var associatedIccid: String?
    open var simCapability: CTCellularPlanCapability = .dataAndVoice
    open var supportedRegionCodes: [Locale.Region] = []
    open var lifecycleProperties: CTCellularPlanProperties.lifecycle?

    public override init() {
        super.init()
    }

    public class var supportsSecureCoding: Bool { true }

    public required init?(coder: NSCoder) {
        associatedIccid = coder._string("associatedIccid")
        simCapability = CTCellularPlanCapability(rawValue: coder.decodeInteger(forKey: "simCapability")) ?? .dataAndVoice
        let regions = coder.containsValue(forKey: "supportedRegionCodes")
            ? coder.decodeObject(of: [NSArray.self, NSString.self], forKey: "supportedRegionCodes") as? [Any] ?? [] : []
        supportedRegionCodes = regions.map { Locale.Region(String(describing: $0)) }
        // Inline: Android's keyed archiver can't name a nested class.
        if coder.containsValue(forKey: "lifecycle") {
            let lifecycle = CTCellularPlanProperties.lifecycle()
            lifecycle.decodeExpiration(coder)
            lifecycleProperties = lifecycle
        }
        super.init()
    }

    public func encode(with coder: NSCoder) {
        if let associatedIccid { coder.encode(associatedIccid as NSString, forKey: "associatedIccid") }
        coder.encode(simCapability.rawValue, forKey: "simCapability")
        coder.encode(supportedRegionCodes.map { $0.identifier as NSString } as NSArray, forKey: "supportedRegionCodes")
        if let lifecycleProperties {
            coder.encode(true, forKey: "lifecycle")
            lifecycleProperties.encodeExpiration(coder)
        }
    }

    /// When a plan stops working.
    open class lifecycle: NSObject, NSSecureCoding, @unchecked Sendable {
        open var expirationDate = DateComponents()

        public override init() {
            super.init()
        }

        public class var supportsSecureCoding: Bool { true }

        public required init?(coder: NSCoder) {
            super.init()
            decodeExpiration(coder)
        }

        public func encode(with coder: NSCoder) {
            encodeExpiration(coder)
        }

        func decodeExpiration(_ coder: NSCoder) {
            guard coder.containsValue(forKey: "expiration") else { return }
            let date = Date(timeIntervalSince1970: coder.decodeDouble(forKey: "expiration"))
            expirationDate = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: date)
        }

        func encodeExpiration(_ coder: NSCoder) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = expirationDate.timeZone ?? TimeZone(identifier: "UTC")!
            if let date = calendar.date(from: expirationDate) {
                coder.encode(date.timeIntervalSince1970, forKey: "expiration")
            }
        }
    }
}

/// Whether the device takes eSIM plans. Android reports it through `EuiccManager.isEnabled()`, which needs no
/// permission. Adding a plan is for carrier apps, which Android lets download profiles only with carrier
/// privileges.
open class CTCellularPlanProvisioning: NSObject, @unchecked Sendable {
    private let source: (any TelephonyService)?

    public override init() {
        source = NetworkServices.telephony
        super.init()
    }

    init(source: (any TelephonyService)?) {
        self.source = source
        super.init()
    }

    /// Whether the device has an eSIM that can take plans.
    open var supportsEmbeddedSIM: Bool { source?.supportsEmbeddedSubscriptions() ?? false }

    /// The same as `supportsEmbeddedSIM`.
    open func supportsCellularPlan() -> Bool { supportsEmbeddedSIM }
}

extension NSCoder {
    /// The string under `key`, or nil when there's none (decoding a missing key fails on Android's Foundation).
    func _string(_ key: String) -> String? {
        guard containsValue(forKey: key) else { return nil }
        return decodeObject(of: NSString.self, forKey: key).map { String(describing: $0) }
    }
}
