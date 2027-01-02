import Foundation
import UIKit

/// Something the app sells: an in-app purchase or a subscription. Products come from
/// `Product.products(for:)`, which asks `StoreProviders.current`; store providers make them with the
/// initializer below.
public struct Product: Identifiable {
    /// What kind of in-app purchase a product is.
    public struct ProductType: RawRepresentable, Equatable, Hashable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let consumable = Product.ProductType(rawValue: "Consumable")
        public static let nonConsumable = Product.ProductType(rawValue: "Non-Consumable")
        public static let nonRenewable = Product.ProductType(rawValue: "Non-Renewing Subscription")
        public static let autoRenewable = Product.ProductType(rawValue: "Auto-Renewable Subscription")
        public static let subscriptionBundle = Product.ProductType(rawValue: "Subscription Bundle")
        public static let subscriptionSuite = Product.ProductType(rawValue: "Subscription Suite")

        public typealias RawValue = String
    }

    public let id: String
    public let type: Product.ProductType
    public let displayName: String
    public let description: String
    public let price: Decimal
    public let displayPrice: String
    public let isFamilyShareable: Bool
    public let supportsMultiSeatPurchase: Bool
    public let subscription: Product.SubscriptionInfo?
    /// The locale prices are in (its currency and number formats).
    let priceLocale: Locale

    public typealias ID = String

    /// A product, for store providers. `displayPrice` defaults to `price` formatted in `priceLocale`'s currency.
    public init(id: String, type: Product.ProductType, displayName: String, description: String, price: Decimal,
                displayPrice: String? = nil, isFamilyShareable: Bool = false, subscription: Product.SubscriptionInfo? = nil,
                priceLocale: Locale = .current, supportsMultiSeatPurchase: Bool = false) {
        self.id = id
        self.type = type
        self.displayName = displayName
        self.description = description
        self.price = price
        self.isFamilyShareable = isFamilyShareable
        self.subscription = subscription
        self.priceLocale = priceLocale
        self.supportsMultiSeatPurchase = supportsMultiSeatPurchase
        self.displayPrice = displayPrice ?? Product.format(price, in: priceLocale)
    }

    static func format(_ price: Decimal, in locale: Locale) -> String {
        price.formatted(Decimal.FormatStyle.Currency(code: locale.currency?.identifier ?? "USD", locale: locale))
    }

    /// The product as JSON.
    public var jsonRepresentation: Data {
        var object: [String: Any] = [
            "id": id, "type": type.rawValue, "displayName": displayName, "description": description,
            "price": NSDecimalNumber(decimal: price).doubleValue, "displayPrice": displayPrice,
            "isFamilyShareable": isFamilyShareable, "locale": priceLocale.identifier,
        ]
        if let subscription {
            object["subscriptionGroupID"] = subscription.subscriptionGroupID
            object["subscriptionPeriod"] = subscription.subscriptionPeriod.iso8601
            object["subscriptionGroupLevel"] = subscription.groupLevel
        }
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }
}

extension Product: Equatable {}
extension Product: Hashable {}

extension Product: CustomDebugStringConvertible {
    public var debugDescription: String { String(decoding: jsonRepresentation, as: UTF8.self) }
}

extension Product {
    /// The products with these identifiers that the store has; unknown identifiers are left out.
    public static func products<Identifiers>(for identifiers: Identifiers) async throws -> [Product] where Identifiers: Collection, Identifiers.Element == String {
        try await StoreProviders.current.products(for: Array(identifiers))
    }
}

extension Product {
    /// The newest transaction for the product.
    public var latestTransaction: VerificationResult<Transaction>? {
        get async { await Transaction.latest(for: id) }
    }

    @available(*, deprecated, message: "Use the currentEntitlements property instead.")
    public var currentEntitlement: VerificationResult<Transaction>? {
        get async {
            for await entitlement in Transaction.currentEntitlements(for: id) { return entitlement }
            return nil
        }
    }

    /// The transactions that entitle the user to the product now.
    public var currentEntitlements: Transaction.Transactions { Transaction.currentEntitlements(for: id) }
}

extension Product: Sendable {}
extension Product.ProductType: Sendable {}

extension Product {
    /// Formats prices in the product's currency.
    public var priceFormatStyle: Decimal.FormatStyle.Currency {
        Decimal.FormatStyle.Currency(code: priceLocale.currency?.identifier ?? "USD", locale: priceLocale)
    }

