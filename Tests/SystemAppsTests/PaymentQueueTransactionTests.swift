import Foundation
@testable import StoreKit
import Testing

@available(*, deprecated)
private final class QueueFeed: NSObject, SKPaymentTransactionObserver {
    private let lock = NSLock()
    private var received: [String] = []
    var events: [String] { lock.withLock { received } }

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        lock.withLock { received += transactions.map { "sale:" + $0.payment.productIdentifier } }
    }

    func paymentQueue(_ queue: SKPaymentQueue, didRevokeEntitlementsForProductIdentifiers ids: [String]) {
        lock.withLock { received += ids.map { "refund:" + $0 } }
    }

    func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue) {
        lock.withLock { received.append("region:" + (queue.storefront?.countryCode ?? "")) }
    }

    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error) {
        lock.withLock { received.append(error is SKError ? "restore failed" : "unexpected error") }
    }
}

extension StoreKitStoreTests {
    @Suite(.serialized) struct PaymentQueueTransactionTests {
        @Test @MainActor func unfinishedTransactionsLeaveTheQueueIndividually() async throws {
            let products = ["map", "guide"].map {
                Product(id: $0, type: .nonConsumable, displayName: $0, description: "Library", price: 1)
            }
            let provider = LocalStoreProvider(products: products)
            provider.confirmsPurchases = false
            let saved = StoreProviders.current
            StoreProviders.current = provider
            defer { StoreProviders.current = saved }
            for product in products {
                guard case .success = try await product.purchase() else {
                    Issue.record("A local purchase was declined")
                    return
                }
            }
            let pending = await provider.unfinishedTransactions().map(\.unsafePayloadValue)
            #expect(Set(pending.map(\.productID)) == ["guide", "map"])
            #expect(pending.map(\.purchaseDate) == pending.map(\.purchaseDate).sorted(by: >))
            let first = try #require(pending.first)
            await first.finish()
            let remaining = await provider.unfinishedTransactions()
            #expect(remaining.map(\.unsafePayloadValue.id) == pending.dropFirst().map(\.id))
            #expect(await provider.transactions().count == 2)
        }

        @Test @MainActor func finishingTheNewestConsumableRevealsThePreviousPurchase() async throws {
            let item = Product(id: "ticket", type: .consumable, displayName: "Ticket", description: "Admit one", price: 1)
            let provider = LocalStoreProvider(products: [item])
            provider.confirmsPurchases = false
            let saved = StoreProviders.current
            StoreProviders.current = provider
            defer { StoreProviders.current = saved }
            for _ in 0..<2 {
                guard case .success = try await item.purchase() else {
                    Issue.record("Ticket purchase failed")
                    return
                }
            }
            let latest = try #require(await Transaction.latest(for: item.id)?.unsafePayloadValue)
            let purchases = await provider.transactions()
            #expect(purchases.count == 2)
            #expect(latest.purchaseDate == purchases.map(\.unsafePayloadValue.purchaseDate).max())
            await latest.finish()
            let previous = try #require(await Transaction.latest(for: item.id)?.unsafePayloadValue)
            #expect(previous.id != latest.id && previous.purchaseDate <= latest.purchaseDate)
            await previous.finish()
            #expect(await Transaction.latest(for: item.id) == nil)
        }

        @available(*, deprecated)
        @Test func emptyLegacyCatalogEntriesHaveNoPurchasableTerms() {
            let product = SKProduct()
            #expect(product.localizedTitle.isEmpty && product.localizedDescription.isEmpty)
            #expect(product.price.intValue == 0 && product.priceLocale == .current)
            #expect(!product.isFamilyShareable && product.discounts.isEmpty)
            let discount = SKProductDiscount()
            #expect(discount.numberOfPeriods == 0)
            #expect(discount.subscriptionPeriod.unit == .month)
            #expect(SKStorefront().identifier.isEmpty)
        }

        @Test func latestRenewalAndGroupStatusUseThePurchaseDate() {
            let history: [VerificationResult<Transaction>] = [2, 3, 1].map { id in
                .verified(Transaction(id: UInt64(id), originalID: id == 2 ? 2 : 1,
                                      productID: id == 2 ? "green" : "blue", productType: .autoRenewable,
                                      purchaseDate: Date(timeIntervalSince1970: Double(id)), expirationDate: .distantFuture,
                                      subscriptionGroupID: "colors", storefront: Storefront(countryCode: "USA")))
            }
            let statuses = StoreDefaults.statuses(in: history, subscriptionGroupID: "colors")
            #expect(statuses.map(\.transaction.unsafePayloadValue.id) == [3, 2])
            #expect(Transaction.entitlements(in: history).map(\.unsafePayloadValue.id) == [3, 2])
        }

        @available(*, deprecated)
        @Test @MainActor func legacyQueueReceivesStoreUpdatesOncePerObserver() async throws {
            let saved = StoreProviders.current
            let provider = LocalStoreProvider(products: [], storefront: Storefront(countryCode: "USA"))
            StoreProviders.current = provider
            let queue = SKPaymentQueue()
            let feed = QueueFeed()
            defer {
                queue.remove(feed)
                StoreProviders.current = saved
            }
            let transactions = StoreHub.transactions.listenerCount
            let regions = StoreHub.storefronts.listenerCount
            queue.add(feed)
            queue.add(feed)
            #expect(queue.transactionObservers.count == 1)
            let deadline = ContinuousClock.now + .seconds(5)
            while StoreHub.transactions.listenerCount <= transactions || StoreHub.storefronts.listenerCount <= regions {
                guard ContinuousClock.now < deadline else {
                    Issue.record("Payment queue did not subscribe to updates")
                    return
                }
                await Task.yield()
            }
            let country = Storefront(countryCode: "CAN")
            provider.setStorefront(country)
            for revoked in [false, true] {
                let sale = Transaction(id: 99, productID: "journal", productType: .nonConsumable,
                                       revocationDate: revoked ? Date() : nil, storefront: country)
                StoreProviders.post(VerificationResult<Transaction>.verified(sale))
            }
            StoreProviders.current = UnavailableStoreProvider()
            queue.restoreCompletedTransactions()
            while feed.events.count < 4 && ContinuousClock.now < deadline { await Task.yield() }
            #expect(feed.events.sorted() == ["refund:journal", "region:CAN", "restore failed", "sale:journal"])
            #expect(queue.transactions.map(\.transactionIdentifier) == ["99"])
        }
    }
}
