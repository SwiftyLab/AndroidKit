import CryptoKit
import Foundation
import UIKit
import UIKitPlatform
import _CryptoExtras

/// StoreKit on Google Play Billing, through AndroidKit's Billing bridge. It's the default when the app's Gradle
/// dependencies have `com.android.billingclient:billing`; without them it has no products and can't take payments,
/// as `UnavailableStoreProvider`.
///
/// Products are the Play Console's: one-time products become non-consumables unless the Info.plist's
/// `PlayBillingConsumables` array lists them, and subscriptions become auto-renewable ones, with their base plan's
/// price and period, in a group named after the subscription. Transactions are the purchases Play has for the
/// user. They're verified when the Info.plist's `PlayBillingPublicKey` (the app's base64 licensing key from the
/// Play Console) checks Play's signature, and unverified otherwise. Finishing a transaction consumes a consumable
/// and acknowledges anything else, as Play needs within three days.
public final class PlayBillingStoreProvider: StoreProvider, @unchecked Sendable {
    private let libraries: @Sendable () -> (any PlayLibraryService)?
    private let consumables: Set<String>
    private let publicKey: _RSA.Signing.PublicKey?
    private let lock = NSLock()
    /// The products last fetched, as Play described them, by ID.
    private var fetched: [String: [String: PlayJSON]] = [:]
    /// Each transaction's purchase, by transaction ID, for finishing it.
    private var purchases: [UInt64: (token: String, consumable: Bool)] = [:]
    private var observing = false
    /// Whether Play last said billing is unavailable (no Play Store account that can pay, say).
    private var refused = false

    public convenience init() {
        self.init(libraries: { PlayLibraries.current }, infoDictionary: Bundle.main.infoDictionary ?? [:])
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?, infoDictionary: [String: Any]) {
        self.libraries = libraries
        consumables = Set(infoDictionary["PlayBillingConsumables"] as? [String] ?? [])
        publicKey = (infoDictionary["PlayBillingPublicKey"] as? String)
            .flatMap { Data(base64Encoded: $0.filter { !$0.isWhitespace }) }
            .flatMap { try? _RSA.Signing.PublicKey(derRepresentation: $0) }
    }

    private var billing: (any PlayLibraryService)? {
        guard let service = libraries(), service.isAvailable("Billing") else { return nil }
        let start = lock.withLock { () -> Bool in
            defer { observing = true }
            return !observing
        }
        if start {
            service.observe("Billing") { [weak self] event in
                guard let self, event["type"]?.string == "purchases" else { return }
                for purchase in event["purchases"]?.array ?? [] {
                    if let result = self.transaction(from: purchase) { StoreProviders.post(result) }
                }
            }
        }
        return service
    }

    /// Whether the Billing library is in the app and Play hasn't said billing is unavailable to this user.
    public var canMakePayments: Bool { billing != nil && !lock.withLock { refused } }

    public func products(for identifiers: [String]) async throws -> [Product] {
        guard !identifiers.isEmpty else { return [] }
        guard let service = billing else {
            Platforms.current?.log(.info, "StoreKit: Google Play Billing isn't in the app; add com.android.billingclient:billing to its Gradle dependencies")
            return []
        }
        let answer = try checked(await service.call("Billing", "products", arguments: ["ids": .array(identifiers.map { .string($0) })]))
        let found = (answer["products"]?.array ?? []).compactMap(\.object)
        lock.withLock { for item in found { if let id = item["id"]?.string { fetched[id] = item } } }
        let products = found.compactMap { Self.product(from: $0, consumables: consumables) }
        return identifiers.compactMap { id in products.first { $0.id == id } }
    }

