import Contacts
import Foundation

/// A card network a payment can go through. Payment providers map the raw values to their own network names.
public struct PKPaymentNetwork: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let amex = PKPaymentNetwork("AmEx")
    public static let bancontact = PKPaymentNetwork("Bancontact")
    public static let bankAxept = PKPaymentNetwork("BankAxept")
    public static let barcode = PKPaymentNetwork("Barcode")
    public static let cartesBancaires = PKPaymentNetwork("CartesBancaires")
    public static let chinaUnionPay = PKPaymentNetwork("ChinaUnionPay")
    public static let conecs = PKPaymentNetwork("Conecs")
    public static let dankort = PKPaymentNetwork("Dankort")
    public static let discover = PKPaymentNetwork("Discover")
    public static let eftpos = PKPaymentNetwork("Eftpos")
    public static let elcard = PKPaymentNetwork("Elcard")
    public static let elCorteIngles = PKPaymentNetwork("ElCorteIngles")
    public static let electron = PKPaymentNetwork("Electron")
    public static let elo = PKPaymentNetwork("Elo")
    public static let girocard = PKPaymentNetwork("Girocard")
    public static let himyan = PKPaymentNetwork("Himyan")
    public static let humo = PKPaymentNetwork("Humo")
    public static let idCredit = PKPaymentNetwork("iD")
    public static let interac = PKPaymentNetwork("Interac")
    public static let jaywan = PKPaymentNetwork("Jaywan")
    public static let JCB = PKPaymentNetwork("JCB")
    public static let maal = PKPaymentNetwork("Maal")
    public static let mada = PKPaymentNetwork("mada")
    public static let maestro = PKPaymentNetwork("Maestro")
    public static let masterCard = PKPaymentNetwork("MasterCard")
    public static let meeza = PKPaymentNetwork("Meeza")
    public static let mir = PKPaymentNetwork("Mir")
    public static let myDebit = PKPaymentNetwork("MyDebit")
    public static let NAPAS = PKPaymentNetwork("Napas")
    public static let nanaco = PKPaymentNetwork("Nanaco")
    public static let pagoBancomat = PKPaymentNetwork("PagoBancomat")
    public static let payPak = PKPaymentNetwork("PayPak")
    public static let postFinance = PKPaymentNetwork("PostFinance")
    public static let privateLabel = PKPaymentNetwork("PrivateLabel")
    public static let quicPay = PKPaymentNetwork("QUICPay")
    public static let ruPay = PKPaymentNetwork("RuPay")
    public static let suica = PKPaymentNetwork("Suica")
    public static let tmoney = PKPaymentNetwork("Tmoney")
    public static let uzCard = PKPaymentNetwork("UzCard")
    public static let verve = PKPaymentNetwork("Verve")
    public static let visa = PKPaymentNetwork("Visa")
    public static let vPay = PKPaymentNetwork("VPay")
    public static let waon = PKPaymentNetwork("WAON")

    @available(*, deprecated, renamed: "pagoBancomat")
    public static let bancomat = PKPaymentNetwork("Bancomat")
    @available(*, deprecated, renamed: "cartesBancaires")
    public static let carteBancaire = PKPaymentNetwork("CarteBancaire")
    @available(*, deprecated, renamed: "cartesBancaires")
    public static let carteBancaires = PKPaymentNetwork("CarteBancaires")
}

/// What the merchant's payment processor supports.
public struct PKMerchantCapability: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static var threeDSecure: PKMerchantCapability { PKMerchantCapability(rawValue: 1 << 0) }
    public static var emv: PKMerchantCapability { PKMerchantCapability(rawValue: 1 << 1) }
    public static var credit: PKMerchantCapability { PKMerchantCapability(rawValue: 1 << 2) }
    public static var debit: PKMerchantCapability { PKMerchantCapability(rawValue: 1 << 3) }
    /// Paying out to a card at once, for disbursements.
    public static var instantFundsOut: PKMerchantCapability { PKMerchantCapability(rawValue: 1 << 7) }

    @available(*, deprecated, renamed: "threeDSecure")
    public static var capability3DS: PKMerchantCapability { .threeDSecure }
    @available(*, deprecated, renamed: "emv")
    public static var capabilityEMV: PKMerchantCapability { .emv }
    @available(*, deprecated, renamed: "credit")
    public static var capabilityCredit: PKMerchantCapability { .credit }
    @available(*, deprecated, renamed: "debit")
    public static var capabilityDebit: PKMerchantCapability { .debit }
}

