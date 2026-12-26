import Foundation
import UIKit

/// A purchase, renewal or restore of a product. Transactions come from `StoreProviders.current`; store
/// providers make them with the initializer below.
public struct Transaction: Identifiable, StoreSignedValue {
    /// Why the transaction happened.
    public struct Reason: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let purchase = Transaction.Reason(rawValue: "PURCHASE")
        public static let renewal = Transaction.Reason(rawValue: "RENEWAL")
        public typealias RawValue = String
    }

    /// Why the store took a purchase back.
    public struct RevocationReason: RawRepresentable, Equatable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let developerIssue = Transaction.RevocationReason(rawValue: 1)
        public static let other = Transaction.RevocationReason(rawValue: 0)
        public static var upgradedToBundle: Transaction.RevocationReason { Self(rawValue: 2) }
        public typealias RawValue = Int
    }

    /// How a purchase was taken back.
    public struct RevocationType: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let familyRevocation = Transaction.RevocationType(rawValue: "FAMILY_REVOKE")
        public static let fullRefund = Transaction.RevocationType(rawValue: "REFUND_FULL")
        public static let proratedRefund = Transaction.RevocationType(rawValue: "REFUND_PRORATED")
        public static var assignmentRevocation: Transaction.RevocationType { Self(rawValue: "ASSIGNMENT_REVOKE") }
        public typealias RawValue = String
    }

    /// The kind of offer a transaction used.
    public struct OfferType: RawRepresentable, Equatable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let introductory = Transaction.OfferType(rawValue: 1)
        public static let promotional = Transaction.OfferType(rawValue: 2)
        public static let code = Transaction.OfferType(rawValue: 3)
        public static var winBack: Transaction.OfferType { .init(rawValue: 4) }
        public static var retention: Transaction.OfferType { .init(rawValue: 5) }
        public typealias RawValue = Int
    }

    /// Whether the user bought the product or has it through family sharing.
    public struct OwnershipType: RawRepresentable, Equatable, Hashable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let purchased = Transaction.OwnershipType(rawValue: "PURCHASED")
        public static let familyShared = Transaction.OwnershipType(rawValue: "FAMILY_SHARED")
        public static var assigned: Transaction.OwnershipType { Self(rawValue: "ASSIGNED") }
        public typealias RawValue = String
    }

    /// The offer a transaction used.
    public struct Offer: Equatable, Hashable, Sendable {
        /// How the user paid during the offer.
        public struct PaymentMode: RawRepresentable, Equatable, Hashable, Sendable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let freeTrial = Transaction.Offer.PaymentMode(rawValue: "FREE_TRIAL")
            public static let payAsYouGo = Transaction.Offer.PaymentMode(rawValue: "PAY_AS_YOU_GO")
            public static let payUpFront = Transaction.Offer.PaymentMode(rawValue: "PAY_UP_FRONT")
            public static var oneTime: Transaction.Offer.PaymentMode { Self(rawValue: "ONE_TIME") }
            public typealias RawValue = String
        }

        public let id: String?
        public let type: Transaction.OfferType
        public let paymentMode: Transaction.Offer.PaymentMode?
        public let period: Product.SubscriptionPeriod?

        public init(id: String?, type: Transaction.OfferType, paymentMode: Transaction.Offer.PaymentMode?, period: Product.SubscriptionPeriod? = nil) {
            self.id = id
            self.type = type
            self.paymentMode = paymentMode
            self.period = period
        }
    }

    /// Where a commitment plan's billing stands.
    public struct CommitmentInfo: Equatable, Hashable, Sendable {
        public let billingPeriodNumber: UInt64
        public let totalBillingPeriods: UInt64
        public let expirationDate: Date
        public let price: Decimal

        public init(billingPeriodNumber: UInt64, totalBillingPeriods: UInt64, expirationDate: Date, price: Decimal) {
            self.billingPeriodNumber = billingPeriodNumber
            self.totalBillingPeriods = totalBillingPeriods
            self.expirationDate = expirationDate
            self.price = price
        }
    }

    /// The seats of a multi-seat purchase.
    public struct MultiSeatInfo: Equatable, Hashable, Sendable {
        /// Who sends the seats' invitations.
        public struct InvitationManagement: RawRepresentable, Equatable, Hashable, Sendable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let apple = Transaction.MultiSeatInfo.InvitationManagement(rawValue: "APPLE")
            public static let developer = Transaction.MultiSeatInfo.InvitationManagement(rawValue: "DEVELOPER")
            public typealias RawValue = String
        }

        /// A price for some of the seats.
        public struct PriceTier: Equatable, Hashable, Sendable {
            public let price: Decimal
            public let quantity: Int
            public init(price: Decimal, quantity: Int) {
                self.price = price
                self.quantity = quantity
            }
        }

        public let invitationManagement: Transaction.MultiSeatInfo.InvitationManagement?
        public let priceTiers: [Transaction.MultiSeatInfo.PriceTier]
        public let revokedSeatQuantity: Int?

        public init(invitationManagement: Transaction.MultiSeatInfo.InvitationManagement?, priceTiers: [Transaction.MultiSeatInfo.PriceTier],
                    revokedSeatQuantity: Int?) {
            self.invitationManagement = invitationManagement
            self.priceTiers = priceTiers
            self.revokedSeatQuantity = revokedSeatQuantity
        }
    }

    /// Why a transaction other than a purchase or renewal happened.
    public struct AdditionalTransactionReason: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let seatAddition = Transaction.AdditionalTransactionReason(rawValue: "SEAT_ADDITION")
        public typealias RawValue = String
    }

    public let id: UInt64
    public let originalID: UInt64
    public let webOrderLineItemID: String?
    public let productID: String
    public let subscriptionGroupID: String?
    public let appBundleID: String
    public let purchaseDate: Date
    public let originalPurchaseDate: Date
    public let expirationDate: Date?
    public let purchasedQuantity: Int
    public let isUpgraded: Bool
    public let offer: Transaction.Offer?
    public let revocationDate: Date?
    public let revocationReason: Transaction.RevocationReason?
    public let revocationType: Transaction.RevocationType?
    public let productType: Product.ProductType
    public let appAccountToken: UUID?
    public let environment: AppStore.Environment
    public let reason: Transaction.Reason
    public let storefront: Storefront
    public let deviceVerification: Data
    public let deviceVerificationNonce: UUID
    public let ownershipType: Transaction.OwnershipType
    public let signedDate: Date
    public let billingPlanType: SubscriptionInfo.BillingPlanType?
    public let commitmentInfo: Transaction.CommitmentInfo?
    public let multiSeatInfo: Transaction.MultiSeatInfo?
    public let additionalTransactionReason: Transaction.AdditionalTransactionReason?
    let priceStorage: Decimal?
    let currencyStorage: Locale.Currency?
    let revocationPercentageStorage: Decimal?
    let appTransactionIDStorage: String
    let bundleStorage: Bundled?
    var signature = JSONWebSignature()

    /// The bundle subscription a transaction came with.
    struct Bundled: Hashable, Sendable {
        var productID: String
        var subscriptionGroupID: String
        var transactionID: String
        var originalTransactionID: String
    }

    public typealias ID = UInt64

    /// A transaction, for store providers.
    public init(id: UInt64, originalID: UInt64? = nil, productID: String, productType: Product.ProductType,
                purchaseDate: Date = Date(), originalPurchaseDate: Date? = nil, expirationDate: Date? = nil,
                purchasedQuantity: Int = 1, subscriptionGroupID: String? = nil, appBundleID: String = Bundle.main.bundleIdentifier ?? "",
                webOrderLineItemID: String? = nil, isUpgraded: Bool = false, offer: Transaction.Offer? = nil,
                revocationDate: Date? = nil, revocationReason: Transaction.RevocationReason? = nil,
                revocationType: Transaction.RevocationType? = nil, revocationPercentage: Decimal? = nil,
                appAccountToken: UUID? = nil, environment: AppStore.Environment = .production, reason: Transaction.Reason = .purchase,
                storefront: Storefront, price: Decimal? = nil, currency: Locale.Currency? = nil,
                ownershipType: Transaction.OwnershipType = .purchased, signedDate: Date = Date(),
                deviceVerification: Data = Data(), deviceVerificationNonce: UUID = UUID(), appTransactionID: String = "",
                billingPlanType: SubscriptionInfo.BillingPlanType? = nil, commitmentInfo: Transaction.CommitmentInfo? = nil,
                multiSeatInfo: Transaction.MultiSeatInfo? = nil,
                additionalTransactionReason: Transaction.AdditionalTransactionReason? = nil) {
        self.id = id
        self.originalID = originalID ?? id
        self.productID = productID
        self.productType = productType
        self.purchaseDate = purchaseDate
        self.originalPurchaseDate = originalPurchaseDate ?? purchaseDate
        self.expirationDate = expirationDate
        self.purchasedQuantity = purchasedQuantity
        self.subscriptionGroupID = subscriptionGroupID
        self.appBundleID = appBundleID
        self.webOrderLineItemID = webOrderLineItemID
        self.isUpgraded = isUpgraded
        self.offer = offer
        self.revocationDate = revocationDate
        self.revocationReason = revocationReason
        self.revocationType = revocationType
        self.appAccountToken = appAccountToken
        self.environment = environment
        self.reason = reason
        self.storefront = storefront
        self.ownershipType = ownershipType
        self.signedDate = signedDate
        self.deviceVerification = deviceVerification
        self.deviceVerificationNonce = deviceVerificationNonce
        self.billingPlanType = billingPlanType
        self.commitmentInfo = commitmentInfo
        self.multiSeatInfo = multiSeatInfo
        self.additionalTransactionReason = additionalTransactionReason
        priceStorage = price
        currencyStorage = currency
        revocationPercentageStorage = revocationPercentage
        appTransactionIDStorage = appTransactionID
        bundleStorage = nil
    }

    /// The transaction with `signature` attached.
    public func signed(_ signature: JSONWebSignature) -> Transaction {
        var copy = self
        copy.signature = signature
        return copy
    }

    /// The transaction as JSON: the signed payload when there is one, with the App Store Server API's field names.
    public var jsonRepresentation: Data {
        if !signature.payloadData.isEmpty { return signature.payloadData }
        return payloadJSON()
    }

    func payloadJSON() -> Data {
        var object: [String: Any] = [
            "transactionId": String(id), "originalTransactionId": String(originalID), "productId": productID,
            "bundleId": appBundleID, "purchaseDate": purchaseDate.millisecondsSince1970,
            "originalPurchaseDate": originalPurchaseDate.millisecondsSince1970, "quantity": purchasedQuantity,
            "type": productType.rawValue, "inAppOwnershipType": ownershipType.rawValue,
            "signedDate": signedDate.millisecondsSince1970, "environment": environment.rawValue,
            "transactionReason": reason.rawValue, "storefront": storefront.countryCode, "storefrontId": storefront.id,
            "isUpgraded": isUpgraded,
        ]
        if let expirationDate { object["expiresDate"] = expirationDate.millisecondsSince1970 }
        if let subscriptionGroupID { object["subscriptionGroupIdentifier"] = subscriptionGroupID }
        if let webOrderLineItemID { object["webOrderLineItemId"] = webOrderLineItemID }
        if let revocationDate { object["revocationDate"] = revocationDate.millisecondsSince1970 }
        if let revocationReason { object["revocationReason"] = revocationReason.rawValue }
        if let appAccountToken { object["appAccountToken"] = appAccountToken.uuidString.lowercased() }
        if let priceStorage { object["price"] = NSDecimalNumber(decimal: priceStorage * 1000).int64Value }
        if let currencyStorage { object["currency"] = currencyStorage.identifier }
        if let offer {
            object["offerType"] = offer.type.rawValue
            if let id = offer.id { object["offerIdentifier"] = id }
            if let mode = offer.paymentMode { object["offerDiscountType"] = mode.rawValue }
            if let period = offer.period { object["offerPeriod"] = period.iso8601 }
        }
        if !appTransactionIDStorage.isEmpty { object["appTransactionId"] = appTransactionIDStorage }
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    @available(*, deprecated, renamed: "offer.type", message: "Use the offer property instead.")
    public var offerType: Transaction.OfferType? { offer?.type }
    @available(*, deprecated, renamed: "offer.id", message: "Use the offer property instead.")
    public var offerID: String? { offer?.id }
    @available(*, deprecated, renamed: "offer.paymentMode.rawValue", message: "Use the offer property instead.")
    public var offerPaymentModeStringRepresentation: String? { offer?.paymentMode?.rawValue }
    @available(*, deprecated, message: "Use the offer property instead.")
    public var offerPeriodStringRepresentation: String? { offer?.period?.iso8601 }
    @available(*, deprecated, message: "Use the revocationType property instead")
    public var revocationTypeStringRepresentation: String? { revocationType?.rawValue }
    /// The share of the price refunded, from 0 to 1.
    public var revocationPercentage: Decimal? { revocationPercentageStorage }
    @available(*, deprecated, message: "Use the environment property instead")
    public var environmentStringRepresentation: String { environment.rawValue }
    @available(*, deprecated, message: "Use the reason property instead")
    public var reasonStringRepresentation: String { reason.rawValue }
    public var storefrontCountryCode: String { storefront.countryCode }
    public var price: Decimal? { priceStorage }
    public var currency: Locale.Currency? { currencyStorage }
    @available(*, deprecated, renamed: "currency.identifier", message: "Use the currency property instead")
    public var currencyCode: String? { currencyStorage?.identifier }
    public var bundleProductID: String? { bundleStorage?.productID }
    public var bundleSubscriptionGroupID: String? { bundleStorage?.subscriptionGroupID }
    public var previousOriginalTransactionID: UInt64? { nil }
    public var bundleTransactionID: String? { bundleStorage?.transactionID }
    public var bundleOriginalTransactionID: String? { bundleStorage?.originalTransactionID }
    public var appTransactionID: String { appTransactionIDStorage }

    /// Tells the store provider the app has delivered what the transaction bought, so it's no longer unfinished
    /// (and, for a consumable, may be bought again).
    public func finish() async {
        await StoreProviders.current.finish(self)
    }
}