    /// Formats a subscription period's unit, in the product's locale.
    public var subscriptionPeriodUnitFormatStyle: Product.SubscriptionPeriod.Unit.FormatStyle {
        Product.SubscriptionPeriod.Unit.FormatStyle(locale: priceLocale)
    }
}

// MARK: - Purchase options and results

extension Product {
    /// Something to apply to a purchase.
    public struct PurchaseOption: Equatable, Hashable, Sendable {
        /// What the option holds.
        enum Value: Hashable, Sendable {
            case string(String)
            case double(Double)
            case bool(Bool)
            case data(Data)
            case uuid(UUID)
            case storefrontChange(StorefrontChangeHandler)
        }

        /// A closure, compared by identity.
        struct StorefrontChangeHandler: Hashable, Sendable {
            let id = UUID()
            let shouldContinue: @Sendable (Storefront) -> Bool
            static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
            func hash(into hasher: inout Hasher) { hasher.combine(id) }
        }

        /// The option's name, which store providers read: `appAccountToken`, `quantity`,
        /// `simulatesAskToBuyInSandbox`, `promotionalOfferID`, `winBackOfferID`, `billingPlanType`,
        /// `onStorefrontChange` or a custom key.
        public let key: String
        let value: Value

        init(key: String, value: Value) {
            self.key = key
            self.value = value
        }

        /// The value of a text option.
        public var stringValue: String? { if case .string(let value) = value { value } else { nil } }
        /// The value of a number option (`quantity` too).
        public var doubleValue: Double? { if case .double(let value) = value { value } else { nil } }
        /// The value of a yes-or-no option.
        public var boolValue: Bool? { if case .bool(let value) = value { value } else { nil } }
        /// The value of a data option.
        public var dataValue: Data? { if case .data(let value) = value { value } else { nil } }
        /// The value of `appAccountToken`.
        public var uuidValue: UUID? { if case .uuid(let value) = value { value } else { nil } }
        /// The closure of `onStorefrontChange(shouldContinuePurchase:)`.
        public var shouldContinuePurchase: (@Sendable (Storefront) -> Bool)? {
            if case .storefrontChange(let handler) = value { handler.shouldContinue } else { nil }
        }

        public static func appAccountToken(_ token: UUID) -> Product.PurchaseOption { .init(key: "appAccountToken", value: .uuid(token)) }

        public static func billingPlanType(_ type: Product.SubscriptionInfo.BillingPlanType) -> Product.PurchaseOption {
            .init(key: "billingPlanType", value: .string(type.rawValue))
        }

        public static func seats(_ targetSeatQuantity: Int) -> Product.PurchaseOption {
            .init(key: "finalQuantity", value: .double(Double(targetSeatQuantity)))
        }

        public static func custom(key: String, value: String) -> Product.PurchaseOption { .init(key: key, value: .string(value)) }
        public static func custom(key: String, value: Double) -> Product.PurchaseOption { .init(key: key, value: .double(value)) }
        public static func custom(key: String, value: Bool) -> Product.PurchaseOption { .init(key: key, value: .bool(value)) }
        public static func custom(key: String, value: Data) -> Product.PurchaseOption { .init(key: key, value: .data(value)) }

        @preconcurrency public static func onStorefrontChange(shouldContinuePurchase: @escaping @Sendable (Storefront) -> Bool) -> Product.PurchaseOption {
            .init(key: "onStorefrontChange", value: .storefrontChange(StorefrontChangeHandler(shouldContinue: shouldContinuePurchase)))
        }

        @available(*, deprecated, message: "Sign promotional offers with JWS and use promotionalOffer(_:compactJWS:) instead")
        public static func promotionalOffer(offerID: String, keyID: String, nonce: UUID, signature: Data, timestamp: Int) -> Product.PurchaseOption {
            .init(key: "promotionalOfferID", value: .string(offerID))
        }

        @available(*, deprecated, message: "Sign promotional offers with JWS and use promotionalOffer(_:compactJWS:) instead")
        public static func promotionalOffer(offerID: String, signature: Product.SubscriptionOffer.Signature) -> Product.PurchaseOption {
            .init(key: "promotionalOfferID", value: .string(offerID))
        }