/// A contact detail the payment sheet asks for.
public struct PKContactField: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let postalAddress = PKContactField(rawValue: "post")
    public static let emailAddress = PKContactField(rawValue: "email")
    public static let phoneNumber = PKContactField(rawValue: "phone")
    public static let name = PKContactField(rawValue: "name")
    public static let phoneticName = PKContactField(rawValue: "phoneticName")
}

/// The older form of `PKContactField`, as a set of flags.
@available(*, deprecated, message: "Use PKContactField")
public struct PKAddressField: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static var postalAddress: PKAddressField { PKAddressField(rawValue: 1 << 0) }
    public static var phone: PKAddressField { PKAddressField(rawValue: 1 << 1) }
    public static var email: PKAddressField { PKAddressField(rawValue: 1 << 2) }
    public static var name: PKAddressField { PKAddressField(rawValue: 1 << 3) }
    public static var all: PKAddressField { PKAddressField(rawValue: 0b1111) }
}

public enum PKShippingType: UInt, Sendable {
    case shipping = 0, delivery, storePickup, servicePickup
}

/// Whether the user may change the shipping contact on the sheet.
public enum PKShippingContactEditingMode: UInt, Sendable {
    case available = 1
    /// The address is the store's: the user can't change it.
    case storePickup = 2

    @available(*, deprecated, renamed: "available")
    public static var enabled: PKShippingContactEditingMode { .available }
}

/// Whether a summary item's amount is known yet.
public enum PKPaymentSummaryItemType: UInt, Sendable {
    case final = 0
    case pending = 1
}

/// Whether Apple Pay Later may be offered, as the older enum. A hint for the payment provider at most.
public enum PKApplePayLaterAvailability: Int, Sendable {
    case available = 0
    case unavailableItemIneligible = 1
    case unavailableRecurringTransaction = 2
}

/// Someone's name, address, email and phone number on a payment.
open class PKContact: NSObject {
    open var name: PersonNameComponents?
    open var postalAddress: CNPostalAddress?
    open var emailAddress: String?
    open var phoneNumber: CNPhoneNumber?
    @available(*, deprecated, message: "Use CNPostalAddress.subLocality")
    open var supplementarySubLocality: String?

    public override init() { super.init() }

    open override var description: String {
        let fullName = name.map { [$0.givenName, $0.familyName].compactMap { $0 }.joined(separator: " ") }
        let parts: [String?] = [fullName, emailAddress, phoneNumber?.stringValue]
        return "PKContact(\(parts.compactMap { $0 }.joined(separator: ", ")))"
    }
}

/// A line of the payment sheet: a label and an amount. The last item is the total.
open class PKPaymentSummaryItem: NSObject {
    open var label: String
    open var amount: NSDecimalNumber
    open var type: PKPaymentSummaryItemType

    public init(label: String, amount: NSDecimalNumber, type: PKPaymentSummaryItemType) {
        self.label = label
        self.amount = amount
        self.type = type
        super.init()
    }

    public convenience init(label: String, amount: NSDecimalNumber) {
        self.init(label: label, amount: amount, type: .final)
    }

    public convenience override init() {
        self.init(label: "", amount: .zero, type: .final)
    }

    open override var description: String { "\(label): \(amount)\(type == .pending ? " (pending)" : "")" }
}

/// A summary item charged later, on `deferredDate`.
open class PKDeferredPaymentSummaryItem: PKPaymentSummaryItem {
    open var deferredDate = Date()
}