extension Transaction: Equatable {
    public static func == (lhs: Transaction, rhs: Transaction) -> Bool {
        lhs.jsonRepresentation == rhs.jsonRepresentation && lhs.signature == rhs.signature
    }
}

extension Transaction: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(jsonRepresentation)
        hasher.combine(signature)
    }
}

extension Transaction: CustomDebugStringConvertible {
    public var debugDescription: String { String(decoding: jsonRepresentation, as: UTF8.self) }
}

extension Transaction {
    /// An asynchronous sequence of transactions.
    public struct Transactions: AsyncSequence {
        public typealias Element = VerificationResult<Transaction>
        let source: StoreStream<Element>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var base: AsyncStream<Element>.Iterator
            public mutating func next() async -> VerificationResult<Transaction>? { await base.next() }
            public typealias Element = VerificationResult<Transaction>
        }

        public func makeAsyncIterator() -> Transaction.Transactions.AsyncIterator {
            AsyncIterator(base: source.make().makeAsyncIterator())
        }
    }

    /// Every transaction the user has for the app, newest first; finished consumables are left out.
    public static var all: Transaction.Transactions {
        Transactions(source: .snapshot { await StoreProviders.current.transactions() })
    }

    /// The transactions that entitle the user to something now: the latest of each non-consumable,
    /// non-renewing and auto-renewable product that isn't expired, revoked or upgraded.
    public static var currentEntitlements: Transaction.Transactions {
        Transactions(source: .snapshot { entitlements(in: await StoreProviders.current.transactions()) })
    }

    @available(*, deprecated, message: "Use the currentEntitlements(for:) method instead.")
    public static func currentEntitlement(for productID: String) async -> VerificationResult<Transaction>? {
        entitlements(in: await StoreProviders.current.transactions()).first { $0.unsafePayloadValue.productID == productID }
    }

    /// The newest transaction for the product.
    public static func latest(for productID: String) async -> VerificationResult<Transaction>? {
        await StoreProviders.current.transactions().filter { $0.unsafePayloadValue.productID == productID }
            .max { $0.unsafePayloadValue.purchaseDate < $1.unsafePayloadValue.purchaseDate }
    }

    /// The transactions the app hasn't finished.
    public static var unfinished: Transaction.Transactions {
        Transactions(source: .snapshot { await StoreProviders.current.unfinishedTransactions() })
    }

    /// Transactions made or changed outside a `purchase` call while the app runs: renewals, refunds, purchases
    /// approved later or made on another device, as the store provider reports them.
    public static var updates: Transaction.Transactions { Transactions(source: .live(StoreHub.transactions)) }

    /// Every transaction for the product, newest first.
    public static func all(for productID: String) -> Transaction.Transactions {
        Transactions(source: .snapshot {
            await StoreProviders.current.transactions().filter { $0.unsafePayloadValue.productID == productID }
        })
    }

    /// The transactions that entitle the user to the product now.
    public static func currentEntitlements(for productID: String) -> Transaction.Transactions {
        Transactions(source: .snapshot {
            entitlements(in: await StoreProviders.current.transactions()).filter { $0.unsafePayloadValue.productID == productID }
        })
    }

    /// Picks the entitlements out of a transaction history.
    static func entitlements(in history: [VerificationResult<Transaction>], now: Date = Date()) -> [VerificationResult<Transaction>] {
        var latest: [String: VerificationResult<Transaction>] = [:]
        for result in history {
            let transaction = result.unsafePayloadValue
            guard transaction.productType != .consumable else { continue }
            if let current = latest[transaction.productID], current.unsafePayloadValue.purchaseDate >= transaction.purchaseDate { continue }
            latest[transaction.productID] = result
        }
        return latest.values.filter { result in
            let transaction = result.unsafePayloadValue
            if transaction.revocationDate != nil || transaction.isUpgraded { return false }
            if let expiration = transaction.expirationDate, expiration <= now { return false }
            return true
        }.sorted { $0.unsafePayloadValue.purchaseDate > $1.unsafePayloadValue.purchaseDate }
    }
}