    @MainActor public func purchase(_ product: Product, options: Set<Product.PurchaseOption>, confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult {
        guard let service = billing else { throw StoreKitError.unsupported }
        if lock.withLock({ fetched[product.id] }) == nil { _ = try await products(for: [product.id]) }
        guard let details = lock.withLock({ fetched[product.id] }) else { throw Product.PurchaseError.productUnavailable }
        var arguments: [String: PlayJSON] = ["id": .string(product.id)]
        if let token = options.appAccountToken { arguments["accountId"] = .string(token.uuidString.lowercased()) }
        if details["type"]?.string == "subs" {
            let offers = (details["offers"]?.array ?? []).compactMap(\.object)
            let chosen: [String: PlayJSON]?
            if let wanted = options.offerID?.id {
                chosen = offers.first { $0["offerId"]?.string == wanted }
                guard chosen != nil else { throw Product.PurchaseError.invalidOfferIdentifier }
            } else {
                chosen = offers.first { $0["offerId"] == nil } ?? offers.first
            }
            if let token = chosen?["offerToken"]?.string { arguments["offerToken"] = .string(token) }
        }
        let outcome = await service.call("Billing", "purchase", arguments: arguments)
        record(outcome)
        switch outcome {
        case .cancelled:
            return .userCancelled
        case .succeeded(let answer):
            let bought = (answer["purchases"]?.array ?? []).first { $0["products"]?.array?.contains(.string(product.id)) == true }
            guard let bought, let result = transaction(from: bought) else { return .pending }
            return bought["state"]?.int == Self.pendingState ? .pending : .success(result)
        case .failed(let code, let message):
            if code == 1 { return .userCancelled }
            throw Self.error(code: code, message: message)
        case .unavailable:
            throw StoreKitError.unsupported
        }
    }

    public func transactions() async -> [VerificationResult<Transaction>] {
        await current().filter { $0.purchase["state"]?.int == Self.purchasedState }.map(\.result)
    }

    public func unfinishedTransactions() async -> [VerificationResult<Transaction>] {
        await current().filter { $0.purchase["state"]?.int == Self.purchasedState && $0.purchase["acknowledged"]?.bool != true }
            .map(\.result)
    }

    public func finish(_ transaction: Transaction) async {
        guard let service = billing, let purchase = lock.withLock({ purchases[transaction.id] }) else { return }
        let outcome = await service.call("Billing", purchase.consumable ? "consume" : "acknowledge",
                                         arguments: ["purchaseToken": .string(purchase.token)])
        if case .failed(let code, let message) = outcome {
            Platforms.current?.log(.info, "StoreKit: Play couldn't finish transaction \(transaction.id) (\(code)): \(message)")
        }
    }

    public func sync() async throws {
        guard let service = billing else { throw StoreKitError.unsupported }
        _ = try checked(await service.call("Billing", "purchases"))
    }

    public func storefront() async -> Storefront? {
        guard let service = billing, let answer = try? checked(await service.call("Billing", "country")),
              let code = answer["countryCode"]?.string, !code.isEmpty else { return Storefront.device }
        return Storefront(countryCode: code)
    }

    // MARK: Purchases

    private func current() async -> [(purchase: PlayJSON, result: VerificationResult<Transaction>)] {
        guard let service = billing, let answer = try? checked(await service.call("Billing", "purchases")) else { return [] }
        return (answer["purchases"]?.array ?? []).compactMap { purchase in transaction(from: purchase).map { (purchase, $0) } }
            .sorted { $0.result.unsafePayloadValue.purchaseDate > $1.result.unsafePayloadValue.purchaseDate }
    }

    /// A Play purchase as a transaction, verified with the app's key; remembers how to finish it.
    func transaction(from purchase: PlayJSON) -> VerificationResult<Transaction>? {
        guard let token = purchase["purchaseToken"]?.string, let productID = purchase["products"]?.array?.first?.string else { return nil }
        let id = Self.transactionID(for: token)
        let subscription = purchase["type"]?.string == "subs" || lock.withLock({ fetched[productID]?["type"]?.string }) == "subs"
            || purchase["autoRenewing"]?.bool == true
        let type: Product.ProductType = subscription ? .autoRenewable : consumables.contains(productID) ? .consumable : .nonConsumable
        lock.withLock { purchases[id] = (token, type == .consumable) }
        let details = lock.withLock { fetched[productID] }
        let price = details.flatMap { Self.price(of: $0) }
        let date = Date(timeIntervalSince1970: (purchase["purchaseTime"]?.number ?? 0) / 1000)
        let transaction = Transaction(
            id: id, productID: productID, productType: type, purchaseDate: date,
            purchasedQuantity: purchase["quantity"]?.int ?? 1, subscriptionGroupID: subscription ? productID : nil,
            webOrderLineItemID: purchase["orderId"]?.string,
            appAccountToken: purchase["accountId"]?.string.flatMap(UUID.init(uuidString:)),
            storefront: Storefront.device ?? Storefront(countryCode: "USA"),
            price: price.map { $0.amount * Decimal(purchase["quantity"]?.int ?? 1) }, currency: price?.currency,
            appTransactionID: Bundle.main.bundleIdentifier ?? "")
        return verify(transaction, json: purchase["originalJson"]?.string, signature: purchase["signature"]?.string)
    }

    func verify(_ transaction: Transaction, json: String?, signature: String?) -> VerificationResult<Transaction> {
        guard let publicKey else { return .unverified(transaction, .invalidCertificateChain) }
        guard let json, let signature, let bytes = Data(base64Encoded: signature) else {
            return .unverified(transaction, .missingRequiredProperties)
        }
        let valid = publicKey.isValidSignature(_RSA.Signing.RSASignature(rawRepresentation: bytes),
                                               for: Insecure.SHA1.hash(data: Data(json.utf8)), padding: .insecurePKCS1v1_5)
        return valid ? .verified(transaction) : .unverified(transaction, .invalidSignature)
    }

    // MARK: Play's JSON

    static let purchasedState = 1
    static let pendingState = 2

    /// A 64-bit FNV-1a hash of the purchase token: the same transaction ID on every launch.
    static func transactionID(for token: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in token.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return hash >> 1
    }

    static func product(from item: [String: PlayJSON], consumables: Set<String>) -> Product? {
        guard let id = item["id"]?.string, let price = price(of: item) else { return nil }
        let locale = locale(for: price.currency)
        let name = item["name"]?.string ?? id
        let description = item["description"]?.string ?? ""
        guard item["type"]?.string == "subs" else {
            return Product(id: id, type: consumables.contains(id) ? .consumable : .nonConsumable, displayName: name,
                           description: description, price: price.amount, displayPrice: price.formatted, priceLocale: locale)
        }
        let offers = (item["offers"]?.array ?? []).compactMap(\.object)
        guard let base = offers.first(where: { $0["offerId"] == nil }) ?? offers.first,
              let recurring = base["phases"]?.array?.last,
              let period = recurring["period"]?.string.flatMap({ try? Product.SubscriptionPeriod(iso8601: $0) }) else { return nil }
        let discounts = offers.filter { $0["offerId"] != nil }.compactMap { offer(from: $0, locale: locale) }
        let info = Product.SubscriptionInfo(subscriptionGroupID: id, subscriptionPeriod: period, groupDisplayName: name,
                                            introductoryOffer: discounts.first.map { intro($0) },
                                            promotionalOffers: Array(discounts.dropFirst()))
        return Product(id: id, type: .autoRenewable, displayName: name, description: description, price: price.amount,
                       displayPrice: price.formatted, subscription: info, priceLocale: locale)
    }

    /// The first phase of a developer offer: a free trial, a price paid up front, or a lower price for some periods.
    static func offer(from offer: [String: PlayJSON], locale: Locale) -> Product.SubscriptionOffer? {
        guard let first = offer["phases"]?.array?.first?.object, let price = price(of: first),
              let period = first["period"]?.string.flatMap({ try? Product.SubscriptionPeriod(iso8601: $0) }) else { return nil }
        let mode: Product.SubscriptionOffer.PaymentMode = price.amount == 0 ? .freeTrial
            : first["recurrence"]?.int == 3 ? .payUpFront : .payAsYouGo
        return Product.SubscriptionOffer(id: offer["offerId"]?.string, type: .promotional, price: price.amount,
                                         displayPrice: price.formatted, period: period,
                                         periodCount: max(1, first["cycles"]?.int ?? 1), paymentMode: mode)
    }

    private static func intro(_ offer: Product.SubscriptionOffer) -> Product.SubscriptionOffer {
        Product.SubscriptionOffer(id: offer.id, type: .introductory, price: offer.price, displayPrice: offer.displayPrice,
                                  period: offer.period, periodCount: offer.periodCount, paymentMode: offer.paymentMode)
    }

    /// A product's one-time price, or a subscription's base plan's recurring price, from Play's micros.
    static func price(of item: [String: PlayJSON]) -> (amount: Decimal, currency: Locale.Currency, formatted: String)? {
        var object: PlayJSON? = item["price"] ?? .object(item)
        if item["price"] == nil, item["micros"] == nil {
            let offers = item["offers"]?.array ?? []
            object = (offers.first { $0["offerId"] == nil } ?? offers.first)?["phases"]?.array?.last
        }
        guard let micros = object?["micros"]?.number, let code = object?["currency"]?.string else { return nil }
        let amount = Decimal(Int64(micros)) / 1_000_000
        return (amount, Locale.Currency(code), object?["formatted"]?.string ?? "")
    }

    /// The device's locale, with the price's currency.
    static func locale(for currency: Locale.Currency) -> Locale {
        var components = Locale.Components(locale: .current)
        components.currency = currency
        return Locale(components: components)
    }

    /// The answer of a successful call; notes whether Play said billing is unavailable.
    private func checked(_ outcome: PlayLibraryOutcome) throws -> [String: PlayJSON] {
        record(outcome)
        return try Self.answer(outcome)
    }

    private func record(_ outcome: PlayLibraryOutcome) {
        switch outcome {
        case .succeeded: lock.withLock { refused = false }
        case .failed(let code, _) where code == Self.billingUnavailable: lock.withLock { refused = true }
        default: break
        }
    }

    /// Play Billing's `BILLING_UNAVAILABLE`.
    static let billingUnavailable = 3

    static func answer(_ outcome: PlayLibraryOutcome) throws -> [String: PlayJSON] {
        switch outcome {
        case .succeeded(let answer): return answer
        case .cancelled: throw StoreKitError.userCancelled
        case .failed(let code, let message): throw error(code: code, message: message)
        case .unavailable: throw StoreKitError.unsupported
        }
    }

    /// Play Billing's response codes as StoreKit's errors.
    static func error(code: Int, message: String) -> any Error {
        switch code {
        case -1, 2, 12: return StoreKitError.networkError(URLError(.notConnectedToInternet))
        case 1: return StoreKitError.userCancelled
        case 3, -2: return StoreKitError.unsupported
        case 4: return Product.PurchaseError.productUnavailable
        case 7, 8: return Product.PurchaseError.purchaseNotAllowed
        default:
            return StoreKitError.systemError(NSError(domain: "com.android.billingclient", code: code,
                                                     userInfo: [NSLocalizedDescriptionKey: message]))
        }
    }
}