/// A summary item charged again and again: every `intervalCount` `intervalUnit`s from `startDate` to `endDate`.
open class PKRecurringPaymentSummaryItem: PKPaymentSummaryItem {
    /// nil for now.
    open var startDate: Date?
    /// `.month` by default.
    open var intervalUnit: NSCalendar.Unit = .month
    open var intervalCount: Int = 1
    /// nil for no end.
    open var endDate: Date?
}

/// A summary item charged whenever a balance falls below `thresholdAmount`.
open class PKAutomaticReloadPaymentSummaryItem: PKPaymentSummaryItem {
    open var thresholdAmount: NSDecimalNumber = .zero
}

/// A summary item of a disbursement: the amount the recipient gets.
open class PKDisbursementSummaryItem: PKPaymentSummaryItem {}

/// A summary item of a disbursement: the fee for paying out at once.
open class PKInstantFundsOutFeeSummaryItem: PKPaymentSummaryItem {}

/// The first and last day a shipment may arrive.
open class PKDateComponentsRange: NSObject, NSCopying {
    open private(set) var startDateComponents: DateComponents
    open private(set) var endDateComponents: DateComponents

    /// nil when either isn't a valid date or the end is before the start.
    public init?(start startDateComponents: DateComponents, end endDateComponents: DateComponents) {
        let calendar = startDateComponents.calendar ?? Calendar(identifier: .gregorian)
        guard let start = calendar.date(from: startDateComponents),
              let end = (endDateComponents.calendar ?? calendar).date(from: endDateComponents), start <= end else { return nil }
        self.startDateComponents = startDateComponents
        self.endDateComponents = endDateComponents
        super.init()
    }

    public convenience init?(startDateComponents: DateComponents, endDateComponents: DateComponents) {
        self.init(start: startDateComponents, end: endDateComponents)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        PKDateComponentsRange(start: startDateComponents, end: endDateComponents) as Any
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? PKDateComponentsRange else { return false }
        return other.startDateComponents == startDateComponents && other.endDateComponents == endDateComponents
    }

    open override var hash: Int { startDateComponents.hashValue ^ endDateComponents.hashValue }
}

/// A way to ship the order, with its cost as the summary item's amount.
open class PKShippingMethod: PKPaymentSummaryItem {
    /// The app's identifier for the method.
    open var identifier: String?
    /// E.g. "Arrives in 3 to 5 days".
    open var detail: String?
    open var dateComponentsRange: PKDateComponentsRange?
}

/// A label and a value.
open class PKLabeledValue: NSObject {
    open private(set) var label: String
    open private(set) var value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
        super.init()
    }

    open override var description: String { "\(label): \(value)" }
}

/// The parts of a payment charged later: what the user agrees to and where they manage it.
open class PKDeferredPaymentRequest: NSObject {
    open var paymentDescription: String
    open var deferredBilling: PKDeferredPaymentSummaryItem
    open var managementURL: URL
    open var billingAgreement: String?
    open var tokenNotificationURL: URL?
    open var freeCancellationDate: Date?
    open var freeCancellationDateTimeZone: TimeZone?

    public init(paymentDescription: String, deferredBilling: PKDeferredPaymentSummaryItem, managementURL: URL) {
        self.paymentDescription = paymentDescription
        self.deferredBilling = deferredBilling
        self.managementURL = managementURL
        super.init()
    }
}

/// A subscription: the regular charge, an optional trial, and where the user manages it.
open class PKRecurringPaymentRequest: NSObject {
    open var paymentDescription: String
    open var regularBilling: PKRecurringPaymentSummaryItem
    open var trialBilling: PKRecurringPaymentSummaryItem?
    open var billingAgreement: String?
    open var managementURL: URL
    open var tokenNotificationURL: URL?

    public init(paymentDescription: String, regularBilling: PKRecurringPaymentSummaryItem, managementURL: URL) {
        self.paymentDescription = paymentDescription
        self.regularBilling = regularBilling
        self.managementURL = managementURL
        super.init()
    }
}

