import Foundation
import UIKit
import UIKitPlatform

/// What sells products behind StoreKit's API. iOS has the App Store; Android's store is Google Play. The default,
/// `PlayBillingStoreProvider`, sells through Google Play Billing when the app's Gradle dependencies
/// (`PACKAGING=gradle DEPENDENCIES=...`) have `com.android.billingclient:billing`; `Product`, `Transaction`,
/// `AppStore`, the subscription statuses and StoreKit 1's payment queue then go through it. `LocalStoreProvider`
/// sells from a catalog in the app (a StoreKit configuration file, or products made in code), for tests, demos and
/// development. `UnavailableStoreProvider` has no products and can't take payments. Set `StoreProviders.current`,
/// as early as the app launches, to use another.
///
/// Only the first four requirements have to be written; the rest have defaults that work from `transactions()`.
public protocol StoreProvider: AnyObject, Sendable {
    /// Whether the user can pay.
    var canMakePayments: Bool { get }
    /// The products with these identifiers; leave out those the store doesn't have.
    func products(for identifiers: [String]) async throws -> [Product]
    /// Buys `product`, confirming with the user over `viewController` (or the app's front controller when nil).
    @MainActor func purchase(_ product: Product, options: Set<Product.PurchaseOption>, confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult
    /// Every transaction the user has, newest first, leaving out consumables the app has finished.
    func transactions() async -> [VerificationResult<Transaction>]

    /// The transactions the app hasn't finished. Defaults to none.
    func unfinishedTransactions() async -> [VerificationResult<Transaction>]
    /// Marks a transaction finished. Defaults to doing nothing.
    func finish(_ transaction: Transaction) async
    /// Brings the transactions up to date with the store (a restore). Defaults to doing nothing.
    func sync() async throws
    /// The store's country. Defaults to the device's region.
    func storefront() async -> Storefront?
    /// The statuses of the user's subscriptions in a group. Defaults to one per original transaction in the group,
    /// worked out from its latest transaction, with renewal info as verified as that transaction.
    func subscriptionStatuses(subscriptionGroupID: String) async throws -> [Product.SubscriptionInfo.Status]
    /// Whether the user can get the group's introductory offer. Defaults to having no transaction in the group.
    func isEligibleForIntroOffer(subscriptionGroupID: String) async -> Bool
    /// The app's own purchase. Defaults to one made from the bundle, unverified, as nothing signs it.
    func appTransaction(refresh: Bool) async throws -> VerificationResult<AppTransaction>
    /// Every app transaction. Defaults to `appTransaction(refresh: false)`.
    func appTransactions() async -> [VerificationResult<AppTransaction>]
    /// An identifier of the device for the store, the same for every call. Defaults to one kept in `UserDefaults`.
    var deviceVerificationID: UUID? { get }
    /// The app's age rating code. Defaults to nil.
    func ageRatingCode() async -> Int?
    /// Shows where the user manages subscriptions. Defaults to opening Google Play's subscriptions page for the app.
    @MainActor func showManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String?) async throws
    /// Starts a refund request. Defaults to throwing `Transaction.RefundRequestError.failed`: Google Play
    /// takes refund requests on its website, not in apps.
    @MainActor func beginRefundRequest(for transactionID: UInt64, in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus
    /// Lets the user redeem an offer code, returning the transaction it made. Defaults to throwing
    /// `StoreKitError.unsupported`.
    @MainActor func presentOfferCodeRedeemSheet(from viewController: UIViewController?, options: Set<RedeemOption>) async throws -> VerificationResult<Transaction>
    /// Shows a store message. Defaults to an alert with the message's reason.
    @MainActor func display(_ message: Message, in scene: UIWindowScene) throws
}

extension StoreProvider {
    public func unfinishedTransactions() async -> [VerificationResult<Transaction>] { [] }
    public func finish(_ transaction: Transaction) async {}
    public func sync() async throws {}

    public func storefront() async -> Storefront? { Storefront.device }

    public func subscriptionStatuses(subscriptionGroupID: String) async throws -> [Product.SubscriptionInfo.Status] {
        StoreDefaults.statuses(in: await transactions(), subscriptionGroupID: subscriptionGroupID)
    }

    public func isEligibleForIntroOffer(subscriptionGroupID: String) async -> Bool {
        !(await transactions()).contains { $0.unsafePayloadValue.subscriptionGroupID == subscriptionGroupID }
    }

    public func appTransaction(refresh: Bool) async throws -> VerificationResult<AppTransaction> {
        .unverified(AppTransaction.fromBundle(), .invalidCertificateChain)
    }

