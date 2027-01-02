import Contacts
import Foundation

/// The kind of card a payment used.
public enum PKPaymentMethodType: UInt, Sendable {
    case unknown = 0
    case debit = 1
    case credit = 2
    case prepaid = 3
    case store = 4
    case eMoney = 5
}

/// The card a payment used, as the provider describes it.
open class PKPaymentMethod: NSObject {
    /// E.g. "Visa 1234".
    open var displayName: String?
    open var network: PKPaymentNetwork?
    open var type: PKPaymentMethodType
    /// The card's billing address, when the request asked for it.
    open var billingAddress: CNContact?
    /// Always nil: Android's wallets don't share their cards as passes.
    open private(set) var secureElementPass: PKSecureElementPass?

    @available(*, deprecated, renamed: "secureElementPass")
    open var paymentPass: PKPaymentPass? { secureElementPass as? PKPaymentPass }

    /// Android: for payment providers to describe the card.
    public init(displayName: String?, network: PKPaymentNetwork?, type: PKPaymentMethodType) {
        self.displayName = displayName
        self.network = network
        self.type = type
        super.init()
    }

    public convenience override init() { self.init(displayName: nil, network: nil, type: .unknown) }

    open override var description: String { "PKPaymentMethod(\(displayName ?? "?"), \(network?.rawValue ?? "?"), \(type))" }
}

/// The encrypted payment data a provider hands back, for the merchant's payment processor.
open class PKPaymentToken: NSObject {
    open var paymentMethod: PKPaymentMethod
    open var transactionIdentifier: String
    /// The provider's token: Google Pay's `paymentMethodData.tokenizationData.token`, for one, which is JSON.
    open var paymentData: Data

    @available(*, deprecated, message: "Use paymentMethod.displayName")
    open var paymentInstrumentName: String { paymentMethod.displayName ?? "" }
    @available(*, deprecated, message: "Use paymentMethod.network")
    open var paymentNetwork: String { paymentMethod.network?.rawValue ?? "" }

    /// Android: for payment providers to hand back their token.
    public init(paymentData: Data, transactionIdentifier: String, paymentMethod: PKPaymentMethod) {
        self.paymentData = paymentData
        self.transactionIdentifier = transactionIdentifier
        self.paymentMethod = paymentMethod
        super.init()
    }

    public convenience override init() { self.init(paymentData: Data(), transactionIdentifier: "", paymentMethod: PKPaymentMethod()) }
}

/// A payment the user authorized.
open class PKPayment: NSObject {
    open var token: PKPaymentToken
    /// The billing contact the sheet collected, when the request asked for one.
    open var billingContact: PKContact?
    /// The shipping contact the sheet collected, when the request asked for one.
    open var shippingContact: PKContact?
    /// The shipping method the user picked.
    open var shippingMethod: PKShippingMethod?

    /// Android: for payment providers to hand back a payment.
    public init(token: PKPaymentToken) {
        self.token = token
        super.init()
    }

    /// Android: for payment providers to hand back a payment with the contacts and shipping method the sheet collected.
    public convenience init(token: PKPaymentToken, billingContact: PKContact?, shippingContact: PKContact?, shippingMethod: PKShippingMethod?) {
        self.init(token: token)
        self.billingContact = billingContact
        self.shippingContact = shippingContact
        self.shippingMethod = shippingMethod
    }

    public convenience override init() { self.init(token: PKPaymentToken()) }

    open override var description: String { "PKPayment(\(token.transactionIdentifier), \(token.paymentMethod))" }
}

/// How processing an authorized payment went, for the payment sheet to show.
public enum PKPaymentAuthorizationStatus: Int, Sendable {
    case success = 0
    case failure = 1
    case invalidBillingPostalAddress = 2
    case invalidShippingPostalAddress = 3
    case invalidShippingContact = 4
    case pinRequired = 5
    case pinIncorrect = 6
    case pinLockout = 7
}

/// The order a payment made, for the user to track in a wallet that shows orders.
open class PKPaymentOrderDetails: NSObject {
    open var orderTypeIdentifier: String
    open var orderIdentifier: String
    open var webServiceURL: URL
    open var authenticationToken: String

    public init(orderTypeIdentifier: String, orderIdentifier: String, webServiceURL: URL, authenticationToken: String) {
        self.orderTypeIdentifier = orderTypeIdentifier
        self.orderIdentifier = orderIdentifier
        self.webServiceURL = webServiceURL
        self.authenticationToken = authenticationToken
        super.init()
    }
}