        public static func promotionalOffer(_ offerID: String, compactJWS: String) -> [Product.PurchaseOption] {
            [.init(key: "promotionalOfferID", value: .string(offerID)), .init(key: "promotionalOfferJWS", value: .string(compactJWS))]
        }

        public static func quantity(_ quantity: Int) -> Product.PurchaseOption { .init(key: "quantity", value: .double(Double(quantity))) }

        public static func simulatesAskToBuyInSandbox(_ simulateAskToBuy: Bool) -> Product.PurchaseOption {
            .init(key: "simulatesAskToBuyInSandbox", value: .bool(simulateAskToBuy))
        }

        public static func multiSeatInvitationSheetSuppressed(_ isSuppressed: Bool) -> Product.PurchaseOption {
            .init(key: "suppressInvitationSheet", value: .bool(isSuppressed))
        }

        public static func winBackOffer(_ offer: Product.SubscriptionOffer) -> Product.PurchaseOption {
            .init(key: "winBackOfferID", value: .string(offer.id ?? ""))
        }

        public static func introductoryOfferEligibility(compactJWS: String) -> Product.PurchaseOption {
            .init(key: "introOfferEligibilityParam", value: .string(compactJWS))
        }
    }
}

extension Product.PurchaseOption: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch value {
        case .string(let value): "\(key): \(value)"
        case .double(let value): "\(key): \(value)"
        case .bool(let value): "\(key): \(value)"
        case .data(let value): "\(key): \(value.count) bytes"
        case .uuid(let value): "\(key): \(value.uuidString)"
        case .storefrontChange: key
        }
    }
}

extension Set where Element == Product.PurchaseOption {
    func option(_ key: String) -> Product.PurchaseOption? { first { $0.key == key } }
    var quantity: Int { option("quantity")?.doubleValue.map { Int($0) } ?? 1 }
    var appAccountToken: UUID? { option("appAccountToken")?.uuidValue }
    var simulatesAskToBuy: Bool { option("simulatesAskToBuyInSandbox")?.boolValue ?? false }
    var offerID: (id: String, type: Transaction.OfferType)? {
        if let id = option("promotionalOfferID")?.stringValue { return (id, .promotional) }
        if let id = option("winBackOfferID")?.stringValue { return (id, .winBack) }
        return nil
    }
}

extension Product {
    /// How a purchase ended.
    public enum PurchaseResult: Sendable {
        case success(VerificationResult<Transaction>)
        case userCancelled
        case pending
    }

    /// Why a purchase couldn't be made.
    public enum PurchaseError: Error {
        case invalidQuantity
        case productUnavailable
        case purchaseNotAllowed
        case ineligibleForOffer
        case invalidOfferIdentifier
        case invalidOfferPrice
        case invalidOfferSignature
        case missingOfferParameters
        case paymentMethodBindingConfigurationRequired
        case multiSeatPurchaseDisabled
        case seatReductionNotAllowed
    }

    /// Buys the product through `StoreProviders.current`.
    @MainActor public func purchase(options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult {
        try await StoreProviders.current.purchase(self, options: options, confirmIn: nil)
    }

    /// Buys the product, confirming in `scene`.
    @MainActor public func purchase(confirmIn scene: some UIScene, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult {
        try await StoreProviders.current.purchase(self, options: options, confirmIn: StoreUI.topViewController(in: scene))
    }

    /// Buys the product, confirming over `viewController`.
    public func purchase(confirmIn viewController: UIViewController, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult {
        try await purchaseOnMain(viewController, options)
    }

    @MainActor private func purchaseOnMain(_ viewController: UIViewController, _ options: Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult {
        try await StoreProviders.current.purchase(self, options: options, confirmIn: viewController)
    }
}

extension Product.PurchaseError: Equatable {}
extension Product.PurchaseError: Hashable {}
extension Product.PurchaseError: Sendable {}

extension Product.PurchaseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidQuantity: "The quantity isn't valid."
        case .productUnavailable: "The product isn't available."
        case .purchaseNotAllowed: "Purchases aren't allowed."
        case .ineligibleForOffer: "The user isn't eligible for the offer."
        case .invalidOfferIdentifier: "The offer identifier isn't valid."
        case .invalidOfferPrice: "The offer price isn't valid."
        case .invalidOfferSignature: "The offer signature isn't valid."
        case .missingOfferParameters: "The offer lacks parameters."
        case .paymentMethodBindingConfigurationRequired: "A payment method binding needs configuring."
        case .multiSeatPurchaseDisabled: "Multi-seat purchases are turned off."
        case .seatReductionNotAllowed: "Seats can't be reduced."
        }
    }

    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { nil }
}

extension Product.ProductType {
    /// The kind's name, in English.
    public var localizedDescription: String {
        switch self {
        case .consumable: "Consumable"
        case .nonConsumable: "Non-Consumable"
        case .nonRenewable: "Non-Renewing Subscription"
        case .autoRenewable: "Auto-Renewable Subscription"
        case .subscriptionBundle: "Subscription Bundle"
        case .subscriptionSuite: "Subscription Suite"
        default: rawValue
        }
    }
}

// MARK: - Offers

extension Product {
    /// A discount on a subscription: an introductory, promotional or win-back offer.
    public struct SubscriptionOffer: Equatable, Hashable {
        /// Which kind of offer it is.
        public struct OfferType: RawRepresentable, Equatable, Hashable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let introductory = Product.SubscriptionOffer.OfferType(rawValue: "introductory")
            public static let promotional = Product.SubscriptionOffer.OfferType(rawValue: "promotional")
            public static let winBack = Product.SubscriptionOffer.OfferType(rawValue: "winBack")
            public typealias RawValue = String
        }

