import Foundation

/// A product's subscription details.
public typealias SubscriptionInfo = Product.SubscriptionInfo

extension Product {
    /// What an auto-renewable subscription product offers: its group, period and offers.
    public struct SubscriptionInfo: Equatable, Hashable {
        public let introductoryOffer: Product.SubscriptionOffer?
        public let promotionalOffers: [Product.SubscriptionOffer]
        public let winBackOffers: [Product.SubscriptionOffer]
        public let subscriptionGroupID: String
        public let subscriptionPeriod: Product.SubscriptionPeriod
        public let pricingTerms: [Product.SubscriptionInfo.PricingTerms]
        public let bundledSubscriptions: [Product.SubscriptionInfo.BundledSubscription]
        /// The subscription's level in its group; 1 is the highest.
        public let groupLevel: Int
        public let groupDisplayName: String

        /// A subscription's details, for store providers.
        public init(subscriptionGroupID: String, subscriptionPeriod: Product.SubscriptionPeriod, groupLevel: Int = 1,
                    groupDisplayName: String = "", introductoryOffer: Product.SubscriptionOffer? = nil,
                    promotionalOffers: [Product.SubscriptionOffer] = [], winBackOffers: [Product.SubscriptionOffer] = [],
                    pricingTerms: [Product.SubscriptionInfo.PricingTerms] = [],
                    bundledSubscriptions: [Product.SubscriptionInfo.BundledSubscription] = []) {
            self.subscriptionGroupID = subscriptionGroupID
            self.subscriptionPeriod = subscriptionPeriod
            self.groupLevel = groupLevel
            self.groupDisplayName = groupDisplayName
            self.introductoryOffer = introductoryOffer
            self.promotionalOffers = promotionalOffers
            self.winBackOffers = winBackOffers
            self.pricingTerms = pricingTerms
            self.bundledSubscriptions = bundledSubscriptions
        }

        /// Whether the user can still get the group's introductory offer.
        public var isEligibleForIntroOffer: Bool {
            get async { await Self.isEligibleForIntroOffer(for: subscriptionGroupID) }
        }

        /// Whether the user can still get the introductory offer of the group `groupID`: they've never subscribed
        /// to it, unless the store provider says otherwise.
        public static func isEligibleForIntroOffer(for groupID: String) async -> Bool {
            await StoreProviders.current.isEligibleForIntroOffer(subscriptionGroupID: groupID)
        }

        /// The statuses of the subscription's group.
        public var status: [Product.SubscriptionInfo.Status] {
            get async throws { try await Product.SubscriptionInfo.status(for: subscriptionGroupID) }
        }

        /// The statuses of the user's subscriptions in the group `groupID`, one per subscription (a family member's
        /// shared subscription is another).
        public static func status(for groupID: String) async throws -> [Product.SubscriptionInfo.Status] {
            try await StoreProviders.current.subscriptionStatuses(subscriptionGroupID: groupID)
        }

        /// The status of the subscription that the transaction `transactionID` belongs to.
        public static func status(transactionID: UInt64) async throws -> SubscriptionStatus? {
            let all = await StoreProviders.current.transactions()
            guard let transaction = all.map(\.unsafePayloadValue).first(where: { $0.id == transactionID }),
                  let group = transaction.subscriptionGroupID else { return nil }
            return try await status(for: group).first { $0.transaction.unsafePayloadValue.originalID == transaction.originalID }
        }
    }
}

extension Product.SubscriptionInfo: Sendable {}

extension Product.SubscriptionInfo {
    public typealias BillingPeriod = SubscriptionPeriod

