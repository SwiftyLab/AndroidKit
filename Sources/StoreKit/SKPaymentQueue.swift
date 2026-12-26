import Foundation
import UIKit

/// A request to buy a product, StoreKit 1's way.
open class SKPayment: NSObject, NSCopying, NSMutableCopying {
    var storedIdentifier = ""
    var storedQuantity = 1
    var storedRequestData: Data?
    var storedUsername: String?
    var storedDiscount: SKPaymentDiscount?
    var storedAskToBuy = false

    public override init() { super.init() }

    public convenience init(product: SKProduct) {
        self.init()
        storedIdentifier = product.productIdentifier
    }

    open var productIdentifier: String { storedIdentifier }
    open var requestData: Data? { storedRequestData }
    open var quantity: Int { storedQuantity }
    /// An identifier of the user; a UUID string goes to the transaction's `appAccountToken`.
    open var applicationUsername: String? { storedUsername }
    open var paymentDiscount: SKPaymentDiscount? { storedDiscount }
    open var simulatesAskToBuyInSandbox: Bool { storedAskToBuy }

    open func copy(with zone: NSZone? = nil) -> Any { copy(into: SKPayment()) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { copy(into: SKMutablePayment()) }

    private func copy<P: SKPayment>(into payment: P) -> P {
        payment.storedIdentifier = storedIdentifier
        payment.storedQuantity = storedQuantity
        payment.storedRequestData = storedRequestData
        payment.storedUsername = storedUsername
        payment.storedDiscount = storedDiscount
        payment.storedAskToBuy = storedAskToBuy
        return payment
    }

    /// The StoreKit 2 options the payment stands for.
    var purchaseOptions: Set<Product.PurchaseOption> {
        var options: Set<Product.PurchaseOption> = [.quantity(quantity)]
        if let username = applicationUsername, let token = UUID(uuidString: username) { options.insert(.appAccountToken(token)) }
        if simulatesAskToBuyInSandbox { options.insert(.simulatesAskToBuyInSandbox(true)) }
        if let discount = paymentDiscount { options.insert(Product.PurchaseOption(key: "promotionalOfferID", value: .string(discount.identifier))) }
        return options
    }
}

/// A payment whose details can be changed.
open class SKMutablePayment: SKPayment, @unchecked Sendable {
    open override var productIdentifier: String {
        get { storedIdentifier }
        set { storedIdentifier = newValue }
    }

    open override var requestData: Data? {
        get { storedRequestData }
        set { storedRequestData = newValue }
    }

    open override var quantity: Int {
        get { storedQuantity }
        set { storedQuantity = newValue }
    }

    open override var applicationUsername: String? {
        get { storedUsername }
        set { storedUsername = newValue }
    }

    open override var paymentDiscount: SKPaymentDiscount? {
        get { storedDiscount }
        set { storedDiscount = newValue }
    }

    open override var simulatesAskToBuyInSandbox: Bool {
        get { storedAskToBuy }
        set { storedAskToBuy = newValue }
    }
}

/// A signed promotional offer to apply to a payment.
open class SKPaymentDiscount: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var identifier: String
    open private(set) var keyIdentifier: String
    open private(set) var nonce: UUID
    open private(set) var signature: String
    @NSCopying open private(set) var timestamp: NSNumber

    public init(identifier: String, keyIdentifier: String, nonce: UUID, signature: String, timestamp: NSNumber) {
        self.identifier = identifier
        self.keyIdentifier = keyIdentifier
        self.nonce = nonce
        self.signature = signature
        self.timestamp = timestamp
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// Where a payment transaction stands.
public enum SKPaymentTransactionState: Int, Hashable, Sendable {
    case purchasing = 0
    case purchased = 1
    case failed = 2
    case restored = 3
    case deferred = 4
}

/// A payment in the queue, StoreKit 1's way.
open class SKPaymentTransaction: NSObject, @unchecked Sendable {
    private let storedPayment: SKPayment
    fileprivate(set) var state: SKPaymentTransactionState
    fileprivate(set) var storedError: (any Error)?
    fileprivate(set) var transaction: Transaction?
    fileprivate(set) var storedOriginal: SKPaymentTransaction?

    init(payment: SKPayment, state: SKPaymentTransactionState, transaction: Transaction? = nil) {
        storedPayment = payment
        self.state = state
        self.transaction = transaction
        super.init()
    }

    open var error: (any Error)? { storedError }
    open var original: SKPaymentTransaction? { storedOriginal }
    open var payment: SKPayment { storedPayment }
    open var transactionDate: Date? { transaction?.purchaseDate }
    open var transactionIdentifier: String? { transaction.map { String($0.id) } }
    open var transactionState: SKPaymentTransactionState { state }
}

/// What a payment queue's observers hear, on the main thread.
public protocol SKPaymentTransactionObserver: NSObjectProtocol {
    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction])
    func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction])
    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error)
    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue)
    /// Asked when the user starts a purchase in the store app; Google Play never does, so it isn't called.
    func paymentQueue(_ queue: SKPaymentQueue, shouldAddStorePayment payment: SKPayment, for product: SKProduct) -> Bool
    func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue)
    func paymentQueue(_ queue: SKPaymentQueue, didRevokeEntitlementsForProductIdentifiers productIdentifiers: [String])
}

