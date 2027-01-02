import CryptoKit
import Foundation
import UIKit

/// A store in the app itself, for tests, demos and development, as Xcode's StoreKit testing is on iOS: it sells
/// from a catalog (products made in code, or read from a StoreKit configuration file, Xcode's `.storekit` JSON),
/// takes every purchase without charging, and signs its transactions, renewal info and app transaction with a P-256
/// key of its own (`verificationKey` checks them). It can keep its transactions in a file, and has controls for
/// what a real store does on its own: approving Ask to Buy purchases, refunds, renewals and expiry.
///
/// Never ship it as the store of a release build: purchases cost nothing.
public final class LocalStoreProvider: StoreProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var catalog: [String: Product]
    private var state: StoredState
    private var signedCache: [UInt64: VerificationResult<Transaction>] = [:]
    private let storageURL: URL?
    private let key: P256.Signing.PrivateKey
    private var storefrontValue: Storefront

    /// Whether purchases are allowed (`AppStore.canMakePayments`).
    public var canMakePayments: Bool {
        get { lock.withLock { allowsPayments } }
        set { lock.withLock { allowsPayments = newValue } }
    }
    private var allowsPayments = true

    /// Whether a purchase first asks the user to confirm in an alert; when false, or with nothing on screen to present
    /// from, purchases go through at once.
    public var confirmsPurchases: Bool {
        get { lock.withLock { confirms } }
        set { lock.withLock { confirms = newValue } }
    }
    private var confirms = true

    /// Whether purchases wait for approval, as Ask to Buy does: they end `.pending` until
    /// `approvePendingPurchases()` or `declinePendingPurchases()`.
    public var asksToBuy: Bool {
        get { lock.withLock { askToBuy } }
        set { lock.withLock { askToBuy = newValue } }
    }
    private var askToBuy = false

    /// The error the next purchase throws, then cleared; for trying an app's error handling.
    public var nextPurchaseError: (any Error)? {
        get { lock.withLock { purchaseError } }
        set { lock.withLock { purchaseError = newValue } }
    }
    private var purchaseError: (any Error)?

    /// The environment transactions say they come from.
    public let environment: AppStore.Environment

    /// The key the store's signatures check against.
    public var verificationKey: P256.Signing.PublicKey { key.publicKey }

    /// The products the store sells.
    public var products: [Product] { lock.withLock { catalog.values.sorted { $0.id < $1.id } } }

    /// A store selling `products` in `storefront` (the device's region by default). With `storageURL`, it keeps
    /// its transactions (and signing key) in that file, so they last across launches.
    public init(products: [Product], storefront: Storefront? = nil, storageURL: URL? = nil,
                environment: AppStore.Environment = .xcode) {
        catalog = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        storefrontValue = storefront ?? Storefront.device ?? Storefront(countryCode: "USA")
        self.storageURL = storageURL
        self.environment = environment
        let loaded = storageURL.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(StoredState.self, from: $0) }
        let state = loaded ?? StoredState()
        if let raw = state.signingKey, let restored = try? P256.Signing.PrivateKey(rawRepresentation: raw) {
            key = restored
        } else {
            key = P256.Signing.PrivateKey()
        }
        self.state = state
        self.state.signingKey = key.rawRepresentation
    }

    /// A store selling what a StoreKit configuration file lists (Xcode's `.storekit` JSON): its consumables,
    /// non-consumables, non-renewing subscriptions and subscription groups with their introductory, promotional
    /// and win-back offers, in the file's storefront and in the device's language where the file has it.
    public convenience init(configurationURL: URL, storageURL: URL? = nil) throws {
        try self.init(configurationData: Data(contentsOf: configurationURL), storageURL: storageURL)
    }

    /// A store selling what StoreKit configuration JSON lists.
    public convenience init(configurationData: Data, storageURL: URL? = nil) throws {
        let configuration = try StoreConfiguration(data: configurationData)
        self.init(products: configuration.products, storefront: configuration.storefront, storageURL: storageURL)
    }

    // MARK: Store provider

    public func products(for identifiers: [String]) async throws -> [Product] {
        lock.withLock { identifiers.compactMap { catalog[$0] } }
    }

    @MainActor public func purchase(_ product: Product, options: Set<Product.PurchaseOption>, confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult {
        let (allowed, error, confirm, askToBuy) = lock.withLock {
            defer { purchaseError = nil }
            return (allowsPayments, purchaseError, confirms, self.askToBuy || options.simulatesAskToBuy)
        }
        if let error { throw error }
        guard allowed else { throw Product.PurchaseError.purchaseNotAllowed }
        guard lock.withLock({ catalog[product.id] }) != nil else { throw Product.PurchaseError.productUnavailable }
        let quantity = options.quantity
        guard quantity >= 1, quantity == 1 || product.type == .consumable else { throw Product.PurchaseError.invalidQuantity }
        let offer = try offer(for: product, options: options)
        if confirm, let presenter = viewController ?? StoreUI.topViewController(in: nil), presenter.view.window != nil {
            guard await Self.confirm(product, over: presenter) else { return .userCancelled }
        }
        let request = PendingPurchase(productID: product.id, quantity: quantity, appAccountToken: options.appAccountToken,
                                      offerID: offer?.id, offerType: offer?.type.rawValue)
        if askToBuy {
            lock.withLock { state.pending.append(request) }
            save()
            return .pending
        }
        return .success(complete(request, at: Date()))
    }

    public func transactions() async -> [VerificationResult<Transaction>] {
        lock.withLock {
            state.records.filter { !($0.isConsumable && state.finished.contains($0.id)) }
                .sorted { $0.purchaseDate > $1.purchaseDate }.map(signedLocked)
        }
    }

    public func unfinishedTransactions() async -> [VerificationResult<Transaction>] {
        lock.withLock { state.records.filter { !state.finished.contains($0.id) }.sorted { $0.purchaseDate > $1.purchaseDate }.map(signedLocked) }
    }

    public func finish(_ transaction: Transaction) async {
        lock.withLock { _ = state.finished.insert(transaction.id) }
        save()
    }

    public func storefront() async -> Storefront? { lock.withLock { storefrontValue } }

    public func subscriptionStatuses(subscriptionGroupID: String) async throws -> [Product.SubscriptionInfo.Status] {
        let now = Date()
        return lock.withLock {
            let unsigned = StoreDefaults.statuses(in: state.records.map(signedLocked), subscriptionGroupID: subscriptionGroupID, now: now)
            return unsigned.map { status in
                var info = status.renewalInfo.unsafePayloadValue
                let original = info.originalTransactionID
                let renews = state.autoRenewOff.contains(original) ? false : status.state == .subscribed
                info = Product.SubscriptionInfo.RenewalInfo(
                    originalTransactionID: original, currentProductID: info.currentProductID, willAutoRenew: renews,
                    expirationReason: status.state == .expired ? .autoRenewDisabled : nil, environment: environment,
                    recentSubscriptionStartDate: info.recentSubscriptionStartDate, renewalDate: info.renewalDate,
                    renewalPrice: info.renewalPrice, currency: info.currency, appAccountToken: info.appAccountToken,
                    appTransactionID: info.appTransactionID, signedDate: now,
                    deviceVerification: Self.deviceVerification(for: StoreDefaults.deviceVerificationID, nonce: info.deviceVerificationNonce),
                    deviceVerificationNonce: info.deviceVerificationNonce)
                let renewal = VerificationResult<Product.SubscriptionInfo.RenewalInfo>.signing(info, payload: info.payloadJSON(), with: key) {
                    $0.signed($1)
                }
                return Product.SubscriptionInfo.Status(state: status.state, transaction: status.transaction, renewalInfo: renewal)
            }
        }
    }

    public func appTransaction(refresh: Bool) async throws -> VerificationResult<AppTransaction> {
        let app = AppTransaction.fromBundle(environment: environment)
        return .signing(app, payload: app.payloadJSON(), with: key) { $0.signed($1) }
    }

    @MainActor public func beginRefundRequest(for transactionID: UInt64, in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus {
        let found = lock.withLock { state.records.first { $0.id == transactionID } }
        guard let found else { throw Transaction.RefundRequestError.ineligible }
        guard found.revocationDate == nil else { throw Transaction.RefundRequestError.duplicateRequest }
        refund(transactionID: transactionID)
        return .success
    }

    // MARK: Controls

    /// The purchases waiting for approval.
    public var pendingProductIDs: [String] { lock.withLock { state.pending.map(\.productID) } }

    /// Approves the purchases waiting for Ask to Buy; their transactions go to `Transaction.updates`.
    public func approvePendingPurchases() {
        let pending = lock.withLock { () -> [PendingPurchase] in
            defer { state.pending.removeAll() }
            return state.pending
        }
        for request in pending { StoreProviders.post(complete(request, at: Date())) }
    }

    /// Turns down the purchases waiting for Ask to Buy; nothing is bought.
    public func declinePendingPurchases() {
        lock.withLock { state.pending.removeAll() }
        save()
    }

    /// Refunds a transaction: it's revoked now, and goes to `Transaction.updates`.
    public func refund(transactionID: UInt64, reason: Transaction.RevocationReason = .other) {
        let updated: VerificationResult<Transaction>? = lock.withLock {
            guard let index = state.records.firstIndex(where: { $0.id == transactionID }) else { return nil }
            state.records[index].revocationDate = Date()
            state.records[index].revocationReason = reason.rawValue
            signedCache[transactionID] = nil
            return signedLocked(state.records[index])
        }
        save()
        if let updated { StoreProviders.post(updated) }
    }

    /// Turns automatic renewal of a product's subscription on or off.
    public func setAutoRenew(_ willAutoRenew: Bool, productID: String) {
        lock.withLock {
            for record in state.records where record.productID == productID {
                if willAutoRenew { state.autoRenewOff.remove(record.originalID) } else { state.autoRenewOff.insert(record.originalID) }
            }
        }
        save()
    }

    /// Ends a product's subscription now, without renewing it.
    public func expireSubscription(productID: String) {
        let updated: VerificationResult<Transaction>? = lock.withLock {
            guard let index = state.records.indices.filter({ state.records[$0].productID == productID })
                .max(by: { state.records[$0].purchaseDate < state.records[$1].purchaseDate }) else { return nil }
            state.records[index].expirationDate = Date()
            state.autoRenewOff.insert(state.records[index].originalID)
            signedCache[state.records[index].id] = nil
            return signedLocked(state.records[index])
        }
        save()
        if let updated { StoreProviders.post(updated) }
    }

    /// Renews the auto-renewing subscriptions that have run out by `date`, a period at a time, as the store does when
    /// they come due; each renewal goes to `Transaction.updates`. Returns the renewals.
    @discardableResult
    public func renewSubscriptions(asOf date: Date = Date()) -> [VerificationResult<Transaction>] {
        var renewals: [VerificationResult<Transaction>] = []
        lock.withLock {
            var latest: [UInt64: StoredTransaction] = [:]
            for record in state.records where record.expirationDate != nil {
                if let current = latest[record.originalID], current.purchaseDate >= record.purchaseDate { continue }
                latest[record.originalID] = record
            }
            for var record in latest.values where record.revocationDate == nil && !record.isUpgraded && !state.autoRenewOff.contains(record.originalID) {
                guard let product = catalog[record.productID], product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod else { continue }
                while let expiration = record.expirationDate, expiration <= date {
                    let renewal = StoredTransaction(id: nextIDLocked(), originalID: record.originalID, productID: record.productID,
                                                    purchaseDate: expiration, expirationDate: period.dateRange(referenceDate: expiration).upperBound,
                                                    quantity: 1, reason: Transaction.Reason.renewal.rawValue, appAccountToken: record.appAccountToken,
                                                    isConsumable: false)
                    state.records.append(renewal)
                    renewals.append(signedLocked(renewal))
                    record = renewal
                }
            }
        }
        save()
        for renewal in renewals { StoreProviders.post(renewal) }
        return renewals
    }

    /// Removes every transaction, finished mark and pending purchase.
    public func clearTransactions() {
        lock.withLock {
            let signingKey = state.signingKey
            state = StoredState()
            state.signingKey = signingKey
            signedCache.removeAll()
        }
        save()
    }

    /// Changes the storefront; the change goes to `Storefront.updates`.
    public func setStorefront(_ storefront: Storefront) {
        lock.withLock { storefrontValue = storefront }
        StoreProviders.post(storefront: storefront)
    }

    // MARK: Inner workings

    private func offer(for product: Product, options: Set<Product.PurchaseOption>) throws -> Product.SubscriptionOffer? {
        guard let subscription = product.subscription else {
            if options.offerID != nil { throw Product.PurchaseError.invalidOfferIdentifier }
            return nil
        }
        if let requested = options.offerID {
            let (id, type) = requested
            let offers = type == .winBack ? subscription.winBackOffers : subscription.promotionalOffers
            guard let offer = offers.first(where: { $0.id == id }) else { throw Product.PurchaseError.invalidOfferIdentifier }
            return offer
        }
        let hasHistory = lock.withLock { state.records.contains { catalog[$0.productID]?.subscription?.subscriptionGroupID == subscription.subscriptionGroupID } }
        return hasHistory ? nil : subscription.introductoryOffer
    }

    /// Makes the transaction for a purchase; a new subscription in a group with one running upgrades it.
    private func complete(_ request: PendingPurchase, at date: Date) -> VerificationResult<Transaction> {
        let result: VerificationResult<Transaction> = lock.withLock {
            let product = catalog[request.productID]
            if product?.type == .nonConsumable, let owned = state.records.first(where: { $0.productID == request.productID && $0.revocationDate == nil }) {
                return signedLocked(owned)
            }
            let id = nextIDLocked()
            var originalID = id
            var expiration: Date?
            if let subscription = product?.subscription {
                if let running = state.records.indices.first(where: { index in
                    let record = state.records[index]
                    return catalog[record.productID]?.subscription?.subscriptionGroupID == subscription.subscriptionGroupID
                        && record.revocationDate == nil && !record.isUpgraded && (record.expirationDate ?? .distantFuture) > date
                }) {
                    originalID = state.records[running].originalID
                    state.records[running].isUpgraded = true
                    signedCache[state.records[running].id] = nil
                }
                let offer = request.offerID.flatMap { offerID in
                    (subscription.promotionalOffers + subscription.winBackOffers).first { $0.id == offerID }
                } ?? (request.offerType == nil ? nil : subscription.introductoryOffer)
                if let offer, offer.paymentMode != .payAsYouGo {
                    expiration = Calendar(identifier: .gregorian).date(byAdding: offer.period.unit.calendarComponent,
                                                                      value: offer.period.value * max(offer.periodCount, 1), to: date)
                } else {
                    expiration = subscription.subscriptionPeriod.dateRange(referenceDate: date).upperBound
                }
            }
            let record = StoredTransaction(id: id, originalID: originalID, productID: request.productID, purchaseDate: date,
                                           expirationDate: expiration, quantity: request.quantity, reason: Transaction.Reason.purchase.rawValue,
                                           appAccountToken: request.appAccountToken, isConsumable: product?.type == .consumable,
                                           offerID: request.offerID, offerType: request.offerType)
            state.records.append(record)
            return signedLocked(record)
        }
        save()
        return result
    }

    private func nextIDLocked() -> UInt64 {
        state.lastID += 1
        return state.lastID
    }

    /// The signed transaction for a record, made once per change so it compares equal each time it's read.
    private func signedLocked(_ record: StoredTransaction) -> VerificationResult<Transaction> {
        if let cached = signedCache[record.id] { return cached }
        let product = catalog[record.productID]
        let nonce = UUID()
        var offer: Transaction.Offer?
        if let type = record.offerType {
            let offerType: Transaction.OfferType = switch type {
            case Product.SubscriptionOffer.OfferType.promotional.rawValue: .promotional
            case Product.SubscriptionOffer.OfferType.winBack.rawValue: .winBack
            default: .introductory
            }
            let source = (product?.subscription?.introductoryOffer).map { [$0] } ?? []
            let matched = (source + (product?.subscription?.promotionalOffers ?? []) + (product?.subscription?.winBackOffers ?? []))
                .first { $0.id == record.offerID && $0.type.rawValue == type }
            let mode: Transaction.Offer.PaymentMode? = switch matched?.paymentMode {
            case .freeTrial?: .freeTrial
            case .payUpFront?: .payUpFront
            case .payAsYouGo?: .payAsYouGo
            default: nil
            }
            offer = Transaction.Offer(id: record.offerID, type: offerType, paymentMode: mode, period: matched?.period)
        }
        let original = state.records.first { $0.id == record.originalID }
        let transaction = Transaction(
            id: record.id, originalID: record.originalID, productID: record.productID, productType: product?.type ?? .consumable,
            purchaseDate: record.purchaseDate, originalPurchaseDate: original?.purchaseDate ?? record.purchaseDate,
            expirationDate: record.expirationDate, purchasedQuantity: record.quantity,
            subscriptionGroupID: product?.subscription?.subscriptionGroupID,
            webOrderLineItemID: product?.subscription == nil ? nil : String(record.id), isUpgraded: record.isUpgraded, offer: offer,
            revocationDate: record.revocationDate, revocationReason: record.revocationReason.map(Transaction.RevocationReason.init(rawValue:)),
            revocationType: record.revocationDate == nil ? nil : .fullRefund, revocationPercentage: record.revocationDate == nil ? nil : 1,
            appAccountToken: record.appAccountToken, environment: environment, reason: Transaction.Reason(rawValue: record.reason),
            storefront: storefrontValue, price: product.map { $0.price * Decimal(record.quantity) },
            currency: product?.priceLocale.currency, signedDate: Date(),
            deviceVerification: Self.deviceVerification(for: StoreDefaults.deviceVerificationID, nonce: nonce),
            deviceVerificationNonce: nonce, appTransactionID: StoreDefaults.deviceVerificationID.uuidString)
        let result = VerificationResult<Transaction>.signing(transaction, payload: transaction.payloadJSON(), with: key) { $0.signed($1) }
        signedCache[record.id] = result
        return result
    }

    /// SHA-384 of the nonce and the device's identifier, as the store's device verification is.
    static func deviceVerification(for deviceID: UUID, nonce: UUID) -> Data {
        Data(SHA384.hash(data: Data((nonce.uuidString.lowercased() + deviceID.uuidString.lowercased()).utf8)))
    }

    private func save() {
        guard let storageURL else { return }
        let data = lock.withLock { try? JSONEncoder().encode(state) }
        if let data {
            try? FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: storageURL, options: .atomic)
        }
    }

    @MainActor private static func confirm(_ product: Product, over presenter: UIViewController) async -> Bool {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: "Confirm Purchase",
                                          message: "Buy \(product.displayName) for \(product.displayPrice)?\n(Local store: you won't be charged.)",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in continuation.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "Buy", style: .default) { _ in continuation.resume(returning: true) })
            presenter.present(alert, animated: true)
        }
    }
}