    /// How a commitment plan bills: each month or all at once.
    public struct BillingPlanType: Equatable, Hashable, RawRepresentable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let monthly = Product.SubscriptionInfo.BillingPlanType(rawValue: "MONTHLY")
        public static let upFront = Product.SubscriptionInfo.BillingPlanType(rawValue: "UP_FRONT")
        public typealias RawValue = String
    }

    /// The whole commitment of a plan billed over several periods.
    public struct CommitmentInfo: Hashable, Sendable {
        public let price: Decimal
        public let displayPrice: String
        public let period: SubscriptionPeriod

        public init(price: Decimal, displayPrice: String, period: SubscriptionPeriod) {
            self.price = price
            self.displayPrice = displayPrice
            self.period = period
        }
    }

    /// What each billing charges.
    public struct BillingInfo: Equatable, Hashable, Sendable {
        public let price: Decimal
        public let displayPrice: String
        public let period: Product.SubscriptionInfo.BillingPeriod

        public init(price: Decimal, displayPrice: String, period: Product.SubscriptionInfo.BillingPeriod) {
            self.price = price
            self.displayPrice = displayPrice
            self.period = period
        }
    }

    /// One way to pay for the subscription.
    public struct PricingTerms: Hashable, Sendable {
        @available(*, deprecated, message: "Use pricingModel instead.")
        public let billingPrice: Decimal
        @available(*, deprecated, message: "Use pricingModel instead.")
        public let billingDisplayPrice: String
        @available(*, deprecated, message: "Use pricingModel instead.")
        public let billingPeriod: Product.SubscriptionInfo.BillingPeriod
        public let billingPlanType: Product.SubscriptionInfo.BillingPlanType
        @available(*, deprecated, message: "Use pricingModel instead.")
        public let commitmentInfo: Product.SubscriptionInfo.CommitmentInfo
        public let subscriptionOffers: [Product.SubscriptionOffer]
        public let pricingModel: Product.SubscriptionInfo.PricingTerms.PricingModel

        /// Terms with one price, for store providers.
        public init(billingPlanType: Product.SubscriptionInfo.BillingPlanType, billingInfo: Product.SubscriptionInfo.BillingInfo,
                    commitmentInfo: Product.SubscriptionInfo.CommitmentInfo, subscriptionOffers: [Product.SubscriptionOffer] = []) {
            self.init(billingPlanType: billingPlanType,
                      pricingModel: .singlePrice(SinglePrice(billingInfo: billingInfo, commitmentInfo: commitmentInfo)),
                      subscriptionOffers: subscriptionOffers)
        }

        /// Terms with any pricing model, for store providers.
        public init(billingPlanType: Product.SubscriptionInfo.BillingPlanType, pricingModel: Product.SubscriptionInfo.PricingTerms.PricingModel,
                    subscriptionOffers: [Product.SubscriptionOffer] = []) {
            self.billingPlanType = billingPlanType
            self.pricingModel = pricingModel
            self.subscriptionOffers = subscriptionOffers
            let billing: BillingInfo
            let commitment: CommitmentInfo
            switch pricingModel {
            case .singlePrice(let single):
                billing = single.billingInfo
                commitment = single.commitmentInfo
            case .seatBased(let seats):
                billing = seats.priceTiers.first?.billingInfo ?? BillingInfo(price: 0, displayPrice: "", period: .monthly)
                commitment = CommitmentInfo(price: billing.price, displayPrice: billing.displayPrice, period: billing.period)
            }
            billingPrice = billing.price
            billingDisplayPrice = billing.displayPrice
            billingPeriod = billing.period
            commitmentInfo = commitment
        }

        /// The terms' offers of one type.
        public subscript(offers type: Product.SubscriptionOffer.OfferType) -> [Product.SubscriptionOffer] {
            subscriptionOffers.filter { $0.type == type }
        }
    }
}

extension Product.SubscriptionInfo.PricingTerms {
    /// How the price is set.
    public enum PricingModel: Equatable, Hashable, Sendable {
        case singlePrice(Product.SubscriptionInfo.PricingTerms.SinglePrice)
        case seatBased(Product.SubscriptionInfo.PricingTerms.SeatBasedPricing)
    }

    /// One price for the subscription.
    public struct SinglePrice: Equatable, Hashable, Sendable {
        public let billingInfo: Product.SubscriptionInfo.BillingInfo
        public let commitmentInfo: Product.SubscriptionInfo.CommitmentInfo

        public init(billingInfo: Product.SubscriptionInfo.BillingInfo, commitmentInfo: Product.SubscriptionInfo.CommitmentInfo) {
            self.billingInfo = billingInfo
            self.commitmentInfo = commitmentInfo
        }
    }

    /// Prices by how many seats are bought.
    public struct SeatBasedPricing: Equatable, Hashable, Sendable {
        /// The price for a range of seat counts.
        public struct PriceTier: Equatable, Hashable, Sendable {
            public let minimumSeats: Int
            public let maximumSeats: Int?
            public let billingInfo: Product.SubscriptionInfo.BillingInfo