/// A top-up charged whenever a balance falls below a threshold.
open class PKAutomaticReloadPaymentRequest: NSObject {
    open var paymentDescription: String
    open var automaticReloadBilling: PKAutomaticReloadPaymentSummaryItem
    open var billingAgreement: String?
    open var managementURL: URL
    open var tokenNotificationURL: URL?

    public init(paymentDescription: String, automaticReloadBilling: PKAutomaticReloadPaymentSummaryItem, managementURL: URL) {
        self.paymentDescription = paymentDescription
        self.automaticReloadBilling = automaticReloadBilling
        self.managementURL = managementURL
        super.init()
    }
}

/// One of several merchants a multi-merchant payment pays, each with its own token.
open class PKPaymentTokenContext: NSObject {
    open var merchantIdentifier: String
    /// The app's identifier for this part of the payment.
    open var externalIdentifier: String
    open var merchantName: String
    open var merchantDomain: String?
    open var amount: NSDecimalNumber

    public init(merchantIdentifier: String, externalIdentifier: String, merchantName: String, merchantDomain: String?,
                amount: NSDecimalNumber) {
        self.merchantIdentifier = merchantIdentifier
        self.externalIdentifier = externalIdentifier
        self.merchantName = merchantName
        self.merchantDomain = merchantDomain
        self.amount = amount
        super.init()
    }
}

/// What a payment is for and how it may be paid. Payment providers read it to build their own request (a Google
/// Pay `PaymentDataRequest`, for one).
open class PKPaymentRequest: NSObject {
    /// An ISO 18245 merchant category code.
    public struct MerchantCategoryCode: RawRepresentable, Hashable, Sendable, Codable, LosslessStringConvertible {
        public typealias RawValue = Int16
        public let rawValue: Int16
        public init(rawValue: Int16) { self.rawValue = rawValue }

        /// From its four digits, e.g. "5812"; nil when it isn't a number from 0 to 9999.
        public init?(_ description: String) {
            guard let value = Int16(description.trimmingCharacters(in: .whitespaces)), (0...9999).contains(value) else { return nil }
            rawValue = value
        }

        /// The four digits.
        public var description: String {
            let digits = String(rawValue)
            return rawValue >= 0 && digits.count < 4 ? String(repeating: "0", count: 4 - digits.count) + digits : digits
        }