/// How processing an authorized payment went, with the errors to show.
open class PKPaymentAuthorizationResult: NSObject {
    open var status: PKPaymentAuthorizationStatus
    /// Never nil: setting nil empties it, as on iOS.
    open var errors: [any Error]! {
        get { _errors }
        set { _errors = newValue ?? [] }
    }
    private var _errors: [any Error]
    /// The order the payment made, for providers that pass it on.
    open var orderDetails: PKPaymentOrderDetails?

    public init(status: PKPaymentAuthorizationStatus, errors: [any Error]?) {
        self.status = status
        _errors = errors ?? []
        super.init()
    }

    public convenience override init() { self.init(status: .success, errors: nil) }

    open override var description: String { "PKPaymentAuthorizationResult(\(status), \(_errors.count) errors)" }
}

/// What the app changes on the sheet after the user changed something: the summary items and shipping methods
/// to show, and how the change went.
open class PKPaymentRequestUpdate: NSObject {
    open var status: PKPaymentAuthorizationStatus = .success
    open var paymentSummaryItems: [PKPaymentSummaryItem]
    open var shippingMethods: [PKShippingMethod] = []
    open var multiTokenContexts: [PKPaymentTokenContext]?
    open var recurringPaymentRequest: PKRecurringPaymentRequest?
    open var automaticReloadPaymentRequest: PKAutomaticReloadPaymentRequest?
    open var deferredPaymentRequest: PKDeferredPaymentRequest?

    public init(paymentSummaryItems: [PKPaymentSummaryItem]) {
        self.paymentSummaryItems = paymentSummaryItems
        super.init()
    }

    public convenience override init() { self.init(paymentSummaryItems: []) }

    open override var description: String { "\(type(of: self))(\(status), \(paymentSummaryItems))" }
}

/// The update after the user picked a shipping method.
open class PKPaymentRequestShippingMethodUpdate: PKPaymentRequestUpdate {}

/// The update after the user picked a shipping contact, with the errors to show about it.
open class PKPaymentRequestShippingContactUpdate: PKPaymentRequestUpdate {
    /// Never nil: setting nil empties it, as on iOS.
    open var errors: [any Error]! {
        get { _errors }
        set { _errors = newValue ?? [] }
    }
    private var _errors: [any Error] = []

    public init(errors: [any Error]?, paymentSummaryItems: [PKPaymentSummaryItem], shippingMethods: [PKShippingMethod]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
        _errors = errors ?? []
        self.shippingMethods = shippingMethods
    }

    public override init(paymentSummaryItems: [PKPaymentSummaryItem]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
    }
}

/// The update after the user picked a card, with the errors to show about it.
open class PKPaymentRequestPaymentMethodUpdate: PKPaymentRequestUpdate {
    /// Never nil: setting nil empties it, as on iOS.
    open var errors: [any Error]! {
        get { _errors }
        set { _errors = newValue ?? [] }
    }
    private var _errors: [any Error] = []

    public init(errors: [any Error]?, paymentSummaryItems: [PKPaymentSummaryItem]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
        _errors = errors ?? []
    }

    public override init(paymentSummaryItems: [PKPaymentSummaryItem]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
    }
}

/// The update after the user entered a coupon code, with the errors to show about it (e.g.
/// `PKPaymentRequest.paymentCouponCodeInvalidError()`).
open class PKPaymentRequestCouponCodeUpdate: PKPaymentRequestUpdate {
    /// Never nil: setting nil empties it, as on iOS.
    open var errors: [any Error]! {
        get { _errors }
        set { _errors = newValue ?? [] }
    }
    private var _errors: [any Error] = []

    public init(errors: [any Error]?, paymentSummaryItems: [PKPaymentSummaryItem], shippingMethods: [PKShippingMethod]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
        _errors = errors ?? []
        self.shippingMethods = shippingMethods
    }

    public override init(paymentSummaryItems: [PKPaymentSummaryItem]) {
        super.init(paymentSummaryItems: paymentSummaryItems)
    }
}

/// A session the merchant's server got from the payment service, for payments on the web.
open class PKPaymentMerchantSession: NSObject {
    /// The session as the server returned it.
    public let _dictionary: [AnyHashable: Any]

    public init(dictionary: [AnyHashable: Any]) {
        _dictionary = dictionary
        super.init()
    }
}

/// The app's answer when the sheet asks for a new merchant session.
open class PKPaymentRequestMerchantSessionUpdate: NSObject {
    open var status: PKPaymentAuthorizationStatus
    open var session: PKPaymentMerchantSession?

    public init(status: PKPaymentAuthorizationStatus, merchantSession session: PKPaymentMerchantSession?) {
        self.status = status
        self.session = session
        super.init()
    }

    public convenience override init() { self.init(status: .failure, merchantSession: nil) }
}