extension Transaction {
    /// Why a refund request failed.
    public enum RefundRequestError: Error {
        case duplicateRequest
        case failed
        case ineligible
    }

    /// How a refund request ended.
    public enum RefundRequestStatus {
        case success
        case userCancelled
    }

    /// Asks the store provider to start a refund request for the transaction.
    public func beginRefundRequest(in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus {
        try await Transaction.beginRefundRequest(for: id, in: scene)
    }

    /// Asks the store provider to start a refund request for the transaction `transactionID`.
    @MainActor public static func beginRefundRequest(for transactionID: UInt64, in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus {
        try await StoreProviders.current.beginRefundRequest(for: transactionID, in: scene)
    }
}

extension Transaction {
    /// The status of the subscription the transaction belongs to.
    public var subscriptionStatus: Product.SubscriptionInfo.Status? {
        get async {
            guard let subscriptionGroupID else { return nil }
            return try? await Product.SubscriptionInfo.status(for: subscriptionGroupID)
                .first { $0.transaction.unsafePayloadValue.originalID == originalID }
        }
    }
}

extension Transaction.RefundRequestError: Sendable {}
extension Transaction.RefundRequestStatus: Sendable {}
extension Transaction: Sendable {}
extension Transaction.RevocationReason: Sendable {}
extension Transaction.OfferType: Sendable {}
extension Transaction.OwnershipType: Sendable {}
extension Transaction.Transactions: Sendable {}
extension Transaction.RefundRequestError: Equatable {}
extension Transaction.RefundRequestError: Hashable {}
extension Transaction.RefundRequestStatus: Equatable {}
extension Transaction.RefundRequestStatus: Hashable {}

extension Transaction.RefundRequestError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .duplicateRequest: "A refund was already requested for this purchase."
        case .failed: "The refund request couldn't be made."
        case .ineligible: "This purchase can't be refunded."
        }
    }

    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { nil }
}

extension Transaction.OfferType {
    public var localizedDescription: String {
        switch self {
        case .introductory: "Introductory offer"
        case .promotional: "Promotional offer"
        case .code: "Offer code"
        case .winBack: "Win-back offer"
        case .retention: "Retention offer"
        default: "Offer"
        }
    }
}

extension Transaction.RevocationReason {
    public var localizedDescription: String {
        switch self {
        case .developerIssue: "An issue with the app"
        case .upgradedToBundle: "Upgraded to a bundle"
        default: "Other"
        }
    }
}

extension Transaction.OwnershipType {
    public var localizedDescription: String {
        switch self {
        case .purchased: "Purchased"
        case .familyShared: "Family shared"
        case .assigned: "Assigned"
        default: rawValue
        }
    }
}