extension SKPaymentTransactionObserver {
    public func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction]) {}
    public func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error) {}
    public func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {}
    public func paymentQueue(_ queue: SKPaymentQueue, shouldAddStorePayment payment: SKPayment, for product: SKProduct) -> Bool { true }
    public func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue) {}
    public func paymentQueue(_ queue: SKPaymentQueue, didRevokeEntitlementsForProductIdentifiers productIdentifiers: [String]) {}
}

/// What a payment queue asks its delegate.
public protocol SKPaymentQueueDelegate: NSObjectProtocol {
    func paymentQueue(_ paymentQueue: SKPaymentQueue, shouldContinue transaction: SKPaymentTransaction, in newStorefront: SKStorefront) -> Bool
    func paymentQueueShouldShowPriceConsent(_ paymentQueue: SKPaymentQueue) -> Bool
}

extension SKPaymentQueueDelegate {
    public func paymentQueue(_ paymentQueue: SKPaymentQueue, shouldContinue transaction: SKPaymentTransaction, in newStorefront: SKStorefront) -> Bool { true }
    public func paymentQueueShouldShowPriceConsent(_ paymentQueue: SKPaymentQueue) -> Bool { true }
}

/// StoreKit 1's payment queue, over `StoreProviders.current`: payments become `Product.purchase` calls, restores
/// `AppStore.sync()` and the provider's transactions, and `Transaction.updates` reach the observers while there are
/// any. Observers hear everything on the main thread.
open class SKPaymentQueue: NSObject, @unchecked Sendable {
    private static let shared = SKPaymentQueue()
    private let lock = NSLock()
    private var observers: [WeakObserver] = []
    private var queued: [SKPaymentTransaction] = []
    private var updatesTask: Task<Void, Never>?
    private var storefrontTask: Task<Void, Never>?
    private var cachedStorefront: SKStorefront?

    private struct WeakObserver {
        weak var observer: (any SKPaymentTransactionObserver)?
    }

    open weak var delegate: (any SKPaymentQueueDelegate)?

    public override init() { super.init() }

    /// The shared queue.
    open class func `default`() -> Self {
        guard let queue = shared as? Self else { fatalError("SKPaymentQueue.default() is only the base class's") }
        return queue
    }

    /// Whether the user can pay.
    open class func canMakePayments() -> Bool { AppStore.canMakePayments }

    open var storefront: SKStorefront? {
        lock.withLock { cachedStorefront } ?? Storefront.device.map(SKStorefront.init)
    }

    open var transactions: [SKPaymentTransaction] { lock.withLock { queued } }

    open var transactionObservers: [any SKPaymentTransactionObserver] {
        lock.withLock { observers.compactMap(\.observer) }
    }

    /// Adds an observer; the first one starts listening for updates and gets the unfinished transactions.
    open func add(_ observer: any SKPaymentTransactionObserver) {
        let first: Bool = lock.withLock {
            observers.removeAll { $0.observer == nil || $0.observer === observer }
            observers.append(WeakObserver(observer: observer))
            return updatesTask == nil
        }
        guard first else { return }
        startListening()
    }

    open func remove(_ observer: any SKPaymentTransactionObserver) {
        let none: Bool = lock.withLock {
            observers.removeAll { $0.observer == nil || $0.observer === observer }
            return observers.isEmpty
        }
        if none {
            lock.withLock {
                updatesTask?.cancel()
                updatesTask = nil
                storefrontTask?.cancel()
                storefrontTask = nil
            }
        }
    }

    /// Buys the payment's product through the store provider.
    open func add(_ payment: SKPayment) {
        let payment = payment.copy() as? SKPayment ?? payment
        let transaction = SKPaymentTransaction(payment: payment, state: .purchasing)
        lock.withLock { queued.append(transaction) }
        notifyUpdated([transaction])
        Task { @MainActor in
            do {
                guard let product = try await StoreProviders.current.products(for: [payment.productIdentifier]).first else {
                    throw SKError(.storeProductNotAvailable)
                }
                switch try await product.purchase(options: payment.purchaseOptions) {
                case .success(let result):
                    transaction.transaction = result.unsafePayloadValue
                    transaction.state = .purchased
                case .userCancelled:
                    transaction.storedError = SKError(.paymentCancelled)
                    transaction.state = .failed
                case .pending:
                    transaction.state = .deferred
                }
            } catch {
                transaction.storedError = SKError(error)
                transaction.state = .failed
            }
            notifyUpdated([transaction])
        }
    }