    public func appTransactions() async -> [VerificationResult<AppTransaction>] {
        (try? await appTransaction(refresh: false)).map { [$0] } ?? []
    }

    public var deviceVerificationID: UUID? { StoreDefaults.deviceVerificationID }
    public func ageRatingCode() async -> Int? { nil }

    @MainActor public func showManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String?) async throws {
        var components = URLComponents(string: "https://play.google.com/store/account/subscriptions")
        if let package = Bundle.main.bundleIdentifier, !package.isEmpty {
            components?.queryItems = [URLQueryItem(name: "package", value: package)]
        }
        try StoreDefaults.open(components?.url)
    }

    @MainActor public func beginRefundRequest(for transactionID: UInt64, in scene: UIWindowScene) async throws -> Transaction.RefundRequestStatus {
        throw Transaction.RefundRequestError.failed
    }

    @MainActor public func presentOfferCodeRedeemSheet(from viewController: UIViewController?, options: Set<RedeemOption>) async throws -> VerificationResult<Transaction> {
        throw StoreKitError.unsupported
    }

    @MainActor public func display(_ message: Message, in scene: UIWindowScene) throws {
        guard let presenter = StoreUI.topViewController(in: scene) else { throw StoreKitError.invalidPresentationContext }
        let alert = UIAlertController(title: message.reason.localizedDescription, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        presenter.present(alert, animated: true)
    }
}

/// The store provider in use, and how providers report changes.
public enum StoreProviders {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var provider: any StoreProvider = PlayBillingStoreProvider()

    /// `PlayBillingStoreProvider` by default.
    public static var current: any StoreProvider {
        get { lock.withLock { provider } }
        set { lock.withLock { provider = newValue } }
    }

    /// Reports a transaction made or changed outside a purchase call (a renewal, a refund, an approved purchase) to
    /// `Transaction.updates`.
    public static func post(_ transaction: VerificationResult<Transaction>) { StoreHub.transactions.send(transaction) }
    /// Reports a subscription status change to `Product.SubscriptionInfo.Status.updates`.
    public static func post(_ status: Product.SubscriptionInfo.Status) { StoreHub.statuses.send(status) }
    /// Reports a storefront change to `Storefront.updates`.
    public static func post(storefront: Storefront) { StoreHub.storefronts.send(storefront) }
    /// Reports a message to `Message.messages`; it waits for a listener if there's none yet.
    public static func post(_ message: Message) { StoreHub.messages.send(message) }
}

/// No store: no products, no payments and no transactions, as on an iOS device whose purchases are turned off.
public final class UnavailableStoreProvider: StoreProvider {
    public init() {}
    public var canMakePayments: Bool { false }

    public func products(for identifiers: [String]) async throws -> [Product] {
        if !identifiers.isEmpty {
            Platforms.current?.log(.info, "StoreKit: no store provider; set StoreProviders.current to sell products on Android")
        }
        return []
    }

    @MainActor public func purchase(_ product: Product, options: Set<Product.PurchaseOption>, confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult {
        throw StoreKitError.unsupported
    }

    public func transactions() async -> [VerificationResult<Transaction>] { [] }
    public func sync() async throws { throw StoreKitError.unsupported }
}

/// Defaults shared by providers.
enum StoreDefaults {
    static let deviceIDKey = "AndroidKit.StoreKit.deviceVerificationID"
    static let firstLaunchKey = "AndroidKit.StoreKit.firstLaunch"
    private static let lock = NSLock()

    static var deviceVerificationID: UUID {
        lock.withLock {
            let defaults = UserDefaults.standard
            if let text = defaults.string(forKey: deviceIDKey), let id = UUID(uuidString: text) { return id }
            let id = UUID()
            defaults.set(id.uuidString, forKey: deviceIDKey)
            return id
        }
    }

    /// When the app first asked for its app transaction, standing in for when it was installed.
    static var firstLaunch: Date {
        lock.withLock {
            let defaults = UserDefaults.standard
            let stored = defaults.double(forKey: firstLaunchKey)
            if stored > 0 { return Date(timeIntervalSince1970: stored) }
            let now = Date()
            defaults.set(now.timeIntervalSince1970, forKey: firstLaunchKey)
            return now
        }
    }

    @MainActor static func open(_ url: URL?) throws {
        guard let url, UIApplication.shared.canOpenURL(url) else { throw StoreKitError.unsupported }
        UIApplication.shared.open(url)
    }