            public init(minimumSeats: Int, maximumSeats: Int?, billingInfo: Product.SubscriptionInfo.BillingInfo) {
                self.minimumSeats = minimumSeats
                self.maximumSeats = maximumSeats
                self.billingInfo = billingInfo
            }
        }

        public let priceTiers: [Product.SubscriptionInfo.PricingTerms.SeatBasedPricing.PriceTier]

        public init(priceTiers: [Product.SubscriptionInfo.PricingTerms.SeatBasedPricing.PriceTier]) {
            self.priceTiers = priceTiers
        }
    }
}

extension Product.SubscriptionInfo {
    /// A subscription that comes with a bundle subscription.
    public struct BundledSubscription: Equatable, Hashable, Sendable {
        public let id: Product.ID
        public let displayName: String
        public let description: String
        public let price: Decimal
        public let displayPrice: String
        public let isFamilyShareable: Bool
        public let subscriptionGroupID: String
        public let subscriptionGroupLevel: Int
        public let subscriptionGroupDisplayName: String

        public init(id: Product.ID, displayName: String, description: String, price: Decimal, displayPrice: String,
                    isFamilyShareable: Bool, subscriptionGroupID: String, subscriptionGroupLevel: Int, subscriptionGroupDisplayName: String) {
            self.id = id
            self.displayName = displayName
            self.description = description
            self.price = price
            self.displayPrice = displayPrice
            self.isFamilyShareable = isFamilyShareable
            self.subscriptionGroupID = subscriptionGroupID
            self.subscriptionGroupLevel = subscriptionGroupLevel
            self.subscriptionGroupDisplayName = subscriptionGroupDisplayName
        }
    }
}

// MARK: - Renewal state and info