        public init(from decoder: any Decoder) throws {
            rawValue = try decoder.singleValueContainer().decode(Int16.self)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    /// Whether Apple Pay Later may be offered for the payment.
    public enum ApplePayLaterAvailability: Hashable, Sendable {
        public enum Reason: Hashable, Sendable {
            case itemIneligible
            case recurringTransaction
        }

        case available
        case unavailable(PKPaymentRequest.ApplePayLaterAvailability.Reason)
    }

    open var merchantIdentifier = ""
    /// The merchant's ISO 3166 country.
    open var countryCode = ""
    /// The ISO 4217 currency of the amounts.
    open var currencyCode = ""
    open var supportedNetworks: [PKPaymentNetwork] = []
    open var merchantCapabilities: PKMerchantCapability = []
    open var merchantCategoryCode: PKPaymentRequest.MerchantCategoryCode?
    open var paymentSummaryItems: [PKPaymentSummaryItem] = []
    open var deferredPaymentRequest: PKDeferredPaymentRequest?
    open var recurringPaymentRequest: PKRecurringPaymentRequest?
    open var automaticReloadPaymentRequest: PKAutomaticReloadPaymentRequest?
    open var multiTokenContexts: [PKPaymentTokenContext] = []
    open var requiredBillingContactFields: Set<PKContactField> = []
    open var requiredShippingContactFields: Set<PKContactField> = []
    /// Filled in on the sheet when the user hasn't one of their own.
    open var billingContact: PKContact?
    open var shippingContact: PKContact?
    open var shippingMethods: [PKShippingMethod]?
    open var shippingType: PKShippingType = .shipping
    open var shippingContactEditingMode: PKShippingContactEditingMode = .available
    open var supportedCountries: Set<String>?
    open var supportsCouponCode = false
    open var couponCode: String?
    /// Data the merchant gets back hashed in the payment token.
    open var applicationData: Data?
    open var isDelegatedRequest = false
    open var attributionIdentifier: String?
    open var unsupportedPrimaryAccountIdentifiers: [String] = []
    open var applePayLaterAvailability: PKPaymentRequest.ApplePayLaterAvailability = .available

    @available(*, deprecated, message: "Use requiredBillingContactFields")
    open var requiredBillingAddressFields: PKAddressField {
        get { Self._addressFields(requiredBillingContactFields) }
        set { requiredBillingContactFields = Self._contactFields(newValue) }
    }

    @available(*, deprecated, message: "Use requiredShippingContactFields")
    open var requiredShippingAddressFields: PKAddressField {
        get { Self._addressFields(requiredShippingContactFields) }
        set { requiredShippingContactFields = Self._contactFields(newValue) }
    }

    public override init() { super.init() }

    /// The networks a payment can go through: the common ones, which Android's wallets take cards of.
    open class func availableNetworks() -> [PKPaymentNetwork] {
        [.amex, .bancontact, .cartesBancaires, .chinaUnionPay, .dankort, .discover, .eftpos, .electron, .elo, .girocard,
         .interac, .idCredit, .JCB, .mada, .maestro, .masterCard, .mir, .privateLabel, .quicPay, .suica, .visa, .vPay, .waon]
    }

    /// An error about the shipping contact's `field`, for an update's or result's errors.
    open class func paymentContactInvalidError(withContactField field: PKContactField, localizedDescription: String?) -> any Error {
        _paymentError(.shippingContactInvalidError, localizedDescription, [PKPaymentErrorKey.contactFieldUserInfoKey.rawValue: field.rawValue])
    }

    /// An error about one part (a `CNPostalAddress` key) of the shipping address.
    open class func paymentShippingAddressInvalidError(withKey postalAddressKey: String, localizedDescription: String?) -> any Error {
        _paymentError(.shippingContactInvalidError, localizedDescription, [
            PKPaymentErrorKey.contactFieldUserInfoKey.rawValue: PKContactField.postalAddress.rawValue,
            PKPaymentErrorKey.postalAddressUserInfoKey.rawValue: postalAddressKey,
        ])
    }

    /// An error about one part (a `CNPostalAddress` key) of the billing address.
    open class func paymentBillingAddressInvalidError(withKey postalAddressKey: String, localizedDescription: String?) -> any Error {
        _paymentError(.billingContactInvalidError, localizedDescription, [
            PKPaymentErrorKey.contactFieldUserInfoKey.rawValue: PKContactField.postalAddress.rawValue,
            PKPaymentErrorKey.postalAddressUserInfoKey.rawValue: postalAddressKey,
        ])
    }

    /// An error saying the merchant doesn't ship to the address.
    open class func paymentShippingAddressUnserviceableError(withLocalizedDescription localizedDescription: String?) -> any Error {
        _paymentError(.shippingAddressUnserviceableError, localizedDescription)
    }

    public static func paymentCouponCodeInvalidError(localizedDescription: String? = nil) -> any Error {
        _paymentError(.couponCodeInvalidError, localizedDescription)
    }

    public static func paymentCouponCodeExpiredError(localizedDescription: String? = nil) -> any Error {
        _paymentError(.couponCodeExpiredError, localizedDescription)
    }

    @available(*, deprecated)
    static func _addressFields(_ fields: Set<PKContactField>) -> PKAddressField {
        var result: PKAddressField = []
        if fields.contains(.postalAddress) { result.insert(.postalAddress) }
        if fields.contains(.phoneNumber) { result.insert(.phone) }
        if fields.contains(.emailAddress) { result.insert(.email) }
        if fields.contains(.name) { result.insert(.name) }
        return result
    }

    @available(*, deprecated)
    static func _contactFields(_ fields: PKAddressField) -> Set<PKContactField> {
        var result: Set<PKContactField> = []
        if fields.contains(.postalAddress) { result.insert(.postalAddress) }
        if fields.contains(.phone) { result.insert(.phoneNumber) }
        if fields.contains(.email) { result.insert(.emailAddress) }
        if fields.contains(.name) { result.insert(.name) }
        return result
    }

    open override var description: String {
        "PKPaymentRequest(\(merchantIdentifier), \(countryCode), \(currencyCode), \(paymentSummaryItems))"
    }
}

/// Money paid out to the user's card, rather than taken from it.
open class PKDisbursementRequest: NSObject {
    open var merchantIdentifier: String
    open var currency: Locale.Currency
    open var region: Locale.Region
    open var supportedNetworks: [PKPaymentNetwork]
    open var merchantCapabilities: PKMerchantCapability
    /// The amounts: the last is what the recipient gets.
    open var summaryItems: [PKPaymentSummaryItem]
    open var requiredRecipientContactFields: [PKContactField] = []
    open var recipientContact: PKContact?
    /// nil for any region.
    open var supportedRegions: [Locale.Region]?
    open var applicationData: Data?
    open var isDelegatedRequest = false
    open var unsupportedPrimaryAccountIdentifiers: [String] = []