    static func statuses(in history: [VerificationResult<Transaction>], subscriptionGroupID: String,
                         now: Date = Date()) -> [Product.SubscriptionInfo.Status] {
        var latest: [UInt64: VerificationResult<Transaction>] = [:]
        for result in history {
            let transaction = result.unsafePayloadValue
            guard transaction.subscriptionGroupID == subscriptionGroupID else { continue }
            if let current = latest[transaction.originalID], current.unsafePayloadValue.purchaseDate >= transaction.purchaseDate { continue }
            latest[transaction.originalID] = result
        }
        return latest.values.sorted { $0.unsafePayloadValue.purchaseDate > $1.unsafePayloadValue.purchaseDate }.map { result in
            let transaction = result.unsafePayloadValue
            let state = state(of: transaction, now: now)
            let info = Product.SubscriptionInfo.RenewalInfo(
                originalTransactionID: transaction.originalID, currentProductID: transaction.productID,
                willAutoRenew: state == .subscribed && transaction.productType == .autoRenewable,
                expirationReason: state == .expired ? .autoRenewDisabled : nil, environment: transaction.environment,
                recentSubscriptionStartDate: transaction.originalPurchaseDate, renewalDate: transaction.expirationDate,
                renewalPrice: transaction.price, currency: transaction.currency, appAccountToken: transaction.appAccountToken,
                appTransactionID: transaction.appTransactionID, signedDate: transaction.signedDate)
            let renewal: VerificationResult<Product.SubscriptionInfo.RenewalInfo>
            switch result {
            case .verified: renewal = .verified(info)
            case .unverified(_, let error): renewal = .unverified(info, VerificationResult<Product.SubscriptionInfo.RenewalInfo>.VerificationError(error))
            }
            return Product.SubscriptionInfo.Status(state: state, transaction: result, renewalInfo: renewal)
        }
    }

    static func state(of transaction: Transaction, now: Date) -> Product.SubscriptionInfo.RenewalState {
        if transaction.revocationDate != nil { return .revoked }
        if let expiration = transaction.expirationDate, expiration <= now { return .expired }
        return .subscribed
    }
}

extension VerificationResult.VerificationError {
    /// The same error for another signed type.
    init<Other>(_ other: VerificationResult<Other>.VerificationError) {
        switch other {
        case .revokedCertificate: self = .revokedCertificate
        case .invalidCertificateChain: self = .invalidCertificateChain
        case .invalidDeviceVerification: self = .invalidDeviceVerification
        case .invalidEncoding: self = .invalidEncoding
        case .invalidSignature: self = .invalidSignature
        case .missingRequiredProperties: self = .missingRequiredProperties
        }
    }
}

// MARK: - Streams

/// Makes a fresh stream for each iteration of a StoreKit sequence.
struct StoreStream<Element: Sendable>: Sendable {
    let make: @Sendable () -> AsyncStream<Element>

    /// The elements `fetch` returns, then the end.
    static func snapshot(_ fetch: @escaping @Sendable () async -> [Element]) -> StoreStream {
        StoreStream {
            AsyncStream { continuation in
                let task = Task {
                    for element in await fetch() { continuation.yield(element) }
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }

    /// What's sent to `hub` from now on; never ends.
    static func live(_ hub: StoreBroadcast<Element>) -> StoreStream { StoreStream { hub.stream() } }
}

/// Sends each element to every stream listening.
final class StoreBroadcast<Element: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<Element>.Continuation] = [:]
    private var pending: [Element] = []
    private let holdsUntilListened: Bool

    init(holdsUntilListened: Bool = false) { self.holdsUntilListened = holdsUntilListened }

    func stream() -> AsyncStream<Element> {
        AsyncStream { continuation in
            let id = UUID()
            let held: [Element] = lock.withLock {
                continuations[id] = continuation
                defer { pending.removeAll() }
                return pending
            }
            for element in held { continuation.yield(element) }
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                _ = lock.withLock { self.continuations.removeValue(forKey: id) }
            }
        }
    }

    func send(_ element: Element) {
        let listeners: [AsyncStream<Element>.Continuation] = lock.withLock {
            if continuations.isEmpty, holdsUntilListened { pending.append(element) }
            return Array(continuations.values)
        }
        for listener in listeners { listener.yield(element) }
    }

    var listenerCount: Int { lock.withLock { continuations.count } }
}

/// The streams providers post to.
enum StoreHub {
    static let transactions = StoreBroadcast<VerificationResult<Transaction>>()
    static let statuses = StoreBroadcast<Product.SubscriptionInfo.Status>()
    static let storefronts = StoreBroadcast<Storefront>()
    static let messages = StoreBroadcast<Message>(holdsUntilListened: true)
}