/// What a local store keeps.
struct StoredState: Codable {
    var records: [StoredTransaction] = []
    var finished: Set<UInt64> = []
    var pending: [PendingPurchase] = []
    var autoRenewOff: Set<UInt64> = []
    var lastID: UInt64 = 1_000_000
    var signingKey: Data?
}

struct StoredTransaction: Codable {
    var id: UInt64
    var originalID: UInt64
    var productID: String
    var purchaseDate: Date
    var expirationDate: Date?
    var quantity: Int
    var reason: String
    var appAccountToken: UUID?
    var isConsumable: Bool
    var offerID: String?
    var offerType: String?
    var isUpgraded = false
    var revocationDate: Date?
    var revocationReason: Int?
}

struct PendingPurchase: Codable {
    var productID: String
    var quantity: Int
    var appAccountToken: UUID?
    var offerID: String?
    var offerType: String?
}

// MARK: - StoreKit configuration files

/// Reads Xcode's StoreKit configuration JSON.
struct StoreConfiguration {
    var products: [Product] = []
    var storefront: Storefront?

    init(data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw StoreKitError.unknown }
        let settings = root["settings"] as? [String: Any] ?? [:]
        if let code = settings["_storefront"] as? String { storefront = Storefront(countryCode: code) }
        let region = storefront.flatMap { Storefront.alpha2(for: $0.countryCode) } ?? Locale.current.region?.identifier ?? "US"
        let language = (settings["_locale"] as? String).map { Locale(identifier: $0).language.languageCode?.identifier ?? "en" }
            ?? Locale.current.language.languageCode?.identifier ?? "en"
        let locale = Locale(identifier: "\(language)_\(region)")