extension Product.SubscriptionInfo {
    /// Where a subscription stands.
    public struct RenewalState: RawRepresentable, Equatable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let subscribed = Product.SubscriptionInfo.RenewalState(rawValue: 1)
        public static let expired = Product.SubscriptionInfo.RenewalState(rawValue: 2)
        public static let inBillingRetryPeriod = Product.SubscriptionInfo.RenewalState(rawValue: 3)
        public static let inGracePeriod = Product.SubscriptionInfo.RenewalState(rawValue: 4)
        public static let revoked = Product.SubscriptionInfo.RenewalState(rawValue: 5)
        public typealias RawValue = Int
    }

    /// What happens to a subscription at its next renewal.
    public struct RenewalInfo: StoreSignedValue {
        /// Why a subscription expired.
        public struct ExpirationReason: RawRepresentable, Equatable, Hashable {
            public let rawValue: Int
            public init(rawValue: Int) { self.rawValue = rawValue }
            public static let autoRenewDisabled = Product.SubscriptionInfo.RenewalInfo.ExpirationReason(rawValue: 1)
            public static let billingError = Product.SubscriptionInfo.RenewalInfo.ExpirationReason(rawValue: 2)
            public static let didNotConsentToPriceIncrease = Product.SubscriptionInfo.RenewalInfo.ExpirationReason(rawValue: 3)
            public static let productUnavailable = Product.SubscriptionInfo.RenewalInfo.ExpirationReason(rawValue: 4)
            public static let unknown = Product.SubscriptionInfo.RenewalInfo.ExpirationReason(rawValue: 5)
            public static var unbundled: Product.SubscriptionInfo.RenewalInfo.ExpirationReason { Self(rawValue: 6) }
            public typealias RawValue = Int
        }

        /// Whether the user has a price increase to agree to.
        @frozen public enum PriceIncreaseStatus: Equatable, Hashable {
            case noIncreasePending
            case pending
            case agreed
        }

        /// The renewal of a commitment plan.
        public struct CommitmentInfo: Sendable, Hashable {
            public let autoRenewPreference: String
            public let renewalBillingPlanType: SubscriptionInfo.BillingPlanType
            public let renewalDate: Date
            public let renewalPrice: Decimal
            public let willAutoRenew: Bool

            public init(autoRenewPreference: String, renewalBillingPlanType: SubscriptionInfo.BillingPlanType, renewalDate: Date,
                        renewalPrice: Decimal, willAutoRenew: Bool) {
                self.autoRenewPreference = autoRenewPreference
                self.renewalBillingPlanType = renewalBillingPlanType
                self.renewalDate = renewalDate
                self.renewalPrice = renewalPrice
                self.willAutoRenew = willAutoRenew
            }
        }

        /// The seats a multi-seat subscription renews with.
        public struct MultiSeatInfo: Equatable, Hashable, Sendable {
            public let renewalPriceTiers: [Transaction.MultiSeatInfo.PriceTier]
            public init(renewalPriceTiers: [Transaction.MultiSeatInfo.PriceTier]) { self.renewalPriceTiers = renewalPriceTiers }
        }

        public let originalTransactionID: UInt64
        public let currentProductID: String
        public let willAutoRenew: Bool
        /// The product the subscription renews to.
        public let autoRenewPreference: String?
        public let expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason?
        public let priceIncreaseStatus: Product.SubscriptionInfo.RenewalInfo.PriceIncreaseStatus
        public let isInBillingRetry: Bool
        public let gracePeriodExpirationDate: Date?
        public let offer: Transaction.Offer?
        public let environment: AppStore.Environment
        public let eligibleWinBackOfferIDs: [String]
        public let deviceVerification: Data
        public let deviceVerificationNonce: UUID
        public let signedDate: Date
        public let commitmentInfo: Product.SubscriptionInfo.RenewalInfo.CommitmentInfo?
        public let renewalBillingPlanType: SubscriptionInfo.BillingPlanType?
        public let renewalQuantity: Int?
        public let multiSeatInfo: Product.SubscriptionInfo.RenewalInfo.MultiSeatInfo?
        let recentSubscriptionStartDateStorage: Date
        let renewalDateStorage: Date?
        let renewalPriceStorage: Decimal?
        let currencyStorage: Locale.Currency?
        let appAccountTokenStorage: UUID?
        let appTransactionIDStorage: String
        let bundle: (productID: String, groupID: String, originalTransactionID: String, willUnbundle: Bool)?
        var signature = JSONWebSignature()

        /// Renewal info, for store providers.
        public init(originalTransactionID: UInt64, currentProductID: String, willAutoRenew: Bool, autoRenewPreference: String? = nil,
                    expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason? = nil,
                    priceIncreaseStatus: Product.SubscriptionInfo.RenewalInfo.PriceIncreaseStatus = .noIncreasePending,
                    isInBillingRetry: Bool = false, gracePeriodExpirationDate: Date? = nil, offer: Transaction.Offer? = nil,
                    environment: AppStore.Environment = .production, recentSubscriptionStartDate: Date, renewalDate: Date? = nil,
                    renewalPrice: Decimal? = nil, currency: Locale.Currency? = nil, eligibleWinBackOfferIDs: [String] = [],
                    appAccountToken: UUID? = nil, appTransactionID: String = "", signedDate: Date = Date(),
                    deviceVerification: Data = Data(), deviceVerificationNonce: UUID = UUID(),
                    commitmentInfo: Product.SubscriptionInfo.RenewalInfo.CommitmentInfo? = nil,
                    renewalBillingPlanType: SubscriptionInfo.BillingPlanType? = nil, renewalQuantity: Int? = nil,
                    multiSeatInfo: Product.SubscriptionInfo.RenewalInfo.MultiSeatInfo? = nil) {
            self.originalTransactionID = originalTransactionID
            self.currentProductID = currentProductID
            self.willAutoRenew = willAutoRenew
            self.autoRenewPreference = autoRenewPreference ?? currentProductID
            self.expirationReason = expirationReason
            self.priceIncreaseStatus = priceIncreaseStatus
            self.isInBillingRetry = isInBillingRetry
            self.gracePeriodExpirationDate = gracePeriodExpirationDate
            self.offer = offer
            self.environment = environment
            self.eligibleWinBackOfferIDs = eligibleWinBackOfferIDs
            self.deviceVerification = deviceVerification
            self.deviceVerificationNonce = deviceVerificationNonce
            self.signedDate = signedDate
            self.commitmentInfo = commitmentInfo
            self.renewalBillingPlanType = renewalBillingPlanType
            self.renewalQuantity = renewalQuantity
            self.multiSeatInfo = multiSeatInfo
            recentSubscriptionStartDateStorage = recentSubscriptionStartDate
            renewalDateStorage = renewalDate
            renewalPriceStorage = renewalPrice
            currencyStorage = currency
            appAccountTokenStorage = appAccountToken
            appTransactionIDStorage = appTransactionID
            bundle = nil
        }

        /// The info with `signature` attached.
        public func signed(_ signature: JSONWebSignature) -> Product.SubscriptionInfo.RenewalInfo {
            var copy = self
            copy.signature = signature
            return copy
        }

        @available(*, deprecated, renamed: "offer.id", message: "Use the offer property instead.")
        public var offerID: String? { offer?.id }
        @available(*, deprecated, renamed: "offer.type", message: "Use the offer property instead.")
        public var offerType: Transaction.OfferType? { offer?.type }
        @available(*, deprecated, renamed: "offer.paymentMode.rawValue", message: "Use the offer property instead.")
        public var offerPaymentModeStringRepresentation: String? { offer?.paymentMode?.rawValue }
        @available(*, deprecated, message: "Use the offer property instead.")
        public var offerPeriodStringRepresentation: String? { offer?.period?.iso8601 }
        @available(*, deprecated, message: "Use the environment property instead.")
        public var environmentStringRepresentation: String { environment.rawValue }

        /// When the latest unbroken run of the subscription started.
        public var recentSubscriptionStartDate: Date { recentSubscriptionStartDateStorage }
        /// When the subscription renews next, or expires.
        public var renewalDate: Date? { renewalDateStorage }
        public var renewalPrice: Decimal? { renewalPriceStorage }
        public var currency: Locale.Currency? { currencyStorage }
        @available(*, deprecated, renamed: "currency.identifier", message: "Use the currency property instead.")
        public var currencyCode: String? { currencyStorage?.identifier }
        public var bundleProductID: String? { bundle?.productID }
        public var bundleSubscriptionGroupID: String? { bundle?.groupID }
        public var bundleOriginalTransactionID: String? { bundle?.originalTransactionID }
        public var willUnbundle: Bool { bundle?.willUnbundle ?? false }
        public var appAccountToken: UUID? { appAccountTokenStorage }
        public var appTransactionID: String { appTransactionIDStorage }

        /// The renewal info as JSON: the signed payload when there is one.
        public var jsonRepresentation: Data {
            if !signature.payloadData.isEmpty { return signature.payloadData }
            return payloadJSON()
        }

        func payloadJSON() -> Data {
            var object: [String: Any] = [
                "originalTransactionId": String(originalTransactionID), "productId": currentProductID,
                "autoRenewStatus": willAutoRenew ? 1 : 0, "environment": environment.rawValue,
                "recentSubscriptionStartDate": recentSubscriptionStartDate.millisecondsSince1970,
                "signedDate": signedDate.millisecondsSince1970, "isInBillingRetryPeriod": isInBillingRetry,
                "priceIncreaseStatus": priceIncreaseStatus == .agreed ? 1 : 0,
            ]
            if let autoRenewPreference { object["autoRenewProductId"] = autoRenewPreference }
            if let expirationReason { object["expirationIntent"] = expirationReason.rawValue }
            if let renewalDate { object["renewalDate"] = renewalDate.millisecondsSince1970 }
            if let renewalPrice { object["renewalPrice"] = NSDecimalNumber(decimal: renewalPrice * 1000).int64Value }
            if let currency { object["currency"] = currency.identifier }
            if let gracePeriodExpirationDate { object["gracePeriodExpiresDate"] = gracePeriodExpirationDate.millisecondsSince1970 }
            if let appAccountToken { object["appAccountToken"] = appAccountToken.uuidString.lowercased() }
            return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        }
    }

    /// The status of one of the user's subscriptions in a group.
    public struct Status: Equatable, Hashable {
        public let state: Product.SubscriptionInfo.RenewalState
        public let transaction: VerificationResult<Transaction>
        public let renewalInfo: VerificationResult<Product.SubscriptionInfo.RenewalInfo>

        /// A status, for store providers.
        public init(state: Product.SubscriptionInfo.RenewalState, transaction: VerificationResult<Transaction>,
                    renewalInfo: VerificationResult<Product.SubscriptionInfo.RenewalInfo>) {
            self.state = state
            self.transaction = transaction
            self.renewalInfo = renewalInfo
        }
    }
}