    public convenience init(merchantIdentifier: String, currency: Locale.Currency, region: Locale.Region,
                            supportedNetworks: [PKPaymentNetwork], merchantCapabilities: PKMerchantCapability,
                            summaryItems: [PKPaymentSummaryItem]) {
        self.init(_merchantIdentifier: merchantIdentifier, currency: currency, region: region, supportedNetworks: supportedNetworks,
                  merchantCapabilities: merchantCapabilities, summaryItems: summaryItems)
    }

    init(_merchantIdentifier merchantIdentifier: String, currency: Locale.Currency, region: Locale.Region,
         supportedNetworks: [PKPaymentNetwork], merchantCapabilities: PKMerchantCapability, summaryItems: [PKPaymentSummaryItem]) {
        self.merchantIdentifier = merchantIdentifier
        self.currency = currency
        self.region = region
        self.supportedNetworks = supportedNetworks
        self.merchantCapabilities = merchantCapabilities
        self.summaryItems = summaryItems
        super.init()
    }

    /// An error saying the card can't take the payout.
    open class func disbursementCardUnsupportedError() -> any Error {
        PKDisbursementError(.unsupportedCardError)
    }

    /// An error about the recipient's `field`.
    open class func disbursementContactInvalidError(withContactField field: PKContactField, localizedDescription: String?) -> any Error {
        var userInfo: [String: Any] = [PKDisbursementErrorKey.contactFieldUserInfoKey.rawValue: field.rawValue]
        if let localizedDescription { userInfo[NSLocalizedDescriptionKey] = localizedDescription }
        return PKDisbursementError(.recipientContactInvalidError, userInfo: userInfo)
    }

    /// The same request as a payment request, for payment providers, which also get the disbursement itself.
    var _paymentRequest: PKPaymentRequest {
        let request = PKPaymentRequest()
        request.merchantIdentifier = merchantIdentifier
        request.currencyCode = currency.identifier.uppercased()
        request.countryCode = region.identifier.uppercased()
        request.supportedNetworks = supportedNetworks
        request.merchantCapabilities = merchantCapabilities
        request.paymentSummaryItems = summaryItems
        request.requiredShippingContactFields = Set(requiredRecipientContactFields)
        request.shippingContact = recipientContact
        request.supportedCountries = supportedRegions.map { Set($0.map { $0.identifier.uppercased() }) }
        request.applicationData = applicationData
        request.isDelegatedRequest = isDelegatedRequest
        request.unsupportedPrimaryAccountIdentifiers = unsupportedPrimaryAccountIdentifiers
        return request
    }
}