    /// Removes a finished transaction from the queue and finishes its StoreKit 2 transaction.
    open func finishTransaction(_ transaction: SKPaymentTransaction) {
        guard transaction.state != .purchasing else { return }
        let removed: Bool = lock.withLock {
            guard let index = queued.firstIndex(where: { $0 === transaction }) else { return false }
            queued.remove(at: index)
            return true
        }
        if let finished = transaction.transaction { Task { await finished.finish() } }
        if removed { notify { $0.paymentQueue(self, removedTransactions: [transaction]) } }
    }

    open func restoreCompletedTransactions() { restoreCompletedTransactions(withApplicationUsername: nil) }

    /// Syncs with the store, then hands the observers a restored transaction for each non-consumable and
    /// subscription purchase.
    open func restoreCompletedTransactions(withApplicationUsername username: String?) {
        Task { @MainActor in
            do {
                try await AppStore.sync()
            } catch {
                notify { $0.paymentQueue(self, restoreCompletedTransactionsFailedWithError: SKError(error)) }
                return
            }
            var restored: [SKPaymentTransaction] = []
            for result in await StoreProviders.current.transactions() {
                let transaction = result.unsafePayloadValue
                guard transaction.productType != .consumable, transaction.revocationDate == nil else { continue }
                if let username, let token = UUID(uuidString: username), transaction.appAccountToken != token { continue }
                let payment = SKMutablePayment()
                payment.productIdentifier = transaction.productID
                payment.quantity = transaction.purchasedQuantity
                let original = SKPaymentTransaction(payment: payment, state: .purchased, transaction: transaction)
                let entry = SKPaymentTransaction(payment: payment, state: .restored, transaction: transaction)
                entry.storedOriginal = original
                restored.append(entry)
            }
            lock.withLock { queued.append(contentsOf: restored) }
            if !restored.isEmpty { notifyUpdated(restored) }
            notify { $0.paymentQueueRestoreCompletedTransactionsFinished(self) }
        }
    }

    /// Opens Google Play's page for redeeming a code.
    open func presentCodeRedemptionSheet() {
        Task { @MainActor in try? StoreDefaults.open(URL(string: "https://play.google.com/redeem")) }
    }

    /// The App Store's price consent sheet. Google Play asks for consent to a price increase in its own screens and
    /// emails, never through the app.
    @available(Android, unavailable, message: "Not available on Android: Google Play asks for price increase consent in its own screens")
    open func showPriceConsentIfNeeded() {}

    // MARK: Inner workings

    private func startListening() {
        let updates = Task { [weak self] in
            let unfinished = await StoreProviders.current.unfinishedTransactions()
            if let self {
                let entries = unfinished.map { self.entry(for: $0.unsafePayloadValue) }
                if !entries.isEmpty {
                    self.lock.withLock { self.queued.append(contentsOf: entries) }
                    self.notifyUpdated(entries)
                }
            }
            for await update in Transaction.updates {
                guard let self else { return }
                let transaction = update.unsafePayloadValue
                if transaction.revocationDate != nil {
                    notify { $0.paymentQueue(self, didRevokeEntitlementsForProductIdentifiers: [transaction.productID]) }
                } else {
                    let entry = self.entry(for: transaction)
                    self.lock.withLock { self.queued.append(entry) }
                    notifyUpdated([entry])
                }
            }
        }
        let storefronts = Task { [weak self] in
            if let current = await Storefront.current { self?.lock.withLock { self?.cachedStorefront = SKStorefront(current) } }
            for await storefront in Storefront.updates {
                guard let self else { return }
                self.lock.withLock { self.cachedStorefront = SKStorefront(storefront) }
                self.notify { $0.paymentQueueDidChangeStorefront(self) }
                await MainActor.run {
                    NotificationCenter.default.post(name: .SKStorefrontCountryCodeDidChange, object: nil)
                    NotificationCenter.default.post(name: .SKStorefrontIdentifierDidChange, object: nil)
                }
            }
        }
        lock.withLock {
            updatesTask = updates
            storefrontTask = storefronts
        }
    }

    private func entry(for transaction: Transaction) -> SKPaymentTransaction {
        let payment = SKMutablePayment()
        payment.productIdentifier = transaction.productID
        payment.quantity = transaction.purchasedQuantity
        return SKPaymentTransaction(payment: payment, state: .purchased, transaction: transaction)
    }

    private func notifyUpdated(_ transactions: [SKPaymentTransaction]) {
        notify { $0.paymentQueue(self, updatedTransactions: transactions) }
    }

    private func notify(_ body: @escaping @MainActor (any SKPaymentTransactionObserver) -> Void) {
        let current = transactionObservers
        Task { @MainActor in
            for observer in current { body(observer) }
        }
    }
}