        /// How the user pays during the offer.
        public struct PaymentMode: RawRepresentable, Equatable, Hashable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let payAsYouGo = Product.SubscriptionOffer.PaymentMode(rawValue: "payAsYouGo")
            public static let payUpFront = Product.SubscriptionOffer.PaymentMode(rawValue: "payUpFront")
            public static let freeTrial = Product.SubscriptionOffer.PaymentMode(rawValue: "freeTrial")
            public typealias RawValue = String
        }

        public let id: String?
        public let type: Product.SubscriptionOffer.OfferType
        public let price: Decimal
        public let displayPrice: String
        public let period: Product.SubscriptionPeriod
        public let periodCount: Int
        public let paymentMode: Product.SubscriptionOffer.PaymentMode

        /// An offer, for store providers.
        public init(id: String?, type: Product.SubscriptionOffer.OfferType, price: Decimal, displayPrice: String,
                    period: Product.SubscriptionPeriod, periodCount: Int, paymentMode: Product.SubscriptionOffer.PaymentMode) {
            self.id = id
            self.type = type
            self.price = price
            self.displayPrice = displayPrice
            self.period = period
            self.periodCount = periodCount
            self.paymentMode = paymentMode
        }
    }
}

extension Product.SubscriptionOffer: Sendable {}
extension Product.SubscriptionOffer.OfferType: Sendable {}
extension Product.SubscriptionOffer.PaymentMode: Sendable {}

extension Product.SubscriptionOffer {
    /// The signature of a promotional offer, the older way.
    @available(*, deprecated, message: "Sign promotional offers with JWS and use PurchaseOption.promotionalOffer(_:compactJWS:) instead.")
    public struct Signature: Equatable, Hashable, Sendable {
        public var keyID: String
        public var nonce: UUID
        public var timestamp: Int
        public var signature: Data

        public init(keyID: String, nonce: UUID, timestamp: Int, signature: Data) {
            self.keyID = keyID
            self.nonce = nonce
            self.timestamp = timestamp
            self.signature = signature
        }
    }
}

extension Product.SubscriptionOffer.OfferType {
    public var localizedDescription: String {
        switch self {
        case .introductory: "Introductory offer"
        case .promotional: "Promotional offer"
        case .winBack: "Win-back offer"
        default: rawValue
        }
    }
}

extension Product.SubscriptionOffer.PaymentMode {
    public var localizedDescription: String {
        switch self {
        case .payAsYouGo: "Pay as you go"
        case .payUpFront: "Pay up front"
        case .freeTrial: "Free trial"
        default: rawValue
        }
    }
}

/// Finds the view controller to present over in a scene.
@MainActor enum StoreUI {
    static func topViewController(in scene: UIScene?) -> UIViewController? {
        let windowScene = (scene as? UIWindowScene)
        let window = windowScene?.keyWindow ?? windowScene?.windows.first ?? UIApplication.shared.keyWindow
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