extension Product.SubscriptionInfo.RenewalInfo: Equatable {
    public static func == (lhs: Product.SubscriptionInfo.RenewalInfo, rhs: Product.SubscriptionInfo.RenewalInfo) -> Bool {
        lhs.jsonRepresentation == rhs.jsonRepresentation && lhs.signature == rhs.signature
    }
}

extension Product.SubscriptionInfo.RenewalInfo: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(jsonRepresentation)
        hasher.combine(signature)
    }
}

extension Product.SubscriptionInfo.RenewalInfo: CustomDebugStringConvertible {
    public var debugDescription: String { String(decoding: jsonRepresentation, as: UTF8.self) }
}

extension Product.SubscriptionInfo.Status {
    /// An asynchronous sequence of subscription statuses.
    public struct Statuses: AsyncSequence {
        public typealias Element = Product.SubscriptionInfo.Status
        let source: StoreStream<Element>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var base: AsyncStream<Element>.Iterator
            public mutating func next() async -> Product.SubscriptionInfo.Status.Statuses.Element? { await base.next() }
            public typealias Element = Product.SubscriptionInfo.Status.Statuses.Element
        }

        public func makeAsyncIterator() -> Product.SubscriptionInfo.Status.Statuses.AsyncIterator {
            AsyncIterator(base: source.make().makeAsyncIterator())
        }
    }

    /// Statuses as they change while the app runs, as the store provider reports them.
    public static var updates: Product.SubscriptionInfo.Status.Statuses { Statuses(source: .live(StoreHub.statuses)) }

    /// Every group's statuses, once each.
    public static var all: AsyncStream<(groupID: String, statuses: [Product.SubscriptionInfo.Status])> {
        AsyncStream { continuation in
            let task = Task {
                let provider = StoreProviders.current
                let groups = Set(await provider.transactions().compactMap(\.unsafePayloadValue.subscriptionGroupID))
                for group in groups.sorted() {
                    if let statuses = try? await provider.subscriptionStatuses(subscriptionGroupID: group) {
                        continuation.yield((groupID: group, statuses: statuses))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension Product.SubscriptionInfo.RenewalState: Sendable {}
extension Product.SubscriptionInfo.Status: Sendable {}
extension Product.SubscriptionInfo.Status.Statuses: Sendable {}
extension Product.SubscriptionInfo.RenewalInfo: @unchecked Sendable {}
extension Product.SubscriptionInfo.RenewalInfo.ExpirationReason: Sendable {}
extension Product.SubscriptionInfo.RenewalInfo.PriceIncreaseStatus: Sendable {}

/// A subscription's renewal state.
public typealias SubscriptionRenewalState = Product.SubscriptionInfo.RenewalState
/// A subscription's status.
public typealias SubscriptionStatus = Product.SubscriptionInfo.Status
/// A subscription's renewal info.
public typealias SubscriptionRenewalInfo = Product.SubscriptionInfo.RenewalInfo

extension Product.SubscriptionInfo.RenewalState {
    public var localizedDescription: String {
        switch self {
        case .subscribed: "Subscribed"
        case .expired: "Expired"
        case .inBillingRetryPeriod: "In billing retry period"
        case .inGracePeriod: "In grace period"
        case .revoked: "Revoked"
        default: "Unknown"
        }
    }
}

extension Product.SubscriptionInfo.RenewalInfo.ExpirationReason {
    public var localizedDescription: String {
        switch self {
        case .autoRenewDisabled: "Automatic renewal was turned off"
        case .billingError: "Billing failed"
        case .didNotConsentToPriceIncrease: "The price increase wasn't agreed to"
        case .productUnavailable: "The product wasn't available"
        case .unbundled: "Left a bundle"
        default: "Unknown"
        }
    }
}

extension Product.SubscriptionInfo.RenewalInfo.PriceIncreaseStatus {
    public var localizedDescription: String {
        switch self {
        case .noIncreasePending: "No price increase pending"
        case .pending: "Price increase pending"
        case .agreed: "Price increase agreed"
        }
    }
}

extension Date {
    var millisecondsSince1970: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
}