        for item in (root["products"] as? [[String: Any]] ?? []) + (root["nonRenewingSubscriptions"] as? [[String: Any]] ?? []) {
            let type: Product.ProductType = switch item["type"] as? String {
            case "Consumable": .consumable
            case "NonRenewingSubscription": .nonRenewable
            default: .nonConsumable
            }
            if let product = Self.product(item, type: type, subscription: nil, locale: locale) { products.append(product) }
        }
        for group in root["subscriptionGroups"] as? [[String: Any]] ?? [] {
            let groupID = group["id"] as? String ?? group["name"] as? String ?? ""
            let groupName = Self.localization(group["localizations"], language: language)?["displayName"] as? String ?? group["name"] as? String ?? ""
            for item in group["subscriptions"] as? [[String: Any]] ?? [] {
                guard let period = (item["recurringSubscriptionPeriod"] as? String).flatMap({ try? Product.SubscriptionPeriod(iso8601: $0) }) else { continue }
                let intro = (item["introductoryOffer"] as? [String: Any]).flatMap { Self.offer($0, type: .introductory, locale: locale) }
                let promotional = (item["adHocOffers"] as? [[String: Any]] ?? []).compactMap { Self.offer($0, type: .promotional, locale: locale) }
                let winBack = (item["winbackOffers"] as? [[String: Any]] ?? []).compactMap { Self.offer($0, type: .winBack, locale: locale) }
                let info = Product.SubscriptionInfo(subscriptionGroupID: item["subscriptionGroupID"] as? String ?? groupID,
                                                    subscriptionPeriod: period, groupLevel: item["groupNumber"] as? Int ?? 1,
                                                    groupDisplayName: groupName, introductoryOffer: intro,
                                                    promotionalOffers: promotional, winBackOffers: winBack)
                if let product = Self.product(item, type: .autoRenewable, subscription: info, locale: locale) { products.append(product) }
            }
        }
    }

    private static func product(_ item: [String: Any], type: Product.ProductType, subscription: Product.SubscriptionInfo?, locale: Locale) -> Product? {
        guard let id = item["productID"] as? String else { return nil }
        let localization = localization(item["localizations"], language: locale.language.languageCode?.identifier ?? "en")
        let price = decimal(item["displayPrice"])
        return Product(id: id, type: type, displayName: localization?["displayName"] as? String ?? item["referenceName"] as? String ?? id,
                       description: localization?["description"] as? String ?? "", price: price,
                       isFamilyShareable: item["familyShareable"] as? Bool ?? false, subscription: subscription, priceLocale: locale)
    }

    private static func offer(_ item: [String: Any], type: Product.SubscriptionOffer.OfferType, locale: Locale) -> Product.SubscriptionOffer? {
        guard let period = (item["subscriptionPeriod"] as? String).flatMap({ try? Product.SubscriptionPeriod(iso8601: $0) }) else { return nil }
        let mode: Product.SubscriptionOffer.PaymentMode = switch item["paymentMode"] as? String {
        case "free": .freeTrial
        case "payUpFront": .payUpFront
        default: .payAsYouGo
        }
        let price = mode == .freeTrial ? 0 : decimal(item["displayPrice"])
        return Product.SubscriptionOffer(id: type == .introductory ? nil : (item["offerID"] as? String ?? item["internalID"] as? String),
                                         type: type, price: price, displayPrice: Product.format(price, in: locale), period: period,
                                         periodCount: item["numberOfPeriods"] as? Int ?? 1, paymentMode: mode)
    }

    private static func localization(_ value: Any?, language: String) -> [String: Any]? {
        let all = value as? [[String: Any]] ?? []
        return all.first { ($0["locale"] as? String)?.hasPrefix(language) == true } ?? all.first
    }

    private static func decimal(_ value: Any?) -> Decimal {
        if let text = value as? String { return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
        if let number = value as? NSNumber { return number.decimalValue }
        return 0
    }
}
